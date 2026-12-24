# Main Screens (Design 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Log in, Home, My Work, History and Profile look and read like Design 1, with everything they do today still working.

**Architecture:** Only what the worker sees changes. Controllers, the server, the phone database, the Time In / Time Out steps and what is sent stay as they are, with one exception: History must know whether its days came from the server or from the phone (Task 6). Shared pieces go in one new file, `lib/ui/wm_look.dart`, so a size is changed in one place.

**Tech Stack:** Flutter 3 / Dart 3.10, Material 3, no new package.

**Spec:** `docs/design/main-screens-design-1/design-1.html` (the picture the owner chose on 24 Dec 2026; exact sizes in `screens/*.dc.html`) and "Decisions" below, which win where the two differ.

## Decisions

| # | The drawing | The app gets | Why |
|---|---|---|---|
| D1 | A Sign up button and two sign up screens | Not built. Log in ends with "No account? Forgot your password? Call the office." | Owner: "Yes, sign up later" |
| D2 | One "3 of 5 days on time" card with six day circles | The same card. The house and the words come from the reward (Mon to Fri); Saturday's circle only says worked or not | The reward never counts Saturday |
| D3 | Only good days | Late and missed days red, not verified brown, a day the office closed grey, days ahead light grey | These happen every week |
| D4 | Month calendar marks "No record" in red | Red only when the server answered; never for a Sunday, today, a day ahead, or a day before the worker's first record that month; never for an OJT intern | Without signal the phone holds only some days, and would call a worked day missing. Known limit: History does not know which days the office closed (a holiday), so such a day is red too; that is why the note asks and does not accuse |
| D5 | Progress, Problem and Finished buttons | Shown only when that person may do it now (`actionsFor`). A button opens the form; nothing is sent from the card | Today's rule, kept |
| D6 | "Finished" | "Reported done" and "Report done" become "Finished" everywhere in WorkMate. Dacs Web's words do not change | One word for one thing |
| D7 | A "Time Out photo" | That place shows the first work photo; the others are under "Photos of your work" | Time Out has taken no face photo since 0119 |
| D8 | "You have read all your tasks." | "You are all caught up." | The card also covers requests and tools |
| D9 | Not drawn: refused records, no signal, Team scopes, My proposals, buyer, OJT intern | All kept, in the new look, in the same order as today | Nobody loses a feature |
| D10 | Bottom bar 82 high, 14 px names | 72 high, 13 px names. The buyer's app gets the same bar | Five names must fit a 360-wide phone; it is one shared bar |
| D11 | Cards with 22 to 28 px corners | 20 px, the corner of the Requests cards | The five screens must match Requests |
| D12 | The week / month switch turns green | The app's one switch turns green, so Tools and Stock get it too | It is one shared piece |
| D13 | A "New" pill, and no role | Pills stay for New, Changed, To check, Sent back and Not accepted; the bar and the line under it say the rest. "Helper" or "Team leader" stays after the date, and a late task keeps its red date and "Late" | A helper must see why there is only one button |

## Global Constraints

- The tested phone is 360 x 640 dp with letters at 1.3: nothing cut off, nothing overlapping, every button can be reached.
- Every tap target is at least 44 dp high. Main buttons 62, Time In and Time Out 78.
- Colours come from `WmColors`. One new one: `textSoft = Color(0xFF565A52)`, for quiet text on these screens.
- Letters: Barlow only (no IBM Plex Mono on these five screens). Page title 30, section title 21, card title 20, body 17, small 15.
- English screen words; failure notices stay English then Tagalog, word for word as now.
- The reward amount is shown only when the week is won.
- Existing widget keys keep their names unless a task says otherwise.
- Version `0.26.0+1043`. No migration and no Dacs Web change.
- Tests and builds on this PC: each side-by-side `flutter test` run needs its own copy of the project, and the APK build needs the `unixdomain.tmpdir` setting.

## Review Focus

