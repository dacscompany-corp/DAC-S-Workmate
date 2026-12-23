import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'agreements/agreements_services.dart';
import 'agreements/data/agreements_remote.dart';
import 'alerts/alerts_controller.dart';
import 'alerts/alerts_native.dart';
import 'alerts/alerts_remote.dart';
import 'app.dart';
import 'app_controller.dart';
import 'attendance/attendance_services.dart';
import 'attendance/data/attendance_db.dart';
import 'attendance/data/attendance_photos.dart';
import 'attendance/data/attendance_remote.dart';
import 'attendance/data/attendance_repository.dart';
import 'attendance/data/reward_remote.dart';
import 'attendance/device/clock_anchor_store.dart';
import 'attendance/device/device_bridge.dart';
import 'attendance/sync/background_sync.dart';
import 'attendance/sync/queue_settled.dart';
import 'attendance/sync/sync_host.dart';
import 'attendance/sync/upload_scheduler.dart';
import 'attendance/ui/attendance_copy.dart';
import 'auth/auth_backend.dart';
import 'auth/auth_repository.dart';
import 'auth/ojt_access.dart';
import 'auth/session_storage.dart';
import 'auth/sign_in_api.dart';
import 'auth/worker_cache.dart';
import 'history/data/history_account_wipe.dart';
import 'history/data/history_db.dart';
import 'history/data/history_remote.dart';
import 'history/data/history_repository.dart';
import 'net/supabase_setup.dart';
import 'net/update_nudges.dart';
import 'net/workmate_http_client.dart';
import 'profile/account_services.dart';
import 'profile/password_prompt.dart';
import 'purchasing/buyer_access.dart';
import 'purchasing/data/purchasing_account_wipe.dart';
import 'purchasing/data/purchasing_db.dart';
import 'purchasing/data/purchasing_remote.dart';
import 'purchasing/data/purchasing_repository.dart';
import 'purchasing/purchasing_services.dart';
import 'requests/easy_requests_access.dart';
import 'requests/data/item_photos.dart';
import 'requests/data/item_photos_wipe.dart';
import 'requests/data/request_remote.dart';
import 'requests/data/request_repository.dart';
import 'requests/data/requests_db.dart';
import 'requests/requests_services.dart';
import 'stock/data/stock_pending_store.dart';
import 'stock/data/stock_remote.dart';
import 'terms/terms_repository.dart';
import 'scopes/data/scopes_remote.dart';
import 'scopes/data/team_scopes_memory.dart';
import 'tools/data/tool_pending_store.dart';
import 'tools/data/tools_account_wipe.dart';
import 'tools/data/tools_remote.dart';
import 'tools/data/tools_saved_copy.dart';
import 'tools/tools_services.dart';
import 'update/apk_installer.dart';
import 'update/app_update_repository.dart';
import 'widget/start_flow.dart';
import 'widget/widget_app_sync.dart';
import 'widget/widget_aware_attendance.dart';
import 'widget/widget_bridge.dart';
import 'widget/widget_publisher.dart';
import 'workplan/data/workplan_account_wipe.dart';
import 'workplan/data/wp_hint_store.dart';
import 'workplan/data/workplan_db.dart';
import 'workplan/data/workplan_remote.dart';
import 'workplan/data/workplan_repository.dart';
import 'workplan/workplan_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final info = await PackageInfo.fromPlatform();
  final versionCode = int.parse(info.buildNumber);
  final android = await DeviceInfoPlugin().androidInfo;
  final userAgent =
      'DacsWorkMate/${info.version} (Android ${android.version.release}; ${android.manufacturer} ${android.model})';

  final prefs = await SharedPreferences.getInstance();
  final nudges = UpdateNudges();
  final device = MethodChannelDeviceBridge();
  final clockAnchors = ClockAnchorStore(prefs, device);
  final httpClient = WorkMateHttpClient(
    versionCode: versionCode,
    nudges: nudges,
    // Every server answer re-anchors the tamper-proof clock (0078). Never let
    // a failure here fail the request itself.
    onServerDate: (date) => clockAnchors.recordServerDate(date).catchError((_) {}),
  );
  final sessionStorage = WorkMateSessionStorage(secure: SecureBox(), plain: prefs);

  final client = await initWorkMateSupabase(httpClient: httpClient, localStorage: sessionStorage);

  // The live app is the one token refresher: background tasks delegate here.
  // Registered again on every resume (a slow answer can drop the mapping).
  // What it sends reaches the widget and Home at once.
  final widgets = WidgetPublisher(const ChannelWidgetBridge());
  // Who is let in right now; set once the repository exists (never read the
  // late `controller` from here: a send handed over early would throw).
  String Function() letInWorker = () => '';
  final queueSettled = QueueSettled();
  final syncHost = AttendanceSyncHost(
    drain: () => syncWith(
      client,
      afterChange: (db, workerId) async {
        await widgets.publishIfCurrent(db, workerId, () => letInWorker());
        queueSettled.fire();
      },
      // Requests, My Work and purchases are not on the widget: only the screens are told.
      onRequestsSettled: queueSettled.fire,
      onWorkPlanSettled: queueSettled.fire,
      onPurchasesSettled: queueSettled.fire,
    ),
  )..register();

  // Background sending of queued Time Ins / Time Outs. The sweeper is the
  // backstop for a row whose enqueue never happened. The app must start even
  // if background setup fails.
  final scheduler = WorkmanagerUploadScheduler();
  try {
    await Workmanager().initialize(attendanceCallbackDispatcher);
    await scheduler.ensureSweeper();
  } catch (e) {
    debugPrint('Background sync setup failed: $e');
  }

  final cache = WorkerCache(prefs);
  final updates = AppUpdateRepository(
    source: SupabaseReleaseSource(client),
    prefs: prefs,
    installedVersionCode: versionCode,
    download: http.Client(),
    cacheDir: getTemporaryDirectory,
  );

  late final AppController controller;
  final attendance = AttendanceRepository(
    db: await openDeviceAttendanceDb(),
    remote: SupabaseAttendanceRemote(client),
    device: device,
    scheduler: scheduler,
    // The worker the app let in (eligible, Terms accepted); nobody otherwise.
    currentWorkerId: () => switch (controller.state) {
      Ready(:final worker) => worker.id,
      _ => '',
    },
    photoDir: () async =>
        Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}attendance-photos'),
  );
  letInWorker = attendance.currentWorkerId;
  final auth = AuthRepository(api: SignInApi(httpClient), backend: SupabaseAuthBackend(client, sessionStorage), cache: cache);
  final terms = TermsRepository(backend: SupabaseTermsBackend(client), cache: cache, userAgent: userAgent);
  // 2A-3b: office accounts that may buy (the server's pur_buyer() rule).
  final buyers = BuyerAccess(backend: SupabaseBuyerAccessBackend(client), prefs: prefs);
  controller = AppController(auth: auth, terms: terms, updates: updates, nudges: nudges.events,
      buyers: buyers,
      ojt: OjtAccess(backend: SupabaseOjtAccessBackend(client), prefs: prefs),
      easy: EasyRequestsAccess(backend: SupabaseEasyRequestsBackend(client), prefs: prefs));
  // The home-screen widget follows every change to today, and every sign-in / sign-out.
  // A reminder it answers leaves the screen after it, never waited for: alerts
  // must not hold up a Time In.
  const alertsNative = ChannelAlertsNative();
  Future<void> publishWidget() async {
    await widgets.publish(attendance.db, attendance.currentWorkerId());
    unawaited(alertsNative.todayChanged().catchError((Object e) => debugPrint('Reminder not updated: $e')));
  }

  final widgetSync = WidgetAppSync(publishWidget);
  controller.addListener(() => widgetSync.onAppState(controller.state));
  final account = AccountServices(
    changePassword: auth.changePassword,
    termsAcceptedAt: () async => switch (controller.state) {
      Ready(:final worker) => terms.acceptedAt(worker.id),
      _ => null,
    },
    // 3b: a worker given a temporary password sets their own (P1 = A).
    passwordPrompt: PasswordPromptServices.supabase(client, prefs),
  );

  final photos = AttendancePhotos.supabase(client);
  final services = AttendanceServices(
    attendance: WidgetAwareAttendance(attendance, onTodayChanged: publishWidget),
    device: device,
    scheduler: scheduler,
    trustedNow: clockAnchors.now,
    photoUrl: photos.signedUrl,
    rewards: SupabaseRewardRemote(client),
    queueSettled: queueSettled,
    openSettings: (route) async {
      try {
        if (route == SettingsRoute.locationSwitch) {
          await device.openLocationSettings();
        } else {
          await openAppSettings();
        }
      } catch (e) {
        debugPrint('Could not open Settings: $e');
      }
    },
  );

  // Find Previous Item (Stage 1b): optional like Requests — if its database
  // cannot open, Requests works without it. The saved copy is kept for the
  // signed-in worker only (spec 1b §4.4).
  HistoryRepository? history;
  try {
    final repo = HistoryRepository(
      db: await openDeviceHistoryDb(),
      remote: SupabaseHistoryRemote(client),
      currentWorkerId: attendance.currentWorkerId,
      photoDir: () async =>
          Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}history-photos'),
    );
    final wipe = HistoryAccountWipe(repo);
    controller.addListener(() => wipe.onAppState(controller.state));
    wipe.onAppState(controller.state);
    history = repo;
  } catch (e) {
    debugPrint('Find Previous Item unavailable: $e');
  }

  // Requests (Stage 1a): the same worker scope, the same background task. If
  // its database cannot open, the app starts without the Requests tab:
  // attendance must never depend on it.
  var requestsFailedToStart = false;
  RequestsServices? requests;
  try {
    // The office's item photos, kept for the signed-in worker only.
    final itemPhotos = SavedItemPhotos(
      download: (path) => client.storage.from(galleryBucket).download(path).timeout(const Duration(seconds: 30)),
      dir: () async => Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}item-photos'),
      currentWorkerId: attendance.currentWorkerId,
    );
    final photosWipe = ItemPhotosWipe(itemPhotos.keepOnly);
    controller.addListener(() => photosWipe.onAppState(controller.state));
    photosWipe.onAppState(controller.state);
    requests = RequestsServices(
      api: RequestRepository(
        db: await openDeviceRequestsDb(),
        remote: SupabaseRequestRemote(client),
        scopes: SupabaseScopesRemote(client),
        device: device,
        scheduler: scheduler,
        currentWorkerId: attendance.currentWorkerId,
        photoDir: () async =>
            Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}request-photos'),
        sendNow: () async {
          await syncHost.drainNow();
        },
        onItemPhotos: itemPhotos.keepPaths,
      ),
      changed: queueSettled,
      history: history,
      itemPhotos: itemPhotos,
    );
  } catch (e) {
    debugPrint('Requests unavailable: $e');
    requestsFailedToStart = true;
  }

  // My Work (Stage 1c): the same worker scope, the same background task. If
  // its database cannot open, the app starts without the My Work tab:
  // attendance must never depend on it. The saved copy is kept for the
  // signed-in worker only (spec §11); unsent actions always wait.
  var workPlanFailedToStart = false;
  WorkPlanServices? workPlan;
  try {
    final repo = WorkPlanRepository(
      db: await openDeviceWorkPlanDb(),
      remote: SupabaseWorkPlanRemote(client),
      device: device,
      scheduler: scheduler,
      currentWorkerId: attendance.currentWorkerId,
      photoDir: () async => Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}task-photos'),
      sendNow: () async {
        await syncHost.drainNow();
      },
    );
    final wipe = WorkPlanAccountWipe(repo);
    controller.addListener(() => wipe.onAppState(controller.state));
    wipe.onAppState(controller.state);
    workPlan = WorkPlanServices(api: repo, changed: queueSettled, requests: requests?.api, hints: PrefsWpHintStore(prefs));
  } catch (e) {
    debugPrint('My Work unavailable: $e');
    workPlanFailedToStart = true;
  }

  // Buying (Stage 2A-3b): office accounts with the Buyer switch. If its
  // database cannot open, a buyer gets Profile only: workers never depend on it.
  PurchasingServices? purchasing;
  try {
    final repo = PurchasingRepository(
      db: await openDevicePurchasingDb(),
      remote: SupabasePurchasingRemote(client),
      device: device,
      scheduler: scheduler,
      currentUserId: () => switch (controller.state) {
        BuyerReady(:final worker) => worker.id,
        _ => '',
      },
      companyOf: buyers.companyOf,
      photoDir: () async => Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}receipt-photos'),
      sendNow: () async {
        await syncHost.drainNow();
      },
      onBuyingOff: controller.buyingTurnedOff,
    );
    final wipe = PurchasingAccountWipe(repo);
    controller.addListener(() => wipe.onAppState(controller.state));
    wipe.onAppState(controller.state);
    purchasing = PurchasingServices(
      api: repo,
      changed: queueSettled,
      stock: SupabaseStockRemote(client),
      stockStore: PrefsStockPendingStore(prefs),
    );
  } catch (e) {
    debugPrint('Buying unavailable: $e');
  }

  // Tools (Stage 3b): online reads, writes saved before they are sent (Q22).
  // The saved copy is kept for the signed-in worker only, as My Work's.
  final toolsSaved = ToolsSavedCopy(prefs);
  final toolsWipe = ToolsAccountWipe(toolsSaved);
  controller.addListener(() => toolsWipe.onAppState(controller.state));
  toolsWipe.onAppState(controller.state);
  final tools = ToolsServices(remote: SupabaseToolsRemote(client), store: PrefsToolPendingStore(prefs), saved: toolsSaved);

  // Linked Labor (0113): the worker's own agreements. Online only — nothing
  // about money is saved on the phone (Q2).
  final agreements = AgreementsServices(remote: SupabaseAgreementsRemote(client));

  // Phone alerts (0147): optional. The app starts, and attendance works,
  // without them.
  AlertsController? alerts;
  try {
    final a = AlertsController(
      remote: SupabaseAlertsRemote(client),
      native: alertsNative,
      permission: PhoneNotificationPermission(sdkInt: android.version.sdkInt),
      prefs: prefs,
      versionCode: versionCode,
    );
    controller.addListener(() => a.onAppState(controller.state));
    a.onAppState(controller.state);
    controller.onSigningOut = a.signingOut;
    alerts = a;
  } catch (e) {
    debugPrint('Phone alerts unavailable: $e');
  }

  runApp(WorkMateApp(
    controller: controller,
    updates: updates,
    installer: ApkInstaller(),
    versionName: info.version,
    attendance: services,
    account: account,
    onResumed: () {
      syncHost.register();
      unawaited(alerts?.refresh());
    },
    launches: const ChannelLaunchRequests(),
    requests: requests,
    workPlan: workPlan,
    purchasing: purchasing,
    tools: tools,
    agreements: agreements,
    scopes: SupabaseScopesRemote(client),
    scopesMemory: PrefsTeamScopesMemory(prefs),
    alerts: alerts,
    requestsFailedToStart: requestsFailedToStart,
    workPlanFailedToStart: workPlanFailedToStart,
  ));
}
