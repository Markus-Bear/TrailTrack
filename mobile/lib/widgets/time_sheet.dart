import 'dart:math';

import 'package:flutter/material.dart';

/// A list of the times of day, every 15 minutes, to choose one with a tap.
class TimeSheet extends StatefulWidget {
  const TimeSheet._({required this.title, this.selected});

  final String title;
  final TimeOfDay? selected;

  /// Shows the list, opened at the chosen time or at 10:00.
  ///
  /// @param title what the time is for
  /// @param selected the time chosen so far, if any
  /// @return the time tapped, or null if the list was closed
  static Future<TimeOfDay?> show(
    BuildContext context, {
    required String title,
    TimeOfDay? selected,
  }) => showModalBottomSheet<TimeOfDay>(
    context: context,
    showDragHandle: true,
    builder: (_) => TimeSheet._(title: title, selected: selected),
  );

  @override
  State<TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<TimeSheet> {
  static const _stepMinutes = 15;

  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rowHeight = MediaQuery.textScalerOf(context).scale(16) + 32;
    final start = widget.selected ?? const TimeOfDay(hour: 10, minute: 0);
    final startRow = (start.hour * 60 + start.minute) ~/ _stepMinutes;
    // A row and a half above it stay in view, to show there are earlier times.
    _scroll ??= ScrollController(
      initialScrollOffset: max(0, startRow - 1.5) * rowHeight,
    );
    return SafeArea(
      child: Column(
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              itemExtent: rowHeight,
              itemCount: 24 * 60 ~/ _stepMinutes,
              itemBuilder: (context, row) {
                final minutes = row * _stepMinutes;
                final time = TimeOfDay(
                  hour: minutes ~/ 60,
                  minute: minutes % 60,
                );
                return ListTile(
                  title: Text(
                    '${'${time.hour}'.padLeft(2, '0')}:'
                    '${'${time.minute}'.padLeft(2, '0')}',
                    textAlign: TextAlign.center,
                  ),
                  selected: time == widget.selected,
                  onTap: () => Navigator.of(context).pop(time),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
