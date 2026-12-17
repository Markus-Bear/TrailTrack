import 'package:flutter/material.dart';

/// An icon on a pale green circle.
class IconCircle extends StatelessWidget {
  const IconCircle(this.icon, {super.key, this.size = 44, this.iconSize = 24});

  final IconData icon;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colours.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: iconSize, color: colours.primary),
    );
  }
}
