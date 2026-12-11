import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

class DriverDetailPage extends ConsumerWidget {
  const DriverDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(driverProvider(id));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.error_outline_rounded, title: 'Could not load driver', message: friendlyError(e)),
      data: (d) => d == null
          ? const EmptyState(icon: Icons.search_off_rounded, title: 'Driver not found')
          : _Body(driver: d),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.driver});
  final DriverApp driver;

  DriverApp get d => driver;

  Future<void> _approve(BuildContext context, WidgetRef ref) async {
    if (!d.allDocsApproved && d.status != DriverStatus.suspended) {
      final ok = await confirmDialog(
        context,
        title: 'Approve without reviewing every document?',
        message:
            '${d.approvedRequired} of ${d.requiredDocs.length} required documents are approved '
            '(${d.uploadedRequired} uploaded). The driver can start taking rides immediately.',
        confirmLabel: 'Approve anyway',
      );
      if (!ok || !context.mounted) return;
    }
    await runAction(context, () => ref.read(repoProvider).setDriverStatus(d, DriverStatus.active),
        '${d.fullName} is now active');
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final reason = await reasonDialog(
      context,
      title: 'Reject application',
      message: 'The driver sees this reason in the app.',
      confirmLabel: 'Reject',
      suggestions: const ['Documents are not readable', 'Document expired', 'Information does not match documents', 'Missing taxi licence'],
    );
    if (reason == null || !context.mounted) return;
    await runAction(context, () => ref.read(repoProvider).setDriverStatus(d, DriverStatus.rejected, reason: reason),
        'Application rejected');
  }

  Future<void> _requestChanges(BuildContext context, WidgetRef ref) async {
    final reason = await reasonDialog(
      context,
      title: 'Ask the driver to fix something',
      message: 'The driver goes back to setup and sees your note. They can upload again and resubmit.',
      label: 'What should they change?',
      confirmLabel: 'Send back',
      destructive: false,
    );
    if (reason == null || !context.mounted) return;
    await runAction(context, () => ref.read(repoProvider).setDriverStatus(d, DriverStatus.onboarding, reason: reason),
        'Sent back to the driver');
  }

  Future<void> _suspend(BuildContext context, WidgetRef ref) async {
    final reason = await reasonDialog(
      context,
      title: 'Suspend ${d.fullName}?',
      message: 'The driver cannot go online or receive rides until you reactivate the account.',
      confirmLabel: 'Suspend',
      suggestions: const ['Safety complaint', 'Repeated cancellations', 'Documents expired', 'Under investigation'],
    );
    if (reason == null || !context.mounted) return;
    await runAction(context, () => ref.read(repoProvider).setDriverStatus(d, DriverStatus.suspended, reason: reason),
        'Driver suspended');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = d.status;
    final actions = <Widget>[
      StatusChip(s.label, s.color),
      if (s.isInReview || s == DriverStatus.rejected)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Brand.success),
          onPressed: () => _approve(context, ref),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Approve'),
        ),
      if (s.isInReview)
        OutlinedButton.icon(
          onPressed: () => _requestChanges(context, ref),
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          label: const Text('Request changes'),
        ),
      if (s.isInReview)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Brand.danger),
          onPressed: () => _reject(context, ref),
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text('Reject'),
        ),
      if (s == DriverStatus.active)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Brand.danger),
          onPressed: () => _suspend(context, ref),
          icon: const Icon(Icons.block_rounded, size: 18),
          label: const Text('Suspend'),
        ),
      if (s == DriverStatus.suspended)
        FilledButton.icon(
          onPressed: () => _approve(context, ref),
          icon: const Icon(Icons.restart_alt_rounded, size: 18),
          label: const Text('Reactivate'),
        ),
    ];

    return PageScroll(children: [
      PageHeader(
        title: d.fullName,
        subtitle: '${d.operatorLabel} · ${d.email.isEmpty ? 'no email' : d.email}',
        onBack: () => context.go('/drivers'),
        actions: actions,
      ),
      if ((s == DriverStatus.rejected || s == DriverStatus.suspended || s == DriverStatus.onboarding) &&
          (d.reason ?? '').isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _Banner(
            icon: Icons.info_outline_rounded,
            color: s == DriverStatus.onboarding ? Brand.warning : Brand.danger,
            text: 'Message shown to the driver: ${d.reason}',
          ),
        ),
      if (s == DriverStatus.onboarding)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _Banner(
            icon: Icons.hourglass_empty_rounded,
            color: context.c.muted,
            text: 'This driver is still setting up and has not submitted the application for review.',
          ),
        ),
      TwoColumn(
        leftFlex: 3,
        rightFlex: 2,
        left: Column(children: [
          _DocumentsPanel(driver: d),
          const SizedBox(height: 16),
          _TripsPanel(driverId: d.id),
        ]),
        right: Column(children: [
          _ChecklistPanel(driver: d),
          const SizedBox(height: 16),
          _PerformancePanel(driverId: d.id),
          const SizedBox(height: 16),
          _DetailsPanel(driver: d),
          const SizedBox(height: 16),
          _VehiclePanel(driver: d),
          const SizedBox(height: 16),
          _CategoriesPanel(driver: d),
        ]),
      ),
    ]);
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ]),
      );
}

