import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/condition_report.dart';
import '../models/trail_detail.dart';
import '../services/location_service.dart';
import '../services/report_api.dart';
import '../services/trail_api.dart';
import '../view_models/auth_view_model.dart';
import '../view_models/trail_detail_view_model.dart';
import '../widgets/condition_style.dart';
import '../widgets/confirm.dart';
import '../widgets/icon_circle.dart';
import '../widgets/load_error.dart';
import '../widgets/log_in_sheet.dart';
import '../widgets/trail_mini_map.dart';
import 'report_screen.dart';

/// A trail's detail page: the register's facts, its current conditions and
/// recent reports, the routes it shares path with and the button to report
/// its condition.
class TrailDetailScreen extends StatelessWidget {
  const TrailDetailScreen({
    super.key,
    required this.trailId,
    required this.trailName,
    this.api,
    this.reportApi,
    this.locationService,
  });

  final int trailId;

  /// Shown while the details load.
  final String trailName;
  final TrailApi? api;
  final ReportApi? reportApi;
  final LocationService? locationService;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) =>
          TrailDetailViewModel(api: api ?? TrailApi(), trailId: trailId)
            ..load(),
      child: _TrailDetailView(
        trailId: trailId,
        trailName: trailName,
        api: api,
        reportApi: reportApi,
        locationService: locationService,
      ),
    );
  }
}

class _TrailDetailView extends StatelessWidget {
  const _TrailDetailView({
    required this.trailId,
    required this.trailName,
    this.api,
    this.reportApi,
    this.locationService,
  });

  final int trailId;
  final String trailName;
  final TrailApi? api;
  final ReportApi? reportApi;
  final LocationService? locationService;

  @override
  Widget build(BuildContext context) {
    final model = context.watch<TrailDetailViewModel>();
    final detail = model.detail;
    return Scaffold(
      appBar: AppBar(title: Text(detail?.name ?? trailName)),
      body: switch ((detail, model.error)) {
        (final TrailDetail d, _) when !model.notFound => RefreshIndicator(
          onRefresh: model.load,
          child: _DetailBody(
            detail: d,
            route: model.route,
            error: model.error,
            onRetry: model.load,
            onOpenTrail: (path) => _openTrail(context, path),
            answerTo: model.answerTo,
            onAnswer: model.answering
                ? null
                : (report, stillThere) => _answer(context, report, stillThere),
          ),
        ),
        (_, final String error) => LoadError(
          message: error,
          onRetry: model.notFound ? null : model.load,
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
      bottomNavigationBar: model.notFound
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  onPressed: () => _reportCondition(context),
                  icon: const Icon(Icons.add_comment_outlined),
                  label: const Text('Report condition'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                ),
              ),
            ),
    );
  }

