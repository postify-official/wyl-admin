import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/customer.dart';
import '../../data/models/fare_config.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/customer_repository.dart';
import '../../data/repositories/ride_repository.dart';
import '../../shared/widgets/avatar.dart';
import '../../shared/widgets/key_value.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/panel.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';
import 'customers_screen.dart';

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final String customerId;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  late final Stream<Customer?> _customer;
  late final Stream<List<Ride>> _rides;

  @override
  void initState() {
    super.initState();
    _customer = context.read<CustomerRepository>().watchCustomer(
      widget.customerId,
    );
    _rides = context.read<RideRepository>().watchPassengerRides(
      widget.customerId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Customer?>(
      stream: _customer,
      builder: (context, snap) {
        if (snap.hasError) {
          return PageScaffold(
            title: 'Customer',
            backTo: Routes.customers,
            backLabel: 'All customers',
            child: ErrorState(error: snap.error!),
          );
        }
        if (!snap.hasData)
          return const PageScaffold(title: 'Loading…', child: LoadingState());
        final c = snap.data;
        if (c == null) {
          return PageScaffold(
            title: 'Customer not found',
            backTo: Routes.customers,
            backLabel: 'All customers',
            child: const Panel(
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'This customer does not exist',
              ),
            ),
          );
        }
        return StreamBuilder<List<Ride>>(
          stream: _rides,
          builder: (context, rideSnap) {
            final rides = rideSnap.data ?? const <Ride>[];
            final active = rides.where((r) => r.status.isActive).toList();
            return PageScaffold(
              title: c.name,
              subtitle: 'Customer since ${Fmt.date(c.createdAt)}',
              backTo: Routes.customers,
              backLabel: 'All customers',
              actions: [
                c.blocked
                    ? FilledButton.icon(
                        onPressed: () => unblockCustomerFlow(context, c),
                        icon: const Icon(Icons.lock_open_rounded, size: 18),
                        label: const Text('Unblock'),
                      )
                    : OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.c.bad,
                        ),
                        onPressed: () => blockCustomerFlow(
                          context,
                          c,
                          hasActiveRide: active.isNotEmpty,
                        ),
                        icon: const Icon(Icons.block_rounded, size: 18),
                        label: const Text('Block customer'),
                      ),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (c.blocked) _BlockedBanner(c: c),
                  if (active.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.c.infoBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.local_taxi_rounded,
                            color: context.c.info,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'A ride is running right now.',
                              style: context.tsBody,
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                context.go(Routes.ride(active.first.id)),
                            child: const Text('Open ride'),
                          ),
                        ],
                      ),
                    ),
                  LayoutBuilder(
                    builder: (context, cons) {
                      final profile = _Profile(
                        c: c,
                        rides: rides,
                        loaded: rideSnap.hasData,
                      );
                      final history = _History(
                        rides: rides,
                        loaded: rideSnap.hasData,
                      );
                      if (cons.maxWidth < 900) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            profile,
                            const SizedBox(height: 20),
                            history,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: profile),
                          const SizedBox(width: 20),
                          Expanded(flex: 5, child: history),
                        ],
                      );
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _BlockedBanner extends StatelessWidget {
  const _BlockedBanner({required this.c});
  final Customer c;

  @override
  Widget build(BuildContext context) {
    final col = context.c;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: col.badBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: col.bad.tint(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.block_rounded, size: 20, color: col.bad),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Blocked ${Fmt.dateTime(c.blockedAt)}. ',
                    style: context.tsBodyStrong,
                  ),
                  TextSpan(text: c.blockedReason, style: context.tsBody),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile({required this.c, required this.rides, required this.loaded});
  final Customer c;
  final List<Ride> rides;
  final bool loaded;

  @override
  Widget build(BuildContext context) {
    final done = rides.where((r) => r.status == RideStatus.completed).toList();
    final cancelled = rides
        .where((r) => r.status == RideStatus.cancelled)
        .length;
    final spent = done.fold<int>(0, (a, r) => a + r.fare);
    final lowGiven = done.where((r) => r.isLowRated).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Account',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Avatar(name: c.name, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: context.tsH2),
                        const SizedBox(height: 4),
                        c.blocked
                            ? const StatusChip('Blocked', Tone.bad)
                            : const StatusChip('Active', Tone.good),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              KVGrid(
                columns: 1,
                children: [
                  KV('Phone', c.phone),
                  KV('Email', c.email),
                  KV('Language', c.language == 'nb' ? 'Norsk' : 'English'),
                  KV('Customer id', c.id, mono: true),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Panel(
          title: 'Activity',
          subtitle: 'Latest 300 rides',
          child: !loaded
              ? const LoadingState(height: 80)
              : KVGrid(
                  columns: 2,
                  children: [
                    KV('Rides', Fmt.number(rides.length)),
                    KV('Completed', Fmt.number(done.length)),
                    KV('Cancelled', Fmt.number(cancelled)),
                    KV('Total spent', Fmt.money(spent)),
                    KV('Low ratings given', Fmt.number(lowGiven)),
                  ],
                ),
        ),
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.rides, required this.loaded});
  final List<Ride> rides;
  final bool loaded;

  @override
  Widget build(BuildContext context) {
    final shown = rides.take(15).toList();
    return Panel(
      title: 'Ride history',
      subtitle: rides.length > shown.length
          ? 'Newest ${shown.length} of ${rides.length}'
          : null,
      padding: EdgeInsets.zero,
      child: !loaded
          ? const LoadingState(height: 120)
          : shown.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'This customer has not taken a ride yet.',
                style: context.tsSmall,
              ),
            )
          : Column(
              children: [
                for (final r in shown)
                  InkWell(
                    onTap: () => context.go(Routes.ride(r.id)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: context.c.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r.pickup.address} → ${r.dropoff.address}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.tsBody,
                                ),
                                Text(
                                  '${Fmt.dateTime(r.createdAt)} · ${categoryLabel(r.category)}'
                                  '${r.driverName == null ? '' : ' · ${r.driverName}'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.tsSmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            Fmt.money(r.fare),
                            style: context.tsNum.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 12),
                          StatusChip.ride(r.status),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
