import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/main.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_waiting_reports.dart';

Future<void> _openApp(WidgetTester tester, {bool loggedIn = false}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: InMemorySessionStore(loggedIn ? testSession() : null),
  );
  await auth.restore();
  await tester.pumpWidget(
    TrailTrackApp(auth: auth, waiting: waitingReports(auth)),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

/// Types [text] in [field] and makes room for the keyboard, as a phone does.
Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  tester.view.viewInsets = const FakeViewPadding(bottom: 990);
  await tester.pumpAndSettle(const Duration(milliseconds: 400));
}

/// Checks that a tap on [outside] and a drag starting on [field] each close
/// the keyboard and keep what was typed in [field].
Future<void> _expectKeyboardCloses(
  WidgetTester tester, {
  required Finder field,
  required Finder outside,
}) async {
  bool keyboardOpen() => tester.testTextInput.isVisible;
  for (final close in [
    () => tester.tap(outside),
    () => tester.drag(field, const Offset(0, -100)),
  ]) {
    await _type(tester, field, 'Glen');
    expect(keyboardOpen(), isTrue);
    await close();
    await tester.pumpAndSettle();
    expect(keyboardOpen(), isFalse);
    // The drag can move the box out of view.
    expect(find.text('Glen', skipOffstage: false), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('a tap outside or a drag closes the keyboard in Search', (
    tester,
  ) async {
    await _openApp(tester);
    await _tapTab(tester, 'Search');
    await _expectKeyboardCloses(
      tester,
      field: find.byType(TextField).hitTestable(),
      outside: find.text('Search trails'),
    );
  });

  testWidgets('clearing the search keeps the keyboard open', (tester) async {
    await _openApp(tester);
    await _tapTab(tester, 'Search');
    await tester.enterText(find.byType(TextField).hitTestable(), 'Glen');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a tap outside or a drag closes the keyboard when creating a '
      'walk', (tester) async {
    await _openApp(tester, loggedIn: true);
    await _tapTab(tester, 'Walks');
    await tester.tap(find.text('Create walk'));
    await tester.pumpAndSettle();
    await _expectKeyboardCloses(
      tester,
      field: find.widgetWithText(TextFormField, 'Title'),
      outside: find.text('Create walk').first,
    );
  });

  testWidgets('dragging through a long description keeps the keyboard open', (
    tester,
  ) async {
    await _openApp(tester, loggedIn: true);
    await _tapTab(tester, 'Walks');
    await tester.tap(find.text('Create walk'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextFormField, 'Description (optional)');
    await _type(tester, field, List.filled(12, 'Bring boots').join('\n'));
    final text = tester
        .state<ScrollableState>(
          find.descendant(of: field, matching: find.byType(Scrollable)),
        )
        .position;
    final before = text.pixels;

    await tester.drag(field, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(text.pixels, lessThan(before));
    expect(tester.testTextInput.isVisible, isTrue);
  });

  for (final button in ['Log in', 'Create account']) {
    testWidgets('a tap outside or a drag closes the keyboard on "$button", '
        'but moving to the next box does not', (tester) async {
      await _openApp(tester);
      await _tapTab(tester, 'Profile');
      await tester.tap(find.text(button).hitTestable());
      await tester.pumpAndSettle();
      final email = find.widgetWithText(TextFormField, 'Email');
      await _expectKeyboardCloses(
        tester,
        field: email,
        outside: find.descendant(
          of: find.byType(AppBar),
          matching: find.text(button),
        ),
      );
      await tester.tap(email);
      await tester.pump();
      await tester.tap(find.widgetWithText(TextFormField, 'Password'));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
    });
  }
}
