# EDU Advising: Status and Roadmap

Status as of **04 Dec 2026**. For the team (Anamur, Hasibur, Sumi, Tarin) and
for any AI assistant working on this repository.

**Sources of truth, in this order:**
1. `EDU_Advising_Plan.md`: the agreed requirements (cited below as "Plan §N").
   The team changed two rules after the plan was written, see §2.4 ("Changes to the plan").
2. This file: what is built, what is left, how to run it, and the open decisions.
3. The code itself.

> **IMPORTANT: no AI in GitHub Contributors.** Claude must never appear in the Contributors list of `HasibOp/edu_advising`.
> Never put `Co-Authored-By: Claude` (or any AI name, "Generated with ...", or `noreply@anthropic.com`) in a commit message, a commit author, or a pull request.
> This laptop has a git hook that removes such lines automatically and blocks a push that still contains one (`tool/git-hooks/`, see §1 "Commit and push").
> Before every push, check: `git log origin/main..HEAD --format=%B | grep -ci co-authored` must print `0`.

Status labels:
- **DONE**: built and checked.
- **PARTIAL**: built, with a stated gap.
- **TODO**: not started.
- **DECISION**: the team must decide; do not guess.

---

## 0. Snapshot

| Phase | What | Due (Plan §1) | Status |
|---|---|---|---|
| 0 | Tooling and project setup | n/a | DONE |
| 1 | Real university data in the app | n/a | DONE (4 lab sections have no time, see Phase 1) |
| 2 | Frontend, all screens on dummy data (Plan §17 Phase A) | **01 Nov 2026** | DONE |
| 3 | Frontend wrap-up before submission | **01 Nov 2026** | IN PROGRESS: code, screenshots and data check done; phone test remains (§3) |
| 4 | Backend: Firebase, database, CRUD (Plan §17 Phase B) | **13 Dec 2026** | DONE in code (B1-B10, 04 Dec); the phone test (§4.5) remains |
| 5 | Report, demo video, viva (Plan §17 Phase C) | **12-13 Dec 2026** | IN PROGRESS: report drafted (team fills 2 parts), video script ready, viva guides ready; recording TODO |

Facts from the plan (Plan §1, §13):
- Flutter frontend; Firebase backend (Auth, Firestore, Cloud Functions, FCM, Storage).
- Advising is the only main module.
- No live payment gateway. No separate Dean login: Dr. MK signs in as an instructor.

### Where we stand (04 Dec 2026)

- Every screen of the plan exists. The app runs on **Firebase** (`FirebaseApiService`: Auth + Firestore, Spark plan); the dummy-data version (`MockApiService`) stays as a hidden offline switch (long-press the logo).
- Backend steps B1-B10 are done in code (Phase 4): seed, login, reads, advising transactions, requests, admin tools, accounts, special consideration, live updates, full Security Rules.
- `flutter analyze`: no issues. `flutter test`: **172 tests pass**, 1 skipped (the online login, tested in its own file). Emulator: **19 rules and concurrency tests pass** (`tool/rules_test`).
- A release APK is built: `dist/EDU-Advising.apk` (universal, Android 7.0+, ARM 32/64-bit and x86_64), rebuilt on 04 Dec 2026 on `E:\edu_advising`. **It has not been installed on a real phone yet** (§4.5).
- Screenshots of every screen: `dist/screenshots/` (49 PNGs, `tool/screenshots/screenshots_test.dart`).
- The project is on GitHub: `https://github.com/HasibOp/edu_advising` (branch `main`).
- The data in the app was checked against the source documents on 04 Dec (§3.2): routine and exam routine match exactly; the offer list follows the 26 Oct version.
- What is left is manual: the phone tests (§3.1, §4.5), the report, video and viva (Phase 5).

### Pending work, in order

| # | Work | Who | Why it matters |
|---|---|---|---|
| 1 | Install `dist/EDU-Advising.apk` (rebuilt 03 Dec) on at least two real Android phones and run the phone test script (§3.1) | TBD | Nothing was tested on a real device. This is the biggest open risk; the 01 Nov frontend date has passed |
| 2 | Get the latest `main` on every laptop before working. Anyone who pulled commit `f63bff3` must run `git fetch` then `git reset --hard origin/main` (commit or copy local work first) | Everyone | `main` was force-pushed on 03 Dec (commit `f63bff3` replaced by `5503f2a`, same code) |
| 3 | ~~Spot-check routine, exam routine and offer list against the source PDFs (§3.2)~~ DONE 04 Dec: all semesters checked, nothing to fix | - | Plan §19 |
| 4 | Fill the 4 lab sections that have no time (§Phase 1) | TBD | They show "TBA" |
| 5 | ~~Take a screenshot of every screen for the report (§3.3)~~ DONE 04 Dec: `dist/screenshots/` | - | Plan §17 step 12 |
| 6 | Answer the open decisions (§ Open decisions) | Team | Faculty contact data; class times of the 4 "TBA" lab sections |
| 7 | Backend (Phase 4): code DONE; run the backend phone test script (§4.5) on two phones | Hasibur | Due 13 Dec; nothing of the backend was tried on a real phone yet |
| 8 | Report (fill contributions and phone result), record the video, practise the viva (Phase 5) | All four | Due 12-13 Dec |

---

## 1. Run, test and build

### This laptop (where the work of 26-27 Oct was done)

| Item | Location |
|---|---|
| Project | `H:\Project\edu_advising` |
| Flutter 3.47.8 | `C:\flutter` |
| Android SDK | `D:\Android\Sdk` (Android Studio moved it here from `C:\Users\User\AppData\Local\Android\sdk` on 27 Oct) |
| JDK | `D:\Android Studio\jbr` (use this one; the copy in `C:\Program Files\Android\Android Studio` is broken) |
| Android Studio | `D:\Android Studio` |

`android/local.properties` is machine-specific and not in git. On this laptop it must say `sdk.dir=D:\\Android\\Sdk`. If Android Studio moves the SDK again, fix that line.

The other laptop (where Phase 0 was done) has the project on `E:\edu_advising` and the SDK at `C:\AndroidSdk` (reinstalled on 03 Dec 2026 with the command-line tools). Build there with `$env:JAVA_HOME = "C:\Program Files\Java\jdk-23"` and `$env:ANDROID_HOME = "C:\AndroidSdk"`; the rest of the build commands are the same.

### Everyday commands

```
cd H:\Project\edu_advising
flutter pub get
flutter analyze            # must say: No issues found
flutter test               # must say: All tests passed (172 tests, 1 skipped)
flutter run -d chrome      # quickest way to look at the app
flutter run -d <phone>     # USB phone with USB debugging on
```

To serve the web build without a debugger: `flutter build web --release`, then serve `build/web`.

### Build the Android APK

PowerShell (the JDK and SDK paths are the ones above):

```
cd H:\Project\edu_advising
$env:JAVA_HOME = "D:\Android Studio\jbr"
$env:ANDROID_HOME = "D:\Android\Sdk"
$env:Path = "$env:JAVA_HOME\bin;C:\flutter\bin;$env:Path"
flutter build apk --release
```

- Output: `build/app/outputs/flutter-apk/app-release.apk`. This **one** file contains ARM 32-bit, ARM 64-bit and x86_64 code, so it installs on any Android 7.0+ phone. Copy it to `dist/EDU-Advising.apk` (the folder is ignored by git).
- Smaller per-phone files: `flutter build apk --release --split-per-abi` (use `app-arm64-v8a-release.apk` for nearly every modern phone).
- The first build took about 8 minutes. Gradle installed SDK Platform 34 and CMake into `D:\Android\Sdk` by itself; that is normal.
- The APK is signed with the debug key. That is fine for sharing and demos, not for Google Play.

### Install on a phone

1. Copy `dist/EDU-Advising.apk` to the phone (USB cable, Google Drive, WhatsApp).
2. Open it on the phone. Allow "install from unknown sources" if asked.
3. Open **EDU Advising**.

Or with a cable: `adb install -r dist\EDU-Advising.apk` (`adb` is in `D:\Android\Sdk\platform-tools`).

### Demo accounts (any non-empty password works)

| Role | Username | What it shows |
|---|---|---|
| Student | `233000001` | Semester 10, cleared, not advised yet. The main demo student |
| Student | `233000002` | Already enrolled in Section 2 (locked) |
| Student | `233000003` | Special consideration (paid enough) |
| Student | `233000004` | **Not cleared** (advising locked) |
| Student | `233000005` | Failed CSE 327: prerequisite blocks CSE 443 and CSE 463 |
| Student | `233000006` | Semester 11, cleared |
| Student | `233000007` | Semester 7, special consideration, has a pending extra request |
| Student | `233000008` | Semester 4, cleared, has a rejected request |
| Student | `233000009` | Special consideration, **not enough paid** (not cleared) |
| Student | `233000010` | Semester 2, cleared |
| Student | `233000011` | Semester 9, pending extra request |
| Student | `233000012` | On the waitlist for CSE 443.1 |
| Instructor | `TRINA` | Ms. Trina Chakroborty, teaches CSE 463 and CSE 225 |
| Instructor | `MRA` | Teaches CSE 211 |
| Instructor (Dean) | `Dr. MK` | Dean tools appear automatically |
| Administrator | `admin` | Clearance list, windows, notices, FAQ, courses, audit log |

The data lives in memory: closing the app resets everything.

### Commit and push

Everything up to 03 Dec is on GitHub. Always `git pull` before you start, then:

```
git status
git add -A
git commit -m "What you changed"
git pull
git push
```

`dist/` and `build/` are ignored, so the APK is not pushed. Share the APK by cable or Drive.

**IMPORTANT, once per laptop: turn on the git hooks that keep AI tools out of GitHub Contributors.**

```
git config core.hooksPath tool/git-hooks
```

- `tool/git-hooks/commit-msg` removes any `Co-Authored-By: Claude` (or other AI) line from every commit message.
- `tool/git-hooks/pre-push` refuses to push if a commit still credits an AI tool, and says how to fix it.
- Turned on for `E:\edu_advising` on 04 Dec 2026. Check with `git config --get core.hooksPath` (must print `tool/git-hooks`).

---

## Phase 0: Setup (DONE)

- Flutter 3.47.8 stable. Android licences accepted.
- Android build fixes, all in `android/gradle.properties`:
  - `kotlin.incremental=false`: on the first laptop the project was on E: and the pub cache on C:, which breaks Kotlin caches on Windows.
  - Gradle limited to 2.5 GB of memory (`-Xmx2560m`), because that laptop has 8 GB RAM.
- `android/app/src/main/AndroidManifest.xml`:
  - `INTERNET` permission.
  - A `<queries>` entry so the portal links open in a browser.
