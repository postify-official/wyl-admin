import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/applicant.dart';
import '../../data/models/ride.dart';

enum Tone { good, warn, bad, info, neutral }

/// Small coloured label for a status. Colour is never the only signal: the
/// text always names the state.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, this.tone, {super.key, this.dot = false});

  final String label;
  final Tone tone;

  /// A leading dot, used for "live" states.
  final bool dot;

  factory StatusChip.ride(RideStatus s, {Key? key}) => StatusChip(
    s.label,
    switch (s) {
      RideStatus.searching => Tone.warn,
      RideStatus.accepted || RideStatus.arrived => Tone.info,
      RideStatus.inProgress => Tone.info,
      RideStatus.completed => Tone.good,
      RideStatus.cancelled => Tone.bad,
      RideStatus.expired => Tone.neutral,
    },
    key: key,
    dot: s.isActive,
  );

  factory StatusChip.applicant(String status, {Key? key}) =>
      StatusChip(AppStatus.label(status), switch (status) {
        AppStatus.active => Tone.good,
        AppStatus.pendingReview || AppStatus.activationReview => Tone.warn,
        AppStatus.rejected || AppStatus.suspended => Tone.bad,
        _ => Tone.neutral,
      }, key: key);

  factory StatusChip.doc(DocState s, {bool resubmitted = false, Key? key}) =>
      StatusChip(
        resubmitted
            ? 'Re-uploaded'
            : switch (s) {
                DocState.approved => 'Approved',
                DocState.rejected => 'Rejected',
                DocState.pending => 'To review',
              },
        resubmitted
            ? Tone.info
            : switch (s) {
                DocState.approved => Tone.good,
                DocState.rejected => Tone.bad,
                DocState.pending => Tone.warn,
              },
        key: key,
      );

  factory StatusChip.payment(String status, {Key? key}) {
    final label = status.isEmpty ? 'Unknown' : status.replaceAll('_', ' ');
    final text = label[0].toUpperCase() + label.substring(1);
    return StatusChip(text, switch (status) {
      'paid' => Tone.good,
      'authorized' => Tone.info,
      'failed' => Tone.bad,
      'refunded' || 'partially_refunded' => Tone.warn,
      _ => Tone.neutral,
    }, key: key);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (Color fg, Color bg) = switch (tone) {
      Tone.good => (c.good, c.goodBg),
      Tone.warn => (c.warn, c.warnBg),
      Tone.bad => (c.bad, c.badBg),
      Tone.info => (c.info, c.infoBg),
      Tone.neutral => (c.muted, c.surfaceAlt),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: tone == Tone.neutral ? Border.all(color: c.border) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
