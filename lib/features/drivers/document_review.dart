import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/applicant.dart';
import '../../shared/widgets/panel.dart';
import '../../shared/widgets/status_chip.dart';

/// Full-screen zoomable image (pinch / scroll to zoom).
Future<void> showImageViewer(BuildContext context, String url, String title) =>
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: Image.network(
                    url,
                    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                    fit: BoxFit.contain,
                    loadingBuilder: (c, child, p) => p == null
                        ? child
                        : const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                    errorBuilder: (c, e, s) => Padding(
                      padding: const EdgeInsets.all(32),
                      child: SelectableText(
                        'This file cannot be previewed here.\n\n$url',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 16,
              right: 64,
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 8,
              child: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );

/// Result of [askDocumentApproval].
class DocApproval {
  const DocApproval(this.expiresAt);
  final DateTime? expiresAt;
}

/// Asks for the optional expiry date when approving a document that expires
/// (licence, permit, insurance...). Other documents are approved directly.
/// Returns null when the admin cancels.
Future<DocApproval?> askDocumentApproval(
  BuildContext context,
  ApplicantDocument doc,
) async {
  if (!DocCatalog.expirable(doc.key)) return const DocApproval(null);
  return showDialog<DocApproval>(
    context: context,
    builder: (_) => _ApproveDocDialog(doc: doc),
  );
}

class _ApproveDocDialog extends StatefulWidget {
  const _ApproveDocDialog({required this.doc});
  final ApplicantDocument doc;

  @override
  State<_ApproveDocDialog> createState() => _ApproveDocDialogState();
}

class _ApproveDocDialogState extends State<_ApproveDocDialog> {
  DateTime? _expiry;

  Future<void> _pick() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now.add(const Duration(days: 365)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 15)),
      helpText: 'Expiry date of the document',
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text('Approve ${widget.doc.title}', style: context.tsH2),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Optional: enter the date printed on the document. You will be '
              'warned 30 days before it runs out, and it counts as expired after.',
              style: context.tsBody,
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(
                _expiry == null ? 'Pick expiry date' : Fmt.date(_expiry),
              ),
            ),
            if (_expiry != null)
              TextButton(
                onPressed: () => setState(() => _expiry = null),
                child: const Text('No expiry date'),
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
          onPressed: () => Navigator.pop(context, DocApproval(_expiry)),
          child: const Text('Approve'),
        ),
      ],
    );
  }
}

/// Documents with approve / reject per file. Used for drivers, fleet owners
/// and fleet vehicles.
class DocumentReviewPanel extends StatelessWidget {
  const DocumentReviewPanel({
    super.key,
    required this.documents,
    required this.missing,
    required this.onApprove,
    required this.onReject,
    required this.onApproveAll,
    this.title = 'Documents',
  });

