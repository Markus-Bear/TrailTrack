import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Scrolls the page to its end and checks that [last] stays above the phone's
/// three navigation buttons.
Future<void> expectAboveNavigationButtons(
  WidgetTester tester,
  Finder last,
) async {
  const height = 48.0;
  tester.view.padding = FakeViewPadding(
    bottom: height * tester.view.devicePixelRatio,
  );
  addTearDown(tester.view.resetPadding);
  await tester.pumpAndSettle();
  await tester.fling(find.byType(ListView), const Offset(0, -3000), 5000);
  await tester.pumpAndSettle();

  final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(screen - height));
}
