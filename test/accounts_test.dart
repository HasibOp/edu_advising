// Accounts, finance and special consideration (backend step B7). Like the
// advising tests, every test runs on both backends: the offline demo and the
// online version on a fake Firestore with the seed data.
import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/models/portal.dart';
import 'package:edu_advising/models/special_request.dart';
import 'package:edu_advising/models/student.dart';
import 'package:edu_advising/services/api_service.dart';
import 'package:edu_advising/services/catalog.dart';
import 'package:edu_advising/services/firebase_api_service.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backend.dart';

/// Signs in with a username and role; throws [ApiException] when refused.
typedef SignIn = Future<AppUser> Function(String username, UserRole role);

void main() {
  group('offline demo', () {
    accountTests(() async {
      final api = MockApiService(latency: Duration.zero);
      return (api, (String u, UserRole r) => api.login(u, 'secret1', r));
    });
  });
  group('online (Firestore)', () {
    accountTests(() async {
      final db = await seededFirestore();
      final api = await fakeOnlineBackend(db: db);
      // The real login code, against the same database, as the user's uid.
      return (
        api,
        (String u, UserRole r) => FirebaseApiService(
              auth: MockFirebaseAuth(mockUser: MockUser(uid: 'uid-${Catalog.facultyKey(u)}')),
              firestore: db,
            ).login(u, 'secret1', r),
      );
    }, online: true);
  });
}

