import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/screens/login_screen.dart';
import 'package:trailtrack/widgets/log_in_sheet.dart';

import '../helpers/fake_auth.dart';
import '../helpers/large_text.dart';

/// Shows a page whose button opens the login sheet and keeps its answer.
Future<List<bool>> _openSheet(WidgetTester tester) async {
  final answers = <bool>[];
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => answers.add(
                await LogInSheet.show(
                  context,
                  title: 'Log in to report conditions',
                  message:
                      'Reports come from logged-in walkers, so others can '
                      'trust them. You can still read every report without '
                      'an account.',
                ),
              ),
              child: const Text('Report'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Report'));
  await tester.pumpAndSettle();
  return answers;
}

void main() {
  testWidgets('the login sheet fits with text at 200% and can be declined', (
    tester,
  ) async {
    useLargeText(tester, scale: 2);
    final answers = await _openSheet(tester);

    expect(find.text('Log in to report conditions'), findsOneWidget);
    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(answers, [false]);
    expect(find.text('Log in to report conditions'), findsNothing);
  });

  testWidgets('choosing Log in on the sheet opens the login screen', (
    tester,
  ) async {
    useLargeText(tester, scale: 2);
    await _openSheet(tester);

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
