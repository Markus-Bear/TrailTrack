import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/walks_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_search.dart';
import '../helpers/fake_walks.dart';

void main() {
  late FakeWalkApi api;
  late AuthViewModel auth;
  late FakeLocationService location;
  late WalksViewModel model;

  setUp(() {
    api = FakeWalkApi(
      upcoming: [testWalk(1, 'Sunday loop')],
      mine: [testWalk(2, 'My loop')],
    );
    auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(testSession()),
    );
    location = FakeLocationService(const LocationFound(glenbarrowCarPark));
    model = WalksViewModel(api: api, auth: auth, location: location);
  });

  List<int> shown() => [for (final walk in model.walks) walk.id];

  test('each filter asks for its own walks', () async {
    await auth.restore();
    await model.load();
    await model.setFilter(WalkFilter.thisWeek);
    await model.setFilter(WalkFilter.nearMe);
    await model.setFilter(WalkFilter.mine);

    expect(api.calls, [
      'upcoming',
      'this week',
      'near 53.12272 25.0',
      'mine signed-token',
    ]);
    expect(shown(), [2]);
  });

  test('without a position it says why and lists all upcoming walks', () async {
    location.result = const LocationUnavailable('Location is turned off.');

    await model.setFilter(WalkFilter.nearMe);

    expect(model.filter, WalkFilter.upcoming);
    expect(
      model.locationMessage,
      'Location is turned off. Showing all upcoming walks.',
    );
    expect(shown(), [1]);
  });

  test(
    'loading nearby walks again keeps the position, refreshing finds it again',
    () async {
      await model.setFilter(WalkFilter.nearMe);
      location.result = const LocationUnavailable('Location is turned off.');

      await model.load();
      expect(model.filter, WalkFilter.nearMe);
      expect(location.calls, 1);
      expect(api.calls.last, 'near 53.12272 25.0');

      await model.refresh();
      expect(location.calls, 2);
      expect(model.filter, WalkFilter.upcoming);
    },
  );

  test('tapping "Near me" again finds the position again', () async {
    await model.setFilter(WalkFilter.nearMe);
    await model.setFilter(WalkFilter.nearMe);

    expect(location.calls, 2);
  });

  test(
    'choosing another filter while the position is being found wins',
    () async {
      location.hold = Completer<void>();
      final nearMe = model.setFilter(WalkFilter.nearMe);
      await model.setFilter(WalkFilter.thisWeek);
      location.hold!.complete();
      await nearMe;

      expect(api.calls, ['this week']);
      expect(model.filter, WalkFilter.thisWeek);
      expect(shown(), [1]);
      expect(model.loading, isFalse);
    },
  );

  test('a failed refresh says so and keeps the walks on show', () async {
    await model.load();
    api.error = const ApiException('unreachable');
    await model.load();

    expect(model.error, contains('need an internet connection'));
    expect(shown(), [1]);
    expect(model.loading, isFalse);
  });

  test(
    'a guest has to log in to see their own walks, then they load',
    () async {
      await model.setFilter(WalkFilter.mine);
      expect(model.loginNeeded, isTrue);
      expect(api.calls, isEmpty);

      await auth.login(email: 'hiker@example.com', password: 'correct horse');
      await pumpEventQueue();
      expect(model.loginNeeded, isFalse);
      expect(shown(), [2]);
    },
  );

  test('logging out takes the user\'s own walks off the screen', () async {
    await auth.restore();
    await model.setFilter(WalkFilter.mine);
    expect(shown(), [2]);

    await auth.logout();
    expect(model.walks, isEmpty);
    expect(model.loginNeeded, isTrue);
  });

  test('an expired login asks the user to log in again', () async {
    await auth.restore();
    api.error = const ApiException('expired', statusCode: 401);

    await model.setFilter(WalkFilter.mine);

    expect(auth.isLoggedIn, isFalse);
    expect(model.loginNeeded, isTrue);
    expect(model.error, isNull);
    expect(model.loading, isFalse);
  });
}
