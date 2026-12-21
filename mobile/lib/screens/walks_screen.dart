import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/walk.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../services/walk_api.dart';
import '../view_models/auth_view_model.dart';
import '../view_models/walks_view_model.dart';
import '../widgets/log_in_sheet.dart';
import '../widgets/message_card.dart';
import 'create_walk_screen.dart';
import 'login_screen.dart';
import 'walk_detail_screen.dart';

/// Community walks: the user's own and those coming up, optionally only this
/// week's or only those nearby.
class WalksScreen extends StatelessWidget {
  const WalksScreen({super.key, this.api, this.trailApi, this.location});

  final WalkApi? api;

  /// Loads the trail's page when it is opened from a walk and finds trails to
  /// walk on.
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
      child: _WalksView(api: api, trailApi: trailApi, location: location),
    );
  }
}

class _WalksView extends StatelessWidget {
  const _WalksView({this.api, this.trailApi, this.location});

  final WalkApi? api;
  final TrailApi? trailApi;
  final LocationService? location;

  /// Opens a walk, then refreshes the list, as the walk may have changed.
  Future<void> _open(BuildContext context, int walkId) async {
    final model = context.read<WalksViewModel>();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            WalkDetailScreen(walkId: walkId, api: api, trailApi: trailApi),
      ),
    );
    await model.load();
  }

  /// Opens the form for a new walk, after logging in if the user is a guest,
  /// then the walk's page once it is created.
  Future<void> _create(BuildContext context) async {
    if (!context.read<AuthViewModel>().isLoggedIn) {
      final loggedIn = await LogInSheet.show(
        context,
        title: 'Log in to organise a walk',
        message:
            'People need to know who is organising a walk. You can still '
            'browse every walk without an account.',
      );
      if (!loggedIn || !context.mounted) return;
    }
    final walk = await Navigator.of(context).push<WalkDetail>(
      MaterialPageRoute(
        builder: (_) =>
            CreateWalkScreen(api: api, trailApi: trailApi, location: location),
      ),
    );
    if (!context.mounted) return;
    if (walk != null) {
      await _open(context, walk.id);
    } else {
      // The walk may exist even so, if the server's answer was lost.
      await context.read<WalksViewModel>().load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<WalksViewModel>();
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Community walks')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton.icon(
            onPressed: () => _create(context),
            icon: const Icon(Icons.add),
            label: const Text('Create walk'),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: model.refresh,
        child: ListView(
          // Lets a short list still be pulled down to refresh it.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final filter in WalkFilter.values)
                  ChoiceChip(
                    label: Text(filter.label),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                    // The tick would move the other chips along.
                    showCheckmark: false,
                    selected: model.filter == filter,
                    onSelected: (_) => model.setFilter(filter),
                  ),
              ],
            ),
            const SizedBox(height: 4),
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
              MessageCard(
                icon: Icons.person_rounded,
                title: 'Log in to see the walks you have joined or organised.',
                action: 'Log in',
                onAction: () => LoginScreen.open(context),
              )
            else if (model.loading && model.walks.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (model.walks.isEmpty && model.error == null)
              MessageCard(
                icon: Icons.hiking_rounded,
                iconSize: 56,
                title: switch (model.filter) {
                  WalkFilter.upcoming => 'No walks are planned yet.',
                  WalkFilter.nearMe => 'No walks are planned near you yet.',
                  WalkFilter.thisWeek => 'No walks are planned this week.',
                  WalkFilter.mine => 'You have not joined any walks yet.',
                },
                advice: switch (model.filter) {
                  WalkFilter.upcoming => 'Tap Create walk to start one.',
                  WalkFilter.nearMe =>
                    'Look under Upcoming for walks further away.',
                  WalkFilter.thisWeek => 'Look under Upcoming for later walks.',
                  WalkFilter.mine =>
                    'Walks you join or organise are listed here.',
                },
              )
            else
              for (final walk in model.walks)
                _WalkCard(walk, now: now, onTap: () => _open(context, walk.id)),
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
    final isFull = walk.placesLeft == 0;
    final places = isFull ? 'Full' : walk.places;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(walk.title, style: text.titleMedium),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Pill(
                    walkTime(walk.scheduledAt, now),
                    icon: Icons.event_rounded,
                    colour: colours.primaryContainer,
                    onColour: colours.onPrimaryContainer,
                  ),
                  if (closed == null && places != null)
                    _Pill(
                      places,
                      colour: isFull
                          ? colours.surfaceContainerHighest
                          : colours.primary,
                      onColour: isFull ? colours.onSurface : colours.onPrimary,
                    ),
                ],
              ),
              _Line(Icons.signpost_rounded, walk.trailName),
              _Line(
                Icons.groups_rounded,
                [
                  '${walk.going} going',
                  if (walk.organisedByMe)
                    'organised by you'
                  else if (walk.status != WalkStatus.removed)
                    'organised by ${walk.organiserName}',
                ].join(', '),
              ),
              if (walk.distanceKm != null)
                _Line(
                  Icons.near_me,
                  '${walk.distanceKm!.toStringAsFixed(1)} km away',
                ),
              if (!walk.isOff && !walk.organisedByMe && walk.myRsvp != null)
                _Line(
                  walk.myRsvp == RsvpStatus.going
                      ? Icons.check_circle
                      : Icons.star_outline,
                  'You are ${walk.myRsvp!.label.toLowerCase()}',
                ),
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

/// A few words on a rounded background, optionally after an icon.
class _Pill extends StatelessWidget {
  const _Pill(
    this.label, {
    required this.colour,
    required this.onColour,
    this.icon,
  });

  final String label;
  final Color colour;
  final Color onColour;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: colour,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (icon != null) Icon(icon, size: 20, color: onColour),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: onColour,
                fontSize: 15,
                height: 20 / 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One line of a walk's card, after an icon.
class _Line extends StatelessWidget {
  const _Line(this.icon, this.words);

  final IconData icon;
  final String words;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 10,
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        Expanded(child: Text(words)),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.message, {required this.action, required this.onAction});

  final String message;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          TextButton(onPressed: onAction, child: Text(action)),
        ],
      ),
    );
  }
}
