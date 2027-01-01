import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/condition_report.dart';
import '../models/waiting_report.dart';
import '../view_models/waiting_reports.dart';
import 'confirm.dart';

/// The user's reports that have not reached the server, with why any were
/// refused. Shows nothing when there are none.
class WaitingReportsList extends StatelessWidget {
  const WaitingReportsList({super.key});

  @override
  Widget build(BuildContext context) {
    final waiting = context.watch<WaitingReports>();
    final text = Theme.of(context).textTheme;
    final others = waiting.fromOtherAccounts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (waiting.mine.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text('Reports not sent yet', style: text.titleMedium),
          ),
          const SizedBox(height: 4),
          Text(
            'They are saved on this phone and sent when you have a signal and '
            'the app is open.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 8),
          for (final report in waiting.mine) _WaitingCard(report),
          if (waiting.canSend)
            OutlinedButton.icon(
              onPressed: waiting.sending ? null : waiting.send,
              icon: const Icon(Icons.send_outlined),
              label: Text(waiting.sending ? 'Sending...' : 'Send now'),
            ),
          const SizedBox(height: 24),
        ],
        if (others > 0) ...[
          Text(
            '${others == 1 ? '1 report is' : '$others reports are'} waiting on '
            'this phone from another account. Log in to that account to send '
            '${others == 1 ? 'it' : 'them'}.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 24),
        ],
      ],
    );
  }
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard(this.report);

  final WaitingReport report;

  Future<void> _remove(BuildContext context) async {
    final waiting = context.read<WaitingReports>();
    final remove = await confirm(
      context,
      title: 'Remove this report?',
      message: 'The app will not try to send it again.',
      no: 'Keep',
      yes: 'Remove',
    );
    if (remove) await waiting.discard(report);
  }

  @override
  Widget build(BuildContext context) {
    final refusal = report.refusal;
    final colours = Theme.of(context).colorScheme;
    return Card(
      child: ListTile(
        title: Text(report.summary),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(report.trailName),
            Text('Made ${timeAgo(report.madeAt, DateTime.now())}'),
            if (refusal != null)
              Text(
                'Not accepted: $refusal',
                style: TextStyle(color: colours.error),
              ),
          ],
        ),
        trailing: IconButton(
          tooltip: 'Remove report',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _remove(context),
        ),
      ),
    );
  }
}
