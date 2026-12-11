import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';
import 'customers_page.dart';

class CustomerDetailPage extends ConsumerWidget {
  const CustomerDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(passengerProvider(id));
    final rides = ref.watch(passengerRidesProvider(id)).valueOrNull ?? const <AdminRide>[];

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(icon: Icons.error_outline_rounded, title: 'Could not load customer', message: friendlyError(e)),
      data: (p) {
        if (p == null) return const EmptyState(icon: Icons.search_off_rounded, title: 'Customer not found');
        final done = rides.where((r) => r.status == RideStatus.completed).toList();
        final cancelled = rides.where((r) => r.status == RideStatus.cancelled).length;
        final spent = done.fold<int>(0, (s, r) => s + r.fare);
        final givenRatings = done.where((r) => r.rating != null).toList();
        final avgGiven = givenRatings.isEmpty ? null : givenRatings.fold<int>(0, (s, r) => s + r.rating!) / givenRatings.length;

        return PageScroll(children: [
          PageHeader(
            title: p.fullName,
            subtitle: p.email.isEmpty ? 'Customer' : p.email,
            onBack: () => context.go('/customers'),
            actions: [
              p.blocked ? StatusChip('Blocked', Brand.danger) : StatusChip('Active', Brand.success),
              p.blocked
                  ? FilledButton.icon(
                      onPressed: () => toggleBlock(context, ref, p),
                      icon: const Icon(Icons.lock_open_rounded, size: 18),
                      label: const Text('Unblock'),
                    )
                  : OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Brand.danger),
                      onPressed: () => toggleBlock(context, ref, p),
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text('Block customer'),
                    ),
            ],
          ),
          if (p.blocked)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Brand.danger.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Brand.danger.withOpacity(0.25)),
                ),
                child: Row(children: [
                  const Icon(Icons.block_rounded, color: Brand.danger),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                        'Blocked ${fmtDateTime(p.blockedAt)}${(p.blockedReason ?? '').isEmpty ? '' : ' · ${p.blockedReason}'}'),
                  ),
                ]),
              ),
            ),
          ResponsiveGrid(minTileWidth: 220, children: [
            StatCard(label: 'Trips loaded', value: '${rides.length}', icon: Icons.local_taxi_rounded, color: Brand.primary),
            StatCard(label: 'Completed', value: '${done.length}', icon: Icons.check_circle_rounded, color: Brand.success),
            StatCard(label: 'Cancelled', value: '$cancelled', icon: Icons.cancel_rounded, color: Brand.danger),
            StatCard(label: 'Total spent', value: fmtMoney(spent), icon: Icons.payments_rounded, color: Brand.violet),
          ]),
          const SizedBox(height: 16),
          TwoColumn(
            leftFlex: 3,
            rightFlex: 2,
            left: Panel(
              title: 'Trips',
              child: rides.isEmpty
                  ? Text('This customer has not booked a ride yet.', style: TextStyle(color: context.c.muted))
                  : Column(children: [
                      for (final r in rides.take(25))
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => context.go('/rides/${r.id}'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                            child: Row(children: [
                              Expanded(child: TwoLine('${r.pickup.address} → ${r.dropoff.address}', '${fmtDateTime(r.createdAt)} · ${r.driverName ?? 'no driver'}')),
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
            right: Column(children: [
              Panel(
                title: 'Profile',
                child: Column(children: [
                  Row(children: [
                    Avatar(initials: p.initials, url: p.photoUrl, radius: 30),
                    const SizedBox(width: 14),
                    Expanded(child: TwoLine(p.fullName, p.phone)),
                  ]),
                  const SizedBox(height: 14),
                  InfoRow('Email', p.email),
                  InfoRow('Phone', p.phone),
                  InfoRow('Language', p.language == 'nb' ? 'Norsk' : 'English'),
                  InfoRow('Saved places', '${p.savedPlaces}'),
                  InfoRow('Joined', fmtDateTime(p.createdAt)),
                  InfoRow('Customer ID', p.id),
                ]),
              ),
              const SizedBox(height: 16),
              Panel(
                title: 'Ratings given',
                child: avgGiven == null
                    ? Text('No ratings yet.', style: TextStyle(color: context.c.muted))
                    : Row(children: [
                        Stars(avgGiven, size: 20),
                        const SizedBox(width: 8),
                        Text(avgGiven.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('  (${givenRatings.length} trips)', style: TextStyle(color: context.c.muted)),
                      ]),
              ),
            ]),
          ),
        ]);
      },
    );
  }
}
