import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/irish_time.dart';
import '../models/new_walk.dart';
import '../models/trail_search_result.dart';
import '../models/walk.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../services/walk_api.dart';
import '../view_models/create_walk_view_model.dart';
import '../widgets/auth_form.dart';
import '../widgets/confirm.dart';
import '../widgets/time_sheet.dart';
import 'login_screen.dart';
import 'search_screen.dart';

/// The form to organise a walk. Closes with the stored walk once it is
/// created.
class CreateWalkScreen extends StatelessWidget {
  const CreateWalkScreen({super.key, this.api, this.trailApi, this.location});

  final WalkApi? api;

  /// Finds trails to choose from.
  final TrailApi? trailApi;
  final LocationService? location;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) =>
          CreateWalkViewModel(api: api ?? WalkApi(), auth: context.read()),
      child: _CreateWalkForm(trailApi: trailApi, location: location),
    );
  }
}

class _CreateWalkForm extends StatefulWidget {
  const _CreateWalkForm({this.trailApi, this.location});

  final TrailApi? trailApi;
  final LocationService? location;

  @override
  State<_CreateWalkForm> createState() => _CreateWalkFormState();
}

class _CreateWalkFormState extends State<_CreateWalkForm> {
  final _formKey = GlobalKey<FormState>();
  final _trailName = TextEditingController();
  final _title = TextEditingController();
  final _dateText = TextEditingController();
  final _timeText = TextEditingController();
  final _meetingPoint = TextEditingController();
  final _description = TextEditingController();
  final _limit = TextEditingController();

  TrailSearchResult? _trail;

  /// The chosen day and time of day, as on a clock in Ireland.
  DateTime? _date;
  TimeOfDay? _time;

  late final _fields = [
    _trailName,
    _title,
    _dateText,
    _timeText,
    _meetingPoint,
    _description,
    _limit,
  ];

  @override
  void dispose() {
    for (final controller in _fields) {
      controller.dispose();
    }
    super.dispose();
  }

