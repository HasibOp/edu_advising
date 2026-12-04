// Login, session and logout of the online backend (B3), with Firebase mocks.
import 'package:edu_advising/main.dart';
import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/services/api_service.dart';
import 'package:edu_advising/services/firebase_api_service.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

void main() {
  late FakeFirebaseFirestore db;

  Future<FirebaseApiService> service({
    required String uid,
    Map<String, dynamic>? profile,
    bool signedIn = false,
  }) async {
    db = FakeFirebaseFirestore();
    if (profile != null) await db.collection('users').doc(uid).set(profile);
    final auth = MockFirebaseAuth(signedIn: signedIn, mockUser: MockUser(uid: uid));
    return FirebaseApiService(auth: auth, firestore: db);
  }

  const student = {
    'username': '233000001',
    'role': 'student',
    'name': 'Ayesha Siddika',
    'isDean': false,
    'disabled': false,
  };
  const dean = {
    'username': 'Dr. MK',
    'role': 'instructor',
    'name': 'Dr. K.M. Mohibul Kabir',
    'shortName': 'Dr. MK',
    'isDean': true,
    'disabled': false,
  };

  test('usernames map to the hidden emails the seed script created', () {
    expect(FirebaseApiService.emailFor('233000001'), '233000001@eduadvising.app');
    expect(FirebaseApiService.emailFor('Dr. MK'), 'drmk@eduadvising.app');
    expect(FirebaseApiService.emailFor(' dr mk '), 'drmk@eduadvising.app');
    expect(FirebaseApiService.emailFor('admin'), 'admin@eduadvising.app');
  });

  test('a student signs in with the right role', () async {
    final api = await service(uid: 'u1', profile: student);
    final user = await api.login('233000001', 'secret1', UserRole.student);
    expect(user.id, '233000001');
    expect(user.name, 'Ayesha Siddika');
    expect(user.role, UserRole.student);
    expect(api.usesRealPasswords, isTrue);
  });

  test('the Dean signs in as an instructor and gets isDean', () async {
    final api = await service(uid: 'u2', profile: dean);
    final user = await api.login('Dr. MK', 'secret1', UserRole.instructor);
    expect(user.isDean, isTrue);
    expect(user.shortName, 'Dr. MK');
  });

  test('a wrong role is refused and the login is signed out again', () async {
    final api = await service(uid: 'u1', profile: student);
    await expectLater(
      api.login('233000001', 'secret1', UserRole.instructor),
      throwsA(isA<ApiException>().having((e) => e.message, 'message',
          contains('No instructor account found for "233000001"'))),
    );
    expect(await api.restoreSession(), isNull);
  });

  test('a disabled account or a login without a profile is refused', () async {
    final disabled = await service(uid: 'u3', profile: {...student, 'disabled': true});
    await expectLater(disabled.login('233000001', 'secret1', UserRole.student),
        throwsA(isA<ApiException>()));
    final noProfile = await service(uid: 'u4');
    await expectLater(noProfile.login('233000001', 'secret1', UserRole.student),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('not active'))));
  });

  test('a wrong password shows a clear message', () async {
    db = FakeFirebaseFirestore();
    final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u1'));
    whenCalling(Invocation.method(#signInWithEmailAndPassword, null))
        .on(auth)
        .thenThrow(FirebaseAuthException(code: 'invalid-credential'));
    final api = FirebaseApiService(auth: auth, firestore: db);
    await expectLater(
      api.login('233000001', 'wrong1', UserRole.student),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', 'Wrong username or password.')),
    );
  });

  test('empty username or password is refused before contacting Firebase', () async {
    final api = await service(uid: 'u1', profile: student);
    expect(() => api.login(' ', 'x', UserRole.student), throwsA(isA<ApiException>()));
    expect(() => api.login('233000001', '', UserRole.student), throwsA(isA<ApiException>()));
  });

  test('the session is restored on the next start and cleared by logout', () async {
    final api = await service(uid: 'u1', profile: student, signedIn: true);
    final restored = await api.restoreSession();
    expect(restored?.id, '233000001');
    await api.logout();
    expect(await api.restoreSession(), isNull);
  });

  testWidgets('long-pressing the logo switches to the offline demo and back', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final online = await tester.runAsync(() => service(uid: 'u1', profile: student));
    await tester.pumpWidget(EduAdvisingApp(
      api: online!,
      offlineApi: () => MockApiService(latency: Duration.zero),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Offline demo'), findsNothing);
    expect(find.text('Demo accounts'), findsOneWidget);

    await tester.longPress(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(find.text('Offline demo'), findsOneWidget);
    expect(find.text('Demo accounts (any password)'), findsOneWidget);

    await tester.longPress(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(find.text('Offline demo'), findsNothing);
  });
}
