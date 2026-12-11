import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'panel.dart';
import 'status_chip.dart';

class Kpi {
  const Kpi({required this.label, required this.value, this.hint, this.tone});

  final String label;
  final String value;
  final String? hint;

  /// Colours the value when something needs attention.
  final Tone? tone;
}

/// The headline numbers as ONE panel divided by hairlines (rather than a row
/// of separate cards): wide screens show them in one row, narrow in a grid.
class KpiStrip extends StatelessWidget {
  const KpiStrip({super.key, required this.items});

  final List<Kpi> items;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Panel(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, cons) {
          final cols = cons.maxWidth >= 900
              ? items.length
              : (cons.maxWidth >= 480 ? 2 : 1);
          final cellW = (cons.maxWidth / cols).floorToDouble();
          final rows = (items.length / cols).ceil();
          return Wrap(
            children: [
              for (var i = 0; i < items.length; i++)
                SizedBox(
                  width: cellW,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        right: (i % cols) == cols - 1 || i == items.length - 1
                            ? BorderSide.none
                            : BorderSide(color: c.border),
                        bottom: (i ~/ cols) == rows - 1
                            ? BorderSide.none
                            : BorderSide(color: c.border),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
                    child: _KpiCell(kpi: items[i]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _KpiCell extends StatelessWidget {
  const _KpiCell({required this.kpi});
  final Kpi kpi;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final color = switch (kpi.tone) {
      Tone.good => c.good,
      Tone.warn => c.warn,
      Tone.bad => c.bad,
      Tone.info => c.info,
      _ => c.ink,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(kpi.label, style: context.tsLabel),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            kpi.value,
            style: context.tsFigure.copyWith(color: color),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          kpi.hint ?? ' ',
          style: context.tsSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