  /// When the walk starts, or null if the date or time is not chosen yet.
  DateTime? get _scheduledAt {
    final (date, time) = (_date, _time);
    if (date == null || time == null) return null;
    return fromIrishClock(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  Future<void> _pickTrail() async {
    final trail = await SearchScreen.pick(
      context,
      api: widget.trailApi,
      location: widget.location,
    );
    if (trail == null || !mounted) return;
    _trail = trail;
    _trailName.text = trail.name;
  }

  Future<void> _pickDate() async {
    final now = irishClock(DateTime.now());
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      // The backend takes walks up to a year from this moment, so the same
      // day next year could be too late.
      lastDate: DateTime(today.year + 1, today.month, today.day - 1),
      // Calendar only: picking a day needs no typing.
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (date == null || !mounted) return;
    _date = date;
    _dateText.text = dateText(date, today);
  }

  Future<void> _pickTime() async {
    final time = await TimeSheet.show(
      context,
      title: 'Start time (Irish time)',
      selected: _time,
    );
    if (time == null || !mounted) return;
    _time = time;
    _timeText.text = clockText(DateTime(0, 1, 1, time.hour, time.minute));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final walk = NewWalk(
      trailId: _trail!.id,
      title: _title.text,
      description: _description.text,
      scheduledAt: _scheduledAt!,
      meetingPoint: _meetingPoint.text,
      maxAttendees: int.tryParse(_limit.text),
    );
    final messenger = ScaffoldMessenger.of(context);
    final created = await context.read<CreateWalkViewModel>().create(walk);
    if (created == null || !mounted) return;
    // A removed walk's page says what happened to it.
    if (created.status != WalkStatus.removed) {
      messenger.showSnackBar(
        walk.matches(created)
            ? const SnackBar(content: Text('Walk created'))
            : const SnackBar(
                content: Text(
                  'This walk was created before your last changes, so they are '
                  'not in it. To change it, cancel it and create a new one.',
                ),
                duration: Duration(seconds: 10),
                showCloseIcon: true,
              ),
      );
    }
    Navigator.of(context).pop(created);
  }

  /// Keeps what was filled in, unless somebody else logs in.
  Future<void> _logIn() async {
    final model = context.read<CreateWalkViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    if (!await LoginScreen.open(context) || !mounted) return;
    if (model.belongsToUser) {
      model.clearErrors();
      return;
    }
    messenger.showSnackBar(
      const SnackBar(
        content: Text('You logged in to another account, so the form closed.'),
      ),
    );
    Navigator.of(context).pop();
  }

  /// Closes the form when the user goes back, asking first if they would lose
  /// something. Not while the walk is being sent, as that would hide whether
  /// it was created.
  Future<void> _leave() async {
    final model = context.read<CreateWalkViewModel>();
    if (model.busy) return;
    final leaving = model.mayExist
        ? await confirm(
            context,
            title: 'This walk may exist already',
            message:
                'The server did not answer, so the walk may have been created. '
                'If you leave, look under "Mine" on the Walks tab before you '
                'create it again.',
            no: 'Stay',
            yes: 'Leave',
          )
        : _fields.every((field) => field.text.isEmpty) ||
              await confirm(
                context,
                title: 'Discard this walk?',
                message: 'What you filled in will be lost.',
                no: 'Keep editing',
                yes: 'Discard',
              );
    if (leaving && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<CreateWalkViewModel>();
    final errors = model.fieldErrors;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Create walk')),
        // Not a lazy list, whose fields would not be checked while out of view.
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            onChanged: model.clearErrors,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                _PickerField(
                  controller: _trailName,
                  label: 'Trail',
                  icon: Icons.chevron_right,
                  onTap: model.busy ? null : _pickTrail,
                  missing: 'Choose a trail',
                  serverError: errors['trailId'],
                ),
                TextFormField(
                  enabled: !model.busy,
                  controller: _title,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'e.g. Sunday morning waterfall walk',
                  ),
                  forceErrorText: errors['title'],
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Title is required' : null,
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _PickerField(
                        controller: _dateText,
                        label: 'Date',
                        icon: Icons.calendar_today,
                        onTap: model.busy ? null : _pickDate,
                        missing: 'Choose a date',
                        serverError: errors['scheduledAt'],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _PickerField(
                        controller: _timeText,
                        label: 'Irish time',
                        icon: Icons.schedule,
                        onTap: model.busy ? null : _pickTime,
                        missing: 'Choose a time',
                        problem: () =>
                            _scheduledAt?.isAfter(DateTime.now()) == false
                            ? 'This time has passed'
                            : null,
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  enabled: !model.busy,
                  controller: _meetingPoint,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Meeting point',
                    hintText: 'e.g. Glenbarrow car park',
                    helperText: 'Shown to anyone with an account',
                    helperMaxLines: 2,
                  ),
                  forceErrorText: errors['meetingPoint'],
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Meeting point is required'
                      : null,
                ),
                TextFormField(
                  enabled: !model.busy,
                  controller: _description,
                  maxLength: 1000,
                  minLines: 3,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    helperText:
                        'Anyone can read this, even without an account. Say '
                        'where to meet in Meeting point instead.',
                    helperMaxLines: 3,
                  ),
                  forceErrorText: errors['description'],
                ),
                TextFormField(
                  enabled: !model.busy,
                  controller: _limit,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Maximum number of people (optional)',
                    helperText: 'Including you. Leave empty for no limit.',
                    helperMaxLines: 2,
                  ),
                  forceErrorText: errors['maxAttendees'],
                  validator: (value) => (int.tryParse(value ?? '') ?? 2) < 2
                      ? 'A walk needs room for at least 2 people'
                      : null,
                ),
              ],
            ),
          ),
        ),
        // Errors sit just above the button, where the user is already looking.
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (model.error != null) FormError(model.error!),
                if (model.loginNeeded)
                  TextButton(onPressed: _logIn, child: const Text('Log in'))
                else
                  SubmitButton(
                    label: 'Create walk',
                    busy: model.busy,
                    onPressed: _submit,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A field whose value is chosen on another screen or in a dialog.
class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.onTap,
    required this.missing,
    this.serverError,
    this.problem,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  /// Shown when nothing is chosen.
  final String missing;

  /// The backend's message for this field from the last attempt, if any.
  final String? serverError;

  /// Says what is wrong with the choice, or returns null if it is fine.
  final String? Function()? problem;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: onTap != null,
      readOnly: true,
      onTap: onTap,
      // Checked as soon as something is chosen, so "missing" goes away.
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: Icon(icon),
        errorMaxLines: 2,
      ),
      forceErrorText: serverError,
      validator: (value) => (value ?? '').isEmpty ? missing : problem?.call(),
    );
  }
}
