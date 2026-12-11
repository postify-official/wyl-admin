import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/applicant.dart';
import '../../data/models/fare_config.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/driver_repository.dart';
import '../../data/models/vehicle_record.dart';
import '../../data/repositories/ride_repository.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../shared/widgets/avatar.dart';
import '../../shared/widgets/dialogs.dart';
import '../../shared/widgets/key_value.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/panel.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';
import 'document_review.dart';

class ApplicantDetailScreen extends StatefulWidget {
  const ApplicantDetailScreen({
    super.key,
    required this.kind,
    required this.id,
  });

  final ApplicantKind kind;
  final String id;

  @override
  State<ApplicantDetailScreen> createState() => _ApplicantDetailScreenState();
}

class _ApplicantDetailScreenState extends State<ApplicantDetailScreen> {
  late final Stream<Applicant?> _stream;

  @override
  void initState() {
    super.initState();
    _stream = context.read<DriverRepository>().watchApplicant(
      widget.kind,
      widget.id,
    );
  }

  DriverRepository get _repo => context.read<DriverRepository>();

  // ----- document actions

  Future<void> _approveDoc(Applicant a, ApplicantDocument d) async {
    final choice = await askDocumentApproval(context, d);
    if (choice == null || !mounted) return;
    await runAction(
      context,
      () => _repo.reviewDocument(
        a,
        d.key,
        approve: true,
        expiresAt: choice.expiresAt,
      ),
      success: '${d.title} approved.',
    );
  }

