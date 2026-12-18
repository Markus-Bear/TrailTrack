import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/condition_report.dart';
import '../services/location_service.dart';
import '../services/report_api.dart';
import '../services/trail_api.dart';
import '../view_models/auth_view_model.dart';
import '../view_models/report_view_model.dart';
import '../widgets/condition_style.dart';
import '../widgets/icon_circle.dart';
import 'login_screen.dart';
import 'pick_location_screen.dart';

/// The report form: choose what was found, how bad it is, optionally where
/// it is and a note, and submit. Closes with the stored report once it is
/// sent.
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
        trailId: trailId,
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
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final report = await context.read<ReportViewModel>().submit(
      note: _note.text,
    );
    if (report != null && mounted) Navigator.of(context).pop(report);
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

  Future<void> _pickOnMap() async {
    final model = context.read<ReportViewModel>();
    final point = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => PickLocationScreen(
          trailId: widget.trailId,
          trailName: widget.trailName,
          api: widget.trailApi,
          initial: model.location,
        ),
      ),
    );
    if (point != null) model.setLocation(point);
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<ReportViewModel>();
    final text = Theme.of(context).textTheme;
    // Leaving while the report is being sent would hide whether it was stored.
    return PopScope(
      canPop: !model.busy,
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
            GridView(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                // Leaves room for a label on two lines, also with large text.
                mainAxisExtent:
                    41 + 47 * MediaQuery.textScalerOf(context).scale(14) / 14,
              ),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final type in ConditionType.values)
                  _ConditionTile(
                    type: type,
                    selected: model.conditionType == type,
                    onTap: () => model.selectCondition(type),
                  ),
              ],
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
                onChosen: model.selectSeverity,
              ),
            ],
            if (model.needsLocation) ...[
              const SizedBox(height: 24),
              Text('Where is it? (optional)', style: text.titleSmall),
              const SizedBox(height: 8),
              if (model.location == null) ...[
                // Makes both buttons the same height.
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      _LocationButton(
                        icon: Icons.my_location,
                        label: 'Use my location',
                        onPressed: model.locating ? null : model.useMyLocation,
                      ),
                      _LocationButton(
                        icon: Icons.map_outlined,
                        label: 'Pick on the map',
                        onPressed: model.locating ? null : _pickOnMap,
                      ),
                    ],
                  ),
                ),
                if (model.locating) const LinearProgressIndicator(),
                if (model.locationError != null)
                  Text(
                    model.locationError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ] else
                _LocationAdded(
                  onChange: _pickOnMap,
                  onRemove: model.clearLocation,
                ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              maxLength: 500,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: const Icon(Icons.edit_note),
                hintText: model.conditionType == ConditionType.clear
                    ? 'For example, the flooding has gone down'
                    : 'For example, deep mud by the footbridge',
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
                          model.locating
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

/// A large tile for one condition type.
class _ConditionTile extends StatelessWidget {
  const _ConditionTile({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ConditionType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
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

/// The three severities side by side. The chosen one is filled with its own
/// colour.
class _SeverityButtons extends StatelessWidget {
  const _SeverityButtons({required this.chosen, required this.onChosen});

  final Severity chosen;
  final ValueChanged<Severity> onChosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = ConditionColours.ofSeverity(chosen);
    return SegmentedButton<Severity>(
      expandedInsets: EdgeInsets.zero,
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        foregroundColor: theme.colorScheme.onSurface,
        selectedBackgroundColor: colours.circle,
        selectedForegroundColor: colours.onCircle,
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
      segments: [
        for (final severity in Severity.values)
          ButtonSegment(
            value: severity,
            // The icon is above the word, which keeps it on one line.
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
      selected: {chosen},
      onSelectionChanged: (choice) => onChosen(choice.first),
    );
  }
}

/// One of the two ways to add a location, taking half of the row.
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

/// Says that the report has a location, which can be changed or removed.
class _LocationAdded extends StatelessWidget {
  const _LocationAdded({required this.onChange, required this.onRemove});

  final VoidCallback onChange;
  final VoidCallback onRemove;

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
                const IconCircle(Icons.location_on),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Location added',
                        style: text.bodyLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Shown as a pin on the nearest point of the trail',
                        style: text.bodyMedium,
                      ),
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
                Expanded(
                  child: TextButton(
                    onPressed: onRemove,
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
