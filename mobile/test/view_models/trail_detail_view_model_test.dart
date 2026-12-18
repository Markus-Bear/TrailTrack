import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/view_models/trail_detail_view_model.dart';

import '../helpers/fake_trail_detail.dart';

void main() {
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
