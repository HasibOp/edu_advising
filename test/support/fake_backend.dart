// A fake online backend for tests: fake_cloud_firestore filled with the same
// seed data as the real project (tool/seed/seed_builder.dart, loaded the way
// tool/seed/seed.mjs does it), and FirebaseApiService on top of it.
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:edu_advising/services/firebase_api_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';

import '../../tool/seed/seed_builder.dart';

Map<String, dynamic>? _seed;

/// The seed data as plain JSON, exactly like seed_data.json (built once).
Future<Map<String, dynamic>> seedData() async =>
    _seed ??= jsonDecode(jsonEncode(await buildSeedData())) as Map<String, dynamic>;

/// A fresh fake Firestore with the seed loaded.
Future<FakeFirebaseFirestore> seededFirestore() async {
  final db = FakeFirebaseFirestore();
  await loadSeed(db, await seedData());
  return db;
}

/// Logins "created" by the fake backend (email -> password), like Firebase Auth.
final Map<String, String> createdLogins = {};

/// The online service on a fresh seeded fake Firestore, signed in as [uid].
/// New logins get the uid `uid-<KEY>`, like the seeded ones.
Future<FirebaseApiService> fakeOnlineBackend({
  FakeFirebaseFirestore? db,
  String uid = 'uid-233000001',
}) async {
  createdLogins.clear();
  return FirebaseApiService(
    auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)),
    firestore: db ?? await seededFirestore(),
    createLogin: (email, password) async {
      if (createdLogins.containsKey(email)) {
        throw FirebaseAuthException(code: 'email-already-in-use');
      }
      createdLogins[email] = password;
      return 'uid-${email.split('@').first.toUpperCase()}';
    },
  );
}

/// Same date fields as seed.mjs: ISO text there becomes a Firestore timestamp.
const _dateFields = {'createdAt', 'decidedAt', 'droppedAt', 'timestamp', 'date', 'opensAt', 'closesAt'};

Object? _withTimestamps(Object? v) => switch (v) {
      final Map m => {
          for (final e in m.entries)
            e.key as String: _dateFields.contains(e.key) && e.value is String
                ? Timestamp.fromDate(DateTime.parse(e.value as String))
                : _withTimestamps(e.value),
        },
      final List l => [for (final x in l) _withTimestamps(x)],
      _ => v,
    };

String _codeId(String code) => code.replaceAll(RegExp(r'\s+'), '');

/// The Dart twin of `writeAll` in tool/seed/seed.mjs (user IDs are `uid-<key>`).
Future<void> loadSeed(FakeFirebaseFirestore db, Map<String, dynamic> data) async {
  Future<void> set(String path, Map<String, dynamic> doc) =>
      db.doc(path).set(_withTimestamps(doc)! as Map<String, dynamic>);

  for (final u in data['users'] as List) {
    await set('users/uid-${u['key']}', {
      'username': u['username'],
      'key': u['key'],
      'role': u['role'],
      'name': u['name'],
      'shortName': u['shortName'],
      'isDean': u['isDean'] ?? false,
      'disabled': false,
    });
    await set('usernames/${u['key']}', {
      'uid': 'uid-${u['key']}',
      'email': '${(u['key'] as String).toLowerCase()}@eduadvising.app',
      'username': u['username'],
      'role': u['role'],
    });
  }
  for (final f in data['faculty'] as List) {
    await set('faculty/${f['key']}', f as Map<String, dynamic>);
  }
  final catalog = data['catalog'] as Map<String, dynamic>;
  await set('catalog/routine', {
    'days': catalog['routine']['days'],
    'rows': [
      for (final r in catalog['routine']['rows'] as List)
        {'day': r[0], 'type': r[1], 'time': r[2], 'room': r[3], 'course': r[4], 'faculty': r[5]},
    ],
  });
  await set('catalog/exams', {'semesters': catalog['exams']});
  await set('catalog/prerequisites', {'courses': catalog['prerequisites']});
  await set('catalog/offer', {'semesters': catalog['offer']});
  for (final s in data['sections'] as List) {
    await set('sections/${s['id']}', s as Map<String, dynamic>);
  }
  for (final s in data['students'] as List) {
    final student = Map<String, dynamic>.from(s as Map)
      ..remove('transcript')
      ..remove('finance')
      ..remove('payments');
    final id = s['id'];
    await set('students/$id', {...student, 'photo': ''});
    for (final t in s['transcript'] as List) {
      await set('students/$id/transcript/${_codeId(t['courseCode'] as String)}', t as Map<String, dynamic>);
    }
    await set('students/$id/finance/summary', s['finance'] as Map<String, dynamic>);
    final payments = s['payments'] as List;
    for (var i = 0; i < payments.length; i++) {
      final txn = payments[i]['txnId'] as String? ?? '';
      await set('students/$id/payments/${txn.isEmpty ? 'P${i + 1}' : txn}', payments[i] as Map<String, dynamic>);
    }
  }
  for (final e in data['enrollments'] as List) {
    await set('enrollments/${e['id']}', e as Map<String, dynamic>);
  }
  for (final w in data['waitlist'] as List) {
    final rest = Map<String, dynamic>.from(w as Map)
      ..remove('id')
      ..remove('position');
    await set('waitlist/${w['studentId']}_${w['sectionId']}', rest);
  }
  for (final r in data['extraRequests'] as List) {
    await set('extraRequests/${r['id']}', r as Map<String, dynamic>);
  }
  for (final n in data['notices'] as List) {
    await set('notices/${n['id']}', {...n as Map<String, dynamic>, 'createdBy': 'admin'});
  }
  for (final f in data['faqs'] as List) {
    await set('faqs/${f['id']}', f as Map<String, dynamic>);
  }
  for (final n in data['notifications'] as List) {
    await set('notifications/${n['id']}', n as Map<String, dynamic>);
  }
  for (final a in data['auditLogs'] as List) {
    await set('auditLogs/${a['id']}', a as Map<String, dynamic>);
  }
  await set('settings/windows', data['windows'] as Map<String, dynamic>);
}

