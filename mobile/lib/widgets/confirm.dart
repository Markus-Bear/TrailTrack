import 'package:flutter/material.dart';

/// Asks the user to confirm something that cannot be undone.
///
/// @param no the button that changes nothing
/// @param yes the button to go ahead
/// @return whether they chose [yes]; closing the question counts as [no]
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String no,
  required String yes,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(no),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;
