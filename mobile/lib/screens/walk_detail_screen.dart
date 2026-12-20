import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/walk.dart';
import '../services/trail_api.dart';
import '../services/walk_api.dart';
import '../view_models/auth_view_model.dart';
import '../view_models/walk_detail_view_model.dart';
import '../widgets/condition_style.dart';
import '../widgets/confirm.dart';
import '../widgets/icon_circle.dart';
import '../widgets/load_error.dart';
import '../widgets/log_in_sheet.dart';
import 'login_screen.dart';
import 'trail_detail_screen.dart';

/// One community walk: when and where it is, how many people are coming and
/// the buttons to answer it or, for its organiser, to cancel it.
class WalkDetailScreen extends StatelessWidget {
  const WalkDetailScreen({
    super.key,
    required this.walkId,
    this.api,
    this.trailApi,
  });

  final int walkId;
  final WalkApi? api;

  /// Loads the trail's page when it is opened from here.
  final TrailApi? trailApi;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => WalkDetailViewModel(
        api: api ?? WalkApi(),
        auth: context.read(),
        walkId: walkId,
      )..load(),
      child: _WalkDetailView(trailApi: trailApi),
    );
  }
}

class _WalkDetailView extends StatelessWidget {
  const _WalkDetailView({this.trailApi});

  final TrailApi? trailApi;

