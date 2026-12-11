import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';

/// Round photo with an initials fallback (also shown when the image fails).
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.url = '', this.size = 36});

  final String name;
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.primarySoft, shape: BoxShape.circle),
      child: Text(
        Fmt.initials(name),
        style: TextStyle(
          color: c.primary,
          fontWeight: FontWeight.w600,
          fontSize: size * 0.36,
        ),
      ),
    );
    if (url.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        url,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}
