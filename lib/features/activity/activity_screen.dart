import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/applicant.dart';
import '../../data/models/audit_entry.dart';
import '../../data/repositories/audit_repository.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/responsive_table.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';

/// Who did what: every admin action writes a line here in the same atomic
/// write as the action itself.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  late final Stream<List<AuditEntry>> _stream;
  String _query = '';
  String _area = 'all';

  @override
  void initState() {
    super.initState();
    _stream = context.read<AuditRepository>().watchRecent();
  }

  static String _areaOf(AuditEntry e) => e.action.split('.').first;

  static String _label(String action) => switch (action) {
    'ride.cancel' => 'Ride cancelled',
    'ride.reassign' => 'Ride reassigned',
    'driver.approve' || 'fleet.approve' => 'Approved',
    'driver.reject' || 'fleet.reject' => 'Rejected',
    'driver.request_changes' => 'Changes requested',
    'driver.block' || 'fleet.block' || 'customer.block' => 'Blocked',
    'driver.unblock' || 'fleet.unblock' || 'customer.unblock' => 'Unblocked',
    'document.approve' => 'Document approved',
    'document.reject' => 'Document rejected',
    'document.approve_all' => 'Documents approved',
    'fare.update' => 'Prices changed',
    'vehicle.approve' => 'Vehicle approved',
    'vehicle.reject' => 'Vehicle rejected',
    'vehicle.block' => 'Vehicle blocked',
    'vehicle.unblock' => 'Vehicle unblocked',
    'vehicle.reopen' || 'driver.reopen' || 'fleet.reopen' => 'Review re-opened',
    'vehicle.document_approve' => 'Document approved',
    'vehicle.document_reject' => 'Document rejected',
    'driver.vehicle_approved' => 'Vehicle approved',
    'driver.vehicle_rejected' => 'Vehicle rejected',
    'driver.vehicle_changes_requested' => 'Changes requested',
    _ => Fmt.humanize(action.replaceAll('.', ' ')),
  };

  static Tone _tone(String action) {
    if (action.endsWith('reject') ||
        action.endsWith('rejected') ||
        action.endsWith('.block') ||
        action == 'ride.cancel') {
      return Tone.bad;
    }
    if (action.contains('approve') || action.endsWith('unblock')) {
      return Tone.good;
    }
    if (action == 'fare.update') return Tone.warn;
    return Tone.info;
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Activity log',
      subtitle: 'The latest 300 actions taken by admins.',
      child: StreamView<List<AuditEntry>>(
        stream: _stream,
        builder: (context, all) {
          final q = _query.trim().toLowerCase();
          final list = all.where((e) {
            if (_area != 'all' && _areaOf(e) != _area) return false;
            return q.isEmpty ||
                '${e.summary} ${e.adminName} ${e.adminEmail} ${e.targetId}'
                    .toLowerCase()
                    .contains(q);
          }).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SearchField(
                    hint: 'Search action, admin or id',
                    width: 320,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  AppDropdown<String>(
                    label: 'Area',
                    value: _area,
                    options: const {
                      'all': 'All',
                      'ride': 'Rides',
                      'driver': 'Drivers',
                      'fleet': 'Fleet owners',
                      'document': 'Documents',
                      'vehicle': 'Vehicles',
                      'customer': 'Customers',
                      'fare': 'Fare settings',
                    },
                    onChanged: (v) => setState(() => _area = v),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ResponsiveTable<AuditEntry>(
                items: list,
                pageSize: 30,
                resetKey: '$_query$_area',
                onTap: _open,
                emptyIcon: Icons.history_rounded,
                emptyTitle: 'No activity yet',
                emptyMessage: 'Approvals, cancellations and price changes will be listed here.',
                columns: [
                  TableColumn(
                    label: 'When',
                    width: 150,
                    cell: (context, e) => Text(
                      Fmt.dateTime(e.createdAt),
                      style: context.tsSmall.copyWith(fontSize: 13),
                    ),
                  ),
                  TableColumn(
                    label: 'Action',
                    width: 170,
                    cell: (context, e) =>
                        StatusChip(_label(e.action), _tone(e.action)),
                  ),
                  TableColumn(
                    label: 'Details',
                    flex: 5,
                    cell: (context, e) => Text(
                      e.summary,
                      style: context.tsBody,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TableColumn(
                    label: 'Admin',
                    flex: 2,
                    cell: (context, e) => Text(
                      e.adminName.isEmpty ? e.adminEmail : e.adminName,
                      style: context.tsBody,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                compactBuilder: (context, e) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusChip(_label(e.action), _tone(e.action)),
                        const Spacer(),
                        Text(Fmt.dateTime(e.createdAt), style: context.tsSmall),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(e.summary, style: context.tsBody),
                    Text(
                      'by ${e.adminName.isEmpty ? e.adminEmail : e.adminName}',
                      style: context.tsSmall,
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

  /// Jumps to the thing the action was about.
  void _open(AuditEntry e) {
    switch (e.targetType) {
      case 'ride':
        context.go(Routes.ride(e.targetId));
      case 'driver':
        context.go(Routes.applicant(ApplicantKind.driver, e.targetId));
      case 'fleet':
        context.go(Routes.applicant(ApplicantKind.fleet, e.targetId));
      case 'customer':
        context.go(Routes.customer(e.targetId));
      case 'vehicle':
        final parts = e.targetId.split(':');
        if (parts.length == 2) context.go(Routes.vehicle(parts[0], parts[1]));
      case 'config':
        context.go(Routes.fare);
    }
  }
}
