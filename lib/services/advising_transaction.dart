import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/course.dart';
import '../models/enrollment.dart';
import '../models/portal.dart';
import '../models/student.dart';
import '../utils/formatters.dart';
import 'advising_rules.dart';
import 'api_service.dart';
import 'catalog.dart';
import 'firestore_json.dart';

/// A student as one advising transaction sees it. `activeEnrollments` in the
/// student document lists the courses the student has now (section ID ->
/// course, part, semester, group, type), so one document read is enough to
/// check "already taken", the section lock and clashes.
class StudentState {
  StudentState._(this.id, Map<String, dynamic> d)
      : name = d['name'] as String? ?? id,
        semesterNo = (d['semesterNo'] as num).toInt(),
        clearance = ClearanceStatus.values.byName(d['clearanceStatus'] as String),
        passed = {...List<String>.from(d['passedCourses'] as List? ?? const [])},
        active = {
          for (final e in Map<String, dynamic>.from(d['activeEnrollments'] as Map? ?? const {})
              .entries)
            e.key: Map<String, dynamic>.from(e.value as Map),
        };

  final String id;
  final String name;
  final int semesterNo;
  final ClearanceStatus clearance;
  final Set<String> passed;
  final Map<String, Map<String, dynamic>> active;

  /// Sections added to or removed from [active] by this transaction.
  final Set<String> touched = {};
  bool get changed => touched.isNotEmpty;

  AppUser get asUser => AppUser(id: id, role: UserRole.student, name: name);

  /// The section (group) of the student's own semester they are locked to.
  int? get lockedGroup {
    for (final a in active.values) {
      if (a['type'] == EnrollmentType.regular.name && a['semesterNo'] == semesterNo) {
        return (a['groupNo'] as num).toInt();
      }
    }
    return null;
  }

  Iterable<(String, int, int)> get activeCourses => [
        for (final a in active.values)
          (a['courseCode'] as String, (a['sectionNo'] as num).toInt(),
              (a['semesterNo'] as num).toInt()),
      ];
}

/// One waitlist entry read inside the transaction (oldest first).
class QueuedStudent {
  const QueuedStudent(this.ref, this.studentId);
  final DocumentReference<Map<String, dynamic>> ref;
  final String studentId;
}

/// The advising core of the online version (backend step B5).
///
/// Everything happens inside **one Firestore transaction**: first all reads
/// (window, students, sections, waitlist), then every check in memory with the
/// same rules and messages as the offline demo, and only at the end all writes
/// (enrolments, seat counters, student, waitlist, audit log, notifications).
/// If another phone changes the same student or section meanwhile, Firestore
/// runs the transaction again with fresh data, so the last seat can only be
/// taken once, and a failed check writes nothing (all or nothing).
class AdvisingTransaction {
  AdvisingTransaction(this._db, this._tx);

  final FirebaseFirestore _db;
  final Transaction _tx;
  final DateTime now = DateTime.now();

  final Map<String, StudentState> _students = {};
  final Map<String, CourseSection> _sections = {};
  final Map<String, Map<String, dynamic>> _sectionData = {};
  final Map<String, Set<int>> _changedParts = {};
  final Map<String, Map<int, int>> _seatDelta = {};
  final Map<String, Map<int, int>> _newCapacity = {};
  final List<void Function()> _writes = [];

  CollectionReference<Map<String, dynamic>> _col(String name) => _db.collection(name);

  static DocumentReference<Map<String, dynamic>> waitlistRef(
          FirebaseFirestore db, String studentId, String sectionId) =>
      db.collection('waitlist').doc('${studentId}_$sectionId');

  // ------------------------------------------------------------------ reads

  Future<AdvisingWindows> windows() async {
    final doc = await _tx.get(_col('settings').doc('windows'));
    final data = doc.data();
    if (data == null) return const AdvisingWindows(regularOpen: false, extraOpen: false);
    return AdvisingWindows.fromJson(FirestoreJson.plain(data));
  }

  Future<StudentState> student(String id) async {
    final known = _students[id];
    if (known != null) return known;
    final doc = await _tx.get(_col('students').doc(id));
    final data = doc.data();
    if (data == null) throw ApiException('No student found with ID $id.');
    return _students[id] = StudentState._(id, data);
  }

  Future<CourseSection> section(String id) async {
    final known = _sections[id];
    if (known != null) return known;
    final doc = await _tx.get(_col('sections').doc(id));
    if (!doc.exists) throw const ApiException('That section no longer exists.');
    _sectionData[id] = doc.data()!;
    return _sections[id] = FirestoreJson.section(doc);
  }

  /// The current state of a section after the changes planned so far.
  CourseSection current(String id) => _sections[id]!;

  Future<Enrollment?> enrollment(String id) async {
    final doc = await _tx.get(_col('enrollments').doc(id));
    return doc.exists ? Enrollment.fromJson(FirestoreJson.doc(doc)) : null;
  }

  Future<bool> exists(DocumentReference<Map<String, dynamic>> ref) async =>
      (await _tx.get(ref)).exists;