- `android/app/build.gradle.kts`: `minSdk` comes from Flutter (24 = Android 7.0), release builds use the debug signing key.
- Launcher icon: the EDU seal, generated from `resources/logo`.
- Fonts: Poppins is bundled in `assets/fonts` (OFL licence), so the app looks the same offline.

## Phase 1: University data (DONE, with data gaps)

Source documents live in `resources/`. `tool/generate_data.py` turns them into Dart files. Re-run it if a document changes:

```
python tool/generate_data.py
```

| File | Content | Source | Status |
|---|---|---|---|
| `lib/data/offer_data.dart` (`kOffer`) | 11 semesters, courses, titles, credits, sections and seats (including split labs such as PHY 102.1 + .11) | CSE Course Offer List & Section Structures, Fall 2026 (.md, version of 26 Oct; the .pdf beside it is the older 19 Sep version) | DONE |
| `lib/data/routine_data.dart` (`kRoutine`, `kDays`) | 667 class slots (theory and lab, CSE and EEE), Saturday to Thursday | CSE & EEE All Semesters, Fall 2026 Routine (.docx) | DONE |
| `lib/data/exam_data.dart` (`kExam`) | CSE final exams, Day 1-8, semesters 1-11 | same .docx, exam table | DONE |
| `lib/data/faculty_data.dart` (`kFaculty`) | 55 faculty, full name and short form | same .docx, faculty table | DONE |
| `lib/data/misc_data.dart` | 37 prerequisite entries (`kPrereq`), 6 notices, 14 FAQs | `kPrereq` from the official course catalog (team photo, 27 Oct 2026); notices and FAQs are hand-written | DONE |
| `lib/data/demo_data.dart` | 12 dummy students (233000001-233000012) and their accounts | invented on purpose (Plan §9: no real student IDs or names) | DONE |

`misc_data.dart` is hand-written and may be edited. The four generated files must not be edited by hand.

Notes:
- The plan says "573 slots". The current routine file gives 667 because it includes EEE slots and slots with per-cell times. Trust the generator, not the number in the plan.
- Section number = the number after the dot: `CSE 443.3` is Section 3.
- Typo fixed in the source: Semester 10 Section 7 listed `CSE 466.6`; it is treated as `CSE 466.7`.
- **Sections with no class time ("TBA")**:
  - Project courses: CSE 242, 342, 464, 466 and Section 5 of Semester 1.
  - **Four second lab parts that the routine .docx does not list:** EEE 112.6, CSE 212.6, EEE 214.8 and CSE 312.5. This is a gap in the source document: confirmed on 04 Dec that the routine has no class for them (§3.2). Their times are Open decision 2.
- **Split labs**: 114 course sections have two or three parts (for example PHY 102.1 with 24 seats plus PHY 102.11 with 8 seats). A student is placed in the first part that still has a seat. Often both parts run at the same time in different rooms.
- Prerequisites: courses with a blank prerequisite cell in the catalog (labs, for example) have none. CSE 464 and CSE 466 have none by decision (the catalog names CSE 445 and CSE 227, which exist nowhere).
- Seat usage in the demo is simulated; room capacity is theory 35, lab 28.

---

## Phase 2: Frontend (DONE)

Architecture (Plan §14):
- Screens call providers (`lib/providers/`), and providers call `ApiService` (`lib/services/api_service.dart`, 41 methods; `updatePhoto` added on 28 Oct). `enrollSelected`, `staffAdvise`, `createExtraRequest` and `joinWaitlist` take `acceptConflicts`; a clash throws `ConflictException`.
- The app currently uses `MockApiService`: in-memory data that enforces the plan's rules.
- Reference data (courses, routine, exams, faculty, prerequisites) is read through `lib/services/catalog.dart`.
- App settings (room capacity, Dean short form, links) are in `lib/utils/app_config.dart`.

### 2.0 Business rules as built

| Area | What the app does |
|---|---|
| Login | Role selector (Student / Instructor / Admin); the username must match the role; any non-empty password works until Phase 4 |
| Clearance | Dues 0 -> Cleared (auto). Special consideration and paid at least the required amount -> Special consideration. Otherwise Not cleared. The Administrator can Give, Revoke or mark Special. Cleared and Special can advise; Not cleared cannot |
| Windows | The Administrator switches Regular advising and Extra course on or off. Both students and staff are blocked when a window is off. Dates are shown to students but not enforced |
| Regular advising | Own semester only. Pick one section, tick courses or press **Select all**, **Confirm**. All or nothing. After the first course the other sections are view-only (section lock). A full drop by faculty or the Dean clears the lock |
| Order of checks | clearance -> window -> section lock -> prerequisite -> seat. Then clashes (class time, exam day) as a **warning**. There is no credit limit |
| Clash alert | A "Clash found" dialog lists each clash. **Go back** saves nothing; **Take anyway** keeps the courses. Applies to regular advising, staff advising, extra requests and joining a waitlist. Approving an extra request does not warn again |
| Waitlist | Join when a section is full; order by request time; the first student is enrolled when a seat frees (drop or seat increase), even if the course clashes |
| Drops | Students never drop regular courses. Faculty drop their own courses, the Dean any. Not tied to a window |
| Extra course | Other semesters' vacant sections. Request needs a reason; one add and one drop request per course; Withdraw only while Pending; no expiry. Faculty or Dean approve or reject; approval needs the Extra window; rejecting is always possible |
| Seat change | At least the current enrolment, at most the room capacity (theory 35, lab 28). Faculty own sections, the Dean all |
| Dean | Advises without clearance (bypass written to the audit log), any course, sees all requests and the audit log |
| Audit log | Enrol, drop, add/drop by faculty, Dean bypass, clearance changes, window changes, seat changes, request decisions, notices, FAQ and course changes |

### 2.1 Student (Plan §7, student items 1-17)

| # | Screen | Status | File |
|---|---|---|---|
| 1 | Login with role selector | DONE | `screens/login/login_screen.dart` |
| 2 | Home: profile card, Advising card, account summary, notices | DONE | `screens/student/home_screen.dart` |
| 3 | Profile | DONE: photo from gallery or camera (`image_picker`), kept in memory until Firebase Storage (Phase 4) | `screens/student/profile_screen.dart` |
| 4 | Menu: Advising, Classes, Reports & Transcripts, Finance, Communication, Reference | DONE | `screens/student/menu_screen.dart` |
| 5 | Advising: clearance check, in the official portal's wording, with links | DONE | `screens/advising/clearance_screen.dart` |
| 6 | Regular advising: sections with seats, checkboxes, Select all, Confirm, section lock | DONE | `screens/advising/advising_screen.dart`, `section_courses_screen.dart` |
| 7 | Waitlist status (join, position, leave) | DONE | same files |
| 8 | Extra course: vacant sections, request with required reason, status, Withdraw | DONE | `screens/advising/extra_course_tab.dart` |
| 9 | My Classes (no Drop button) | DONE | `screens/classes/my_classes_screen.dart` |
| 10 | Class routine: My routine or any semester/section, labs included, week grid or day list | DONE | `screens/classes/class_routine_screen.dart` |
| 11 | Exam routine Day 1-8; PDF one semester at a time | DONE | `screens/classes/exam_routine_screen.dart` |
| 12 | Offer list: searchable, live seats | DONE | `screens/classes/offer_list_screen.dart` |
| 13 | Prerequisite checker | DONE | `screens/reference/prereq_checker_screen.dart` |
| 14 | Faculty directory | DONE (email, phone and position show "Not provided") | `screens/reference/faculty_directory_screen.dart` |
| 15 | Notice board, plus notification bell with unread badge | DONE | `screens/common/notice_board_screen.dart`, `notifications_screen.dart` |
| 16 | FAQ chatbot, keyword matching (Plan §16 step 1) | DONE | `screens/common/faq_chatbot_screen.dart` |
| 17 | Transcript and Finance summary (dummy data) | DONE | `screens/reports/` |

### 2.2 Instructor and Dean (Plan §7)

| # | Screen | Status | File |
|---|---|---|---|
| 1 | Instructor home: My courses (from the routine) | DONE | `screens/staff/my_courses_screen.dart` |
| 2 | Student search, clearance, "Start advising for this student" | DONE (clearance shown on the same screen, not a separate page) | `screens/staff/student_search_screen.dart` |
| 3 | Add/drop: faculty own courses, Dean any course; Dean bypass logged | DONE | `screens/staff/staff_advise_screen.dart`, `section_detail_screen.dart` |
| 4 | Requests inbox: Approve or Reject with comment | DONE | `screens/staff/requests_screen.dart` |
| 5 | Seat change: at least current enrolment, at most room capacity | DONE | `section_detail_screen.dart` |
| 6 | Dean panel: stats, seats of any section, audit log | DONE | `screens/staff/dean_panel_screen.dart` |

### 2.3 Administrator (Plan §7)

| # | Screen | Status | File |
|---|---|---|---|
| 1 | Clearance list: search, filter, Give, Revoke, Special | DONE | `screens/admin/clearance_list_screen.dart` |
| 2 | Windows: Regular advising and Extra course on/off, open and close dates | DONE | `screens/admin/windows_screen.dart` |
| 3-4 | Notices manager, FAQ manager | DONE | `screens/admin/content_manager_screen.dart` |
| 5 | Courses/sections manager | DONE (sections opened or closed as whole groups) | `screens/admin/courses_manager_screen.dart` |
| 6 | Audit log viewer | DONE | `screens/common/audit_log_screen.dart` |

### 2.4 Decisions, gaps and assumptions (be honest about these in the viva)

**Changes to the plan (team decisions, 27 Oct 2026):**
- **No credit limit.** Plan §5 lists a credit-limit step; the team removed it because the real limit depends on the faculty. The app never checks credits.
- **Clashes only warn** (Plan §5 had "time clash" as a block). The student may still take the courses. The new exam-day check is also a warning.

**Other team answers (27 Oct 2026):**
- Room capacity: theory **35**, lab **28** (`AppConfig`). CSE 112 is seeded with 30 seats, so once changed its seats cannot be set back to 30.
- Group number: **6**; the group has no name.
- Prerequisites come from the course catalog photo. CSE 464 and CSE 466 have none.
- Staff advising and extra-request approval respect the windows.
- PDF export: first kept on 9 screens; on **28 Oct** extended to every list screen (14), as Plan §7 says.
- The Bank Deposit Slip Upload form link is set (`AppLinks.uploadDepositForm`).

**Gaps:**
- **PDF export** is on every list screen (14):
  - My Classes, Class routine, Exam routine, Offer list
  - Transcript, Finance
  - Notice board, Faculty directory, FAQ, Prerequisite checker (added 28 Oct)
  - Section roster, Requests (added 28 Oct), Clearance list, Audit log
