import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/applicant.dart';
import '../../data/models/vehicle_record.dart';
import '../../data/repositories/driver_repository.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/responsive_table.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';

/// Review queue of every vehicle that belongs to a fleet.
class VehiclesTab extends StatefulWidget {
  const VehiclesTab({super.key});

  @override
  State<VehiclesTab> createState() => _VehiclesTabState();
}

class _VehiclesTabState extends State<VehiclesTab> {
  late final Stream<List<VehicleRecord>> _vehicles;
  late final Stream<List<Applicant>> _fleets;
  String _status = 'all';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _vehicles = context.read<VehicleRepository>().watchAll();
    _fleets = context.read<DriverRepository>().watchApplicants(
      ApplicantKind.fleet,
    );
  }

  bool _matches(VehicleRecord v, String status) => switch (status) {
    'all' => true,
    'expiring' => v.hasExpiryIssue,
    _ => v.status == status,
  };

  @override
  Widget build(BuildContext context) {
    return StreamView<List<VehicleRecord>>(
      stream: _vehicles,
      builder: (context, all) => StreamBuilder<List<Applicant>>(
        stream: _fleets,
        builder: (context, fleetSnap) {
          final names = {
            for (final f in (fleetSnap.data ?? const <Applicant>[]))
              f.id: f.name,
          };
          return _body(context, all, names);
        },
      ),
    );
  }

  Widget _body(
    BuildContext context,
    List<VehicleRecord> all,
    Map<String, String> names,
  ) {
    String fleetName(VehicleRecord v) => names[v.fleetId] ?? 'Fleet';
    int count(String s) => all.where((v) => _matches(v, s)).length;
    final q = _query.trim().toLowerCase();
    final list =
        all
            .where(
              (v) =>
                  _matches(v, _status) &&
                  (q.isEmpty || v.searchText(fleetName(v)).contains(q)),
            )
            .toList()
          ..sort((a, b) {
            // Under review first, then newest.
            if (a.pending != b.pending) return a.pending ? -1 : 1;
            return (b.createdAt ?? DateTime(2000)).compareTo(
              a.createdAt ?? DateTime(2000),
            );
          });

    const chips = <String, String>{
      'all': 'All',
      VehicleStatus.pending: 'Under review',
      VehicleStatus.approved: 'Approved',
      VehicleStatus.rejected: 'Rejected',
      VehicleStatus.suspended: 'Blocked',
      'expiring': 'Documents expiring',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SearchField(
              hint: 'Search plate, make, model or fleet',
              width: 320,
              onChanged: (v) => setState(() => _query = v),
            ),
            for (final e in chips.entries)
              ChoiceChip(
                label: Text('${e.value}  ${count(e.key)}'),
                selected: _status == e.key,
                showCheckmark: false,
                onSelected: (_) => setState(() => _status = e.key),
              ),
          ],
        ),
        const SizedBox(height: 16),
        ResponsiveTable<VehicleRecord>(
          items: list,
          resetKey: '$_status$_query',
          onTap: (v) => context.go(Routes.vehicle(v.fleetId, v.id)),
          emptyIcon: Icons.directions_car_outlined,
          emptyTitle: 'No vehicles found',
          emptyMessage: 'Vehicles appear here when a fleet owner adds a car in the driver app.',
          columns: [
            TableColumn(
              label: 'Vehicle',
              flex: 3,
              cell: (context, v) => Row(
                children: [
                  _Thumb(url: v.info.mainPhoto),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.tsBodyStrong,
                        ),
                        Text(
                          [
                            v.info.plate,
                            if (v.info.year != 0) '${v.info.year}',
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: context.tsSmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            TableColumn(
              label: 'Fleet',
              flex: 2,
              cell: (context, v) => Text(
                fleetName(v),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tsBody,
              ),
            ),
            TableColumn(
              label: 'Status',
              width: 130,
              cell: (context, v) => _chip(v),
            ),
            TableColumn(
              label: 'Documents',
              flex: 2,
              cell: (context, v) => _docs(context, v),
            ),
            TableColumn(
              label: 'Added',
              width: 110,
              cell: (context, v) =>
                  Text(Fmt.date(v.createdAt), style: context.tsSmall),
            ),
          ],
          compactBuilder: (context, v) => Row(
            children: [
              _Thumb(url: v.info.mainPhoto),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.tsBodyStrong,
                    ),
                    Text(
                      '${v.info.plate} · ${fleetName(v)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.tsSmall,
                    ),
                  ],
                ),
              ),
              _chip(v),
            ],
          ),
        ),
      ],
    );
  }

  static Widget _chip(VehicleRecord v) =>
      StatusChip(VehicleStatus.label(v.status), switch (v.status) {
        VehicleStatus.approved => Tone.good,
        VehicleStatus.rejected || VehicleStatus.suspended => Tone.bad,
        _ => Tone.warn,
      });

  Widget _docs(BuildContext context, VehicleRecord v) {
    final c = context.c;
    final total = v.requiredCount == 0 ? 1 : v.requiredCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${v.approvedCount}/${v.requiredCount}',
              style: context.tsNum.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 8),
            if (v.rejectedCount > 0)
              Text(
                '${v.rejectedCount} rejected',
                style: context.tsSmall.copyWith(color: c.bad),
              )
            else if (v.expiredCount > 0)
              Text(
                '${v.expiredCount} expired',
                style: context.tsSmall.copyWith(color: c.bad),
              )
            else if (v.pending && v.pendingCount > 0)
              Text(
                '${v.pendingCount} to review',
                style: context.tsSmall.copyWith(color: c.warn),
              )
            else if (v.missing.isNotEmpty)
              Text('${v.missing.length} missing', style: context.tsSmall),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: (v.approvedCount / total).clamp(0.0, 1.0).toDouble(),
            minHeight: 4,
            backgroundColor: c.border,
            color: v.approvedCount == v.requiredCount ? c.good : c.primary,
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fallback = Container(
      width: 56,
      height: 40,
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.border),
      ),
      child: Icon(Icons.directions_car_outlined, size: 20, color: c.muted),
    );
    if (url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.network(
        url,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        width: 56,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}
