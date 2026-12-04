// Takes a screenshot of every screen of every role for the report (step B10).
//
//   flutter test tool/screenshots/screenshots_test.dart
//
// Writes PNGs (1080 x 2220, a 360 x 740 phone at 3x) to dist/screenshots/.
// It runs the app on the offline demo data, which is the same data the seed
// script puts into Firebase, with the app's real fonts and icons.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:edu_advising/main.dart';
import 'package:edu_advising/services/mock_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final Directory outDir = Directory('dist/screenshots');

Future<void> loadFonts() async {
  final poppins = FontLoader('Poppins');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    poppins.addFont(rootBundle.load('assets/fonts/Poppins-$weight.ttf'));
  }
  await poppins.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter';
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> file(String name) async =>
      ByteData.sublistView(File('$fonts/$name').readAsBytesSync());
  await (FontLoader('MaterialIcons')..addFont(file('materialicons-regular.otf'))).load();
  final roboto = FontLoader('Roboto');
  for (final name in ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']) {
    roboto.addFont(file(name));
  }
  await roboto.load();
}

void main() {
  setUpAll(() async {
    await loadFonts();
    outDir.createSync(recursive: true);
  });

  late WidgetTester t;
  var counter = 0;

  Future<void> start(WidgetTester tester) async {
    t = tester;
    debugDisableShadows = false; // real shadows; reset by [shots] before the test ends
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(EduAdvisingApp(api: MockApiService(latency: Duration.zero)));
    await tester.pumpAndSettle();
  }

  bool present(Finder f) => f.evaluate().isNotEmpty;

  final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);

  Future<void> toTop() async {
    if (!present(down)) return;
    await t.fling(down.last, const Offset(0, 4000), 4000);
    await t.pumpAndSettle();
  }

  Future<void> scrollTo(Finder f) async {
    for (var i = 0; i < 40 && !present(f); i++) {
      await t.drag(down.last, const Offset(0, -200));
      await t.pumpAndSettle();
    }
  }

  Future<void> tap(Finder f) async {
    if (!present(f)) {
      await toTop();
      await scrollTo(f);
    }
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> back() async {
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  Future<void> home() async {
    for (var i = 0; i < 6 && !present(find.byType(NavigationBar)); i++) {
      await back();
    }
  }

  Future<void> login(String role, String username) async {
    await tap(find.text(role));
    await t.enterText(find.byType(TextField).at(0), username);
    await t.enterText(find.byType(TextField).at(1), 'demo');
    await tap(find.text('Sign in'));
  }

  /// Saves the whole screen (dialogs and sheets included) as NN_name.png.
  Future<void> shot(String name) async {
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pumpAndSettle();
    final boundary = t.binding.rootElement!.renderObject!;
    final layer = boundary.debugLayer! as OffsetLayer;
    // The root layer already scales by the device pixel ratio: capture in physical pixels.
    final image = await layer.toImage(Offset.zero & t.view.physicalSize);
    final file = File('${outDir.path}/${(++counter).toString().padLeft(2, '0')}_$name.png');
    await t.runAsync(() async {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    image.dispose();
  }

  /// One group of screens; the test framework insists the shadow flag is back on when the body ends.
  void shots(String description, Future<void> Function(WidgetTester tester) body) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        debugDisableShadows = true;
      }
    });
  }

  shots('login', (tester) async {
    counter = 0;
    await start(tester);
    await shot('login');
    await tap(find.text('Demo accounts (any password)'));
    await shot('login_demo_accounts');
  });

  shots('student', (tester) async {
    counter = 10;
    await start(tester);
    await login('Student', '233000001');
    await shot('student_home');
    await tap(find.text('Start advising'));
    await shot('student_clearance');
    await tap(find.text('Proceed to Advising'));
    await shot('student_sections');
    await tap(find.text('Section 3'));
    await tap(find.text('Select all'));
    await shot('student_section_selected');
    await tap(find.text('Confirm').last);
    await shot('student_confirm_dialog');
    await t.tap(find.text('Confirm').last);
    await t.pumpAndSettle();
    await shot('student_advising_confirmed');
    await tap(find.text('OK'));
    await back();
    await shot('student_locked_to_section');
    await tap(find.text('Extra course'));
    await shot('student_extra_course');
    await tap(find.widgetWithText(FilledButton, 'Request').first);
    await shot('student_extra_request_form');
    await back();
    await tap(find.textContaining('Waitlist ('));
    await shot('student_waitlist');
    await home();

    await tap(find.text('Menu').last);
    await shot('student_menu');
    for (final (title, name) in [
      ('Course offer list', 'offer_list'),
      ('My classes', 'my_classes'),
      ('Class routine', 'class_routine'),
      ('Exam routine', 'exam_routine'),
      ('Transcript', 'transcript'),
      ('Finance summary', 'finance'),
      ('Notice board', 'notice_board'),
      ('FAQ chatbot', 'faq_chatbot'),
      ('Prerequisite checker', 'prerequisite_checker'),
      ('Faculty directory', 'faculty_directory'),
    ]) {
      await toTop();
      await tap(find.text(title));
      await shot('student_$name');
      await back();
    }
    await tap(find.byTooltip('Notifications'));
    await shot('student_notifications');
    await back();
    await tap(find.text('Home').last);
    await tap(find.text('Ayesha Siddika'));
    await shot('student_profile');
  });

  shots('not cleared student', (tester) async {
    counter = 40;
    await start(tester);
    await login('Student', '233000004');
    await tap(find.text('Start advising'));
    await shot('not_cleared_locked');
    await scrollTo(find.text('Apply for special consideration'));
    await shot('not_cleared_special_consideration');
  });

  shots('faculty and Dean', (tester) async {
    counter = 50;
    await start(tester);
    await login('Instructor', 'TRINA');
    await shot('faculty_my_courses');
    await tap(find.text('Requests').last);
    await shot('faculty_requests');
    await tap(find.byTooltip('Notifications'));
    await back();

    // The Dean signs in as an instructor and gets the Dean tab.
    await tester.pumpWidget(const SizedBox());
    await start(tester);
    await login('Instructor', 'Dr. MK');
    await shot('dean_my_courses');
    await tap(find.text('CSE 215.1'));
    await shot('dean_section_detail');
    await back();
    await tap(find.text('Students'));
    await shot('dean_student_search');
    await tap(find.text('233000004'));
    await shot('dean_student_detail');
    await scrollTo(find.text('Start advising for this student'));
    await tap(find.text('Start advising for this student'));
    await shot('dean_staff_advising');
    await back();
    await back();
    await tap(find.text('Dean').last);
    await shot('dean_panel');
    await tap(find.text('Audit log'));
    await shot('dean_audit_log');
    await back();
    await tap(find.text('More'));
    await shot('dean_more');
  });

  shots('administrator', (tester) async {
    counter = 70;
    await start(tester);
    await login('Admin', 'admin');
    await shot('admin_clearance');
    await tap(find.text('Special consideration applications'));
    await shot('admin_special_applications');
    await back();
    await tap(find.text('Accounts').last);
    await shot('admin_accounts_students');
    await tap(find.textContaining('233000001  |'));
    await shot('admin_student_account');
    await scrollTo(find.text('Delete account'));
    await shot('admin_student_fees_payments');
    await back();
    await tap(find.text('Faculty'));
    await shot('admin_accounts_faculty');
    await tap(find.text('Add faculty'));
    await shot('admin_add_faculty');
    await back();
    for (final tab in ['Windows', 'Content', 'Courses', 'Audit']) {
      await tap(find.text(tab).last);
      await shot('admin_${tab.toLowerCase()}');
      if (tab == 'Content') {
        await tap(find.text('FAQ'));
        await shot('admin_content_faq');
      }
    }
  });
}
