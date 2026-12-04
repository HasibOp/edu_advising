import 'dart:typed_data';

import '../models/app_user.dart';
import '../models/course.dart';
import '../models/enrollment.dart';
import '../models/extra_request.dart';
import '../models/portal.dart';
import '../models/special_request.dart';
import '../models/student.dart';
import 'catalog.dart';

class ApiException implements Exception {
  const ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ConflictException extends ApiException {
  const ConflictException(this.conflicts)
      : super('Some of these courses clash with each other.');
  final List<String> conflicts;
}

enum ClearanceAction { give, revoke, special }

abstract class ApiService {
  /// True when the password is really checked (Firebase). The offline demo
  /// accepts any non-empty password.
  bool get usesRealPasswords;

  Future<AppUser> login(String username, String password, UserRole role);

  /// The user still signed in from the last time the app was open, or null.
  Future<AppUser?> restoreSession();

  Future<void> logout();

  Future<Student> fetchStudent(String studentId);
  Future<List<Student>> fetchStudents();
  Future<Student> updateContact(
    String studentId, {
    required String phone,
    required String email,
    required String presentAddress,
    required String emergencyContact,
  });

  Future<Student> updatePhoto(String studentId, Uint8List? bytes);
  Future<List<TranscriptEntry>> fetchTranscript(String studentId);
  Future<FinanceSummary> fetchFinance(String studentId);

  Future<List<CourseSection>> fetchSections({int? semesterNo});
  /// Changes the seats of one part of a section. [partNo] is the part's
  /// section number (for a split lab, 11 means `.11`); null means the first part.
  Future<CourseSection> changeSeats(AppUser actor, String sectionId, int capacity, {int? partNo});

  Future<List<Enrollment>> fetchEnrollments(String studentId);
  Future<List<Enrollment>> fetchSectionEnrollments(String sectionId);

  Future<List<Enrollment>> enrollSelected(String studentId, List<String> sectionIds,
      {bool acceptConflicts = false});

  Future<List<Enrollment>> staffAdvise(
      AppUser actor, String studentId, List<String> sectionIds,
      {bool acceptConflicts = false});
  Future<void> staffDrop(AppUser actor, String enrollmentId);

  Future<List<WaitlistEntry>> fetchWaitlist(String studentId);
  Future<List<WaitlistEntry>> fetchSectionWaitlist(String sectionId);
  Future<WaitlistEntry> joinWaitlist(String studentId, String sectionId,
      {bool acceptConflicts = false});
  Future<void> leaveWaitlist(String entryId);

  Future<List<ExtraRequest>> fetchMyRequests(String studentId);
  Future<List<ExtraRequest>> fetchRequestsFor(AppUser staff);
  Future<ExtraRequest> createExtraRequest({
    required String studentId,
    required String sectionId,
    required RequestKind kind,
    required RequestReason reason,
    String comment = '',
    bool acceptConflicts = false,
  });
  Future<ExtraRequest> withdrawExtraRequest(String requestId);
  Future<ExtraRequest> decideExtraRequest(
      AppUser actor, String requestId, bool approve, String comment);

  Future<Student> setClearance(AppUser actor, String studentId, ClearanceAction action);
  Future<AdvisingWindows> fetchWindows();
  Future<AdvisingWindows> updateWindows(AppUser actor, AdvisingWindows windows);
  Future<void> saveCourse(
    AppUser actor, {
    required String code,
    required String title,
    required double credits,
    required int semesterNo,
    required bool isNew,
    int capacity = 30,
  });
  Future<void> deleteCourse(AppUser actor, String code, int semesterNo);
  Future<void> addSectionGroup(AppUser actor, int semesterNo, int capacity);
  Future<void> deleteSectionGroup(AppUser actor, int semesterNo, int groupNo);
  Future<List<AuditLog>> fetchAuditLogs();

  Future<List<Notice>> fetchNotices();
  Future<Notice> saveNotice(AppUser actor, Notice notice);
  Future<void> deleteNotice(AppUser actor, String noticeId);
  Future<Set<String>> fetchReadNoticeIds(String userId);
  Future<void> markNoticeRead(String userId, String noticeId);
  Future<List<Faq>> fetchFaqs();
  Future<Faq> saveFaq(AppUser actor, Faq faq);
  Future<void> deleteFaq(AppUser actor, String faqId);
  Future<List<AppNotification>> fetchNotifications(String userId);
  Future<void> markNotificationsRead(String userId);

  // Accounts (Administrator): students and faculty with their logins.

  /// The faculty list with contact details (the directory and the Accounts screen).
  Future<List<Faculty>> fetchFaculty();

  /// Creates the student record, an empty finance record and the login
  /// (username = student ID, with [password]).
  Future<Student> createStudent(AppUser actor, Student student, {required String password});

  /// Profile, semester and special consideration (clearance is recalculated).
  Future<Student> updateStudent(AppUser actor, Student student);

  /// Removes the student's records and blocks the login. Refused while the
  /// student has courses.
  Future<void> deleteStudent(AppUser actor, String studentId);

  Future<Faculty> createFaculty(AppUser actor, Faculty faculty, {required String password});
  Future<Faculty> updateFaculty(AppUser actor, Faculty faculty);
  Future<void> deleteFaculty(AppUser actor, String shortForm);

  // Finance (Administrator). "Paid" is always the sum of the payment records;
  // every change recalculates dues and clearance (Plan §3).

  Future<FinanceSummary> updateFinance(AppUser actor, String studentId,
      {required double semesterFee,
      required double waiver,
      required double previousDues,
      required double requiredAmount});
  Future<FinanceSummary> addPayment(AppUser actor, String studentId, Payment payment);
  Future<FinanceSummary> deletePayment(AppUser actor, String studentId, String txnId);

  // Special consideration: the student applies, the Administrator decides.

  Future<SpecialRequest> applySpecialConsideration(String studentId, String comment);
  Future<SpecialRequest> withdrawSpecialRequest(String requestId);

  /// One student's requests, or all of them (Administrator) when [studentId] is null.
  /// Pending first, then newest first.
  Future<List<SpecialRequest>> fetchSpecialRequests({String? studentId});
  Future<SpecialRequest> decideSpecialRequest(
      AppUser actor, String requestId, bool approve, String comment);

  // Live updates (B8). Each stream gives the current value as soon as it is
  // listened to, then a new value after every change made by anyone, until
  // the subscription is cancelled. Errors arrive as [ApiException].

  Stream<Student> watchStudent(String studentId);
  Stream<List<CourseSection>> watchSections({int? semesterNo});
  Stream<List<Enrollment>> watchEnrollments(String studentId);
  Stream<List<ExtraRequest>> watchMyRequests(String studentId);
  Stream<List<ExtraRequest>> watchRequestsFor(AppUser staff);
  Stream<AdvisingWindows> watchWindows();
  Stream<List<Notice>> watchNotices();
  Stream<List<AppNotification>> watchNotifications(String userId);
  Stream<List<SpecialRequest>> watchSpecialRequests({String? studentId});
}