1. **This month opened without signal:** days not on the phone say so and are never red (Task 6).
2. **A worker who started on the 15th:** the 1st to the 14th are not marked as missing (Task 6).
3. **A week already lost, not verified, or with a closed day:** the card says so plainly and never shows an amount or promises a reward (Task 4).
4. **An action saved on the phone without signal:** the task card still says it is waiting to send, even when it has buttons (Task 5).
5. **A day the office closed without a Time Out:** no invented Time Out or total (Task 3).

---

### Task 0: Keep 0.25.0 apart

The morning report work (0.25.0+1042) is tested but not committed, and touches `home_shell.dart` too. Mixed together, 0.25.0 could no longer be released alone.

- [ ] **Step 1:** On the owner's yes, commit the 0.25.0 files on `main`. Check with `git status` that `google-services.json` is not in it. No push.
- [ ] **Step 2:** Commit `docs/` separately, then `git switch -c main-screens`. Each task below ends with a commit on this branch, after its own tests and `dart analyze` pass. No push.

### Task 1: The shared look

**Files:** Create `lib/ui/wm_look.dart`, `test/ui/wm_look_test.dart`, `test/ui/small_phone.dart`. Modify `lib/ui/theme.dart`, `lib/ui/wm_build_art.dart`, `lib/ui/wm_chips.dart`, `test/ui/wm_nav_bar_test.dart`, `test/ui/wm_chips_test.dart`, `test/attendance/flow/time_flow_small_phone_test.dart`.

**Interfaces (Produces):**
- `abstract final class WmLook` with `TextStyle` constants `pageTitle`, `sectionTitle`, `cardTitle`, `body`, `small`
- `WmCard({Key? key, required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(16), VoidCallback? onTap, Color? borderColor})`
- `WmIconTile(IconData icon, {double size = 44, Color bg = WmColors.greenTint, Color fg = WmColors.green})`
- `WmRow({Key? key, required IconData icon, required String title, String? subtitle, Widget? trailing, VoidCallback? onTap})`: a chevron shows when `onTap` is set and `trailing` is null
- `WmSectionTitle(String text, {Widget? trailing})`
- `HousePartsPainter({required int lit, Color ink = WmColors.green, Color ghost = WmColors.border})`: five parts, filled in this order: left wall, right wall, left roof, right roof, door
- Test helpers `Future<void> loadAppFonts()` (moved out of `time_flow_small_phone_test.dart`) and `void useSmallPhone(WidgetTester tester)` (360 x 640, letters 1.3, undone at the end)

- [ ] **Step 1:** Failing tests: `HousePartsPainter` with `lit` 0, 3 and 5 paints 0, 3 and 5 parts in `ink`; a `WmRow` with a two-line title does not overflow on the small phone; the selected tab is a white icon on `WmColors.green`; the chosen half of `WmSegmented` is `WmColors.green` with white letters and 44 high; five tabs named Home, My Work, Requests, History, Profile each stay on one line on the small phone.
- [ ] **Step 2:** Run `flutter test test/ui`. Expected: the new tests fail.
- [ ] **Step 3:** Implement. Bar: height 72, indicator `WmColors.green`, selected icon white, labels 13. History's icon becomes `Icons.calendar_month_outlined`.
- [ ] **Step 4:** Run `flutter test test/ui test/purchasing test/tools test/stock test/attendance/flow`. Expected: all pass.

### Task 2: Log in

**Files:** Modify `lib/ui/login_screen.dart`, `test/ui/screens_test.dart`. Create `test/ui/login_small_phone_test.dart`.

**Interfaces:** `LoginScreen(onSignIn, initialNotice)` and the keys `email` and `password` stay. New key `log-in`.

- [ ] **Step 1:** Failing tests:
  - "Log in", "Email from the office", "Password" and "No account? Forgot your password? Call the office." are shown; "Sign up" is not.
  - Wrong password: both languages, then "Tap Show to see what you typed.", and the password box has a `WmColors.danger` border. No signal: that extra line is not shown.
  - Small phone: `log-in` can be scrolled to and tapped with the keyboard open (`viewInsets.bottom = 280`), with no overflow.
  - 360 x 800, normal letters: `log-in` is on screen without scrolling.
