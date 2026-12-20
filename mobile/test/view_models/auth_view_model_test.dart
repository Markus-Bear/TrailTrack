import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/auth_api.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';

void main() {
  test('a failed read starts as a guest and can be retried', () async {
    final store = FailingSessionStore(testSession())..failRead = true;
    final auth = AuthViewModel(api: FakeAuthApi(), store: store);
    await auth.restore();
    expect(auth.isLoggedIn, isFalse);
    expect(auth.sessionWarning, contains('Could not read'));
    store.failRead = false;
    await auth.retryStorage();
    expect(auth.isLoggedIn, isTrue);
    expect(auth.sessionWarning, isNull);
  });

  test(
    'a failed write removes a partial login and allows another attempt',
    () async {
      final store = FailingSessionStore()..failWrite = true;
      final auth = AuthViewModel(api: FakeAuthApi(), store: store);
      expect(await auth.login(email: 'a', password: 'pw'), isFalse);
      expect(auth.error, contains('Could not save'));
      expect(auth.isLoggedIn, isFalse);
      expect(store.saved, isNull);
      store.failWrite = false;
      expect(await auth.login(email: 'a', password: 'pw'), isTrue);
    },
  );

  test('a failed logout hides the account until deletion is retried', () async {
    final store = FailingSessionStore(testSession())..failClear = true;
    final auth = AuthViewModel(api: FakeAuthApi(), store: store);
    await auth.restore();
    await auth.logout();
    expect(auth.accessToken, isNull);
    expect(auth.user, isNull);
    expect(auth.sessionWarning, contains('Log out incomplete'));
    expect(store.saved, isNotNull);
    await auth.restore();
    expect(auth.isLoggedIn, isFalse);
    store.failClear = false;
    await auth.retryStorage();
    expect(auth.sessionWarning, isNull);
    final restarted = AuthViewModel(api: FakeAuthApi(), store: store);
    await restarted.restore();
    expect(restarted.isLoggedIn, isFalse);
  });

  test('logging in signs the user in and saves the session', () async {
    final store = InMemorySessionStore();
    final auth = AuthViewModel(api: FakeAuthApi(), store: store);

    final ok = await auth.login(email: ' hiker@example.com ', password: 'pw');

    expect(ok, isTrue);
    expect(auth.isLoggedIn, isTrue);
    expect(auth.user?.displayName, 'Markus');
    expect(auth.accessToken, 'signed-token');
    expect(store.saved, isNotNull);
  });

  test(
    'a failed login keeps the user a guest and exposes the errors',
    () async {
      final auth = AuthViewModel(
        api: FakeAuthApi(
          error: const AuthApiException(
            'Some fields are invalid',
            fieldErrors: {'email': 'Email is not valid'},
          ),
        ),
        store: InMemorySessionStore(),
      );

      final ok = await auth.login(email: 'x', password: 'pw');

      expect(ok, isFalse);
      expect(auth.isLoggedIn, isFalse);
      expect(auth.error, 'Some fields are invalid');
      expect(auth.fieldErrors['email'], 'Email is not valid');
      expect(auth.busy, isFalse);
    },
  );

  test('registering signs the new user in', () async {
    final api = FakeAuthApi();
    final auth = AuthViewModel(api: api, store: InMemorySessionStore());

    final ok = await auth.register(
      displayName: ' Markus ',
      email: 'hiker@example.com',
      password: 'correct horse',
    );

    expect(ok, isTrue);
    expect(auth.isLoggedIn, isTrue);
    expect(api.calls.single, 'register Markus hiker@example.com');
  });

  test('logging out forgets the saved session', () async {
    final store = InMemorySessionStore(testSession());
    final auth = AuthViewModel(api: FakeAuthApi(), store: store);
    await auth.restore();

    await auth.logout();

    expect(auth.isLoggedIn, isFalse);
    expect(store.saved, isNull);
  });

  test(
    'logging out shows the guest before the saved session is cleared',
    () async {
      final store = _SlowSessionStore(testSession());
      final auth = AuthViewModel(api: FakeAuthApi(), store: store);
      await auth.restore();
      var notified = false;
      auth.addListener(() => notified = auth.isLoggedIn == false);

      final done = auth.logout();
      await Future<void>.delayed(Duration.zero);

      expect(notified, isTrue);
      expect(auth.isLoggedIn, isFalse);
      expect(store.saved, isNotNull);

      store.clearing.complete();
      await done;
      expect(store.saved, isNull);
    },
  );

  test('a saved session is restored on start until it expires', () async {
    final issued = DateTime(2026, 10, 19, 9);
    final session = testSession(issuedAt: issued);

    final dayLater = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(session),
      clock: () => issued.add(const Duration(days: 1)),
    );
    await dayLater.restore();
    expect(dayLater.isLoggedIn, isTrue);

    final store = InMemorySessionStore(session);
    final weekLater = AuthViewModel(
      api: FakeAuthApi(),
      store: store,
      clock: () => issued.add(const Duration(days: 8)),
    );
    await weekLater.restore();
    expect(weekLater.isLoggedIn, isFalse);
    expect(store.saved, isNull);
  });

  group('with a login the backend no longer accepts', () {
    const refused = ApiException('expired', statusCode: 401);
    late InMemorySessionStore store;
    late AuthViewModel auth;

    setUp(() async {
      store = InMemorySessionStore(testSession());
      auth = AuthViewModel(api: FakeAuthApi(), store: store);
      await auth.restore();
    });

    test('a page guests can read is read again as a guest', () async {
      final tokens = <String?>[];

      final answer = await auth.asUserOrGuest((token) async {
        tokens.add(token);
        if (token != null) throw refused;
        return 'the page';
      });

      expect(answer, 'the page');
      expect(tokens, ['signed-token', null]);
      expect(auth.isLoggedIn, isFalse);
      expect(store.saved, isNull);
    });

    test('a request that needs a login fails and logs the user out', () async {
      await expectLater(
        auth.asUser((_) async => throw refused),
        throwsA(refused),
      );
      expect(auth.isLoggedIn, isFalse);
    });

    test('other errors do not log the user out', () async {
      const full = ApiException('This walk is full', statusCode: 409);

      await expectLater(auth.asUser((_) async => throw full), throwsA(full));
      await expectLater(
        auth.asUserOrGuest((_) async => throw full),
        throwsA(full),
      );
      expect(auth.isLoggedIn, isTrue);
    });
  });

  test('a guest is not sent to the backend where a login is needed', () async {
    final auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(),
    );
    var sent = false;

    await expectLater(
      auth.asUser((_) async => sent = true),
      throwsA(
        isA<ApiException>().having((e) => e.loginNeeded, 'loginNeeded', true),
      ),
    );
    expect(sent, isFalse);
  });
}

/// Clears the saved session only once [clearing] completes, like slow secure
/// storage.
class _SlowSessionStore extends InMemorySessionStore {
  _SlowSessionStore(super.saved);

  final clearing = Completer<void>();

  @override
  Future<void> clear() async {
    await clearing.future;
    saved = null;
  }
}
