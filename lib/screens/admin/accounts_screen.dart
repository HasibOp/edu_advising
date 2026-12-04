import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/admin_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/catalog.dart';
import '../../utils/app_config.dart';
import '../../utils/app_theme.dart';
import '../../widgets/badges.dart';
import '../../widgets/common.dart';
import '../../widgets/edu_app_bar.dart';
import '../../widgets/state_views.dart';
import 'student_account_screen.dart';

/// Administrator: create, read, update and delete student and faculty
/// accounts (each with its login).
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: Colors.white,
            child: TabBar(
              labelColor: AppColors.primary,
              indicatorColor: AppColors.primary,
              unselectedLabelColor: AppColors.textMuted,
              tabs: [Tab(text: 'Students'), Tab(text: 'Faculty')],
            ),
          ),
          Expanded(child: TabBarView(children: [_StudentsTab(), _FacultyTab()])),
        ],
      ),
    );
  }
}

class _StudentsTab extends StatefulWidget {
  const _StudentsTab();

  @override
  State<_StudentsTab> createState() => _StudentsTabState();
}

class _StudentsTabState extends State<_StudentsTab> {
  String _query = '';

  Future<void> _open([String? studentId]) async {
    await openPage<bool>(context, StudentAccountScreen(studentId: studentId));
    // Reload in any case: details, fees or clearance may have changed.
    if (mounted) await context.read<AdminProvider>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (admin.isLoading) return const LoadingView();
    if (admin.error != null) return ErrorView(message: admin.error!, onRetry: admin.refresh);
    final list = admin.students
        .where((s) =>
            _query.isEmpty || s.id.contains(_query) || s.name.toLowerCase().contains(_query))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _open(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add student'),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: admin.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
          children: [
            SearchField(
              hint: 'Search ID or name',
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
            Text('${list.length} of ${admin.students.length} students',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 6),
            if (list.isEmpty) const EmptyState(icon: Icons.search_off, title: 'No students match'),
            for (final s in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  onTap: () => _open(s.id),
                  child: Row(
                    children: [
                      Avatar(s.initials, size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${s.id}  |  Semester ${s.semesterNo}',
                                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(child: ClearanceBadge(s.clearanceStatus)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FacultyTab extends StatefulWidget {
  const _FacultyTab();

  @override
  State<_FacultyTab> createState() => _FacultyTabState();
}

class _FacultyTabState extends State<_FacultyTab> {
  String _query = '';

  Future<void> _edit([Faculty? faculty]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FacultyForm(faculty: faculty),
    );
    if (saved == true && mounted) await context.read<AdminProvider>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (admin.isLoading) return const LoadingView();
    if (admin.error != null) return ErrorView(message: admin.error!, onRetry: admin.refresh);
    final list = admin.faculty
        .where((f) =>
            _query.isEmpty ||
            f.name.toLowerCase().contains(_query) ||
            f.shortForm.toLowerCase().contains(_query))
        .toList();
    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _edit(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add faculty'),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: admin.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
          children: [
            SearchField(
              hint: 'Search name or short form',
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
            Text('${list.length} of ${admin.faculty.length} faculty members',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 6),
            if (list.isEmpty) const EmptyState(icon: Icons.search_off, title: 'No faculty match'),
            for (final f in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  onTap: () => _edit(f),
                  child: Row(
                    children: [
                      Avatar(f.initials, size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(f.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('${f.shortForm}  |  ${f.position}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                      if (Catalog.facultyKey(f.shortForm) ==
                          Catalog.facultyKey(AppConfig.deanShortForm))
                        const StatusPill('Dean', color: AppColors.primary),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FacultyForm extends StatefulWidget {
  const _FacultyForm({this.faculty});

  final Faculty? faculty;

  @override
  State<_FacultyForm> createState() => _FacultyFormState();
}

class _FacultyFormState extends State<_FacultyForm> {
  late final _name = TextEditingController(text: widget.faculty?.name);
  late final _short = TextEditingController(text: widget.faculty?.shortForm);
  late final _email = TextEditingController(text: widget.faculty?.emailAddress);
  late final _phone = TextEditingController(text: widget.faculty?.phoneNumber);
  late final _position = TextEditingController(text: widget.faculty?.positionTitle);
  final _password = TextEditingController();
  bool _saving = false;

  bool get _isNew => widget.faculty == null;

  @override
  void dispose() {
    for (final c in [_name, _short, _email, _phone, _position, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Faculty get _draft => Faculty(
        name: _name.text,
        shortForm: _short.text,
        emailAddress: _email.text,
        phoneNumber: _phone.text,
        positionTitle: _position.text,
      );

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final api = context.read<ApiService>();
    final user = context.read<AuthProvider>().user!;
    final ok = await runWithFeedback(
      context,
      () => _isNew
          ? api.createFaculty(user, _draft, password: _password.text)
          : api.updateFaculty(user, _draft),
      success: _isNew ? 'Faculty account created' : 'Faculty details saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final f = widget.faculty!;
    final ok = await confirmDialog(
      context,
      title: 'Delete ${f.shortForm}?',
      message: '${f.name} is removed from the faculty list and can no longer sign in. '
          'Their classes in the routine stay; the Dean can manage those sections.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final api = context.read<ApiService>();
    final user = context.read<AuthProvider>().user!;
    final done = await runWithFeedback(context, () => api.deleteFaculty(user, f.shortForm),
        success: '${f.shortForm} deleted');
    if (done && mounted) Navigator.pop(context, true);
  }

  Widget _field(TextEditingController c, String label,
          {TextInputType? keyboard, bool enabled = true, bool obscure = false, String? helper}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          enabled: enabled,
          obscureText: obscure,
          keyboardType: keyboard,
          style: const TextStyle(color: AppColors.text),
          decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_isNew ? 'New faculty account' : 'Edit ${widget.faculty!.shortForm}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            _field(_name, 'Full name (for example Ms. Trina Chakroborty)'),
            _field(_short, 'Short form (username)',
                enabled: _isNew,
                helper: _isNew ? 'Used to sign in and in the routine, for example TRINA.' : null),
            _field(_position, 'Position (optional)'),
            _field(_email, 'Email (optional)', keyboard: TextInputType.emailAddress),
            _field(_phone, 'Phone (optional)', keyboard: TextInputType.phone),
            if (_isNew)
              _field(_password, 'Password for the new login',
                  obscure: true,
                  helper: 'At least 6 characters. If this short form was deleted before, '
                      'its old login is enabled again with its old password.'),
            const SizedBox(height: 4),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(_saving ? 'Saving...' : (_isNew ? 'Create account' : 'Save')),
            ),
            if (!_isNew) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete account'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  minimumSize: const Size.fromHeight(46),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
