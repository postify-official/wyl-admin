import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/time.dart';
import '../../data/models/applicant.dart';
import '../../data/models/live_driver.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/driver_repository.dart';
import '../../data/repositories/live_repository.dart';
import '../../data/repositories/ride_repository.dart';
import '../../shared/widgets/kpi_strip.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/panel.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final Stream<List<Ride>> _rides;
  late final Stream<List<LiveDriver>> _live;
  late final Stream<int> _pendingDrivers;
  late final Stream<int> _pendingFleets;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _rides = context.read<RideRepository>().watchRides(
      from: startOfDaysAgo(DateTime.now(), 6),
      limit: 3000,
    );
    _live = context.read<LiveRepository>().watchOnlineDrivers();
    final drivers = context.read<DriverRepository>();
    _pendingDrivers = drivers.watchPendingCount(ApplicantKind.driver);
    _pendingFleets = drivers.watchPendingCount(ApplicantKind.fleet);
    // Re-evaluate "online" every 20 s (a driver can go stale without any
    // new document arriving).
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Dashboard',
      subtitle: 'Today in Norway, live.',
      child: StreamView<List<Ride>>(
        stream: _rides,
        builder: (context, rides) => StreamBuilder<List<LiveDriver>>(
          stream: _live,
          builder: (context, liveSnap) => StreamBuilder<int>(
            stream: _pendingDrivers,
            initialData: 0,
            builder: (context, pd) => StreamBuilder<int>(
              stream: _pendingFleets,
              initialData: 0,
              builder: (context, pf) => _Content(
                rides: rides,
                live: liveSnap.data ?? const [],
                pendingReviews: (pd.data ?? 0) + (pf.data ?? 0),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayBucket {
  _DayBucket(this.start);
  final DateTime start;
  int rides = 0;
  int revenue = 0;
}

class _Content extends StatefulWidget {
  const _Content({
    required this.rides,
    required this.live,
    required this.pendingReviews,
  });

  final List<Ride> rides;
  final List<LiveDriver> live;
  final int pendingReviews;

  @override
  State<_Content> createState() => _ContentState();
}

class _ContentState extends State<_Content> {
  bool _showRevenue = false;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todayStart = startOfDaysAgo(now, 0);

    final today = widget.rides
        .where((r) => r.createdAt != null && !r.createdAt!.isBefore(todayStart))
        .toList();
    final completed = today
        .where((r) => r.status == RideStatus.completed)
        .toList();
    final cancelled = today
        .where((r) => r.status == RideStatus.cancelled)
        .length;
    final revenue = completed.fold<int>(0, (a, r) => a + r.fare);
    final commission = completed.fold<int>(0, (a, r) => a + r.commission);
    final activeNow = widget.rides.where((r) => r.status.isActive).length;
    final searching = widget.rides
        .where((r) => r.status == RideStatus.searching)
        .length;

    final liveDrivers = widget.live.where((d) => d.isLive(now)).toList();
    final onTrip = liveDrivers.where((d) => d.busy).length;

    final failedPayments = today
        .where((r) => r.paymentStatus == 'failed')
        .length;
    final lowRated = today.where((r) => r.isLowRated).length;

    // One bucket per business day, oldest first.
    final buckets = [
      for (var i = 6; i >= 0; i--) _DayBucket(startOfDaysAgo(now, i)),
    ];
    for (final r in widget.rides) {
      final at = r.createdAt;
      if (at == null) continue;
      for (var i = buckets.length - 1; i >= 0; i--) {
        if (!at.isBefore(buckets[i].start)) {
          buckets[i].rides++;
          if (r.status == RideStatus.completed) buckets[i].revenue += r.fare;
          break;
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KpiStrip(
          items: [
            Kpi(
              label: 'Rides today',
              value: Fmt.number(today.length),
              hint: '$activeNow running now',
            ),
            Kpi(
              label: 'Completed',
              value: Fmt.number(completed.length),
              hint: '$cancelled cancelled',
            ),
            Kpi(
              label: 'Revenue today',
              value: Fmt.money(revenue),
              hint: 'Completed rides',
            ),
            Kpi(
              label: 'Platform commission',
              value: Fmt.money(commission),
              hint: 'Your share today',
            ),
            Kpi(
              label: 'Drivers online',
              value: Fmt.number(liveDrivers.length),
              hint: '$onTrip on a trip',
              tone: liveDrivers.isEmpty ? Tone.warn : Tone.good,
            ),
            Kpi(
              label: 'Awaiting review',
              value: Fmt.number(widget.pendingReviews),
              hint: 'Drivers and fleets',
              tone: widget.pendingReviews > 0 ? Tone.warn : null,
            ),
          ],
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, cons) {
            final chart = _ChartPanel(
              buckets: buckets,
              showRevenue: _showRevenue,
              onToggle: (v) => setState(() => _showRevenue = v),
            );
            final attention = _AttentionPanel(
              pendingReviews: widget.pendingReviews,
              searching: searching,
              failedPayments: failedPayments,
              lowRated: lowRated,
            );
            if (cons.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [chart, const SizedBox(height: 20), attention],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: chart),
                const SizedBox(width: 20),
                Expanded(flex: 2, child: attention),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ChartPanel extends StatelessWidget {
  const _ChartPanel({
    required this.buckets,
    required this.showRevenue,
    required this.onToggle,
  });

  final List<_DayBucket> buckets;
  final bool showRevenue;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final values = [
      for (final b in buckets) (showRevenue ? b.revenue : b.rides).toDouble(),
    ];
    final maxValue = values.fold<double>(0, (a, b) => a > b ? a : b);
    final top = maxValue <= 0 ? 10.0 : maxValue * 1.2;
    final total = values.fold<double>(0, (a, b) => a + b);

    return Panel(
      title: showRevenue ? 'Revenue, last 7 days' : 'Rides, last 7 days',
      subtitle: showRevenue
          ? '${Fmt.money(total)} from completed rides'
          : '${Fmt.number(total)} rides requested',
      trailing: SegmentedButton<bool>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontSize: 12.5),
        ),
        segments: const [
          ButtonSegment(value: false, label: Text('Rides')),
          ButtonSegment(value: true, label: Text('Revenue')),
        ],
        selected: {showRevenue},
        onSelectionChanged: (s) => onToggle(s.first),
      ),
      child: SizedBox(
        height: 280,
        child: BarChart(
          BarChartData(
            maxY: top,
            alignment: BarChartAlignment.spaceAround,
            borderData: FlBorderData(show: false),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: c.border, strokeWidth: 1),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 48,
                  getTitlesWidget: (value, meta) {
                    if (value == meta.max) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(
                        value >= 1000
                            ? '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}k'
                            : value.toStringAsFixed(0),
                        textAlign: TextAlign.right,
                        style: TextStyle(color: c.muted, fontSize: 11.5),
                      ),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (i < 0 || i >= buckets.length)
                      return const SizedBox.shrink();
                    final isToday = i == buckets.length - 1;
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        isToday
                            ? 'Today'
                            : Fmt.weekday(
                                wallTime(
                                  buckets[i].start.add(
                                    const Duration(hours: 3),
                                  ),
                                ),
                              ),
                        style: TextStyle(
                          color: isToday ? c.ink : c.muted,
                          fontSize: 12,
                          fontWeight: isToday
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
                  '${Fmt.shortDate(buckets[group.x].start.add(const Duration(hours: 3)))}\n'
                  '${showRevenue ? Fmt.money(rod.toY) : '${rod.toY.round()} rides'}',
                  const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < values.length; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: values[i],
                      width: 26,
                      color: i == values.length - 1
                          ? c.primary
                          : c.primary.tint(0.35),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(5),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttentionPanel extends StatelessWidget {
  const _AttentionPanel({
    required this.pendingReviews,
    required this.searching,
    required this.failedPayments,
    required this.lowRated,
  });

  final int pendingReviews;
  final int searching;
  final int failedPayments;
  final int lowRated;

  @override
  Widget build(BuildContext context) {
    final rows = <_AttentionRow>[
      _AttentionRow(
        icon: Icons.fact_check_outlined,
        label: 'Accounts waiting for review',
        count: pendingReviews,
        tone: Tone.warn,
        onTap: () => context.go(Routes.drivers),
      ),
      _AttentionRow(
        icon: Icons.search_rounded,
        label: 'Rides still looking for a driver',
        count: searching,
        tone: Tone.warn,
        onTap: () => context.go(Routes.live),
      ),
      _AttentionRow(
        icon: Icons.credit_card_off_outlined,
        label: 'Failed payments today',
        count: failedPayments,
        tone: Tone.bad,
        onTap: () => context.go(Routes.rides),
      ),
      _AttentionRow(
        icon: Icons.star_border_rounded,
        label: 'Low ratings today (1–2 stars)',
        count: lowRated,
        tone: Tone.bad,
        onTap: () => context.go(Routes.rides),
      ),
    ];
    final allClear = rows.every((r) => r.count == 0);
    return Panel(
      title: 'Needs attention',
      padding: EdgeInsets.zero,
      child: allClear
          ? const SizedBox(
              height: 200,
              child: EmptyState(
                icon: Icons.check_circle_outline_rounded,
                title: 'All clear',
                message: 'No reviews, unmatched rides or payment problems.',
              ),
            )
          : Column(children: rows),
    );
  }
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({
    required this.icon,
    required this.label,
    required this.count,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final Tone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: count > 0 ? c.ink : c.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: context.tsBody.copyWith(
                  color: count > 0 ? c.ink : c.muted,
                ),
              ),
            ),
            if (count > 0)
              StatusChip('$count', tone)
            else
              Text('0', style: context.tsNum.copyWith(color: c.muted)),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.muted),
          ],
        ),
      ),
    );
  }
}
