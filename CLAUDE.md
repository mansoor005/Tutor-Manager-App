# Tutor Manager: Complete Build Specification

> **For Mansoor (Hinglish note):** Is file ko apne Flutter project ke root folder mein `CLAUDE.md` naam se rakh do. Claude Code har session ke shuru mein `CLAUDE.md` khud padhta hai. Phir Claude Code ko neeche "Kickoff prompt" wala message do. Yeh file batati hai app kya hai, kis ke liye hai, har screen, har rule, database, ads, testing, aur Play Store tak sab kuch. Claude Code ko phase by phase kaam karne do aur har phase ke baad app phone pe chala kar check karo.

---

## 0. Kickoff prompt (paste this into Claude Code)

```
Read CLAUDE.md fully. It is the complete spec for "Tutor Manager", a Flutter
Android app. Build it phase by phase exactly as described in section 14
("Build plan"). After each phase:
  1. run `flutter analyze` and fix every error and warning,
  2. run `flutter test` and make sure all tests pass,
  3. tell me what to check on my phone with `flutter run`,
  4. wait for my "ok" before starting the next phase.
Do not add features or packages that are not in the spec without asking me.
If something in the spec is unclear or seems wrong, ask me before guessing.
```

---

## 1. Product summary

**Name:** Tutor Manager (Play Store title: "Tutor Manager: Students & Fees")
**Company:** Codedway
**Platform:** Android first (Flutter, so iOS is possible later)
**Package / application id:** `com.codedway.tutor_manager` (permanent, never change)
**Monetisation:** free app with one AdMob banner. v1.1 adds a one-time "Remove Ads / Pro" purchase.

**One-line pitch:** a simple, private, offline app for private tutors to track students, classes, fees, payments and dues, and send fee reminders on WhatsApp.

### 1.1 The problem
Private tutors (home tutors, academy teachers, music, Quran, language, exam coaching) track students in notebooks, WhatsApp chats or spreadsheets. They forget who attended, who paid, and how much is pending. Asking for fees is awkward.

### 1.2 Target users (worldwide)
- Pakistan / India: huge home-tuition and academy culture, monthly fees, WhatsApp-first
- US / UK / Canada / Australia / UAE: private tutors (SAT, GCSE, A Levels, music, languages), often per-class fees
- Users are adults (18+). The app is NOT for children.

