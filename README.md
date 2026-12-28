# Budget

An offline Android budget app for personal and small business use, built in Flutter.
All data stays in a SQLite database on the phone.

- `lib/core`: dates, money, VAT, budget and report calculations, and reading CSV, Excel and ODS files, with no screens or storage
- `lib/data`: the database
- `lib/state`: the open profile, saving changes, import, backup, and the PIN and fingerprint lock
- `lib/ui`: the screens
- `android/.../MainActivity.kt`: draws the PDF report, saves and opens files, and hides the app in recent apps

## Set up

You need:

- [Flutter](https://docs.flutter.dev/install) 3.50.4, the version this was built with
- Java 17
- The Android SDK with platform 36, build tools 36.0.0 and platform tools

Run `flutter doctor` to check them. On the computer where the app was first built, these are
in the `tools` folder beside this one, and this puts them on the PATH of the current shell:

```bash
. ../tools/env.sh
```

## Build

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

The install file is `build/app/outputs/flutter-apk/app-release.apk`. Leave out
`--target-platform` for a larger file that also runs on older phones and emulators.

## Install on a phone

Turn on **USB debugging** in the phone's developer options (and **Install via USB** on a
Xiaomi phone), connect the cable, then update the app in place:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Never uninstall the app to get past a failed update, because that deletes its data.

## Rules for every change

- **Version:** raise `version` in `pubspec.yaml`, both the name and the number after `+`, for
  every build you install. Add it to `CHANGELOG.md`.
- **Signing key:** builds are signed with the Android debug key of the computer that makes them,
  `~/.android/debug.keystore`. A phone only accepts an update signed with the same key, so back
  the key up and copy it to any other computer you build on. Never commit it. A Google Play
  release needs its own key, and moving to it means a backup, an uninstall and a restore.
- **Stored names:** category icon names, colour positions and theme keys are in the database, so
  only ever add to them.
- **Database:** when it changes, raise `_version` in `lib/data/database.dart` and add a step to
  `_upgrade`. Backups from older versions must still restore.
- **Test data:** the files in `test/fixtures` are made up. Keep real exports out of the project.
