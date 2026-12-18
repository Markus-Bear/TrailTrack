import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shows the test on a narrow phone with large text, 130% unless [scale] is
/// given. Anything that does not fit then fails the test.
void useLargeText(WidgetTester tester, {double scale = 1.3}) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
