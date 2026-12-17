import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/view_models/trail_detail_view_model.dart';

import '../helpers/fake_trail_detail.dart';

void main() {
  test('loading fetches the trail detail', () async {
    final model = TrailDetailViewModel(api: FakeDetailTrailApi(), trailId: 9);

    await model.load();

    expect(model.detail?.name, 'Glenbarrow - Waterfall Loop');
    expect(model.error, isNull);
    expect(model.loading, isFalse);
  });

  test('a trail that no longer exists is reported as not found', () async {
    final model = TrailDetailViewModel(
      api: FakeDetailTrailApi(
        error: const TrailApiException('No such trail', notFound: true),
      ),
      trailId: 999,
    );

    await model.load();

    expect(model.notFound, isTrue);
    expect(model.error, 'This trail is no longer available.');
  });

  test('a connection failure can be retried', () async {
    final api = FakeDetailTrailApi(error: const TrailApiException('offline'));
    final model = TrailDetailViewModel(api: api, trailId: 9);

    await model.load();
    expect(model.notFound, isFalse);
    expect(model.error, contains('Check your connection'));

    api.error = null;
    await model.load();
    expect(model.detail, isNotNull);
    expect(model.error, isNull);
  });

  test('the conditions are shown while the route is still loading', () async {
    final api = FakeDetailTrailApi()..holdRoute = Completer();
    final model = TrailDetailViewModel(api: api, trailId: 9);

    await model.load();
    expect(model.detail, isNotNull);
    expect(model.loading, isFalse);
    expect(model.route, isNull);

    api.holdRoute!.complete();
    await pumpEventQueue();
    expect(model.route, testRoute);
  });

  test('a failed refresh keeps the trail and says why', () async {
    final api = FakeDetailTrailApi();
    final model = TrailDetailViewModel(api: api, trailId: 9);
    await model.load();

    api.error = const TrailApiException('offline');
    await model.load();

    expect(model.detail, isNotNull);
    expect(model.error, contains('may be out of date'));
  });

  test('a page closed while it loads gets no updates', () async {
    final api = FakeDetailTrailApi()
      ..hold = Completer()
      ..holdRoute = Completer();
    final model = TrailDetailViewModel(api: api, trailId: 9);

    final loading = model.load();
    model.dispose();
    api.hold!.complete();
    api.holdRoute!.complete();

    await expectLater(loading, completes);
    await pumpEventQueue();
  });
}
