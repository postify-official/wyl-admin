import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    // Today and yesterday are always needed for the cards.
    final ridesAsync = ref.watch(ridesLastDaysProvider(math.max(_days, 2)));
    final locations = ref.watch(driverLocationsProvider).valueOrNull ?? const <DriverLocation>[];
    final live = ref.watch(activeRidesProvider).valueOrNull ?? const <AdminRide>[];
    final drivers = ref.watch(driversProvider).valueOrNull ?? const <DriverApp>[];

    return PageScroll(children: [
      PageHeader(
        title: 'Dashboard',
        subtitle: 'How the service is doing right now',
        actions: [
          OutlinedButton.icon(
            onPressed: () => context.go('/map'),
            icon: const Icon(Icons.map_rounded, size: 18),
            label: const Text('Open live map'),
          ),
        ],
      ),
      ridesAsync.when(
        loading: () => const Padding(
            padding: EdgeInsets.all(60), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => EmptyState(
            icon: Icons.error_outline_rounded, title: 'Could not load rides', message: friendlyError(e)),
        data: (rides) => _content(context, rides, locations, live, drivers),
      ),
    ]);
  }

  Widget _content(BuildContext context, List<AdminRide> rides, List<DriverLocation> locations,
      List<AdminRide> live, List<DriverApp> drivers) {
    final todayStart = startOfDay();
    final yesterdayStart = startOfDay(daysAgo: 1);
    bool inToday(AdminRide r) => r.createdAt != null && !r.createdAt!.isBefore(todayStart);
    final today = rides.where(inToday).toList();
    final yesterday = rides
        .where((r) =>
            r.createdAt != null &&
            !r.createdAt!.isBefore(yesterdayStart) &&
            r.createdAt!.isBefore(todayStart))
        .toList();

    final completed = today.where((r) => r.status == RideStatus.completed).toList();
    final cancelled = today
        .where((r) => r.status == RideStatus.cancelled || r.status == RideStatus.expired)
        .length;
    final gross = completed.fold<int>(0, (s, r) => s + r.fare);
    final commission = completed.fold<int>(0, (s, r) => s + r.commission);
    final cancelRate = today.isEmpty ? 0.0 : cancelled / today.length * 100;

    final rated = rides.where((r) => r.rating != null).toList();
    final avgRating =
        rated.isEmpty ? null : rated.fold<int>(0, (s, r) => s + r.rating!) / rated.length;

    final activeDrivers = locations.where((d) => d.isActive).toList();
    final onTrip = activeDrivers.where((d) => d.busy).length;
    final searching = live.where((r) => r.status == RideStatus.searching).length;
    final pending = drivers.where((d) => d.status.isInReview).toList()
      ..sort((a, b) => (a.submittedAt ?? a.createdAt ?? DateTime(2100))
          .compareTo(b.submittedAt ?? b.createdAt ?? DateTime(2100)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ResponsiveGrid(minTileWidth: 250, children: [
          StatCard(
            label: 'Rides today',
            value: '${today.length}',
            sub: 'Yesterday: ${yesterday.length}',
            icon: Icons.local_taxi_rounded,
            color: Brand.primary,
            onTap: () => context.go('/rides'),
          ),
          StatCard(
            label: 'Active drivers',
            value: '${activeDrivers.length}',
            sub: '$onTrip on a trip · ${activeDrivers.length - onTrip} free',
            icon: Icons.directions_car_rounded,
            color: Brand.success,
            onTap: () => context.go('/map'),
          ),
          StatCard(
            label: 'Fares today',
            value: fmtMoney(gross),
            sub: 'Platform share ${fmtMoney(commission)}',
            icon: Icons.payments_rounded,
            color: Brand.violet,
          ),
          StatCard(
            label: 'Live rides now',
            value: '${live.length}',
            sub: searching > 0 ? '$searching looking for a driver' : 'None waiting',
            icon: Icons.bolt_rounded,
            color: Brand.warning,
            onTap: () => context.go('/rides?status=live'),
          ),
          StatCard(
            label: 'Driver reviews pending',
            value: '${pending.length}',
            sub: pending.isEmpty ? 'All caught up' : 'Waiting for your decision',
            icon: Icons.fact_check_rounded,
            color: pending.isEmpty ? Brand.success : Brand.warning,
            onTap: () => context.go('/drivers?filter=review'),
          ),
          StatCard(
            label: 'Completed today',
            value: '${completed.length}',
            sub: today.isEmpty ? 'No rides yet' : '${(completed.length / today.length * 100).round()}% of requests',
            icon: Icons.check_circle_rounded,
            color: Brand.success,
          ),
          StatCard(
            label: 'Cancellations today',
            value: '$cancelled',
            sub: '${cancelRate.toStringAsFixed(0)}% cancel / expire rate',
            icon: Icons.cancel_rounded,
            color: Brand.danger,
          ),
          StatCard(
            label: 'Average rating',
            value: avgRating == null ? '-' : avgRating.toStringAsFixed(2),
            sub: '${rated.length} rated rides (last ${math.max(_days, 2)} days)',
            icon: Icons.star_rounded,
            color: const Color(0xFFF5A623),
          ),
        ]),
        const SizedBox(height: 16),
        TwoColumn(
          leftFlex: 3,
          rightFlex: 2,
          left: Panel(
            title: 'Rides per day',
            trailing: ChoiceBar<int>(
              options: const [(7, '7 days'), (14, '14 days'), (30, '30 days')],
              selected: _days,
              onSelected: (v) => setState(() => _days = v),
            ),
            child: _RidesChart(rides: rides, days: _days),
          ),
          right: Column(children: [
            Panel(
              title: 'Needs your attention',
              trailing: TextButton(
                  onPressed: () => context.go('/drivers?filter=review'), child: const Text('Open queue')),
              child: pending.isEmpty && searching == 0
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Row(children: [
                        const Icon(Icons.check_circle_rounded, color: Brand.success),
                        const SizedBox(width: 10),
                        Text('Nothing is waiting for you.', style: TextStyle(color: context.c.muted)),
                      ]),
                    )
                  : Column(children: [
                      for (final d in pending.take(5))
                        _AttentionRow(
                          icon: Icons.badge_rounded,
                          color: Brand.warning,
                          title: d.fullName,
                          subtitle:
                              '${d.operatorLabel} · ${d.uploadedRequired}/${d.requiredDocs.length} documents · ${timeAgo(d.submittedAt ?? d.createdAt)}',
                          onTap: () => context.go('/drivers/${d.id}'),
                        ),
                      if (pending.length > 5)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('+ ${pending.length - 5} more drivers',
                              style: TextStyle(color: context.c.muted)),
                        ),
                      if (searching > 0)
                        _AttentionRow(
                          icon: Icons.search_rounded,
                          color: Brand.sky,
                          title: '$searching ride${searching == 1 ? '' : 's'} searching for a driver',
                          subtitle: 'Open live rides',
                          onTap: () => context.go('/rides?status=live'),
                        ),
                    ]),
            ),
            const SizedBox(height: 16),
            Panel(
              title: 'Latest rides',
              trailing: TextButton(onPressed: () => context.go('/rides'), child: const Text('See all')),
              child: rides.isEmpty
                  ? Text('No rides in this period.', style: TextStyle(color: context.c.muted))
                  : Column(children: [
                      for (final r in rides.take(7))
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => context.go('/rides/${r.id}'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                            child: Row(children: [
                              Expanded(
                                child: TwoLine(
                                  r.passengerName.isEmpty ? 'Ride ${shortId(r.id)}' : r.passengerName,
                                  '${r.pickup.address} → ${r.dropoff.address}',
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                StatusChip(r.status.label, r.status.color, dense: true),
                                const SizedBox(height: 3),
                                Text(fmtMoney(r.fare, r.currency),
                                    style: TextStyle(color: context.c.muted, fontSize: 12.5)),
                              ]),
                            ]),
                          ),
                        ),
                    ]),
            ),
          ]),
        ),
      ],
    );
  }
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: TwoLine(title, subtitle)),
          Icon(Icons.chevron_right_rounded, color: context.c.muted),
        ]),
      ),
    );
  }
}

