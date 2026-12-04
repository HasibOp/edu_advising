import '../data/exam_data.dart';
import '../data/faculty_data.dart';
import '../data/misc_data.dart';
import '../data/offer_data.dart';
import '../data/routine_data.dart';
import '../models/class_slot.dart';
import '../models/course.dart';
import '../utils/app_config.dart';

class Faculty {
  const Faculty({
    required this.name,
    required this.shortForm,
    this.emailAddress = '',
    this.phoneNumber = '',
    this.positionTitle = '',
  });

  final String name;

  /// The login username of the faculty member (for example `TRINA`, `Dr. MK`).
  final String shortForm;

  /// Contact details as entered by the Administrator (empty when not known).
  final String emailAddress;
  final String phoneNumber;
  final String positionTitle;

  String get email => emailAddress.isEmpty ? 'Not provided' : emailAddress;
  String get phone => phoneNumber.isEmpty ? 'Not provided' : phoneNumber;
  String get position => positionTitle.isEmpty ? 'Not provided' : positionTitle;
  String get department => 'Not provided';

  /// The `faculty/{key}` document.
  factory Faculty.fromJson(Map<String, dynamic> json) => Faculty(
        name: json['name'] as String,
        shortForm: json['shortForm'] as String,
        emailAddress: json['email'] as String? ?? '',
        phoneNumber: json['phone'] as String? ?? '',
        positionTitle: json['position'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'key': Catalog.facultyKey(shortForm),
        'name': name,
        'shortForm': shortForm,
        'email': emailAddress,
        'phone': phoneNumber,
        'position': positionTitle,
      };

  String get initials {
    final words = name
        .replaceAll(RegExp(r'^(Dr|Mr|Ms|Mrs)\.\s*'), '')
        .split(RegExp(r'[\s.]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    return (words.first[0] + (words.length > 1 ? words.last[0] : '')).toUpperCase();
  }
}

/// Reference data: routine, courses per semester, faculty, prerequisites and
/// exam days. Starts from the bundled data files (offline demo); the online
/// version replaces it after login with the copy stored in Firestore
/// (`catalog/*` documents and the `faculty` collection), see [replace].
class Catalog {
  Catalog._() {
    useBundled();
  }

  static final Catalog instance = Catalog._();

  List<String> _days = kDays;
  Map<String, List<String>> _prereq = kPrereq;
  Map<int, List<(int, String)>> _exams = kExam;
  Map<int, int> _groups = {};

  /// Back to the data files inside the app (offline demo and tests).
  void useBundled() {
    replace(
      days: kDays,
      routine: kRoutine,
      courses: {
        for (final e in kOffer.entries) e.key: [for (final c in e.value.c) (c.$1, c.$2, c.$3)],
      },
      groups: {for (final e in kOffer.entries) e.key: e.value.n},
      faculty: [for (final f in kFaculty) Faculty(name: f.$1, shortForm: f.$2)],
      prerequisites: kPrereq,
      exams: kExam,
    );
  }

  /// Replaces all reference data at once (used with the data read from Firestore).
  void replace({
    required List<String> days,
    required List<RoutineRow> routine,
    required Map<int, List<OfferCourse>> courses,
    required Map<int, int> groups,
    required List<Faculty> faculty,
    required Map<String, List<String>> prerequisites,
    required Map<int, List<(int, String)>> exams,
  }) {
    _slots.clear();
    _bySection.clear();
    _bySemester.clear();
    _byCode.clear();
    _faculty.clear();
    _facultyByKey.clear();
    for (final row in routine) {
      final slot = _parseRow(row);
      _slots.add(slot);
      if (slot.sectionNo != null && !slot.isEee) {
        _bySection.putIfAbsent(slot.label, () => []).add(slot);
      }
    }
    for (final entry in courses.entries) {
      for (final c in entry.value) {
        final course = Course(code: c.$1, title: c.$2, credits: c.$3, semesterNo: entry.key);
        _bySemester.putIfAbsent(entry.key, () => []).add(course);
        _byCode.putIfAbsent(c.$1, () => course);
      }
    }
    for (final f in faculty) {
      _faculty.add(f);
      _facultyByKey[facultyKey(f.shortForm)] = f;
    }
    _days = days;
    _groups = groups;
    _prereq = prerequisites;
    _exams = exams;
  }

  final List<ClassSlot> _slots = [];
  final Map<String, List<ClassSlot>> _bySection = {};
  final Map<int, List<Course>> _bySemester = {};
  final Map<String, Course> _byCode = {};
  final List<Faculty> _faculty = [];
  final Map<String, Faculty> _facultyByKey = {};

  static final RegExp _courseRe = RegExp(r'^([A-Z]+ \d+)(?:\.(\d+))?( \(EEE\))?$');

  static ClassSlot _parseRow(RoutineRow row) {
    final m = _courseRe.firstMatch(row.$5) ?? _courseRe.firstMatch('TBA 000')!;
    final (start, end) = ClassSlot.parseTime(row.$3);
    return ClassSlot(
      day: row.$1,
      isLab: row.$2 == 'L',
      time: row.$3,
      startMinute: start,
      endMinute: end,
      room: row.$4,
      courseCode: m.group(1)!,
      sectionNo: m.group(2) == null ? null : int.parse(m.group(2)!),
      faculty: row.$6,
      isEee: m.group(3) != null,
    );
  }

  static String facultyKey(String shortForm) =>
      shortForm.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  List<String> get days => _days;
  List<ClassSlot> get allSlots => _slots;
  List<Faculty> get faculty => _faculty;
  int get semesterCount => _groups.length;
  List<int> get semesters => _groups.keys.toList()..sort();

  int groupCount(int semesterNo) => _groups[semesterNo] ?? 0;

  List<Course> coursesOf(int semesterNo) => _bySemester[semesterNo] ?? const [];
  Course? course(String code) => _byCode[code];
  String titleOf(String code) => _byCode[code]?.title ?? code;

  List<ClassSlot> slotsFor(String courseCode, int sectionNo) =>
      _bySection['$courseCode.$sectionNo'] ?? const [];

  List<String> facultyFor(String courseCode, int sectionNo) {
    final shorts = <String>[];
    for (final s in slotsFor(courseCode, sectionNo)) {
      if (s.faculty.isNotEmpty && !shorts.contains(s.faculty)) shorts.add(s.faculty);
    }
    return shorts;
  }

  bool teaches(String shortForm, String courseCode, int sectionNo) {
    final key = facultyKey(shortForm);
    return facultyFor(courseCode, sectionNo).any((f) => facultyKey(f) == key);
  }

  Faculty? facultyByShort(String shortForm) => _facultyByKey[facultyKey(shortForm)];

  /// Adds or replaces one faculty member (Accounts screen), keeping the list order.
  void upsertFaculty(Faculty f) {
    final key = facultyKey(f.shortForm);
    final i = _faculty.indexWhere((x) => facultyKey(x.shortForm) == key);
    if (i < 0) {
      _faculty.add(f);
    } else {
      _faculty[i] = f;
    }
    _facultyByKey[key] = f;
  }

  void removeFaculty(String shortForm) {
    final key = facultyKey(shortForm);
    _faculty.removeWhere((x) => facultyKey(x.shortForm) == key);
    _facultyByKey.remove(key);
  }

  String facultyName(String shortForm) => facultyByShort(shortForm)?.name ?? shortForm;

  List<(String, int)> sectionsTaughtBy(String shortForm) {
    final key = facultyKey(shortForm);
    final result = <(String, int)>[];
    for (final s in _slots) {
      if (s.isEee || s.sectionNo == null || facultyKey(s.faculty) != key) continue;
      final item = (s.courseCode, s.sectionNo!);
      if (!result.contains(item)) result.add(item);
    }
    return result;
  }

  List<String> prerequisitesOf(String courseCode) => _prereq[courseCode] ?? const [];

  List<(int, String)> examsOf(int semesterNo) => _exams[semesterNo] ?? const [];

  int? examDay(String courseCode, int semesterNo) {
    for (final (day, code) in examsOf(semesterNo)) {
      if (code == courseCode) return day;
    }
    return null;
  }

  int roomCapacity(String courseCode, int sectionNo) {
    final slots = slotsFor(courseCode, sectionNo);
    if (slots.isEmpty) return AppConfig.theoryRoomCapacity;
    return slots.any((s) => !s.isLab) ? AppConfig.theoryRoomCapacity : AppConfig.labRoomCapacity;
  }

  List<CourseSection> offerSections() {
    final result = <CourseSection>[];
    for (final sem in semesters) {
      final offer = kOffer[sem]!;
      for (final c in offer.c) {
        final groups = offer.s[c.$1] ?? const [];
        for (var g = 0; g < groups.length; g++) {
          if (groups[g].isEmpty) continue;
          result.add(CourseSection(
            id: CourseSection.makeId(c.$1, sem, g + 1),
            courseCode: c.$1,
            title: c.$2,
            credits: c.$3,
            semesterNo: sem,
            groupNo: g + 1,
            parts: [
              for (final p in groups[g])
                SectionPart(sectionNo: p.$1, capacity: p.$2, enrolled: 0),
            ],
          ));
        }
      }
    }
    return result;
  }
}
