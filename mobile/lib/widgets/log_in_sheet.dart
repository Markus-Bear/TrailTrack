import 'package:flutter/material.dart';

import '../screens/login_screen.dart';

/// Tells a guest why something needs an account and offers to log in.
class LogInSheet extends StatelessWidget {
  const LogInSheet._({required this.title, required this.message});

  final String title;
  final String message;

  /// Shows the sheet, then the login screen if the guest wants to log in.
  ///
  /// @param title what they need to log in for
  /// @param message why and what they can do without an account
  /// @return whether they are now logged in
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    final wantsToLogIn = await showModalBottomSheet<bool>(
      context: context,
      // Lets the sheet grow past half the screen when the text is large.
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => LogInSheet._(title: title, message: message),
    );
    if (wantsToLogIn != true || !context.mounted) return false;
    return LoginScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: text.titleMedium),
            const SizedBox(height: 8),
            Text(message, style: text.bodyMedium),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Log in'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}
