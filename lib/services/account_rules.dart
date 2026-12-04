import '../models/app_user.dart';
import '../models/portal.dart';
import '../models/student.dart';
import 'api_service.dart';
import 'catalog.dart';

/// Checks for the Accounts screen, shared by both backends so the messages
/// are the same online and offline.
class AccountRules {
  AccountRules._();

  static void requireAdmin(AppUser actor) {
    if (!actor.isAdmin) throw const ApiException('Only the Administrator can do this.');
  }

  /// New logins need a password of at least 6 characters (Firebase's minimum).
  static void checkPassword(String password) {
    if (password.length < 6) {
      throw const ApiException('The password must have at least 6 characters.');
    }
  }

  static Student checkStudent(Student s) {
    final id = s.id.trim();
    if (!RegExp(r'^\d{9}$').hasMatch(id)) {
      throw const ApiException('The student ID must have 9 digits, for example 233000013.');
    }
    if (s.name.trim().isEmpty) throw const ApiException('Enter the student\'s name.');
    final semesters = Catalog.instance.semesterCount;
    if (s.semesterNo < 1 || s.semesterNo > semesters) {
      throw ApiException('The semester must be between 1 and $semesters.');
    }
    final email = s.email.trim();
    if (email.isNotEmpty && !email.contains('@')) {
      throw const ApiException('Enter a valid email address or leave it empty.');
    }
    return s.copyWith(id: id, name: s.name.trim(), email: email);
  }

  static Faculty checkFaculty(Faculty f) {
    final short = f.shortForm.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9. ]{0,11}$').hasMatch(short) ||
        Catalog.facultyKey(short).isEmpty) {
      throw const ApiException(
          'The short form must start with a letter and use letters, digits, dots or spaces '
          '(at most 12), for example TRINA or Dr. MK.');
    }
    if (RegExp(r'^\d+$').hasMatch(Catalog.facultyKey(short))) {
      throw const ApiException('The short form cannot be only digits (that is a student ID).');
    }
    if (Catalog.facultyKey(short) == 'ADMIN') {
      throw const ApiException('That short form is reserved.');
    }
    if (f.name.trim().isEmpty) throw const ApiException('Enter the faculty member\'s name.');
    final email = f.emailAddress.trim();
    if (email.isNotEmpty && !email.contains('@')) {
      throw const ApiException('Enter a valid email address or leave it empty.');
    }
    return Faculty(
      name: f.name.trim(),
      shortForm: short,
      emailAddress: email,
      phoneNumber: f.phoneNumber.trim(),
      positionTitle: f.positionTitle.trim(),
    );
  }

  static void checkAmounts(List<double> amounts) {
    if (amounts.any((a) => a < 0 || a.isNaN)) {
      throw const ApiException('Amounts cannot be negative.');
    }
  }

  static Payment checkPayment(Payment p, Iterable<Payment> existing) {
    final txn = p.txnId.trim();
    if (txn.isEmpty) throw const ApiException('Enter the transaction ID.');
    if (txn.contains('/')) throw const ApiException('The transaction ID cannot contain "/".');
    if (p.amount <= 0) throw const ApiException('The amount must be more than 0.');
    if (existing.any((x) => x.txnId == txn)) {
      throw ApiException('A payment with transaction ID $txn is already recorded.');
    }
    return Payment(
      date: p.date,
      amount: p.amount,
      type: p.type.trim().isEmpty ? 'Bank deposit' : p.type.trim(),
      txnId: txn,
      verifiedBy: p.verifiedBy,
    );
  }

  /// The student after a finance change: dues, paid and required amount from
  /// [finance], and the clearance recalculated with the rule of Plan §3.
  static Student withFinance(Student s, FinanceSummary finance, {bool? specialConsideration}) {
    final special = specialConsideration ?? s.specialConsideration;
    final (status, type) = ClearanceRules.evaluate(
      dues: finance.dues,
      specialConsideration: special,
      paid: finance.paid,
      requiredAmount: finance.requiredAmount,
    );
    return s.copyWith(
      dues: finance.dues,
      paidAmount: finance.paid,
      requiredAmount: finance.requiredAmount,
      specialConsideration: special,
      clearanceStatus: status,
      clearanceType: type,
    );
  }

  static String clearanceMessage(ClearanceStatus status) =>
      'Your clearance is now: ${status.label}. ${status.remark}';
}