  /// Reads the waitlist entries found before the transaction, and their students.
  /// Entries that were removed meanwhile are skipped.
  Future<List<QueuedStudent>> queue(List<String> entryIds) async {
    final result = <QueuedStudent>[];
    for (final id in entryIds) {
      final ref = _col('waitlist').doc(id);
      final doc = await _tx.get(ref);
      final data = doc.data();
      if (data == null) continue;
      final studentId = data['studentId'] as String;
      try {
        await student(studentId);
      } on ApiException {
        continue;
      }
      result.add(QueuedStudent(ref, studentId));
    }
    return result;
  }

  // ----------------------------------------------------------------- checks

  /// Faculty may manage the sections they teach (`facultyShorts`); the Dean all.
  bool owns(AppUser actor, String sectionId) {
    if (actor.isDean) return true;
    final short = actor.shortName;
    if (short == null) return false;
    final key = Catalog.facultyKey(short);
    return teachersOf(sectionId).any((f) => Catalog.facultyKey(f) == key);
  }

  /// Short forms of the faculty who teach a section (empty: the Dean manages it).
  List<String> teachersOf(String sectionId) =>
      List<String>.from(_sectionData[sectionId]?['facultyShorts'] as List? ?? const []);

  /// Reads any document inside the transaction (null when it does not exist).
  Future<Map<String, dynamic>?> read(DocumentReference<Map<String, dynamic>> ref) async =>
      (await _tx.get(ref)).data();

  /// Room capacity of one part, from the section document (else the catalog).
  int roomCapacity(String sectionId, int partNo) {
    final parts = _sectionData[sectionId]?['parts'] as Map?;
    final room = (parts?['$partNo'] as Map?)?['roomCapacity'] as num?;
    return room?.toInt() ?? Catalog.instance.roomCapacity(current(sectionId).courseCode, partNo);
  }

  /// The same checks, in the same order, as the offline demo; then the
  /// enrolments are planned (written by [commit]). Throws and plans nothing
  /// when one check fails.
  List<Enrollment> enrol(
    StudentState student,
    List<CourseSection> sections, {
    required String by,
    required bool checkLock,
    bool acceptConflicts = false,
  }) {
    if (sections.isEmpty) throw const ApiException('Select at least one course.');

    EnrollmentType typeOf(CourseSection s) =>
        s.semesterNo == student.semesterNo ? EnrollmentType.regular : EnrollmentType.extra;

    if (checkLock) {
      final groups = {
        for (final s in sections)
          if (typeOf(s) == EnrollmentType.regular) s.groupNo,
      };
      if (groups.length > 1) {
        throw const ApiException('Pick courses from one section only.');
      }
      final locked = student.lockedGroup;
      if (groups.isNotEmpty && locked != null && groups.first != locked) {
        throw ApiException('Locked to Section $locked: other sections are view-only.');
      }
    }

    final taken = {for (final a in student.active.values) a['courseCode'] as String};
    final picked = <String>{};
    for (final s in sections) {
      if (taken.contains(s.courseCode)) {
        throw ApiException('${s.courseCode} is already in the course list.');
      }
      if (!picked.add(s.courseCode)) {
        throw ApiException('${s.courseCode} was selected twice.');
      }
    }

    for (final s in sections) {
      final missing = AdvisingRules.missingPrerequisites(s.courseCode, student.passed);
      if (missing.isNotEmpty) {
        throw ApiException('${s.label}: prerequisite ${missing.join(', ')} not passed.');
      }
    }

    for (final s in sections) {
      if (current(s.id).isFull) {
        throw ApiException('${s.label} is full. Join the waitlist for the next free seat.');
      }
    }

    if (!acceptConflicts) {
      final conflicts = AdvisingRules.conflicts(active: student.activeCourses, adding: sections);
      if (conflicts.isNotEmpty) throw ConflictException(conflicts);
    }

    return [for (final s in sections) _take(student, current(s.id), typeOf(s), by)];
  }

  Enrollment _take(StudentState student, CourseSection section, EnrollmentType type, String by) {
    final part = section.nextPart!;
    _setPart(section, part.sectionNo, enrolled: part.enrolled + 1);
    final e = Enrollment(
      id: Enrollment.makeId(student.id, section.id),
      studentId: student.id,
      sectionId: section.id,
      courseCode: section.courseCode,
      title: section.title,
      credits: section.credits,
      semesterNo: section.semesterNo,
      groupNo: section.groupNo,
      sectionNo: part.sectionNo,
      type: type,
      status: EnrollmentStatus.enrolled,
      createdAt: now,
      byUser: by,
    );
    student.active[section.id] = {
      'courseCode': e.courseCode,
      'sectionNo': e.sectionNo,
      'semesterNo': e.semesterNo,
      'groupNo': e.groupNo,
      'type': e.type.name,
    };
    student.touched.add(section.id);
    final json = e.toJson()..['createdAt'] = FieldValue.serverTimestamp();
    _writes.add(() {
      _tx.set(_col('enrollments').doc(e.id), json);
      // A student who gets the seat leaves the waitlist of that section.
      _tx.delete(waitlistRef(_db, student.id, section.id));
    });
    return e;
  }