### 1.3 Why users will pick this app (product principles)
Research on app reviews shows most 1-star reviews are about crashes, data loss, and aggressive paywalls/ads, not missing features. So:
1. **Never lose data.** Local SQLite, transactions, backup/restore, Android auto-backup.
2. **Never crash.** Defensive parsing, no force-unwraps on user data, every async call wrapped where it can fail.
3. **Honest monetisation.** One small banner. No pop-up/interstitial ads. No sign-up. No artificial limits on students.
4. **Private.** No server, no account. Data never leaves the phone unless the user shares a backup.
5. **Fast daily use.** The main action (mark today's class attended) is ONE tap.
6. **Works for any country.** Any currency symbol, any phone format, English UI.

---

## 2. Tech stack

| Area | Choice | Notes |
|---|---|---|
| Framework | Flutter (latest stable), Dart 3.4+ | Material 3 |
| State | `provider` (one `ChangeNotifier` called `AppState`) | Data set is small, keep everything in memory |
| Database | `sqflite` + `path` | Local SQLite file `tutor_manager.db` |
| Dates/numbers | `intl` | Always use `en_US` locale for formatting |
| Ads | `google_mobile_ads` | Banner only, plus UMP consent (GDPR) |
| Links | `url_launcher` | WhatsApp, SMS, phone call, privacy policy |
| Backup export | `share_plus` + `path_provider` | Share a JSON file |
| Backup import | `file_picker` | Pick the JSON file |
| Lints | `flutter_lints` | Zero analyzer warnings is the goal |

**Rules for Claude Code:**
- Use `flutter pub add <package>` to get the latest compatible versions, then use the current API of each package (check the package's pub.dev page if unsure; APIs of `share_plus` and `file_picker` change between major versions).
- Do NOT add other packages (no charts library, no GetX/Bloc/Riverpod, no Firebase, no shared_preferences) unless asked. Settings live in the SQLite `settings` table.
- Avoid deprecated Flutter APIs. Prefer `SegmentedButton`, `ChoiceChip`, `FilterChip` over `Radio`/`DropdownButtonFormField`.

---

## 3. Folder structure

```
lib/
  main.dart                     app start, theme, Provider
  data/
    database.dart               open DB, schema, migrations
    app_state.dart              AppState (ChangeNotifier): load, CRUD, settings, backup
  models/
    student.dart                Student, FeeType
    records.dart                Lesson, LessonStatus, FeeCharge, Payment, payment methods
  logic/                        PURE DART ONLY (no Flutter imports) so it is unit-testable
    billing.dart                charges, totals, ledger, month report
    reminder.dart               message template, phone normalisation, WhatsApp/SMS links
  utils/
    dates.dart                  "yyyy-MM-dd" / "yyyy-MM" helpers
    format.dart                 money, dates, time, amount parsing
  services/
    ads.dart                    AdIds, AdsService (consent + init), BannerAdWidget
  widgets/
    common.dart                 confirm dialog, snackbar, student picker, avatar, chips, cards
    actions.dart                payment sheet, class sheets, reminders, call
  screens/
    home_shell.dart             bottom navigation + banner + SettingsAction
    today_screen.dart
    students_screen.dart
    student_form_screen.dart
    student_detail_screen.dart
    payments_screen.dart
    reports_screen.dart
    settings_screen.dart
test/
  logic_test.dart               unit tests for logic/, utils/
  widget_test.dart              replaces the default counter test
```

---

## 4. Data model

### 4.1 Storage conventions
- Dates are stored as TEXT `"yyyy-MM-dd"`, months as TEXT `"yyyy-MM"`. No timezones. Text compares correctly for sorting and ranges.
- Money is REAL (double). Display with up to 2 decimals.
- Booleans are INTEGER 0/1.
- Foreign keys ON (`PRAGMA foreign_keys = ON` in `onConfigure`) with `ON DELETE CASCADE`.

### 4.2 SQLite schema (version 1)

```sql
CREATE TABLE students(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  phone TEXT NOT NULL DEFAULT '',          -- as typed by tutor (student or parent)
  subject TEXT NOT NULL DEFAULT '',
  fee_type TEXT NOT NULL,                  -- 'monthly' | 'perLesson'
  fee_amount REAL NOT NULL DEFAULT 0,      -- per month or per class
  schedule_days TEXT NOT NULL DEFAULT '',  -- "1,3,5" (DateTime.weekday, 1=Mon..7=Sun)
  schedule_time TEXT,                      -- "HH:mm" or NULL
  lesson_minutes INTEGER NOT NULL DEFAULT 60,
  start_date TEXT NOT NULL,                -- "yyyy-MM-dd"
  bill_from TEXT NOT NULL,                 -- "yyyy-MM", first month monthly fees are charged
  active INTEGER NOT NULL DEFAULT 1,       -- 0 = archived
  notes TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL DEFAULT ''
);

CREATE TABLE lessons(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  date TEXT NOT NULL,                      -- "yyyy-MM-dd"
  minutes INTEGER NOT NULL DEFAULT 60,
  status TEXT NOT NULL,                    -- 'attended' | 'absent' | 'cancelled'
  charge REAL NOT NULL DEFAULT 0,          -- amount this class adds to dues (frozen at log time)
  note TEXT NOT NULL DEFAULT ''
);

CREATE TABLE fees(                         -- monthly fee charges
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  month TEXT NOT NULL,                     -- "yyyy-MM"
  amount REAL NOT NULL,
  waived INTEGER NOT NULL DEFAULT 0,       -- 1 = shown in history but not counted
  UNIQUE(student_id, month)
);

CREATE TABLE payments(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  amount REAL NOT NULL,
  date TEXT NOT NULL,                      -- "yyyy-MM-dd"
  method TEXT NOT NULL DEFAULT 'cash',     -- 'cash' | 'bank' | 'online' | 'other'
  note TEXT NOT NULL DEFAULT ''
);

CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);

CREATE INDEX idx_lessons_student ON lessons(student_id);
CREATE INDEX idx_lessons_date ON lessons(date);
CREATE INDEX idx_payments_student ON payments(student_id);
```

Future schema changes must bump the DB version and add an `onUpgrade` migration. Never drop user data.

### 4.3 Dart models
Each model has: `const` constructor, `toMap()` (omit `id` when null), `factory fromMap()` that tolerates missing columns with sensible defaults (needed for importing older backups).

- `enum FeeType { perLesson, monthly }` with string mapping `'perLesson' | 'monthly'`.
- `enum LessonStatus { attended, absent, cancelled }` with labels "Attended", "Absent", "Cancelled".
- `Student.copyWith(...)` must support clearing `scheduleTime` (use a `clearScheduleTime` bool).
- `Student.hasClassOn(int weekday)`.
- `FeeCharge.effectiveAmount` = `waived ? 0 : amount`.
- Payment methods list: `cash, bank, online, other` with labels "Cash", "Bank transfer", "Online / wallet", "Other".

### 4.4 Settings keys

| Key | Default | Meaning |
|---|---|---|
| `tutor_name` | `''` | Used in reminders and greeting ("Hi, Ahmed") |
| `currency_symbol` | `'Rs'` | Any text: Rs, $, £, €, ₹, AED, SAR, C$, A$, Tk, or custom |
| `country_code` | `'92'` | Calling code used to convert local numbers for WhatsApp |
| `reminder_template` | see 6.1 | Empty value falls back to default |

---

## 5. Billing rules (the heart of the app)

All of this lives in `logic/billing.dart` as pure functions and is unit tested.

### 5.1 Two fee types
- **Monthly:** a fee charge row is created for every month from `bill_from` to the current month (inclusive) while the student is active.
- **Per class (perLesson):** each class marked **attended** adds `fee_amount` to dues. Absent and cancelled classes add 0.

### 5.2 Lesson charge
```
lessonCharge(student, status):
  if status != attended -> 0
  if student.feeType != perLesson -> 0
  return student.feeAmount
```
The charge is **saved on the lesson row** when logged, so changing the fee later does not change history. When a lesson's status is changed, recalculate its charge with the student's current fee.

### 5.3 Monthly fee generation (`ensureMonthlyFees`)
- Runs on app load, after adding/editing/archiving/restoring a student, after import, and when the app resumes from background (a new month may have started).
- For each active monthly student: for each month in `monthsInRange(bill_from, currentMonth)`, insert `{student_id, month, amount: fee_amount}` with `ConflictAlgorithm.ignore` (UNIQUE index prevents duplicates). Use one batch.
- Archived and per-class students get no new charges.

### 5.4 Balance
```
charged = sum(lesson.charge) + sum(fee.effectiveAmount)
paid    = sum(payment.amount)
balance = charged - paid
balance > 0  -> "Due X"      (red)
balance < 0  -> "Advance X"  (tertiary colour)
|balance| < 0.01 -> "Clear"
```
`totalPending` = sum of positive balances across students. Compute a `Map<studentId, Totals>` once per reload.

### 5.5 Edit rules (in `AppState.updateStudent(old, edited)`)
1. **perLesson -> monthly:** `bill_from = max(startMonth, currentMonth)` (do not back-charge old months).
2. **Start date changed** (and not case 1): `bill_from = month of new start date`; delete fee rows with `month < bill_from`; missing earlier months are created by `ensureMonthlyFees`.
3. **Monthly fee amount changed:** update fee rows with `month >= currentMonth` to the new amount. Past months keep the old amount.
4. **monthly -> perLesson:** keep existing fee rows (tutor can waive the current month manually); no new monthly charges.
Do the update + fee changes in one DB transaction.

### 5.6 Archive / restore
- Archive: `active = 0`. Hidden from Today, no new monthly fees, history kept.
- Restore: `active = 1` and, for monthly students, if `bill_from < currentMonth` set `bill_from = currentMonth` so the months they were away are not charged.

### 5.7 Waive a month
Tapping a monthly fee row in history asks "Waive this month?" and toggles `waived`. Waived rows stay visible with a line-through amount and are not counted. (Never delete fee rows to waive, because `ensureMonthlyFees` would recreate them.)

### 5.8 Ledger (student history)
Combine lessons, fees (date = `month-01`) and payments for one student, sort newest first. Same date: payments above charges.

### 5.9 Month report
For a month (and optionally one student): `collected` (payments dated in that month), `earned` (lesson charges + effective fees of that month), `classesTaught` (attended count), `minutesTaught` (attended minutes), `hoursTaught = minutes / 60`.

---

## 6. Reminders and phone numbers (`logic/reminder.dart`)

### 6.1 Template
Default:
```
Hi {student}, this is a friendly reminder that tuition fees of {amount} are pending. Thank you! - {tutor}
```
Placeholders: `{student}`, `{amount}` (formatted with currency), `{tutor}` (if empty, use "Your tutor"). Result is trimmed.

### 6.2 Phone normalisation `normalizePhone(raw, countryCode) -> String?`
Returns international digits without "+", or null.
1. Empty/whitespace -> null. Strip all non-digits; if nothing left -> null.
2. Raw started with "+" -> return digits as is.
3. Digits start with "00" -> drop the "00".
4. Digits start with "0" and country code set -> country code + digits without the leading 0.
5. Digits already start with country code and length > 10 -> return as is.
6. Otherwise, if country code set -> country code + digits. Else digits.

Required test cases:
| Input | Code | Output |
|---|---|---|
| `0300-1234567` | 92 | `923001234567` |
| `+44 7911 123456` | 92 | `447911123456` |
| `00971501234567` | 92 | `971501234567` |
| `(212) 555-1234` | 1 | `12125551234` |
| `923001234567` | 92 | `923001234567` |
| `"  "` | 92 | null |

### 6.3 Links
- WhatsApp: `https://wa.me/<digits>?text=<Uri.encodeComponent(message)>`
- SMS: build by hand: `sms:+<digits>?body=<Uri.encodeComponent(message)>` (do NOT use `Uri(queryParameters:)`, it turns spaces into "+").
- Call: `tel:+<digits>`
- Open with `launchUrl(uri, mode: LaunchMode.externalApplication)`; if it returns false or throws, show a snackbar ("Could not open WhatsApp.").

---

## 7. Screens and UX

General: Material 3, seed colour `#2E5BFF`, light + dark theme, cards with elevation 0 and `surfaceContainerLow`. English UI. Every list has an empty state. Every destructive action has a confirm dialog. Lists leave bottom padding (~96 px) so the FAB never covers the last item.

### 7.1 Home shell
- Bottom `NavigationBar` with 4 tabs: **Today, Students, Payments, Reports** (inside an `IndexedStack` to keep state).
- The **banner ad sits directly above the navigation bar**, shared by all tabs. It takes no space until an ad loads.
- Every tab has its own `Scaffold` + `AppBar` with a settings icon (`SettingsAction`) that pushes the Settings screen.
- Observe app lifecycle: on resume call `refreshForNewDay()` (runs `ensureMonthlyFees` + reload).
- After the first frame, call `AdsService.instance.init()`.

### 7.2 Today screen (default tab)
- AppBar title: "Tutor Manager", or "Hi, <first name>" if tutor name is set.
- Two stat cards: **Collected in <Mon>** (this month) and **Pending fees** (total, red if > 0).
- Day bar: `<` previous day, tappable date label ("Today, 20 Nov" or "Fri, 20 Nov 2026") that opens a date picker, a "Today" button when not on today, `>` next day.
- If there are no students at all: welcome card with explanation and "Add first student" button.
- **Scheduled (n):** active students whose `schedule_days` include the selected weekday, sorted by time (no time = last). Each tile: avatar (initials), name, subtitle "Subject • 5:00 PM • 60 min".
  - Not logged yet: a tonal check button (**one tap = attended**) and a "more" button that opens a sheet to choose Attended / Absent / Cancelled.
  - Already logged: status chip(s) with icon and colour; tapping a chip opens "Mark as attended/absent/cancelled" + "Delete this class".
  - Tapping the tile opens Student detail.
- **Extra classes:** students with a class logged on that date who were not scheduled.
- FAB "Log class": pick any active student, then choose status, for the selected date.
- Colours: attended green 700, absent `colorScheme.error`, cancelled `outline`. Icons: check_circle, person_off, event_busy.

### 7.3 Students screen
- Search field (name, subject, phone).
- `SegmentedButton`: **Active | With dues | Archived**. "With dues" is sorted by highest balance first.
- Tile: avatar, name, subtitle "Subject • Rs 5,000/month • Mon, Wed, Fri", trailing balance chip.
- FAB "Add student".

### 7.4 Add / edit student form
Fields:
1. Student name * (words capitalisation, required)
2. Phone (student or parent), helper "Used for WhatsApp / SMS fee reminders"
3. Subject / class (hint "e.g. Maths, O Levels Physics, Piano")
4. Fee type `SegmentedButton`: **Monthly** (default) | **Per class**, with one-line explanation under it
5. Fee amount * (prefix currency, accepts "12,500", must be >= 0)
6. Weekly schedule: 7 `FilterChip`s Mon..Sun
7. Class time (time picker, clearable) + Minutes (1-600, default 60)
8. Start date (date picker, default today). For monthly, show: "Monthly fees are counted from <Month Year>. For an old student, pick this month so past months are not added."
9. Notes (multiline)
Save button disabled while saving. New student: `bill_from = month(start_date)`. Edit: call `updateStudent(old, edited)` (rules in 5.5).

### 7.5 Student detail
- AppBar: name, edit icon, menu with Archive/Restore and Delete.
  - Archive confirm text explains history is kept and they can be restored.
  - Delete confirm warns everything is deleted permanently and suggests Archive instead; after delete, pop the screen.
- Archived banner if archived.
- Info card: subject, fee ("Rs 5,000 per month" / "per class"), schedule line, phone, "Since <date>", notes.
- **Balance card:** title "Fees due" / "Paid in advance" / "All fees paid", big amount in matching colour, line "Total fees X • Total paid Y", buttons **Record payment**, **Remind** (only if due), **Call** (only if phone).
- Two stat cards: Classes this month, Paid this month.
- **History (n):** ledger (5.8). Lesson rows show status icon, "Class attended", date + minutes, "+ charge" if > 0, tap = lesson actions. Fee rows show "Monthly fee: November 2026", "Tap to waive" / "Waived (not charged)", amount (line-through if waived), tap = waive toggle. Payment rows show "Payment (Cash)", date + note, "- amount" in green, tap = edit/delete.
- FAB "Log class" (today) for active students.

### 7.6 Record / edit payment (bottom sheet)
- If opened without a student, first show the student picker.
- Title "Record payment" / "Edit payment", subtitle "Ali Khan • Due Rs 5,000" or "No dues".
- Amount (prefilled with current due if > 0, autofocus for new), date button (default today), method `ChoiceChip`s, note. Validation: amount > 0.
- After save: close and snackbar "Payment of Rs 5,000 saved".

### 7.7 Payments screen
- All payments newest first, grouped by month with a section header showing the month total.
- Tile: avatar, student name, "date • method • note", amount in green. Tap: Edit / Delete (with confirm).
- FAB "Record payment". Empty state explains what to do.

### 7.8 Reports screen
- Month switcher `< November 2026 >` (cannot go past current month).
- 4 stat cards: Collected, Fees earned, Classes taught, Hours taught (1 decimal).
- "Collected, last 6 months": dependency-free bar chart built from Containers (value label on top, compact like 12k / 1.2M, month short name below, min bar height 2).
- "Pending fees" with total in red, then each student with dues (highest first) with a send-reminder icon; tap opens detail.
- "By student, <Month>": students with any activity that month: classes, fees earned, paid.

### 7.9 Settings screen
Sections:
- **Profile:** Your name, Currency (sheet with chips + "Other" for custom text), Country calling code (number keyboard; helper lists Pakistan 92, USA/Canada 1, UK 44, India 91, UAE 971).
- **Fee reminders:** Reminder message (multiline editor, helper lists placeholders), Reset message to default.
- **Backup:** Export backup, Restore backup.
- **About:** "Ad privacy choices" (only when UMP says privacy options are required), Privacy policy (opens URL), version line "Version 1.0.0 • Made by Codedway".
- Text editing uses a dialog widget that owns its own `TextEditingController` (dispose in the dialog's `dispose`, not right after `showDialog` returns, to avoid "used after dispose" during the closing animation).

### 7.10 Shared reminder flow
Build message from template, normalise phone (if null: snackbar "Add a phone number for <name> first."), show a sheet with a preview card and two options: **Send on WhatsApp**, **Send as SMS**.

---

## 8. Backup format

Export: write pretty JSON to the temp directory as `tutor_manager_backup_<yyyy-MM-dd>.json` and open the share sheet (subject "Tutor Manager backup").

```json
{
  "format": "tutor_manager_backup",
  "version": 1,
  "exported_at": "2026-11-20T10:00:00.000",
  "settings": { "tutor_name": "Ahmed", "currency_symbol": "Rs" },
  "students": [ { ...students row... } ],
  "lessons":  [ ... ],
  "fees":     [ ... ],
  "payments": [ ... ]
}
```

Import:
1. Confirm dialog: "All data currently in the app will be REPLACED by the backup file. This cannot be undone."
2. Pick any file (`FileType.any`, `withData: true`); read bytes (or path as fallback), decode UTF-8.
3. Validate: valid JSON, `format == "tutor_manager_backup"`, and every row parses with the model `fromMap`. On failure show a friendly message ("This file is not a Tutor Manager backup." / "The backup file is damaged.") and change NOTHING.
4. In ONE transaction: delete lessons, fees, payments, students, settings; insert all rows (keep original ids).
5. Run `ensureMonthlyFees`, reload, snackbar "Backup restored".

Android auto-backup (default `allowBackup`) also backs up the DB to the user's Google account; mention it in the privacy policy.

---

## 9. Ads and consent (`services/ads.dart`)

- **Banner only** (`AdSize.banner`, 320x50). No interstitials, no rewarded ads in v1.
- Test IDs: banner `ca-app-pub-3940256099942544/6300978111`, app id `ca-app-pub-3940256099942544~3347511713`.
- `AdIds.banner` returns the test id when `!kReleaseMode` OR when the real id is still the placeholder. So debug builds can never show real ads.
- `AdsService.init()` (call once, after first frame, never throws):
  1. `ConsentInformation.instance.requestConsentInfoUpdate(ConsentRequestParameters(), onSuccess, onFailure)`.
  2. On success call `ConsentForm.loadAndShowConsentFormIfRequired((error) {...})`.
  3. Wait for completion with a 10 second timeout.
  4. If `await ConsentInformation.instance.canRequestAds()` then `await MobileAds.instance.initialize()` and set `ready` (a `ValueNotifier<bool>`) to true.
- `BannerAdWidget` listens to `ready`, creates one `BannerAd`, shows `SizedBox.shrink()` until loaded, disposes the ad in `dispose` and on load failure.
- Privacy options: `getPrivacyOptionsRequirementStatus()` and `ConsentForm.showPrivacyOptionsForm(...)` for the Settings entry.
- In AdMob console: create the app, a banner unit, and publish a GDPR consent message (Privacy & messaging).

**Never click your own live ads.** AdMob bans accounts for invalid clicks.

---

## 10. Android configuration

1. Create project: `flutter create --org com.codedway --platforms android tutor_manager`
2. `android/app/build.gradle.kts`: `minSdk = 24` (google_mobile_ads 9.x requires API 24; changed from 23 with Mansoor's approval).
3. `android/app/src/main/AndroidManifest.xml`:
   - `android:label="Tutor Manager"`
   - inside `<application>`:
     ```xml
     <meta-data
         android:name="com.google.android.gms.ads.APPLICATION_ID"
         android:value="ca-app-pub-3940256099942544~3347511713"/>
     ```
     (replace with the real AdMob app id before release)
   - `<queries>` (keep Flutter's PROCESS_TEXT entry) and add intents for: VIEW `https`, SENDTO `sms`, DIAL `tel`.
4. App icon: generate with Android Studio Image Asset (or `flutter_launcher_icons` only if I approve the extra dev dependency). Simple design: graduation cap + checkmark on the brand blue.
5. Release signing: upload keystore + `android/key.properties` + `signingConfigs.release` in `build.gradle.kts` (follow the official Flutter "Build and release an Android app" page). Never commit the keystore or key.properties (add both to `.gitignore`).
6. Build: `flutter build appbundle` -> `build/app/outputs/bundle/release/app-release.aab`.
7. Every Play Store update: bump `version:` build number in `pubspec.yaml` (`1.0.0+1` -> `1.0.1+2`).

---

## 11. Robustness requirements (do not skip)

- Load the DB and all data before `runApp`; show screens from in-memory lists (reload after every write, then `notifyListeners`).
- All multi-step writes (edit student + fees, import) in transactions.
- After any `await` in UI code, check `mounted` / `context.mounted` before using `context`.
- Parse user numbers with `double.tryParse(text.replaceAll(',', '').trim())`.
- `fromMap` must not crash on missing optional columns.
- If the student opened in detail no longer exists (deleted), show a "Student not found" empty state instead of crashing.
- Ads failures and consent failures are logged with `debugPrint` and never shown as errors to the user.
- `flutter analyze` must report no errors or warnings.

---

## 12. Tests (`test/logic_test.dart`)

Pure logic must be covered. Minimum cases:

**dates:** `monthsInRange('2025-11','2026-02')` = 4 months across the year; start after end = empty; `addMonths('2026-01',-1)='2025-12'`, `addMonths('2026-12',1)='2027-01'`; `ymd` pads to `2026-03-07`.

**billing:**
- `lessonCharge`: attended per-class = fee; absent/cancelled = 0; monthly student = 0.
- `monthsToCharge`: monthly from 2026-09 at 2026-11 = 3 months; per-class = none; archived = none.
- totals: lessons 1000 + 0, fees 5000 + 5000 waived, payment 2500 -> charged 6000, paid 2500, balance 3500; another student's 700 kept separate.
- month report: only attended classes counted, minutes summed, other months ignored.
- ledger order: newest first, same-day payment before lesson.

**reminder:** all phone cases from 6.2, template fill with empty tutor -> "Your tutor", WhatsApp link encodes "a b&c" as `a%20b%26c`.

**format:** `money(12500,'Rs')='Rs 12,500'`, `money(40.5,'$')='$ 40.5'`, `money(-300,'£')='-£ 300'`, `parseAmount(' 12,500 ')=12500`, `parseAmount('abc')=null`.

Replace the default `test/widget_test.dart` (counter test) with a trivial passing test, because the default one references a `MyApp` that does not exist.

### 12.1 Manual test checklist (on a real phone)
- [ ] Add 1 monthly + 1 per-class student scheduled today
- [ ] One tap marks attended; per-class dues increase by the fee
- [ ] Change a class to absent; dues go back down
- [ ] Record a payment; dues go down; payment appears in Payments tab under the right month
- [ ] Waive a monthly fee; balance updates; amount shows line-through
- [ ] Remind opens WhatsApp with the right number and message
- [ ] Archive a student: disappears from Today; restore next month does not charge the gap
- [ ] Edit monthly fee: only current month changes
- [ ] Export backup, delete a student, restore backup: student is back
- [ ] Rotate phone, dark mode, large font: nothing overflows
- [ ] Turn off internet: app works fully, banner just hides

---

## 13. Play Store, privacy, compliance

**Listing**
- Title (max 30): `Tutor Manager: Students & Fees`
- Short (max 80): `Track tuition classes, fees and payments. Send fee reminders on WhatsApp.`
- Full description: what you can do (bullets matching the features), who it is for (home tutors, academy, music, Quran, language, SAT / O Levels / A Levels / IELTS coaching), private by design (no sign-up, data on phone, offline), "Free with a small banner ad."
- Screenshots: Today, Student detail with dues, Reports chart, Reminder sheet, Students "With dues". Realistic sample names.

**App content answers**
- Ads: Yes. Advertising ID: Yes.
- Target audience: 18+ only (avoid Families policy).
- Content rating: utility, should be Everyone.
- Financial features: the app is a notebook, it does not move money, lend, or connect to banks -> "My app doesn't provide any financial features" (re-check wording at submission time).
- Data safety: the app itself sends nothing; declare what the Google Mobile Ads SDK collects (approximate location, device/advertising IDs, app interactions, diagnostics) for advertising; encrypted in transit; student data NOT collected. Cross-check with Google's "Google Mobile Ads SDK data disclosure" page.
- Privacy policy: host a page (Codedway website or Google Sites) and set `privacyPolicyUrl` in `settings_screen.dart`. Content: data stays on device; Android backup note; share/export is user-initiated; reminders only open WhatsApp/SMS; AdMob data use with link to Google's partner policy; consent for UK/EEA; not for children under 13; delete by uninstalling; contact email.

**Legal guardrails (Pakistan PECA and Google Play)**
- The app never handles money, never offers loans, never uses words like "loan" for features.
- No bulk messaging: reminders are one at a time and sent by the user from WhatsApp/SMS themselves.
- No data leaves the device without the user's action.

**Personal developer account:** closed test with at least 12 testers opted in for 14 continuous days before production access. Recruit 15-20 testers to be safe.

---

## 14. Build plan (phases for Claude Code)

Each phase ends with `flutter analyze` clean, `flutter test` passing, and a short "what to check on the phone" list. Wait for approval between phases.

**Phase 1: Foundation**
pubspec + lints, `utils/dates.dart`, `utils/format.dart`, models, `logic/billing.dart`, `logic/reminder.dart`, full `test/logic_test.dart`. No UI yet besides the default app. Goal: all logic tests pass.

**Phase 2: Database + state**
`data/database.dart` (schema v1), `data/app_state.dart` with load, settings, ensureMonthlyFees, student CRUD with edit rules, archive/restore, lessons, fee waive, payments. `main.dart` loads state before `runApp`, theme, Provider.

**Phase 3: Students**
Home shell (4 tabs, placeholders for the rest), Students screen, Add/Edit form, Student detail (info, balance card, history, archive/delete), common widgets.

**Phase 4: Daily use**
Today screen, class logging sheets, lesson actions, payment sheet, Payments screen.

**Phase 5: Reminders + Reports + Settings**
Reminder flow (WhatsApp/SMS/call), Reports screen with bar chart, Settings screen with all options, backup export/import.

**Phase 6: Ads + Android config**
AdsService with consent, BannerAdWidget above nav bar, AndroidManifest changes, minSdk 24, app label, icon.

**Phase 7: Polish + release prep**
Empty states, dark mode check, overflow check with large fonts, `.gitignore` for keys, release signing setup, `flutter build appbundle`, privacy policy text, listing text.

---

## 15. Roadmap after v1 (do NOT build unless asked)

**v1.1 (monetisation)**
- One-time in-app purchase "Tutor Manager Pro" (`in_app_purchase` package): removes the banner, unlocks PDF fee receipts/invoices and monthly statement PDFs. Restore purchases button. No feature limits on the free version.
- Local notification before each scheduled class (`flutter_local_notifications`, respect Android 13+ notification permission and exact-alarm rules).

**v1.2**
- Urdu / Hindi / Arabic UI (RTL support), group classes (one class, many students), parent name field, multiple tutors per academy (later, needs sync).

**Never**
- Collecting student data on a server without a full privacy review.
- Loan, lending, or payment processing features.
