import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/special_request.dart';
import '../services/api_service.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import 'badges.dart';
import 'common.dart';
import 'state_views.dart';

/// Student (Not cleared): apply for special consideration with a comment, see
/// the status of the latest application, withdraw it while it is pending.
class SpecialApplicationCard extends StatefulWidget {
  const SpecialApplicationCard({super.key, required this.studentId});

  final String studentId;

  @override
  State<SpecialApplicationCard> createState() => _SpecialApplicationCardState();
}

class _SpecialApplicationCardState extends State<SpecialApplicationCard> {
  Key _key = UniqueKey();

  void _reload() => setState(() => _key = UniqueKey());

  Future<void> _apply() async {
    final comment = await textInputDialog(
      context,
      title: 'Apply for special consideration',
      message: 'Explain your case to the Administrator (for example how much you paid and '
          'when you will pay the rest).',
      label: 'Your comment',
      confirmLabel: 'Send',
      required: true,
      keyboardType: TextInputType.multiline,
    );
    if (comment == null || !mounted) return;
    final ok = await runWithFeedback(
      context,
      () => context.read<ApiService>().applySpecialConsideration(widget.studentId, comment),
      success: 'Application sent to the Administrator',
    );
    if (ok) _reload();
  }

  Future<void> _withdraw(SpecialRequest r) async {
    final ok = await confirmDialog(
      context,
      title: 'Withdraw your application?',
      message: 'You can apply again later.',
      confirmLabel: 'Withdraw',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final done = await runWithFeedback(
      context,
      () => context.read<ApiService>().withdrawSpecialRequest(r.id),
      success: 'Application withdrawn',
    );
    if (done) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiService>();
    return FutureView<List<SpecialRequest>>(
      key: _key,
      load: () => api.fetchSpecialRequests(studentId: widget.studentId),
      builder: (context, list, reload) {
        final latest = list.firstOrNull;
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Special consideration',
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
              const SizedBox(height: 6),
              if (latest != null) ...[
                Row(
                  children: [
                    const Expanded(child: Text('Your application')),
                    StatusPill(latest.status.label, color: specialColor(latest.status)),
                  ],
                ),
                const SizedBox(height: 4),
                Text('"${latest.comment}"  |  ${Formatters.date(latest.createdAt)}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
                if (latest.adminComment != null)
                  Text('Administrator: ${latest.adminComment}',
                      style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 8),
              ] else
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('If you cannot pay all dues now, you can ask the Administrator '
                      'for special consideration.',
                      style: TextStyle(fontSize: 13)),
                ),
              if (latest != null && latest.isPending)
                OutlinedButton(
                  onPressed: () => _withdraw(latest),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                  child: const Text('Withdraw application'),
                )
              else
                FilledButton.icon(
                  onPressed: _apply,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(latest == null ? 'Apply for special consideration' : 'Apply again'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                ),
            ],
          ),
        );
      },
    );
  }
}
