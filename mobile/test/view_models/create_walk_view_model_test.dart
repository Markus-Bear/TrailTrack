import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trailtrack/services/walk_api.dart';
import 'package:trailtrack/models/new_walk.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/create_walk_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_walks.dart';

void main() {
  late FakeWalkApi api;
  late AuthViewModel auth;
  late CreateWalkViewModel model;
  final walk = NewWalk(
    trailId: 9,
    title: 'Sunday loop',
    description: '',
    scheduledAt: DateTime.utc(2027, 7, 3, 9),
    meetingPoint: '',
  );

  setUp(() async {
    api = FakeWalkApi();
    auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(testSession()),
    );
    await auth.restore();
    model = CreateWalkViewModel(api: api, auth: auth);
  });

  test(
    'an unreadable creation response preserves the original walk reference',
    () async {
      final sent = <Map<String, dynamic>>[];
      final service = WalkApi(
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sent.add(body);
          if (sent.length == 1) return http.Response('', 201);
          return http.Response(
            jsonEncode({
              ...body,
              'id': 43,
              'going': 1,
              'interested': 0,
              'trailName': 'Loop',
              'organiserName': 'Hiker',
            }),
            200,
          );
        }),
      );
      final form = CreateWalkViewModel(api: service, auth: auth);
      expect(await form.create(walk), isNull);
      expect(form.busy, isFalse);
      expect(form.loginNeeded, isFalse);
      expect(form.mayExist, isTrue);
      expect(form.error, contains('may already have been created'));
      expect((await form.create(walk))?.id, 43);
      expect(form.error, isNull);
      expect(sent, hasLength(2));
      expect(sent.first['clientRef'], isNotEmpty);
      expect(sent.last, sent.first);
    },
  );

  test('a walk sent again after a lost reply keeps its reference', () async {
    api.refusal = const ApiException('unreachable');
    expect(await model.create(walk), isNull);
    expect(model.error, contains('will not make a second one'));
    expect(model.mayExist, isTrue);

    api.refusal = null;
    expect((await model.create(walk))!.title, 'Sunday loop');
    expect(model.error, isNull);
    expect(api.clientRefs.first, api.clientRefs.last);
    expect(
      CreateWalkViewModel(api: api, auth: auth).create(walk),
      completion(isNotNull),
    );
    expect(api.clientRefs.toSet(), hasLength(2));
  });

  test('rejected fields are reported until the form changes', () async {
    api.refusal = const ApiException(
      'Some fields are invalid',
      statusCode: 400,
      fieldErrors: {'scheduledAt': 'The walk must be in the future'},
    );
    await model.create(walk);
    expect(model.fieldErrors, contains('scheduledAt'));
    expect(model.mayExist, isFalse);

    model.clearErrors();
    expect(model.fieldErrors, isEmpty);
    expect(model.error, isNull);
  });

  test('after an expired login the same user can carry on', () async {
    api.refusal = const ApiException('expired', statusCode: 401);
    await model.create(walk);
    expect(model.loginNeeded, isTrue);
    expect(auth.isLoggedIn, isFalse);

    // Changing the form does not bring back the button to send it.
    model.clearErrors();
    expect(model.loginNeeded, isTrue);

    await auth.login(email: 'hiker@example.com', password: 'correct horse');
    model.clearErrors();
    expect(model.loginNeeded, isFalse);
    expect(model.belongsToUser, isTrue);
  });
}