// ------------------------------------------------------------------ documents

class _DocumentsPanel extends ConsumerWidget {
  const _DocumentsPanel({required this.driver});
  final DriverApp driver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = driver;
    Widget group(String title, List<String> keys) {
      final keysToShow = keys.where((k) => d.requiredDocs.contains(k) || d.documents.containsKey(k)).toList();
      if (keysToShow.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Text(title, style: TextStyle(color: context.c.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ),
        ResponsiveGrid(minTileWidth: 210, spacing: 14, children: [
          for (final k in keysToShow) _DocCard(driver: d, docKey: k, doc: d.documents[k]),
        ]),
        const SizedBox(height: 14),
      ]);
    }

    return Panel(
      title: 'Documents',
      trailing: Text('${d.approvedRequired}/${d.requiredDocs.length} approved',
          style: TextStyle(color: context.c.muted, fontWeight: FontWeight.w600)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        group('DRIVER DOCUMENTS', DocSpec.driver),
        group('VEHICLE DOCUMENTS', DocSpec.vehicle),
        ...[
          for (final k in d.documents.keys.where((k) => !DocSpec.driver.contains(k) && !DocSpec.vehicle.contains(k)))
            group('OTHER', [k]),
        ],
      ]),
    );
  }
}

class _DocCard extends ConsumerWidget {
  const _DocCard({required this.driver, required this.docKey, required this.doc});
  final DriverApp driver;
  final String docKey;
  final DriverDoc? doc;

