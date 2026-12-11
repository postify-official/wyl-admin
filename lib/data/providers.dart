import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import 'models.dart';
import 'repository.dart';

final repoProvider = Provider<AdminRepository>((ref) => AdminRepository());

// Shared by the sidebar badges, the dashboard and the live map, so they stay
// subscribed for the whole session (one listener each).
final driversProvider = StreamProvider<List<DriverApp>>(
    (ref) => ref.watch(repoProvider).watchDrivers());

final activeRidesProvider = StreamProvider<List<AdminRide>>(
    (ref) => ref.watch(repoProvider).watchActiveRides());

final driverLocationsProvider = StreamProvider<List<DriverLocation>>(
    (ref) => ref.watch(repoProvider).watchDriverLocations());

final driverNamesProvider = Provider<Map<String, DriverApp>>((ref) {
  final list = ref.watch(driversProvider).valueOrNull ?? const [];
  return {for (final d in list) d.id: d};
});

final pricingProvider = StreamProvider.autoDispose<PricingConfig>(
    (ref) => ref.watch(repoProvider).watchPricing());

final passengersProvider = StreamProvider.autoDispose<List<Passenger>>(
    (ref) => ref.watch(repoProvider).watchPassengers());

final recentRidesProvider = StreamProvider.autoDispose.family<List<AdminRide>, int>(
    (ref, limit) => ref.watch(repoProvider).watchRecentRides(limit));

/// Rides created in the last [days] business days (today included).
final ridesLastDaysProvider = StreamProvider.autoDispose.family<List<AdminRide>, int>(
    (ref, days) => ref
        .watch(repoProvider)
        .watchRidesSince(startOfDay(daysAgo: days - 1)));

final rideProvider = StreamProvider.autoDispose.family<AdminRide?, String>(
    (ref, id) => ref.watch(repoProvider).watchRide(id));

final driverProvider = StreamProvider.autoDispose.family<DriverApp?, String>(
    (ref, id) => ref.watch(repoProvider).watchDriver(id));

final passengerProvider = StreamProvider.autoDispose.family<Passenger?, String>(
    (ref, id) => ref.watch(repoProvider).watchPassenger(id));

final driverRidesProvider = StreamProvider.autoDispose.family<List<AdminRide>, String>(
    (ref, id) => ref.watch(repoProvider).watchRidesOfDriver(id));

final passengerRidesProvider = StreamProvider.autoDispose.family<List<AdminRide>, String>(
    (ref, id) => ref.watch(repoProvider).watchRidesOfPassenger(id));
