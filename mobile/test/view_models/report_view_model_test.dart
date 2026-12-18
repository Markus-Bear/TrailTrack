import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/app_user.dart';
import 'package:trailtrack/models/auth_session.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/report_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_report_api.dart';
import '../helpers/fake_search.dart';

Future<AuthViewModel> _loggedIn([InMemorySessionStore? store]) async {
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: store ?? InMemorySessionStore(testSession()),
  );
  await auth.restore();
  return auth;
}

void main() {
  test('nothing can be sent until a condition is chosen', () async {
    final model = ReportViewModel(
      api: FakeReportApi(),
      auth: await _loggedIn(),
      trailId: 9,
    );

    expect(model.canSubmit, isFalse);
    model.selectCondition(ConditionType.mud);
    expect(model.canSubmit, isTrue);
    expect(model.severity, Severity.moderate);
  });

  test(
    'sends the chosen condition, severity and note with the token',
    () async {
      final api = FakeReportApi();
      final model = ReportViewModel(
        api: api,
        auth: await _loggedIn(),
        trailId: 9,
      );
      model
        ..selectCondition(ConditionType.fallenTree)
        ..selectSeverity(Severity.high);

      final report = await model.submit(note: 'Across the path');

      expect(report, isNotNull);
      expect(api.sent.single['trailId'], 9);
      expect(api.sent.single['token'], 'signed-token');
      expect(api.sent.single['conditionType'], ConditionType.fallenTree);
      expect(api.sent.single['severity'], Severity.high);
    },
  );

  test(
    'a clear report has no severity and hides the severity choice',
    () async {
      final api = FakeReportApi();
      final model = ReportViewModel(
        api: api,
        auth: await _loggedIn(),
        trailId: 9,
      );

      model.selectCondition(ConditionType.clear);
      expect(model.needsSeverity, isFalse);
      await model.submit();

      expect(api.sent.single['severity'], isNull);
    },
  );

  test('the location is left out for Clear and comes back with a '
      'problem', () async {
    final api = FakeReportApi();
    final model = ReportViewModel(api: api, auth: await _loggedIn(), trailId: 9)
      ..setLocation(glenbarrowCarPark)
      ..selectCondition(ConditionType.clear);

    expect(model.needsLocation, isFalse);
    await model.submit();
    expect(api.sent.last['location'], isNull);

    model.selectCondition(ConditionType.mud);
    await model.submit();
    expect(api.sent.last['location'], glenbarrowCarPark);
  });

  test(
    'a retry after a dropped connection reuses the same clientRef',
    () async {
      final api = FakeReportApi(
        errors: [const ApiException('No connection, try again.')],
      );
      final model = ReportViewModel(
        api: api,
        auth: await _loggedIn(),
        trailId: 9,
      )..selectCondition(ConditionType.mud);

      expect(await model.submit(), isNull);
      expect(model.error, 'No connection, try again.');
      expect(await model.submit(), isNotNull);

      expect(api.sent, hasLength(2));
      expect(api.sent[0]['clientRef'], api.sent[1]['clientRef']);
    },
  );

  test('an expired login logs the user out and asks them to log in', () async {
    final store = InMemorySessionStore(testSession());
    final auth = await _loggedIn(store);
    final model = ReportViewModel(
      api: FakeReportApi(
        errors: [const ApiException('expired', statusCode: 401)],
      ),
      auth: auth,
      trailId: 9,
    )..selectCondition(ConditionType.mud);

    await model.submit();

    expect(model.sessionExpired, isTrue);
    expect(auth.isLoggedIn, isFalse);
    expect(store.saved, isNull);
  });

  test('Use my location adds the phone\'s position and sends it', () async {
    final api = FakeReportApi();
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark),
    );
    final model = ReportViewModel(
      api: api,
      auth: await _loggedIn(),
      trailId: 9,
      location: location,
    );

    await model.useMyLocation();
    model.selectCondition(ConditionType.fallenTree);
    await model.submit();

    // An old position would put the pin in the wrong place.
    expect(location.allowedLastKnown, isFalse);
    expect(model.location, glenbarrowCarPark);
    expect(api.sent.single['location'], glenbarrowCarPark);
  });

  test('when the position is unavailable the reason is shown', () async {
    final model = ReportViewModel(
      api: FakeReportApi(),
      auth: await _loggedIn(),
      trailId: 9,
      location: FakeLocationService(
        const LocationUnavailable('Location permission was not given.'),
      ),
    );

    await model.useMyLocation();

    expect(model.location, isNull);
    expect(
      model.locationError,
      'Location permission was not given. '
      'You can pick the place on the map instead.',
    );
    expect(model.locating, isFalse);
  });

  test(
    'a picked location can be removed, and the report is sent without one',
    () async {
      final api = FakeReportApi();
      final model = ReportViewModel(
        api: api,
        auth: await _loggedIn(),
        trailId: 9,
        location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
      );

      model.setLocation(const LatLng(53.12, -7.45));
      expect(model.location, const LatLng(53.12, -7.45));
      model.clearLocation();
      model.selectCondition(ConditionType.mud);
      await model.submit();

      expect(model.location, isNull);
      expect(api.sent.single['location'], isNull);
    },
  );

  test('a report changed after a lost reply is sent as a new one', () async {
    const lost = ApiException('No connection, try again.');
    final api = FakeReportApi(errors: [lost, lost, lost, lost, lost]);
    final model = ReportViewModel(api: api, auth: await _loggedIn(), trailId: 9)
      ..selectCondition(ConditionType.mud);

    await model.submit(note: 'By the bridge');
    model.selectSeverity(Severity.high);
    await model.submit(note: 'By the bridge');
    await model.submit(note: 'By the second bridge');
    model.setLocation(glenbarrowCarPark);
    await model.submit(note: 'By the second bridge');
    model.selectCondition(ConditionType.flooding);
    await model.submit(note: 'By the second bridge');

    expect({for (final report in api.sent) report['clientRef']}, hasLength(5));
  });

  test('changing a report back, or only its spaces, keeps the first '
      'clientRef', () async {
    const lost = ApiException('No connection, try again.');
    final api = FakeReportApi(errors: [lost, lost]);
    final model = ReportViewModel(api: api, auth: await _loggedIn(), trailId: 9)
      ..selectCondition(ConditionType.mud);

    await model.submit(note: 'By the bridge');
    model.selectCondition(ConditionType.flooding);
    await model.submit(note: 'By the bridge');
    model.selectCondition(ConditionType.mud);
    await model.submit(note: ' By the bridge ');

    final refs = [for (final report in api.sent) report['clientRef']];
    expect(refs[1], isNot(refs[0]));
    expect(refs[2], refs[0]);
  });

  test(
    'a report refused for an old login leaves a newer login alone',
    () async {
      final auth = await _loggedIn(
        InMemorySessionStore(
          AuthSession(
            accessToken: 'old-token',
            expiresAt: DateTime.now().add(const Duration(days: 1)),
            user: testSession().user,
          ),
        ),
      );
      final api = FakeReportApi(
        errors: [const ApiException('expired', statusCode: 401)],
      )..hold = Completer();
      final model = ReportViewModel(api: api, auth: auth, trailId: 9)
        ..selectCondition(ConditionType.mud);

      final sending = model.submit();
      await auth.login(email: 'hiker@example.com', password: 'correct horse');
      api.hold!.complete();
      await sending;

      expect(api.sent.single['token'], 'old-token');
      expect(auth.accessToken, 'signed-token');
    },
  );

  test('the form does not belong to somebody else who logs in', () async {
    final store = InMemorySessionStore(testSession());
    final auth = await _loggedIn(store);
    final model = ReportViewModel(api: FakeReportApi(), auth: auth, trailId: 9);
    expect(model.belongsToUser, isTrue);

    store.saved = AuthSession(
      accessToken: 'other-token',
      expiresAt: DateTime.now().add(const Duration(days: 7)),
      user: const AppUser(
        id: 6,
        displayName: 'Tom',
        email: 'tom@example.com',
        role: 'HIKER',
      ),
    );
    await auth.restore();

    expect(model.belongsToUser, isFalse);
  });

  test('a form closed while sending or locating gets no updates', () async {
    final api = FakeReportApi()..hold = Completer();
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer();
    final model = ReportViewModel(
      api: api,
      auth: await _loggedIn(),
      trailId: 9,
      location: location,
    )..selectCondition(ConditionType.mud);

    final sending = model.submit();
    final locating = model.useMyLocation();
    model.dispose();
    api.hold!.complete();
    location.hold!.complete();

    await expectLater(sending, completes);
    await expectLater(locating, completes);
  });

  test('nothing can be sent while the position is being found', () async {
    final api = FakeReportApi();
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer();
    final model = ReportViewModel(
      api: api,
      auth: await _loggedIn(),
      trailId: 9,
      location: location,
    )..selectCondition(ConditionType.mud);

    final locating = model.useMyLocation();
    expect(model.canSubmit, isFalse);
    expect(await model.submit(), isNull);
    expect(api.sent, isEmpty);

    location.hold!.complete();
    await locating;
    expect(model.canSubmit, isTrue);
    await model.submit();
    expect(api.sent.single['location'], glenbarrowCarPark);
  });
}
