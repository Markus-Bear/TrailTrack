import 'package:flutter/material.dart';

import '../models/condition_report.dart';
import '../theme/app_theme.dart';

/// The icons of each condition.
extension ConditionIcons on ConditionType {
  /// Shown on reports.
  IconData get icon => switch (this) {
    ConditionType.clear => Icons.check_circle,
    ConditionType.mud => Icons.landslide,
    ConditionType.flooding => Icons.flood,
    ConditionType.fallenTree => Icons.forest,
    ConditionType.stormDamage => Icons.thunderstorm,
    ConditionType.closure => Icons.block,
    ConditionType.forestryWork => Icons.agriculture,
    ConditionType.livestock => Icons.pets,
    ConditionType.other => Icons.more_horiz,
  };

  /// Shown where a condition is chosen.
  IconData get outlinedIcon => switch (this) {
    ConditionType.clear => Icons.check_circle_outline,
    ConditionType.mud => Icons.landslide_outlined,
    ConditionType.flooding => Icons.flood_outlined,
    ConditionType.fallenTree => Icons.forest_outlined,
    ConditionType.stormDamage => Icons.thunderstorm_outlined,
    ConditionType.forestryWork => Icons.agriculture_outlined,
    ConditionType.closure ||
    ConditionType.livestock ||
    ConditionType.other => icon,
  };
}

/// The colours that show how bad a condition is.
enum ConditionColours {
  clear(
    circle: Color(0xFF1B7F3B),
    onCircle: Colors.white,
    fill: Color(0xFFC9EBCF),
    onFill: Color(0xFF0D4A1F),
    edge: Color(0xFF1B7F3B),
  ),
  low(
    circle: Color(0xFFF5BE00),
    onCircle: Color(0xFF1A1A1A),
    fill: Color(0xFFFFEDA6),
    onFill: Color(0xFF4A3A00),
    edge: Color(0xFF8F6C00),
  ),
  moderate(
    circle: Color(0xFFF07A12),
    onCircle: Color(0xFF1A1A1A),
    fill: Color(0xFFFFD3A3),
    onFill: Color(0xFF5A2A00),
    edge: Color(0xFFB45309),
  ),
  high(
    circle: Color(0xFFC62828),
    onCircle: Colors.white,
    fill: Color(0xFFFFCFC9),
    onFill: Color(0xFF7D1010),
    edge: Color(0xFFC62828),
  ),

  /// A problem whose severity is not known, so it never looks like
  /// [ConditionColours.clear].
  unknown(
    circle: Colors.white,
    onCircle: AppTheme.ink,
    fill: Color(0xFFDDE2DC),
    onFill: AppTheme.ink,
    edge: AppTheme.edge,
  );

  const ConditionColours({
    required this.circle,
    required this.onCircle,
    required this.fill,
    required this.onFill,
    required this.edge,
  });

  /// The circle behind an icon and the icon itself.
  final Color circle;
  final Color onCircle;

  /// The background of a tile or pill and the text on it.
  final Color fill;
  final Color onFill;

  /// The border of a tile or pill.
  final Color edge;

  /// The colours of a severity.
  static ConditionColours ofSeverity(Severity severity) => switch (severity) {
    Severity.low => low,
    Severity.moderate => moderate,
    Severity.high => high,
  };

  /// The colours of a report.
  static ConditionColours of(ConditionReport report) =>
      switch (report.severity) {
        final Severity severity => ofSeverity(severity),
        null when report.conditionType == ConditionType.clear => clear,
        null => unknown,
      };
}

/// A report's condition as an icon on a circle in its severity's colour.
class ConditionCircle extends StatelessWidget {
  const ConditionCircle(
    this.report, {
    super.key,
    this.size = 44,
    this.iconSize = 24,
  });

  final ConditionReport report;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colours = ConditionColours.of(report);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: colours.circle, shape: BoxShape.circle),
      child: Icon(
        report.conditionType.icon,
        size: iconSize,
        color: colours.onCircle,
      ),
    );
  }
}

/// A large tile saying what was reported, how bad it is and how long ago.
class ConditionTile extends StatelessWidget {
  const ConditionTile(
    this.report, {
    super.key,
    required this.now,
    this.wide = false,
  });

  final ConditionReport report;
  final DateTime now;

  /// Whether the words are beside the circle, for a tile that fills its row.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final colours = ConditionColours.of(report);
    final time = timeAgo(report.reportedAt, now);
    final circle = ConditionCircle(report, iconSize: 26);
    final words = DefaultTextStyle.merge(
      style: TextStyle(color: colours.onFill, fontSize: 14, height: 1.4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            report.conditionType.label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          if (report.severity != null)
            Text(
              report.severity!.label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          Text(time),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: '${report.summary}, $time',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colours.fill,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: colours.edge, width: 2),
        ),
        child: wide
            ? Row(
                children: [
                  circle,
                  const SizedBox(width: 14),
                  Expanded(child: words),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [circle, const SizedBox(height: 10), words],
              ),
      ),
    );
  }
}

/// A report's condition and severity on one line, e.g. "Fallen tree, high".
class ConditionPill extends StatelessWidget {
  const ConditionPill(this.report, {super.key});

  final ConditionReport report;

  @override
  Widget build(BuildContext context) {
    final colours = ConditionColours.of(report);
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
      decoration: BoxDecoration(
        color: colours.fill,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colours.edge, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConditionCircle(report, size: 28, iconSize: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              report.summary,
              style: TextStyle(
                color: colours.onFill,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Takes the place of a [ConditionPill] for a trail without any.
class NoConditionsPill extends StatelessWidget {
  const NoConditionsPill({super.key});

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFE4E9E2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colours.outline, width: 1.5),
      ),
      child: Text(
        'No current conditions',
        style: TextStyle(
          color: colours.onSurface,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Says whether a trail's closure is confirmed.
///
/// @param worst the trail's worst current condition
/// @param closed whether enough different walkers reported a closure at one
///        spot for the trail to count as closed
/// @return "Reported closed", "Closure not confirmed", or null when the worst
///         condition is not a closure
String? closureStatus(ConditionReport? worst, {required bool closed}) {
  if (worst?.conditionType != ConditionType.closure) return null;
  return closed ? 'Reported closed' : 'Closure not confirmed';
}

/// Whether a trail's closure is confirmed, above its worst condition, or
/// nothing when the worst condition is not a closure.
class ClosureStatus extends StatelessWidget {
  const ClosureStatus(this.worst, {super.key, required this.closed});

  /// The trail's worst current condition.
  final ConditionReport? worst;

  /// Whether the trail counts as closed.
  final bool closed;

  @override
  Widget build(BuildContext context) {
    final status = closureStatus(worst, closed: closed);
    if (status == null) return const SizedBox.shrink();
    final style = Theme.of(context).textTheme.titleSmall;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        status,
        style: closed
            ? style?.copyWith(color: ConditionColours.high.onFill)
            : style,
      ),
    );
  }
}

/// A trail's worst current condition as a pill, with how many more it has, or
/// a pill saying it has none.
class WorstCondition extends StatelessWidget {
  const WorstCondition(this.worst, {super.key, this.more = 0});

  /// The worst condition, or null if there is none.
  final ConditionReport? worst;

  /// How many other current conditions there are.
  final int more;

  @override
  Widget build(BuildContext context) {
    final worst = this.worst;
    if (worst == null) return const NoConditionsPill();
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConditionPill(worst),
        if (more > 0)
          Text(
            '+$more more',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
      ],
    );
  }
}
