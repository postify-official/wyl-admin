import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

enum _StatusFilter { all, live, completed, cancelled }

class RidesPage extends ConsumerStatefulWidget {
  const RidesPage({super.key, this.initialStatus});
  final String? initialStatus;

  @override
  ConsumerState<RidesPage> createState() => _RidesPageState();
}

class _RidesPageState extends ConsumerState<RidesPage> {
  static const _pageSize = 200;
  int _limit = _pageSize;
  String _query = '';
  late _StatusFilter _status = switch (widget.initialStatus) {
    'live' => _StatusFilter.live,
    'completed' => _StatusFilter.completed,
    'cancelled' => _StatusFilter.cancelled,
    _ => _StatusFilter.all,
  };
  String _category = 'all';
  DateTimeRange? _range;

  bool _matches(AdminRide r) {
    switch (_status) {
      case _StatusFilter.all:
        break;
      case _StatusFilter.live:
        if (!r.status.isActive) return false;
      case _StatusFilter.completed:
        if (r.status != RideStatus.completed) return false;
      case _StatusFilter.cancelled:
        if (r.status != RideStatus.cancelled && r.status != RideStatus.expired) return false;
    }
    if (_category != 'all' && r.category != _category) return false;
    if (_range != null && r.createdAt != null) {
      final from = _range!.start;
      final to = _range!.end.add(const Duration(days: 1));
      if (r.createdAt!.isBefore(from) || !r.createdAt!.isBefore(to)) return false;
    }
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      r.id,
      r.passengerName,
      r.passengerPhone,
      r.driverName ?? '',
      r.plate ?? '',
      r.pickup.address,
      r.dropoff.address,
    ].any((s) => s.toLowerCase().contains(q));
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: _range,
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(recentRidesProvider(_limit));
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(title: 'Rides', subtitle: 'Every trip requested through the passenger app'),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchField(
                hint: 'Search ride, passenger, driver, plate, address',
                onChanged: (v) => setState(() => _query = v),
                width: 380,
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String>(
                  value: _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem(value: 'all', child: Text('All categories')),
                    for (final c in ['economy', 'comfort', 'xl', 'electric'])
                      DropdownMenuItem(value: c, child: Text(capitalize(c))),
                  ],
                  onChanged: (v) => setState(() => _category = v ?? 'all'),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range_rounded, size: 18),
                label: Text(_range == null
                    ? 'Any date'
                    : '${fmtDate(_range!.start)} - ${fmtDate(_range!.end)}'),
              ),
              if (_range != null)
                IconButton(
                  tooltip: 'Clear dates',
                  onPressed: () => setState(() => _range = null),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          const SizedBox(height: 14),
          ChoiceBar<_StatusFilter>(
            options: const [
              (_StatusFilter.all, 'All'),
              (_StatusFilter.live, 'Live'),
              (_StatusFilter.completed, 'Completed'),
              (_StatusFilter.cancelled, 'Cancelled / expired'),
            ],
            selected: _status,
            onSelected: (v) => setState(() => _status = v),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: AsyncView<List<AdminRide>>(
              value: async,
              builder: (all) {
                final rows = all.where(_matches).toList();
                return Column(
                  children: [
                    Expanded(
                      child: rows.isEmpty
                          ? const EmptyState(
                              icon: Icons.local_taxi_outlined,
                              title: 'No rides match',
                              message: 'Try another filter or search.')
                          : DataGrid<AdminRide>(
                              minWidth: 1100,
                              onTap: (r) => context.go('/rides/${r.id}'),
                              columns: [
                                GridColumn('Ride', flex: 2, (r) => TwoLine('#${shortId(r.id)}', fmtDateTime(r.createdAt))),
                                GridColumn('Passenger', flex: 3, (r) => TwoLine(r.passengerName, r.passengerPhone)),
                                GridColumn('Driver', flex: 3, (r) => TwoLine(r.driverName ?? 'Not assigned', r.plate ?? '')),
                                GridColumn('Route', flex: 5, (r) => TwoLine(r.pickup.address, '→ ${r.dropoff.address}')),
                                GridColumn('Category', flex: 2, (r) => Text(capitalize(r.category))),
                                GridColumn('Fare', flex: 2, (r) => TwoLine(fmtMoney(r.fare, r.currency), fmtKm(r.distanceKm))),
                                GridColumn('Rating', flex: 2, (r) => r.rating == null ? Text('-', style: TextStyle(color: context.c.muted)) : Stars(r.rating!.toDouble(), size: 15)),
                                GridColumn('Status', flex: 2, (r) => StatusChip(r.status.label, r.status.color, dense: true)),
                              ],
                              rows: rows,
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(children: [
                        Text('${rows.length} of ${all.length} loaded rides',
                            style: TextStyle(color: context.c.muted)),
                        const Spacer(),
                        if (all.length >= _limit)
                          OutlinedButton(
                            onPressed: () => setState(() => _limit += _pageSize),
                            child: const Text('Load older rides'),
                          ),
                      ]),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
