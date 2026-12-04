import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/portal.dart';
import '../../models/student.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/catalog.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/badges.dart';
import '../../widgets/common.dart';
import '../../widgets/edu_app_bar.dart';
import '../../widgets/state_views.dart';

/// Administrator: add a student ([studentId] null) or edit one: profile,
/// semester, special consideration, fees, payment records, delete.
class StudentAccountScreen extends StatelessWidget {
  const StudentAccountScreen({super.key, this.studentId});

  final String? studentId;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiService>();
    final id = studentId;
    return Scaffold(
      appBar: EduAppBar(
        title: id == null ? 'New student' : 'Student account',
        subtitle: id,
      ),
      body: id == null
          ? const _StudentForm()
          : FutureView<(Student, FinanceSummary)>(
              load: () async => (await api.fetchStudent(id), await api.fetchFinance(id)),
              builder: (context, data, reload) =>
                  _StudentForm(student: data.$1, finance: data.$2, reload: reload),
            ),
    );
  }
}

class _StudentForm extends StatefulWidget {
  const _StudentForm({this.student, this.finance, this.reload});

  final Student? student;
  final FinanceSummary? finance;
  final Future<void> Function()? reload;

  @override
  State<_StudentForm> createState() => _StudentFormState();
}

class _StudentFormState extends State<_StudentForm> {
  /// The latest data (the page reloads after each change); the text fields keep
  /// what the Administrator typed.
  Student? get _s => widget.student;
  late final _id = TextEditingController(text: _s?.id);
  late final _name = TextEditingController(text: _s?.name);
  late final _batch = TextEditingController(text: _s?.batch);
  late final _phone = TextEditingController(text: _s?.phone);
  late final _email = TextEditingController(text: _s?.email);
  late final _dob = TextEditingController(text: _s?.dob);
  late final _blood = TextEditingController(text: _s?.bloodGroup);
  late final _present = TextEditingController(text: _s?.presentAddress);
  late final _permanent = TextEditingController(text: _s?.permanentAddress);
  late final _father = TextEditingController(text: _s?.fatherName);
  late final _mother = TextEditingController(text: _s?.motherName);
  late final _emergency = TextEditingController(text: _s?.emergencyContact);
  final _password = TextEditingController();
  late int _semester = _s?.semesterNo ?? 1;
  late bool _special = _s?.specialConsideration ?? false;

  late final _fee = TextEditingController(text: _amount(widget.finance?.semesterFee));
  late final _waiver = TextEditingController(text: _amount(widget.finance?.waiver));
  late final _previous = TextEditingController(text: _amount(widget.finance?.previousDues));
  late final _required = TextEditingController(text: _amount(widget.finance?.requiredAmount));
  bool _saving = false;

  bool get _isNew => _s == null;

  static String _amount(double? v) => v == null ? '0' : v.toStringAsFixed(0);

  List<TextEditingController> get _all => [
        _id, _name, _batch, _phone, _email, _dob, _blood, _present, _permanent, _father,
        _mother, _emergency, _password, _fee, _waiver, _previous, _required,
      ];

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  Student get _draft => Student(
        id: _id.text,
        name: _name.text,
        semesterNo: _semester,
        batch: _batch.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        dob: _dob.text.trim(),
        bloodGroup: _blood.text.trim(),
        presentAddress: _present.text.trim(),
        permanentAddress: _permanent.text.trim(),
        fatherName: _father.text.trim(),
        motherName: _mother.text.trim(),
        emergencyContact: _emergency.text.trim(),
        specialConsideration: _special,
      );