- **Login accepts any password.** Real authentication is Phase 4.
- **Notifications are in-app only.** Push notifications (FCM) are Phase 4.
- **Profile photo** is kept in memory only (`updatePhoto` stores a `data:` URL), so it is lost when the app restarts, until Firebase Storage (Phase 4, step 4.14).
- **Special consideration**: only the Administrator can mark it. Students cannot apply in the app (Plan §21 item 1 default; the team will say later if a student "Apply" button is wanted).

**Assumptions** (not in the plan or the documents; change them if the team knows better):
- Seat usage is **simulated** (Plan §9). Semester 10 Section 1 is full on purpose, to show the waitlist.
- Faculty cannot override prerequisites (Plan §21 item 2, default).
- Section groups are named **Section 1..n**, as in the real offer list, not A/B/C as in the plan's examples.
- Exam clash = two courses whose final exams have the same day number (Day 1-8). The exam list has no times.
- The 50-request concurrency test uses 35 seats, the largest legal room, instead of the plan's 40.

**Review notes (27 Oct 2026, full cross-check; the fixes are in the code):**
- Split labs: the course tile shows the time of the part the student would get; "By section" lists every part; classes that overlap in the weekly grid sit side by side.
- A student promoted from the waitlist is enrolled even if the course clashes; the clash alert is shown when joining the waitlist.
- Layout: rows wrap instead of overflowing on 360 px phones and with large fonts.
- The Administrator's open and close dates are checked for order (opening before closing).

### 2.5 Tests (172 passing, 1 skipped, on 04 Dec 2026; plus 19 emulator tests in `tool/rules_test`)

| File | Tests | What it covers |
|---|---|---|
| `test/advising_rules_test.dart` | 15 | Clearance rules, time parsing, clash and exam-clash logic, FAQ matcher (keywords match at word starts only), prerequisites, room capacity, grid lanes |
| `test/advising_flow_test.dart` | 47 + 1 skipped | The acceptance tests on **both** backends (offline demo and Firebase on a fake Firestore): login, Select all + Confirm, section lock, waitlist (including clashes), drops, Dean bypass, windows, extra requests, seat changes (including one part of a split lab), clash warnings, no credit limit, profile photo. The online login is skipped here (tested in its own file) |
| `test/accounts_test.dart` | 16 | B7 on both backends: student and faculty accounts (create, edit, delete, login reuse), payments and clearance, special consideration |
| `test/concurrency_test.dart` | 1 | 50 parallel requests, 35 seats, exactly 35 succeed (offline demo; Firestore version in B9) |
| `test/data_test.dart` | 6 | Offer list, routine, exams, faculty, prerequisites |
| `test/firebase_login_test.dart` | 9 | Online login (B3): hidden email mapping, role check, Dean, disabled account, wrong password, session restore, logout, offline switch |
| `test/firebase_reads_test.dart` | 12 | Every Firestore read gives what the offline demo gives (B4) |
| `test/firebase_advising_test.dart` | 9 | What each advising transaction stores (B5), seat increments and `lastAt` (B9) |
| `test/live_updates_test.dart` | 14 | B8 on both backends: every stream gets changes made by another user; providers update without a refresh and stop after logout |
| `test/firebase_admin_test.dart` | 11 | What requests, clearance, windows, course tools, notices and FAQs store and log (B6) |
| `test/widget_smoke_test.dart` | 14 | Every role's screens at phone size, the clash alert, split-lab routine and seat change, no Drop button, reason required, one-semester PDF, dark-mode inputs, special consideration and a new account through the screens |
| `test/layout_test.dart` | 18 | Every role's screens (including Accounts and special consideration) at 360x740, 320x568 and 360x740 with 1.3x font; fails on any overflow |

Plan §19 checklist:

| Checklist item | Covered by | Status |
|---|---|---|
| Select all + Confirm, all or nothing | `advising_flow_test.dart`; the Select all button in `widget_smoke_test.dart` and `layout_test.dart` | DONE |
| Section lock; a full drop clears it | "select all + confirm ...", "a full drop clears the section lock" | DONE |
| No Drop button for students | "student 233000002 has courses but no Drop button"; the API refuses student drops (tested) | DONE |
| Extra request rules | "extra request: one per course, withdraw while pending ...", "approving an extra request needs the extra window ...", "extra request cannot be sent without a reason" | DONE (status replacing the button is code only) |
| Faculty own / Dean any / bypass logged | three tests in `advising_flow_test.dart` | DONE |
| Not cleared blocks advising; Give/Revoke | "not cleared students cannot advise ...", "Revoke makes a cleared student Not cleared ..." | DONE |
| Clash alert (class time, exam day); accepting keeps the course; going back saves nothing; no credit limit | `advising_flow_test.dart`, `widget_smoke_test.dart`, `advising_rules_test.dart` | DONE |
| Closed window blocks actions | "closed windows block advising and extra requests", "staff advising respects the advising windows" | DONE |
| Data matches the PDFs (11 semesters, exams Day 1-8) | `data_test.dart` checks structure; full comparison with the sources on 04 Dec (§3.2) | DONE |
| PDF is one semester only | "exam routine PDF needs one semester" (button disabled on All) | DONE |
| Concurrency: 50 requests, exactly as many as seats; double tap safe | `concurrency_test.dart` (offline demo), `tool/rules_test/concurrency.test.mjs` (Firestore emulator, real rules: 35 of 50), live check (4 phones, 1 seat), "a duplicate tap cannot enrol twice" | DONE |
| Works on a real phone | n/a | **NOT TESTED** (§3.1) |
| Dark-mode inputs readable | "inputs stay readable when the phone is in dark mode" | DONE |

Known issues from the old demo (Plan §20), all avoided:
- The Select all method is called `selectAll`.
- Exams exist for semesters 1-11.
- Lab slots are included in the routine.
- Input text colours are explicit.
- No faculty short form appears beside the section in course selection.

---

## Phase 3: Frontend wrap-up, due 01 Nov 2026 (IN PROGRESS)

| # | Task | Owner | Status | Done when |
|---|---|---|---|---|
| 3.1 | Install `dist/EDU-Advising.apk` on at least two real phones and run the phone test script below | TBD | **TODO** | No crash; notes and screenshots saved |
| 3.2 | Spot-check the routine, exam routine and offer list in the app against the source PDFs: at least semesters 4, 10 and 11 (Plan §19). Also check the 4 lab sections with no time (Phase 1) | Claude | **DONE** (04 Dec) | All 11 semesters checked, not just 3; results below |
| 3.3 | Take screenshots of every screen for the report (Plan §17 step 12) | Claude | **DONE** (04 Dec) | `dist/screenshots/`, 49 PNGs from `tool/screenshots/screenshots_test.dart` (B10) |
| 3.4 | Commit and push the work of 26-28 Oct (§1) | Hasibur | **DONE** (28 Oct) | `git log` on GitHub shows it |
| 3.5 | Optional: tests for "reason required" and "no Drop button" | - | **DONE** (28 Oct) | Tests pass |

Data check of 04 Dec 2026 (§3.2). An independent script read the sources again (the routine .docx rendered to PDF by Word, read by text position; the offer list PDF by text) and compared them with the generated Dart files, row by row:
- **Routine:** all 667 classes match (day, theory or lab, time, room, section, teacher). Nothing is missing and nothing is extra.
- **Exam routine:** all 11 CSE semesters match (course on each of Day 1-8).
- **The 4 "TBA" lab parts** (EEE 112.6, CSE 212.6, EEE 214.8, CSE 312.5) are really not in the routine: Open decision 2 stays open.
- **Offer list:** the app matches the .md it is generated from, in all 11 semesters. The .pdf in `resources/pdfs/` is an older version (19 Sep; the .md is 26 Oct) and differs in semesters 7, 8, 10 and 11: seat counts (for example Semester 10 has 28 seats per section in the .md, 32 in the PDF; Semester 11 has 22 against 25), CSE 242 Web Development in Semester 7 (only in the .md), and MATH 301 with 6 sections (5 in the PDF). The PDF also lists CSE 316.2 and CSE 312.2 twice where the .md has .3. Semesters 1-6 and 9 are the same in both. **Team decision (04 Dec): the 26 Oct .md is the official version; the app stays as it is.**
| 3.6 | Optional: a student "Apply for special consideration" button, if the team wants it | Team | DECISION | Decision recorded here |
| - | Prerequisites from the catalog, deposit form link, staff windows, PDF screens, credit limit, clash alerts, layout fixes | - | DONE (27 Oct) | - |
| - | Project on GitHub | - | DONE | `HasibOp/edu_advising` |
| 3.7 | Fix the frontend items in "Known minor issues" (double-tap Save, FAQ keyword matching, split-lab seat change, notification refresh) | Hasibur | **DONE** (03 Dec) | 74 tests pass |
| 3.8 | Rebuild the APK with these fixes, commit and push | Hasibur | **DONE** (03 Dec) | `dist/EDU-Advising.apk`; `5503f2a` on GitHub |

### 3.1 Phone test script

Run it once per phone. Note anything that looks wrong or crashes, with a screenshot.

**Student `233000001` (the main demo)**
1. Login screen looks right; the Student / Instructor / Admin buttons and the demo list fit the screen.
2. Home -> **Start advising** -> clearance page says Cleared -> **Proceed to Advising**.
3. Open **Section 3** -> **Select all** -> **Confirm** -> confirm again -> "Advising confirmed". Go back: the other sections say **VIEW ONLY**.
4. Menu -> every page opens: Course offer list, My classes, Class routine, Exam routine, Transcript, Finance summary, Notice board, FAQ chatbot, Prerequisite checker, Faculty directory.
5. **Exam-day clash alert**: Advising -> Extra course -> Semester 9 -> search `CSE 327` -> **Request** on the first section shown (for example CSE 327.1) -> reason Retake -> Send. Expected: "Clash found: Exam day: CSE 327 and CSE 439 are both on Day 1". Press **Go back** (nothing sent), then repeat and press **Take anyway** (request sent, shows Pending).
6. **Class-time clash alert**: Extra course -> Semester 11 -> `CSE 435.2` -> Request. Expected: "Class time: CSE 435.2 and CSE 463.3 both meet on Saturday 3:00 - 4:30".
7. **Withdraw** the pending request.
8. Class routine -> By section -> Semester 2 -> check that both PHY 102.1 and PHY 102.11 appear; try the week grid and the day list.
9. Download a PDF (My Classes, Exam routine for one semester): the share sheet opens and the PDF looks right.
10. Profile: edit contact details (phone must be 11 digits starting with 01). Notification bell opens.
11. FAQ chatbot: ask "is there a credit limit" and "section is full".
12. Rotate the phone; turn on a large system font. Nothing should be cut off.

