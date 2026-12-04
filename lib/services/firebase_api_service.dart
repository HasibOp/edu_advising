import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';
import '../models/course.dart';
import '../models/enrollment.dart';
import '../models/extra_request.dart';
import '../models/portal.dart';
import '../models/student.dart';
import 'advising_rules.dart';
import 'advising_transaction.dart';
import 'api_service.dart';
import 'catalog.dart';
import 'firestore_json.dart';

/// The online backend: Firebase Auth checks passwords, Cloud Firestore stores
/// the data (Spark plan, no server code). Every check also runs again in the
/// Firestore Security Rules (`firestore.rules`).
///
/// Built step by step (PROJECT_ROADMAP.md, Phase 4): B3 login and session;
/// B4 reads; B5 advising core (advising_transaction.dart); B6 requests and
/// admin tools; B7 accounts.
class FirebaseApiService implements ApiService {
  FirebaseApiService({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// Logins use hidden emails: `<username key>@eduadvising.app`, where the key
  /// is the username in upper case with letters and digits only
  /// (`Dr. MK` -> `drmk@eduadvising.app`). The seed script uses the same rule.
  static const String emailDomain = 'eduadvising.app';

  static String emailFor(String username) =>
      '${Catalog.facultyKey(username).toLowerCase()}@$emailDomain';

  @override
  bool get usesRealPasswords => true;

  // ---------------------------------------------------------------- B3: login

  @override
  Future<AppUser> login(String username, String password, UserRole role) async {
    final id = username.trim();
    if (id.isEmpty) throw const ApiException('Enter your username.');
    if (password.isEmpty) throw const ApiException('Enter your password.');

    final UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(email: emailFor(id), password: password);
    } on FirebaseAuthException catch (e) {
      throw ApiException(_authMessage(e));
    }

    final AppUser? user;
    try {
      user = await _profile(credential.user!.uid);
    } on ApiException {
      await _auth.signOut();
      rethrow;
    }
    if (user == null) {
      await _auth.signOut();
      throw const ApiException('This account is not active. Contact the Administrator.');
    }
    if (user.role != role) {
      await _auth.signOut();
      throw ApiException(switch (role) {
        UserRole.student => 'No student account found for "$id".',
        UserRole.instructor =>
          'No instructor account found for "$id". Use your short form, e.g. TRINA.',
        UserRole.admin => 'No administrator account found for "$id".',
      });
    }
    await _loadCatalog();
    return user;
  }

  @override
  Future<AppUser?> restoreSession() async {
    final current = _auth.currentUser;
    if (current == null) return null;
    try {
      final user = await _profile(current.uid);
      if (user == null) {
        await _auth.signOut();
        return null;
      }
      await _loadCatalog();
      return user;
    } on ApiException {
      return null;
    }
  }

  @override
  Future<void> logout() async {
    await _auth.signOut();
    // The next login reloads the catalog; until then use the copy inside the app.
    Catalog.instance.useBundled();
  }

  /// Reads `users/{uid}`. Returns null when the account has no profile or is disabled.
  Future<AppUser?> _profile(String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await _db.collection('users').doc(uid).get();
    } on FirebaseException catch (e) {
      throw ApiException(_firestoreMessage(e));
    }
    final data = doc.data();
    if (data == null || data['disabled'] == true) return null;
    final role = UserRole.values.asNameMap()[data['role']];
    if (role == null) return null;
    return AppUser(
      id: data['username'] as String,
      role: role,
      name: data['name'] as String? ?? data['username'] as String,
      shortName: data['shortName'] as String?,
      isDean: data['isDean'] as bool? ?? false,
    );
  }

  static String _authMessage(FirebaseAuthException e) => switch (e.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' ||
        'invalid-email' ||
        'INVALID_LOGIN_CREDENTIALS' =>
          'Wrong username or password.',
        'user-disabled' => 'This account is disabled. Contact the Administrator.',
        'too-many-requests' => 'Too many failed attempts. Wait a few minutes and try again.',
        'network-request-failed' => 'No internet connection. Check your connection and try again.',
        _ => 'Sign-in failed (${e.code}). Please try again.',
      };

