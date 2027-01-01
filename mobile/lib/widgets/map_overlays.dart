import 'package:flutter/material.dart';

import '../models/condition_report.dart';
import '../models/trail.dart';
import '../models/trail_site.dart';
import 'condition_style.dart';
import 'route_style.dart';

/// Required credits for the map tiles (ODbL) and trail data (CC BY 4.0).
class AttributionBar extends StatelessWidget {
  const AttributionBar({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomRight,
        child: Container(
          color: Colors.white.withValues(alpha: 0.85),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Text(
            '© OpenStreetMap contributors | Trail data: Sport Ireland (CC BY 4.0)',
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ),
    );
  }
}

/// Error message with a Retry button.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({
    super.key,
    required this.message,
    required this.onRetry,
    this.onHide,
  });

  final String message;
  final VoidCallback onRetry;

  /// Closes the banner, or null if it has to stay.
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: onHide == null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text(message)),
                  TextButton(onPressed: onRetry, child: const Text('Retry')),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(message),
                  Wrap(
                    children: [
                      TextButton(onPressed: onHide, child: const Text('Hide')),
                      TextButton(
                        onPressed: onRetry,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

/// Map pin for a site, showing how many routes start there and, as a badge,
/// the worst problem on them. Screen readers are given the larger
/// [SitePinArea] instead.
class SitePin extends StatelessWidget {
  const SitePin({super.key, required this.site, required this.onTap});

  final TrailSite site;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final problem = site.worstProblem;
    return ExcludeSemantics(
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [
                  BoxShadow(blurRadius: 3, color: Colors.black26),
                ],
              ),
              alignment: Alignment.center,
              // Keep multi-digit counts inside the circle at large text sizes.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${site.routes.length}',
                  maxLines: 1,
                  style: const TextStyle(
                    height: 1.1,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            if (problem != null)
              Positioned(
                top: -7,
                right: -9,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(1.5),
                    child: ConditionCircle(problem, size: 17, iconSize: 11),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The invisible area around a [SitePin], which makes it easier to tap. It
/// belongs under every pin, so that it never covers a neighbouring one.
class SitePinArea extends StatelessWidget {
  const SitePinArea({super.key, required this.site, required this.onTap});

  /// The area's width and height.
  static const double size = 48;

  final TrailSite site;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = site.routes.length;
    final problem = site.worstProblem;
    return Semantics(
      label: [
        site.name,
        '$count ${count == 1 ? 'route' : 'routes'}',
        if (problem != null) problem.summary,
        ?closureStatus(
          problem,
          closed: site.routes.any((route) => route.closed),
        )?.toLowerCase(),
      ].join(', '),
      button: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap),
    );
  }
}

/// Bottom card for the selected site or route. Lists the site's routes as
/// chips so the user can switch between them.
class SelectionCard extends StatelessWidget {
  const SelectionCard({
    super.key,
    required this.site,
    required this.selected,
    required this.onSelectRoute,
    this.onViewDetails,
  });

  final TrailSite site;

  /// The selected route, or null when the whole site is selected.
  final Trail? selected;
  final ValueChanged<Trail> onSelectRoute;

  /// Opens the selected route's detail page. No button is shown without it.
  final ValueChanged<Trail>? onViewDetails;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final route = selected;
    // The bottom margin keeps the attribution bar visible below the card.
    return SafeArea(
      child: Card(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 28),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (route == null) ...[
                Text(site.name, style: text.titleMedium),
                const SizedBox(height: 4),
                Text(
                  '${site.routes.length} routes from this trailhead',
                  style: text.bodyMedium,
                ),
              ] else ...[
                if (site.hasSeveralRoutes)
                  Text(site.name, style: text.labelMedium),
                Text(route.shortName, style: text.titleMedium),
                const SizedBox(height: 4),
                Text(routeSummary(route), style: text.bodyMedium),
                const SizedBox(height: 8),
                ClosureStatus(route.worstCondition, closed: route.closed),
                WorstCondition(
                  route.worstCondition,
                  more: route.moreConditions,
                ),
              ],
              if (site.hasSeveralRoutes) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final r in site.routes)
                      ChoiceChip(
                        avatar: CircleAvatar(
                          backgroundColor: routeColour(r, site),
                          radius: 6,
                        ),
                        label: Text(r.shortName),
                        selected: r == route,
                        onSelected: (_) => onSelectRoute(r),
                      ),
                  ],
                ),
              ],
              if (route != null && onViewDetails != null) ...[
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: () => onViewDetails!(route),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: const Text('View details'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks which route was meant when a tap lands on a path shared by several.
///
/// @param routes the routes under the tap
/// @param siteOf finds a route's site, which its colour depends on
/// @return the chosen route, or null if dismissed
Future<Trail?> chooseRoute(
  BuildContext context,
  List<Trail> routes,
  TrailSite Function(Trail) siteOf,
) {
  return showModalBottomSheet<Trail>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(title: Text('Which route?')),
          for (final r in routes)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: routeColour(r, siteOf(r)),
                radius: 8,
              ),
              title: Text(r.shortName),
              subtitle: Text(routeSummary(r)),
              onTap: () => Navigator.pop(context, r),
            ),
        ],
      ),
    ),
  );
}

/// Explains the line colours: loop walks use the colour of their trail
/// signs, and National Waymarked Ways are yellow on black. Explains the
/// condition markers and dashed lines too, while any are shown.
class RouteLegend extends StatelessWidget {
  const RouteLegend({super.key, this.problems = false, this.closures = false});

  /// Whether any route has a condition marker.
  final bool problems;

  /// Whether any route is drawn dashed as reported closed.
  final bool closures;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    Widget swatch(List<Color> colours, {bool edged = false}) => SizedBox(
      width: 28,
      height: 10,
      child: Row(
        children: [
          for (final c in colours)
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: c,
                  border: edged
                      ? Border.all(color: Colors.black, width: 1)
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
    Widget row(Widget key, String meaning) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          key,
          const SizedBox(width: 8),
          Flexible(child: Text(meaning, style: style)),
        ],
      ),
    );
    const grey = Color(0xFF455A64);
    return SafeArea(
      child: Card(
        margin: const EdgeInsets.all(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row(
                swatch(const [
                  Color(0xFF2E7D32),
                  Color(0xFF1565C0),
                  Color(0xFFC62828),
                ]),
                'Colour of the trail signs',
              ),
              row(
                swatch(const [Color(0xFFFBC02D)], edged: true),
                'National Waymarked Way',
              ),
              if (closures)
                row(
                  swatch(const [grey, Colors.transparent, grey]),
                  'Reported closed by 2+ walkers',
                ),
              if (problems)
                row(
                  SizedBox(
                    width: 28,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final severity in Severity.values)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 0.5),
                            decoration: BoxDecoration(
                              color: ConditionColours.ofSeverity(severity)
                                  .circle,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                  ),
                  'Problem reported, by how bad',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A route's worst current problem, shown on its line as the problem's icon
/// on a circle in its severity's colour. Tapping it selects the route.
class ConditionMarker extends StatelessWidget {
  const ConditionMarker({
    super.key,
    required this.trail,
    required this.problem,
    required this.onTap,
  });

  /// The space the marker takes up, larger than the circle so that it is easy
  /// to tap.
  static const size = 44.0;

  final Trail trail;
  final ConditionReport problem;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: [
        '${trail.name}: ${problem.summary}',
        ?closureStatus(problem, closed: trail.closed)?.toLowerCase(),
      ].join(', '),
      button: true,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 3)],
            ),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: ConditionCircle(problem, size: 24, iconSize: 15),
            ),
          ),
        ),
      ),
    );
  }
}
