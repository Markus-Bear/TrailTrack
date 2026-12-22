import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/condition_report.dart';
import '../services/location_service.dart';
import '../services/report_api.dart';
import '../services/trail_api.dart';
import '../view_models/auth_view_model.dart';
import '../view_models/report_view_model.dart';
import '../view_models/waiting_reports.dart';
import '../widgets/condition_style.dart';
import '../widgets/confirm.dart';
import '../widgets/icon_circle.dart';
import 'login_screen.dart';
import 'pick_location_screen.dart';

/// The report form: choose what was found, how bad it is and where, add a note
/// and submit. Closes with the stored report once it is sent, or with nothing if
/// it was saved to be sent later.
class ReportScreen extends StatelessWidget {
  const ReportScreen({
    super.key,
    required this.trailId,
    required this.trailName,
    this.api,
    this.trailApi,
    this.locationService,
  });

  final int trailId;
  final String trailName;
  final ReportApi? api;

  /// Loads the trail's route for picking a location on the map.
  final TrailApi? trailApi;
  final LocationService? locationService;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ReportViewModel(
        api: api ?? ReportApi(),
        auth: context.read<AuthViewModel>(),
        waiting: context.read<WaitingReports>(),
        trailId: trailId,
        trailName: trailName,
        location: locationService,
      ),
      child: _ReportForm(
        trailId: trailId,
        trailName: trailName,
        trailApi: trailApi,
      ),
    );
  }
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({
    required this.trailId,
    required this.trailName,
    this.trailApi,
  });

  final int trailId;
  final String trailName;
  final TrailApi? trailApi;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  // The list drops fields that are out of view, with any text only they hold.
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final model = context.read<ReportViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final report = await model.submit();
    if (!mounted) return;
    if (model.savedForLater) {
      messenger.showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 8),
          content: Text(
            'No connection. Your report is saved on this phone and will be '
            'sent when you have a signal and the app is open.',
          ),
        ),
      );
    }
    if (report != null || model.savedForLater) {
      Navigator.of(context).pop(report);
    }
  }

  /// Keeps what was filled in, unless somebody else logs in.
  Future<void> _logIn() async {
    final model = context.read<ReportViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    if (!await LoginScreen.open(context) || !mounted) return;
    if (model.belongsToUser) {
      model.loggedInAgain();
      return;
    }
    messenger.showSnackBar(
      const SnackBar(
        content: Text('You logged in to another account, so the form closed.'),
      ),
    );
    Navigator.of(context).pop();
  }

  /// Opens the trail map to place the problem, starting from a point picked
  /// earlier or from the phone's position.
  Future<void> _pickOnMap({LocationFound? myPosition}) async {
    final model = context.read<ReportViewModel>();
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => PickLocationScreen(
          trailId: widget.trailId,
          trailName: widget.trailName,
          api: widget.trailApi,
          initial: model.location,
          myPosition: myPosition,
        ),
      ),
    );
    if (point != null && mounted) model.setLocation(point);
  }

  /// Finds the phone's position and shows it on the trail to confirm.
  Future<void> _useMyLocation() async {
    final found = await context.read<ReportViewModel>().useMyLocation();
    if (found != null && mounted) await _pickOnMap(myPosition: found);
  }

  /// Closes the form when the user goes back, asking first if they would lose
  /// something. Not while the report is being sent, as that would hide whether
  /// it was stored.
  Future<void> _leave() async {
    final model = context.read<ReportViewModel>();
    if (model.busy) return;
    final leaving = model.mayExist
        ? await confirm(
            context,
            title: 'This report may exist already',
            message:
                'We could not confirm whether your report was saved. '
                'If you leave, look at the trail page before you report it '
                'again.',
            no: 'Stay',
            yes: 'Leave',
          )
        : model.isEmpty ||
              await confirm(
                context,
                title: 'Discard this report?',
                message: 'What you filled in will be lost.',
                no: 'Keep editing',
                yes: 'Discard',
              );
    if (leaving && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<ReportViewModel>();
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Report condition'),
              Text(
                widget.trailName,
                style: text.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('What did you find?', style: text.titleSmall),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final scaled = MediaQuery.textScalerOf(context).scale(14);
                final columns = constraints.maxWidth >= scaled * 16 ? 3 : 2;
                const types = ConditionType.values;
                return Column(
                  spacing: 8,
                  children: [
                    for (var start = 0; start < types.length; start += columns)
                      IntrinsicHeight(
                        child: Row(
                          spacing: 8,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final type in types.skip(start).take(columns))
                              Expanded(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: 25 + 47 * scaled / 14,
                                  ),
                                  child: _ConditionTile(
                                    type: type,
                                    selected: model.conditionType == type,
                                    onTap: model.busy
                                        ? null
                                        : () => model.selectCondition(type),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            if (model.conditionType == ConditionType.clear) ...[
              const SizedBox(height: 16),
              Text(
                'This says the whole trail is fine. Earlier reports will no '
                'longer be shown as current.',
                style: text.bodyMedium,
              ),
            ],
            if (model.needsSeverity) ...[
              const SizedBox(height: 24),
              Text('How bad is it?', style: text.titleSmall),
              const SizedBox(height: 8),
              _SeverityButtons(
                chosen: model.severity,
                onChosen: model.busy ? null : model.selectSeverity,
              ),
              if (model.severity != null) ...[
                const SizedBox(height: 8),
                Text(model.severity!.meaning, style: text.bodyMedium),
              ],
            ],
            if (model.needsLocation) ...[
              const SizedBox(height: 12),
              Text('Where is it?', style: text.titleSmall),
              Text(
                'A pin also warns people on other routes that use the same '
                'path.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 8),
              if (model.location != null)
                _LocationAnswer(
                  icon: Icons.location_on,
                  title: 'Location added',
                  details: 'Shown as a pin on the nearest point of the trail',
                  onChange: model.busy ? null : _pickOnMap,
                  onRemove: model.clearLocation,
                )
              else if (model.wholeTrail)
                _LocationAnswer(
                  icon: Icons.route,
                  title: 'Whole trail or not sure',
                  details: 'Shown without a pin',
                  onChange: model.busy ? null : model.clearLocation,
                )
              else ...[
                // Makes both buttons the same height.
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      _LocationButton(
                        icon: Icons.my_location,
                        label: 'Use my location',
                        onPressed: model.busy || model.locating
                            ? null
                            : _useMyLocation,
                      ),
                      _LocationButton(
                        icon: Icons.map_outlined,
                        label: 'Pick on the map',
                        onPressed: model.busy || model.locating
                            ? null
                            : _pickOnMap,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _LocationButton(
                      icon: Icons.route,
                      label: 'Whole trail or not sure',
                      onPressed: model.busy || model.locating
                          ? null
                          : model.chooseWholeTrail,
                    ),
                  ],
                ),
                if (model.locating) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 4),
                  Text(
                    'Finding your position. This can take up to 10 seconds.',
                    style: text.bodyMedium,
                  ),
                ],
                if (model.locationError != null)
                  Text(
                    model.locationError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (model.locationSettingsNeeded)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: model.busy ? null : model.openLocationSettings,
                      child: const Text('Open settings'),
                    ),
                  ),
              ],
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              enabled: !model.busy,
              onChanged: model.setNote,
              textInputAction: TextInputAction.done,
              // Keep the character counter above the keyboard at large sizes.
              scrollPadding: const EdgeInsets.all(20).copyWith(
                bottom: 20 + MediaQuery.textScalerOf(context).scale(24),
              ),
              maxLength: 500,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: model.needsNote
                    ? 'Note: say what you found'
                    : 'Note (optional)',
                prefixIcon: const Icon(Icons.edit_note),
                hintText: switch (model.conditionType) {
                  ConditionType.other => 'For example, a broken stile',
                  ConditionType.clear =>
                    'For example, the flooding has gone down',
                  _ => 'Mud by the gate',
                },
              ),
            ),
          ],
        ),
        // Errors sit just above Submit, where the user is already looking.
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (model.missing.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Still needed: ${_listed(model.missing)}',
                            textAlign: TextAlign.center,
                            style: text.bodyMedium,
                          ),
                        ),
                      if (model.error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            model.error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (model.sessionExpired)
                  TextButton(onPressed: _logIn, child: const Text('Log in')),
                FilledButton(
                  onPressed: model.canSubmit ? _submit : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: model.busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          model.waitingForLocation
                              ? 'Finding your location...'
                              : 'Submit report',
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// @param items at least one item
/// @return the items as text, e.g. "how bad it is, where it is and a note"
String _listed(List<String> items) => items.length == 1
    ? items.single
    : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

/// A large tile for one condition type.
class _ConditionTile extends StatelessWidget {
  const _ConditionTile({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ConditionType type;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      enabled: onTap != null,
      button: true,
      child: Material(
        color: selected
            ? colours.primaryContainer
            : colours.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? colours.primary : colours.outline,
            width: selected ? 3 : 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(type.outlinedIcon, size: 30, color: colours.primary),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  type.label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.2,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The three severities side by side, with none chosen at first. The chosen one
/// is filled with its own colour.
class _SeverityButtons extends StatelessWidget {
  const _SeverityButtons({required this.chosen, required this.onChosen});

  final Severity? chosen;
  final ValueChanged<Severity>? onChosen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildButtons);

  Widget _buildButtons(BuildContext context, BoxConstraints constraints) {
    final theme = Theme.of(context);
    final chosen = this.chosen;
    final colours = chosen == null ? null : ConditionColours.ofSeverity(chosen);
    // Leave room for "Moderate" without shrinking the user's text.
    final labelSize = MediaQuery.textScalerOf(context).scale(15);
    final stack =
        constraints.maxWidth / Severity.values.length < labelSize * 5 + 8;
    return SegmentedButton<Severity>(
      direction: stack ? Axis.vertical : Axis.horizontal,
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        foregroundColor: theme.colorScheme.onSurface,
        selectedBackgroundColor: colours?.circle,
        selectedForegroundColor: colours?.onCircle,
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
      segments: [
        for (final severity in Severity.values)
          ButtonSegment(
            value: severity,
            label: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 3,
              children: [
                if (severity == chosen)
                  const Icon(Icons.check, size: 18)
                else
                  Icon(
                    Icons.circle,
                    size: 18,
                    color: ConditionColours.ofSeverity(severity).circle,
                  ),
                Text(severity.label),
              ],
            ),
          ),
      ],
      emptySelectionAllowed: chosen == null,
      selected: {?chosen},
      onSelectionChanged: onChosen == null
          ? null
          : (choice) => onChosen!(choice.first),
    );
  }
}

/// One of the answers to where the problem is, sharing the width of its row.
class _LocationButton extends StatelessWidget {
  const _LocationButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        ),
        icon: Icon(icon, size: 20),
        label: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

/// Shows where the user said the problem is, which can be changed and, with
/// [onRemove], removed.
class _LocationAnswer extends StatelessWidget {
  const _LocationAnswer({
    required this.icon,
    required this.title,
    required this.details,
    required this.onChange,
    this.onRemove,
  });

  final IconData icon;
  final String title;
  final String details;
  final VoidCallback? onChange;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(
          spacing: 4,
          children: [
            Row(
              spacing: 12,
              children: [
                IconCircle(icon),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: text.bodyLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(details, style: text.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: onChange,
                    child: const Text('Change'),
                  ),
                ),
                if (onRemove != null)
                  Expanded(
                    child: TextButton(
                      onPressed: onChange == null ? null : onRemove,
                      child: const Text('Remove'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