void accountTests(Future<(ApiService, SignIn)> Function() create, {bool online = false}) {
  late ApiService api;
  late SignIn signIn;
  const admin = AppUser(id: 'admin', role: UserRole.admin, name: 'Administrator');
  const trina =
      AppUser(id: 'TRINA', role: UserRole.instructor, name: 'Trina', shortName: 'TRINA');

  setUp(() async => (api, signIn) = await create());
  tearDown(() => Catalog.instance.useBundled());

  const newStudent = Student(
    id: '233000013',
    name: 'Nusrat Jahan',
    semesterNo: 3,
    batch: 'Spring 2026',
    phone: '01811111111',
    email: 'nusrat@example.com',
  );

  Matcher refused([String? text]) => throwsA(isA<ApiException>()
      .having((e) => e.message, 'message', text == null ? anything : contains(text)));

  test('the Administrator creates a student who can then sign in', () async {
    final s = await api.createStudent(admin, newStudent, password: 'secret1');
    expect(s.id, '233000013');
    expect(s.clearanceStatus, ClearanceStatus.cleared, reason: 'no dues yet');
    expect((await api.fetchStudents()).map((x) => x.id), contains('233000013'));
    expect((await signIn('233000013', UserRole.student)).name, 'Nusrat Jahan');
    expect(await api.fetchEnrollments('233000013'), isEmpty);
    expect((await api.fetchFinance('233000013')).dues, 0);
    expect((await api.fetchAuditLogs()).first.action, AuditAction.accountChange);
    if (online) expect(createdLogins.keys, ['233000013@eduadvising.app']);
  });

  test('wrong student details, a short password or a non-admin are refused', () async {
    await expectLater(api.createStudent(admin, newStudent, password: '123'), refused('6 characters'));
    await expectLater(
        api.createStudent(admin, newStudent.copyWith(id: '12345'), password: 'secret1'),
        refused('9 digits'));
    await expectLater(api.createStudent(admin, newStudent.copyWith(semesterNo: 99), password: 'secret1'),
        refused('semester'));
    await expectLater(api.createStudent(admin, newStudent.copyWith(name: ' '), password: 'secret1'),
        refused('name'));
    await expectLater(
        api.createStudent(admin, newStudent.copyWith(id: '233000001'), password: 'secret1'),
        refused('already exists'));
    await expectLater(api.createStudent(trina, newStudent, password: 'secret1'),
        refused('Only the Administrator'));
  });

  test('editing a student keeps a hand-set clearance; the semester is locked by courses', () async {
    await api.setClearance(admin, '233000004', ClearanceAction.give);
    final before = await api.fetchStudent('233000004');
    final edited = await api.updateStudent(
        admin, before.copyWith(phone: '01999999999', presentAddress: 'Chattogram'));
    expect(edited.phone, '01999999999');
    expect(edited.presentAddress, 'Chattogram');
    expect(edited.clearanceStatus, ClearanceStatus.cleared);

    final tanvir = await api.fetchStudent('233000002');
    await expectLater(api.updateStudent(admin, tanvir.copyWith(semesterNo: 9)),
        refused('Drop the student'));
    final moved = await api.updateStudent(admin, before.copyWith(semesterNo: 9));
    expect(moved.semesterNo, 9);
  });

  test('turning special consideration off recalculates the clearance', () async {
    final s = await api.fetchStudent('233000003');
    expect(s.clearanceStatus, ClearanceStatus.special);
    expect(s.dues, greaterThan(0));
    final after = await api.updateStudent(admin, s.copyWith(specialConsideration: false));
    expect(after.clearanceStatus, ClearanceStatus.notCleared);
    expect((await api.fetchNotifications('233000003')).first.title, 'Accounts clearance updated');
  });

  test('fees and payments set the dues and the clearance', () async {
    await api.createStudent(admin, newStudent, password: 'secret1');
    var f = await api.updateFinance(admin, '233000013',
        semesterFee: 60000, waiver: 10000, previousDues: 0, requiredAmount: 20000);
    expect(f.dues, 50000);
    expect((await api.fetchStudent('233000013')).clearanceStatus, ClearanceStatus.notCleared);

    final payment = Payment(
        date: DateTime(2026, 12, 4), amount: 50000, type: 'Bank deposit', txnId: 'BD1', verifiedBy: 'Accounts Office');
    f = await api.addPayment(admin, '233000013', payment);
    expect(f.paid, 50000);
    expect(f.dues, 0);
    expect(f.payments.single.txnId, 'BD1');
    final cleared = await api.fetchStudent('233000013');
    expect(cleared.clearanceStatus, ClearanceStatus.cleared);
    expect(cleared.paidAmount, 50000);
    expect((await api.fetchNotifications('233000013')).first.title, 'Accounts clearance updated');

    await expectLater(api.addPayment(admin, '233000013', payment), refused('already recorded'));
    await expectLater(
        api.addPayment(admin, '233000013',
            Payment(date: DateTime(2026, 12, 4), amount: 0, type: '', txnId: 'X', verifiedBy: '')),
        refused('more than 0'));
    await expectLater(
        api.updateFinance(admin, '233000013',
            semesterFee: -1, waiver: 0, previousDues: 0, requiredAmount: 0),
        refused('negative'));

    f = await api.deletePayment(admin, '233000013', 'BD1');
    expect(f.paid, 0);
    expect(f.payments, isEmpty);
    expect((await api.fetchStudent('233000013')).clearanceStatus, ClearanceStatus.notCleared);
    await expectLater(api.deletePayment(admin, '233000013', 'BD1'), refused('No payment'));
  });

  test('a deleted student cannot sign in; the same ID can be added again', () async {
    await expectLater(api.deleteStudent(admin, '233000002'), refused('still has courses'));
    await api.createStudent(admin, newStudent, password: 'secret1');
    await api.deleteStudent(admin, '233000013');
    await expectLater(api.fetchStudent('233000013'), refused());
    expect((await api.fetchStudents()).map((s) => s.id), isNot(contains('233000013')));
    await expectLater(signIn('233000013', UserRole.student), refused());

    await api.createStudent(admin, newStudent.copyWith(name: 'Nusrat J.'), password: 'secret2');
    expect((await signIn('233000013', UserRole.student)).name, 'Nusrat J.');
    if (online) {
      expect(createdLogins.length, 1, reason: 'the old login is enabled again, not created twice');
    }
  });

  test('faculty accounts: create, sign in, edit, delete', () async {
    const f = Faculty(name: 'Ms. Farhana Islam', shortForm: 'FI', emailAddress: 'fi@example.com');
    final created = await api.createFaculty(admin, f, password: 'secret1');
    expect(created.shortForm, 'FI');
    expect((await api.fetchFaculty()).map((x) => x.shortForm), contains('FI'));
    expect(Catalog.instance.facultyByShort('FI')?.email, 'fi@example.com');
    final user = await signIn('FI', UserRole.instructor);
    expect(user.shortName, 'FI');
    expect(user.isDean, isFalse);

    await expectLater(api.createFaculty(admin, f, password: 'secret1'), refused('already exists'));
    await expectLater(
        api.createFaculty(admin, const Faculty(name: 'X', shortForm: '1234'), password: 'secret1'),
        refused());
    await expectLater(
        api.createFaculty(admin, const Faculty(name: 'X', shortForm: 'admin'), password: 'secret1'),
        refused('reserved'));

    final edited = await api.updateFaculty(admin,
        const Faculty(name: 'Dr. Farhana Islam', shortForm: 'fi', positionTitle: 'Lecturer'));
    expect(edited.shortForm, 'FI', reason: 'the short form (username) does not change');
    expect((await api.fetchFaculty()).firstWhere((x) => x.shortForm == 'FI').position, 'Lecturer');
    expect(Catalog.instance.facultyName('FI'), 'Dr. Farhana Islam');

    await api.deleteFaculty(admin, 'FI');
    expect((await api.fetchFaculty()).map((x) => x.shortForm), isNot(contains('FI')));
    await expectLater(signIn('FI', UserRole.instructor), refused());
    await expectLater(api.deleteFaculty(admin, 'Dr. MK'), refused('Dean'));
  });

  test('special consideration: apply, withdraw, reject, approve', () async {
    await expectLater(api.applySpecialConsideration('233000004', '  '), refused('comment'));
    await expectLater(api.applySpecialConsideration('233000001', 'Please'),
        refused('already cleared'));

    final first = await api.applySpecialConsideration('233000004', ' Family emergency ');
    expect(first.status, SpecialStatus.pending);
    expect(first.comment, 'Family emergency');
    await expectLater(api.applySpecialConsideration('233000004', 'Again'), refused('pending'));
    expect((await api.fetchNotifications('admin')).first.title, 'Special consideration request');

    await api.withdrawSpecialRequest(first.id);
    await expectLater(api.withdrawSpecialRequest(first.id), refused('pending'));

    final second = await api.applySpecialConsideration('233000004', 'Paid half');
    final rejected = await api.decideSpecialRequest(admin, second.id, false, 'Pay 50% first');
    expect(rejected.status, SpecialStatus.rejected);
    expect(rejected.adminComment, 'Pay 50% first');
    expect((await api.fetchStudent('233000004')).clearanceStatus, ClearanceStatus.notCleared);
    expect((await api.fetchNotifications('233000004')).first.title,
        'Special consideration rejected');

    final third = await api.applySpecialConsideration('233000004', 'Paid 50%');
    await expectLater(api.decideSpecialRequest(trina, third.id, true, ''), refused());
    await api.decideSpecialRequest(admin, third.id, true, '');
    final s = await api.fetchStudent('233000004');
    expect(s.clearanceStatus, ClearanceStatus.special);
    expect(s.specialConsideration, isTrue);
    await expectLater(api.decideSpecialRequest(admin, third.id, false, ''), refused('already'));

    final mine = await api.fetchSpecialRequests(studentId: '233000004');
    expect(mine.map((r) => r.status),
        unorderedEquals([SpecialStatus.withdrawn, SpecialStatus.rejected, SpecialStatus.approved]));
    expect((await api.fetchSpecialRequests()).length, 3);
    expect((await api.fetchAuditLogs()).first.action, AuditAction.specialDecided);
  });
}
