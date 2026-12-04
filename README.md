# EDU Advising

A course advising app for **East Delta University**. Students, instructors, the Dean and the
Administrator use the same Android app. The account they sign in with decides which screens they see.

Built with **Flutter** and **Firebase** (Authentication and Cloud Firestore) for the CSE 464 course
project, Fall 2026.

---

## Features

**Students**
- Clearance check before advising, with links to the university's payment and deposit pages
- Regular advising: choose a section, then pick courses from that section with live seat counts
- Waitlist for full sections, with automatic promotion when a seat frees up
- Extra-course requests with a reason; can be withdrawn while still pending
- Warnings for class-time and exam-day clashes, with a "Take anyway" option
- My classes, class routine, exam routine, offer list, transcript and finance summary
- Prerequisite checker, faculty directory, notice board, notifications and an FAQ chatbot
- Application for special consideration when not cleared
- PDF export on every list screen

**Instructors and the Dean**
- Instructors manage their own courses: view rosters, enrol or drop students, approve or reject
  extra-course requests
- The Dean can act on any course, including for students who are not cleared; every such action is
  recorded in the audit log

**Administrator**
- Clearance list: give, revoke or grant special clearance; review special-consideration applications
- Advising windows (regular and extra), notices, FAQ, courses and seat counts
- Student accounts and payments
- Audit log of every important action

---

## How it works

- **One interface, two back ends.** Screens talk only to providers, and providers talk only to
  `ApiService` (`lib/services/api_service.dart`). It has two versions:
  - `FirebaseApiService` (the default) uses Firebase Authentication and Cloud Firestore;
  - `MockApiService` keeps all data in memory, as an offline backup for demonstrations.
    Long-press the logo on the login screen to switch to it.
- **Safe enrolment.** Each enrolment runs as a Firestore transaction, checked in this order:
  clearance, advising window, section lock, prerequisite, seat. Enrolment is all-or-nothing. The
  enrolment ID is `{studentId}_{sectionId}`, so a double tap cannot enrol a student twice.
- **Concurrency.** When 50 students press Confirm at the same moment on a 35-seat section, exactly
  35 are enrolled and the rest get a clear "section full" message.
- **Security Rules.** `firestore.rules` checks every write again on the server: roles, own data
  only, open windows, seat limits and valid status changes.
- **Live updates.** Seat counts, requests, notices and notifications update on every phone without
  a refresh.

---

## Technology

| Area | Used |
|---|---|
| App | Flutter 3, Dart 3, Provider |
| Back end | Firebase Authentication, Cloud Firestore (Spark plan, no server code) |
| PDF | `pdf`, `printing` |
| Tests | `flutter_test`, `fake_cloud_firestore`, `firebase_auth_mocks`, Firestore emulator with `@firebase/rules-unit-testing` |
| Data tools | Python (`tool/generate_data.py`), Node.js (`tool/seed`) |

---

## Getting started

Requirements: Flutter 3.x, the Android SDK and a JDK. Node.js and the Firebase CLI are needed only
for seeding the database and for the emulator tests.

```bash
flutter pub get
flutter run                  # Android phone over USB, or an emulator
flutter run -d chrome        # quick check in the browser
```

### Build the Android app

```bash
flutter build apk --release
```

The output is `build/app/outputs/flutter-apk/app-release.apk`. It is a single universal APK for
any phone with Android 7.0 or later.

### Demo accounts

| Role | Username | What it shows |
|---|---|---|
| Student | `233000001` | Semester 10, cleared, not advised yet |
| Student | `233000002` | Already enrolled in Section 2 |
| Student | `233000003` | Special consideration |
| Student | `233000004` | Not cleared: advising is locked |
| Student | `233000005` | Failed a prerequisite (CSE 327) |
| Student | `233000012` | On the waitlist for a full section |
| Instructor | `TRINA` | Own courses and a pending extra-course request |
| Instructor (Dean) | `Dr. MK` | Dean tools: any course, audit log |
| Administrator | `admin` | Clearance, windows, notices, FAQ, courses, accounts |

All students `233000001` to `233000012` are invented for the demo; no real student data is used.
The password for the online version is shared within the team and is not stored in this repository.
In the offline version any password works.

### Seed the database

The seed tool builds every document from the app's own data and writes it to Firestore with a
service-account key. The key must never be committed.

```bash
flutter test tool/seed/export_seed_test.dart   # writes tool/seed/seed_data.json
cd tool/seed
npm install
node seed.mjs --reset                          # needs EDU_DEMO_PASSWORD and the key file
```

---

## Testing

```bash
flutter analyze              # no issues
flutter test                 # 172 tests pass (1 skipped: the live login, which needs the network)

cd tool/rules_test
npm install
npm test                     # 19 Security Rules and concurrency tests on the Firestore emulator
```

The advising acceptance tests in `test/advising_flow_test.dart` run against **both** back ends.

---

## University data

The course offer list, class routine (667 classes, theory and lab), exam routine and the 55 faculty
members come from the official Fall 2026 documents in `resources/pdfs/`. The script
`tool/generate_data.py` turns them into Dart files:

| File | Content |
|---|---|
| `lib/data/offer_data.dart` | 11 semesters: courses, credits, sections and seats |
| `lib/data/routine_data.dart` | Class routine, Saturday to Thursday |
| `lib/data/exam_data.dart` | Final exam routine, Day 1 to Day 8 |
| `lib/data/faculty_data.dart` | Faculty names and short forms |
| `lib/data/misc_data.dart` | Prerequisites (from the course catalog), notices and FAQ |
| `lib/data/demo_data.dart` | Demo students and their accounts |

The first four files are generated: to change them, update the document in `resources/pdfs/` and
run `python tool/generate_data.py`. The generated data was compared with the source documents row
by row.

---

## Project structure

```
lib/
  data/         university data and demo data
  models/       students, courses, sections, enrolments, requests, notices, audit records
  services/     ApiService, FirebaseApiService, MockApiService, advising and account rules
  providers/    state for login, advising, staff, administrator and notifications
  screens/      login, student, advising, classes, reports, reference, staff, admin, common
  widgets/      shared widgets: top bar, routine grid, badges, cards
  utils/        theme, configuration, PDF export, FAQ matcher
test/           unit, widget and integration tests
tool/
  generate_data.py   builds lib/data from the university documents
  seed/              fills Firestore with the demo data
  rules_test/        Security Rules and concurrency tests on the emulator
  screenshots/       renders a screenshot of every screen
firestore.rules      Security Rules
firestore.indexes.json
```

---

## Team

CSE 464, Fall 2026, East Delta University. Course teacher: Promila Haque.

- Muhammad Anamur Rashid
- Mohammad Hasibur Rashid
- Jannatul Nayeem Sumi
- Tarin Sultana Ishpa
