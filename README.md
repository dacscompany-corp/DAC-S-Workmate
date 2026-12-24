# DAC'S WorkMate

Worker app for Attendance, Material Requests and Tools. By Dacs Building Design Services.
Flutter/Dart, Android only. Backend: the shared DAC's Supabase project (`hqbgduyonlbbsvjuapre`).
Design and rules: `Dacs Web/docs/superpowers/specs/2026-09-29-unified-worker-app-design.md`.

## Build

- JDK 21: `flutter config --jdk-dir "C:\Program Files\Eclipse Adoptium\jdk-21.0.12.101-hotspot"`
- Tests: `flutter test`
- Debug APK (`com.dacs.workmate.debug`, installs beside the real app): `flutter build apk --debug`
- Release APK: `flutter build apk --release` — ONE universal APK. Never split it per ABI: that rewrites
  versionCode per ABI and the server then refuses those phones.

## The main screens (Design 1, 24 Dec 2026)

Log in, Home, My Work, History and Profile share one look: `lib/ui/wm_look.dart` holds their letter sizes, white card,
picture tile, row, pill and note box. Change a size there, not on a screen. The drawing is
`docs/design/main-screens-design-1/`. Every one of them must fit a 360 x 640 phone with letters at 1.3
(`test/ui/small_phone.dart`, and the `*_small_phone_test.dart` files). Sign up is not in the app yet.

## Attendance (Stage 0C)

Time In and Time Out live in WorkMate: the four-step flow (project, photo, check, describe), Home and History,
with the same rules and words as DACS Attendance.

- Camera and location permission are asked for together at the photo step. A refused location refuses the
  Time In with an Open Settings button; Location switched off refuses it with a button to the phone's
  Location switch.
- Photos are taken in the app only (no gallery), front camera by default, filed mirrored as previewed, with
  the project, date and time burned in.
- Time Out takes 3 to 6 photos of the work and a note, no face photo (0119). Someone whose position is not a trade
  (Helper, Laborer, Worker, Team Leader, or none) also taps the type of work (`work_type.dart`, 0149); it puts their
  photos under the right heading in the owner's morning report. Not asked at an Office. It works without signal: the
  answer waits on the phone with the Time Out. `test/fixtures/work_type_positions.json` is a copy of Dacs Web's
  `tests/fixtures/work-type-positions.json`: change both together.
- A Time In made with no signal says "Not sent yet" and sends itself when signal returns, even after the app
  is closed.

## Phone alerts (0147)

Design: `Dacs Web/docs/superpowers/specs/2026-12-22-workmate-phone-alerts-design.md`. The office turns them on per
worker in Dacs Web → Users → Navigator.

- Reminders (Time In, Time Out) are made by the phone itself and need no signal and no Google account.
- News (tasks, requests) comes through Firebase and needs `android/app/google-services.json` from the company's
  Firebase project, with both `com.dacs.workmate` and `com.dacs.workmate.debug` in it. Without the file the app still
  builds; news is then off. **Check the file is there before building a release.**
- That file is not in git, because this repo is public. To get it again: Firebase console, project DACS WorkMate →
  Project settings → Your apps → `google-services.json`.
- The project's private key belongs only in Supabase's secrets (`FIREBASE_SERVICE_ACCOUNT`), never in this repo.
- To check a phone: Profile → Phone alerts → Send a test alert.

## Release rules

- Bump `version:` in `pubspec.yaml` on EVERY release. The number after `+` is the versionCode:
  it must be 1000 or higher and higher than the last published WorkMate build (server rule 0082).
- The release APK must stay under 50 MB (the `app-releases` bucket limit). It carries only the ARM
  engines (armeabi-v7a, arm64-v8a): `build.gradle.kts` excludes `lib/x86_64` (emulator-only, ~18 MB).
  0.1.0 was 31 MB. Because of this, the app does not run on x86_64 emulators; test on a real phone.
- Publish from Dacs Web → App Updates. It recognises `com.dacs.workmate` and files it under the
  WorkMate stream. Publishing makes the update REQUIRED for every WorkMate phone.

## Upload key

`android/keystore.properties` (gitignored) points at
`C:\Users\John Aerol Tapales\keystores\dacs-workmate-upload.jks`:

```
storeFile=C:/Users/John Aerol Tapales/keystores/dacs-workmate-upload.jks
storePassword=...
keyAlias=workmate-upload
keyPassword=...
```

Losing this key means no update can ever be installed over WorkMate. Back it up with the Attendance key.
A release build refuses to run without it; debug builds and tests do not need it.
