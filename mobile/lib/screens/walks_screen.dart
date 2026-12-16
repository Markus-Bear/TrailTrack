import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/walk.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../services/walk_api.dart';
import '../view_models/walks_view_model.dart';
import 'login_screen.dart';
import 'walk_detail_screen.dart';

/// Community walks: the user's own and those coming up, optionally only this
/// week's or only those nearby.
class WalksScreen extends StatelessWidget {
  const WalksScreen({super.key, this.api, this.trailApi, this.location});

  final WalkApi? api;

  /// Loads the trail's page when it is opened from a walk.
  final TrailApi? trailApi;
  final LocationService? location;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => WalksViewModel(
        api: api ?? WalkApi(),
        auth: context.read(),
        location: location ?? const DeviceLocationService(),
      )..load(),
      child: _WalksView(api: api, trailApi: trailApi),
    );
  }
}

class _WalksView extends StatelessWidget {
  const _WalksView({this.api, this.trailApi});

  final WalkApi? api;
  final TrailApi? trailApi;

  /// Opens a walk, then refreshes the list, as the walk may have changed.
  Future<void> _open(BuildContext context, WalkSummary walk) async {
    final model = context.read<WalksViewModel>();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            WalkDetailScreen(walkId: walk.id, api: api, trailApi: trailApi),
      ),
    );
    await model.load();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<WalksViewModel>();
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Community walks')),
      body: RefreshIndicator(
        onRefresh: model.refresh,
        child: ListView(
          // Lets a short list still be pulled down to refresh it.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final filter in WalkFilter.values)
                  ChoiceChip(
                    label: Text(filter.label),
                    // The tick would move the other chips along.
                    showCheckmark: false,
                    selected: model.filter == filter,
                    onSelected: (_) => model.setFilter(filter),
                  ),
              ],
            ),
            if (model.locationMessage != null) Text(model.locationMessage!),
            if (model.filter == WalkFilter.nearMe)
              Text(
                'On trails starting within '
                '${WalksViewModel.nearbyKm.round()} km of you',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            if (model.error != null)
              _Message(model.error!, action: 'Retry', onAction: model.load),
            if (model.loginNeeded)
              _Message(
                'Log in to see the walks you have joined or organised.',
                action: 'Log in',
                onAction: () => LoginScreen.open(context),
              )
            else if (model.loading && model.walks.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (model.walks.isEmpty && model.error == null)
              _Message(switch (model.filter) {
                WalkFilter.upcoming => 'No walks are planned yet.',
                WalkFilter.nearMe => 'No walks are planned near you yet.',
                WalkFilter.thisWeek => 'No walks are planned this week.',
                WalkFilter.mine => 'You have not joined any walks yet.',
              })
            else
              for (final walk in model.walks)
                _WalkCard(walk, now: now, onTap: () => _open(context, walk)),
          ],
        ),
      ),
    );
  }
}

class _WalkCard extends StatelessWidget {
  const _WalkCard(this.walk, {required this.now, required this.onTap});

  final WalkSummary walk;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colours = Theme.of(context).colorScheme;
    final closed = walk.closedReason(now);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(walk.title, style: text.titleMedium),
              Text(walk.trailName, style: text.bodySmall),
              const SizedBox(height: 8),
              Text(walkTime(walk.scheduledAt, now)),
              Text(walk.summary),
              const SizedBox(height: 4),
              if (walk.organisedByMe)
                Text('Organised by you', style: text.bodySmall)
              else if (walk.status != WalkStatus.removed)
                Text(
                  'Organised by ${walk.organiserName}',
                  style: text.bodySmall,
                ),
              if (!walk.isOff && !walk.organisedByMe && walk.myRsvp != null)
                Text('You are ${walk.myRsvp!.label.toLowerCase()}'),
              if (closed != null)
                Text(
                  closed,
                  style: TextStyle(
                    color: walk.isOff ? colours.error : null,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.message, {this.action, this.onAction});

  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}