  Future<void> _run(Future<void> Function() action, String success, {bool close = false}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final ok = await runWithFeedback(context, action, success: success);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok && close) {
      Navigator.pop(context, true);
    } else if (ok) {
      await widget.reload?.call();
    }
  }

  Future<void> _saveProfile() {
    final api = context.read<ApiService>();
    final user = context.read<AuthProvider>().user!;
    return _isNew
        ? _run(() => api.createStudent(user, _draft, password: _password.text),
            'Student account created', close: true)
        : _run(() => api.updateStudent(user, _draft), 'Student details saved');
  }

  double? _parse(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', ''));

  Future<void> _saveFees() {
    final api = context.read<ApiService>();
    final user = context.read<AuthProvider>().user!;
    final values = [_parse(_fee), _parse(_waiver), _parse(_previous), _parse(_required)];
    if (values.contains(null)) {
      showAppSnackBar(context, 'Enter numbers only in the fee fields.', isError: true);
      return Future.value();
    }
    return _run(
      () => api.updateFinance(user, _s!.id,
          semesterFee: values[0]!,
          waiver: values[1]!,
          previousDues: values[2]!,
          requiredAmount: values[3]!),
      'Fees saved, clearance recalculated',
    );
  }

  Future<void> _addPayment() async {
    final payment = await showDialog<Payment>(context: context, builder: (_) => const _PaymentDialog());
    if (payment == null || !mounted) return;
    final api = context.read<ApiService>();
    final user = context.read<AuthProvider>().user!;
    await _run(() => api.addPayment(user, _s!.id, payment), 'Payment added');
  }

  Future<void> _deletePayment(Payment p) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete payment ${p.txnId}?',
      message: '${Formatters.money(p.amount)} on ${Formatters.date(p.date)}. '
          'The paid amount, dues and clearance are recalculated.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final api = context.read<ApiService>();
    final user = context.read<AuthProvider>().user!;
    await _run(() => api.deletePayment(user, _s!.id, p.txnId), 'Payment deleted');
  }

  Future<void> _deleteAccount() async {
    final s = _s!;
    final ok = await confirmDialog(
      context,
      title: 'Delete ${s.id}?',
      message: '${s.name}: the student record, transcript, finance and payments are removed '
          'and the login is blocked. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final api = context.read<ApiService>();
    final user = context.read<AuthProvider>().user!;
    await _run(() => api.deleteStudent(user, s.id), '${s.id} deleted', close: true);
  }

  Widget _field(TextEditingController c, String label,
          {TextInputType? keyboard,
          bool enabled = true,
          bool obscure = false,
          String? helper,
          List<TextInputFormatter>? formatters}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          enabled: enabled,
          obscureText: obscure,
          keyboardType: keyboard,
          inputFormatters: formatters,
          style: const TextStyle(color: AppColors.text),
          decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
        ),
      );

  Widget _money(TextEditingController c, String label) => _field(c, label,
      keyboard: const TextInputType.numberWithOptions(decimal: true),
      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]);

  Widget _button(String label, VoidCallback onPressed, {IconData? icon}) => FilledButton.icon(
        onPressed: _saving ? null : onPressed,
        icon: Icon(icon ?? Icons.save_outlined),
        label: Text(_saving ? 'Saving...' : label),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          minimumSize: const Size.fromHeight(48),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final f = widget.finance;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(context).viewInsets.bottom + 28),
      children: [
        if (s != null) ...[
          AppCard(
            child: Row(
              children: [
                Avatar(s.initials, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${s.clearanceType.label}  |  Dues ${Formatters.money(s.dues)}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ),
                ),
                ClearanceBadge(s.clearanceStatus),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        const SectionHeader('Profile', padding: EdgeInsets.only(top: 8, bottom: 10)),
        _field(_id, 'Student ID (9 digits)',
            enabled: _isNew,
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly]),
        _field(_name, 'Full name'),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<int>(
            initialValue: _semester,
            decoration: const InputDecoration(labelText: 'Semester'),
            items: [
              for (final n in Catalog.instance.semesters)
                DropdownMenuItem(value: n, child: Text('Semester $n')),
            ],
            onChanged: (v) => setState(() => _semester = v ?? _semester),
          ),
        ),
        _field(_batch, 'Batch (for example Fall 2023)'),
        _field(_phone, 'Phone', keyboard: TextInputType.phone),
        _field(_email, 'Email', keyboard: TextInputType.emailAddress),
        _field(_dob, 'Date of birth'),
        _field(_blood, 'Blood group'),
        _field(_present, 'Present address'),
        _field(_permanent, 'Permanent address'),
        _field(_father, 'Father\'s name'),
        _field(_mother, 'Mother\'s name'),
        _field(_emergency, 'Emergency contact'),
        if (_isNew)
          _field(_password, 'Password for the new login',
              obscure: true,
              helper: 'At least 6 characters; the student signs in with the ID and this password. '
                  'If this ID was deleted before, its old login is enabled again with its old password.')
        else
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _special,
            activeTrackColor: AppColors.primary,
            title: const Text('Special consideration'),
            subtitle: const Text('Changing it recalculates the clearance',
                style: TextStyle(fontSize: 12)),
            onChanged: (v) => setState(() => _special = v),
          ),
        const SizedBox(height: 6),
        _button(_isNew ? 'Create account' : 'Save details', _saveProfile,
            icon: _isNew ? Icons.person_add_alt_1_outlined : null),
        if (s != null && f != null) ...[
          const SectionHeader('Fees'),
          AppCard(
            child: Column(
              children: [
                InfoRow('Total payable', Formatters.money(f.totalPayable)),
                InfoRow('Paid (sum of payments)', Formatters.money(f.paid)),
                InfoRow('Dues', Formatters.money(f.dues),
                    valueColor: f.dues > 0 ? AppColors.danger : AppColors.success, bold: true),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _money(_fee, 'Semester fee (Tk)'),
          _money(_waiver, 'Waiver (Tk)'),
          _money(_previous, 'Previous dues (Tk)'),
          _money(_required, 'Required amount for special consideration (Tk)'),
          _button('Save fees', _saveFees),
          SectionHeader('Payments (${f.payments.length})',
              trailing: TextButton.icon(
                onPressed: _saving ? null : _addPayment,
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              )),
          if (f.payments.isEmpty)
            const Text('No payments recorded.', style: TextStyle(color: AppColors.textMuted)),
          for (final p in f.payments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Formatters.money(p.amount),
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${p.txnId}  |  ${p.type}  |  ${Formatters.date(p.date)}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete payment',
                      onPressed: _saving ? null : () => _deletePayment(p),
                      icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _saving ? null : _deleteAccount,
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete student account'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              minimumSize: const Size.fromHeight(46),
            ),
          ),
        ],
      ],
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog();

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _amount = TextEditingController();
  final _txn = TextEditingController();
  String _type = 'Bank deposit';

  static const _types = ['Bank deposit', 'E-payment', 'Cash'];

  @override
  void dispose() {
    _amount.dispose();
    _txn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amount = double.tryParse(_amount.text.trim());
    final ready = amount != null && amount > 0 && _txn.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Add payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              style: const TextStyle(color: AppColors.text),
              decoration: const InputDecoration(labelText: 'Amount (Tk)'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _txn,
              style: const TextStyle(color: AppColors.text),
              decoration: const InputDecoration(labelText: 'Transaction ID'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final t in _types) DropdownMenuItem(value: t, child: Text(t))],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 8),
            Text('Date: today (${Formatters.date(DateTime.now())})',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
          onPressed: ready
              ? () {
                  final now = DateTime.now();
                  Navigator.pop(
                    context,
                    Payment(
                      date: DateTime(now.year, now.month, now.day),
                      amount: amount,
                      type: _type,
                      txnId: _txn.text.trim(),
                      verifiedBy: 'Administrator',
                    ),
                  );
                }
              : null,
          child: const Text('Add'),
        ),
      ],
    );
  }
}
