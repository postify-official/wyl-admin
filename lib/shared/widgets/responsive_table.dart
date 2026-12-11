import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'panel.dart';
import 'states.dart';

class TableColumn<T> {
  const TableColumn({
    required this.label,
    required this.cell,
    this.flex = 1,
    this.width,
    this.alignment = Alignment.centerLeft,
  });

  final String label;
  final Widget Function(BuildContext context, T item) cell;

  /// Relative width, ignored when [width] is set.
  final int flex;
  final double? width;
  final Alignment alignment;
}

/// A paged list that is a real table on wide screens and a stack of compact
/// rows on narrow ones. Rows are tappable; the page resets when [resetKey]
/// changes (for example when a filter changes).
class ResponsiveTable<T> extends StatefulWidget {
  const ResponsiveTable({
    super.key,
    required this.items,
    required this.columns,
    required this.compactBuilder,
    this.onTap,
    this.pageSize = 25,
    this.resetKey,
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyTitle = 'Nothing here yet',
    this.emptyMessage,
    this.footerNote,
  });

  final List<T> items;
  final List<TableColumn<T>> columns;

  /// Row layout used below the compact breakpoint.
  final Widget Function(BuildContext context, T item) compactBuilder;
  final ValueChanged<T>? onTap;
  final int pageSize;
  final Object? resetKey;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptyMessage;

  /// Extra line in the footer, e.g. "Showing the latest 1,000 rides".
  final String? footerNote;

  @override
  State<ResponsiveTable<T>> createState() => _ResponsiveTableState<T>();
}

class _ResponsiveTableState<T> extends State<ResponsiveTable<T>> {
  int _page = 0;

  @override
  void didUpdateWidget(covariant ResponsiveTable<T> old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) _page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final total = widget.items.length;
    if (total == 0) {
      return Panel(
        padding: EdgeInsets.zero,
        child: EmptyState(
          icon: widget.emptyIcon,
          title: widget.emptyTitle,
          message: widget.emptyMessage,
        ),
      );
    }
    final pages = (total / widget.pageSize).ceil();
    final page = _page.clamp(0, math.max(0, pages - 1)).toInt();
    final start = page * widget.pageSize;
    final end = math.min(total, start + widget.pageSize);
    final slice = widget.items.sublist(start, end);

    return Panel(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, cons) {
          final compact = cons.maxWidth < Breakpoints.compact + 80;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact) _header(context),
              for (var i = 0; i < slice.length; i++)
                _row(context, slice[i], compact, last: i == slice.length - 1),
              Divider(color: c.border),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          'Showing ${start + 1}–$end of $total',
                          if (widget.footerNote != null) widget.footerNote!,
                        ].join('  ·  '),
                        style: context.tsSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Previous page',
                      onPressed: page > 0
                          ? () => setState(() => _page = page - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Text('${page + 1} / $pages', style: context.tsNum),
                    IconButton(
                      tooltip: 'Next page',
                      onPressed: page < pages - 1
                          ? () => setState(() => _page = page + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _cellFrame(TableColumn<T> col, Widget child) {
    final aligned = Align(alignment: col.alignment, child: child);
    return col.width != null
        ? SizedBox(width: col.width, child: aligned)
        : Expanded(flex: col.flex, child: aligned);
  }

  Widget _header(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          for (final col in widget.columns)
            _cellFrame(
              col,
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(col.label, style: context.tsLabel),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    T item,
    bool compact, {
    required bool last,
  }) {
    final c = context.c;
    final body = compact
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: widget.compactBuilder(context, item),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final col in widget.columns)
                  _cellFrame(
                    col,
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: col.cell(context, item),
                    ),
                  ),
              ],
            ),
          );
    return InkWell(
      onTap: widget.onTap == null ? null : () => widget.onTap!(item),
      hoverColor: c.surfaceAlt,
      child: Container(
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.border)),
        ),
        child: body,
      ),
    );
  }
}
