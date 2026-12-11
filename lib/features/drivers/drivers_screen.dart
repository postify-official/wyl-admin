import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/applicant.dart';
import '../../data/models/live_driver.dart';
import '../../data/repositories/driver_repository.dart';
import '../../data/repositories/live_repository.dart';
import '../../shared/widgets/avatar.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/responsive_table.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';
import 'vehicles_tab.dart';

class DriversScreen extends StatefulWidget {
  const DriversScreen({super.key});

  @override
  State<DriversScreen> createState() => _DriversScreenState();
}

enum _Tab { drivers, fleets, vehicles }

class _DriversScreenState extends State<DriversScreen> {
  _Tab _tab = _Tab.drivers;
  ApplicantKind get _kind =>
      _tab == _Tab.fleets ? ApplicantKind.fleet : ApplicantKind.driver;
  String _status = 'all';
  String _query = '';
  late Stream<List<Applicant>> _stream;
  late final Stream<List<LiveDriver>> _live;

  @override
  void initState() {
    super.initState();
    _stream = context.read<DriverRepository>().watchApplicants(_kind);
    _live = context.read<LiveRepository>().watchOnlineDrivers();
  }

  void _setTab(_Tab t) => setState(() {
    _tab = t;
    _status = 'all';
    _query = '';
    if (t != _Tab.vehicles) {
      _stream = context.read<DriverRepository>().watchApplicants(_kind);
    }
  });

  bool _matches(Applicant a, String status) {
    switch (status) {
      case 'all':
        return true;
      case AppStatus.pendingReview:
        return a.inReview;
      case 'expiring':
        return a.hasExpiryIssue;
      default:
        return a.status == status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Drivers',
      subtitle:
          'Review documents, approve accounts and block or unblock drivers.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UnderlineTabs<_Tab>(
            value: _tab,
            options: const {
              _Tab.drivers: 'Drivers',
              _Tab.fleets: 'Fleet owners',
              _Tab.vehicles: 'Fleet vehicles',
            },
            onChanged: _setTab,
          ),
          const SizedBox(height: 16),
          if (_tab == _Tab.vehicles)
            const VehiclesTab()
          else
            StreamView<List<Applicant>>(
              stream: _stream,
              builder: (context, all) => StreamBuilder<List<LiveDriver>>(
                stream: _live,
                builder: (context, liveSnap) {
                  final now = DateTime.now();
                  final online = {
                    for (final d in (liveSnap.data ?? const <LiveDriver>[]))
                      if (d.isLive(now)) d.uid,
                  };
                  return _body(context, all, online);
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, List<Applicant> all, Set<String> online) {
    int count(String s) => all.where((a) => _matches(a, s)).length;
    final q = _query.trim().toLowerCase();
    final list =
        all
            .where(
              (a) =>
                  _matches(a, _status) &&
                  (q.isEmpty || a.searchText.contains(q)),
            )
            .toList()
          ..sort((a, b) {
            // Accounts under review first, then newest.
            if (a.inReview != b.inReview) return a.inReview ? -1 : 1;
            return (b.createdAt ?? DateTime(2000)).compareTo(
              a.createdAt ?? DateTime(2000),
            );
          });

    final chips = <String, String>{
      'all': 'All',
      AppStatus.pendingReview: 'Under review',
      AppStatus.active: 'Active',
      AppStatus.onboarding: 'Setting up',
      AppStatus.rejected: 'Rejected',
      AppStatus.suspended: 'Blocked',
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
              hint: _kind == ApplicantKind.driver
                  ? 'Search name, phone, email, plate'
                  : 'Search company, owner, org. number',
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
        ResponsiveTable<Applicant>(
          items: list,
          resetKey: '$_kind$_status$_query',
          onTap: (a) => context.go(Routes.applicant(a.kind, a.id)),
          emptyIcon: Icons.badge_outlined,
          emptyTitle: 'No accounts match',
          emptyMessage: 'Change the status filter or the search.',
          columns: [
            TableColumn(
              label: _kind == ApplicantKind.driver ? 'Driver' : 'Fleet',
              flex: 4,
              cell: (context, a) => Row(
                children: [
                  Avatar(name: a.name, url: a.photoUrl, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.tsBodyStrong,
                              ),
                            ),
                            if (online.contains(a.id)) ...[
                              const SizedBox(width: 6),
                              Tooltip(
                                message: 'Online now',
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: context.c.live,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          a.isDriver
                              ? (a.phone.isEmpty ? a.email : a.phone)
                              : a.contactName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.tsSmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            TableColumn(
              label: 'Status',
              width: 130,
              cell: (context, a) => StatusChip.applicant(a.status),
            ),
            TableColumn(
              label: _kind == ApplicantKind.driver ? 'Vehicle' : 'Organisation',
              flex: 3,
              cell: (context, a) =>
                  a.isDriver ? _vehicle(context, a) : _org(context, a),
            ),
            TableColumn(
              label: 'Documents',
              flex: 2,
              cell: (context, a) => _docs(context, a),
            ),
            TableColumn(
              label: 'Joined',
              width: 110,
              cell: (context, a) =>
                  Text(Fmt.date(a.createdAt), style: context.tsSmall),
            ),
          ],
          compactBuilder: (context, a) => Row(
            children: [
              Avatar(name: a.name, url: a.photoUrl, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.tsBodyStrong,
                    ),
                    Text(
                      '${a.approvedCount}/${a.requiredCount} documents approved',
                      style: context.tsSmall,
                    ),
                  ],
                ),
              ),
              StatusChip.applicant(a.status),
            ],
          ),
        ),
      ],
    );
  }

  Widget _vehicle(BuildContext context, Applicant a) {
    if (a.vehicle.isEmpty) {
      return Text(
        a.operatorType == 'fleet_driver' ? 'Fleet vehicle' : '—',
        style: context.tsSmall,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          a.vehicle.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.tsBody,
        ),
        Text(a.vehicle.plate, style: context.tsSmall),
      ],
    );
  }

  Widget _org(BuildContext context, Applicant a) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(a.orgNumber.isEmpty ? '—' : a.orgNumber, style: context.tsBody),
      Text(a.city, style: context.tsSmall),
    ],
  );

  Widget _docs(BuildContext context, Applicant a) {
    final c = context.c;
    final total = a.requiredCount == 0 ? 1 : a.requiredCount;
    final need = a.pendingCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${a.approvedCount}/${a.requiredCount}',
              style: context.tsNum.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 8),
            if (a.rejectedCount > 0)
              Text(
                '${a.rejectedCount} rejected',
                style: context.tsSmall.copyWith(color: c.bad),
              )
            else if (need > 0 && a.inReview)
              Text(
                '$need to review',
                style: context.tsSmall.copyWith(color: c.warn),
              )
            else if (a.missing.isNotEmpty)
              Text('${a.missing.length} missing', style: context.tsSmall),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: a.approvedCount / total,
            minHeight: 4,
            backgroundColor: c.border,
            color: a.approvedCount == a.requiredCount ? c.good : c.primary,
          ),
        ),
      ],
    );
  }
}
