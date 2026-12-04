// Live updates (backend step B8). Every test runs on both backends: the
// offline demo and the online version on a fake Firestore with the seed data.
// A change made through one "phone" (a direct API call) must reach the
// streams and providers of another without any refresh.
import 'dart:async';

import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/models/course.dart';
import 'package:edu_advising/models/extra_request.dart';
import 'package:edu_advising/models/portal.dart';
import 'package:edu_advising/models/special_request.dart';
import 'package:edu_advising/models/student.dart';
import 'package:edu_advising/providers/admin_provider.dart';
import 'package:edu_advising/providers/advising_provider.dart';
import 'package:edu_advising/providers/notification_provider.dart';
import 'package:edu_advising/providers/staff_provider.dart';
import 'package:edu_advising/services/api_service.dart';
import 'package:edu_advising/services/catalog.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';

void main() {
  group('offline demo', () => liveTests(() async => MockApiService(latency: Duration.zero)));
  group('online (Firestore)', () => liveTests(() => fakeOnlineBackend()));
}

/// The latest value of a stream, kept up to date while the test runs.
class Latest<T> {
  Latest(Stream<T> stream) {
    _sub = stream.listen((v) {
      value = v;
      count++;
    }, onError: (Object e) => error = e);
  }

  late final StreamSubscription<T> _sub;
  T? value;
  Object? error;
  int count = 0;

  Future<void> cancel() => _sub.cancel();
}