**Student `233000004`**: Advising is locked, red remark, the Proceed button is disabled.
**Student `233000012`**: Advising -> Waitlist tab shows position #1 for CSE 443.1.
**Student `233000005`**: Section 3 shows "Prerequisite not passed: CSE 327" and Confirm fails with nothing enrolled.

**Instructor `TRINA`**
1. My courses lists her sections; open one (roster, change seats, PDF).
2. Requests tab: approve one request (the student gets enrolled as Extra).
3. Students tab -> search `233000001` -> Start advising: she can add and drop only her own courses.

**Dean `Dr. MK`**
1. Dean panel opens; audit log shows entries.
2. Students -> `233000004` (Not cleared) -> "Dean bypass" banner -> add a course; the audit log shows a bypass entry.

**Administrator `admin`**
1. Clearance list: Give clearance to `233000004`; Revoke someone; Special.
2. Windows: switch Regular advising off, then log in as a student: enrolling is blocked. Switch it back on.
3. Content: add a notice (a student sees it with a NEW badge); edit an FAQ.
4. Courses: open and close a section; add a course.
5. Audit log lists every change you made.

---

## Phase 4: Backend, due 13 Dec 2026 (DONE in code 04 Dec; phone test pending, §4.5)

Faculty announcement (backend phase): the app must talk to a real backend and database; **CRUD (create, read, update, delete) must be shown**; every feature in the proposal must work; the stack must match the proposal (Firebase). Deadline **13 Dec 2026**.

Starting point (04 Dec 2026, before B1):
- No Firebase packages in `pubspec.yaml`; no `firebase.json`, `firestore.rules` or `google-services.json`.
- No `ApiService` implementation other than `MockApiService`.
- This PC has Node 24, the Firebase CLI 15.26 (logged in as the project owner) and the FlutterFire CLI 1.5.0. The service-account key is at `E:\edu_advising_secrets\service-account.json` (outside the repository; `.gitignore` also blocks key files).

### 4.0 Backend decisions (Hasibur, 04 Dec 2026)

| Topic | Decision | What it means |
|---|---|---|
| Firebase plan | **Spark (free, no card)** | No Cloud Functions, no Cloud Storage, no server push. Uses the plan's fallback (Plan §11): Firestore transactions run in the app, and **Security Rules** protect the data |
| Firebase project | **New project**; Hasibur creates it in the console and logs in to the Firebase CLI on this PC; the rest is scripted | Step 4.1 |
| Login | **Same usernames** (`233000001`, `TRINA`, `Dr. MK`, `admin`), mapped to hidden emails (for example `233000001@eduadvising.app`); **one demo password for every seeded account** | The role selector stays; a wrong role is rejected |
| Platforms | **Android only** (APK) | No web build of the backend version |
| Account CRUD | **New Accounts screen for the Administrator**: add, edit, delete **students and faculty**, including their login | New feature, not in the plan. On Spark the app cannot delete another person's login, so delete removes the records and blocks the login |
| Dues | **Administrator edits** dues, paid amount and required amount (and payment records) in the Accounts screen; clearance follows the rules in Plan §3 | More CRUD |
| Live updates | **Yes**: seats, notices, notifications and request status update on screen by themselves (Firestore listeners) | `ApiService` gets `watch...` methods; some providers change |
| Window dates | **Information only**, as today; the on/off switch decides | Open decision 4 answered |
| Special consideration | **Students can apply** in the app with a comment; the Administrator approves or rejects (Plan §10.10 `clearanceRequests`) | Open decision 1 answered; new student and admin UI |
| Faculty accounts | **All 55 faculty** get a login (username = short form) | Seeded from `kFaculty` |
| Offline demo mode | **Yes**: a hidden switch on the login screen runs the dummy-data version (`MockApiService`), as a backup if the internet fails at the viva | Default is Firebase |
| Push notifications | **In-app only** (live list + bell badge); no FCM push on Spark | Say so in the viva |
| FAQ bot | **Keyword bot only**; no AI step (it would need a Cloud Function, and a key must never be in the app) | Admin edits still show in the bot |
| Profile photo | Stored as a small compressed image inside the student's Firestore document (Storage needs Blaze) | Survives a restart |
| Who builds | **Claude builds the whole backend**; the team learns it from a short viva guide per part | Open decision 5 answered |

### 4.1 How the backend works (Spark plan)

- The app talks to Firebase directly: **Firebase Auth** checks the password, **Cloud Firestore** stores all data. There is no server code (Cloud Functions need the paid plan).
- Every rule that protects data (seats, roles, clearance, windows, section lock, prerequisites) runs in **two places**: in the app, inside a **Firestore transaction**, and again in **Firestore Security Rules**, which Firebase checks on its own servers and the app cannot skip.
- A transaction reads the current documents, checks them, and writes all changes at once. If another phone changed one of those documents in the meantime, Firestore throws the work away and runs it again with the new data. That is why two students can never take the same last seat.
- A new class `FirebaseApiService implements ApiService` replaces `MockApiService`. Screens keep calling the same methods and show the same messages.
- Live updates use Firestore listeners (`snapshots()`): when a document changes on the server, every phone that shows it gets the new version within about a second.

### 4.2 Firestore data model

| Collection / document | Document ID | Main fields | Who writes it |
|---|---|---|---|
| `users/{uid}` | Firebase Auth uid | `username` (`233000001`, `TRINA`, `Dr. MK`, `admin`), `role` (`student`/`instructor`/`admin`), `isDean`, `name`, `shortName`, `disabled` | Seed script; Administrator (Accounts screen) |
| `usernames/{key}` | username key = upper case, letters and digits only, as `Catalog.facultyKey` (`233000001`, `TRINA`, `DRMK`, `ADMIN`) | `uid`, `email` (hidden login email `<key in lower case>@eduadvising.app`), `username`, `role` | Seed script; Administrator |
| `students/{studentId}` | `233000001` | name, batch, dept, `semesterNo`, cgpa, creditsDone, `passedCourses[]`, `lockedGroup` (null or section number), `activeEnrollments` (map: section ID -> {courseCode, sectionNo, semesterNo, groupNo, type} of the courses the student has now, so one advising transaction reads one document), clearance (`clearanceStatus`, `clearanceType`, `specialConsideration`, `requiredAmount`, `paidAmount`, `dues`), profile fields, `photo` (small JPEG as text) | Student (own contact details and photo only); enrolment and drop transactions (`activeEnrollments`, `lockedGroup`); Administrator |
| `students/{id}/transcript/{courseCode}` | course code | title, credits, semesterNo, term, grade, gradePoint | Seed script; Administrator |
| `students/{id}/finance/summary` | `summary` | semesterFee, waiver, previousDues, paid, requiredAmount | Administrator |
| `students/{id}/payments/{auto}` | auto | date, amount, type, txnId, verifiedBy | Administrator |
| `faculty/{key}` | username key (`TRINA`, `DRMK`) | name, shortForm, email, phone, position (shown as "Not provided" until known) | Seed script; Administrator |
| `courses/{code}` | `CSE443` | code, title, credits, semesters[] | Seed script; Administrator |
| `sections/{sectionId}` | `CSE443-10-1` (same IDs as today) | courseCode, title, credits, semesterNo, groupNo, `partOrder[]` (for example `[1, 11]`), `parts` (map: `"1": {capacity, enrolled, roomCapacity, lastAt}`, `"11": {...}`; `enrolled` changes only by increment, `lastAt` is the server time of the last seat change, B9), `facultyShorts[]` (empty for project courses and "TBA" labs: Dean only), `prereqs[]` | Seed script; seat counts only inside enrolment/drop transactions; Administrator (course tools); faculty/Dean (seat change) |
| `enrollments/{studentId}_{sectionId}` | as before | studentId, sectionId, courseCode, title, credits, semesterNo, groupNo, `sectionNo` (the part the student sits in), type (`REGULAR`/`EXTRA`), status (`ENROLLED`/`DROPPED`), createdAt (server time), byUser, droppedBy, droppedAt | Enrolment and drop transactions only |
| `waitlist/{studentId}_{sectionId}` | as named | studentId, sectionId, createdAt (server time, decides the order) | Student (join/leave); drop transaction (promotion) |
| `extraRequests/{studentId}_{courseCode}_{kind}` | as before | all fields of today's `ExtraRequest`, plus `facultyShorts[]` of the section so faculty can query their requests | Student (create/withdraw); faculty/Dean (decide) |
| `specialRequests/{auto}` | auto | studentId, studentName, comment, status (`PENDING`/`APPROVED`/`REJECTED`), decidedBy, adminComment, createdAt | Student (create/withdraw); Administrator (decide) |
| `settings/windows` | `windows` | regularOpen, extraOpen, opensAt, closesAt | Administrator |
| `catalog/routine` | `routine` | `days[]`, `rows[]` (667 slots: day, type T/L, time, room, course, faculty) from `kRoutine`; one document so a login costs 1 read, not 667 | Seed script |
| `catalog/exams` | `exams` | `semesters` map: semester -> list of {day, course} from `kExam` | Seed script |
| `catalog/prerequisites` | `prerequisites` | `courses` map: course -> required[] from `kPrereq` | Seed script |
| `catalog/offer` | `offer` | `semesters` map: semester -> {groups, courses[]} from `kOffer` | Seed script |
| `notices/{auto}` | auto | title, body, category, pinned, createdBy, createdAt | Administrator |
| `noticeReads/{username}` | username key | `ids[]` of notices this user has read | That user |
| `faqs/{auto}` | auto | question, answer, category, keywords[] | Administrator |
| `notifications/{auto}` | auto | userId (username), title, body, read, createdAt | The app of whoever causes the event (for example faculty deciding a request writes one for the student) |
| `auditLogs/{auto}` | auto | actorId, actorRole, action, targetId, details, bypassedClearance, timestamp (server) | Written in the same transaction as each action; **nobody can edit or delete** |

Indexes (`firestore.indexes.json`, B9): enrollments (studentId+status, sectionId+status), notifications (userId+read), specialRequests (studentId+status). The other queries use Firestore's automatic single-field indexes; the app sorts lists itself.

### 4.3 Steps (mark each one DONE with the date when it is finished)

**IMPORTANT for every step:** commits and pushes must **never** contain `Co-Authored-By: Claude` or any other AI credit, so that **Claude never appears in GitHub Contributors** (see the rule at the top of this file).

