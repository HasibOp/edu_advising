import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/special_request.dart';
import '../../providers/admin_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/badges.dart';
import '../../widgets/common.dart';
import '../../widgets/edu_app_bar.dart';
import '../../widgets/state_views.dart';

/// Administrator: applications for special consideration (approve or reject).
class SpecialRequestsScreen extends StatelessWidget {
  const SpecialRequestsScreen({super.key});

  Future<void> _decide(BuildContext context, SpecialRequest r, bool approve) async {
    final String? comment;
    if (approve) {
      final ok = await confirmDialog(
        context,
        title: 'Approve special consideration?',
        message: '${r.studentName} (${r.studentId}) becomes "Special consideration" and can '
            'take part in advising. The student is told.',
        confirmLabel: 'Approve',
      );
      if (!ok) return;
      comment = '';
    } else {
      comment = await textInputDialog(
        context,
        title: 'Reject application?',
        label: 'Reason for the student (optional)',
        confirmLabel: 'Reject',
        keyboardType: TextInputType.multiline,
        destructive: true,
      );
      if (comment == null) return;
    }
    if (!context.mounted) return;
    await runWithFeedback(
      context,
      () => context.read<AdminProvider>().decideSpecial(r.id, approve, comment!),
      success: approve ? '${r.studentId}: special consideration approved' : '${r.studentId}: rejected',
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final list = admin.specialRequests;
    return Scaffold(
      appBar: const EduAppBar(title: 'Special consideration', subtitle: 'Applications from students'),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: admin.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            if (list.isEmpty)
              const EmptyState(
                  icon: Icons.inbox_outlined, title: 'No applications yet'),
            for (final r in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('${r.studentName} (${r.studentId})',
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          StatusPill(r.status.label, color: specialColor(r.status)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(r.comment),
                      const SizedBox(height: 4),
                      Text(
                        'Applied ${Formatters.dateTime(r.createdAt)}'
                        '${r.decidedBy == null ? '' : '  |  ${r.status.label} by ${r.decidedBy}'}'
                        '${r.adminComment == null ? '' : '\n"${r.adminComment}"'}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                      if (r.isPending) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () => _decide(context, r, false),
                              style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                              child: const Text('Reject'),
                            ),
                            FilledButton(
                              onPressed: () => _decide(context, r, true),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                              child: const Text('Approve'),
                            ),
                          ],
                        ),
                      ],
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
