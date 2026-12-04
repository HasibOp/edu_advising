import 'package:flutter/foundation.dart';

import '../models/course.dart';
import '../models/enrollment.dart';
import '../models/extra_request.dart';
import '../models/portal.dart';
import '../models/student.dart';
import '../services/advising_rules.dart';
import '../services/api_service.dart';
import 'live_subscriptions.dart';

/// The signed-in student's advising data. Student record, windows, the
/// semester's sections, enrolments and requests are live (B8): another
/// phone's enrolment changes the seat counts here within seconds.
class AdvisingProvider extends ChangeNotifier {
  AdvisingProvider(this._api);

  final ApiService _api;
  final LiveSubscriptions _live = LiveSubscriptions();
  int _generation = 0;
  bool _ready = false;
  int? _sectionsSemester;
  Future<void>? _sectionsReady;

  String? _studentId;
  Student? _student;
  AdvisingWindows? _windows;
  List<CourseSection> _sections = [];
  List<Enrollment> _enrollments = [];
  List<WaitlistEntry> _waitlist = [];
  List<ExtraRequest> _requests = [];
  Set<String> _passed = {};
  bool _isLoading = false;
  bool _isBusy = false;
  String? _error;

  final Set<String> _selected = {};
  int? _selectedGroup;

  Student? get student => _student;
  AdvisingWindows? get windows => _windows;
  List<CourseSection> get sections => _sections;
  List<Enrollment> get enrollments => _enrollments;
  List<WaitlistEntry> get waitlist => _waitlist;
  List<ExtraRequest> get requests => _requests;
  bool get isLoading => _isLoading;

  bool get isBusy => _isBusy;
  String? get error => _error;
  bool get hasData => _student != null;

  bool get regularOpen => _windows?.regularOpen ?? false;
  bool get extraOpen => _windows?.extraOpen ?? false;
  bool get canAdvise => (_student?.clearanceStatus.canAdvise ?? false) && regularOpen;

  List<SectionGroup> get groups =>
      _student == null ? const [] : SectionGroup.fromSections(_student!.semesterNo, _sections);

  int? get lockedGroup => _student?.lockedGroup;
  bool isViewOnly(int groupNo) => lockedGroup != null && lockedGroup != groupNo;

  double get credits => _enrollments.fold(0, (sum, e) => sum + e.credits);
  List<Enrollment> get regular =>
      _enrollments.where((e) => e.type == EnrollmentType.regular).toList();
  List<Enrollment> get extra => _enrollments.where((e) => e.type == EnrollmentType.extra).toList();

  Enrollment? enrollmentForCourse(String courseCode) {
    for (final e in _enrollments) {
      if (e.courseCode == courseCode) return e;
    }
    return null;
  }

  WaitlistEntry? waitlistFor(String sectionId) {
    for (final w in _waitlist) {
      if (w.sectionId == sectionId) return w;
    }
    return null;
  }

  ExtraRequest? requestFor(String courseCode, RequestKind kind) {
    for (final r in _requests) {
      if (r.courseCode == courseCode && r.kind == kind && r.status.blocksNewRequest) return r;
    }
    return null;
  }

  List<String> missingPrerequisites(String courseCode) =>
      AdvisingRules.missingPrerequisites(courseCode, _passed);

