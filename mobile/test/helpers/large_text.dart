import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shows the test on a narrow phone with text at 130%. Anything that does not
/// fit then fails the test.
void useLargeText(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
