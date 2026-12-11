import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/applicant.dart';
import '../../data/models/chat_line.dart';
import '../../data/models/fare_config.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/ride_repository.dart';
import '../../shared/widgets/dialogs.dart';
import '../../shared/widgets/key_value.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/panel.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';
import 'reassign_dialog.dart';
import 'ride_map.dart';

class RideDetailScreen extends StatefulWidget {
  const RideDetailScreen({super.key, required this.rideId});
  final String rideId;

  @override
  State<RideDetailScreen> createState() => _RideDetailScreenState();
}

class _RideDetailScreenState extends State<RideDetailScreen> {
  late final Stream<Ride?> _ride;
  late final Stream<List<ChatLine>> _chat;

  @override
  void initState() {
    super.initState();
    final repo = context.read<RideRepository>();
    _ride = repo.watchRide(widget.rideId);
    _chat = repo.watchChat(widget.rideId);
  }

  Future<void> _cancel(Ride ride) async {
    final reason = await askReason(
      context,
      title: 'Cancel this ride?',
      message: 'The passenger and the driver are notified. No cancellation fee is charged.',
      confirmLabel: 'Cancel ride',
      hint: 'Reason (kept in the activity log)',
      suggestions: const [
        'Passenger asked by phone',
        'Driver unreachable',
        'Safety concern',
        'Duplicate booking',
        'Technical problem',
      ],
    );
    if (reason == null || !mounted) return;
    await runAction(
      context,
      () => context.read<RideRepository>().cancelRide(ride, reason),
      success: 'Ride cancelled.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Ride?>(
      stream: _ride,
      builder: (context, snap) {
        if (snap.hasError) {
          return PageScaffold(
            title: 'Ride',
            backTo: Routes.rides,
            backLabel: 'All rides',
            child: ErrorState(error: snap.error!),
          );
        }
        if (!snap.hasData) {
          return const PageScaffold(title: 'Ride', child: LoadingState());
        }
        final ride = snap.data;
        if (ride == null) {
          return PageScaffold(
            title: 'Ride not found',
            backTo: Routes.rides,
            backLabel: 'All rides',
            child: const Panel(
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'This ride does not exist',
              ),
            ),
          );
        }
        return PageScaffold(
          title: 'Ride #${Fmt.shortId(ride.id)}',
          subtitle: 'Requested ${Fmt.dateTime(ride.createdAt)}',
          backTo: Routes.rides,
          backLabel: 'All rides',
          actions: [
            if (ride.status.canReassign)
              OutlinedButton.icon(
                onPressed: () => showReassignDialog(context, ride),
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: Text(
                  ride.hasDriver ? 'Reassign driver' : 'Assign driver',
                ),
              ),
            if (ride.status.isActive)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: context.c.bad,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _cancel(ride),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('Cancel ride'),
              ),
          ],
          child: LayoutBuilder(
            builder: (context, cons) {
              final left = _LeftColumn(ride: ride, chat: _chat);
              final right = _RightColumn(ride: ride);
              if (cons.maxWidth < 960) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [right, const SizedBox(height: 20), left],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: left),
                  const SizedBox(width: 20),
                  Expanded(flex: 3, child: right),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _LeftColumn extends StatelessWidget {
  const _LeftColumn({required this.ride, required this.chat});
  final Ride ride;
  final Stream<List<ChatLine>> chat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Route',
          subtitle:
              '${Fmt.km(ride.distanceKm)} · ${Fmt.minutes(ride.durationMin)} estimated',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RideMap(ride: ride),
              const SizedBox(height: 16),
              _Stop(
                color: context.c.good,
                label: 'A',
                title: 'Pickup',
                address: ride.pickup.address,
              ),
              const SizedBox(height: 10),
              _Stop(
                color: context.c.bad,
                label: 'B',
                title: 'Drop-off',
                address: ride.dropoff.address,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          title: 'Timeline',
          child: _Timeline(ride: ride),
        ),
        const SizedBox(height: 20),
        Panel(
          title: 'Chat between passenger and driver',
          subtitle: 'Read-only, for dispute review',
          padding: EdgeInsets.zero,
          child: StreamBuilder<List<ChatLine>>(
            stream: chat,
            builder: (context, snap) {
              if (snap.hasError) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('The chat could not be loaded.'),
                );
              }
              final lines = snap.data ?? const <ChatLine>[];
              if (!snap.hasData) return const LoadingState(height: 100);
              if (lines.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('No messages were sent.', style: context.tsSmall),
                );
              }
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [for (final l in lines) _ChatBubble(line: l)],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.color,
    required this.label,
    required this.title,
    required this.address,
  });
  final Color color;
  final String label;
  final String title;
  final String address;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.tsLabel),
            SelectableText(
              address.isEmpty ? '—' : address,
              style: context.tsBody,
            ),
          ],
        ),
      ),
    ],
  );
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.ride});
  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final steps = <(String, DateTime?, String?)>[
      ('Requested', ride.createdAt, null),
      if (ride.acceptedAt != null)
        ('Driver assigned', ride.acceptedAt, ride.driverName),
      if (ride.arrivedAt != null) ('Driver arrived', ride.arrivedAt, null),
      if (ride.startedAt != null) ('Trip started', ride.startedAt, null),
      if (ride.completedAt != null) ('Completed', ride.completedAt, null),
      if (ride.status == RideStatus.expired)
        ('Expired without a driver', ride.expiresAt, null),
      if (ride.cancelledAt != null || ride.status == RideStatus.cancelled)
        (
          'Cancelled by ${_who(ride)}',
          ride.cancelledAt,
          [
            if ((ride.cancelReason ?? '').isNotEmpty) ride.cancelReason!,
            if (ride.cancellationFee > 0)
              'Fee ${Fmt.money(ride.cancellationFee)}',
          ].join(' · '),
        ),
    ];
    final c = context.c;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      const SizedBox(height: 5),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: i == steps.length - 1
                              ? c.primary
                              : c.muted.tint(0.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (i != steps.length - 1)
                        Expanded(child: Container(width: 1.5, color: c.border)),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(steps[i].$1, style: context.tsBodyStrong),
                              if ((steps[i].$3 ?? '').isNotEmpty)
                                Text(steps[i].$3!, style: context.tsSmall),
                            ],
                          ),
                        ),
                        Text(Fmt.dateTime(steps[i].$2), style: context.tsSmall),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _who(Ride r) {
    if (r.cancelledByAdmin) return 'support';
    return switch (r.cancelledBy) {
      'driver' => 'driver',
      'passenger' => 'passenger',
      'system' => 'system',
      _ => 'unknown',
    };
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.line});
  final ChatLine line;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final driver = line.role == 'driver';
    return Align(
      alignment: driver ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: driver ? c.primarySoft : c.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${driver ? 'Driver' : 'Passenger'} · ${Fmt.timeSeconds(line.createdAt)}',
              style: context.tsLabel.copyWith(fontSize: 11),
            ),
            const SizedBox(height: 2),
            line.isVoice
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mic_rounded, size: 16, color: c.muted),
                      const SizedBox(width: 6),
                      Text(
                        'Voice message (${(line.voiceMs / 1000).round()} s)',
                        style: context.tsBody,
                      ),
                    ],
                  )
                : SelectableText(line.text, style: context.tsBody),
          ],
        ),
      ),
    );
  }
}

