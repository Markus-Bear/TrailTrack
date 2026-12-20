import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/view_models/search_view_model.dart';

import '../helpers/fake_search.dart';

SearchViewModel _model(FakeSearchTrailApi api, [LocationService? location]) =>
    SearchViewModel(
      api: api,
      location:
          location ??
          FakeLocationService(const LocationFound(glenbarrowCarPark)),
      typingDelay: Duration.zero,
    );

void main() {
  test(
    'refresh gets a fresh position while filters reuse the last fix',
    () async {
      final api = FakeSearchTrailApi();
      final location = FakeLocationService(
        const LocationFound(glenbarrowCarPark),
      );
      final model = _model(api, location);
      await model.refresh();
      expect(location.calls, 0);
      await model.setNearMe(true);
      const next = LatLng(53.13, -7.46);
      location.result = const LocationFound(next);
      await model.setDifficulty(Difficulty.easy, true);
      model.setQuery('glen');
      await Future<void>.delayed(Duration.zero);
      expect(location.calls, 1);
      expect(api.searches.last.near, glenbarrowCarPark);
      await model.refresh();
      expect(location.calls, 2);
      expect(location.allowedLastKnown, isFalse);
      expect(api.searches.last.near, next);
      expect(api.searches.last.query, 'glen');
    },
  );

  for (final settings in [true, false]) {
    test(
      'refresh falls back to name search when location fails with settingsNeeded=$settings',
      () async {
        final api = FakeSearchTrailApi();
        final location = FakeLocationService(
          const LocationFound(glenbarrowCarPark),
        );
        final model = _model(api, location);
        await model.setNearMe(true);
        location.result = LocationUnavailable(
          'No fix.',
          settingsNeeded: settings,
        );
        await model.refresh();
        expect(model.nearMe, isFalse);
        expect(model.locationSettingsNeeded, settings);
        expect(model.locationMessage, contains('No fix.'));
        expect(model.resultsAreNearby, isFalse);
        expect(api.searches.last.near, isNull);
      },
    );
  }

  test(
    'a late position cannot override another refresh or turning Near me off',
    () async {
      final api = FakeSearchTrailApi();
      final location = FakeLocationService(
        const LocationFound(glenbarrowCarPark),
      );
      final model = _model(api, location);
      await model.setNearMe(true);
      final waiting = Completer<void>();
      location.hold = waiting;
      final older = model.refresh();
      location.hold = null;
      await model.refresh();
      location.result = const LocationUnavailable('Late failure');
      waiting.complete();
      await older;
      expect(model.nearMe, isTrue);
      expect(api.searches, hasLength(2));
      location.hold = Completer<void>();
      final last = model.refresh();
      await model.setNearMe(false);
      location.hold!.complete();
      await last;
      expect(model.locationMessage, isNull);
      expect(api.searches, hasLength(3));
      expect(api.searches.last.near, isNull);
    },
  );

  test('the first search lists trails by name, without a position', () async {
    final api = FakeSearchTrailApi();
    final model = _model(api);

    await model.search();

    expect(model.results.single.name, 'Glenbarrow - Waterfall Loop');
    expect(api.searches.single.near, isNull);
  });

  test('typing searches once the user pauses', () async {
    final api = FakeSearchTrailApi();
    final model = _model(api);

    model.setQuery('gle');
    model.setQuery('glen');
    await Future<void>.delayed(Duration.zero);

    expect(api.searches, hasLength(1));
    expect(api.searches.single.query, 'glen');
  });

  test(
    'with location refused, near me turns off and the search is by name',
    () async {
      final api = FakeSearchTrailApi();
      final model = _model(
        api,
        FakeLocationService(
          const LocationUnavailable('Location permission was not given.'),
        ),
      );

      await model.setNearMe(true);

      expect(model.nearMe, isFalse);
      expect(
        model.locationMessage,
        'Location permission was not given. Searching by name only.',
      );
      expect(api.searches.last.near, isNull);
      expect(model.results, isNotEmpty);
      expect(model.resultsAreNearby, isFalse);
    },
  );

  test('choosing a radius while the position is found waits for it', () async {
    final api = FakeSearchTrailApi();
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark),
    );
    final model = _model(api, location);

    location.hold = Completer<void>();
    final turningOn = model.setNearMe(true);
    await model.setRadius(5);
    expect(api.searches, isEmpty);

    location.hold!.complete();
    await turningOn;

    expect(api.searches.single.near, glenbarrowCarPark);
    expect(api.searches.single.radiusKm, 5);
    expect(model.resultsAreNearby, isTrue);
  });

  test('turning near me off forgets the position', () async {
    final api = FakeSearchTrailApi();
    final model = _model(api);

    await model.setNearMe(true);
    await model.setNearMe(false);

    expect(api.searches.last.near, isNull);
  });

  test('a slow older search does not replace newer results', () async {
    final api = FakeSearchTrailApi([searchResult(1, 'Old result')]);
    final model = _model(api);

    api.hold = Completer<void>();
    final older = model.search();
    api.results = [searchResult(2, 'New result')];
    final newer = model.search();
    api.hold!.complete();
    await Future.wait([older, newer]);

    expect(model.results.single.name, 'New result');
  });

  test(
    'a search that finishes after the screen is closed is ignored',
    () async {
      final api = FakeSearchTrailApi()..hold = Completer<void>();
      final model = _model(api);

      final searching = model.search();
      model.dispose();
      api.hold!.complete();

      await expectLater(searching, completes);
    },
  );

  test('a position found after the screen is closed is not searched', () async {
    final api = FakeSearchTrailApi();
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer<void>();
    final model = _model(api, location);

    final turningOn = model.setNearMe(true);
    model.dispose();
    location.hold!.complete();

    await expectLater(turningOn, completes);
    expect(api.searches, isEmpty);
  });

  test('a difficulty chosen while the position is found is shown at once and '
      'searched with it', () async {
    final api = FakeSearchTrailApi();
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer<void>();
    final model = _model(api, location);
    final turningOn = model.setNearMe(true);
    var changes = 0;
    model.addListener(() => changes++);

    await model.setDifficulty(Difficulty.easy, true);
    expect(changes, 1);
    expect(api.searches, isEmpty);

    location.hold!.complete();
    await turningOn;
    expect(api.searches.single.near, glenbarrowCarPark);
    expect(api.searches.single.difficulties, {Difficulty.easy});
  });
}
