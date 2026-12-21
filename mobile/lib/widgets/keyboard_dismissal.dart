import 'package:flutter/material.dart';

/// Closes the keyboard when the user taps outside a text field or drags the
/// page, on every screen below it. By default Flutter leaves it open on phones.
class KeyboardDismissal extends StatelessWidget {
  const KeyboardDismissal({super.key, required this.child});

  final Widget child;

  static bool _inTextField(BuildContext? context) =>
      context?.findAncestorWidgetOfExactType<EditableText>() != null;

  /// Unlike [ScrollViewKeyboardDismissBehavior.onDrag], this also closes it on
  /// a page too short to scroll. Dragging through a long text leaves it open.
  bool _onScrollStart(ScrollStartNotification scroll) {
    final focus = FocusManager.instance.primaryFocus;
    if (scroll.dragDetails != null &&
        !_inTextField(scroll.context) &&
        _inTextField(focus?.context)) {
      focus?.unfocus();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: {
        EditableTextTapOutsideIntent:
            CallbackAction<EditableTextTapOutsideIntent>(
              onInvoke: (intent) {
                intent.focusNode.unfocus();
                return null;
              },
            ),
      },
      child: NotificationListener<ScrollStartNotification>(
        onNotification: _onScrollStart,
        child: child,
      ),
    );
  }
}