  static String _firestoreMessage(FirebaseException e) => switch (e.code) {
        'permission-denied' => 'You do not have permission to do that.',
        'unavailable' => 'No internet connection. Check your connection and try again.',
        _ => 'The server could not complete the request (${e.code}). Please try again.',
      };


  // ------------------------------------------------------------ B4: reading

  CollectionReference<Map<String, dynamic>> _col(String name) => _db.collection(name);

  /// Runs a Firestore call and turns its errors into the app's [ApiException].
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw ApiException(_firestoreMessage(e));
    }
  }

  static Map<String, dynamic> _plain(Map<String, dynamic> data, [String? id]) =>
      FirestoreJson.plain(data, id);

  static Map<String, dynamic> _docJson(DocumentSnapshot<Map<String, dynamic>> d) =>
      FirestoreJson.doc(d);

  /// Loads routine, courses, faculty, prerequisites and exam days from Firestore
  /// into [Catalog]. If that fails, the bundled copy inside the app stays in use.
  Future<void> _loadCatalog() async {
    try {
      final docs = await Future.wait([
        _col('catalog').doc('routine').get(),
        _col('catalog').doc('offer').get(),
        _col('catalog').doc('prerequisites').get(),
        _col('catalog').doc('exams').get(),
      ]);
      final faculty = await _col('faculty').get();
      final routine = docs[0].data();
      final offer = docs[1].data();
      final prereq = docs[2].data();
      final exams = docs[3].data();
      if (routine == null || offer == null || prereq == null || exams == null) return;

      final semesters = Map<String, dynamic>.from(offer['semesters'] as Map);
      Catalog.instance.replace(
        days: List<String>.from(routine['days'] as List),
        routine: [
          for (final r in routine['rows'] as List)
            (
              r['day'] as String,
              r['type'] as String,
              r['time'] as String,
              r['room'] as String,
              r['course'] as String,
              r['faculty'] as String,
            ),
        ],
        courses: {
          for (final e in semesters.entries)
            int.parse(e.key): [
              for (final c in (e.value as Map)['courses'] as List)
                (c['code'] as String, c['title'] as String, (c['credits'] as num).toDouble()),
            ],
        },
        groups: {
          for (final e in semesters.entries) int.parse(e.key): (e.value as Map)['groups'] as int,
        },
        faculty: [
          for (final f in faculty.docs) (f['name'] as String, f['shortForm'] as String),
        ],
        prerequisites: {
          for (final e in (prereq['courses'] as Map).entries)
            e.key as String: List<String>.from(e.value as List),
        },
        exams: {
          for (final e in (exams['semesters'] as Map).entries)
            int.parse(e.key as String): [
              for (final x in e.value as List) ((x['day'] as num).toInt(), x['course'] as String),
            ],
        },
      );
    } on FirebaseException {
      return;
    }
  }

  // Students

  Student _student(DocumentSnapshot<Map<String, dynamic>> doc) {
    final json = _docJson(doc);
    json['advisingDone'] = json['lockedGroup'] != null;
    return Student.fromJson(json);
  }

  @override
  Future<Student> fetchStudent(String studentId) => _guard(() async {
        final doc = await _col('students').doc(studentId.trim()).get();
        if (!doc.exists) throw ApiException('No student found with ID ${studentId.trim()}.');
        return _student(doc);
      });

  @override
  Future<List<Student>> fetchStudents() => _guard(() async {
        final snap = await _col('students').get();
        return [for (final d in snap.docs) _student(d)]..sort((a, b) => a.id.compareTo(b.id));
      });

  @override
  Future<Student> updateContact(String studentId,
          {required String phone,
          required String email,
          required String presentAddress,
          required String emergencyContact}) =>
      _guard(() async {
        await _col('students').doc(studentId).update({
          'phone': phone,
          'email': email,
          'presentAddress': presentAddress,
          'emergencyContact': emergencyContact,
        });
        return fetchStudent(studentId);
      });

  /// The photo is stored inside the student document (Storage needs the paid
  /// plan). The picker already makes it small (256 px, JPEG 70%).
  static const int maxPhotoBytes = 300 * 1024;

  @override
  Future<Student> updatePhoto(String studentId, Uint8List? bytes) => _guard(() async {
        if (bytes != null && bytes.length > maxPhotoBytes) {
          throw const ApiException('That photo is too large. Choose a smaller one.');
        }
        await _col('students').doc(studentId).update({
          'photoUrl': bytes == null ? '' : 'data:image/jpeg;base64,${base64Encode(bytes)}',
        });
        return fetchStudent(studentId);
      });

  @override
  Future<List<TranscriptEntry>> fetchTranscript(String studentId) => _guard(() async {
        final snap = await _col('students').doc(studentId).collection('transcript').get();
        final order = <String, int>{};
        for (final sem in Catalog.instance.semesters) {
          for (final c in Catalog.instance.coursesOf(sem)) {
            order.putIfAbsent(c.code, () => order.length);
          }
        }
        return [for (final d in snap.docs) TranscriptEntry.fromJson(_plain(d.data()))]
          ..sort((a, b) {
            final bySemester = a.semesterNo.compareTo(b.semesterNo);
            if (bySemester != 0) return bySemester;
            return (order[a.courseCode] ?? 9999).compareTo(order[b.courseCode] ?? 9999);
          });
      });

  @override
  Future<FinanceSummary> fetchFinance(String studentId) => _guard(() async {
        final student = _col('students').doc(studentId);
        final summary = await student.collection('finance').doc('summary').get();
        if (!summary.exists) throw ApiException('No account found for $studentId.');
        final payments = await student.collection('payments').get();
        return FinanceSummary.fromJson(
          _plain(summary.data()!),
          payments: [for (final p in payments.docs) Payment.fromJson(_plain(p.data()))]
            ..sort((a, b) => a.date.compareTo(b.date)),
        );
      });

  // Sections

  static CourseSection _section(DocumentSnapshot<Map<String, dynamic>> doc) =>
      FirestoreJson.section(doc);

  /// Same order as the offline app: semester, course order of the offer list, section.
  static int _compareSections(CourseSection a, CourseSection b) {
    final bySemester = a.semesterNo.compareTo(b.semesterNo);
    if (bySemester != 0) return bySemester;
    int index(CourseSection s) {
      final i = Catalog.instance.coursesOf(s.semesterNo).indexWhere((c) => c.code == s.courseCode);
      return i < 0 ? 9999 : i;
    }

    final byCourse = index(a).compareTo(index(b));
    if (byCourse != 0) return byCourse;
    final byCode = a.courseCode.compareTo(b.courseCode);
    if (byCode != 0) return byCode;
    return a.groupNo.compareTo(b.groupNo);
  }

  @override
  Future<List<CourseSection>> fetchSections({int? semesterNo}) => _guard(() async {
        Query<Map<String, dynamic>> query = _col('sections');
        if (semesterNo != null) query = query.where('semesterNo', isEqualTo: semesterNo);
        final snap = await query.get();
        return [for (final d in snap.docs) _section(d)]..sort(_compareSections);
      });

  // Enrolments and waitlist

  static Enrollment _enrollment(DocumentSnapshot<Map<String, dynamic>> d) =>
      Enrollment.fromJson(_docJson(d));

  @override
  Future<List<Enrollment>> fetchEnrollments(String studentId) => _guard(() async {
        final snap = await _col('enrollments')
            .where('studentId', isEqualTo: studentId)
            .where('status', isEqualTo: EnrollmentStatus.enrolled.name)
            .get();
        return [for (final d in snap.docs) _enrollment(d)]
          ..sort((a, b) => a.courseCode.compareTo(b.courseCode));
      });

  @override
  Future<List<Enrollment>> fetchSectionEnrollments(String sectionId) => _guard(() async {
        final snap = await _col('enrollments')
            .where('sectionId', isEqualTo: sectionId)
            .where('status', isEqualTo: EnrollmentStatus.enrolled.name)
            .get();
        return [for (final d in snap.docs) _enrollment(d)];
      });

  /// The queue of one section, oldest first (the order of joining decides).
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _queue(String sectionId) async {
    final snap = await _col('waitlist').where('sectionId', isEqualTo: sectionId).get();
    DateTime at(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
        (d.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
    return snap.docs.toList()..sort((a, b) => at(a).compareTo(at(b)));
  }

  static WaitlistEntry _waitEntry(QueryDocumentSnapshot<Map<String, dynamic>> d, int position) {
    final json = _docJson(d);
    json['position'] = position;
    json['sectionLabel'] ??= json['sectionId'];
    json['title'] ??= '';
    return WaitlistEntry.fromJson(json);
  }

  @override
  Future<List<WaitlistEntry>> fetchWaitlist(String studentId) => _guard(() async {
        final mine = await _col('waitlist').where('studentId', isEqualTo: studentId).get();
        final result = <WaitlistEntry>[];
        for (final d in mine.docs) {
          final queue = await _queue(d.data()['sectionId'] as String);
          result.add(_waitEntry(d, queue.indexWhere((q) => q.id == d.id) + 1));
        }
        return result;
      });

  @override
  Future<List<WaitlistEntry>> fetchSectionWaitlist(String sectionId) => _guard(() async {
        final queue = await _queue(sectionId);
        return [for (var i = 0; i < queue.length; i++) _waitEntry(queue[i], i + 1)];
      });

  // Extra-course requests

  static List<ExtraRequest> _sortedRequests(Iterable<ExtraRequest> items) => items.toList()
    ..sort((a, b) {
      if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });

  @override
  Future<List<ExtraRequest>> fetchMyRequests(String studentId) => _guard(() async {
        final snap =
            await _col('extraRequests').where('studentId', isEqualTo: studentId).get();
        return _sortedRequests([for (final d in snap.docs) ExtraRequest.fromJson(_docJson(d))]);
      });

  /// Faculty see requests for the sections they teach; the Dean sees all.
  @override
  Future<List<ExtraRequest>> fetchRequestsFor(AppUser staff) => _guard(() async {
        Query<Map<String, dynamic>> query = _col('extraRequests');
        if (!staff.isDean) {
          query = query.where('facultyShorts', arrayContains: staff.shortName ?? staff.id);
        }
        final snap = await query.get();
        return _sortedRequests([for (final d in snap.docs) ExtraRequest.fromJson(_docJson(d))]);
      });

  // Settings, audit log

  @override
  Future<AdvisingWindows> fetchWindows() => _guard(() async {
        final doc = await _col('settings').doc('windows').get();
        if (!doc.exists) return const AdvisingWindows(regularOpen: false, extraOpen: false);
        return AdvisingWindows.fromJson(_plain(doc.data()!));
      });

  @override
  Future<List<AuditLog>> fetchAuditLogs() => _guard(() async {
        final snap =
            await _col('auditLogs').orderBy('timestamp', descending: true).limit(500).get();
        return [for (final d in snap.docs) AuditLog.fromJson(_docJson(d))];
      });

  // Notices, FAQs, notifications

  @override
  Future<List<Notice>> fetchNotices() => _guard(() async {
        final snap = await _col('notices').get();
        return [for (final d in snap.docs) Notice.fromJson(_docJson(d))]
          ..sort((a, b) {
            if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
            return b.createdAt.compareTo(a.createdAt);
          });
      });

  /// Read marks are stored per user under the username key (`noticeReads/DRMK`).
  DocumentReference<Map<String, dynamic>> _readsOf(String userId) =>
      _col('noticeReads').doc(Catalog.facultyKey(userId));

  @override
  Future<Set<String>> fetchReadNoticeIds(String userId) => _guard(() async {
        final doc = await _readsOf(userId).get();
        return {...List<String>.from(doc.data()?['ids'] as List? ?? const [])};
      });

  @override
  Future<void> markNoticeRead(String userId, String noticeId) => _guard(() =>
      _readsOf(userId).set({
        'ids': FieldValue.arrayUnion([noticeId]),
      }, SetOptions(merge: true)));

  /// Seeded FAQs keep their order (F1, F2, ... F10); new ones follow.
  static int _naturalId(String a, String b) {
    final na = int.tryParse(a.replaceAll(RegExp(r'\D'), ''));
    final nb = int.tryParse(b.replaceAll(RegExp(r'\D'), ''));
    if (na != null && nb != null && a.length < 12 && b.length < 12) return na.compareTo(nb);
    if (a.length < 12 && b.length >= 12) return -1;
    if (a.length >= 12 && b.length < 12) return 1;
    return a.compareTo(b);
  }

  @override
  Future<List<Faq>> fetchFaqs() => _guard(() async {
        final snap = await _col('faqs').get();
        return [for (final d in snap.docs) Faq.fromJson(_docJson(d))]
          ..sort((a, b) => _naturalId(a.id, b.id));
      });

  @override
  Future<List<AppNotification>> fetchNotifications(String userId) => _guard(() async {
        final snap = await _col('notifications').where('userId', isEqualTo: userId).get();
        return [for (final d in snap.docs) AppNotification.fromJson(_docJson(d))]
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      });

  @override
  Future<void> markNotificationsRead(String userId) => _guard(() async {
        final unread = await _col('notifications')
            .where('userId', isEqualTo: userId)
            .where('read', isEqualTo: false)
            .get();
        if (unread.docs.isEmpty) return;
        final batch = _db.batch();
        for (final d in unread.docs) {
          batch.update(d.reference, {'read': true});
        }
        await batch.commit();
      });

  // ------------------------------------------------ B5: the advising core

  /// Runs [body] inside one Firestore transaction (see [AdvisingTransaction]):
  /// Firestore repeats it with fresh data when another phone changed the same
  /// documents meanwhile; nothing is written when a check fails.
  Future<T> _advising<T>(Future<T> Function(AdvisingTransaction t) body) =>
      _guard(() => _db.runTransaction((tx) async {
            final t = AdvisingTransaction(_db, tx);
            final result = await body(t);
            t.commit();
            return result;
          }));

  /// The first students waiting for a section, found before the transaction
  /// (a transaction cannot run queries); each one is read again inside it.
  Future<List<String>> _queueIds(String sectionId) async =>
      [for (final d in (await _queue(sectionId)).take(_promoteLookahead)) d.id];

  /// How many waiting students one seat change or drop looks at.
  static const int _promoteLookahead = 10;

  @override
  Future<List<Enrollment>> enrollSelected(String studentId, List<String> sectionIds,
          {bool acceptConflicts = false}) =>
      _advising((t) async {
        final student = await t.student(studentId);
        if (!student.clearance.canAdvise) {
          throw const ApiException('Advising is locked: your accounts clearance is Not cleared.');
        }
        if (!(await t.windows()).regularOpen) {
          throw const ApiException('The regular advising window is closed.');
        }
        final sections = [for (final id in sectionIds) await t.section(id)];
        if (sections.any((s) => s.semesterNo != student.semesterNo)) {
          throw ApiException('Regular advising is for Semester ${student.semesterNo} only. '
              'Use the Extra course tab for other semesters.');
        }
        final result = t.enrol(student, sections,
            by: studentId, checkLock: true, acceptConflicts: acceptConflicts);
        t.log(student.asUser, AuditAction.enroll, studentId,
            'Enrolled in ${result.map((e) => e.label).join(', ')}');
        return result;
      });

  @override
  Future<List<Enrollment>> staffAdvise(AppUser actor, String studentId, List<String> sectionIds,
      {bool acceptConflicts = false}) {
    if (!actor.isStaff) {
      return Future.error(const ApiException('Only faculty or the Dean can do this.'));
    }
    return _advising((t) async {
      final student = await t.student(studentId);
      final bypass = !student.clearance.canAdvise;
      if (bypass && !actor.isDean) {
        throw const ApiException(
            'This student is Not cleared. Only the Dean can advise without clearance.');
      }
      final sections = [for (final id in sectionIds) await t.section(id)];
      final windows = await t.windows();
      for (final s in sections) {
        final extra = s.semesterNo != student.semesterNo;
        if (extra ? !windows.extraOpen : !windows.regularOpen) {
          throw ApiException(extra
              ? 'The extra course window is closed.'
              : 'The regular advising window is closed.');
        }
      }
      for (final s in sections) {
        if (!t.owns(actor, s.id)) {
          throw ApiException('${s.label} is not your course. You can only add your own courses.');
        }
      }
      final result = t.enrol(student, sections,
          by: actor.id, checkLock: true, acceptConflicts: acceptConflicts);
      if (bypass) {
        t.log(actor, AuditAction.deanBypass, studentId,
            'Advised without clearance (${student.clearance.label})',
            bypassed: true);
      }
      for (final e in result) {
        t.log(actor, AuditAction.addByFaculty, studentId, 'Added ${e.label} (${e.type.label})',
            bypassed: bypass);
      }
      t.notify(studentId, 'Courses added',
          '${actor.name} added ${result.map((e) => e.label).join(', ')} to your courses.');
      return result;
    });
  }

  @override
  Future<void> staffDrop(AppUser actor, String enrollmentId) => _guard(() async {
        final found = await _col('enrollments').doc(enrollmentId).get();
        final sectionId = found.data()?['sectionId'] as String?;
        final waiting = sectionId == null ? const <String>[] : await _queueIds(sectionId);
        await _advising((t) async {
          final e = await t.enrollment(enrollmentId);
          if (e == null || !e.isActive) {
            throw const ApiException('That course is no longer enrolled.');
          }
          if (!actor.isStaff) {
            throw const ApiException('Students cannot drop courses. Ask your faculty or the Dean.');
          }
          await t.section(e.sectionId);
          if (!t.owns(actor, e.sectionId)) {
            throw ApiException('${e.label} is not your course. Only the Dean can drop it.');
          }
          final student = await t.student(e.studentId);
          final queue = e.sectionId == sectionId ? await t.queue(waiting) : const <QueuedStudent>[];
          t.drop(e, student, actor.id);
          t.promote(e.sectionId, queue);
          t.log(actor, AuditAction.dropByFaculty, e.studentId,
              'Dropped ${e.label} (${e.type.label})');
          t.notify(e.studentId, 'Course dropped', '${actor.name} dropped ${e.label} ${e.title}.');
        });
      });

  @override
  Future<CourseSection> changeSeats(AppUser actor, String sectionId, int capacity,
          {int? partNo}) =>
      _guard(() async {
        final waiting = await _queueIds(sectionId);
        return _advising((t) async {
          final s = await t.section(sectionId);
          if (!actor.isStaff) {
            throw const ApiException('Only faculty or the Dean can change seats.');
          }
          if (!t.owns(actor, s.id)) {
            throw ApiException('${s.label} is not your course. Only the Dean can change it.');
          }
          final index = partNo == null ? 0 : s.parts.indexWhere((p) => p.sectionNo == partNo);
          if (index < 0) throw ApiException('${s.label} has no part .$partNo.');
          final part = s.parts[index];
          final room = t.roomCapacity(s.id, part.sectionNo);
          if (capacity < part.enrolled) {
            throw ApiException('Cannot go below the current enrolment (${part.enrolled}).');
          }
          if (capacity > room) {
            throw ApiException('Cannot go above the room capacity ($room).');
          }
          final queue = await t.queue(waiting);
          t.setCapacity(s.id, part.sectionNo, capacity);
          t.log(actor, AuditAction.seatChange, s.id,
              '${AdvisingTransaction.partLabel(s, part.sectionNo)}: ${part.capacity} -> $capacity seats');
          t.promote(s.id, queue);
          return t.current(s.id);
        });
      });

  @override
  Future<WaitlistEntry> joinWaitlist(String studentId, String sectionId,
          {bool acceptConflicts = false}) =>
      _guard(() async {
        final ref = AdvisingTransaction.waitlistRef(_db, studentId, sectionId);
        await _advising((t) async {
          final student = await t.student(studentId);
          final s = await t.section(sectionId);
          if (!student.clearance.canAdvise) {
            throw const ApiException('Advising is locked: your accounts clearance is Not cleared.');
          }
          if (!(await t.windows()).regularOpen) {
            throw const ApiException('The regular advising window is closed.');
          }
          if (s.semesterNo != student.semesterNo) {
            throw const ApiException('The waitlist is for courses of your own semester.');
          }
          if (!s.isFull) throw ApiException('${s.label} still has seats. Enroll instead.');
          if (student.active.values.any((a) => a['courseCode'] == s.courseCode)) {
            throw ApiException('${s.courseCode} is already in your courses.');
          }
          final locked = student.lockedGroup;
          if (locked != null && locked != s.groupNo) {
            throw ApiException('Locked to Section $locked: other sections are view-only.');
          }
          if (await t.exists(ref)) {
            throw ApiException('You are already on the waitlist for ${s.label}.');
          }
          if (!acceptConflicts) {
            final conflicts =
                AdvisingRules.conflicts(active: student.activeCourses, adding: [s]);
            if (conflicts.isNotEmpty) throw ConflictException(conflicts);
          }
          t.write((tx) => tx.set(ref, {
                'studentId': studentId,
                'sectionId': sectionId,
                'sectionLabel': s.label,
                'title': s.title,
                'createdAt': FieldValue.serverTimestamp(),
              }));
          t.log(student.asUser, AuditAction.waitlistJoin, studentId,
              'Joined waitlist of ${s.label}');
        });
        final queue = await _queue(sectionId);
        final index = queue.indexWhere((d) => d.id == ref.id);
        return _waitEntry(queue[index], index + 1);
      });

  @override
  Future<void> leaveWaitlist(String entryId) =>
      _guard(() => _col('waitlist').doc(entryId).delete());

  // ------------------------------------------------- not built yet (B6 - B7)

  static Never _notReady(String step) => throw ApiException(
      'This part of the online version is not ready yet (backend step $step). '
      'Use offline demo mode for now.');

  @override
  Future<ExtraRequest> createExtraRequest(
          {required String studentId,
          required String sectionId,
          required RequestKind kind,
          required RequestReason reason,
          String comment = '',
          bool acceptConflicts = false}) =>
      _notReady('B6');
  @override
  Future<ExtraRequest> withdrawExtraRequest(String requestId) => _notReady('B6');
  @override
  Future<ExtraRequest> decideExtraRequest(
          AppUser actor, String requestId, bool approve, String comment) =>
      _notReady('B6');
  @override
  Future<Student> setClearance(AppUser actor, String studentId, ClearanceAction action) =>
      _notReady('B6');
  @override
  Future<AdvisingWindows> updateWindows(AppUser actor, AdvisingWindows windows) =>
      _notReady('B6');
  @override
  Future<void> saveCourse(AppUser actor,
          {required String code,
          required String title,
          required double credits,
          required int semesterNo,
          required bool isNew,
          int capacity = 30}) =>
      _notReady('B6');
  @override
  Future<void> deleteCourse(AppUser actor, String code, int semesterNo) => _notReady('B6');
  @override
  Future<void> addSectionGroup(AppUser actor, int semesterNo, int capacity) => _notReady('B6');
  @override
  Future<void> deleteSectionGroup(AppUser actor, int semesterNo, int groupNo) =>
      _notReady('B6');
  @override
  Future<Notice> saveNotice(AppUser actor, Notice notice) => _notReady('B6');
  @override
  Future<void> deleteNotice(AppUser actor, String noticeId) => _notReady('B6');
  @override
  Future<Faq> saveFaq(AppUser actor, Faq faq) => _notReady('B6');
  @override
  Future<void> deleteFaq(AppUser actor, String faqId) => _notReady('B6');
}
