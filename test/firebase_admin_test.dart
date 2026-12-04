// Requests, clearance, windows, course tools, notices and FAQs of the online
// version (backend step B6): what is stored in Firestore. The rules themselves
// are tested on both backends in advising_flow_test.dart.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/models/enrollment.dart';
import 'package:edu_advising/models/extra_request.dart';
import 'package:edu_advising/models/portal.dart';
import 'package:edu_advising/models/student.dart';
import 'package:edu_advising/services/api_service.dart';
import 'package:edu_advising/services/firebase_api_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FirebaseApiService api;
  const admin = AppUser(id: 'admin', role: UserRole.admin, name: 'Administrator');
  const trina =
      AppUser(id: 'TRINA', role: UserRole.instructor, name: 'Trina', shortName: 'TRINA');
  const dean = AppUser(
      id: 'Dr. MK', role: UserRole.instructor, name: 'Dr. MK', isDean: true, shortName: 'Dr. MK');

  setUp(() async {
    db = await seededFirestore();
    api = await fakeOnlineBackend(db: db);
  });

  Future<Map<String, dynamic>> doc(String path) async => (await db.doc(path).get()).data()!;

  Future<AuditLog> lastLog() async => (await api.fetchAuditLogs()).first;

  test('a request is stored with its teachers, and they and the Dean are told', () async {
    final s = (await api.fetchSections(semesterNo: 5)).firstWhere((x) => x.id == 'CSE225-5-6');
    final r = await api.createExtraRequest(
        studentId: '233000006', sectionId: s.id, kind: RequestKind.add, reason: RequestReason.retake);
    expect(r.id, '233000006_CSE225_ADD');
    final stored = await doc('extraRequests/${r.id}');
    expect(stored['status'], 'pending');
    expect(stored['createdAt'], isA<Timestamp>());
    expect(stored['facultyShorts'], contains('TRINA'));
    expect((await api.fetchNotifications('TRINA')).map((n) => n.title),
        contains('New extra course request'));
    expect((await api.fetchNotifications('Dr. MK')).map((n) => n.title),
        contains('New extra course request'));
    expect((await api.fetchRequestsFor(trina)).map((x) => x.id), contains(r.id));
    expect((await lastLog()).action, AuditAction.requestCreated);
  });

  test('a request can be sent again after it was withdrawn', () async {
    Future<ExtraRequest> send() => api.createExtraRequest(
        studentId: '233000006', sectionId: 'CSE225-5-6', kind: RequestKind.add,
        reason: RequestReason.retake, comment: '  please  ');
    final first = await send();
    await api.withdrawExtraRequest(first.id);
    expect((await doc('extraRequests/${first.id}'))['decidedAt'], isA<Timestamp>());
    final again = await send();
    expect(again.comment, 'please');
    final stored = await doc('extraRequests/${again.id}');
    expect(stored['status'], 'pending');
    expect(stored['decidedAt'], isNull);
  });

  test('approving a drop request drops the extra course and frees the seat', () async {
    final add = await api.createExtraRequest(
        studentId: '233000006', sectionId: 'CSE225-5-6', kind: RequestKind.add,
        reason: RequestReason.retake);
    await api.decideExtraRequest(trina, add.id, true, 'OK');
    final seatsAfterAdd = (await api.fetchSections(semesterNo: 5))
        .firstWhere((x) => x.id == 'CSE225-5-6')
        .enrolled;
    expect((await api.fetchEnrollments('233000006')).single.type, EnrollmentType.extra);

    final drop = await api.createExtraRequest(
        studentId: '233000006', sectionId: 'CSE225-5-6', kind: RequestKind.drop,
        reason: RequestReason.scheduleProblem);
    final decided = await api.decideExtraRequest(trina, drop.id, true, '');
    expect(decided.status, RequestStatus.approved);
    expect(decided.decidedBy, 'Trina');
    expect(await api.fetchEnrollments('233000006'), isEmpty);
    expect(
        (await api.fetchSections(semesterNo: 5)).firstWhere((x) => x.id == 'CSE225-5-6').enrolled,
        seatsAfterAdd - 1);
    expect((await doc('students/233000006'))['activeEnrollments'], isEmpty);
    expect((await api.fetchNotifications('233000006')).first.title,
        'Extra course request approved');
  });

  test('a rejection keeps the comment and a second decision is refused', () async {
    final r = await api.createExtraRequest(
        studentId: '233000006', sectionId: 'CSE225-5-6', kind: RequestKind.add,
        reason: RequestReason.other);
    final rejected = await api.decideExtraRequest(dean, r.id, false, ' Full term ');
    expect(rejected.facultyComment, 'Full term');
    expect((await doc('extraRequests/${r.id}'))['facultyComment'], 'Full term');
    await expectLater(api.decideExtraRequest(dean, r.id, true, ''),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('already'))));
  });

  test('clearance changes are stored, logged and told to the student', () async {
    final s = await api.setClearance(admin, '233000004', ClearanceAction.special);
    expect(s.clearanceStatus, ClearanceStatus.special);
    final stored = await doc('students/233000004');
    expect(stored['clearanceType'], 'adminOverride');
    expect(stored['specialConsideration'], isTrue);
    expect((await lastLog()).details, 'Not cleared -> Special consideration');
    expect((await api.fetchNotifications('233000004')).first.title, 'Accounts clearance updated');
    await expectLater(api.setClearance(trina, '233000004', ClearanceAction.give),
        throwsA(isA<ApiException>()));
  });

  test('windows are stored with real dates; only changes are logged', () async {
    final w = await api.fetchWindows();
    final logs = (await api.fetchAuditLogs()).length;
    await api.updateWindows(admin, w);
    expect((await api.fetchAuditLogs()).length, logs, reason: 'nothing changed');

    final changed = w.copyWith(regularOpen: false, closesAt: DateTime(2026, 12, 20, 18));
    await api.updateWindows(admin, changed);
    final stored = await doc('settings/windows');
    expect(stored['regularOpen'], isFalse);
    expect(stored['closesAt'], isA<Timestamp>());
    expect((await api.fetchWindows()).closesAt, DateTime(2026, 12, 20, 18));
    expect((await lastLog()).details, 'Regular advising closed; Dates changed');
  });

  test('course tools: add, rename and delete a course in every section', () async {
    final groups = {for (final s in await api.fetchSections(semesterNo: 8)) s.groupNo};
    await api.saveCourse(admin,
        code: 'cse499', title: 'Special Topics', credits: 3, semesterNo: 8, isNew: true,
        capacity: 25);
    var added = (await api.fetchSections(semesterNo: 8)).where((s) => s.courseCode == 'CSE 499');
    expect({for (final s in added) s.groupNo}, groups);
    expect(added.first.capacity, 25);
    expect((await doc('sections/${added.first.id}'))['parts'], isNotEmpty);

    await expectLater(
        api.saveCourse(admin,
            code: 'CSE 499', title: 'Again', credits: 3, semesterNo: 8, isNew: true),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('already'))));
    await api.saveCourse(admin,
        code: 'CSE 499', title: 'Special Topics II', credits: 1.5, semesterNo: 8, isNew: false);
    added = (await api.fetchSections(semesterNo: 8)).where((s) => s.courseCode == 'CSE 499');
    expect(added.every((s) => s.title == 'Special Topics II' && s.credits == 1.5), isTrue);

    await api.deleteCourse(admin, 'CSE 499', 8);
    expect((await api.fetchSections(semesterNo: 8)).where((s) => s.courseCode == 'CSE 499'),
        isEmpty);
    expect((await lastLog()).details, 'Deleted CSE 499 from Semester 8');
  });

  test('a course or section with enrolled students cannot be deleted', () async {
    await expectLater(api.deleteCourse(admin, 'CSE 443', 10),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('enrolled'))));
    await expectLater(api.deleteSectionGroup(admin, 10, 2),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('enrolled'))));
    expect((await api.fetchSections(semesterNo: 10)).where((s) => s.groupNo == 2), isNotEmpty);
  });

  test('opening and closing a section group', () async {
    final before = await api.fetchSections(semesterNo: 8);
    final next = before.map((s) => s.groupNo).reduce((a, b) => a > b ? a : b) + 1;
    await api.addSectionGroup(admin, 8, 20);
    final opened = (await api.fetchSections(semesterNo: 8)).where((s) => s.groupNo == next);
    expect({for (final s in opened) s.courseCode}, {for (final s in before) s.courseCode});
    expect(opened.every((s) => s.capacity == 20 && s.enrolled == 0), isTrue);

    await api.deleteSectionGroup(admin, 8, next);
    expect((await api.fetchSections(semesterNo: 8)).length, before.length);
    expect((await lastLog()).details, 'Closed Section $next of Semester 8');
  });

  test('notices: post, edit and delete', () async {
    final posted = await api.saveNotice(admin,
        Notice(id: '', title: ' Exam ', body: 'Room 501', category: 'Exam', createdAt: DateTime.now()));
    expect(posted.id, isNotEmpty);
    expect((await doc('notices/${posted.id}'))['createdAt'], isA<Timestamp>());
    final created = (await api.fetchNotices()).firstWhere((n) => n.id == posted.id).createdAt;

    await api.saveNotice(admin,
        Notice(id: posted.id, title: 'Exam', body: 'Room 502', category: 'Exam', pinned: true,
            createdAt: posted.createdAt));
    final edited = (await api.fetchNotices()).first;
    expect(edited.id, posted.id, reason: 'pinned notices come first');
    expect(edited.body, 'Room 502');
    expect(edited.createdAt, created, reason: 'editing keeps the posting time');
    expect((await lastLog()).details, 'Edited notice "Exam"');

    await api.deleteNotice(admin, posted.id);
    expect((await api.fetchNotices()).map((n) => n.id), isNot(contains(posted.id)));
    await expectLater(
        api.saveNotice(trina,
            Notice(id: '', title: 'x', body: 'y', category: 'General', createdAt: DateTime.now())),
        throwsA(isA<ApiException>()));
  });

  test('FAQs: add, edit and delete; new ones come after the seeded ones', () async {
    final added = await api.saveFaq(admin,
        const Faq(id: '', question: 'Where?', answer: 'Here', category: 'General', keywords: ['where']));
    expect((await api.fetchFaqs()).last.id, added.id);
    await api.saveFaq(admin,
        Faq(id: added.id, question: 'Where?', answer: 'There', category: 'General'));
    expect((await api.fetchFaqs()).last.answer, 'There');
    await api.deleteFaq(admin, added.id);
    expect((await api.fetchFaqs()).map((f) => f.id), isNot(contains(added.id)));
    expect((await lastLog()).details, 'Deleted FAQ');
  });
}