/// Waits (up to about 2 seconds) until [ok] is true.
Future<void> eventually(bool Function() ok, {String? reason}) async {
  for (var i = 0; i < 400 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(ok(), isTrue, reason: reason);
}

void liveTests(Future<ApiService> Function() create) {
  late ApiService api;
  const dean = AppUser(
      id: 'Dr. MK', role: UserRole.instructor, name: 'Dr. MK', isDean: true, shortName: 'Dr. MK');
  const trina =
      AppUser(id: 'TRINA', role: UserRole.instructor, name: 'Trina', shortName: 'TRINA');
  const admin = AppUser(id: 'admin', role: UserRole.admin, name: 'Administrator');
  const ayesha = AppUser(id: '233000001', role: UserRole.student, name: 'Ayesha Siddika');

  setUp(() async => api = await create());
  tearDown(() => Catalog.instance.useBundled());

  Future<List<CourseSection>> group(int sem, int g) async =>
      (await api.fetchSections(semesterNo: sem)).where((s) => s.groupNo == g).toList();

  test('seats, enrolments and the section lock change on the other phone', () async {
    final sections = await group(10, 3);
    final seats = Latest(api.watchSections(semesterNo: 10));
    final enrolments = Latest(api.watchEnrollments('233000001'));
    final student = Latest(api.watchStudent('233000001'));
    await eventually(() => seats.value != null && enrolments.value != null && student.value != null);
    expect(enrolments.value, isEmpty);
    expect(student.value!.lockedGroup, isNull);

    await api.enrollSelected('233000001', [for (final s in sections) s.id]);

    await eventually(() => seats.value!
        .where((s) => s.groupNo == 3)
        .every((s) => s.enrolled == sections.firstWhere((x) => x.id == s.id).enrolled + 1));
    await eventually(() => enrolments.value!.length == sections.length);
    await eventually(() => student.value!.lockedGroup == 3);
    await Future.wait([seats.cancel(), enrolments.cancel(), student.cancel()]);
  });

  test('requests and notifications reach the teacher and the student', () async {
    final s = (await group(5, 6)).firstWhere((x) => x.courseCode == 'CSE 225');
    final forTrina = Latest(api.watchRequestsFor(trina));
    final mine = Latest(api.watchMyRequests('233000006'));
    final studentBell = Latest(api.watchNotifications('233000006'));
    final trinaBell = Latest(api.watchNotifications('TRINA'));
    await eventually(() =>
        forTrina.value != null && mine.value != null && studentBell.value != null && trinaBell.value != null);
    final trinaBefore = trinaBell.value!.length;
    final studentBefore = studentBell.value!.length;

    final r = await api.createExtraRequest(
        studentId: '233000006', sectionId: s.id, kind: RequestKind.add, reason: RequestReason.retake);
    await eventually(() => forTrina.value!.any((x) => x.id == r.id && x.isPending));
    await eventually(() => trinaBell.value!.length == trinaBefore + 1,
        reason: 'TRINA is told about the new request');

    await api.decideExtraRequest(trina, r.id, true, 'OK');
    await eventually(() => mine.value!.any((x) => x.id == r.id && x.status == RequestStatus.enrolled));
    await eventually(() => studentBell.value!.length > studentBefore,
        reason: 'the student is told about the decision');
    await Future.wait([forTrina.cancel(), mine.cancel(), studentBell.cancel(), trinaBell.cancel()]);
  });

  test('notices, windows and clearance change for everyone', () async {
    final notices = Latest(api.watchNotices());
    final windows = Latest(api.watchWindows());
    final student = Latest(api.watchStudent('233000001'));
    await eventually(() => notices.value != null && windows.value != null && student.value != null);
    expect(windows.value!.regularOpen, isTrue);

    final posted = await api.saveNotice(admin,
        Notice(id: '', title: 'Live notice', body: 'B8', category: 'General', createdAt: DateTime.now()));
    await eventually(() => notices.value!.any((n) => n.id == posted.id && n.title == 'Live notice'));

    await api.updateWindows(admin, windows.value!.copyWith(regularOpen: false));
    await eventually(() => !windows.value!.regularOpen);

    await api.setClearance(admin, '233000001', ClearanceAction.revoke);
    await eventually(() => student.value!.clearanceStatus == ClearanceStatus.notCleared);
    await Future.wait([notices.cancel(), windows.cancel(), student.cancel()]);
  });

  test('special consideration: the Administrator sees the application at once', () async {
    final all = Latest(api.watchSpecialRequests());
    final mine = Latest(api.watchSpecialRequests(studentId: '233000004'));
    final student = Latest(api.watchStudent('233000004'));
    await eventually(() => all.value != null && mine.value != null && student.value != null);

    final r = await api.applySpecialConsideration('233000004', 'Half paid');
    await eventually(() => all.value!.any((x) => x.id == r.id && x.isPending));
    await api.decideSpecialRequest(admin, r.id, true, '');
    await eventually(() => mine.value!.single.status == SpecialStatus.approved);
    await eventually(() => student.value!.clearanceStatus == ClearanceStatus.special);
    await Future.wait([all.cancel(), mine.cancel(), student.cancel()]);
  });

  test('a cancelled stream gives nothing more; a missing student is an error', () async {
    final notices = Latest(api.watchNotices());
    await eventually(() => notices.value != null);
    await notices.cancel();
    final seen = notices.count;
    await api.saveNotice(admin,
        Notice(id: '', title: 'After cancel', body: 'x', category: 'General', createdAt: DateTime.now()));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(notices.count, seen);

    final missing = Latest(api.watchStudent('299999999'));
    await eventually(() => missing.error != null);
    expect(missing.error, isA<ApiException>());
    await missing.cancel();
  });

  test('providers update without a refresh and stop after logout', () async {
    final advising = AdvisingProvider(api);
    final bell = NotificationProvider(api);
    final staff = StaffProvider(api);
    final adminView = AdminProvider(api);
    await Future.wait([
      advising.load('233000001'),
      bell.load(ayesha),
      staff.load(trina),
      adminView.load(admin),
    ]);
    expect(advising.enrollments, isEmpty);
    final unread = bell.unreadNotices;
    final pending = staff.pendingCount;

    // Another phone: the Dean advises Ayesha, a notice is posted, a student
    // asks TRINA for an extra course, another applies for special consideration.
    final sections = await group(10, 3);
    await api.staffAdvise(dean, '233000001', [sections.first.id]);
    await api.saveNotice(admin,
        Notice(id: '', title: 'Live', body: 'x', category: 'General', createdAt: DateTime.now()));
    final s = (await group(5, 6)).firstWhere((x) => x.courseCode == 'CSE 225');
    await api.createExtraRequest(
        studentId: '233000006', sectionId: s.id, kind: RequestKind.add, reason: RequestReason.retake);
    await api.applySpecialConsideration('233000004', 'Half paid');

    await eventually(() => advising.enrollments.length == 1, reason: 'enrolment shows on the student phone');
    await eventually(() => advising.sections.firstWhere((x) => x.id == sections.first.id).enrolled ==
        sections.first.enrolled + 1, reason: 'seat count shows on the student phone');
    await eventually(() => advising.lockedGroup == 3);
    await eventually(() => bell.unreadNotices == unread + 1, reason: 'NEW notice badge');
    await eventually(() => bell.unreadNotifications > 0, reason: 'bell: the Dean added a course');
    await eventually(() => staff.pendingCount == pending + 1, reason: 'request shows for TRINA');
    await eventually(() => staff.allSections.firstWhere((x) => x.id == sections.first.id).enrolled ==
        sections.first.enrolled + 1, reason: 'seat count shows for faculty');
    await eventually(() => adminView.pendingSpecials == 1, reason: 'application shows for the Administrator');

    // Logout: the providers stop listening.
    advising.clear();
    bell.clear();
    staff.clear();
    adminView.clear();
    await api.saveNotice(admin,
        Notice(id: '', title: 'After logout', body: 'x', category: 'General', createdAt: DateTime.now()));
    await api.staffAdvise(dean, '233000001', [sections[1].id]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(bell.notices, isEmpty);
    expect(advising.enrollments, isEmpty);
    expect(staff.allSections, isEmpty);
    expect(adminView.specialRequests, isEmpty);
    for (final p in [advising, bell, staff, adminView]) {
      p.dispose();
    }
  });

  test('the student follows a semester change made by the Administrator', () async {
    final advising = AdvisingProvider(api);
    await advising.load('233000004');
    final before = advising.student!.semesterNo;
    expect(advising.sections.every((s) => s.semesterNo == before), isTrue);

    final next = before == 11 ? before - 1 : before + 1;
    await api.updateStudent(admin, advising.student!.copyWith(semesterNo: next));
    await eventually(() => advising.student!.semesterNo == next);
    await eventually(() =>
        advising.sections.isNotEmpty && advising.sections.every((s) => s.semesterNo == next));
    advising.dispose();
  });
}
