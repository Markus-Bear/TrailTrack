import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/auth_session.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/report_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_report_api.dart';
import '../helpers/fake_search.dart';
import '../helpers/fake_waiting_reports.dart';

Future<AuthViewModel> _loggedIn([InMemorySessionStore? store]) async {
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: store ?? InMemorySessionStore(testSession()),
  );
  await auth.restore();
  return auth;
}

/// The form for one trail, opened by the test hiker unless [auth] is given.
Future<ReportViewModel> _model({
  required FakeReportApi api,
  AuthViewModel? auth,
  LocationService? location,
  InMemoryReportQueue? queue,
}) async {
  final login = auth ?? await _loggedIn();
  return ReportViewModel(
    api: api,
    auth: login,
    waiting: waitingReports(login, queue: queue),
    trailId: 9,
    trailName: 'Glenbarrow - Waterfall Loop',
    location: location,
  );
}

/// Fills in everything a report of a problem needs.
void _fillIn(ReportViewModel model, {ConditionType type = ConditionType.mud}) =>
    model
      ..selectCondition(type)
      ..selectSeverity(Severity.moderate)
      ..chooseWholeTrail();

void main() {
  test('a location exception restores manual choices and retry', () async {
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer();
    final model = await _model(api: FakeReportApi(), location: location)
      ..selectCondition(ConditionType.closure);
    final request = model.useMyLocation();
    expect(model.waitingForLocation, isTrue);
    location.hold!.completeError(Exception('permission check failed'));
    expect(await request, isNull);
    expect(model.waitingForLocation, isFalse);
    expect(model.locationError, contains('Pick the place on the map'));
    model.chooseWholeTrail();
    expect(model.canSubmit, isTrue);
    model.clearLocation();
    location.hold = null;
    expect((await model.useMyLocation())?.position, glenbarrowCarPark);
    expect(location.allowedLastKnown, isFalse);
    expect(location.askedPrecise, isTrue);
  });

  test('nothing is chosen for the user, and a report waits for each '
      'answer', () async {
    final api = FakeReportApi();
    final model = await _model(api: api);

    expect(model.isEmpty, isTrue);
    expect(model.missing, ['what you found', 'where it is']);
    model.selectCondition(ConditionType.mud);
    expect(model.severity, isNull);
    expect(model.missing, ['how bad it is', 'where it is']);
    model.selectSeverity(Severity.low);
    expect(model.wholeTrail, isFalse);
    expect(model.missing, ['where it is']);
    expect(model.canSubmit, isFalse);
    expect(await model.submit(), isNull);
    expect(api.sent, isEmpty);

    model.chooseWholeTrail();
    expect(model.missing, isEmpty);
    expect(model.canSubmit, isTrue);
  });

  test('only Other needs a note', () async {
    final model = await _model(api: FakeReportApi());
    _fillIn(model, type: ConditionType.other);

    expect(model.missing, ['a note']);
    model.setNote('  ');
    expect(model.canSubmit, isFalse);
    model.setNote('Broken stile');
    expect(model.canSubmit, isTrue);

    model
      ..setNote('')
      ..selectCondition(ConditionType.livestock);
    expect(model.canSubmit, isTrue);
  });

  test('the location is left out for Clear and comes back with a '
      'problem', () async {
    final api = FakeReportApi(
      errors: [
        const ApiException(
          'The report could not be sent. Please try again.',
          statusCode: 503,
        ),
      ],
    );
    final model = await _model(api: api)
      ..selectCondition(ConditionType.mud)
      ..selectSeverity(Severity.high)
      ..setLocation(glenbarrowCarPark)
      ..selectCondition(ConditionType.clear);

    expect(model.needsLocation, isFalse);
    expect(model.missing, isEmpty);
    await model.submit();
    expect(api.sent.last['location'], isNull);
    expect(api.sent.last['severity'], isNull);

    model.selectCondition(ConditionType.mud);
    await model.submit();
    expect(api.sent.last['location'], glenbarrowCarPark);
    expect(api.sent.last['severity'], Severity.high);
  });

  test('a report that got no clear answer may exist', () async {
    final model = await _model(
      api: FakeReportApi(
        errors: [
          const ApiException('Too many reports', statusCode: 429),
          const ApiException(
            'The report could not be sent. Please try again.',
            statusCode: 503,
          ),
        ],
      ),
    );
    _fillIn(model);

    await model.submit();
    expect(model.mayExist, isFalse);
    await model.submit();
    expect(model.mayExist, isTrue);
  });

  test(
    'sends the chosen condition, severity and note with the token',
    () async {
      final api = FakeReportApi();
      final model = await _model(api: api);
      model
        ..selectCondition(ConditionType.fallenTree)
        ..selectSeverity(Severity.high)
        ..chooseWholeTrail()
        ..setNote('Across the path');

      final report = await model.submit();

      expect(report, isNotNull);
      expect(api.sent.single['trailId'], 9);
      expect(api.sent.single['token'], 'signed-token');
      expect(api.sent.single['conditionType'], ConditionType.fallenTree);
      expect(api.sent.single['severity'], Severity.high);
      expect(api.sent.single['note'], 'Across the path');
    },
  );

  test('clear and closure reports are not asked how bad it is and send no '
      'severity', () async {
    final api = FakeReportApi();
    final model = await _model(api: api);

    model.selectCondition(ConditionType.clear);
    expect(model.needsSeverity, isFalse);
    await model.submit();
    expect(api.sent.single['severity'], isNull);

    model.selectCondition(ConditionType.closure);
    expect(model.needsSeverity, isFalse);
    expect(model.needsLocation, isTrue);
  });

  test('a retry after a server error reuses the same clientRef', () async {
    final api = FakeReportApi(
      errors: [
        const ApiException(
          'The report could not be sent. Please try again.',
          statusCode: 503,
        ),
      ],
    );
    final model = await _model(api: api);
    _fillIn(model);

    expect(await model.submit(), isNull);
    expect(model.error, 'The report could not be sent. Please try again.');
    expect(await model.submit(), isNotNull);

    expect(api.sent, hasLength(2));
    expect(api.sent[0]['clientRef'], api.sent[1]['clientRef']);
  });

  test('Use my location finds a fresh, precise position, which is sent only '
      'once confirmed', () async {
    final api = FakeReportApi();
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark),
    );
    final model = await _model(api: api, location: location);

    model
      ..selectCondition(ConditionType.fallenTree)
      ..selectSeverity(Severity.high);
    final found = await model.useMyLocation();

    // An old position would put the pin in the wrong place.
    expect(location.allowedLastKnown, isFalse);
    expect(location.askedPrecise, isTrue);
    expect(found?.position, glenbarrowCarPark);
    expect(model.location, isNull);
    expect(model.canSubmit, isFalse);

    model.setLocation(found!.position);
    await model.submit();
    expect(api.sent.single['location'], glenbarrowCarPark);
  });

  test('when the position is unavailable the reason is shown and the other '
      'answers work', () async {
    final model = await _model(
      api: FakeReportApi(),
      location: FakeLocationService(
        const LocationUnavailable('Location permission was not given.'),
      ),
    );

    await model.useMyLocation();

    expect(model.location, isNull);
    expect(
      model.locationError,
      'Location permission was not given. '
      'Pick the place on the map or choose "Whole trail or not sure".',
    );
    expect(model.locating, isFalse);
    expect(model.wholeTrail, isFalse);

    model.chooseWholeTrail();
    expect(model.wholeTrail, isTrue);
    expect(model.locationError, isNull);
    model.setLocation(glenbarrowCarPark);
    expect(model.location, glenbarrowCarPark);
    expect(model.wholeTrail, isFalse);
  });

  test('a report changed after a lost reply is sent as a new one', () async {
    const lost = ApiException(
      'The report could not be sent. Please try again.',
      statusCode: 503,
    );
    final api = FakeReportApi(errors: [lost, lost, lost, lost, lost]);
    final model = await _model(api: api);
    _fillIn(model);

    model.setNote('By the bridge');
    await model.submit();
    model.selectSeverity(Severity.high);
    await model.submit();
    model.setNote('By the second bridge');
    await model.submit();
    model.setLocation(glenbarrowCarPark);
    await model.submit();
    model.selectCondition(ConditionType.flooding);
    await model.submit();

    expect({for (final report in api.sent) report['clientRef']}, hasLength(5));
  });

  test('changing a report back, or only its spaces, keeps the first '
      'clientRef', () async {
    const lost = ApiException(
      'The report could not be sent. Please try again.',
      statusCode: 503,
    );
    final api = FakeReportApi(errors: [lost, lost]);
    final model = await _model(api: api);
    _fillIn(model);

    model.setNote('By the bridge');
    await model.submit();
    model.selectCondition(ConditionType.flooding);
    await model.submit();
    model
      ..selectCondition(ConditionType.mud)
      ..setNote(' By the bridge ');
    await model.submit();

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
      final model = await _model(api: api, auth: auth);
      _fillIn(model);

      final sending = model.submit();
      await auth.login(email: 'hiker@example.com', password: 'correct horse');
      api.hold!.complete();
      await sending;

      expect(api.sent.single['token'], 'old-token');
      expect(auth.accessToken, 'signed-token');
    },
  );

  test('a form closed while sending or locating gets no updates', () async {
    final api = FakeReportApi()..hold = Completer();
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer();
    final model = await _model(api: api, location: location);
    _fillIn(model);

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
    final model = await _model(api: api, location: location);
    model
      ..selectCondition(ConditionType.mud)
      ..selectSeverity(Severity.low);

    final locating = model.useMyLocation();
    expect(model.canSubmit, isFalse);
    expect(await model.submit(), isNull);
    expect(api.sent, isEmpty);
    // A clear report does not wait for a position it would not use.
    model.selectCondition(ConditionType.clear);
    expect(model.canSubmit, isTrue);
    model.selectCondition(ConditionType.mud);

    location.hold!.complete();
    model.setLocation((await locating)!.position);
    expect(model.canSubmit, isTrue);
    await model.submit();
    expect(api.sent.single['location'], glenbarrowCarPark);

    // A position found once the report is clear is not needed.
    model.selectCondition(ConditionType.clear);
    expect(await model.useMyLocation(), isNull);
  });

  test('without a connection the report is saved with what was filled in and '
      'when it was made', () async {
    final api = FakeReportApi(errors: [const ApiException('No connection')]);
    final queue = InMemoryReportQueue();
    final model = await _model(api: api, queue: queue);
    _fillIn(model);
    model
      ..setLocation(glenbarrowCarPark)
      ..setNote(' By the bridge ');
    final before = DateTime.now();

    expect(await model.submit(), isNull);

    expect(model.savedForLater, isTrue);
    expect(model.error, isNull);
    final saved = queue.saved.values.single;
    expect(saved.clientRef, api.sent.single['clientRef']);
    expect(saved.userId, 5);
    expect(saved.trailId, 9);
    expect(saved.trailName, 'Glenbarrow - Waterfall Loop');
    expect(saved.summary, 'Mud, moderate');
    expect(saved.note, 'By the bridge');
    expect(saved.location, glenbarrowCarPark);
    expect(saved.madeAt.isBefore(before), isFalse);
  });

  test('a report the phone cannot save stays on the form', () async {
    final model = await _model(
      api: FakeReportApi(errors: [const ApiException('No connection')]),
      queue: InMemoryReportQueue()..broken = true,
    );
    _fillIn(model);

    await model.submit();

    expect(model.savedForLater, isFalse);
    expect(model.error, 'No connection');
    expect(model.canSubmit, isTrue);
  });
}
