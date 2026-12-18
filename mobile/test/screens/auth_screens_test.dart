import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/screens/login_screen.dart';
import 'package:trailtrack/screens/register_screen.dart';
import 'package:trailtrack/services/auth_api.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/large_text.dart';

/// Opens [screen] on top of a home page, as the map would.
Future<void> _open(
  WidgetTester tester,
  Widget screen,
  AuthViewModel auth,
) async {
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => screen)),
              child: const Text('Home'),
            ),
          ),
        ),
      ),
      auth: auth,
    ),
  );
  await tester.tap(find.text('Home'));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('log in checks the fields before contacting the server', (
    tester,
  ) async {
    final api = FakeAuthApi();
    await _open(
      tester,
      const LoginScreen(),
      AuthViewModel(api: api, store: InMemorySessionStore()),
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets('logging in returns to the previous screen, signed in', (
    tester,
  ) async {
    final auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(),
    );
    await _open(tester, const LoginScreen(), auth);

    await tester.enterText(_field('Email'), 'hiker@example.com');
    await tester.enterText(_field('Password'), 'correct horse');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    expect(auth.isLoggedIn, isTrue);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('the login screen scrolls to every button with text at 200%', (
    tester,
  ) async {
    useLargeText(tester, scale: 2);
    await _open(
      tester,
      const LoginScreen(),
      AuthViewModel(api: FakeAuthApi(), store: InMemorySessionStore()),
    );

    await tester.scrollUntilVisible(
      find.text('Continue as guest'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a wrong email or password is shown on the login screen', (
    tester,
  ) async {
    final auth = AuthViewModel(
      api: FakeAuthApi(
        error: const AuthApiException('Email or password is incorrect'),
      ),
      store: InMemorySessionStore(),
    );
    await _open(tester, const LoginScreen(), auth);

    await tester.enterText(_field('Email'), 'hiker@example.com');
    await tester.enterText(_field('Password'), 'wrong horse');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    expect(find.text('Email or password is incorrect'), findsOneWidget);
    expect(auth.isLoggedIn, isFalse);
  });

  testWidgets('register needs a password of at least 8 characters', (
    tester,
  ) async {
    final api = FakeAuthApi();
    await _open(
      tester,
      const RegisterScreen(),
      AuthViewModel(api: api, store: InMemorySessionStore()),
    );

    await tester.enterText(_field('Display name'), 'Markus');
    await tester.enterText(_field('Email'), 'hiker@example.com');
    await tester.enterText(_field('Password'), 'short');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();

    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets('an email that is already registered is shown under the field', (
    tester,
  ) async {
    final api = FakeAuthApi(
      error: const AuthApiException(
        'An account with this email already exists',
        fieldErrors: {'email': 'An account with this email already exists'},
      ),
    );
    final auth = AuthViewModel(api: api, store: InMemorySessionStore());
    await _open(tester, const RegisterScreen(), auth);

    await tester.enterText(_field('Display name'), 'Markus');
    await tester.enterText(_field('Email'), 'hiker@example.com');
    await tester.enterText(_field('Password'), 'correct horse');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(
      find.text('An account with this email already exists'),
      findsOneWidget,
    );

    // Correcting the field clears the message, so the form can be sent again.
    api.error = null;
    await tester.enterText(_field('Email'), 'other@example.com');
    // The message fades into the field's helper text.
    await tester.pumpAndSettle();
    expect(
      find.text('An account with this email already exists'),
      findsNothing,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(auth.isLoggedIn, isTrue);
  });

  testWidgets('creating an account returns to the previous screen, signed in', (
    tester,
  ) async {
    final auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(),
    );
    await _open(tester, const RegisterScreen(), auth);

    await tester.enterText(_field('Display name'), 'Markus');
    await tester.enterText(_field('Email'), 'hiker@example.com');
    await tester.enterText(_field('Password'), 'correct horse');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(auth.isLoggedIn, isTrue);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('creating an account from the login screen closes both', (
    tester,
  ) async {
    final auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(),
    );
    await _open(tester, const LoginScreen(), auth);

    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Display name'), 'Markus');
    await tester.enterText(_field('Email'), 'hiker@example.com');
    await tester.enterText(_field('Password'), 'correct horse');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(auth.isLoggedIn, isTrue);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Continue as guest'), findsNothing);
  });

  testWidgets('"Log in" on the sign-up screen opens the login screen when it '
      'was not opened from there', (tester) async {
    final auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(),
    );
    await _open(tester, const RegisterScreen(), auth);

    await tester.tap(find.text('Already have an account? Log in'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(RegisterScreen), findsNothing);

    // Back from there goes to the screen sign-up was opened from.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });
}