  final String title;
  final List<ApplicantDocument> documents;
  final List<String> missing;
  final Future<void> Function(ApplicantDocument doc) onApprove;
  final Future<void> Function(ApplicantDocument doc) onReject;
  final Future<void> Function() onApproveAll;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final valid = documents.where((d) => d.isValid(now)).length;
    final total = documents.length + missing.length;
    final toApprove = documents
        .where((d) => d.hasFile && d.state != DocState.approved)
        .length;
    return Panel(
      title: title,
      subtitle: '$valid of $total documents approved',
      trailing: toApprove > 0
          ? OutlinedButton.icon(
              onPressed: onApproveAll,
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: Text('Approve all ($toApprove)'),
            )
          : null,
      child: documents.isEmpty && missing.isEmpty
          ? Text('No documents uploaded.', style: context.tsSmall)
          : LayoutBuilder(
              builder: (context, cons) {
                const gap = 14.0;
                final cols = cons.maxWidth >= 760
                    ? 3
                    : (cons.maxWidth >= 480 ? 2 : 1);
                final w = (cons.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final d in documents)
                      SizedBox(
                        width: w - 0.5,
                        child: _DocCard(
                          doc: d,
                          onApprove: onApprove,
                          onReject: onReject,
                        ),
                      ),
                    for (final key in missing)
                      SizedBox(
                        width: w - 0.5,
                        child: _MissingCard(title: DocCatalog.title(key)),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _DocCard extends StatelessWidget {
  const _DocCard({
    required this.doc,
    required this.onApprove,
    required this.onReject,
  });

  final ApplicantDocument doc;
  final Future<void> Function(ApplicantDocument doc) onApprove;
  final Future<void> Function(ApplicantDocument doc) onReject;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final border = switch (doc.state) {
      DocState.approved => c.good.tint(0.5),
      DocState.rejected => c.bad.tint(0.5),
      DocState.pending => c.border,
    };
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: doc.hasFile
                ? () => showImageViewer(context, doc.url, doc.title)
                : null,
            child: Container(
              height: 150,
              color: c.surfaceAlt,
              child: doc.hasFile
                  ? Image.network(
                      doc.url,
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                      fit: BoxFit.cover,
                      loadingBuilder: (ctx, child, p) => p == null
                          ? child
                          : const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                      errorBuilder: (ctx, e, s) => Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.insert_drive_file_outlined,
                              color: c.muted,
                            ),
                            const SizedBox(height: 4),
                            Text('Tap to open', style: context.tsSmall),
                          ],
                        ),
                      ),
                    )
                  : Center(child: Text('No file', style: context.tsSmall)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doc.title,
                  style: context.tsBodyStrong,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    StatusChip.doc(doc.state, resubmitted: doc.resubmitted),
                    const Spacer(),
                    Text(Fmt.shortDate(doc.uploadedAt), style: context.tsSmall),
                  ],
                ),
                if (doc.state == DocState.rejected &&
                    doc.reason.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    doc.reason,
                    style: context.tsSmall.copyWith(color: c.bad),
                  ),
                ],
                if (doc.state != DocState.pending &&
                    doc.reviewedBy.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'by ${doc.reviewedBy} · ${Fmt.dateTime(doc.reviewedAt)}',
                    style: context.tsSmall.copyWith(fontSize: 11.5),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.good,
                          side: BorderSide(
                            color: doc.state == DocState.approved
                                ? c.good
                                : c.border,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: doc.hasFile && doc.state != DocState.approved
                            ? () => onApprove(doc)
                            : null,
                        child: const Text('Approve'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.bad,
                          side: BorderSide(
                            color: doc.state == DocState.rejected
                                ? c.bad
                                : c.border,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: doc.hasFile && doc.state != DocState.rejected
                            ? () => onReject(doc)
                            : null,
                        child: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpiryLine extends StatelessWidget {
  const _ExpiryLine({required this.doc});
  final ApplicantDocument doc;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = DateTime.now();
    final expired = doc.isExpired(now);
    final soon = doc.expiresSoon(now);
    final color = expired ? c.bad : (soon ? c.warn : c.muted);
    final text = expired
        ? 'Expired ${Fmt.date(doc.expiresAt)}'
        : soon
        ? 'Expires in ${doc.expiresAt!.difference(now).inDays} days'
        : 'Valid until ${Fmt.date(doc.expiresAt)}';
    return Row(
      children: [
        Icon(
          expired ? Icons.event_busy_outlined : Icons.event_available_outlined,
          size: 15,
          color: color,
        ),
        const SizedBox(width: 5),
        Text(text, style: context.tsSmall.copyWith(color: color)),
      ],
    );
  }
}

class _MissingCard extends StatelessWidget {
  const _MissingCard({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 150 + 112.0,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.warnBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.warn.tint(0.45)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.upload_file_outlined, color: c.warn, size: 28),
          const SizedBox(height: 8),
          Text(title, textAlign: TextAlign.center, style: context.tsBodyStrong),
          const SizedBox(height: 4),
          Text(
            'Not uploaded yet',
            style: context.tsSmall.copyWith(color: c.warn),
          ),
        ],
      ),
    );
  }
}
