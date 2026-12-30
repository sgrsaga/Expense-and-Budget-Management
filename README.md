# Budget Cooler

An offline Android budget app for personal and small business use, built in Flutter.
All data stays on the phone. There is no account and no server, and the app has no
internet permission.

## What it does

The pictures use made-up entries.

| Budget | Add an expense | Details | Reports |
|:---:|:---:|:---:|:---:|
| ![Budget screen with a jar for each category](docs/images/budget.png) | ![Adding an expense to Groceries](docs/images/add-expense.png) | ![Spending for the month, day by day](docs/images/details.png) | ![Spending by month as a bar graph](docs/images/reports.png) |
| Each jar shows what you spent and what is left. A red border means over budget. | See what will be left in the category before you save. | Every expense in the month, by day or by category. | Compare months, and see where the money goes over time. |

| Months | Business | Import | Themes |
|:---:|:---:|:---:|:---:|
| ![List of past months with totals](docs/images/months.png) | ![Income, expenses and profit for a shop](docs/images/business.png) | ![Checking a spreadsheet before importing it](docs/images/import.png) | ![Eight themes to choose from](docs/images/themes.png) |
| Go to any past month or choose your own dates. Each month keeps its own budget. | A business profile adds income by category, profit, tax for the financial year, suppliers, customers and optional VAT. | Bring entries from another app as CSV, Excel or ODS, and check them first. | Give each profile its own colours. |

An investment profile treats budgets as targets, and its Portfolio tab compares what was put in
with what it is worth now. Values are typed in, because the app has no internet access.

Budgets are monthly unless a profile is set to a quarter, half year, year or custom dates. Months
are always what is stored, and the ledger works out the other periods from them. Categories can
be shown as jars, bars, a heat map or a pie chart.

It also has reminders for bills and other dates, a PIN and fingerprint lock, export to CSV and PDF, and backup and restore.

## Where the code is

- `lib/core`: dates, money, VAT, budget and report calculations, and reading CSV, Excel and ODS files, with no screens or storage
- `lib/data`: the database
- `lib/state`: the open profile, saving changes, import, backup, and the PIN and fingerprint lock
- `lib/ui`: the screens
- `android/.../MainActivity.kt`: draws the PDF report, saves and opens files, and hides the app in recent apps
- `android/.../Reminders.kt`: keeps the list of reminders that are due and shows them as notifications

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

For Google Play, build a bundle instead. It is saved in
`build/app/outputs/bundle/release` with its version in the name, such as
`budget-cooler-1.3.0-15.aab`, next to an identical `app-release.aab`. The texts, pictures and steps
for the store are in [docs/play-store](docs/play-store), and the privacy policy is in
[docs/privacy-policy.md](docs/privacy-policy.md).

```bash
flutter build appbundle --release
```

## Install on a phone

Turn on **USB debugging** in the phone's developer options (and **Install via USB** on a
Xiaomi phone), connect the cable, then update the app in place:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Never uninstall the app to get past a failed update, because that deletes its data.

Up to 0.6.0 the app was called Budget, with the package name `com.budgetjars.budget_app`. Android
treats Budget Cooler (`com.budgetcooler.app`) as a separate app, so make a backup in the old one and
restore it in the new one. Keep the old app until you have checked the entries.

## Rules for every change

- **Version:** raise `version` in `pubspec.yaml`, both the name and the number after `+`, for
  every build you install. Match the name in `lib/core/app_version.dart`, which the app shows,
  and add it to `CHANGELOG.md`.
- **Signing keys:** an APK is signed with the Android debug key of the computer that makes it,
  `~/.android/debug.keystore`, and a bundle for Google Play with the upload key named in
  `android/key.properties`. Back both keys up, and never commit them. A phone only accepts an
  update signed with the same key, so moving from a USB copy to the Google Play one means a
  backup, an uninstall and a restore.
- **Stored names:** category icon names, colour positions, theme keys, and the
  `BudgetView`, `Repeat`, `ProfileKind` and `HoldingKind` names are in the database, so
  only ever add to them.
- **Database:** when it changes, raise `_version` in `lib/data/database.dart` and add a step to
  `_upgrade`. Backups from older versions must still restore.
- **Test data:** the files in `test/fixtures` are made up. Keep real exports out of the project.
