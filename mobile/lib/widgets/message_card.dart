import 'package:flutter/material.dart';

import 'icon_circle.dart';

/// Fills an empty list with a large icon, why it is empty and what to do next.
class MessageCard extends StatelessWidget {
  const MessageCard({
    super.key,
    required this.icon,
    required this.title,
    this.iconSize = 52,
    this.advice,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final double iconSize;
  final String title;
  final String? advice;

  /// The label of the button below, or null for none.
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: IconCircle(icon, size: 120, iconSize: iconSize)),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: text.titleMedium),
            if (advice != null) ...[
              const SizedBox(height: 6),
              Text(advice!, textAlign: TextAlign.center, style: text.bodyLarge),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}
