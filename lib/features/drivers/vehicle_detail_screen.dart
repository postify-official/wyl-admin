import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/applicant.dart';
import '../../data/models/vehicle_record.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../shared/widgets/dialogs.dart';
import '../../shared/widgets/key_value.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/panel.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';
import 'document_review.dart';

/// Review of one fleet vehicle: papers, photos, and the status decision
/// (approve, reject, block / unblock, re-open review).
class VehicleDetailScreen extends StatefulWidget {
  const VehicleDetailScreen({
    super.key,
    required this.fleetId,
    required this.vehicleId,
  });

  final String fleetId;
  final String vehicleId;

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen> {
  late final Stream<VehicleRecord?> _stream;

  @override
  void initState() {
    super.initState();
    _stream = context.read<VehicleRepository>().watch(
      widget.fleetId,
      widget.vehicleId,
    );
  }

  VehicleRepository get _repo => context.read<VehicleRepository>();

  Future<void> _approveDoc(VehicleRecord v, ApplicantDocument d) async {
    final choice = await askDocumentApproval(context, d);
    if (choice == null || !mounted) return;
    await runAction(
      context,
      () => _repo.reviewDocument(
        v,
        d.key,
        approve: true,
        expiresAt: choice.expiresAt,
      ),
      success: '${d.title} approved.',
    );
  }

  Future<void> _rejectDoc(VehicleRecord v, ApplicantDocument d) async {
    final reason = await askReason(
      context,
      title: 'Reject ${d.title}?',
      message: 'The reason is kept on the vehicle so the owner can upload a better file.',
      confirmLabel: 'Reject document',
      hint: 'What is wrong with this document?',
      suggestions: const [
        'Photo is blurry or cut off',
        'Document has expired',
        'Plate does not match the vehicle',
        'Wrong document type',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.reviewDocument(v, d.key, approve: false, reason: reason),
      success: '${d.title} rejected.',
    );
  }

  Future<void> _approve(VehicleRecord v) async {
    if (!v.canApprove) {
      await confirmAction(
        context,
        title: 'Not ready for approval',
        message: [
          if (v.rejectedCount > 0)
            '${v.rejectedCount} document(s) are rejected.',
          if (v.expiredCount > 0) '${v.expiredCount} document(s) have expired.',
        ].join('\n'),
        confirmLabel: 'OK',
      );
      return;
    }
    final notes = [
      if (v.missing.isNotEmpty)
        'Not uploaded: ${v.missing.map(DocCatalog.title).join(', ')}.',
      if (v.pendingCount > 0)
        '${v.pendingCount} document(s) were not approved one by one.',
    ];
    final ok = await confirmAction(
      context,
      title: 'Approve ${v.title}?',
      message: [
        ...notes,
        'The vehicle can be given to a driver in the fleet.',
      ].join('\n\n'),
      confirmLabel: 'Approve vehicle',
    );
    if (!ok || !mounted) return;
    await runAction(
      context,
      () => _repo.approve(v),
      success: 'Vehicle approved.',
    );
  }

  Future<void> _reject(VehicleRecord v) async {
    final reason = await askReason(
      context,
      title: 'Reject ${v.title}?',
      message: 'The vehicle cannot be used until you approve it again.',
      confirmLabel: 'Reject vehicle',
      suggestions: const [
        'Vehicle is too old for our requirements',
        'Documents could not be verified',
        'Vehicle fails our condition requirements',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.reject(v, reason),
      success: 'Vehicle rejected.',
    );
  }

  Future<void> _block(VehicleRecord v) async {
    final reason = await askReason(
      context,
      title: 'Block ${v.title}?',
      message: v.hasDriver
          ? 'The vehicle is taken out of service. The driver assigned to it is not removed automatically.'
          : 'The vehicle is taken out of service.',
      confirmLabel: 'Block vehicle',
      suggestions: const [
        'Safety inspection failed',
        'Insurance lapsed',
        'Damage reported',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => _repo.block(v, reason),
      success: 'Vehicle blocked.',
    );
  }

  Future<void> _unblock(VehicleRecord v) async {
    final ok = await confirmAction(
      context,
      title: 'Unblock ${v.title}?',
      message: 'The vehicle becomes approved again.',
      confirmLabel: 'Unblock',
    );
    if (!ok || !mounted) return;
    await runAction(
      context,
      () => _repo.unblock(v),
      success: 'Vehicle unblocked.',
    );
  }

  Future<void> _reopen(VehicleRecord v) async {
    final reason = await askReason(
      context,
      title: 'Put ${v.title} back under review?',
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
      () => _repo.reopen(v, reason),
      success: 'Back under review.',
    );
  }

  List<Widget> _actions(VehicleRecord v) {
    final bad = context.c.bad;
    Widget approve([String label = 'Approve']) => FilledButton.icon(
      onPressed: () => _approve(v),
      icon: const Icon(Icons.check_rounded, size: 18),
      label: Text(label),
    );
    final reopen = OutlinedButton.icon(
      onPressed: () => _reopen(v),
      icon: const Icon(Icons.rule_rounded, size: 18),
      label: const Text('Re-open review'),
    );
    switch (v.status) {
      case VehicleStatus.approved:
        return [
          reopen,
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: bad),
            onPressed: () => _block(v),
            icon: const Icon(Icons.block_rounded, size: 18),
            label: const Text('Block vehicle'),
          ),
        ];
      case VehicleStatus.suspended:
        return [
          reopen,
          FilledButton.icon(
            onPressed: () => _unblock(v),
            icon: const Icon(Icons.lock_open_rounded, size: 18),
            label: const Text('Unblock'),
          ),
        ];
      case VehicleStatus.rejected:
        return [reopen, approve('Approve after all')];
      default:
        return [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: bad),
            onPressed: () => _reject(v),
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('Reject'),
          ),
          approve(),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<VehicleRecord?>(
      stream: _stream,
      builder: (context, snap) {
        const back = Routes.drivers;
        if (snap.hasError) {
          return PageScaffold(
            title: 'Vehicle',
            backTo: back,
            backLabel: 'All drivers',
            child: ErrorState(error: snap.error!),
          );
        }
        if (!snap.hasData) {
          return const PageScaffold(title: 'Loading…', child: LoadingState());
        }
        final v = snap.data;
        if (v == null) {
          return PageScaffold(
            title: 'Vehicle not found',
            backTo: back,
            backLabel: 'All drivers',
            child: const Panel(
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'This vehicle does not exist',
              ),
            ),
          );
        }
        return PageScaffold(
          title: v.title,
          subtitle: [
            if (v.info.plate.isNotEmpty) v.info.plate,
            vehicleSubtitle(v),
          ].where((s) => s.isNotEmpty).join(' · '),
          backTo: back,
          backLabel: 'All drivers',
          actions: _actions(v),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (v.reason.isNotEmpty && !v.approved) _Banner(v: v),
              if (v.hasExpiryIssue && v.approved) _ExpiryNote(v: v),
              LayoutBuilder(
                builder: (context, cons) {
                  final docs = DocumentReviewPanel(
                    title: 'Vehicle documents',
                    documents: v.documents,
                    missing: v.missing,
                    onApprove: (d) => _approveDoc(v, d),
                    onReject: (d) => _rejectDoc(v, d),
                    onApproveAll: () => runAction(
                      context,
                      () => _repo.approveAllDocuments(v),
                      success: 'All uploaded documents approved.',
                    ),
                  );
                  final side = _Side(v: v);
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

class _Banner extends StatelessWidget {
  const _Banner({required this.v});
  final VehicleRecord v;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bad = v.status == VehicleStatus.rejected || v.blocked;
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
                    text: '${VehicleStatus.label(v.status)}: ',
                    style: context.tsBodyStrong,
                  ),
                  TextSpan(text: v.reason, style: context.tsBody),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpiryNote extends StatelessWidget {
  const _ExpiryNote({required this.v});
  final VehicleRecord v;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bad = v.expiredCount > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bad ? c.badBg : c.warnBg,
        borderRadius: BorderRadius.circular(10),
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
                if (v.expiredCount > 0)
                  '${v.expiredCount} document(s) expired.',
                if (v.expiringSoonCount > 0)
                  '${v.expiringSoonCount} expire within 30 days.',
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

class _Side extends StatelessWidget {
  const _Side({required this.v});
  final VehicleRecord v;

  static String _slot(String key) => switch (key) {
    'photoFront' || 'front' => 'Front',
    'photoBack' || 'back' => 'Back',
    'photoLeft' || 'left' => 'Left side',
    'photoRight' || 'right' => 'Right side',
    'photoInterior' || 'interior' => 'Interior',
    _ => Fmt.humanize(key),
  };

  @override
  Widget build(BuildContext context) {
    final i = v.info;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Vehicle',
          trailing: StatusChip(
            VehicleStatus.label(v.status),
            switch (v.status) {
              VehicleStatus.approved => Tone.good,
              VehicleStatus.rejected || VehicleStatus.suspended => Tone.bad,
              _ => Tone.warn,
            },
          ),
          child: KVGrid(
            columns: 2,
            children: [
              KV('Car', v.title),
              KV('Plate', i.plate, mono: true),
              KV('Year', i.year == 0 ? '' : '${i.year}'),
              KV('Colour', i.color),
              KV('Fuel', Fmt.humanize(i.fuelType)),
              KV('Seats', i.seats == 0 ? '' : '${i.seats}'),
              KV('Added', Fmt.date(v.createdAt)),
              KV('Vehicle id', v.id, mono: true),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          title: 'Owner and driver',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Fleet owner', style: context.tsLabel),
              const SizedBox(height: 4),
              LinkText(
                'Open fleet record',
                onTap: () => context.go(
                  Routes.applicant(ApplicantKind.fleet, v.fleetId),
                ),
              ),
              const SizedBox(height: 16),
              Text('Assigned driver', style: context.tsLabel),
              const SizedBox(height: 4),
              v.hasDriver
                  ? LinkText(
                      'Open driver',
                      onTap: () => context.go(
                        Routes.applicant(ApplicantKind.driver, v.assignedTo!),
                      ),
                    )
                  : Text(
                      'Nobody yet',
                      style: context.tsSmall.copyWith(fontSize: 13.5),
                    ),
            ],
          ),
        ),
        if (i.photos.isNotEmpty) ...[
          const SizedBox(height: 20),
          Panel(
            title: 'Photos',
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final e in i.photos.entries)
                  InkWell(
                    onTap: () => showImageViewer(
                      context,
                      e.value,
                      '${v.title}: ${_slot(e.key)}',
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            e.value,
                            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                            width: 110,
                            height: 80,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 110,
                              height: 80,
                              color: context.c.surfaceAlt,
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(_slot(e.key), style: context.tsSmall),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
