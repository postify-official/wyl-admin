import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';

/// Standard page frame: header (title, subtitle, actions) and content, with
/// the content centred to a readable maximum width.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.scroll = true,
    this.maxWidth = 1320,
    this.backTo,
    this.backLabel,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;

  /// False for full-height content such as the live map.
  final bool scroll;
  final double maxWidth;

  /// Shows a back link (used by detail pages).
  final String? backTo;
  final String? backLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final pad = cons.maxWidth < Breakpoints.compact ? 16.0 : 28.0;
        final header = _Header(
          title: title,
          subtitle: subtitle,
          actions: actions,
          backTo: backTo,
          backLabel: backLabel,
        );

        if (!scroll) {
          return Padding(
            padding: EdgeInsets.fromLTRB(pad, pad, pad, pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 16),
                Expanded(child: child),
              ],
            ),
          );
        }
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + 24),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [header, const SizedBox(height: 20), child],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.backTo,
    required this.backLabel,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final String? backTo;
  final String? backLabel;

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (backTo != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () =>
                  context.canPop() ? context.pop() : context.go(backTo!),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_back_rounded,
                      size: 16,
                      color: context.c.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(backLabel ?? 'Back', style: context.tsSmall),
                  ],
                ),
              ),
            ),
          ),
        Text(title, style: context.tsH1),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: context.tsSmall.copyWith(fontSize: 13.5)),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, cons) {
        if (actions.isEmpty) return titleBlock;
        if (cons.maxWidth < Breakpoints.compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 16),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        );
      },
    );
  }
}