  Future<void> _review(BuildContext context, WidgetRef ref, DocReview r) async {
    var note = '';
    if (r == DocReview.rejected) {
      final n = await reasonDialog(
        context,
        title: 'Reject ${doc!.title}',
        message: 'Explain what is wrong so the driver can upload a better photo.',
        label: 'Note for the driver',
        confirmLabel: 'Reject document',
        suggestions: const ['Photo is blurry', 'Document is cut off', 'Document is expired', 'Wrong document'],
      );
      if (n == null || !context.mounted) return;
      note = n;
    }
    await runAction(context, () => ref.read(repoProvider).reviewDocument(driver, docKey, r, note: note),
        r == DocReview.approved ? 'Document approved' : 'Document rejected');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = doc?.title ?? DocSpec.titles[docKey] ?? docKey;
    final review = doc?.review ?? DocReview.pending;
    final (Color color, String label) = switch (review) {
      DocReview.approved => (Brand.success, 'Approved'),
      DocReview.rejected => (Brand.danger, 'Rejected'),
      DocReview.pending => (Brand.warning, 'To review'),
    };

    return Container(
      decoration: BoxDecoration(
        color: context.c.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: review == DocReview.rejected ? Brand.danger.withOpacity(0.5) : context.c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 4 / 3,
          child: doc == null || doc!.url.isEmpty
              ? Container(
                  color: context.c.surface,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.upload_file_rounded, color: context.c.muted),
                    const SizedBox(height: 6),
                    Text('Not uploaded', style: TextStyle(color: context.c.muted)),
                  ]),
                )
              : InkWell(
                  onTap: () => showDocViewer(context, doc!),
                  child: Stack(fit: StackFit.expand, children: [
                    NetImage(url: doc!.url),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 18),
                      ),
                    ),
                  ]),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            const SizedBox(height: 6),
            if (doc != null) ...[
              StatusChip(label, color, dense: true),
              if (doc!.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(doc!.note, style: TextStyle(color: context.c.muted, fontSize: 12)),
                ),
              if (doc!.url.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: EdgeInsets.zero,
                            foregroundColor: Brand.success),
                        onPressed: review == DocReview.approved ? null : () => _review(context, ref, DocReview.approved),
                        child: const Text('Approve'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: EdgeInsets.zero,
                            foregroundColor: Brand.danger),
                        onPressed: review == DocReview.rejected ? null : () => _review(context, ref, DocReview.rejected),
                        child: const Text('Reject'),
                      ),
                    ),
                  ]),
                ),
            ] else
              StatusChip('Missing', context.c.muted, dense: true),
          ]),
        ),
      ]),
    );
  }
}

/// Network image that still works on Flutter web when the storage bucket has
/// no CORS rule (falls back to a plain HTML image element).
class NetImage extends StatelessWidget {
  const NetImage({super.key, required this.url, this.fit = BoxFit.cover});
  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      loadingBuilder: (c, child, progress) => progress == null
          ? child
          : const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4))),
      errorBuilder: (c, e, s) => Container(
        color: context.c.surface,
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.broken_image_outlined, color: context.c.muted),
          const SizedBox(height: 4),
          Text('Could not load', style: TextStyle(color: context.c.muted, fontSize: 12)),
        ]),
      ),
    );
  }
}

void showDocViewer(BuildContext context, DriverDoc doc) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: Colors.black,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 1000,
        height: 720,
        child: Column(children: [
          Container(
            color: const Color(0xFF111111),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              Expanded(child: Text(doc.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
              TextButton.icon(
                onPressed: () => openUrl(doc.url),
                icon: const Icon(Icons.open_in_new_rounded, size: 18, color: Colors.white),
                label: const Text('Open in new tab', style: TextStyle(color: Colors.white)),
              ),
              IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Colors.white)),
            ]),
          ),
          Expanded(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 6,
              child: Center(child: NetImage(url: doc.url, fit: BoxFit.contain)),
            ),
          ),
        ]),
      ),
    ),
  );
}

// ------------------------------------------------------------------ side panels

class _ChecklistPanel extends StatelessWidget {
  const _ChecklistPanel({required this.driver});
  final DriverApp driver;

  @override
  Widget build(BuildContext context) {
    final d = driver;
    final vehicleFilled = d.vehicle.keys.any((k) => k != 'photos');
    final items = <(String, bool, String)>[
      ('Agreement signed', d.hasAgreement, ''),
      ('Profile photo', d.photoUrl.isNotEmpty, ''),
      ('Driver documents', DocSpec.driver.every(d.documents.containsKey),
          '${DocSpec.driver.where(d.documents.containsKey).length}/${DocSpec.driver.length}'),
      if (!d.isFleetDriver) ('Vehicle details', vehicleFilled, ''),
      if (!d.isFleetDriver)
        ('Vehicle documents', DocSpec.vehicle.every(d.documents.containsKey),
            '${DocSpec.vehicle.where(d.documents.containsKey).length}/${DocSpec.vehicle.length}'),
      if (d.isFleetDriver) ('Joined a fleet', d.fleetName.isNotEmpty, d.fleetName),
      ('Phone verified', d.phoneVerified, ''),
    ];
    final done = items.where((i) => i.$2).length;
    return Panel(
      title: 'Application checklist',
      trailing: Text('$done/${items.length}', style: TextStyle(color: context.c.muted, fontWeight: FontWeight.w600)),
      child: Column(children: [
        for (final (label, ok, extra) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Icon(ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  size: 20, color: ok ? Brand.success : context.c.muted),
              const SizedBox(width: 10),
              Expanded(child: Text(label)),
              if (extra.isNotEmpty) Text(extra, style: TextStyle(color: context.c.muted)),
            ]),
          ),
      ]),
    );
  }
}