  void _setPart(CourseSection section, int partNo, {int? enrolled, int? capacity}) {
    final old = section.parts.firstWhere((p) => p.sectionNo == partNo);
    _sections[section.id] = section.copyWith(parts: [
      for (final p in section.parts)
        p.sectionNo == partNo ? p.copyWith(enrolled: enrolled, capacity: capacity) : p,
    ]);
    _changedParts.putIfAbsent(section.id, () => {}).add(partNo);
    if (enrolled != null) {
      final delta = _seatDelta.putIfAbsent(section.id, () => {});
      delta[partNo] = (delta[partNo] ?? 0) + enrolled - old.enrolled;
    }
    if (capacity != null) _newCapacity.putIfAbsent(section.id, () => {})[partNo] = capacity;
  }

  /// Changes the seats of one part (the checks are done by the caller).
  void setCapacity(String sectionId, int partNo, int capacity) =>
      _setPart(current(sectionId), partNo, capacity: capacity);

  /// Marks the enrolment dropped and frees its seat.
  void drop(Enrollment e, StudentState student, String by) {
    final section = _sections[e.sectionId];
    if (section != null) {
      final part = section.parts.where((p) => p.sectionNo == e.sectionNo).firstOrNull;
      if (part != null) {
        _setPart(section, part.sectionNo, enrolled: (part.enrolled - 1).clamp(0, part.capacity));
      }
    }
    student.active.remove(e.sectionId);
    student.touched.add(e.sectionId);
    _writes.add(() => _tx.update(_col('enrollments').doc(e.id), {
          'status': EnrollmentStatus.dropped.name,
          'droppedBy': by,
          'droppedAt': FieldValue.serverTimestamp(),
        }));
  }

  /// Gives free seats to the waitlist, oldest first; clashes are accepted.
  /// A student who cannot be enrolled leaves the queue and is told why.
  void promote(String sectionId, List<QueuedStudent> queue) {
    for (final q in queue) {
      final section = current(sectionId);
      if (section.isFull) return;
      _writes.add(() => _tx.delete(q.ref));
      final student = _students[q.studentId]!;
      try {
        enrol(student, [section], by: 'waitlist', checkLock: true, acceptConflicts: true);
        log(student.asUser, AuditAction.waitlistPromote, student.id,
            'Promoted from waitlist into ${section.label}');
        notify(student.id, 'You got a seat!',
            'A seat freed up in ${section.label} ${section.title}. You are now enrolled.');
      } on ApiException catch (e) {
        notify(student.id, 'Waitlist update',
            'A seat freed up in ${section.label}, but you could not be enrolled: ${e.message}');
      }
    }
  }

  // ----------------------------------------------------------------- writes

  void log(AppUser actor, AuditAction action, String target, String details,
      {bool bypassed = false}) {
    final json = AuditLog(
      id: '',
      actorId: actor.id,
      actorRole: actor.roleLabel,
      action: action,
      targetId: target,
      details: details,
      bypassedClearance: bypassed,
      timestamp: now,
    ).toJson()
      ..remove('id')
      ..['timestamp'] = FieldValue.serverTimestamp();
    _writes.add(() => _tx.set(_col('auditLogs').doc(), json));
  }

  void notify(String userId, String title, String body) {
    final json = AppNotification(id: '', userId: userId, title: title, body: body, createdAt: now)
        .toJson()
      ..remove('id')
      ..['createdAt'] = FieldValue.serverTimestamp();
    _writes.add(() => _tx.set(_col('notifications').doc(), json));
  }

  void write(void Function(Transaction tx) action) => _writes.add(() => action(_tx));

  /// Sends every planned write. Call once, after all reads and checks.
  ///
  /// Seat counts change by +1 / -1 (an increment), never by writing a
  /// number, so two phones that take seats at the same moment cannot
  /// overwrite each other; the Security Rules check the result against the
  /// newest count and the capacity. A new capacity is written only when the
  /// seats were changed. Each changed part also gets `lastAt` (server time):
  /// the rules use it to see that an enrolment or drop and its seat change
  /// are written together, with one document read per section (a
  /// transaction may make at most 20).
  void commit() {
    for (final MapEntry(key: id, value: parts) in _changedParts.entries) {
      _tx.update(_col('sections').doc(id), {
        for (final n in parts) ...{
          if (_seatDelta[id]?[n] case final delta? when delta != 0)
            'parts.$n.enrolled': FieldValue.increment(delta),
          if (_newCapacity[id]?[n] case final capacity?) 'parts.$n.capacity': capacity,
          'parts.$n.lastAt': FieldValue.serverTimestamp(),
        },
      });
    }
    for (final s in _students.values) {
      if (!s.changed) continue;
      // One field per course (added or deleted), so nothing else in the map changes.
      _tx.update(_col('students').doc(s.id), {
        for (final id in s.touched)
          'activeEnrollments.$id': s.active[id] ?? FieldValue.delete(),
        'lockedGroup': s.lockedGroup,
      });
    }
    for (final w in _writes) {
      w();
    }
  }

  static String partLabel(CourseSection s, int partNo) =>
      Formatters.sectionLabel(s.courseCode, partNo);
}