  void _openTrail(BuildContext context, SharedPath path) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrailDetailScreen(
          trailId: path.trailId,
          trailName: path.name,
          api: api,
          reportApi: reportApi,
          locationService: locationService,
        ),
      ),
    );
  }

  Future<void> _answer(
    BuildContext context,
    ConditionReport report,
    bool stillThere,
  ) async {
    final auth = context.read<AuthViewModel>();
    if (!auth.isLoggedIn) {
      final loggedIn = await LogInSheet.show(
        context,
        title: 'Log in to answer',
        message:
            'Each walker has one answer per report, so others can trust what '
            'they see.',
      );
      if (!loggedIn || !context.mounted) return;
    }
    if (!stillThere) {
      final sure = await confirm(
        context,
        title: 'Is it gone?',
        message:
            'Only say so if you were there and the '
            '${report.conditionType == ConditionType.other ? 'problem' : report.conditionType.label.toLowerCase()} '
            'is no longer there.',
        no: 'Go back',
        yes: "It's gone",
      );
      if (!sure || !context.mounted) return;
    }
    final model = context.read<TrailDetailViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final message = await model.answer(
      report,
      stillThere: stillThere,
      send: () => auth.asUser(
        (token) => (reportApi ?? ReportApi()).vote(
          reportId: report.id,
          token: token,
          stillThere: stillThere,
        ),
      ),
    );
    if (message == null) return;
    // A changed answer must not wait behind the message about the first one.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _reportCondition(BuildContext context) async {
    if (!context.read<AuthViewModel>().isLoggedIn) {
      final loggedIn = await LogInSheet.show(
        context,
        title: 'Log in to report conditions',
        message:
            'Reports come from logged-in walkers, so others can trust them. '
            'You can still read every report without an account.',
      );
      if (!loggedIn || !context.mounted) return;
    }
    final model = context.read<TrailDetailViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final report = await Navigator.of(context).push<ConditionReport>(
      MaterialPageRoute(
        builder: (_) => ReportScreen(
          trailId: trailId,
          trailName: model.detail?.name ?? trailName,
          api: reportApi,
          trailApi: api,
          locationService: locationService,
        ),
      ),
    );
    if (report == null) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Thanks, report submitted')),
    );
    if (context.mounted) await model.load();
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.detail,
    required this.route,
    required this.error,
    required this.onRetry,
    required this.onOpenTrail,
    required this.answerTo,
    required this.onAnswer,
  });

  final TrailDetail detail;

  /// The trail's route for the map of report locations, if it loaded.
  final List<List<LatLng>>? route;

  /// Why the trail could not be refreshed, or null.
  final String? error;
  final VoidCallback onRetry;
  final ValueChanged<SharedPath> onOpenTrail;

  /// What the user said about the report with an id, or null for nothing.
  final bool? Function(int reportId) answerTo;

  /// Sends whether a problem is still there, or null while one is being sent.
  final void Function(ConditionReport report, bool stillThere)? onAnswer;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final length = detail.lengthKm;
    // Current reports that say where the problem is, shown as pins.
    final located = [
      for (final report in detail.currentConditions)
        if (report.pin != null) report,
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ...[
          Row(
            children: [
              Expanded(child: Text(error!)),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (detail.currentConditions.firstOrNull case final closure?
            when closure.conditionType == ConditionType.closure) ...[
          _ClosedBanner(
            closure,
            trailId: detail.id,
            reporters: detail.closed ? detail.closureReporters : 1,
            saidOpen: detail.openReporters > 0,
            now: now,
          ),
          const SizedBox(height: 16),
        ],
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Fact(
                label: 'Length',
                value: length == null ? '-' : '${length.toStringAsFixed(1)} km',
                flex: 3,
              ),
              const SizedBox(width: 8),
              _Fact(
                label: 'Difficulty',
                value: detail.difficulty.label,
                flex: 4,
              ),
              const SizedBox(width: 8),
              _Fact(
                label: 'Time',
                value: shortDuration(detail.timeToComplete),
                flex: 4,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Current conditions', style: text.titleSmall),
        const SizedBox(height: 8),
        if (detail.currentConditions.isEmpty)
          _NoConditions(hasReports: detail.recentReports.isNotEmpty)
        else
          _ConditionTiles(detail.currentConditions, now: now),
        if (route != null && located.isNotEmpty) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: 220,
              child: TrailMiniMap(
                route: route!,
                pins: [
                  for (final report in located)
                    MapPin(report.pin!, label: report.summary),
                ],
              ),
            ),
          ),
        ],
        if (detail.recentReports.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Recent reports', style: text.titleSmall),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              child: Column(
                children: [
                  for (final report in detail.recentReports)
                    _ReportRow(
                      report,
                      trailId: detail.id,
                      now: now,
                      question:
                          report.conditionType != ConditionType.clear &&
                              detail.currentConditions.any(
                                (current) => current.id == report.id,
                              )
                          ? _StillThere(
                              answer: answerTo(report.id),
                              onAnswer: onAnswer == null
                                  ? null
                                  : (stillThere) =>
                                        onAnswer!(report, stillThere),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
        ],
        if (detail.sharedPaths.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Shares the path with', style: text.titleSmall),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final path in detail.sharedPaths)
                  ListTile(
                    leading: const Icon(Icons.alt_route),
                    title: Text(path.name),
                    subtitle: Text(
                      '${path.lengthKm.toStringAsFixed(1)} km shared',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => onOpenTrail(path),
                  ),
              ],
            ),
          ),
        ],
        if (detail.description != null) ...[
          const SizedBox(height: 24),
          Text('About', style: text.titleSmall),
          const SizedBox(height: 4),
          Text(
            detail.description!,
            style: text.bodyMedium?.copyWith(fontSize: 15, height: 1.5),
          ),
        ],
        if (detail.website != null) ...[
          const SizedBox(height: 24),
          Text('Website', style: text.titleSmall),
          const SizedBox(height: 4),
          SelectableText(detail.website!, style: text.bodySmall),
        ],
      ],
    );
  }
}

/// Says at the top of the page that a closure has been reported, and whether
/// enough different walkers have reported it for the route to count as
/// closed. A walker's report is not an official closure, so it says who
/// reported it.
class _ClosedBanner extends StatelessWidget {
  const _ClosedBanner(
    this.closure, {
    required this.trailId,
    required this.reporters,
    required this.saidOpen,
    required this.now,
  });

  /// The newest closure at the spot most walkers reported.
  final ConditionReport closure;

  /// The trail whose page this is.
  final int trailId;