class _PerformancePanel extends ConsumerWidget {
  const _PerformancePanel({required this.driverId});
  final String driverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rides = ref.watch(driverRidesProvider(driverId)).valueOrNull ?? const <AdminRide>[];
    final done = rides.where((r) => r.status == RideStatus.completed).toList();
    final cancelled = rides.where((r) => r.cancelledBy == 'driver').length;
    final earned = done.fold<int>(0, (s, r) => s + r.driverEarning);
    final rated = done.where((r) => r.rating != null).toList();
    final avg = rated.isEmpty ? null : rated.fold<int>(0, (s, r) => s + r.rating!) / rated.length;

    Widget cell(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text(label, style: TextStyle(color: context.c.muted, fontSize: 12)),
          ]),
        );

    return Panel(
      title: 'Performance',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          cell('Completed trips', '${done.length}'),
          cell('Earned', fmtMoney(earned)),
          cell('Cancelled by driver', '$cancelled'),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          if (avg == null)
            Text('No ratings yet', style: TextStyle(color: context.c.muted))
          else ...[
            Stars(avg, size: 20),
            const SizedBox(width: 8),
            Text(avg.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('  (${rated.length} ratings)', style: TextStyle(color: context.c.muted)),
          ],
        ]),
        const SizedBox(height: 4),
        Text('Based on the latest ${rides.length} trips.', style: TextStyle(color: context.c.muted, fontSize: 12)),
      ]),
    );
  }
}

class _DetailsPanel extends StatelessWidget {
  const _DetailsPanel({required this.driver});
  final DriverApp driver;

  @override
  Widget build(BuildContext context) {
    final d = driver;
    final addr = [d.address['street'], d.address['postalCode'], d.address['city']]
        .whereType<String>()
        .where((e) => e.isNotEmpty)
        .join(', ');
    return Panel(
      title: 'Details',
      child: Column(children: [
        InfoRow('Phone', d.phone, child: Row(children: [
          Flexible(child: SelectableText(d.phone.isEmpty ? '-' : d.phone, style: const TextStyle(fontWeight: FontWeight.w500))),
          if (d.phoneVerified) const Padding(
            padding: EdgeInsets.only(left: 6),
            child: Tooltip(message: 'Verified by SMS', child: Icon(Icons.verified_rounded, size: 16, color: Brand.success)),
          ),
        ])),
        InfoRow('Email', d.email),
        InfoRow('Address', addr),
        InfoRow('Type', d.operatorLabel),
        if (d.fleetName.isNotEmpty) InfoRow('Fleet', d.fleetName),
        InfoRow('Joined', fmtDateTime(d.createdAt)),
        InfoRow('Submitted', fmtDateTime(d.submittedAt)),
        if (d.reviewedAt != null) InfoRow('Last review', '${fmtDateTime(d.reviewedAt)}${d.reviewedBy == null ? '' : '\nby ${d.reviewedBy}'}'),
        InfoRow('Driver ID', d.id),
      ]),
    );
  }
}

class _VehiclePanel extends StatelessWidget {
  const _VehiclePanel({required this.driver});
  final DriverApp driver;

