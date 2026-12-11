import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/polyline.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';

class RideDetailPage extends ConsumerWidget {
  const RideDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(rideProvider(id));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.error_outline_rounded, title: 'Could not load ride', message: friendlyError(e)),
      data: (ride) {
        if (ride == null) {
          return EmptyState(
            icon: Icons.search_off_rounded,
            title: 'Ride not found',
            message: 'It may have been deleted.',
          );
        }
        return _Body(ride: ride);
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.ride});
  final AdminRide ride;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final reason = await reasonDialog(
      context,
      title: 'Cancel this ride?',
      message:
          'The passenger and the driver are notified through the apps. No cancellation fee is charged for admin cancellations.',
      label: 'Reason',
      confirmLabel: 'Cancel ride',
      suggestions: const ['Driver unreachable', 'Passenger request', 'Safety concern', 'Duplicate booking'],
    );
    if (reason == null || !context.mounted) return;
    await runAction(context, () => ref.read(repoProvider).cancelRide(ride, reason), 'Ride cancelled');
  }

  Future<void> _reassign(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: ride.hasDriver ? 'Reassign to another driver?' : 'Send back to dispatch?',
      message: ride.hasDriver
          ? '${ride.driverName ?? 'The current driver'} is removed from this ride and the ride goes back to the search pool so dispatch can find a new driver.'
          : 'The ride is put back into the search pool for ${kSearchWindow.inMinutes} minutes.',
      confirmLabel: ride.hasDriver ? 'Reassign' : 'Search again',
    );
    if (!ok || !context.mounted) return;
    await runAction(context, () => ref.read(repoProvider).reassignRide(ride),
        'Ride sent to dispatch. A new driver is being searched.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locations = ref.watch(driverLocationsProvider).valueOrNull ?? const <DriverLocation>[];
    final matches = locations.where((l) => l.id == ride.driverId).toList();
    final driverLoc = (ride.hasDriver && matches.isNotEmpty) ? matches.first : null;
    final List<LatLng> route =
        ride.polyline.isEmpty ? const <LatLng>[] : decodePolyline(ride.polyline);

    return PageScroll(children: [
      PageHeader(
        title: 'Ride #${shortId(ride.id)}',
        subtitle: 'Requested ${fmtDateTime(ride.createdAt)}',
        onBack: () => context.go('/rides'),
        actions: [
          StatusChip(ride.status.label, ride.status.color),
          if (ride.status.canReassign)
            OutlinedButton.icon(
              onPressed: () => _reassign(context, ref),
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: Text(ride.hasDriver ? 'Reassign driver' : 'Search again'),
            ),
          if (ride.status.canCancel)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Brand.danger),
              onPressed: () => _cancel(context, ref),
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text('Cancel ride'),
            ),
        ],
      ),
      TwoColumn(
        leftFlex: 3,
        rightFlex: 2,
        left: Column(children: [
          Panel(
            title: 'Route',
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              RouteMap(
                key: ValueKey('${ride.id}-${ride.polyline.length}'),
                route: route,
                pickup: ride.pickup.point,
                dropoff: ride.dropoff.point,
                driver: ride.status.isActive ? driverLoc?.point : null,
                driverHeading: driverLoc?.heading ?? -1,
                height: 340,
              ),
              const SizedBox(height: 14),
              _PlaceRow(Icons.trip_origin_rounded, Brand.success, 'Pickup', ride.pickup.address),
              const SizedBox(height: 10),
              _PlaceRow(Icons.flag_rounded, Brand.danger, 'Drop-off', ride.dropoff.address),
              const SizedBox(height: 12),
              Wrap(spacing: 22, runSpacing: 8, children: [
                _Metric('Distance', fmtKm(ride.distanceKm)),
                _Metric('Est. duration', '${ride.durationMin} min'),
                _Metric('Category', capitalize(ride.category)),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          Panel(title: 'Timeline', child: _Timeline(ride: ride)),
        ]),
        right: Column(children: [
          Panel(
            title: 'Fare',
            child: Column(children: [
              for (final l in ride.fareLines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text('${l['label'] ?? ''}', style: TextStyle(color: context.c.muted))),
                    Text(fmtMoney((l['amount'] as num?) ?? 0, ride.currency)),
                  ]),
                ),
              if (ride.fareLines.isNotEmpty) const Divider(height: 24),
              _MoneyRow('Total fare', fmtMoney(ride.fare, ride.currency), bold: true),
              _MoneyRow('Driver earning', fmtMoney(ride.driverEarning, ride.currency)),
              _MoneyRow('Platform share', fmtMoney(ride.commission, ride.currency)),
              if (ride.priceMultiplier > 1) _MoneyRow('Price multiplier', '×${ride.priceMultiplier.toStringAsFixed(2)}'),
              if (ride.cancellationFee > 0) _MoneyRow('Cancellation fee', fmtMoney(ride.cancellationFee, ride.currency)),
              const Divider(height: 24),
              InfoRow('Payment', capitalize(ride.paymentMethod)),
              if (ride.paymentStatus.isNotEmpty) InfoRow('Payment status', humanize(ride.paymentStatus)),
            ]),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'People',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _PersonTile(
                role: 'Passenger',
                name: ride.passengerName.isEmpty ? 'Unknown' : ride.passengerName,
                detail: ride.passengerPhone,
                onTap: ride.passengerId.isEmpty ? null : () => context.go('/customers/${ride.passengerId}'),
              ),
              const Divider(height: 24),
              ride.hasDriver
                  ? _PersonTile(
                      role: 'Driver',
                      name: ride.driverName ?? 'Driver',
                      detail: [ride.driverPhone, ride.vehicle, ride.plate]
                          .where((e) => e != null && e.isNotEmpty)
                          .join(' · '),
                      onTap: () => context.go('/drivers/${ride.driverId}'),
                    )
                  : Text('No driver assigned', style: TextStyle(color: context.c.muted)),
              if (ride.reassignCount > 0) ...[
                const SizedBox(height: 10),
                Text('Reassigned ${ride.reassignCount}×', style: TextStyle(color: context.c.muted, fontSize: 12.5)),
              ],
            ]),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Rating',
            child: ride.rating == null
                ? Text(ride.status == RideStatus.completed ? 'The passenger did not rate this trip.' : 'Rated after the trip is completed.',
                    style: TextStyle(color: context.c.muted))
                : Row(children: [
                    Stars(ride.rating!.toDouble(), size: 24),
                    const SizedBox(width: 10),
                    Text('${ride.rating} / 5', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ]),
          ),
          if (ride.status == RideStatus.cancelled || ride.status == RideStatus.expired) ...[
            const SizedBox(height: 16),
            Panel(
              title: 'Cancellation',
              child: Column(children: [
                InfoRow('Cancelled by', capitalize(ride.cancelledBy ?? (ride.status == RideStatus.expired ? 'system' : '-'))),
                InfoRow('Reason', ride.cancelReason ?? '-'),
                InfoRow('When', fmtDateTime(ride.cancelledAt)),
              ]),
            ),
          ],
        ]),
      ),
    ]);
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow(this.icon, this.color, this.label, this.address);
  final IconData icon;
  final Color color;
  final String label;
  final String address;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: context.c.muted, fontSize: 12)),
          Text(address.isEmpty ? '-' : address, style: const TextStyle(fontWeight: FontWeight.w600)),
        ])),
      ]);
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: context.c.muted, fontSize: 12)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ]);
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: bold ? null : context.c.muted, fontWeight: bold ? FontWeight.w700 : null))),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 17 : null)),
        ]),
      );
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({required this.role, required this.name, required this.detail, this.onTap});
  final String role;
  final String name;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase();
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Row(children: [
        Avatar(initials: initials, radius: 20),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(role, style: TextStyle(color: context.c.muted, fontSize: 12)),
          Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (detail.isNotEmpty) Text(detail, style: TextStyle(color: context.c.muted, fontSize: 12.5)),
        ])),
        if (onTap != null) Icon(Icons.chevron_right_rounded, color: context.c.muted),
      ]),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.ride});
  final AdminRide ride;

  @override
  Widget build(BuildContext context) {
    final steps = <(String, DateTime?, Color)>[
      ('Requested', ride.createdAt, Brand.sky),
      ('Driver accepted', ride.acceptedAt, Brand.violet),
      ('Driver arrived', ride.arrivedAt, Brand.warning),
      ('Trip started', ride.startedAt, Brand.primary),
      if (ride.completedAt != null) ('Completed', ride.completedAt, Brand.success),
      if (ride.cancelledAt != null)
        (ride.status == RideStatus.expired ? 'Expired' : 'Cancelled', ride.cancelledAt, Brand.danger),
    ];
    DateTime? prev;
    return Column(children: [
      for (var i = 0; i < steps.length; i++)
        Builder(builder: (context) {
          final (label, at, color) = steps[i];
          final done = at != null;
          String? gap;
          if (at != null) {
            final before = prev;
            if (before != null) {
              final d = at.difference(before);
              gap = d.inMinutes >= 1 ? '+${d.inMinutes} min' : '+${d.inSeconds}s';
            }
            prev = at;
          }
          return IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 24,
                child: Column(children: [
                  Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.only(top: 3),
                    decoration: BoxDecoration(
                      color: done ? color : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(color: done ? color : context.c.border, width: 2),
                    ),
                  ),
                  if (i < steps.length - 1)
                    Expanded(child: Container(width: 2, color: context.c.border)),
                ]),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(children: [
                    Expanded(
                      child: Text(label,
                          style: TextStyle(fontWeight: FontWeight.w600, color: done ? null : context.c.muted)),
                    ),
                    if (gap != null) Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(gap, style: TextStyle(color: context.c.muted, fontSize: 12)),
                    ),
                    Text(done ? fmtDateTime(at) : '-', style: TextStyle(color: context.c.muted)),
                  ]),
                ),
              ),
            ]),
          );
        }),
    ]);
  }
}