- [ ] **Step 2:** Run `flutter test test/ui/screens_test.dart test/ui/login_small_phone_test.dart`. Expected: fail.
- [ ] **Step 3:** Implement. Green top with `HouseMarkPainter` and "WorkMate"; its height is `min(300, 36% of the screen)`, or 132 while the keyboard is open or a notice shows. It still scrolls as one page.
- [ ] **Step 4:** Same command. Expected: pass.

### Task 3: Home, the top and Things to do

**Files:** Modify `lib/attendance/home/home_screen.dart`, `lib/home/needs_you_card.dart`, `lib/home/shortcut_row.dart`, `lib/home/team_scopes_row.dart`, `lib/home/sync_badge.dart`, `lib/ui/home_shell.dart` and their tests. Delete `lib/ui/worker_header.dart` (only Home used it; the name and ID stay on Profile). Create `test/attendance/home/home_small_phone_test.dart`.

**Interfaces (Produces):** `HomeScreen` gains `final Widget? shortcuts`, drawn last. `inbox` keeps Things to do, the next delivery and Team scopes. Keys `hero-time-in`, `hero-time-out`, `needs-*`, `next-delivery` and `shortcut-*` stay.

Order from the top: greeting and date with the sent badge; notices (cancelled, refused, failure) as today; today's card; Things to do; This week; shortcuts.

| State | Today's card |
|---|---|
| Not timed in | Green card: "Are you at the site?", "Pick your project, then take a photo.", white **Time In** button |
| Working | "You are working", the place, hours so far ("3h 25m so far today"), the 8-hour bar, "Time In 7:02 AM", brown **Time Out**, "Tap this when you are going home." |
| Finished | "Your day is finished", "Thank you. See you tomorrow.", Time In, Time Out, Total |
| Closed by the office | "This day is closed", "There is no Time Out. Ask the office if this is wrong.", Time In only |
| Waiting to send (any of these) | Also "Saved on this phone. It sends by itself when there is signal." |
| A status this app does not know | No card and no button, as today |

- [ ] **Step 1:** Failing tests, one per row of the table. Also:
  - `AttendanceStatus.abandoned` finds neither "Your day is finished" nor "Total".
  - A server refusal still shows no Time In button; no signal still shows it.
  - Things to do keeps its red count, five rows then "Show N more"; caught up says "Nothing to do right now" and "You are all caught up."
  - An OJT intern sees no Things to do and no shortcuts.
  - The small phone shows all four states with no overflow.
- [ ] **Step 2:** Run `flutter test test/attendance/home test/home test/ui`. Expected: the new tests fail.
- [ ] **Step 3:** Implement, and change the old tests that look for "NEEDS YOU", "Saved", "Day complete" or the old order.
- [ ] **Step 4:** Same command. Expected: pass.

### Task 4: Home, This week

**Files:** Create `lib/attendance/domain/week_card.dart`, `lib/attendance/home/week_card.dart`, `test/attendance/domain/week_card_test.dart`. Modify `home_screen.dart`, `test/attendance/home/reward_strip_test.dart`.

**Interfaces (Produces):**
- `enum WeekDot { onTime, worked, late, missing, unverified, closed, today, ahead, none }`
- `class WeekCardView { String? title; String? line; String? note; int? houseParts; List<({String label, WeekDot dot, bool isToday})> days; }`
- `WeekCardView weekCardView({required List<WeekDayCell> week, required List<RewardCell> reward, required RewardSummary? summary, required bool unavailable, required double? amount, required bool showReward})`

Rules, first match wins:

| Case | Title | Line |
|---|---|---|
| `showReward` false, or the reward not read yet | none | none (circles only, from `week`) |
| `unavailable` | none | "Needs signal to check the weekly reward." |
| `requiredDays == 0` | none | "No reward days this week." |
| won | "5 of 5 days on time" | "You get the weekly reward." or, with an amount, "You get the weekly reward: ₱500." |
| lost | "3 of 5 days on time" | "No weekly reward this week." |
| still open | "3 of 5 days on time" | "Be on time today and Friday to get the weekly reward." (the pending days: "today", "on Friday", "today and Friday", "today, Thursday and Friday") |
| open, no day pending | "4 of 5 days on time" | "The office is still checking this week." |

