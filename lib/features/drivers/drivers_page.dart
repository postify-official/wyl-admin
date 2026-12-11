import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

enum DriverFilter { review, all, active, setup, blocked }

class DriversPage extends ConsumerStatefulWidget {
  const DriversPage({super.key, this.initialFilter});
  final String? initialFilter;

  @override
  ConsumerState<DriversPage> createState() => _DriversPageState();
}

class _DriversPageState extends ConsumerState<DriversPage> {
  String _query = '';
  late DriverFilter _filter = switch (widget.initialFilter) {
    'review' => DriverFilter.review,
    'active' => DriverFilter.active,
    'setup' => DriverFilter.setup,
    'blocked' => DriverFilter.blocked,
    'all' => DriverFilter.all,
    _ => DriverFilter.review,
  };
  bool _didPickDefault = false;

  bool _inFilter(DriverApp d, DriverFilter f) => switch (f) {
        DriverFilter.review => d.status.isInReview,
        DriverFilter.all => true,
        DriverFilter.active => d.status == DriverStatus.active,
        DriverFilter.setup => d.status == DriverStatus.onboarding,
        DriverFilter.blocked =>
          d.status == DriverStatus.rejected || d.status == DriverStatus.suspended,
      };

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(driversProvider);
    final locations = ref.watch(driverLocationsProvider).valueOrNull ?? const <DriverLocation>[];
    final onlineIds = {for (final l in locations.where((l) => l.isActive)) l.id};

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
              title: 'Drivers', subtitle: 'Applications, document reviews and driver accounts'),
          AsyncView<List<DriverApp>>(
            value: async,
            builder: (all) {
              // No pending reviews and no explicit filter in the link: show everyone.
              if (!_didPickDefault) {
                _didPickDefault = true;
                if (widget.initialFilter == null && !all.any((d) => d.status.isInReview)) {
                  _filter = DriverFilter.all;
                }
              }
              final q = _query.trim().toLowerCase();
              final rows = all.where((d) => _inFilter(d, _filter)).where((d) {
                if (q.isEmpty) return true;
                return [d.fullName, d.email, d.phone, d.vehicleSummary, d.id]
                    .any((s) => s.toLowerCase().contains(q));
              }).toList()
                ..sort((a, b) {
                  if (_filter == DriverFilter.review) {
                    // Oldest submission first.
                    return (a.submittedAt ?? a.createdAt ?? DateTime(2100))
                        .compareTo(b.submittedAt ?? b.createdAt ?? DateTime(2100));
                  }
                  return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
                });

              String label(String t, DriverFilter f) {
                final n = all.where((d) => _inFilter(d, f)).length;
                return '$t ($n)';
              }

              return Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SearchField(
                        hint: 'Search name, email, phone, plate',
                        onChanged: (v) => setState(() => _query = v)),
                    const SizedBox(height: 14),
                    ChoiceBar<DriverFilter>(
                      options: [
                        (DriverFilter.review, label('Needs review', DriverFilter.review)),
                        (DriverFilter.all, label('All', DriverFilter.all)),
                        (DriverFilter.active, label('Active', DriverFilter.active)),
                        (DriverFilter.setup, label('Setting up', DriverFilter.setup)),
                        (DriverFilter.blocked, label('Rejected / suspended', DriverFilter.blocked)),
                      ],
                      selected: _filter,
                      onSelected: (v) => setState(() => _filter = v),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: rows.isEmpty
                          ? EmptyState(
                              icon: Icons.badge_outlined,
                              title: _filter == DriverFilter.review
                                  ? 'No applications waiting'
                                  : 'No drivers found',
                              message: _filter == DriverFilter.review
                                  ? 'New applications appear here as soon as drivers submit them.'
                                  : 'Try another filter or search.',
                            )
                          : DataGrid<DriverApp>(
                              minWidth: 1100,
                              onTap: (d) => context.go('/drivers/${d.id}'),
                              columns: [
                                GridColumn('Driver', flex: 4, (d) => Row(children: [
                                      Avatar(initials: d.initials, url: d.photoUrl, radius: 18),
                                      const SizedBox(width: 12),
                                      Expanded(child: TwoLine(d.fullName, d.email)),
                                      if (onlineIds.contains(d.id))
                                        const Padding(
                                          padding: EdgeInsets.only(left: 6),
                                          child: Tooltip(
                                            message: 'Online now',
                                            child: Icon(Icons.circle, size: 10, color: Brand.success),
                                          ),
                                        ),
                                    ])),
                                GridColumn('Phone', flex: 2, (d) => Text(d.phone.isEmpty ? '-' : d.phone)),
                                GridColumn('Type', flex: 2, (d) => Text(d.operatorLabel)),
                                GridColumn('Vehicle', flex: 3, (d) => Text(d.vehicleSummary, maxLines: 2, overflow: TextOverflow.ellipsis)),
                                GridColumn('Documents', flex: 3, (d) => _DocProgress(d)),
                                GridColumn('Submitted', flex: 2, (d) => Text(fmtDate(d.submittedAt ?? d.createdAt))),
                                GridColumn('Status', flex: 2, (d) => StatusChip(d.status.label, d.status.color, dense: true)),
                              ],
                              rows: rows,
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DocProgress extends StatelessWidget {
  const _DocProgress(this.d);
  final DriverApp d;

  @override
  Widget build(BuildContext context) {
    final total = d.requiredDocs.length;
    final color = d.hasRejectedDoc
        ? Brand.danger
        : (d.allDocsApproved ? Brand.success : (d.allDocsUploaded ? Brand.warning : context.c.muted));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${d.uploadedRequired}/$total uploaded · ${d.approvedRequired} approved',
            style: const TextStyle(fontSize: 12.5)),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : d.approvedRequired / total,
            minHeight: 5,
            color: color,
            backgroundColor: context.c.border,
          ),
        ),
      ],
    );
  }
}
