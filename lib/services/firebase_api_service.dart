import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';
import '../models/course.dart';
import '../models/enrollment.dart';
import '../models/extra_request.dart';
import '../models/portal.dart';
import '../models/student.dart';
import 'api_service.dart';
import 'catalog.dart';

/// The online backend: Firebase Auth checks passwords, Cloud Firestore stores
/// the data (Spark plan, no server code). Every check also runs again in the
/// Firestore Security Rules (`firestore.rules`).
///
/// Built step by step (PROJECT_ROADMAP.md, Phase 4): B3 login and session;
/// B4 reads; B5 advising core; B6 requests and admin tools; B7 accounts.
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
    return user;
  }

  @override
  Future<AppUser?> restoreSession() async {
    final current = _auth.currentUser;
    if (current == null) return null;
    try {
      final user = await _profile(current.uid);
      if (user == null) await _auth.signOut();
      return user;
    } on ApiException {
      return null;
    }
  }

  @override
  Future<void> logout() => _auth.signOut();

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

  // ------------------------------------------------- not built yet (B4 - B7)

  static Never _notReady(String step) => throw ApiException(
      'This part of the online version is not ready yet (backend step $step). '
      'Use offline demo mode for now.');

  @override
  Future<Student> fetchStudent(String studentId) => _notReady('B4');
  @override
  Future<List<Student>> fetchStudents() => _notReady('B4');
  @override
  Future<Student> updateContact(String studentId,
          {required String phone,
          required String email,
          required String presentAddress,
          required String emergencyContact}) =>
      _notReady('B4');
  @override
  Future<Student> updatePhoto(String studentId, Uint8List? bytes) => _notReady('B4');
  @override
  Future<List<TranscriptEntry>> fetchTranscript(String studentId) => _notReady('B4');
  @override
  Future<FinanceSummary> fetchFinance(String studentId) => _notReady('B4');
  @override
  Future<List<CourseSection>> fetchSections({int? semesterNo}) => _notReady('B4');
  @override
  Future<CourseSection> changeSeats(AppUser actor, String sectionId, int capacity,
          {int? partNo}) =>
      _notReady('B5');
  @override
  Future<List<Enrollment>> fetchEnrollments(String studentId) => _notReady('B4');
  @override
  Future<List<Enrollment>> fetchSectionEnrollments(String sectionId) => _notReady('B4');
  @override
  Future<List<Enrollment>> enrollSelected(String studentId, List<String> sectionIds,
          {bool acceptConflicts = false}) =>
      _notReady('B5');
  @override
  Future<List<Enrollment>> staffAdvise(AppUser actor, String studentId, List<String> sectionIds,
          {bool acceptConflicts = false}) =>
      _notReady('B5');
  @override
  Future<void> staffDrop(AppUser actor, String enrollmentId) => _notReady('B5');
  @override
  Future<List<WaitlistEntry>> fetchWaitlist(String studentId) => _notReady('B4');
  @override
  Future<List<WaitlistEntry>> fetchSectionWaitlist(String sectionId) => _notReady('B4');
  @override
  Future<WaitlistEntry> joinWaitlist(String studentId, String sectionId,
          {bool acceptConflicts = false}) =>
      _notReady('B5');
  @override
  Future<void> leaveWaitlist(String entryId) => _notReady('B5');
  @override
  Future<List<ExtraRequest>> fetchMyRequests(String studentId) => _notReady('B4');
  @override
  Future<List<ExtraRequest>> fetchRequestsFor(AppUser staff) => _notReady('B4');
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
  Future<AdvisingWindows> fetchWindows() => _notReady('B4');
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
  Future<List<AuditLog>> fetchAuditLogs() => _notReady('B4');
  @override
  Future<List<Notice>> fetchNotices() => _notReady('B4');
  @override
  Future<Notice> saveNotice(AppUser actor, Notice notice) => _notReady('B6');
  @override
  Future<void> deleteNotice(AppUser actor, String noticeId) => _notReady('B6');
  @override
  Future<Set<String>> fetchReadNoticeIds(String userId) => _notReady('B4');
  @override
  Future<void> markNoticeRead(String userId, String noticeId) => _notReady('B4');
  @override
  Future<List<Faq>> fetchFaqs() => _notReady('B4');
  @override
  Future<Faq> saveFaq(AppUser actor, Faq faq) => _notReady('B6');
  @override
  Future<void> deleteFaq(AppUser actor, String faqId) => _notReady('B6');
  @override
  Future<List<AppNotification>> fetchNotifications(String userId) => _notReady('B4');
  @override
  Future<void> markNotificationsRead(String userId) => _notReady('B4');
}
