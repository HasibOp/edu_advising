// Builds the seed data (every collection the online app reads) from the same
// MockApiService the offline demo uses. Used by export_seed_test.dart (writes
// seed_data.json for seed.mjs) and by test/firebase_reads_test.dart.
import 'package:edu_advising/data/exam_data.dart';
import 'package:edu_advising/data/misc_data.dart';
import 'package:edu_advising/data/offer_data.dart';
import 'package:edu_advising/data/routine_data.dart';
import 'package:edu_advising/services/catalog.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:edu_advising/utils/app_config.dart';

Future<Map<String, dynamic>> buildSeedData() async {
  final api = MockApiService(latency: Duration.zero);
  final catalog = Catalog.instance;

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
  if (keys.length != users.length) throw StateError('two accounts share a username key');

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
    final active = await api.fetchEnrollments(s.id);
    studentDocs.add({
      ...full.toJson(),
      // The courses the student has now, so one advising transaction reads one document.
      'activeEnrollments': {
        for (final e in active)
          e.sectionId: {
            'courseCode': e.courseCode,
            'sectionNo': e.sectionNo,
            'semesterNo': e.semesterNo,
            'groupNo': e.groupNo,
            'type': e.type.name,
          },
      },
      'passedCourses': [for (final t in transcript) if (t.passed) t.courseCode],
      'transcript': [for (final t in transcript) t.toJson()],
      'finance': finance.toJson(),
      'payments': [for (final p in finance.payments) p.toJson()],
    });
    enrollments.addAll([for (final e in active) e.toJson()]);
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

  return {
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
}