#### B1. Firebase setup — **DONE (04 Dec 2026)**
- [x] Firebase project `edu-advising` on the free Spark plan; Firestore `(default)` (Standard) and Email/Password sign-in enabled.
- [x] Firebase CLI logged in on the E: laptop; FlutterFire CLI 1.5.0 installed; service-account key saved outside the repository.
- [x] `flutterfire configure` for Android: `lib/firebase_options.dart`, `android/app/google-services.json`, `firebase.json`, Google services Gradle plugin.
- [x] Packages `firebase_core`, `firebase_auth`, `cloud_firestore`; `main.dart` initialises Firebase.
- [x] `.gitignore` blocks key files, `node_modules/` and Firebase logs; `tool/seed/` created with `firebase-admin`.
- [x] Debug APK builds; `flutter analyze` clean; 74 tests pass.

#### B2. Seed data and accounts — **DONE (04 Dec 2026)**
- [x] `tool/seed/export_seed_test.dart` (run with `flutter test tool/seed/export_seed_test.dart` from the project folder): starts today's `MockApiService` and `Catalog` and writes `tool/seed/seed_data.json` (generated, not in git). Firebase starts with exactly the offline demo's data.
- [x] JSON conversion added to `TranscriptEntry`, `Payment`, `FinanceSummary`, `AppNotification` and `AuditLog.fromJson` (also needed by B4).
- [x] `tool/seed/seed.mjs` (Node + `firebase-admin`, uses `bulkWriter`): writes every collection of §4.2; creates or updates the 68 logins (12 students, 55 faculty, `admin`) with hidden emails `<key>@eduadvising.app`; `--reset` deletes all app data and the logins the Administrator added later; `--dry-run` only counts.
- [x] **The demo password is not in the repository** (the repository is public): the script reads it from `EDU_DEMO_PASSWORD`. Ask Hasibur for it.
- [x] Section documents have `facultyShorts[]` (from the routine) and `prereqs[]` (from `kPrereq`); student documents have `passedCourses[]` and `lockedGroup`; extra requests have `facultyShorts[]`.
- [x] Routine, exams, prerequisites and offer are 4 `catalog/*` documents (1 read each instead of 667 for the routine).
- [x] Seeded `edu-advising` on 04 Dec: 1,247 documents (users 68, usernames 68, faculty 55, courses 65, sections 351, students 12, transcript entries 552, finance 12, payments 22, enrolments 3, waitlist 1, extra requests 4, notices 6, FAQs 14, notifications 4, audit entries 5, catalog 4, settings 1).
- [x] Checked: `233000001`, `drmk` and `admin` sign in through the Firebase Auth REST API with the demo password; a wrong password is refused (`INVALID_LOGIN_CREDENTIALS`); counts read back from Firestore match; `DRMK` -> `Dr. MK`, `isDean = true`.
- Note: 26 sections have no teacher in the routine (project courses, the 4 "TBA" labs); only the Dean can manage them, as in the offline app.
- Already seeded by Claude on 04 Dec; nothing to run now. To reset the database later, for example before the demo (PowerShell, in `tool/seed`): `$env:EDU_DEMO_PASSWORD = "..."` then `node seed.mjs --reset`.

#### B3. Login, logout and the offline switch — **DONE (04 Dec 2026)**, phone check pending
- [x] `lib/services/firebase_api_service.dart` (`FirebaseApiService`): username -> hidden email (`FirebaseApiService.emailFor`, same rule as the seed: `Dr. MK` -> `drmk@eduadvising.app`) -> `signInWithEmailAndPassword` -> reads `users/{uid}`; refuses a wrong role (same messages as the offline app, for example "No instructor account found for ..."), a `disabled` account and a login without a profile, and signs such a login out again. Wrong password: "Wrong username or password." Also clear messages for no internet and too many attempts. Methods of later steps throw "not ready yet (backend step B4 ...)".
- [x] `ApiService` gets `usesRealPasswords`, `restoreSession()` and `logout()` (the offline demo: false, null, nothing).
- [x] Logout also signs out of Firebase Auth (`AuthProvider.logout`).
- [x] The last login is restored when the app is opened again (login screen calls `AuthProvider.restore()` and opens the home screen).
- [x] Hidden offline switch: **long-press the EDU logo on the login screen**; an "Offline demo" label shows while it is on; switching rebuilds every provider and returns to the login screen (`lib/services/app_mode.dart`, `AppMode`).
- [x] Demo accounts list: in the online version it fills only the username (the password is typed, so it is never inside the APK); the offline demo still fills any password.
- [x] `main.dart` uses `FirebaseApiService` by default, `MockApiService` for the offline switch.
- [x] Starter `firestore.rules` deployed to `edu-advising` (`firebase.json` now points to `firestore.rules` and `firestore.indexes.json`): reads only for signed-in logins with an active `users/{uid}` document; every write closed. Checked live: a seeded student reads (200) but cannot write (403); a bare login made with the public key and an unauthenticated request get 403.
- [x] Tests: `test/firebase_login_test.dart` (9 tests with `firebase_auth_mocks` and `fake_cloud_firestore`: email mapping, right role, Dean, wrong role, disabled, no profile, wrong password, empty fields, session restore and logout, long-press switch). All 83 tests pass; `flutter analyze` clean.
- [ ] Phone check (Hasibur): install `dist/EDU-Advising-B3-test.apk`; sign in as `233000001`, `TRINA`, `Dr. MK` and `admin` with the demo password; a wrong password and a wrong role are refused; close and reopen the app (still signed in); log out; long-press the logo (Offline demo works without internet). Since B6 every screen and action of the plan works on Firebase.
- Done when: the phone check passes.

#### B4. Read data from Firestore — **DONE (04 Dec 2026)**, phone check pending
- [x] `Catalog` loads routine, exam days, faculty, prerequisites and the offer list (courses and group counts per semester) from the 4 `catalog/*` documents and the `faculty` collection after every login and session restore (`Catalog.replace`). If the read fails, the copy bundled in the app stays in use. The offline switch and logout go back to the bundled copy (`Catalog.useBundled`).
- [x] Read methods in `FirebaseApiService`: `fetchStudent(s)`, `fetchTranscript` (by semester, then offer-list order), `fetchFinance` (summary + `payments`), `fetchSections` (optional `semesterNo` filter; `parts` map turned back into the list using `partOrder`; same order as the offline app), `fetchEnrollments`, `fetchSectionEnrollments`, `fetchWaitlist` / `fetchSectionWaitlist` (position = order of `createdAt`), `fetchMyRequests`, `fetchRequestsFor` (faculty: `facultyShorts` array-contains their short form; Dean: all), `fetchWindows`, `fetchAuditLogs` (newest first, at most 500), `fetchNotices` (pinned first, then newest), `fetchReadNoticeIds`, `fetchFaqs` (F1, F2 ... F10 order), `fetchNotifications`.
- [x] Conversion: one helper turns Firestore timestamps into the ISO text the models already read (`fromJson`), and adds the document ID as `id`; Firestore errors become the app's messages ("You do not have permission to do that.", "No internet connection ...").
- [x] Simple updates: `updateContact`, `updatePhoto` (the picker makes it at most 256 px, JPEG 70%; stored as a data URL in `photoUrl`, at most 300 KB, because Storage needs the paid plan), `markNoticeRead` (`noticeReads/{username key}`, `ids` array), `markNotificationsRead` (one batch).
- [x] Rules deployed for these writes: a student may change only their own `phone`, `email`, `presentAddress`, `emergencyContact` and `photoUrl`; each user writes only their own `noticeReads` document; a user may only set `read` on their own notifications. Checked live on 04 Dec with student `233000002` (13 checks): own reads and the allowed updates 200; own CGPA, another student, the Dean's read list, notification text, another user's notification, a section and deleting the student document all 403. The data was restored afterwards.
- [x] `tool/seed/seed_builder.dart`: the seed data is built in one place, used by the exporter and by the tests (same output as before).
- [x] Tests: `test/firebase_reads_test.dart` (12 tests): fills `fake_cloud_firestore` with the seed exactly as `seed.mjs` does, then checks that every read gives what the offline demo gives (catalog, all 12 students with transcripts and finance, all 351 sections in order, enrolments, waitlist positions, requests per teacher and for the Dean, notices, FAQs, audit log, windows), that the catalog really comes from Firestore and logout restores the bundled one, read marks, notifications, contact and photo updates, the photo size limit, and the permission message. All 95 tests pass; `flutter analyze` clean.
- [ ] Phone check (Hasibur): sign in as each role; every screen shows the same data as the offline demo; edit your contact details, close and reopen the app, the change is still there.
- Note: the routine names 25 teachers who have no account (for example AAF1-3, AZMAIN, FARIA); only the 55 faculty of the faculty list can sign in. Requests for their sections are seen by the Dean only. See Open decisions, item 3.
- Done when: the phone check passes.

#### B5. Advising core: enrol, drop, waitlist, seats — **DONE (04 Dec 2026)**, two-phone check pending
- [x] `lib/services/advising_transaction.dart` (`AdvisingTransaction`): every advising action is **one Firestore transaction**: first all reads (window, students, sections, waitlist), then all checks in memory, then all writes (enrolments, seat counters, student, waitlist, audit entries, notifications). A failed check writes nothing. When another phone changes the same student or section meanwhile, Firestore repeats the transaction with fresh data, so the last seat can only be taken once.
- [x] The checks, their order and the messages are the offline demo's: clearance (the Dean skips it and the bypass is logged), window, own semester (students) or own course (faculty) or any (Dean), one section only, section lock, already taken, selected twice, prerequisites (`passedCourses`), seat; then class-time and exam-day clashes -> `ConflictException` unless accepted. The clash check is now shared by both backends (`AdvisingRules.conflicts`).
- [x] `enrollSelected` and `staffAdvise`: the enrolment goes into the first part with a free seat; `lockedGroup` and `activeEnrollments` are updated; audit entry; "Courses added" notification for staff advising.
- [x] `staffDrop`: the enrolment becomes `dropped` (by, server time), the seat is freed, the lock is cleared when no regular course is left, and the first students on the waitlist are promoted in the same transaction (clashes accepted; a student who cannot be enrolled leaves the queue and is told why); notifications to the dropped and the promoted student; audit entries.
- [x] `joinWaitlist` (all the checks of the demo, clash warning; entry ID `{studentId}_{sectionId}`, server time decides the order) and `leaveWaitlist`.
- [x] `changeSeats` with `partNo`: not below enrolled, not above the room capacity stored in the section; a seat increase promotes from the waitlist.
- [x] A duplicate tap cannot enrol twice: the transaction sees the course in `activeEnrollments`, and the enrolment ID is fixed (`{studentId}_{sectionId}`).
- [x] Promotion looks at the first 10 students of a queue (a transaction cannot run a query, so they are found just before it and read again inside it).
- [x] Seed: student documents now have `activeEnrollments`; the live database was reseeded on 04 Dec (1,247 documents).
- [x] Rules deployed for these writes (B9 makes them complete): students update only their own course list and lock; faculty and the Dean any student's; seat counters only inside `parts`; a student's enrolment must be their own, `enrolled`, and by themselves; waitlist entries only their own, with the server time; audit entries only in the writer's own name with the server time (a promotion entry is written by the faculty member who freed the seat); students cannot create notifications. Checked live on 04 Dec with the same atomic writes the app sends (21 checks): the student's enrolment and TRINA's drop go through; enrolling another student, dropping as a student, a section title, a made-up time, someone else's waitlist entry or audit entry, a student notification, CGPA, settings and an Administrator enrolment are all refused. The database was reseeded afterwards.
- [x] Tests: `test/advising_flow_test.dart` now runs the acceptance tests on **both** backends (offline demo and `FirebaseApiService` on a fake Firestore with the seed): 16 of them pass online, 8 wait for B6 (clearance, windows, extra requests) and are skipped. New `test/firebase_advising_test.dart` (8 tests): what each transaction stores, nothing written after a failed check, the last seat, drop -> waitlist promotion -> notifications, leaving the waitlist, seat change of one part, `activeEnrollments` always equal to the active enrolments. The seed loader for tests is `test/support/fake_backend.dart`. 119 tests pass; `flutter analyze` clean.
- [ ] Two-phone check (Hasibur): `dist/EDU-Advising-B5-test.apk` on two phones; set CSE 459 Section 4 to one free seat (Dean: Seats), then `233000001` and `233000003` press Confirm at the same moment: one is enrolled, the other sees "... is full"; then `233000003` joins the waitlist and the Dean drops `233000001`: `233000003` gets the seat and a notification.
- Note: the fake Firestore used by the Dart tests runs transactions one after another, so the 50-parallel-enrolment test is done on the Firestore emulator in B9.
- Done when: the two-phone check passes.