class _RightColumn extends StatefulWidget {
  const _RightColumn({required this.ride});
  final Ride ride;

  @override
  State<_RightColumn> createState() => _RightColumnState();
}

class _RightColumnState extends State<_RightColumn> {
  bool _showPin = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.ride;
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Status',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusChip.ride(r.status),
                  StatusChip.payment(r.paymentStatus),
                ],
              ),
              if (r.paymentError.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  r.paymentError,
                  style: context.tsSmall.copyWith(color: c.bad),
                ),
              ],
              const SizedBox(height: 16),
              KVGrid(
                columns: 2,
                children: [
                  KV('Category', categoryLabel(r.category)),
                  KV('Payment method', Fmt.humanize(r.paymentMethod)),
                  KV(
                    'Trip code',
                    '',
                    child: r.pinRequired
                        ? InkWell(
                            onTap: () => setState(() => _showPin = !_showPin),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _showPin ? r.pin : '••••',
                                  style: context.tsNum.copyWith(
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 2,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  _showPin
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 16,
                                  color: c.muted,
                                ),
                              ],
                            ),
                          )
                        : Text('Not required', style: context.tsBodyStrong),
                  ),
                  KV(
                    'Price multiplier',
                    r.priceMultiplier == 1
                        ? 'None'
                        : '×${r.priceMultiplier.toStringAsFixed(2)}',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          title: 'People',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Passenger', style: context.tsLabel),
              const SizedBox(height: 4),
              r.passengerId.isEmpty
                  ? Text(r.passengerName, style: context.tsBodyStrong)
                  : LinkText(
                      r.passengerName.isEmpty
                          ? 'Open customer'
                          : r.passengerName,
                      onTap: () => context.go(Routes.customer(r.passengerId)),
                    ),
              Text(r.passengerPhone, style: context.tsSmall),
              const SizedBox(height: 16),
              Text('Driver', style: context.tsLabel),
              const SizedBox(height: 4),
              if (!r.hasDriver)
                Text(
                  'No driver assigned yet',
                  style: context.tsSmall.copyWith(fontSize: 13.5),
                )
              else ...[
                LinkText(
                  (r.driverName ?? '').isEmpty ? 'Open driver' : r.driverName!,
                  onTap: () => context.go(
                    Routes.applicant(ApplicantKind.driver, r.driverId!),
                  ),
                ),
                Text(r.driverPhone ?? '', style: context.tsSmall),
                if ((r.vehicle ?? '').isNotEmpty || (r.plate ?? '').isNotEmpty)
                  Text(
                    [
                      r.vehicle ?? '',
                      r.plate ?? '',
                    ].where((s) => s.isNotEmpty).join(' · '),
                    style: context.tsSmall,
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          title: 'Fare',
          child: Column(
            children: [
              for (final l in r.fareLines)
                _Line(
                  trFare('${l['label'] ?? ''}'),
                  Fmt.decimal(l['amount'] is num ? l['amount'] as num : 0, 0),
                ),
              if (r.fareLines.isNotEmpty) Divider(color: c.border, height: 20),
              _Line('Passenger pays', Fmt.money(r.fare), strong: true),
              _Line('Driver earns', Fmt.money(r.driverEarning)),
              _Line(
                'Platform commission',
                r.status == RideStatus.completed
                    ? Fmt.money(r.fare - r.driverEarning)
                    : '${Fmt.money(r.fare - r.driverEarning)} (if completed)',
              ),
              if (r.cancellationFee > 0)
                _Line('Cancellation fee', Fmt.money(r.cancellationFee)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          title: 'Rating',
          child: r.rating == null
              ? Text(
                  r.status == RideStatus.completed
                      ? 'The passenger has not rated this trip.'
                      : 'Available after a completed trip.',
                  style: context.tsSmall.copyWith(fontSize: 13.5),
                )
              : Row(
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= r.rating!
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: r.isLowRated ? c.bad : c.warn,
                        size: 26,
                      ),
                    const SizedBox(width: 10),
                    if (r.isLowRated)
                      const StatusChip('Needs a look', Tone.bad),
                  ],
                ),
        ),
      ],
    );
  }

  /// Fare line labels are stored in English by the app.
  static String trFare(String s) => s;
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false});
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: strong ? context.tsBodyStrong : context.tsBody,
          ),
        ),
        Text(
          value,
          style: context.tsNum.copyWith(
            fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}
