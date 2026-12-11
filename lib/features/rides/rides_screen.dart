import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/time.dart';
import '../../data/models/fare_config.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/ride_repository.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/responsive_table.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';

enum _Range { today, week, month, custom }

const _kLimit = 1000;

class RidesScreen extends StatefulWidget {
  const RidesScreen({super.key});

  @override
  State<RidesScreen> createState() => _RidesScreenState();
}

class _RidesScreenState extends State<RidesScreen> {
  _Range _range = _Range.week;
  DateTimeRange? _custom;
  String _status = 'all';
  String _category = 'all';
  String _payment = 'all';
  bool _lowRated = false;
  String _query = '';
  late Stream<List<Ride>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = _open();
  }

  Stream<List<Ride>> _open() {
    final now = DateTime.now();
    DateTime from;
    DateTime? to;
    switch (_range) {
      case _Range.today:
        from = startOfDaysAgo(now, 0);
      case _Range.week:
        from = startOfDaysAgo(now, 6);
      case _Range.month:
        from = startOfDaysAgo(now, 29);
      case _Range.custom:
        final r = _custom!;
        from = startOfBusinessDay(
          DateTime.utc(r.start.year, r.start.month, r.start.day),
        );
        to = startOfBusinessDay(
          DateTime.utc(r.end.year, r.end.month, r.end.day + 1),
        );
    }
    return context.read<RideRepository>().watchRides(
      from: from,
      to: to,
      limit: _kLimit,
    );
  }

  void _setRange(_Range r) => setState(() {
    _range = r;
    _stream = _open();
  });

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now,
      initialDateRange: _custom,
    );
    if (picked == null) return;
    _custom = picked;
    _setRange(_Range.custom);
  }

  List<Ride> _apply(List<Ride> all) {
    final q = _query.trim().toLowerCase();
    return all.where((r) {
      switch (_status) {
        case 'active':
          if (!r.status.isActive) return false;
        case 'all':
          break;
        default:
          if (r.status.name != _status) return false;
      }
      if (_category != 'all' && r.category != _category) return false;
      if (_payment != 'all' && r.paymentStatus != _payment) return false;
      if (_lowRated && !r.isLowRated) return false;
      return q.isEmpty || r.searchText.contains(q);
    }).toList();
  }

  String get _rangeLabel => switch (_range) {
    _Range.today => 'Today',
    _Range.week => 'Last 7 days',
    _Range.month => 'Last 30 days',
    _Range.custom =>
      _custom == null
          ? 'Custom'
          : '${Fmt.date(_custom!.start)} – ${Fmt.date(_custom!.end)}',
  };

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Rides',
      subtitle: 'Search, filter and step in on any ride.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _filters(context),
          const SizedBox(height: 16),
          StreamView<List<Ride>>(
            stream: _stream,
            builder: (context, all) {
              final rides = _apply(all);
              final done = rides.where((r) => r.status == RideStatus.completed);
              final revenue = done.fold<int>(0, (a, r) => a + r.fare);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, left: 2),
                    child: Text(
                      '${Fmt.number(rides.length)} rides · '
                      '${Fmt.number(done.length)} completed · ${Fmt.money(revenue)} revenue',
                      style: context.tsSmall.copyWith(fontSize: 13),
                    ),
                  ),
                  ResponsiveTable<Ride>(
                    items: rides,
                    resetKey:
                        '$_range$_status$_category$_payment$_lowRated$_query',
                    onTap: (r) => context.go(Routes.ride(r.id)),
                    emptyIcon: Icons.local_taxi_outlined,
                    emptyTitle: 'No rides match',
                    emptyMessage: 'Try another period or clear a filter.',
                    footerNote: all.length >= _kLimit
                        ? 'Showing the newest $_kLimit rides of this period'
                        : null,
                    columns: _columns,
                    compactBuilder: _compact,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _filters(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchField(
          hint: 'Search ride, name, phone, plate, address',
          width: 340,
          onChanged: (v) => setState(() => _query = v),
        ),
        PopupMenuButton<_Range>(
          tooltip: 'Period',
          onSelected: (r) => r == _Range.custom ? _pickCustom() : _setRange(r),
          itemBuilder: (_) => const [
            PopupMenuItem(value: _Range.today, child: Text('Today')),
            PopupMenuItem(value: _Range.week, child: Text('Last 7 days')),
            PopupMenuItem(value: _Range.month, child: Text('Last 30 days')),
            PopupMenuItem(value: _Range.custom, child: Text('Pick dates…')),
          ],
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: context.c.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.c.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: context.c.muted,
                ),
                const SizedBox(width: 8),
                Text(_rangeLabel, style: context.tsBodyStrong),
                Icon(Icons.keyboard_arrow_down_rounded, color: context.c.muted),
              ],
            ),
          ),
        ),
        AppDropdown<String>(
          label: 'Status',
          value: _status,
          options: const {
            'all': 'All',
            'active': 'Running now',
            'completed': 'Completed',
            'cancelled': 'Cancelled',
            'expired': 'Expired',
          },
          onChanged: (v) => setState(() => _status = v),
        ),
        AppDropdown<String>(
          label: 'Category',
          value: _category,
          options: {
            'all': 'All',
            for (final c in kRideCategories) c: categoryLabel(c),
          },
          onChanged: (v) => setState(() => _category = v),
        ),
        AppDropdown<String>(
          label: 'Payment',
          value: _payment,
          options: const {
            'all': 'All',
            'paid': 'Paid',
            'authorized': 'Authorized',
            'pending': 'Pending',
            'failed': 'Failed',
            'refunded': 'Refunded',
          },
          onChanged: (v) => setState(() => _payment = v),
        ),
        FilterChip(
          label: const Text('Low rating (1–2 ★)'),
          selected: _lowRated,
          showCheckmark: false,
          avatar: Icon(Icons.star_rounded, size: 16, color: context.c.warn),
          onSelected: (v) => setState(() => _lowRated = v),
        ),
      ],
    );
  }

  List<TableColumn<Ride>> get _columns => [
    TableColumn(
      label: 'Ride',
      width: 130,
      cell: (context, r) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '#${Fmt.shortId(r.id)}',
            style: context.tsNum.copyWith(fontWeight: FontWeight.w600),
          ),
          Text(
            Fmt.dateTime(r.createdAt),
            style: context.tsSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    ),
    TableColumn(
      label: 'Passenger',
      flex: 2,
      cell: (context, r) => _name(context, r.passengerName, r.passengerPhone),
    ),
    TableColumn(
      label: 'Driver',
      flex: 2,
      cell: (context, r) => r.hasDriver
          ? _name(context, r.driverName ?? '', r.plate ?? '')
          : Text('Not assigned', style: context.tsSmall),
    ),
    TableColumn(
      label: 'Route',
      flex: 4,
      cell: (context, r) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            r.pickup.address,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.tsBody,
          ),
          Text(
            '→ ${r.dropoff.address}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.tsSmall,
          ),
        ],
      ),
    ),
    TableColumn(
      label: 'Category',
      width: 90,
      cell: (context, r) =>
          Text(categoryLabel(r.category), style: context.tsBody),
    ),
    TableColumn(
      label: 'Fare',
      width: 90,
      cell: (context, r) => Text(
        Fmt.money(r.fare),
        style: context.tsNum.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    TableColumn(
      label: 'Rating',
      width: 64,
      cell: (context, r) => r.rating == null
          ? Text('—', style: context.tsSmall)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.star_rounded,
                  size: 16,
                  color: r.isLowRated ? context.c.bad : context.c.warn,
                ),
                const SizedBox(width: 2),
                Text('${r.rating}', style: context.tsNum),
              ],
            ),
    ),
    TableColumn(
      label: 'Status',
      width: 140,
      cell: (context, r) => StatusChip.ride(r.status),
    ),
  ];

  Widget _name(BuildContext context, String name, String sub) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        name.isEmpty ? '—' : name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.tsBodyStrong,
      ),
      Text(
        sub,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.tsSmall,
      ),
    ],
  );

  Widget _compact(BuildContext context, Ride r) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text(
            '#${Fmt.shortId(r.id)}',
            style: context.tsNum.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 8),
          StatusChip.ride(r.status),
          const Spacer(),
          Text(
            Fmt.money(r.fare),
            style: context.tsNum.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        '${r.pickup.address} → ${r.dropoff.address}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.tsBody,
      ),
      const SizedBox(height: 4),
      Text(
        '${Fmt.dateTime(r.createdAt)} · ${r.passengerName}${r.hasDriver ? ' · ${r.driverName}' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.tsSmall,
      ),
    ],
  );
}