#### B6. Requests, clearance, windows, admin tools, notices, FAQ — **DONE (04 Dec 2026)**, phone check pending
- [x] Extra-course requests as transactions (same checks and messages as the offline demo): create (extra window open, clearance, one per course and kind unless withdrawn, Add: not own semester, not taken, a free seat, clash warning; Drop: only an extra course); the request stores the section's `facultyShorts`; notifications to the Dean and the section's faculty. Withdraw only while Pending. Decide: faculty only for their own sections, the Dean any; approve needs the extra window (reject always allowed); approving an Add enrols as `extra` in the same transaction; approving a Drop drops the course, frees the seat and promotes the waitlist; notification to the student; audit entries.
- [x] `setClearance` (Give, Revoke, Special): student fields, audit entry and notification in one batch.
- [x] `updateWindows`: dates stored as Firestore timestamps; an audit entry only when something changed ("Regular advising closed; Dates changed"). The date-order check stays in the Administrator screen, as in the offline demo.
- [x] Course tools: `saveCourse` (new course: one section per existing group, with room capacity, teachers and prerequisites from the catalog; edit: title and credits in every section), `deleteCourse`, `addSectionGroup`, `deleteSectionGroup` (refused while a student is enrolled; waitlist entries of deleted sections are removed); each with its audit entry in the same batch.
- [x] Notices CRUD (`saveNotice` new or edit, editing keeps the posting time; `deleteNotice`) and FAQ CRUD (`saveFaq`, `deleteFaq`; new FAQs are listed after the 14 seeded ones); the FAQ bot reads them through `fetchFaqs`.
- [x] Audit log: every action of the plan writes its entry in the same transaction or batch, with the server time.
- [x] Rules deployed: requests (the student creates and withdraws only their own, only while allowed; faculty and the Dean only decide a pending one, changing only the decision fields), windows / notices / FAQs (Administrator only), clearance (Administrator, only the three clearance fields), sections (Administrator: create, delete, title and credits; never the seat counters), notifications (a student only "New extra course request"). Checked live on 04 Dec (27 checks, then the database was reseeded): the student's request with its notifications, withdraw, send again, TRINA's rejection, and every Administrator tool go through; another student's request, approving one's own request, sending twice while pending, deciding twice, faculty changing windows / notices / sections, a student giving themselves clearance, special consideration or lower dues, the Administrator changing a CGPA or a seat counter, an audit entry in someone else's name and editing the audit log are all refused.
- [x] Tests: the 7 acceptance tests that waited for B6 now run on both backends (all of `advising_flow_test.dart` except the online login: 47 tests). They now wait for every expected error (`await expectLater`), which found a timing gap in the old tests. New `test/firebase_admin_test.dart` (11 tests): what requests, clearance, windows, course tools, notices and FAQs store and log. 137 tests pass; `flutter analyze` clean.
- [ ] Phone check (Hasibur): run the Instructor, Dean and Administrator parts of the phone test script (§3.1) with `dist/EDU-Advising-B6-test.apk`; every action shows in the audit log.
- Done when: the phone check passes.