  Future<void> _rejectDoc(Applicant a, ApplicantDocument d) async {
    final reason = await askReason(
      context,
      title: 'Reject ${d.title}?',
      message: 'The reason is shown to the applicant so they can upload a better file.',
      confirmLabel: 'Reject document',
      hint: 'What is wrong with this document?',
      suggestions: const [
        'Photo is blurry or cut off',
        'Document has expired',
        'Wrong document type',
        'Name does not match the account',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.reviewDocument(a, d.key, approve: false, reason: reason),
      success: '${d.title} rejected.',
    );
  }

  Future<void> _approveAll(Applicant a) => runAction(
    context,
    () => _repo.approveAllDocuments(a),
    success: 'All uploaded documents approved.',
  );

  // ----- account decisions

  Future<void> _approve(Applicant a) async {
    if (!a.canApprove) {
      final problems = [
        if (a.missing.isNotEmpty)
          'Missing: ${a.missing.map(DocCatalog.title).join(', ')}.',
        if (a.rejectedCount > 0)
          '${a.rejectedCount} document(s) are rejected. Use “Request changes” or approve them first.',
        if (a.expiredCount > 0)
          '${a.expiredCount} document(s) have expired. Ask for a new file with “Request changes”.',
        if (a.vehicleNeedsReview && a.vehicleReview.isRejected) 'The vehicle was rejected. Approve it or send the driver back to fix it.',
      ].join('\n\n');
      await confirmAction(
        context,
        title: 'Not ready for approval',
        message: problems,
        confirmLabel: 'OK',
      );
      return;
    }
    List<String>? categories;
    if (a.isDriver) {
      final result = await showDialog<_ApproveResult>(
        context: context,
        builder: (_) => _ApproveDialog(applicant: a),
      );
      if (result == null || !mounted) return;
      categories = result.categories;
    } else {
      final ok = await confirmAction(
        context,
        title: 'Approve ${a.name}?',
        message: 'The fleet owner can start adding vehicles and drivers.',
        confirmLabel: 'Approve',
      );
      if (!ok || !mounted) return;
    }
    await runAction(
      context,
      () => _repo.approve(a, categories: categories),
      success: '${a.name} approved.',
    );
  }

  Future<void> _reject(Applicant a) async {
    final reason = await askReason(
      context,
      title: 'Reject ${a.name}?',
      message: 'The applicant sees this reason and cannot use the app.',
      confirmLabel: 'Reject',
      suggestions: const [
        'Documents could not be verified',
        'Does not meet our requirements',
        'Duplicate account',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.reject(a, reason),
      success: 'Rejected.',
    );
  }

  Future<void> _requestChanges(Applicant a) async {
    final rejected = a.documents.where((d) => d.state == DocState.rejected);
    final prefill = rejected.isEmpty
        ? ''
        : 'Please upload again: ${rejected.map((d) => '${d.title}${d.reason.isEmpty ? '' : ' (${d.reason})'}').join('; ')}.';
    final reason = await askReason(
      context,
      title: 'Ask ${a.name} to fix documents',
      message:
          'The driver returns to setup, can upload new files and submit again. '
          'This message is shown in the app.',
      confirmLabel: 'Send back',
      destructive: false,
      initial: prefill,
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.requestChanges(a, reason),
      success: 'Sent back to the driver.',
    );
  }

  Future<void> _block(Applicant a) async {
    final reason = await askReason(
      context,
      title: 'Block ${a.name}?',
      message: a.isDriver
          ? 'The driver goes offline now and cannot go online again until unblocked. '
                'A trip that is already running is not cancelled; cancel it from the ride page if needed.'
          : 'The fleet owner loses access until unblocked.',
      confirmLabel: 'Block',
      suggestions: const [
        'Safety complaint under investigation',
        'Repeated passenger complaints',
        'Documents expired',
        'Fraud suspected',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.block(a, reason),
      success: '${a.name} blocked.',
    );
  }

  Future<void> _unblock(Applicant a) async {
    final ok = await confirmAction(
      context,
      title: 'Unblock ${a.name}?',
      message: 'The account becomes active again.',
      confirmLabel: 'Unblock',
    );
    if (!ok || !mounted) return;
    await runAction(
      context,
      () => _repo.unblock(a),
      success: '${a.name} unblocked.',
    );
  }

  Future<void> _reopen(Applicant a) async {
    final reason = await askReason(
      context,
      title: 'Put ${a.name} back under review?',
      message:
          'The account moves to “Under review” so you can check the '
          'documents again. The reason is kept in the activity log.',
      confirmLabel: 'Re-open review',
      destructive: false,
      required: false,
      hint: 'Why? (optional)',
      suggestions: const [
        'Documents expired',
        'Complaint received',
        'Periodic re-check',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.reopenReview(a, reason: reason),
      success: 'Back under review.',
    );
  }

  Future<void> _vehicleDecision(Applicant a, String status) async {
    var reason = '';
    if (status != ReviewInfo.approved) {
      final changes = status == ReviewInfo.changesRequested;
      final asked = await askReason(
        context,
        title: changes ? 'Ask for vehicle changes' : 'Reject the vehicle?',
        message: changes
            ? 'The driver goes back to setup with this message and can fix the car.'
            : 'The vehicle is marked as rejected. You can still decide on the account separately.',
        confirmLabel: changes ? 'Send back' : 'Reject vehicle',
        destructive: !changes,
        suggestions: const [
          'Car is too old for this category',
          'Photos are unclear or incomplete',
          'Plate does not match the registration',
          'Vehicle fails our condition requirements',
        ],
      );
      if (asked == null || !mounted) return;
      reason = asked;
    }
    await runAction(
      context,
      () => _repo.reviewVehicle(a, status: status, reason: reason),
      success: switch (status) {
        ReviewInfo.approved => 'Vehicle approved.',
        ReviewInfo.rejected => 'Vehicle rejected.',
        _ => 'Sent back to the driver.',
      },
    );
  }

  List<Widget> _actions(Applicant a) {
    final canReopen =
        a.status == AppStatus.active ||
        a.status == AppStatus.rejected ||
        a.status == AppStatus.suspended;
    return [
      if (canReopen)
        OutlinedButton.icon(
          onPressed: () => _reopen(a),
          icon: const Icon(Icons.rule_rounded, size: 18),
          label: const Text('Re-open review'),
        ),
      ..._primaryActions(a),
    ];
  }

  List<Widget> _primaryActions(Applicant a) {
    Widget approve([String label = 'Approve']) => FilledButton.icon(
      onPressed: () => _approve(a),
      icon: const Icon(Icons.check_rounded, size: 18),
      label: Text(label),
    );
    Widget reject() => OutlinedButton.icon(
      style: OutlinedButton.styleFrom(foregroundColor: context.c.bad),
      onPressed: () => _reject(a),
      icon: const Icon(Icons.close_rounded, size: 18),
      label: const Text('Reject'),
    );
    if (a.inReview) {
      return [
        if (a.isDriver)
          OutlinedButton.icon(
            onPressed: () => _requestChanges(a),
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: const Text('Request changes'),
          ),
        reject(),
        approve(),
      ];
    }
    if (a.isActive) {
      return [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: context.c.bad),
          onPressed: () => _block(a),
          icon: const Icon(Icons.block_rounded, size: 18),
          label: Text('Block ${a.isDriver ? 'driver' : 'fleet'}'),
        ),
      ];
    }
    if (a.isBlocked) {
      return [
        FilledButton.icon(
          onPressed: () => _unblock(a),
          icon: const Icon(Icons.lock_open_rounded, size: 18),
          label: const Text('Unblock'),
        ),
      ];
    }
    if (a.status == AppStatus.rejected) return [approve('Approve after all')];
    return [reject()];
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Applicant?>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return PageScaffold(
            title: widget.kind.label,
            backTo: Routes.drivers,
            backLabel: 'All drivers',
            child: ErrorState(error: snap.error!),
          );
        }
        if (!snap.hasData)
          return const PageScaffold(title: 'Loading…', child: LoadingState());
        final a = snap.data;
        if (a == null) {
          return PageScaffold(
            title: '${widget.kind.label} not found',
            backTo: Routes.drivers,
            backLabel: 'All drivers',
            child: const Panel(
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'This account does not exist',
              ),
            ),
          );
        }
        return PageScaffold(
          title: a.name,
          subtitle: '${a.kind.label} · joined ${Fmt.date(a.createdAt)}',
          backTo: Routes.drivers,
          backLabel: 'All drivers',
          actions: _actions(a),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (a.reason.isNotEmpty && !a.isActive) _ReasonBanner(a: a),
              if (a.hasExpiryIssue && !a.inReview) _ExpiryBanner(a: a),
              LayoutBuilder(
                builder: (context, cons) {
                  final docs = DocumentReviewPanel(
                    documents: a.documents,
                    missing: a.missing,
                    onApprove: (d) => _approveDoc(a, d),
                    onReject: (d) => _rejectDoc(a, d),
                    onApproveAll: () => _approveAll(a),
                  );
                  final side = _SideColumn(
                    applicant: a,
                    onVehicle: (status) => _vehicleDecision(a, status),
                  );
                  if (cons.maxWidth < 1000) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [side, const SizedBox(height: 20), docs],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: docs),
                      const SizedBox(width: 20),
                      Expanded(flex: 3, child: side),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReasonBanner extends StatelessWidget {
  const _ReasonBanner({required this.a});
  final Applicant a;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bad = a.status == AppStatus.rejected || a.isBlocked;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bad ? c.badBg : c.warnBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: (bad ? c.bad : c.warn).tint(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 20,
            color: bad ? c.bad : c.warn,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${AppStatus.label(a.status)}: ',
                    style: context.tsBodyStrong,
                  ),
                  TextSpan(text: a.reason, style: context.tsBody),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SideColumn extends StatelessWidget {
  const _SideColumn({required this.applicant, required this.onVehicle});
  final Applicant applicant;
  final void Function(String status) onVehicle;

  @override
  Widget build(BuildContext context) {
    final a = applicant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: a.isDriver ? 'Profile' : 'Company',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Avatar(name: a.name, url: a.photoUrl, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.name, style: context.tsH2),
                        const SizedBox(height: 4),
                        StatusChip.applicant(a.status),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              KVGrid(
                columns: 2,
                children: [
                  if (!a.isDriver) KV('Owner', a.contactName),
                  KV('Phone', a.phone + (a.phoneVerified ? '  ✓' : '')),
                  KV('Email', a.email),
                  KV(
                    'Address',
                    [
                      a.street,
                      '${a.postalCode} ${a.city}'.trim(),
                    ].where((s) => s.isNotEmpty).join(', '),
                  ),
                  if (a.isDriver) KV('Type', Fmt.humanize(a.operatorType)),
                  if (a.orgNumber.isNotEmpty) KV('Org. number', a.orgNumber),
                  if (a.fleetName.isNotEmpty) KV('Fleet', a.fleetName),
                  KV('Account id', a.id, mono: true),
                ],
              ),
            ],
          ),
        ),
        if (a.isDriver && !a.vehicle.isEmpty) ...[
          const SizedBox(height: 20),
          Panel(
            title: 'Vehicle',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (a.operatorType != 'fleet_driver') ...[
                  _VehicleReview(a: a, onDecision: onVehicle),
                  const SizedBox(height: 18),
                ],
                KVGrid(
                  columns: 2,
                  children: [
                    KV('Car', a.vehicle.title),
                    KV('Plate', a.vehicle.plate, mono: true),
                    KV('Year', a.vehicle.year == 0 ? '' : '${a.vehicle.year}'),
                    KV('Colour', a.vehicle.color),
                    KV('Fuel', a.vehicle.fuelType),
                    KV(
                      'Seats',
                      a.vehicle.seats == 0 ? '' : '${a.vehicle.seats}',
                    ),
                    KV(
                      'Categories',
                      '',
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final cat
                              in (a.approvedCategories.isNotEmpty
                                  ? expandCategories(a.approvedCategories)
                                  : autoCategories(a.vehicle)))
                            StatusChip(categoryLabel(cat), Tone.neutral),
                        ],
                      ),
                    ),
                  ],
                ),
                if (a.vehicle.photos.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in a.vehicle.photos.entries)
                        InkWell(
                          onTap: () => showImageViewer(
                            context,
                            e.value,
                            'Vehicle photo: ${e.key}',
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              e.value,
                              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                              width: 82,
                              height: 62,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 82,
                                height: 62,
                                color: context.c.surfaceAlt,
                                child: const Icon(
                                  Icons.image_not_supported_outlined,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        if (!a.isDriver) ...[
          const SizedBox(height: 20),
          _FleetVehicles(fleetId: a.id),
          const SizedBox(height: 20),
          _FleetMembers(fleetId: a.id),
        ],
        if (a.isDriver && (a.isActive || a.isBlocked)) ...[
          const SizedBox(height: 20),
          _DriverPerformance(driverId: a.id),
        ],
      ],
    );
  }
}

class _FleetMembers extends StatefulWidget {
  const _FleetMembers({required this.fleetId});
  final String fleetId;

  @override
  State<_FleetMembers> createState() => _FleetMembersState();
}

class _FleetMembersState extends State<_FleetMembers> {
  late final Stream<List<FleetMemberRow>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = context.read<DriverRepository>().watchFleetMembers(
      widget.fleetId,
    );
  }

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Fleet drivers',
    padding: EdgeInsets.zero,
    child: StreamBuilder<List<FleetMemberRow>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Could not load members.', style: context.tsSmall),
          );
        }
        if (!snap.hasData) return const LoadingState(height: 90);
        final list = snap.data!;
        if (list.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text('No drivers added yet.', style: context.tsSmall),
          );
        }
        return Column(
          children: [
            for (final m in list)
              InkWell(
                onTap: () =>
                    context.go(Routes.applicant(ApplicantKind.driver, m.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Avatar(name: m.name, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          m.name.isEmpty ? m.phone : m.name,
                          style: context.tsBodyStrong,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      StatusChip.applicant(m.driverStatus),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Trips, earnings and ratings of one driver (a review aid: look here before
/// blocking someone).
class _DriverPerformance extends StatefulWidget {
  const _DriverPerformance({required this.driverId});
  final String driverId;

  @override
  State<_DriverPerformance> createState() => _DriverPerformanceState();
}

class _DriverPerformanceState extends State<_DriverPerformance> {
  late final Stream<List<Ride>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = context.read<RideRepository>().watchDriverRides(widget.driverId);
  }

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Performance',
    subtitle: 'Latest 300 rides',
    child: StreamBuilder<List<Ride>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError)
          return Text('Could not load rides.', style: context.tsSmall);
        if (!snap.hasData) return const LoadingState(height: 90);
        final rides = snap.data!;
        final done = rides
            .where((r) => r.status == RideStatus.completed)
            .toList();
        final cancelled = rides
            .where(
              (r) =>
                  r.status == RideStatus.cancelled && r.cancelledBy == 'driver',
            )
            .length;
        final rated = done.where((r) => r.rating != null).toList();
        final avg = rated.isEmpty
            ? null
            : rated.fold<int>(0, (a, r) => a + r.rating!) / rated.length;
        final earned = done.fold<int>(0, (a, r) => a + r.driverEarning);
        final low = rated.where((r) => r.isLowRated).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KVGrid(
              columns: 2,
              children: [
                KV('Completed trips', Fmt.number(done.length)),
                KV('Cancelled by driver', Fmt.number(cancelled)),
                KV(
                  'Average rating',
                  avg == null
                      ? '—'
                      : '${avg.toStringAsFixed(2)} ★ (${rated.length})',
                ),
                KV('Driver earnings', Fmt.money(earned)),
              ],
            ),
            if (low.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Low-rated trips', style: context.tsLabel),
              const SizedBox(height: 6),
              for (final r in low.take(5))
                InkWell(
                  onTap: () => context.go(Routes.ride(r.id)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: context.c.bad,
                        ),
                        const SizedBox(width: 4),
                        Text('${r.rating}', style: context.tsNum),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            Fmt.dateTime(r.createdAt),
                            style: context.tsBody,
                          ),
                        ),
                        Text(
                          '#${Fmt.shortId(r.id)}',
                          style: context.tsNum.copyWith(
                            color: context.c.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}

class _ApproveResult {
  const _ApproveResult(this.categories);

  /// Null = keep automatic categories.
  final List<String>? categories;
}

/// Confirms approval and lets the admin choose which ride categories the
/// driver may serve (default: worked out from the vehicle, as the app does).
class _ApproveDialog extends StatefulWidget {
  const _ApproveDialog({required this.applicant});
  final Applicant applicant;

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  late final List<String> _auto = autoCategories(widget.applicant.vehicle);
  late Set<String> _selected = {
    ...(widget.applicant.approvedCategories.isNotEmpty
        ? expandCategories(widget.applicant.approvedCategories)
        : _auto),
  };

  @override
  Widget build(BuildContext context) {
    final a = widget.applicant;
    final c = context.c;
    final unreviewed = a.pendingCount;
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text('Approve ${a.name}?', style: context.tsH2),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (unreviewed > 0)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.warnBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$unreviewed document(s) were not approved one by one. '
                  'Approving the account accepts them as they are.',
                  style: context.tsBody.copyWith(color: c.warn),
                ),
              ),
            if (a.vehicleNeedsReview)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.warnBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'The vehicle has not been approved yet. Approving the account '
                  'accepts the car as it is.',
                  style: context.tsBody.copyWith(color: c.warn),
                ),
              ),
            Text(
              'The driver can go online and receive rides.',
              style: context.tsBody,
            ),
            const SizedBox(height: 16),
            Text(
              'Ride categories this driver may serve',
              style: context.tsLabel,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in kRideCategories)
                  FilterChip(
                    label: Text(categoryLabel(cat)),
                    selected: _selected.contains(cat),
                    showCheckmark: true,
                    onSelected: cat == 'economy'
                        ? null
                        : (on) => setState(() {
                            final next = {..._selected};
                            on ? next.add(cat) : next.remove(cat);
                            _selected = expandCategories(next).toSet();
                          }),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Preselected from the vehicle: ${_auto.map(categoryLabel).join(', ')}. '
              'Higher classes include the lower ones.',
              style: context.tsSmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final chosen = expandCategories(_selected);
            final same =
                chosen.length == _auto.length && chosen.every(_auto.contains);
            final hadOverride = widget.applicant.approvedCategories.isNotEmpty;
            Navigator.pop(
              context,
              _ApproveResult(same && !hadOverride ? null : chosen),
            );
          },
          child: const Text('Approve'),
        ),
      ],
    );
  }
}

