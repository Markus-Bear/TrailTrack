import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/models/trail_site.dart';
import 'package:trailtrack/widgets/map_overlays.dart';

import '../helpers/large_text.dart';

Trail _route(int id, String name, double km) => Trail(
  id: id,
  name: 'Oughaval Woods - $name',
  difficulty: Difficulty.moderate,
  lengthKm: km,
  lines: const [
    [LatLng(53.0, -7.1), LatLng(53.01, -7.11)],
  ],
  siteId: 'site-7',
  siteName: 'Oughaval Woods',
);

final _site = TrailSite.group([
  _route(1, 'Beech Way Walk', 2),
  _route(2, 'Mass Rock Walk', 2.8),
]).single;

Future<void> _pump(WidgetTester tester, Widget child) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

void main() {
  testWidgets('card for a whole site says how many routes start there', (
    tester,
  ) async {
    await _pump(
      tester,
      SelectionCard(site: _site, selected: null, onSelectRoute: (_) {}),
    );

    expect(find.text('Oughaval Woods'), findsOneWidget);
    expect(find.text('2 routes from this trailhead'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(2));
  });

  testWidgets('card for a route shows its short name, summary and worst '
      'condition', (tester) async {
    await _pump(
      tester,
      SelectionCard(
        site: _site,
        selected: _site.routes.first,
        onSelectRoute: (_) {},
      ),
    );

    expect(find.text('Moderate | 2.8 km'), findsOneWidget);
    expect(find.text('Mass Rock Walk'), findsNWidgets(2));
    expect(find.text('No current conditions'), findsOneWidget);

    // One walker's closure is shown as a condition, not as a closed route.
    final reported = TrailSite.group([
      Trail(
        id: 3,
        name: 'Oughaval Woods - Mass Rock Walk',
        difficulty: Difficulty.moderate,
        lengthKm: 2.8,
        lines: const [
          [LatLng(53.0, -7.1), LatLng(53.01, -7.11)],
        ],
        siteName: 'Oughaval Woods',
        worstCondition: ConditionReport(
          id: 1,
          conditionType: ConditionType.closure,
          severity: Severity.high,
          note: null,
          reportedAt: DateTime(2026, 12, 18),
        ),
      ),
    ]).single;
    await _pump(
      tester,
      SelectionCard(
        site: reported,
        selected: reported.routes.single,
        onSelectRoute: (_) {},
      ),
    );

    expect(find.text('Closure'), findsOneWidget);
    expect(find.text('Closure not confirmed'), findsOneWidget);
    expect(find.text('Reported closed'), findsNothing);
  });

  testWidgets('tapping a route chip selects that route', (tester) async {
    Trail? chosen;
    await _pump(
      tester,
      SelectionCard(
        site: _site,
        selected: null,
        onSelectRoute: (r) => chosen = r,
      ),
    );

    await tester.tap(find.text('Beech Way Walk'));

    expect(chosen?.id, 1);
  });

  testWidgets('site pin shows the number of routes', (tester) async {
    await _pump(tester, SitePin(site: _site, onTap: () {}));

    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('the area around a site pin can be tapped and has a label for '
      'screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await _pump(
      tester,
      Center(
        child: SizedBox.square(
          dimension: SitePinArea.size,
          child: SitePinArea(site: _site, onTap: () => taps++),
        ),
      ),
    );

    await tester.tapAt(
      tester.getTopLeft(find.byType(SitePinArea)) + const Offset(3, 3),
    );
    expect(taps, 1);
    expect(
      tester.getSemantics(find.byType(SitePinArea)),
      matchesSemantics(
        label: 'Oughaval Woods, 2 routes',
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('legend explains sign colours, National Waymarked Ways and, '
      'while shown, condition markers and closed routes', (tester) async {
    await _pump(tester, const RouteLegend());

    expect(find.text('Colour of the trail signs'), findsOneWidget);
    expect(find.text('National Waymarked Way'), findsOneWidget);
    expect(find.text('Reported closed by 2+ walkers'), findsNothing);
    expect(find.text('Problem reported, by how bad'), findsNothing);

    await _pump(tester, const RouteLegend(problems: true, closures: true));

    expect(find.text('Reported closed by 2+ walkers'), findsOneWidget);
    expect(find.text('Problem reported, by how bad'), findsOneWidget);
  });

  testWidgets('legend text wraps at twice the normal text size', (
    tester,
  ) async {
    useLargeText(tester, scale: 2);
    await _pump(tester, const RouteLegend(problems: true, closures: true));

    expect(tester.takeException(), isNull);
    expect(find.text('Problem reported, by how bad'), findsOneWidget);
  });

  testWidgets('a selected route has a View details button', (tester) async {
    Trail? opened;
    await _pump(
      tester,
      SelectionCard(
        site: _site,
        selected: _site.routes.first,
        onSelectRoute: (_) {},
        onViewDetails: (r) => opened = r,
      ),
    );

    await tester.tap(find.text('View details'));

    expect(opened, _site.routes.first);
  });

  testWidgets('a whole site has no View details button', (tester) async {
    await _pump(
      tester,
      SelectionCard(
        site: _site,
        selected: null,
        onSelectRoute: (_) {},
        onViewDetails: (_) {},
      ),
    );

    expect(find.text('View details'), findsNothing);
  });
}
