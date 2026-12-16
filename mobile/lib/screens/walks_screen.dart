import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/walk.dart';
import '../services/location_service.dart';
import '../services/walk_api.dart';
import '../view_models/walks_view_model.dart';
import 'login_screen.dart';

/// Community walks: the user's own and those coming up, optionally only this
/// week's or only those nearby.
class WalksScreen extends StatelessWidget {
  const WalksScreen({super.key, this.api, this.location});

  final WalkApi? api;
  final LocationService? location;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => WalksViewModel(
        api: api ?? WalkApi(),
        auth: context.read(),
        location: location ?? const DeviceLocationService(),
      )..load(),
      child: const _WalksView(),
    );
  }
}

class _WalksView extends StatelessWidget {
  const _WalksView();

  @override
  Widget build(BuildContext context) {
    final model = context.watch<WalksViewModel>();
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Community walks')),
      body: RefreshIndicator(
        onRefresh: model.load,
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
              for (final walk in model.walks) _WalkCard(walk, now: now),
          ],
        ),
      ),
    );
  }
}

class _WalkCard extends StatelessWidget {
  const _WalkCard(this.walk, {required this.now});

  final WalkSummary walk;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colours = Theme.of(context).colorScheme;
    final note = switch (walk.status) {
      WalkStatus.cancelled => 'Cancelled by the organiser',
      WalkStatus.removed => 'Removed by an administrator',
      _ when !walk.scheduledAt.isAfter(now) => 'Already started',
      _ => null,
    };
    final off =
        walk.status == WalkStatus.cancelled ||
        walk.status == WalkStatus.removed;
    return Card(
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
            Text(
              walk.organisedByMe
                  ? 'Organised by you'
                  : 'Organised by ${walk.organiserName}',
              style: text.bodySmall,
            ),
            if (!off && !walk.organisedByMe && walk.myRsvp != null)
              Text('You are ${walk.myRsvp!.label.toLowerCase()}'),
            if (note != null)
              Text(
                note,
                style: TextStyle(
                  color: off ? colours.error : null,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ],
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