The second number in the title is `requiredDays`. `houseParts` = on-time days + closed days (at most 5); null whenever the title is null. `note` = `rewardUnverifiedNote` (moved here, same words) when a day is not verified. Labels are Mon to Sat, and "Today".

- [ ] **Step 1:** Failing tests, one per row, plus: four required days all on time and one closed day give `houseParts == 5`; a lost week with an amount set contains no "₱" anywhere; one not verified day gives `WeekDot.unverified` and the note; Saturday is only ever `worked`, `today`, `ahead` or `none`.
- [ ] **Step 2:** Run `flutter test test/attendance/domain/week_card_test.dart test/attendance/home`. Expected: fail.
- [ ] **Step 3:** Implement the function, then the card in place of the two strips. "See all days" opens History. Each circle has a spoken label, for example "Tuesday, late".
- [ ] **Step 4:** Same command. Expected: pass.

### Task 5: My Work

**Files:** Modify `lib/workplan/ui/my_work_screen.dart`, `task_card.dart`, `progress_widgets.dart`, `task_sheet.dart`, `workplan_copy.dart`, `workplan_services.dart`, `lib/workplan/domain/wp_progress.dart`, `lib/home/needs_you.dart`, `lib/main.dart` and their tests. Delete `lib/workplan/data/wp_hint_store.dart` (the swipe and its hint are gone). Create `test/workplan/ui/my_work_small_phone_test.dart`.

**Interfaces (Produces):** `enum CardAction { read, check, start, progress, problem, finished }` and `List<CardAction> cardActions(WpEntry e, String today)` in `task_card.dart`. `TaskCard({required entry, required today, required VoidCallback onOpen, required ValueChanged<TaskForm> onReport})`.

| Task | Buttons |
|---|---|
| Not in the Today group | none; a tap on the card opens the task, where every action it has today stays |
| To read | **Read the task** |
| A leader's check | **Check the work** |
| Responsible, not started | **Start the task**, Problem |
| Responsible, started | Progress, Problem, **Finished** |
| Helper | Problem |

Read, Check and Start open the task; Progress, Problem and Finished open that form. The Next line shows when `cardActions` has none of read, check, start or progress, and always while something is waiting to send. New words for it: a later task "Nothing to do yet"; a blocked one "Waiting. The office is on it."; finished "Finished. The office checks it next."; approved "Approved by the office". The no-signal, not-accepted and "saved on this phone" notices and both empty messages stay as they are. "Upcoming" becomes "Later". Meeting notes, then My proposals for a leader, become rows under the tasks (keys `open-notes`, `open-proposals`). The four count tiles keep the keys `chip-*`.

- [ ] **Step 1:** Failing tests: one per row of the table and one per new line of words; a blocked, started task has no Finished button; a late task shows "Late" in `WmColors.danger`; tapping Finished opens the form and the fake API has no call; a started task with a progress report still on the phone shows both its buttons and "Saved on this phone · sends when there is signal"; "Reported done" and "Report done" are found nowhere in the sheet, the card or Home; the small phone shows Today, Later, Waiting and Done, and the four step names, with no overflow.
- [ ] **Step 2:** Run `flutter test test/workplan test/home`. Expected: fail.
- [ ] **Step 3:** Implement. The words of D6: step, status, sheet button and form title "Finished"; send button "Send to the office"; Home's row "Finished · check the work"; next line "Next: tap Finished when the work is done".
- [ ] **Step 4:** Run `flutter test test/workplan test/home test/ui`. Expected: pass.

### Task 6: History

**Files:** Modify `lib/attendance/data/attendance_api.dart`, `attendance_repository.dart`, `lib/attendance/domain/history.dart`, `lib/attendance/history/history_controller.dart`, `history_screen.dart`, `day_sheet.dart`, `lib/attendance/home/home_controller.dart`, `lib/widget/widget_aware_attendance.dart`, `lib/ui/home_shell.dart`, `test/attendance/fakes.dart` and their tests. Create `lib/attendance/history/month_calendar.dart`, `test/attendance/history/history_small_phone_test.dart`.

