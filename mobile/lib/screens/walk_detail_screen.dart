import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/walk.dart';
import '../services/trail_api.dart';
import '../services/walk_api.dart';
import '../view_models/auth_view_model.dart';
import '../view_models/walk_detail_view_model.dart';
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
            padding: const EdgeInsets.all(16),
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
      const SizedBox(height: 8),
      _Fact(
        label: 'Trail',
        value: walk.trailName,
        action: 'View trail',
        onAction: () => _openTrail(context, walk),
      ),
      _Fact(label: 'When (Irish time)', value: walkTime(walk.scheduledAt, now)),
      if (walk.status != WalkStatus.removed)
        model.seenAsGuest
            ? _Fact(
                label: 'Meeting point',
                value: 'Shown when you are logged in',
                action: isGuest ? 'Log in' : null,
                onAction: () => LoginScreen.open(context),
              )
            : _Fact(
                label: 'Meeting point',
                value: walk.meetingPoint ?? 'Not given',
              ),
      if (walk.organisedByMe || walk.status != WalkStatus.removed)
        _Fact(
          label: 'Organiser',
          value: walk.organisedByMe ? 'You' : walk.organiserName,
        ),
      if (walk.description != null) ...[
        const SizedBox(height: 8),
        Text(walk.description!),
      ],
      const SizedBox(height: 16),
      Text(walk.summary, style: text.titleSmall),
      if (closed == null) ...[
        const SizedBox(height: 12),
        if (walk.organisedByMe)
          OutlinedButton(
            onPressed: model.busy ? null : () => _cancel(context),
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
      const SizedBox(height: 20),
      if (walk.showsAttendees) ...[
        Text(
          closed == null ? 'Who is coming' : 'Who answered',
          style: text.titleSmall,
        ),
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
      for (final person in people)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_outline),
          title: Text(person.name),
          trailing: Text(
            person.organiser ? 'Organiser' : person.status?.label ?? '',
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
      await _confirm(
        context,
        title: 'Give up your place?',
        message:
            'Places on this walk are limited, so you may not get yours back.',
        no: 'Keep my place',
        yes: 'Give it up',
      );

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String no,
    required String yes,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text(no),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cancel(BuildContext context) async {
    final sure = await _confirm(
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

/// One line of facts about the walk, optionally with a button beside it.
class _Fact extends StatelessWidget {
  const _Fact({
    required this.label,
    required this.value,
    this.action,
    this.onAction,
  });

  final String label;
  final String value;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, style: Theme.of(context).textTheme.bodySmall),
      subtitle: Text(value, style: Theme.of(context).textTheme.bodyLarge),
      trailing: action == null
          ? null
          : TextButton(onPressed: onAction, child: Text(action!)),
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
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOff ? colours.errorContainer : colours.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: isOff ? colours.onErrorContainer : colours.onSurface,
          fontWeight: FontWeight.bold,
        ),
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