class _ExpiryBanner extends StatelessWidget {
  const _ExpiryBanner({required this.a});
  final Applicant a;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final expired = a.expiredCount;
    final soon = a.expiringSoonCount;
    final bad = expired > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bad ? c.badBg : c.warnBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: (bad ? c.bad : c.warn).tint(0.35)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.event_busy_outlined,
            size: 20,
            color: bad ? c.bad : c.warn,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [
                if (expired > 0) '$expired document(s) expired.',
                if (soon > 0) '$soon expire within 30 days.',
                'Consider re-opening the review.',
              ].join(' '),
              style: context.tsBody,
            ),
          ),
        ],
      ),
    );
  }
}

/// Decision on an independent driver's own car.
class _VehicleReview extends StatelessWidget {
  const _VehicleReview({required this.a, required this.onDecision});
  final Applicant a;
  final void Function(String status) onDecision;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = a.vehicleReview;
    final tone = switch (r.status) {
      ReviewInfo.approved => Tone.good,
      ReviewInfo.rejected => Tone.bad,
      _ => Tone.warn,
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Vehicle review', style: context.tsLabel),
              const Spacer(),
              StatusChip(r.label, tone),
            ],
          ),
          if (r.reason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(r.reason, style: context.tsSmall.copyWith(color: c.bad)),
          ],
          if (r.reviewedBy.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'by ${r.reviewedBy} · ${Fmt.dateTime(r.reviewedAt)}',
              style: context.tsSmall.copyWith(fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.good,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: r.isApproved
                    ? null
                    : () => onDecision(ReviewInfo.approved),
                child: const Text('Approve'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.warn,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => onDecision(ReviewInfo.changesRequested),
                child: const Text('Request changes'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.bad,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: r.isRejected
                    ? null
                    : () => onDecision(ReviewInfo.rejected),
                child: const Text('Reject'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Vehicles of a fleet owner with their review status; tap to review.
class _FleetVehicles extends StatefulWidget {
  const _FleetVehicles({required this.fleetId});
  final String fleetId;

  @override
  State<_FleetVehicles> createState() => _FleetVehiclesState();
}

class _FleetVehiclesState extends State<_FleetVehicles> {
  late final Stream<List<VehicleRecord>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = context.read<VehicleRepository>().watchForFleet(widget.fleetId);
  }

  @override
  Widget build(BuildContext context) => Panel(
    title: 'Vehicles',
    padding: EdgeInsets.zero,
    child: StreamBuilder<List<VehicleRecord>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Could not load vehicles.', style: context.tsSmall),
          );
        }
        if (!snap.hasData) return const LoadingState(height: 90);
        final list = snap.data!;
        if (list.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text('No vehicles added yet.', style: context.tsSmall),
          );
        }
        return Column(
          children: [
            for (final v in list)
              InkWell(
                onTap: () => context.go(Routes.vehicle(v.fleetId, v.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.directions_car_outlined,
                        size: 20,
                        color: context.c.muted,
                      ),
                      const SizedBox(width: 10),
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
                            Text(v.info.plate, style: context.tsSmall),
                          ],
                        ),
                      ),
                      StatusChip(
                        VehicleStatus.label(v.status),
                        switch (v.status) {
                          VehicleStatus.approved => Tone.good,
                          VehicleStatus.rejected ||
                          VehicleStatus.suspended => Tone.bad,
                          _ => Tone.warn,
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