  /// How many different walkers reported it closed at one spot: 1 until the
  /// route counts as closed.
  final int reporters;

  /// Whether a walker has said a confirmed closure is open again.
  final bool saidOpen;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colours = ConditionColours.high;
    final elsewhere =
        closure.trailId != null &&
        closure.trailId != trailId &&
        closure.trailName != null;
    final where = elsewhere
        ? 'the path this route shares with ${closure.trailName}'
        : 'this route';
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colours.fill,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colours.edge, width: 2),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConditionCircle(closure),
            const SizedBox(width: 12),
            Expanded(
              child: DefaultTextStyle.merge(
                style: TextStyle(color: colours.onFill, fontSize: 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reporters > 1 ? 'Reported closed' : 'Closure reported',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      [
                        if (reporters > 1) ...[
                          '$reporters walkers have reported $where closed, '
                              'most recently ${timeAgo(closure.lastSeenAt, now)}.',
                          if (saidOpen) 'One walker says it is open again.',
                        ] else ...[
                          'A closure was reported on $where '
                              '${timeAgo(closure.reportedAt, now)}.',
                          'It is not confirmed yet.',
                        ],
                        if (closure.note != null) closure.note!,
                        'Check before you set out.',
                      ].join('\n'),
                    ),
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

/// The current conditions as tiles in two columns. An odd one at the end
/// fills its row.
class _ConditionTiles extends StatelessWidget {
  const _ConditionTiles(this.reports, {required this.now});

  final List<ConditionReport> reports;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: 10,
      children: [
        for (var i = 0; i < reports.length; i += 2)
          if (i + 1 == reports.length)
            ConditionTile(reports[i], now: now, wide: true)
          else
            // Makes the tiles in a row the same height.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  for (final report in reports.sublist(i, i + 2))
                    Expanded(child: ConditionTile(report, now: now)),
                ],
              ),
            ),
      ],
    );
  }
}

/// Shown instead of the conditions when there are none.
class _NoConditions extends StatelessWidget {
  const _NoConditions({required this.hasReports});

  /// Whether there are recent reports, which then no longer apply.
  final bool hasReports;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const IconCircle(Icons.edit_note_rounded, iconSize: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasReports ? 'No current conditions' : 'No recent reports',
                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Walked it lately? Tap Report condition to tell others.',
                    style: text.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the recent reports.
class _ReportRow extends StatelessWidget {
  const _ReportRow(
    this.report, {
    required this.trailId,
    required this.now,
    this.question,
  });

  final ConditionReport report;

  /// The trail whose page this is.
  final int trailId;
  final DateTime now;

  /// Asks whether it is still there, or null for a report that no longer
  /// applies.
  final Widget? question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConditionCircle(report),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.summary,
                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  [
                    if (report.trailId != null &&
                        report.trailId != trailId &&
                        report.trailName != null)
                      'On the shared path with ${report.trailName}',
                    if (report.note != null) report.note!,
                    timeAgo(report.reportedAt, now),
                    if (report.isConfirmed)
                      'Confirmed by ${report.reporters} walkers',
                    if (report.lastConfirmedAt case final time?)
                      'Last seen ${timeAgo(time, now)}',
                    if (report.saidGone > 0) 'One walker says it is gone',
                  ].join('\n'),
                  style: text.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                ?question,
              ],
            ),
          ),
          if (report.pin != null)
            Icon(
              Icons.location_on,
              color: theme.colorScheme.primary,
              semanticLabel: 'Shown on the map',
            ),
        ],
      ),
    );
  }
}

/// Asks whether a reported problem is still there. The user's answer is marked
/// and can be changed.
class _StillThere extends StatelessWidget {
  const _StillThere({required this.answer, required this.onAnswer});

  /// What the user said, or null for nothing yet.
  final bool? answer;

  /// Sends an answer, or null while one is being sent.
  final ValueChanged<bool>? onAnswer;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, {required bool stillThere}) {
      final chosen = answer == stillThere;
      final onPressed = onAnswer == null ? null : () => onAnswer!(stillThere);
      return Semantics(
        selected: chosen,
        child: chosen
            // Does nothing when tapped, but a disabled button is hard to read.
            ? FilledButton.tonalIcon(
                onPressed: () {},
                icon: const Icon(Icons.check),
                label: Text(label),
              )
            : OutlinedButton(onPressed: onPressed, child: Text(label)),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          button('Still there', stillThere: true),
          button("It's gone", stillThere: false),
        ],
      ),
    );
  }
}

/// One of the three facts at the top of the page, such as the length.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, required this.flex});

  final String label;
  final String value;

  /// Its share of the row's width.
  final int flex;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: text.bodySmall),
            const SizedBox(height: 2),
            Text(
              value,
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
