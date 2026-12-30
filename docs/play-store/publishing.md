# Publishing on Google Play

Play Console's wording and menu order can change. The answers below fit version 1.3.0. Check them
again if the app ever gains internet access, ads, accounts or payments.

## 1. Before you start

1. Back up the upload key and its password file somewhere other than this computer.
2. Commit and push, so that the privacy policy opens without signing in:
   `https://github.com/sgrsaga/Expense-and-Budget-Management/blob/main/docs/privacy-policy.md`

## 2. Create the app

Choose **Create app**, then:

| Field | Answer |
|---|---|
| App name | Budget Cooler: Expense Tracker |
| Default language | English (United States) |
| App or game | App |
| Free or paid | Free. A free app can't be made paid later |

## 3. App content

| Section | Answer |
|---|---|
| Privacy policy | The address above |
| Ads | No ads |
| App access | All functionality is available without special access |
| Content rating | Category: utility, productivity, communication or other. Answer No to violence, sexual content, gambling, user interaction and sharing location |
| Target audience | 18 and over |
| Data safety | Does the app collect or share any of the required user data types? **No** |
| Advertising ID | No |
| Government app | No |
| Financial features | My app doesn't provide any financial features. If the list has an option for budgeting or expense tracking, choose that instead |
| Health | No health features |
| Exact alarms, if asked | The app uses `SCHEDULE_EXACT_ALARM`, for reminders the user sets for a chosen time. It does not use `USE_EXACT_ALARM` |

## 4. Store listing

Copy the texts and pictures from [listing.md](listing.md). Category: **Finance**. Add a contact email.
It is shown publicly.

## 5. Internal test

1. Go to **Testing > Internal testing**, and create a release.
2. Accept **Play App Signing**, then upload the bundle with the
   newest version in its name, such as `budget-cooler-1.3.0-15.aab`.
3. Add your own address as a tester and open the link on your phone.
4. A copy installed over USB has a different signature. Back up in the app, uninstall that copy,
   install from Google Play and restore.

## 6. Closed test

Personal developer accounts created after 13 November 2023 need at least **12 testers who stay opted
in for 14 days in a row** before they can apply for production. Go to **Testing > Closed testing**,
add the testers' addresses and send them the link. Organisation accounts can skip this.

## 7. Production

Apply for production access on the dashboard if asked, then create a production release from the
tested bundle, choose the countries and send it for review.

## Every later update

Raise `version` in `pubspec.yaml`, including the number after `+`. Google Play refuses a number that
has been used before.
