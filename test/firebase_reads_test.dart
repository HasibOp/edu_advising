// Reading from Firestore (backend step B4).
//
// The fake Firestore is filled with the same seed data the real project has
// (tool/seed/seed_builder.dart, loaded the way tool/seed/seed.mjs does it). Every
// read of the online service must then give what the offline demo gives.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/models/student.dart';
import 'package:edu_advising/services/api_service.dart';
import 'package:edu_advising/services/catalog.dart';
import 'package:edu_advising/services/firebase_api_service.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

import '../tool/seed/seed_builder.dart';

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
Future<void> _load(FakeFirebaseFirestore db, Map<String, dynamic> data) async {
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

/// Everything the Catalog offers, as plain values, to compare two catalogs.
Map<String, Object> _catalogSnapshot() {
  final c = Catalog.instance;
  return {
    'days': [...c.days],
    'semesters': [
      for (final s in c.semesters)
        [s, c.groupCount(s), for (final x in c.coursesOf(s)) '${x.code}|${x.title}|${x.credits}'],
    ],
    'slots': [
      for (final s in c.allSlots)
        '${s.day}|${s.isLab}|${s.time}|${s.room}|${s.courseCode}|${s.sectionNo}|${s.faculty}|${s.isEee}',
    ],
    'faculty': [for (final f in c.faculty) '${f.name}|${f.shortForm}'],
    'prereq': [
      for (final s in c.semesters)
        for (final x in c.coursesOf(s)) '${x.code}:${c.prerequisitesOf(x.code).join(',')}',
    ],
    'exams': [
      for (final s in c.semesters)
        for (final x in c.coursesOf(s)) '${x.code}:${c.examDay(x.code, s)}',
    ],
  };
}

void main() {
  late Map<String, dynamic> seed;
  late FakeFirebaseFirestore db;
  late FirebaseApiService api;
  late MockApiService offline;

  setUpAll(() async {
    // Plain JSON, exactly like seed_data.json.
    seed = jsonDecode(jsonEncode(await buildSeedData())) as Map<String, dynamic>;
  });

  setUp(() async {
    Catalog.instance.useBundled();
    db = FakeFirebaseFirestore();
    await _load(db, seed);
    api = FirebaseApiService(
      auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'uid-233000001')),
      firestore: db,
    );
    offline = MockApiService(latency: Duration.zero);
  });

  tearDown(() => Catalog.instance.useBundled());

  List<Map<String, dynamic>> seedList(String name) =>
      [for (final x in seed[name] as List) x as Map<String, dynamic>];

  List<Map<String, dynamic>> seedStudents() => seedList('students');

  test('the catalog loaded from Firestore equals the one bundled in the app', () async {
    final bundled = _catalogSnapshot();
    expect(await api.restoreSession(), isNotNull);
    expect(_catalogSnapshot(), bundled);
  });

  test('the catalog really comes from Firestore, and logout restores the bundled copy', () async {
    await db.doc('catalog/prerequisites').update({
      'courses.CSE 225': ['CSE 115', 'MAT 999'],
    });
    await api.restoreSession();
    expect(Catalog.instance.prerequisitesOf('CSE 225'), ['CSE 115', 'MAT 999']);
    await api.logout();
    expect(Catalog.instance.prerequisitesOf('CSE 225'), isNot(contains('MAT 999')));
  });

  test('students, transcripts and finance match the offline demo', () async {
    final all = await api.fetchStudents();
    expect(all.map((s) => s.id), (await offline.fetchStudents()).map((s) => s.id));
    for (final s in seedStudents()) {
      final id = s['id'] as String;
      final online = await api.fetchStudent(id);
      expect(online.toJson(), Student.fromJson(s).toJson(), reason: id);
      expect(online.advisingDone, s['advisingDone'], reason: id);

      final transcript = await api.fetchTranscript(id);
      expect([for (final t in transcript) t.toJson()], s['transcript'], reason: id);

      final finance = await api.fetchFinance(id);
      expect(finance.toJson(), s['finance'], reason: id);
      expect([for (final p in finance.payments) p.toJson()], s['payments'], reason: id);
    }
  });

  test('an unknown student ID gives a clear message', () async {
    await expectLater(api.fetchStudent(' 999999999 '),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('999999999'))));
  });

  test('sections come back in the same order and with the same seats', () async {
    final online = await api.fetchSections();
    final mock = await offline.fetchSections();
    expect(online.length, mock.length);
    expect([for (final s in online) s.toJson()], [for (final s in mock) s.toJson()]);

    final third = await api.fetchSections(semesterNo: 3);
    expect(third, isNotEmpty);
    expect(third.every((s) => s.semesterNo == 3), isTrue);
    expect([for (final s in third) s.id],
        [for (final s in await offline.fetchSections(semesterNo: 3)) s.id]);
  });

  test('enrolments, waitlist and requests match the seed', () async {
    for (final s in seedStudents()) {
      final id = s['id'] as String;
      expect([for (final e in await api.fetchEnrollments(id)) e.toJson()],
          [for (final e in seedList('enrollments')) if (e['studentId'] == id && e['status'] == 'enrolled') e]
            ..sort((a, b) => (a['courseCode'] as String).compareTo(b['courseCode'] as String)),
          reason: id);

      final waits = await api.fetchWaitlist(id);
      final expected = [for (final w in seedList('waitlist')) if (w['studentId'] == id) w];
      expect(waits.length, expected.length, reason: id);
      for (var i = 0; i < waits.length; i++) {
        expect(waits[i].sectionId, expected[i]['sectionId']);
        expect(waits[i].position, expected[i]['position']);
      }

      final mine = await api.fetchMyRequests(id);
      expect({for (final r in mine) r.id},
          {for (final r in seedList('extraRequests')) if (r['studentId'] == id) r['id']},
          reason: id);
    }

    for (final e in seedList('enrollments').take(2)) {
      final online = await api.fetchSectionEnrollments(e['sectionId'] as String);
      expect(online.map((x) => x.id), contains(e['id']));
    }
    for (final w in seedList('waitlist')) {
      final queue = await api.fetchSectionWaitlist(w['sectionId'] as String);
      expect(queue.map((x) => x.position), [for (var i = 1; i <= queue.length; i++) i]);
      expect(queue.map((x) => x.studentId), contains(w['studentId']));
    }
  });

  test('faculty see the requests of their sections, the Dean sees all', () async {
    final requests = seedList('extraRequests');
    const dean = AppUser(
        id: 'Dr. MK', role: UserRole.instructor, name: 'Dean', shortName: 'Dr. MK', isDean: true);
    expect((await api.fetchRequestsFor(dean)).length, requests.length);
    expect((await api.fetchRequestsFor(dean)).first.isPending, isTrue);

    final teachers = {for (final r in requests) ...(r['facultyShorts'] as List).cast<String>()};
    expect(teachers, isNotEmpty);
    for (final t in teachers) {
      final staff = AppUser(id: t, role: UserRole.instructor, name: t, shortName: t);
      expect({for (final r in await api.fetchRequestsFor(staff)) r.id},
          {for (final r in requests) if ((r['facultyShorts'] as List).contains(t)) r['id']},
          reason: t);
    }
  });

  test('notices, FAQs, audit log and windows match the offline demo', () async {
    expect([for (final n in await api.fetchNotices()) n.id],
        [for (final n in await offline.fetchNotices()) n.id]);
    expect([for (final n in await api.fetchNotices()) n.toJson()], seedList('notices'));
    expect([for (final f in await api.fetchFaqs()) f.toJson()], seedList('faqs'));
    // Online the log is sorted by time, newest first (the demo keeps insertion order).
    final logs = await api.fetchAuditLogs();
    expect([for (final a in logs) a.toJson()], unorderedEquals(seedList('auditLogs')));
    for (var i = 1; i < logs.length; i++) {
      expect(logs[i - 1].timestamp.isBefore(logs[i].timestamp), isFalse);
    }
    expect((await api.fetchWindows()).toJson(), seed['windows']);
  });

  test('notice read marks are kept per user', () async {
    expect(await api.fetchReadNoticeIds('Dr. MK'), isEmpty);
    await api.markNoticeRead('Dr. MK', 'N1');
    await api.markNoticeRead('Dr. MK', 'N2');
    await api.markNoticeRead('Dr. MK', 'N1');
    expect(await api.fetchReadNoticeIds('Dr. MK'), {'N1', 'N2'});
    expect((await db.doc('noticeReads/DRMK').get()).data(), {
      'ids': ['N1', 'N2'],
    });
    expect(await api.fetchReadNoticeIds('233000001'), isEmpty);
  });

  test('notifications are newest first and can be marked read', () async {
    final byUser = <String, List<Map<String, dynamic>>>{};
    for (final n in seedList('notifications')) {
      byUser.putIfAbsent(n['userId'] as String, () => []).add(n);
    }
    expect(byUser, isNotEmpty);
    for (final MapEntry(key: user, value: items) in byUser.entries) {
      final online = await api.fetchNotifications(user);
      expect({for (final n in online) n.id}, {for (final n in items) n['id']});
      for (var i = 1; i < online.length; i++) {
        expect(online[i - 1].createdAt.isBefore(online[i].createdAt), isFalse);
      }
      await api.markNotificationsRead(user);
      expect((await api.fetchNotifications(user)).every((n) => n.read), isTrue);
    }
  });

  test('a student updates contact details and photo', () async {
    final updated = await api.updateContact('233000001',
        phone: '01700000000',
        email: 'me@example.com',
        presentAddress: 'Dhaka',
        emergencyContact: 'Mother 01800000000');
    expect(updated.phone, '01700000000');
    expect(updated.presentAddress, 'Dhaka');

    final photo = Uint8List.fromList(List.filled(2000, 7));
    final withPhoto = await api.updatePhoto('233000001', photo);
    expect(withPhoto.photoUrl, startsWith('data:image/jpeg;base64,'));
    expect(base64Decode(withPhoto.photoUrl.split(',').last), photo);

    await expectLater(
        api.updatePhoto('233000001', Uint8List(FirebaseApiService.maxPhotoBytes + 1)),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('too large'))));
    expect((await api.updatePhoto('233000001', null)).photoUrl, isEmpty);
  });

  test('a refused read becomes a clear message', () async {
    whenCalling(Invocation.method(#get, null))
        .on(db.collection('settings').doc('windows'))
        .thenThrow(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
    await expectLater(
        api.fetchWindows(),
        throwsA(isA<ApiException>().having(
            (e) => e.message, 'message', 'You do not have permission to do that.')));
  });
}
