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
  });

  final TrailDetail detail;

  /// The trail's route for the map of report locations, if it loaded.
  final List<List<LatLng>>? route;

  /// Why the trail could not be refreshed, or null.
  final String? error;
  final VoidCallback onRetry;
  final ValueChanged<SharedPath> onOpenTrail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final length = detail.lengthKm;
    // Current reports that say where the problem is, shown as pins.
    final located = [
      for (final report in detail.currentConditions)
        if (report.location != null) report,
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
        Row(
          children: [
            _Fact(
              label: 'Length',
              value: length == null ? '-' : '${length.toStringAsFixed(1)} km',
            ),
            const SizedBox(width: 8),
            _Fact(label: 'Difficulty', value: detail.difficulty.label),
            const SizedBox(width: 8),
            _Fact(label: 'Time', value: detail.timeToComplete ?? '-'),
          ],
        ),
        const SizedBox(height: 20),
        Text('Current conditions', style: text.titleSmall),
        const SizedBox(height: 8),
        if (detail.currentConditions.isEmpty)
          Text('No recent reports', style: text.bodyMedium)
        else
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final report in detail.currentConditions)
                Chip(
                  label: Text(
                    '${report.summary} | ${timeAgo(report.reportedAt, now)}',
                  ),
                ),
            ],
          ),
        if (route != null && located.isNotEmpty) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 220,
              child: TrailMiniMap(
                route: route!,
                pins: [
                  for (final report in located)
                    MapPin(report.location!, label: report.summary),
                ],
              ),
            ),
          ),
        ],
        if (detail.recentReports.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Recent reports', style: text.titleSmall),
          for (final report in detail.recentReports)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: report.location == null
                  ? null
                  : const Icon(Icons.location_on),
              title: Text(report.summary),
              subtitle: Text(
                [
                  if (report.trailId != null &&
                      report.trailId != detail.id &&
                      report.trailName != null)
                    'On the shared path with ${report.trailName}',
                  if (report.note != null) report.note!,
                  timeAgo(report.reportedAt, now),
                ].join('\n'),
              ),
            ),
        ],
        if (detail.sharedPaths.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Shares the path with', style: text.titleSmall),
          for (final path in detail.sharedPaths)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.alt_route),
              title: Text(path.name),
              subtitle: Text('${path.lengthKm.toStringAsFixed(1)} km shared'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onOpenTrail(path),
            ),
        ],
        if (detail.description != null) ...[
          const SizedBox(height: 20),
          Text('About', style: text.titleSmall),
          const SizedBox(height: 4),
          Text(detail.description!, style: text.bodyMedium),
        ],
        if (detail.website != null) ...[
          const SizedBox(height: 20),
          Text('Website', style: text.titleSmall),
          const SizedBox(height: 4),
          SelectableText(detail.website!, style: text.bodySmall),
        ],
      ],
    );
  }
}

/// One of the three facts at the top of the page, such as the length.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Card.outlined(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            children: [
              Text(label, style: text.labelSmall),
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
      ),
    );
  }
}