class _Bucket {
  _Bucket(this.label);
  final String label;
  int completed = 0;
  int cancelled = 0;
  int other = 0;
  int get total => completed + cancelled + other;
}

class _RidesChart extends StatelessWidget {
  const _RidesChart({required this.rides, required this.days});
  final List<AdminRide> rides;
  final int days;

  @override
  Widget build(BuildContext context) {
    final buckets = <String, _Bucket>{};
    for (var i = days - 1; i >= 0; i--) {
      final start = startOfDay(daysAgo: i);
      buckets[dayKey(start)] = _Bucket('${toBiz(start).day}/${toBiz(start).month}');
    }
    for (final r in rides) {
      if (r.createdAt == null) continue;
      final b = buckets[dayKey(r.createdAt!)];
      if (b == null) continue;
      switch (r.status) {
        case RideStatus.completed:
          b.completed++;
        case RideStatus.cancelled:
        case RideStatus.expired:
          b.cancelled++;
        default:
          b.other++;
      }
    }
    final list = buckets.values.toList();
    final maxVal = list.fold<int>(0, (m, b) => math.max(m, b.total));
    final interval = maxVal <= 5 ? 1.0 : (maxVal / 4).ceilToDouble();
    final labelEvery = days <= 7 ? 1 : (days <= 14 ? 2 : 5);
    final barWidth = days <= 7 ? 26.0 : (days <= 14 ? 16.0 : 8.0);

    const colorDone = Brand.primary;
    const colorCancel = Brand.warning;
    final colorOther = context.c.muted.withOpacity(0.6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 18, children: [
          _Legend(colorDone, 'Completed'),
          _Legend(colorCancel, 'Cancelled / expired'),
          _Legend(colorOther, 'Live'),
        ]),
        const SizedBox(height: 18),
        SizedBox(
          height: 300,
          child: maxVal == 0
              ? const EmptyState(icon: Icons.bar_chart_rounded, title: 'No rides in this period')
              : BarChart(
                  BarChartData(
                    maxY: math.max(5, maxVal * 1.2).ceilToDouble(),
                    alignment: BarChartAlignment.spaceAround,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: interval,
                      getDrawingHorizontalLine: (_) => FlLine(color: context.c.border, strokeWidth: 1),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
                          interval: interval,
                          getTitlesWidget: (v, meta) => Text('${v.toInt()}',
                              style: TextStyle(color: context.c.muted, fontSize: 11.5)),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 30,
                          getTitlesWidget: (v, meta) {
                            final i = v.toInt();
                            if (i < 0 || i >= list.length || i % labelEvery != 0) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(list[i].label,
                                  style: TextStyle(color: context.c.muted, fontSize: 11.5)),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => Brand.navy,
                        getTooltipItem: (group, gi, rod, ri) {
                          final b = list[group.x];
                          return BarTooltipItem(
                            '${b.label}\n${b.total} rides\n${b.completed} completed · ${b.cancelled} cancelled',
                            const TextStyle(color: Colors.white, fontSize: 12, height: 1.4),
                          );
                        },
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < list.length; i++)
                        BarChartGroupData(x: i, barRods: [
                          BarChartRodData(
                            toY: list[i].total.toDouble(),
                            width: barWidth,
                            color: colorDone,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            rodStackItems: [
                              BarChartRodStackItem(0, list[i].completed.toDouble(), colorDone),
                              BarChartRodStackItem(list[i].completed.toDouble(),
                                  (list[i].completed + list[i].cancelled).toDouble(), colorCancel),
                              BarChartRodStackItem((list[i].completed + list[i].cancelled).toDouble(),
                                  list[i].total.toDouble(), colorOther),
                            ],
                          ),
                        ]),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: context.c.muted, fontSize: 12.5)),
      ]);
}