  /// Starts listening for [studentId]; completes when every first value is in.
  Future<void> load(String studentId) async {
    final generation = ++_generation;
    _live.cancel();
    _ready = false;
    _sectionsSemester = null;
    _sectionsReady = null;
    _studentId = studentId;
    _isLoading = !hasData;
    _error = null;
    notifyListeners();
    try {
      await Future.wait([
        _live.listen(_api.watchStudent(studentId), _onStudent),
        _live.listen(_api.watchWindows(), (w) {
          _windows = w;
          notifyListeners();
        }),
        _live.listen(_api.watchEnrollments(studentId), (list) {
          _enrollments = list;
          notifyListeners();
          _reloadWaitlist();
        }),
        _live.listen(_api.watchMyRequests(studentId), (list) {
          _requests = list;
          notifyListeners();
        }),
        _loadStatic(studentId),
      ]);
      await _sectionsReady;
      if (generation == _generation) _ready = true;
    } on ApiException catch (e) {
      if (generation == _generation) _error = e.message;
    } finally {
      if (generation == _generation) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// The waitlist (positions depend on other students) and the passed
  /// courses have no stream; they are read here.
  Future<void> _loadStatic(String studentId) async {
    final results = await Future.wait([
      _api.fetchWaitlist(studentId),
      _api.fetchTranscript(studentId),
    ]);
    if (studentId != _studentId) return;
    _waitlist = results[0] as List<WaitlistEntry>;
    _passed = {
      for (final t in results[1] as List<TranscriptEntry>)
        if (t.passed) t.courseCode,
    };
  }

  void _onStudent(Student student) {
    _student = student;
    // The sections follow the student's semester (the Administrator may change it).
    if (_sectionsSemester != student.semesterNo) {
      _sectionsSemester = student.semesterNo;
      _sectionsReady = _live.listen(
        _api.watchSections(semesterNo: student.semesterNo),
        (list) {
          _sections = list;
          notifyListeners();
          _reloadWaitlist();
        },
        key: 'sections',
      )..ignore();
    }
    notifyListeners();
  }

  /// Seats or enrolments changed: if the student waits for a seat, their
  /// position (or the seat itself) may have changed too.
  Future<void> _reloadWaitlist() async {
    final id = _studentId;
    if (!_ready || id == null || _waitlist.isEmpty) return;
    try {
      final list = await _api.fetchWaitlist(id);
      if (id != _studentId) return;
      _waitlist = list;
      notifyListeners();
    } on ApiException {
      return;
    }
  }

  /// Pull to refresh, and after each action. While the streams are live they
  /// already hold the new data; only the waitlist and transcript are read.
  Future<void> refresh() async {
    final id = _studentId;
    if (id == null) return;
    if (!_ready || _error != null || !_live.isActive) return load(id);
    try {
      await _loadStatic(id);
      notifyListeners();
    } on ApiException {
      return;
    }
  }

  Set<String> get selected => _selected;
  bool isSelected(String sectionId) => _selected.contains(sectionId);

  double get selectedCredits => _sections
      .where((s) => _selected.contains(s.id))
      .fold(0, (sum, s) => sum + s.credits);

  void openGroup(int groupNo) {
    if (_selectedGroup != groupNo) {
      _selected.clear();
      _selectedGroup = groupNo;
    }
  }

  bool canSelect(CourseSection s) =>
      canAdvise &&
      !s.isFull &&
      !isViewOnly(s.groupNo) &&
      enrollmentForCourse(s.courseCode) == null;

  void toggle(CourseSection s) {
    if (!canSelect(s)) return;
    if (!_selected.remove(s.id)) _selected.add(s.id);
    notifyListeners();
  }

  void selectAll(SectionGroup group) {
    for (final s in group.sections) {
      if (canSelect(s)) _selected.add(s.id);
    }
    notifyListeners();
  }

  void clearSelection() {
    _selected.clear();
    notifyListeners();
  }

  Future<T> _busy<T>(Future<T> Function() action) async {
    _isBusy = true;
    notifyListeners();
    try {
      final result = await action();
      await refresh();
      return result;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<List<Enrollment>> confirmSelection({bool acceptConflicts = false}) async {
    final ids = _selected.toList();
    final result = await _busy(
        () => _api.enrollSelected(_studentId!, ids, acceptConflicts: acceptConflicts));
    _selected.clear();
    notifyListeners();
    return result;
  }

  Future<WaitlistEntry> joinWaitlist(String sectionId, {bool acceptConflicts = false}) =>
      _busy(() => _api.joinWaitlist(_studentId!, sectionId, acceptConflicts: acceptConflicts));

  Future<void> leaveWaitlist(String entryId) => _busy(() => _api.leaveWaitlist(entryId));

  Future<ExtraRequest> sendRequest({
    required String sectionId,
    required RequestKind kind,
    required RequestReason reason,
    String comment = '',
    bool acceptConflicts = false,
  }) =>
      _busy(() => _api.createExtraRequest(
            studentId: _studentId!,
            sectionId: sectionId,
            kind: kind,
            reason: reason,
            comment: comment,
            acceptConflicts: acceptConflicts,
          ));

  Future<ExtraRequest> withdrawRequest(String requestId) =>
      _busy(() => _api.withdrawExtraRequest(requestId));

  Future<void> updateContact({
    required String phone,
    required String email,
    required String presentAddress,
    required String emergencyContact,
  }) =>
      _busy(() => _api.updateContact(
            _studentId!,
            phone: phone,
            email: email,
            presentAddress: presentAddress,
            emergencyContact: emergencyContact,
          ));

  Future<void> updatePhoto(Uint8List? bytes) =>
      _busy(() => _api.updatePhoto(_studentId!, bytes));

  void clear() {
    _generation++;
    _live.cancel();
    _ready = false;
    _sectionsSemester = null;
    _sectionsReady = null;
    _isLoading = false;
    _studentId = null;
    _student = null;
    _windows = null;
    _sections = [];
    _enrollments = [];
    _waitlist = [];
    _requests = [];
    _passed = {};
    _selected.clear();
    _selectedGroup = null;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _live.cancel();
    super.dispose();
  }
}
