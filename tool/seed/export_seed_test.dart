// Exports the app's demo data to tool/seed/seed_data.json for the Firebase seed.
//
// Run from the project folder:
//   flutter test tool/seed/export_seed_test.dart
//
// The data comes from seed_builder.dart: the same MockApiService the offline demo
// uses, so Firebase starts with exactly the same data: sections and simulated seats,
// routine, exams, faculty, prerequisites, the 12 demo students (transcripts, finance,
// payments), demo enrolments, waitlist, extra requests, notices, FAQs, notifications,
// windows and audit entries. Then run tool/seed/seed.mjs to load the file into Firestore.
import 'dart:convert';
import 'dart:io';

import 'package:edu_advising/data/demo_data.dart';
import 'package:edu_advising/data/routine_data.dart';
import 'package:edu_advising/models/app_user.dart';
import 'package:edu_advising/services/catalog.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:edu_advising/utils/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

import 'seed_builder.dart';

void main() {
  test('export seed data', () async {
    final data = await buildSeedData();
    final api = MockApiService(latency: Duration.zero);
    final catalog = Catalog.instance;
    final dean = AppUser(
      id: AppConfig.deanShortForm,
      role: UserRole.instructor,
      name: catalog.facultyName(AppConfig.deanShortForm),
      shortName: AppConfig.deanShortForm,
      isDean: true,
    );

    final students = data['students'] as List;
    final users = data['users'] as List;
    final sections = data['sections'] as List;
    final enrollments = data['enrollments'] as List;
    final waitlist = data['waitlist'] as List;
    final requests = data['extraRequests'] as List;
    final notifications = data['notifications'] as List;

    // Sanity checks against the bundled data.
    expect(students.length, kDemoStudents.length);
    expect((data['catalog'] as Map)['routine']['rows'].length, kRoutine.length);
    expect(requests, isNotEmpty);
    expect(api.fetchRequestsFor(dean), completes);

    final out = File('tool/seed/seed_data.json');
    out.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(data));
    // ignore: avoid_print
    print('Wrote ${out.path}: ${users.length} accounts, ${sections.length} sections, '
        '${students.length} students, ${enrollments.length} enrolments, '
        '${waitlist.length} waitlist, ${requests.length} requests, '
        '${notifications.length} notifications, ${(data['auditLogs'] as List).length} audit entries');
  });
}