#### B7. New features: Accounts screen, special consideration, payments — **DONE (04 Dec 2026)**, phone check pending
- [x] New `ApiService` methods, in both `MockApiService` and `FirebaseApiService` with the same checks and messages (shared in `lib/services/account_rules.dart`): `fetchFaculty`, `createStudent`, `updateStudent`, `deleteStudent`, `createFaculty`, `updateFaculty`, `deleteFaculty`, `updateFinance`, `addPayment`, `deletePayment`, `applySpecialConsideration`, `withdrawSpecialRequest`, `fetchSpecialRequests`, `decideSpecialRequest`. New model `lib/models/special_request.dart`; new audit actions (account, finance, special request, special decision).
- [x] Administrator **Accounts** tab (2nd of 6 tabs): Students and Faculty lists with search; Add, Edit, Delete. Creating an account also creates its login through a second, temporary Firebase app, so the Administrator stays signed in. The Administrator types the new login's password (at least 6 characters). Delete removes the records and marks the login `disabled`, because the free plan cannot delete another person's login. Creating the same username again re-enables the old login with its old password. A username cannot move between student and faculty. The Dean cannot be deleted. A student with courses cannot be deleted, and their semester cannot change until the courses are dropped.
- [x] Student account page: profile fields, semester, a special-consideration switch, fees (semester fee, waiver, previous dues, required amount) and payment records (add with transaction ID, amount, type and date; delete). The amount paid is the sum of the payments. Saving fees or payments recalculates dues and clearance in one transaction, and the student gets a notification when the clearance changes.
- [x] Student: an "Apply for special consideration" card on the clearance page, shown only when advising is not allowed. A comment is required; the card shows the status (Pending / Approved / Rejected / Withdrawn) and offers Withdraw while Pending. The Administrator gets a notification.
- [x] Administrator: "Special consideration applications" in the Clearance tab, with a pending count. Approve sets Special consideration (the student can advise); Reject takes an optional reason. The student gets a notification, and both actions write audit entries.
- [x] Rules deployed:
  - accounts: the Administrator creates only student and faculty logins (never another Administrator or a Dean), may change only name / disabled on a login, and never changes a role;
  - usernames keep their role;
  - students: the Administrator creates a student with no courses, edits profile, fee totals and clearance but never the course list, results or CGPA, and deletes only a student without courses; fee summary and payments are Administrator only;
  - faculty: Administrator only (never the Dean's record);
  - special requests: a Not cleared student applies only for themselves, as Pending, with the server time, and withdraws only their own pending one; only the Administrator decides a pending one;
  - notifications: a student may also send "Special consideration request" to the Administrator.
- [x] Checked live on 04 Dec (37 checks + 5 repeated with real changes; the database was then reseeded).
  - Allowed: every Administrator action as the app commits it (create student, edit, add and delete payment, create / edit / delete faculty, approve, delete account, reuse a deleted username), and a student applying and withdrawing.
  - Refused: an Administrator or Dean login made by the Administrator, a student with courses at creation, a student making accounts or logins, CGPA / course-list edits, a role change, disabling the Administrator, a student writing their own payments or fees, faculty changing dues or faculty records, deleting the Dean, deleting a student with courses, a cleared student applying, applying in another's name or as already approved, approving one's own application, a student giving themselves special clearance, deciding a withdrawn application, faculty deciding, and reusing a student username for faculty.
  - Login creation through the second Firebase app is not covered by the REST probe; the phone check covers it.
- [x] Tests:
  - new `test/accounts_test.dart` (16 tests, half on each backend): create / edit / delete students and faculty, login reuse, payments and clearance, special consideration end to end;
  - the layout tests visit the new screens at 3 sizes;
  - a new smoke test applies as a student, approves as the Administrator and adds a student through the screens.
  - 157 tests pass, 1 skipped; `flutter analyze` clean.
- [ ] Phone check (Hasibur), with `dist/EDU-Advising-B7-test.apk`:
  1. As Administrator, create a student account and a faculty account; sign in with each on a second phone.
  2. Delete the faculty account (its login is refused), then create it again (the old password works).
  3. Add a payment to `233000004` until it is cleared.
  4. With another Not cleared student, apply for special consideration; approve it as Administrator.
- Done when: the phone check passes.

#### B8. Live updates — **DONE (04 Dec 2026)**, two-phone check pending
- [x] New `ApiService` streams:
  - `watchStudent`, `watchSections`, `watchEnrollments`, `watchMyRequests`, `watchRequestsFor`, `watchWindows`, `watchNotices`, `watchNotifications`, `watchSpecialRequests`;
  - each gives the current value at once, then a new value after every change by anyone.
  - Firebase: Firestore snapshot listeners on the same queries as the reads (the query and conversion code is shared, so a stream and a read always agree). Snapshots that still hold this phone's own unsent writes are skipped, because their server times are not set yet; the confirmed one follows at once.
  - Offline demo: every write signals a change and each open stream reads again.
- [x] Providers (`lib/providers/live_subscriptions.dart`) subscribe after login and cancel on logout, on reload and when disposed:
  - student: record, windows, the semester's sections (it follows a semester change by the Administrator), enrolments and requests; the waitlist position is read again when seats or enrolments change;
  - faculty and Dean: all sections and their requests;
  - Administrator: windows and special consideration applications (students and faculty are still read, on open and after each change);
  - everyone: notices and notifications, so the bell badge and the "NEW" notice badge change without a refresh;
  - the staff Section page reads its roster again when the live seat count changes.
- [x] Fewer Firestore reads: after an action the providers no longer read everything again (the listeners bring the change); pull to refresh reads only what has no stream (waitlist, transcript, read marks, student and faculty lists). The app no longer reloads notices when it comes back to the foreground; the listeners cover that.
- [x] Tests: new `test/live_updates_test.dart` (14 tests, 7 on each backend):
  - seats, enrolments and the section lock; requests and notifications for teacher and student; notices, windows and clearance; special consideration; a cancelled stream; a missing student;
  - all four providers updating without a refresh and stopping after logout;
  - the student following a semester change.
  - 171 tests pass, 1 skipped; `flutter analyze` clean.
- [ ] Two-phone check (Hasibur), with `dist/EDU-Advising-B8-test.apk`:
  1. `233000001` and `233000003` both open Semester 10, Section 4; one confirms, and the seat count on the other phone goes up within a few seconds.
  2. The Administrator posts a notice; a student phone that is just open on Home shows the "NEW" badge and the bell count without being touched.
  3. A student sends an extra-course request; TRINA's Requests tab shows it at once.
- Done when: the two-phone check passes.

#### B9. Security Rules, indexes and tests — **DONE (04 Dec 2026)**
- [x] `firestore.rules`, the full set (deployed). Everything not listed is refused.
  - **Reads:** only active app accounts read anything. A student reads only their own record, fees, transcript, enrolments, requests, applications and notifications. Faculty, the Dean and the Administrator read all students; the audit log is for staff and the Administrator; logins (`users`, `usernames`) are for the Administrator only. Sections, windows, notices, FAQs, catalog, faculty and waitlist queues are readable by every account (queue positions need the other entries).
  - **Student enrolment:** a student takes a seat only together with their own enrolment in the same write: exactly +1 in the part of that enrolment, never above capacity. Only when the regular window is open, they are cleared (or special), the section is of their semester, matches their section lock (set once, never changed by the student), and `passedCourses` has all the section's `prereqs`. Students never drop and never remove courses from their list.
  - **Faculty and the Dean:** only their own sections (`facultyShorts`), the Dean any. Each enrolment or drop is written together with its seat change. Seats stay between 0 and the capacity, and a new capacity is never above the room (the CSE 112 labs, seeded at 30 seats in a 28 room, may only go down).
  - **Waitlist and requests:** a student joins only a full section of their own semester, while cleared and in the window. An extra-course request must name the section's real teachers, needs the extra window and clearance, and an Add cannot be for the student's own semester.
  - **Audit log:** create only, in the writer's own name, with the server time; nobody edits or deletes it.
  - Accounts, finance, special requests, notices, FAQs and windows as in B6 and B7.
- [x] Two app changes, needed by the rules and found by the tests:
  - **Seat counts change by increment** (+1 / -1), never by writing a number, so two phones at the same moment cannot overwrite each other. Each changed part gets `lastAt` (server time); one rule read then proves seat and enrolment were written together. Rules may read at most 20 documents per transaction, and a "Select all" of 7 courses needs 17.
  - **Retry on contention:** when many phones hit one section, Firestore refuses or gives up on some commits. The app then runs the whole advising transaction again (up to 6 times) with fresh data, so the student gets the real answer ("... is full"). After that it says "Many students are advising at this moment. Please try again."
- [x] `firestore.indexes.json` (deployed): composite indexes for the four queries with two equality filters (enrolments by student + status and by section + status, notifications by user + read, special requests by student + status). Every app query was run against the real database: all work (the app sorts lists itself, so the ordered indexes first planned in §4.2 are not needed).
- [x] Rules tests on the Firestore emulator (`tool/rules_test/`, 18 tests, Node's built-in test runner with `@firebase/rules-unit-testing`). The helpers write exactly what the app's transactions write, and each test breaks one detail. They cover:
  - who reads what;
  - the app's enrolment, and a "Select all" of 7 courses within the 20-read limit;
  - a seat without an enrolment, an enrolment without a seat, two seats, a full section, another student, a wrong part or type;
  - Not cleared, window closed, other semester, other section, missing prerequisite;
  - a student dropping or editing their course list, clearance, dues or CGPA;
  - faculty own sections vs the Dean, a drop that keeps its seat, seat bounds including a 3-part section and the CSE 112 labs;
  - waitlist and extra-request rules;
  - audit log create-only;
  - content Administrator-only.
- [x] **Concurrency test on the emulator** (`tool/rules_test/concurrency.test.mjs`): 50 students confirm at the same moment for a 35-seat section, each running the app's transaction under the real rules. Result: exactly 35 enrolled, 15 told "full", 35 enrolment documents, seat counter 35, nobody twice. A few students (about 4 per run) first get "please try again" and tap again.
- [x] Checked live on 04 Dec with the deployed rules (14 checks, then the database was reseeded):
  - student reads (own record yes; another student, their fees, notifications and the audit log no);
  - a seat without an enrolment and two seats refused;
  - the Dean's drop with its seat goes through, and changing an enrolment without its seat is refused;
  - **4 students committing at the same moment for 1 free seat on Google's servers: exactly 1 got it, the counter stopped at the capacity.**
- [x] Dart tests: the acceptance tests already run on both backends (B5/B6). New in `test/firebase_advising_test.dart`: `lastAt` is written, and seats move by one next to other phones' changes. 172 tests pass, 1 skipped; `flutter analyze` clean.
- How to run the rules tests (needs Java; JDK 23 is at `C:\Program Files\Java\jdk-23`):
  ```
  cd E:\edu_advising\tool\rules_test
  npm install
  $env:JAVA_HOME = "C:\Program Files\Java\jdk-23"; $env:Path = "$env:JAVA_HOME\bin;$env:Path"
  npm test        # starts the emulator, runs both files, must say: pass 19, fail 0
  ```

#### B10. Phone test, APK, documents — **DONE (04 Dec 2026)** except the phone test
- [x] Database reset with `seed.mjs --reset` (04 Dec, 1,247 documents); release APK built: `dist/EDU-Advising.apk` (universal, Android 7.0+).
- [ ] **Phone test (Hasibur + one more phone): run the backend phone test script (§4.5).** It combines the separate phone checks of B3-B8 (login and offline switch, real data, last seat on two phones, live updates, waitlist promotion, requests, admin tools, accounts and special consideration).
- [x] Screenshots of every screen: `tool/screenshots/screenshots_test.dart` signs in as every role on the demo data (the same data as the seed) and saves 49 PNGs (1080 x 2220, a 360 x 740 phone at 3x, real fonts, icons and shadows) to `dist/screenshots/`. Run again after any screen change: `flutter test tool/screenshots/screenshots_test.dart`. Also covers §3.3.
- [x] The screenshots found a font slip: chip labels (filters, semester chips, FAQ suggestions, course tools), the role selector and the "Proceed to Advising" button set a text style without the app font, so on a phone they showed Roboto instead of Poppins. Fixed (chip theme, two buttons). The login role selector also broke "Instructor" over two lines on a 360 dp phone with the app font; it now hides its icons when the card is narrower than 340 dp.
- [x] Viva guide: `docs/EDU_Advising_Backend_Viva_Guide.pdf` (not in the repository, like the frontend guide; share the PDF in the group). Login and roles, data model (ER diagram), the enrolment transaction and seat protection, Security Rules, CRUD screens, live updates, Spark-plan limits, the two-phone demo, practice questions.
- [x] This file updated: steps, test counts, limits, §4.5.
- [x] Committed without any AI co-author line (checked before the push).
- Done when: the phone test passes. The documents are ready for the report (12 Dec) and the viva (13 Dec).

### 4.4 Spark-plan limits (say these honestly in the viva)
- No push notifications to a closed app (needs Cloud Functions); notifications appear inside the app, live.
- No server code: checks run in the app's transaction and again in Security Rules.
- Deleting an account blocks its login but does not delete the login itself.
- No AI step in the FAQ bot.
- Free quota: 50,000 reads and 20,000 writes a day; enough for the demo (seeding uses about 2,000 writes).
- Security Rules can read at most 20 documents per transaction, so the student's enrolment rule is built to need one read per section ("Select all" of 7 courses: 17 reads).
- The rules tie each **student's** seat to their own enrolment exactly (+1). For faculty and the Dean they check ownership, that every enrolment or drop is written together with a seat change, and the seat bounds; the exact count per student is checked by the app's transaction (rules cannot loop over a waitlist promotion of several students).
- A student can add a wrong entry to their own course list (`activeEnrollments`) without an enrolment; this only harms themselves and gives no seat.
- With many phones on one section at the same moment, a few students see "Many students are advising at this moment. Please try again." (shown on the emulator with 50 at once).

Notes for Phase 4:
- `MockApiService` documents the expected behaviour of each method; the tests in `test/advising_flow_test.dart` and `test/concurrency_test.dart` are the acceptance tests for the Firebase version.
- Indexes needed: Plan §10, "Indexes you will need".
- Screens only know `ApiService` and `ApiException` / `ConflictException`. Keep the user-facing messages the same.
- Spark free limits (50,000 reads and 20,000 writes a day) are enough for the demo; seeding uses about 2,000 writes.
- Never commit the service-account key, and never put any secret key in the app.

### 4.5 Backend phone test script (B10)

One script for all the phone checks of B3-B8, run with the final `dist/EDU-Advising.apk` on Firebase. Two Android phones with internet: **phone A** and **phone B**. The password of every account is the demo password (ask Hasibur). Note anything wrong with a screenshot.

Before you start, the database must be fresh: Claude reset it on 04 Dec. If anybody used the app since, reset it again (B2: `node seed.mjs --reset`). Reset it once more after the test, so the demo starts clean.

**1. Login, session, offline switch (B3)**, phone A
1. Sign in as `233000001`, then `TRINA`, `Dr. MK` and `admin` (log out in between). Each opens its own home screen; `Dr. MK` has the Dean tab.
2. A wrong password says "Wrong username or password." `233000001` under **Instructor** says "No instructor account found for ...".
3. Sign in as `233000001`, close the app completely (swipe it away), open it again: still signed in. Log out.
4. Flight mode on. Long-press the EDU logo: the "Offline demo" label appears. Sign in as `233000001` with any password; Start advising works. Long-press the logo again (back to Firebase), flight mode off.

**2. Real data (B4)**, phone A as `233000001`
1. Menu -> every page shows data: Transcript (CGPA 3.17), Finance summary (Tk 41,600 paid), My classes, Class routine, Exam routine, Notice board.
2. Profile -> edit the phone number -> Save. Close and reopen the app: the change is still there.

**3. Last seat, live seats, waitlist (B5, B8)**, both phones
1. Phone A as `Dr. MK`: Dean tab -> Seats of any section -> type `CSE 459` -> CSE 459.4 -> set the seats to **enrolled + 1** (one free seat). Log out.
2. Phone A as `233000001`, phone B as `233000003`. Both: Start advising -> Proceed -> **Section 4** -> **Select all**.
3. Count "3, 2, 1" and both press **Confirm**, then Confirm in the dialog, at the same moment.
   - Expected: exactly one phone says "Advising confirmed"; the other says "CSE 459.4 is full" (it is the whole selection: nothing was enrolled).
   - If one phone was clearly faster, the other shows CSE 459.4 as **FULL** within a few seconds without being touched: that is the live update.
4. The phone that lost: tap **Join waitlist** on CSE 459.4 -> Waitlist tab shows position #1.
5. The phone that won: log out, sign in as `Dr. MK` -> Students -> the winner's ID -> Start advising for this student -> drop CSE 459.4.
6. Within a few seconds, on the waiting phone: the Waitlist tab is empty, the bell shows a new notification, My classes lists CSE 459.4.

**4. Live notices and requests (B6, B8)**, both phones
1. Phone B as `233000006`, left open on Home. Phone A as `admin`: Content -> New notice -> post it. Phone B, untouched: the bell count goes up and the notice shows NEW.
2. Phone A: log out, sign in as `TRINA`, open the Requests tab.
3. Phone B: Advising -> Extra course -> Sem 10 -> a CSE 463 section -> Request -> reason -> Send (if a clash alert appears, Take anyway). Phone A shows the request at once.
4. Phone A approves it. Phone B: a notification; My classes lists CSE 463 as Extra.

**5. Instructor, Dean and Administrator (B6)**: run those parts of the phone test script (§3.1) on Firebase. Every action appears in the audit log (Dean panel and Administrator Audit tab).

**6. Accounts, payments, special consideration (B7)**
1. Phone A as `admin`: Accounts -> Add student (a new ID, for example `233000013`, and a password) and Add faculty (a new short form). Sign in with each on phone B.
2. Delete the new faculty account: its login is refused. Create it again with the same short form: the old password works.
3. Accounts -> `233000004` -> Add payment until dues are 0: the student becomes Cleared (and gets a notification).
4. Phone B as `233000009` (not cleared): Start advising -> Apply for special consideration -> comment -> Send. Phone A: Clearance -> Special consideration applications -> Approve. Phone B can now advise.

**7. Look**: rotate the phone and turn on a large system font on one screen of each role; nothing is cut off.

Done when every step behaves as written. Record the result (date, phones, anything wrong) in B10.

---

## Phase 5: Report, demo video, viva, due 12-13 Dec 2026 (IN PROGRESS: report and video script drafted 04 Dec)

From Plan §17 Phase C and the course outline (Plan §1):

| # | Deliverable | Content | Due | Status |
|---|---|---|---|---|
| 5.1 | PDF report | Problem, roles, ER diagram (Plan §10 relationships), flow, screenshots, tech stack, concurrency testing, self-evaluation; **group 6** (no group name) | 12 Dec 2026 | **DRAFT DONE** (04 Dec): `docs/EDU_Advising_Project_Report.docx` + `.pdf`, 19 pages. **Team: fill the two yellow parts** (contribution of each member, §11.5; phone test result, §9.4), then export the PDF again (Word: File -> Save As -> PDF, or `docs/report/export_pdf.ps1`) |
| 5.2 | Demo video | 10 minutes or less; every member speaks | 12 Dec 2026 | **SCRIPT DONE** (04 Dec): `docs/EDU_Advising_Demo_Video_Script.docx` (timed, a part for each member, two-phone demo). Recording: TODO |
| 5.3 | Viva preparation | Why a transaction, how seats are protected, how roles are enforced, clearance logic, why clashes only warn and there is no credit limit (Plan §17 Phase C) | 13 Dec 2026 | **GUIDES DONE**: `docs/EDU_Advising_Frontend_Viva_Guide.pdf`, `docs/EDU_Advising_Backend_Viva_Guide.pdf`. Team: read and practise Part K aloud |

The files in `docs/` are not in the repository (share them in the group). They are generated: `python docs/make_backend_viva_guide.py` (guide; `--diagrams docs/report/img` for the report's figures), `cd docs/report; node make_report.cjs; powershell -File export_pdf.ps1` (report), `node make_video_script.cjs` (script). Edit the Word files directly for small changes; rerunning a generator overwrites them.

---

## Open decisions (do not guess: ask the team)

Answered on 27 Oct 2026 (recorded in §2.4): no credit limit, CSE 464/466 without prerequisite, clashes only warn, room capacities 35 and 28, staff advising and approval respect the windows (Dean included, confirmed 28 Oct), PDF on 9 screens (changed to all 14 on 28 Oct), deposit form link, group number 6 (no name).

Answered on 04 Dec 2026 (recorded in Phase 4, §4.0): students can apply for special consideration; window dates stay informational; Claude builds the backend and the team learns it from a viva guide.

Answered on 04 Dec 2026 (recorded in Phase 3, §3.2): the offer list of 26 Oct (.md) is the official one, not the older PDF of 19 Sep.

1. Real faculty emails, phones and positions (Plan §21 item 3). Until then the directory shows "Not provided".
2. The 4 lab sections with no time in the routine (EEE 112.6, CSE 212.6, EEE 214.8, CSE 312.5): what are their class times?
3. The routine names 25 teachers who are not in the faculty list (for example AAF1, AAF2, AAF3, AZMAIN, FARIA), so they have no login. Should they get faculty accounts (name and short form needed), or stay as they are (the Dean handles their sections)?

## Known minor issues (not fixed, low priority)

- `kPrereq` has no entry for courses the offer list never uses (for example CSE 445, CSE 227).

## Change log

**26 Oct 2026**: Phases 0-2 finished: data generated, all screens, `MockApiService`, 33 tests; release APK checked on an Android 17 emulator.

**27 Oct 2026** (this work session):
- Applied the team's answers: deposit form link, prerequisites from the catalog photo, room capacity 35 / 28, group 6, staff advising and approval respect the windows.
- Removed the credit limit and the CSE 464 / CSE 466 prerequisites.
- Class-time and exam-day clashes are now warnings with a "Take anyway" button (regular advising, staff advising, extra requests, waitlist).
- Full cross-check found and fixed: waitlist promotion lost a clashing student; split-lab times and "By section" routine; layout overflow on 360 px phones and large fonts (7 places); student search crash after leaving; open/close date order; misleading "project course" label; FAQ answer for credits.
- New tests: 33 -> 66 (clash logic, waitlist clashes, widget alert, split-lab routine, layout at three phone setups).
- Built `dist/EDU-Advising.apk` (universal, Android 7.0+). Not yet run on a device.
- Moved on this laptop: SDK now at `D:\Android\Sdk`; `android/local.properties` updated; Android Studio's JDK at `D:\Android Studio\jbr` used for builds.

**28 Oct 2026** (other laptop, `E:\edu_advising`):
- Merged the 27 Oct work from GitHub with the local work; kept the team's rules (windows block the Dean too, no credit limit, rooms 35 / 28).
- Profile photo: gallery or camera (`image_picker`), new `ApiService.updatePhoto`, shown on Profile and the Home card.
- PDF on the 5 remaining list screens: Notice board, Faculty directory, Requests, FAQ, Prerequisite checker.
- New tests: 66 -> 71 (photo, no Drop button, reason required, one-semester PDF, dark-mode inputs).
- Rebuilt the APK. Not yet run on a device.

**03 Dec 2026** (`E:\edu_advising`): fixed the frontend items from "Known minor issues":
- Administrator notice, FAQ and course forms: Save is disabled while saving ("Saving..."), so a double tap cannot save twice.
- FAQ bot: keywords match only at the start of a word ("pay" still matches "payment"; "day" no longer matches "today", "full" no longer matches "helpful").
- Split labs: a seat change asks which part (for example PHY 102.1 or PHY 102.11) and changes only that part; `ApiService.changeSeats` has a new optional `partNo`. The audit log names the part.
- Notifications also reload when the Notice board opens and when the app returns to the foreground.
- New tests: 71 -> 74.
- Installed the Android SDK on this laptop at `C:\AndroidSdk` (command-line tools, platform-tools, Android 36, build-tools 36.0.0, NDK 28.2.13676358); builds use `C:\Program Files\Java\jdk-23`.
- Rebuilt `dist/EDU-Advising.apk` (universal, Android 7.0+, 60 MB). Not yet run on a device.
- Committed and pushed as `5503f2a`. The first push (`f63bff3`) had a `Co-Authored-By: Claude` line, which made "claude" appear under Contributors on GitHub; the message was reworded and force-pushed (same code), then an empty `Refresh` commit (`bbfee67`) was pushed. GitHub's API and Insights -> Contributors now show only HasibOp; the sidebar box on the repository page is cached by GitHub and may still show "claude" for a while (ask GitHub Support if it stays).

**04 Dec 2026** (`E:\edu_advising`): the backend, steps B1-B10 (Phase 4): Firebase project, seed, login, reads, advising transactions, requests and admin tools, accounts and special consideration, live updates, full Security Rules with emulator and concurrency tests, screenshots of every screen, backend viva guide, final APK. 74 -> 172 Dart tests, plus 19 emulator tests. Not yet run on a phone (§4.5).
- Phase 5: project report (.docx and PDF) and demo video script drafted in `docs/` (not in git).
- Data check (§3.2): routine (667 classes) and exam routine (11 semesters) match the source exactly; the offer list follows the 26 Oct .md, which the team confirmed as the official version. No data changed.

## Rules for AI assistants on this repository

- Requirements come from `EDU_Advising_Plan.md` plus the team decisions in §2.4 and the backend decisions in Phase 4, §4.0. Do not add features, roles or rules that are not there; if something is unclear, list it under "Open decisions" and ask.
- Never put real student IDs or names in the app (Plan §9). Use the dummy IDs `233000001`-`233000012`.
- Do not edit the generated files `offer_data.dart`, `routine_data.dart`, `exam_data.dart` and `faculty_data.dart` by hand. Change `resources/` and run `python tool/generate_data.py`.
- Screens must not call Firebase directly. Everything goes through `ApiService`.
- After a change, run `flutter analyze` and `flutter test`. Report real results; do not claim a test passed without running it.
- In widget tests, await `MockApiService` calls inside `tester.runAsync`; a plain `await` hangs because the mock uses timers.
- Do not claim the app works "on a phone" until the phone test script (§3.1) has been run on a device.
- Update this file when a task changes status.
- Build settings are in §1: `H:` laptop SDK `D:\Android\Sdk`, JDK `D:\Android Studio\jbr`; `E:` laptop SDK `C:\AndroidSdk`, JDK `C:\Program Files\Java\jdk-23`. Do not install a second JDK or SDK.
- **IMPORTANT (decided 03 Dec 2026): never add `Co-Authored-By: Claude` or any other AI attribution to commit messages, commit authors or pull requests. Claude must never appear in GitHub Contributors.** Check before every push (see the box at the top of this file).
- The first laptop has 8 GB RAM. Prefer `flutter run` on a USB phone or `-d chrome` over the emulator.