  @override
  Widget build(BuildContext context) {
    final model = context.watch<WalkDetailViewModel>();
    return Scaffold(
      appBar: AppBar(title: const Text('Walk')),
      body: switch ((model.walk, model.error)) {
        (final WalkDetail walk, _) when !model.notFound => RefreshIndicator(
          onRefresh: model.load,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              // Keeps the end of the list above the phone's navigation buttons.
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            children: _content(context, model, walk),
          ),
        ),
        (_, final String error) => LoadError(
          message: error,
          onRetry: model.notFound ? null : model.load,
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  List<Widget> _content(
    BuildContext context,
    WalkDetailViewModel model,
    WalkDetail walk,
  ) {
    final text = Theme.of(context).textTheme;
    final colours = Theme.of(context).colorScheme;
    final isGuest = !context.watch<AuthViewModel>().isLoggedIn;
    final now = DateTime.now();
    final closed = walk.closedReason(now);
    return [
      if (model.error != null)
        Row(
          children: [
            Expanded(child: Text(model.error!)),
            TextButton(onPressed: model.load, child: const Text('Retry')),
          ],
        ),
      if (closed != null) ...[
        _Banner(closed, isOff: walk.isOff),
        const SizedBox(height: 12),
      ],
      Text(walk.title, style: text.titleLarge),
      const SizedBox(height: 14),
      _Tiles(walk, now: now, isClosed: closed != null),
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          child: Column(
            children: [
              _Fact(
                icon: Icons.signpost_rounded,
                label: 'Trail',
                value: walk.trailName,
                action: 'View trail',
                onAction: () => _openTrail(context, walk),
              ),
              if (walk.status != WalkStatus.removed)
                model.seenAsGuest
                    ? _Fact(
                        icon: Icons.place_rounded,
                        label: 'Meeting point',
                        value: 'Shown when you are logged in',
                        action: isGuest ? 'Log in' : null,
                        onAction: () => LoginScreen.open(context),
                      )
                    : _Fact(
                        icon: Icons.place_rounded,
                        label: 'Meeting point',
                        value: walk.meetingPoint ?? 'Not given',
                      ),
              if (walk.organisedByMe || walk.status != WalkStatus.removed)
                _Fact(
                  icon: Icons.person_rounded,
                  label: 'Organiser',
                  value: walk.organisedByMe ? 'You' : walk.organiserName,
                ),
            ],
          ),
        ),
      ),
      if (walk.description != null) ...[
        const SizedBox(height: 16),
        Text(
          walk.description!,
          style: text.bodyLarge?.copyWith(height: 1.5, letterSpacing: 0),
        ),
      ],
      if (closed == null) ...[
        const SizedBox(height: 16),
        if (walk.organisedByMe)
          OutlinedButton(
            onPressed: model.busy ? null : () => _cancel(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: colours.error,
              side: BorderSide(color: colours.error, width: 1.5),
            ),
            child: const Text('Cancel walk'),
          )
        else
          _AnswerButtons(
            walk: walk,
            busy: model.busy,
            onAnswer: (answer) => _answer(context, answer),
            onLeave: () => _leave(context),
          ),
      ],
      const SizedBox(height: 24),
      if (walk.showsAttendees) ...[
        Text(
          closed == null ? 'Who is coming' : 'Who answered',
          style: text.titleSmall,
        ),
        const SizedBox(height: 8),
        ..._attendees(model.attendees, failed: model.attendeesFailed),
      ] else if (walk.status != WalkStatus.removed)
        Text(
          'The organiser and people who are going can see the names of '
          'everyone who is going or interested.',
          style: text.bodySmall,
        ),
    ];
  }

  static List<Widget> _attendees(
    List<Attendee>? people, {
    required bool failed,
  }) => [
    if (failed)
      const Text('The list could not be loaded. Pull down to try again.')
    else if (people == null)
      const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      )
    else
      Card(
        margin: EdgeInsets.zero,
        child: Column(
          children: [
            for (final (i, person) in people.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                minTileHeight: 52,
                leading: const IconCircle(
                  Icons.person_rounded,
                  size: 36,
                  iconSize: 20,
                ),
                title: Text(person.name),
                trailing: Text(
                  person.organiser ? 'Organiser' : person.status?.label ?? '',
                ),
              ),
            ],
          ],
        ),
      ),
  ];

  void _openTrail(BuildContext context, WalkDetail walk) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrailDetailScreen(
          trailId: walk.trailId,
          trailName: walk.trailName,
          api: trailApi,
        ),
      ),
    );
  }

  /// Sends the answer, after logging in if the user is a guest.
  Future<void> _answer(BuildContext context, RsvpStatus answer) async {
    final model = context.read<WalkDetailViewModel>();
    if (!context.read<AuthViewModel>().isLoggedIn) {
      final loggedIn = await LogInSheet.show(
        context,
        title: 'Log in to join walks',
        message:
            'The organiser needs to know who is coming. You can still browse '
            'every walk without an account.',
      );
      if (!loggedIn) return;
      // They may have answered before, or be the organiser.
      await model.load();
      if (!context.mounted || model.seenAsGuest) return;
    }
    final walk = model.walk;
    if (walk == null || walk.organisedByMe || walk.myRsvp == answer) return;
    if (answer != RsvpStatus.going && !await _givesUpPlace(context, walk)) {
      return;
    }
    if (!context.mounted) return;
    await _send(context, () => model.respond(answer));
  }

  Future<void> _leave(BuildContext context) async {
    final model = context.read<WalkDetailViewModel>();
    final walk = model.walk;
    if (walk == null || !await _givesUpPlace(context, walk)) return;
    if (!context.mounted) return;
    await _send(context, model.leave);
  }

  /// Asks before the user gives up a place they may not get back.
  ///
  /// @return whether to go ahead, which is always so if they hold none
  static Future<bool> _givesUpPlace(
    BuildContext context,
    WalkDetail walk,
  ) async =>
      !walk.holdsLimitedPlace ||
      await confirm(
        context,
        title: 'Give up your place?',
        message:
            'Places on this walk are limited, so you may not get yours back.',
        no: 'Keep my place',
        yes: 'Give it up',
      );

  Future<void> _cancel(BuildContext context) async {
    final sure = await confirm(
      context,
      title: 'Cancel this walk?',
      message:
          'Everyone who answered will see that it is cancelled. This cannot '
          'be undone.',
      no: 'Keep it',
      yes: 'Cancel walk',
    );
    if (!sure || !context.mounted) return;
    await _send(context, context.read<WalkDetailViewModel>().cancel);
  }

  /// Runs a change and says why if it was not accepted.
  Future<void> _send(
    BuildContext context,
    Future<String?> Function() change,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final problem = await change();
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
    }
  }
}

