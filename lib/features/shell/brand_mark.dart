import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Square logo tile.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36, this.onDark = false});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onDark ? Colors.white : c.primary,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(
        Icons.local_taxi_rounded,
        size: size * 0.56,
        color: onDark ? const Color(0xFF0B2942) : c.onPrimary,
      ),
    );
  }
}