**Interfaces (Produces):**
- `class HistoryAnswer { final List<AttendanceRecord> records; final bool fromServer; }`; `AttendanceApi.history(from, to)` returns `Future<HistoryAnswer>` (`AttendanceRemote.history` keeps its list)
- `List<DateTime> missingDays({required List<HistoryDay> days, required DateTime today, required bool fromServer})` in `history.dart`, following D4
- `HistoryController.fromServer`, `HistoryController.missing`
- `HistoryScreen` gains `final bool markMissing` (false for an OJT intern)
- `MonthCalendar({required DateTime today, required List<HistoryDay> days, required List<DateTime> missing, required ValueChanged<HistoryDay> onOpen})`

- [ ] **Step 1:** Failing tests:
  - `missingDays`: a missed Tuesday between two worked days is found; Sundays, today and days before the first record are not; with `fromServer: false` the list is empty.
  - The repository gives `fromServer: false` when the server cannot be reached and the phone has some days.
  - Month without signal: no red day, and "No signal. Showing only the days saved on this phone."
  - Month with one missed day: "Tuesday, 6 October has no record." and "Did you work that day? Tell the office."; with three: "3 days have no record: 6, 9 and 12 October." and "Did you work those days? Tell the office."
  - Week without signal: a gap says "Not on this phone"; with signal it says "No record".
  - `markMissing: false`: no red day and no note.
  - Tapping a worked calendar day opens its sheet; a day with no record opens nothing.
  - Day sheet: "You worked 9h 15m"; an open day keeps its Working, Not closed or Not sent yet pill and has no such line; with extra photos, `timeOutPhotoPath` sits on the Time Out card and the rest under "Photos of your work"; a day with one Time Out photo has no such row.
  - The small phone shows the week, the month and the sheet with no overflow.
- [ ] **Step 2:** Run `flutter test test/attendance`. Expected: fail.
- [ ] **Step 3:** Implement. Week shows date block, In, Out, hours and a chevron, as drawn; Month shows the calendar in place of the list. Both keep the days worked and total hours. An empty Sunday is left out of the week list.
- [ ] **Step 4:** Run `flutter test test/attendance test/widget test/ui`. Expected: pass.

### Task 7: Profile

**Files:** Modify `lib/profile/profile_screen.dart`, `test/profile/profile_screen_test.dart`. Create `test/profile/profile_small_phone_test.dart`.

**Interfaces:** `ProfileScreen` and its keys stay. The buyer's app uses this screen too.

- [ ] **Step 1:** Failing tests: the ID card shows the company, initials, name, position and `W-0042`; a worker with no position or number shows no empty chip; a buyer shows "Buyer", no number, no My things and no Terms; My things and My account have today's rows in today's order; Phone alerts shows "On", or "Off" with "Tap to turn on"; Terms shows "You agreed on 12 Aug 2026"; Log out and "WorkMate version 0.26.0" are shown; a long name wraps and the small phone has no overflow.
- [ ] **Step 2:** Run `flutter test test/profile`. Expected: fail.
- [ ] **Step 3:** Implement with `WmCard` and `WmRow`.
- [ ] **Step 4:** Run `flutter test test/profile test/purchasing test/ui`. Expected: pass.

### Task 8: Full checks

- [ ] **Step 1:** Version `0.26.0+1043`; README: one paragraph on the five screens and `wm_look.dart`.
- [ ] **Step 2:** Pictures of every state at 390 x 844 and at 360 x 640 with letters 1.3, beside the drawing. Look at each by eye and fix what differs from the drawing or the Decisions.
- [ ] **Step 3:** The whole `flutter test` (today's 1,999 plus the new ones), `dart analyze` with no issues, and a release build under 50 MB. Back up any unpublished APK first and put it back.
- [ ] **Step 4:** A fresh reviewer reads the branch against this plan. Fix what is serious, then run Step 3 again.
- [ ] **Step 5:** Show the owner the pictures. A test app on the owner's phone and publishing are separate, each on its own yes: 0.24.0 first, then 0.25.0, then this.