/// When the walk is and how many people are coming, side by side.
class _Tiles extends StatelessWidget {
  const _Tiles(this.walk, {required this.now, required this.isClosed});

  final WalkDetail walk;
  final DateTime now;

  /// Whether the walk can no longer be joined, so its places do not matter.
  final bool isClosed;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final places = isClosed
        ? null
        : walk.isFull
        ? 'Full'
        : walk.places;
    // Makes both tiles the same height.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          _Tile(
            icon: Icons.event_rounded,
            label: 'When (Irish time)',
            value: walkTime(walk.scheduledAt, now),
            colour: colours.primary,
            onColour: colours.onPrimary,
          ),
          _Tile(
            icon: Icons.groups_rounded,
            label: places == null ? 'People' : walk.people,
            value: places ?? walk.people,
            colour: colours.primaryContainer,
            onColour: colours.onPrimaryContainer,
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    required this.colour,
    required this.onColour,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color colour;
  final Color onColour;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colour,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 28, color: onColour),
            const SizedBox(height: 8),
            Text(label, style: TextStyle(color: onColour, fontSize: 14)),
            Text(
              value,
              style: TextStyle(
                color: onColour,
                fontSize: 20,
                height: 1.25,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One fact about the walk after an icon, optionally with a button beside it.
class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.label,
    required this.value,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final button = action == null
        ? null
        : TextButton(onPressed: onAction, child: Text(action!));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stack =
              constraints.maxWidth <
              MediaQuery.textScalerOf(context).scale(16) * 16;
          return Row(
            children: [
              IconCircle(icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text.bodyMedium),
                    Text(
                      value,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (stack && button != null) button,
                  ],
                ),
              ),
              if (!stack && button != null) button,
            ],
          );
        },
      ),
    );
  }
}

/// Says that the walk can no longer be joined.
class _Banner extends StatelessWidget {
  const _Banner(this.message, {required this.isOff});

  final String message;

  /// Whether the walk is not happening, rather than under way or over.
  final bool isOff;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final onColour = isOff ? colours.onErrorContainer : colours.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: isOff ? colours.errorContainer : colours.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        border: isOff
            ? Border.all(color: ConditionColours.high.edge, width: 2)
            : null,
      ),
      child: Row(
        spacing: 12,
        children: [
          Icon(isOff ? Icons.event_busy : Icons.schedule, color: onColour),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: onColour,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Going and Interested buttons, with a way to take the answer back.
class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({
    required this.walk,
    required this.busy,
    required this.onAnswer,
    required this.onLeave,
  });

  final WalkDetail walk;
  final bool busy;
  final ValueChanged<RsvpStatus> onAnswer;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final answer = walk.myRsvp;
    final canGo = !walk.isFull || answer == RsvpStatus.going;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<RsvpStatus>(
          segments: [
            for (final status in RsvpStatus.values)
              ButtonSegment(
                value: status,
                label: Text(status.label),
                enabled: status != RsvpStatus.going || canGo,
              ),
          ],
          selected: {?answer},
          emptySelectionAllowed: true,
          // Tapping the chosen answer again changes nothing, so that a walk is
          // only left with the button for it.
          onSelectionChanged: busy
              ? null
              : (chosen) {
                  if (chosen.isNotEmpty) onAnswer(chosen.single);
                },
        ),
        if (answer != null)
          TextButton(
            onPressed: busy ? null : onLeave,
            child: Text(
              answer == RsvpStatus.going
                  ? 'Leave walk'
                  : 'No longer interested',
            ),
          ),
      ],
    );
  }
}
