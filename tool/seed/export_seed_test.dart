// Exports the app's demo data to tool/seed/seed_data.json for the Firebase seed.
//
// Run from the project folder:
//   flutter test tool/seed/export_seed_test.dart
//
// It starts the same MockApiService the offline demo uses, so Firebase starts with
// exactly the same data: sections and simulated seats, routine, exams, faculty,
// prerequisites, the 12 demo students (transcripts, finance, payments), demo
// enrolments, waitlist, extra requests, notices, FAQs, notifications, windows and
// audit entries. Then run tool/seed/seed.mjs to load the file into Firestore.
import 'dart:convert';
import 'dart:io';

import 'package:edu_advising/data/demo_data.dart';
import 'package:edu_advising/data/exam_data.dart';
import 'package:edu_advising/data/misc_data.dart';
import 'package:edu_advising/data/offer_data.dart';
import 'package:edu_advising/data/routine_data.dart';
import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/services/catalog.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:edu_advising/utils/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('export seed data', () async {
    final api = MockApiService(latency: Duration.zero);
    final catalog = Catalog.instance;
    final dean = AppUser(
      id: AppConfig.deanShortForm,
      role: UserRole.instructor,
      name: catalog.facultyName(AppConfig.deanShortForm),
      shortName: AppConfig.deanShortForm,
      isDean: true,
    );

    // Accounts: every demo student, every faculty member, the Administrator.
    final students = await api.fetchStudents();
    final users = <Map<String, dynamic>>[
      for (final s in students)
        {'username': s.id, 'key': Catalog.facultyKey(s.id), 'role': 'student', 'name': s.name},
      for (final f in catalog.faculty)
        {
          'username': f.shortForm,
          'key': Catalog.facultyKey(f.shortForm),
          'role': 'instructor',
          'name': f.name,
          'shortName': f.shortForm,
          'isDean': Catalog.facultyKey(f.shortForm) == Catalog.facultyKey(AppConfig.deanShortForm),
        },
      {'username': 'admin', 'key': 'ADMIN', 'role': 'admin', 'name': 'Administrator'},
    ];
    final keys = users.map((u) => u['key']).toSet();
    expect(keys.length, users.length, reason: 'two accounts share a username key');

    // Sections: parts as a map keyed by section number, plus who teaches and prerequisites.
    final sections = [
      for (final s in await api.fetchSections())
        {
          'id': s.id,
          'courseCode': s.courseCode,
          'title': s.title,
          'credits': s.credits,
          'semesterNo': s.semesterNo,
          'groupNo': s.groupNo,
          'partOrder': [for (final p in s.parts) p.sectionNo],
          'parts': {
            for (final p in s.parts)
              '${p.sectionNo}': {
                'capacity': p.capacity,
                'enrolled': p.enrolled,
                'roomCapacity': catalog.roomCapacity(s.courseCode, p.sectionNo),
              },
          },
          'facultyShorts': {
            for (final p in s.parts) ...catalog.facultyFor(s.courseCode, p.sectionNo),
          }.toList(),
          'prereqs': catalog.prerequisitesOf(s.courseCode),
        },
    ];
    final facultyOf = {
      for (final s in sections) s['id'] as String: s['facultyShorts'] as List<String>,
    };

    // Students with transcript, finance and payments; passedCourses for the rules.
    final studentDocs = <Map<String, dynamic>>[];
    final enrollments = <Map<String, dynamic>>[];
    final waitlist = <Map<String, dynamic>>[];
    final requests = <Map<String, dynamic>>[];
    for (final s in students) {
      final transcript = await api.fetchTranscript(s.id);
      final finance = await api.fetchFinance(s.id);
      final full = await api.fetchStudent(s.id);
      studentDocs.add({
        ...full.toJson(),
        'passedCourses': [for (final t in transcript) if (t.passed) t.courseCode],
        'transcript': [for (final t in transcript) t.toJson()],
        'finance': finance.toJson(),
        'payments': [for (final p in finance.payments) p.toJson()],
      });
      enrollments.addAll([for (final e in await api.fetchEnrollments(s.id)) e.toJson()]);
      waitlist.addAll([for (final w in await api.fetchWaitlist(s.id)) w.toJson()]);
      requests.addAll([
        for (final r in await api.fetchMyRequests(s.id))
          {...r.toJson(), 'facultyShorts': facultyOf[r.sectionId] ?? const <String>[]},
      ]);
    }

    final notifications = <Map<String, dynamic>>[];
    for (final u in users) {
      notifications.addAll([
        for (final n in await api.fetchNotifications(u['username'] as String)) n.toJson(),
      ]);
    }

    final data = {
      'generatedAt': DateTime.now().toIso8601String(),
      'users': users,
      'faculty': [
        for (final f in catalog.faculty)
          {
            'key': Catalog.facultyKey(f.shortForm),
            'name': f.name,
            'shortForm': f.shortForm,
            'email': '',
            'phone': '',
            'position': '',
          },
      ],
      'catalog': {
        'routine': {
          'days': kDays,
          'rows': [for (final r in kRoutine) [r.$1, r.$2, r.$3, r.$4, r.$5, r.$6]],
        },
        'exams': {
          for (final e in kExam.entries)
            '${e.key}': [for (final x in e.value) {'day': x.$1, 'course': x.$2}],
        },
        'prerequisites': kPrereq,
        'offer': {
          for (final e in kOffer.entries)
            '${e.key}': {
              'groups': e.value.n,
              'courses': [
                for (final c in e.value.c) {'code': c.$1, 'title': c.$2, 'credits': c.$3},
              ],
            },
        },
      },
      'sections': sections,
      'students': studentDocs,
      'enrollments': enrollments,
      'waitlist': waitlist,
      'extraRequests': requests,
      'notices': [for (final n in await api.fetchNotices()) n.toJson()],
      'faqs': [for (final f in await api.fetchFaqs()) f.toJson()],
      'notifications': notifications,
      'auditLogs': [for (final a in await api.fetchAuditLogs()) a.toJson()],
      'windows': (await api.fetchWindows()).toJson(),
    };

    // Sanity checks against the bundled data.
    expect(students.length, kDemoStudents.length);
    expect((data['catalog'] as Map)['routine']['rows'].length, kRoutine.length);
    expect(requests, isNotEmpty);
    expect(api.fetchRequestsFor(dean), completes);

    final out = File('tool/seed/seed_data.json');
    out.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(data));
    // ignore: avoid_print
    print('Wrote ${out.path}: ${users.length} accounts, ${sections.length} sections, '
        '${studentDocs.length} students, ${enrollments.length} enrolments, '
        '${waitlist.length} waitlist, ${requests.length} requests, '
        '${notifications.length} notifications, ${data['auditLogs'] is List ? (data['auditLogs'] as List).length : 0} audit entries');
  });
}
