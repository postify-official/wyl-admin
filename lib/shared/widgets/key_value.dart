import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// "Label / value" pair used on detail pages.
class KV extends StatelessWidget {
  const KV(this.label, this.value, {super.key, this.child, this.mono = false});

  final String label;
  final String value;

  /// Replaces [value] when a widget is needed (chips, links).
  final Widget? child;
  final bool mono;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.tsLabel),
      const SizedBox(height: 3),
      child ??
          SelectableText(
            value.isEmpty ? '—' : value,
            style: mono ? context.tsNum : context.tsBodyStrong,
          ),
    ],
  );
}

/// Lays [children] out in equal columns that wrap on narrow widths.
class KVGrid extends StatelessWidget {
  const KVGrid({super.key, required this.children, this.columns = 3});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, cons) {
      final cols = cons.maxWidth < 420
          ? 1
          : (cons.maxWidth < 620 ? 2 : columns);
      const gap = 20.0;
      final w = (cons.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: 16,
        children: [
          for (final c in children) SizedBox(width: w - 0.5, child: c),
        ],
      );
    },
  );
}

/// Clickable person / object reference ("Anna Berg  →").
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(4),
    child: Text(
      text,
      style: context.tsBodyStrong.copyWith(
        color: context.c.primary,
        decoration: TextDecoration.underline,
        decorationColor: context.c.primary.tint(0.4),
      ),
    ),
  );
}
