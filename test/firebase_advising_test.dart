// The advising core of the online version (backend step B5): what the
// transactions write to Firestore. The rules themselves are tested on both
// backends in advising_flow_test.dart.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/models/course.dart';
import 'package:edu_advising/services/api_service.dart';
import 'package:edu_advising/services/firebase_api_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FirebaseApiService api;
  const dean = AppUser(
      id: 'Dr. MK', role: UserRole.instructor, name: 'Dr. MK', isDean: true, shortName: 'Dr. MK');

  setUp(() async {
    db = await seededFirestore();
    api = await fakeOnlineBackend(db: db);
  });

  Future<CourseSection> section(String code, int sem, int g) async =>
      (await api.fetchSections(semesterNo: sem))
          .firstWhere((s) => s.courseCode == code && s.groupNo == g);

  Future<Map<String, dynamic>> doc(String path) async => (await db.doc(path).get()).data()!;

  Future<int> count(String collection) async => (await db.collection(collection).get()).size;

  /// The student's `activeEnrollments` must always list exactly the active enrolments.
  Future<void> expectConsistent(String studentId) async {
    final student = await doc('students/$studentId');
    final active = await api.fetchEnrollments(studentId);
    expect((student['activeEnrollments'] as Map).keys.toSet(), {for (final e in active) e.sectionId},
        reason: studentId);
  }

  test('an enrolment writes the enrolment, the seat, the student and the audit log', () async {
    final s = await section('CSE 459', 10, 3);
    final logsBefore = await count('auditLogs');
    await api.enrollSelected('233000001', [s.id]);

    final e = await doc('enrollments/233000001_${s.id}');
    expect(e['status'], 'enrolled');
    expect(e['type'], 'regular');
    expect(e['createdAt'], isA<Timestamp>());

    final part = (await doc('sections/${s.id}'))['parts']['${s.parts.first.sectionNo}'] as Map;
    expect(part['enrolled'], s.parts.first.enrolled + 1);
    expect(part['roomCapacity'], isNotNull, reason: 'other part fields stay');
    expect(part['capacity'], s.parts.first.capacity);
    expect(part['lastAt'], isA<Timestamp>(),
        reason: 'the rules see that seat and enrolment were written together');

    final student = await doc('students/233000001');
    expect(student['lockedGroup'], 3);
    expect((student['activeEnrollments'] as Map)[s.id]['courseCode'], 'CSE 459');
    expect(student['phone'], isNotEmpty, reason: 'the rest of the student stays');

    expect(await count('auditLogs'), logsBefore + 1);
    final log = (await api.fetchAuditLogs()).first;
    expect(log.details, 'Enrolled in ${s.label}');
    expect(log.actorId, '233000001');
  });

  test('a failed check writes nothing at all', () async {
    final group3 = (await api.fetchSections(semesterNo: 10)).where((s) => s.groupNo == 3).toList();
    final before = [await count('enrollments'), await count('auditLogs'), await count('notifications')];
    await expectLater(api.enrollSelected('233000005', [for (final s in group3) s.id]),
        throwsA(isA<ApiException>()));
    expect([await count('enrollments'), await count('auditLogs'), await count('notifications')],
        before);
    for (final s in group3) {
      expect((await section(s.courseCode, 10, 3)).enrolled, s.enrolled);
    }
    expect((await doc('students/233000005'))['activeEnrollments'], isEmpty);
  });

  test('the last seat goes to one student only', () async {
    final s = await section('CSE 459', 10, 4);
    await api.changeSeats(dean, s.id, s.parts.first.enrolled + 1);
    expect((await section('CSE 459', 10, 4)).seatsLeft, 1);

    await api.enrollSelected('233000001', [s.id]);
    await expectLater(api.enrollSelected('233000003', [s.id]),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('is full'))));
    final after = await section('CSE 459', 10, 4);
    expect(after.isFull, isTrue);
    expect(after.enrolled, s.enrolled + 1);
    expect(await api.fetchEnrollments('233000003'), isEmpty);
  });

  test('a drop frees the seat, promotes the waitlist and tells both students', () async {
    final s = await section('CSE 459', 10, 4);
    await api.changeSeats(dean, s.id, s.parts.first.enrolled + 1);
    final taken = (await api.enrollSelected('233000001', [s.id])).single;

    final w = await api.joinWaitlist('233000003', s.id);
    expect(w.id, '233000003_${s.id}');
    expect(w.position, 1);
    expect((await api.fetchSectionWaitlist(s.id)).single.studentId, '233000003');

    await api.staffDrop(dean, taken.id);
    final dropped = await doc('enrollments/${taken.id}');
    expect(dropped['status'], 'dropped');
    expect(dropped['droppedBy'], 'Dr. MK');
    expect(dropped['droppedAt'], isA<Timestamp>());

    expect((await api.fetchEnrollments('233000003')).single.sectionId, s.id);
    expect((await api.fetchEnrollments('233000003')).single.byUser, 'waitlist');
    expect((await section('CSE 459', 10, 4)).isFull, isTrue);
    expect((await db.doc('waitlist/${w.id}').get()).exists, isFalse);
    expect((await api.fetchNotifications('233000001')).map((n) => n.title),
        contains('Course dropped'));
    expect((await api.fetchNotifications('233000003')).map((n) => n.title),
        contains('You got a seat!'));
    expect((await api.fetchAuditLogs()).map((l) => l.details),
        contains('Promoted from waitlist into ${s.label}'));
    await expectConsistent('233000001');
    await expectConsistent('233000003');
  });

  test('leaving the waitlist removes the entry', () async {
    final full = await section('CSE 443', 10, 1);
    final w = await api.joinWaitlist('233000001', full.id);
    expect(w.position, 2, reason: '233000012 waits first in the demo data');
    await api.leaveWaitlist(w.id);
    expect(await api.fetchWaitlist('233000001'), isEmpty);
    expect((await api.fetchSectionWaitlist(full.id)).single.position, 1);
  });

  test('a staff drop of the whole section list clears the lock in Firestore', () async {
    for (final e in await api.fetchEnrollments('233000002')) {
      await api.staffDrop(dean, e.id);
    }
    final student = await doc('students/233000002');
    expect(student['lockedGroup'], isNull);
    expect(student['activeEnrollments'], isEmpty);
    expect((await api.fetchNotifications('233000002')).where((n) => n.title == 'Course dropped'),
        hasLength(3));
  });

  test('a seat change keeps the other parts and the room capacity', () async {
    final s = await section('PHY 102', 2, 1);
    final second = s.parts[1];
    await api.changeSeats(dean, s.id, second.enrolled, partNo: second.sectionNo);
    final parts = (await doc('sections/${s.id}'))['parts'] as Map;
    expect(parts['${second.sectionNo}']['capacity'], second.enrolled);
    expect(parts['${s.parts.first.sectionNo}']['capacity'], s.parts.first.capacity);
    expect(parts['${second.sectionNo}']['roomCapacity'], isNotNull);
  });

  test('activeEnrollments stays in step with the enrolments', () async {
    final a = await section('CSE 463', 10, 3);
    final b = await section('CSE 459', 10, 3);
    await api.enrollSelected('233000001', [a.id, b.id]);
    await expectConsistent('233000001');
    final first = (await api.fetchEnrollments('233000001')).first;
    await api.staffDrop(dean, first.id);
    await expectConsistent('233000001');
    await api.staffAdvise(dean, '233000001', [first.sectionId]);
    await expectConsistent('233000001');
    expect((await doc('enrollments/${first.id}'))['status'], 'enrolled',
        reason: 'enrolling again re-uses the same enrolment ID');
  });

  // Seat counts are written as increments; that two phones at the same
  // moment never lose a seat is shown on the Firestore emulator
  // (tool/rules_test/concurrency.test.mjs), which runs real parallel commits.
  test('an enrolment takes one seat and a drop gives one back, next to other phones', () async {
    final s = await section('CSE 459', 10, 3);
    final key = '${s.parts.first.sectionNo}';
    // Another phone took a seat a moment ago.
    await db.doc('sections/${s.id}').update({'parts.$key.enrolled': FieldValue.increment(1)});
    await api.enrollSelected('233000001', [s.id]);
    final part = (await doc('sections/${s.id}'))['parts'][key] as Map;
    expect(part['enrolled'], s.parts.first.enrolled + 2);

    final e = (await api.fetchEnrollments('233000001')).single;
    await api.staffDrop(dean, e.id);
    expect(((await doc('sections/${s.id}'))['parts'][key] as Map)['enrolled'],
        s.parts.first.enrolled + 1);
  });
}
