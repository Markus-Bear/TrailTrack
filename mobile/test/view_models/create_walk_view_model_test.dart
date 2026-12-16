import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/app_user.dart';
import 'package:trailtrack/models/auth_session.dart';
import 'package:trailtrack/models/new_walk.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/create_walk_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_walks.dart';

void main() {
  late FakeWalkApi api;
  late InMemorySessionStore store;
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
    store = InMemorySessionStore(testSession());
    auth = AuthViewModel(api: FakeAuthApi(), store: store);
    await auth.restore();
    model = CreateWalkViewModel(api: api, auth: auth);
  });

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

  test('the form does not belong to somebody else who logs in', () async {
    await auth.logout();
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
}