  @override
  Widget build(BuildContext context) {
    final d = driver;
    if (d.isFleetDriver) {
      return Panel(
        title: 'Vehicle',
        child: Text('Fleet drivers use a vehicle owned by their fleet${d.fleetName.isEmpty ? '' : ' (${d.fleetName})'}.',
            style: TextStyle(color: context.c.muted)),
      );
    }
    final entries = d.vehicle.entries
        .where((e) => e.key != 'photos' && (e.value is String || e.value is num || e.value is bool))
        .toList();
    final photos = d.vehicle['photos'] is Map
        ? (d.vehicle['photos'] as Map).values.whereType<Map>().map((m) => '${m['url'] ?? ''}').where((u) => u.isNotEmpty).toList()
        : <String>[];
    return Panel(
      title: 'Vehicle',
      child: entries.isEmpty && photos.isEmpty
          ? Text('No vehicle details entered yet.', style: TextStyle(color: context.c.muted))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final e in entries) InfoRow(humanize(e.key), '${e.value}'),
              if (photos.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 78,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: photos.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => InkWell(
                      onTap: () => showDocViewer(context, DriverDoc(key: 'photo$i', title: 'Vehicle photo ${i + 1}', group: 'vehicle', url: photos[i])),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(width: 104, child: NetImage(url: photos[i])),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
    );
  }
}

class _CategoriesPanel extends ConsumerStatefulWidget {
  const _CategoriesPanel({required this.driver});
  final DriverApp driver;

  @override
  ConsumerState<_CategoriesPanel> createState() => _CategoriesPanelState();
}

class _CategoriesPanelState extends ConsumerState<_CategoriesPanel> {
  late Set<String> _selected = {...widget.driver.approvedCategories};
  bool _saving = false;

  bool get _dirty {
    final a = {...widget.driver.approvedCategories};
    return a.length != _selected.length || !a.containsAll(_selected);
  }

  @override
  void didUpdateWidget(covariant _CategoriesPanel old) {
    super.didUpdateWidget(old);
    if (!_dirty || old.driver.id != widget.driver.id) {
      _selected = {...widget.driver.approvedCategories};
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ordered = RideCategories.all.where(_selected.contains).toList();
    await runAction(context, () => ref.read(repoProvider).setApprovedCategories(widget.driver, ordered),
        'Ride categories saved');
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'Ride categories',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          _selected.isEmpty
              ? 'Automatic: the app works out the categories from the vehicle (seats, year, fuel type).'
              : 'Fixed by admin. Higher categories also serve the lower ones.',
          style: TextStyle(color: context.c.muted, fontSize: 12.5, height: 1.4),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in RideCategories.all)
            FilterChip(
              label: Text(capitalize(c)),
              selected: _selected.contains(c),
              onSelected: (v) => setState(() => v ? _selected.add(c) : _selected.remove(c)),
            ),
        ]),
        if (_dirty) ...[
          const SizedBox(height: 14),
          Row(children: [
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              child: const Text('Save'),
            ),
            const SizedBox(width: 10),
            TextButton(
              onPressed: () => setState(() => _selected = {...widget.driver.approvedCategories}),
              child: const Text('Undo'),
            ),
          ]),
        ],
      ]),
    );
  }
}

class _TripsPanel extends ConsumerWidget {
  const _TripsPanel({required this.driverId});
  final String driverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(driverRidesProvider(driverId));
    return Panel(
      title: 'Recent trips',
      child: async.when(
        loading: () => const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => Text(friendlyError(e)),
        data: (rides) => rides.isEmpty
            ? Text('This driver has no trips yet.', style: TextStyle(color: context.c.muted))
            : Column(children: [
                for (final r in rides.take(8))
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => context.go('/rides/${r.id}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                      child: Row(children: [
                        Expanded(child: TwoLine('${r.pickup.address} → ${r.dropoff.address}', fmtDateTime(r.createdAt))),
                        const SizedBox(width: 10),
                        if (r.rating != null) ...[Stars(r.rating!.toDouble(), size: 14), const SizedBox(width: 10)],
                        Text(fmtMoney(r.fare, r.currency), style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(width: 10),
                        StatusChip(r.status.label, r.status.color, dense: true),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }
}
