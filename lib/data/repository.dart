import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/config.dart';
import 'models.dart';

/// Everything the panel reads and writes. All access goes through here so the
/// Firestore layout of the two apps lives in one place.
///
/// Reads avoid composite indexes on purpose (single-field filters, the rest is
/// filtered in the app), so the panel works without creating any index.
class AdminRepository {
  AdminRepository()
      : _db = FirebaseFirestore.instanceFor(
          app: Firebase.app(),
          databaseId: kFirestoreDatabaseId,
        );

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _rides => _db.collection(Col.rides);
  CollectionReference<Map<String, dynamic>> get _drivers =>
      _db.collection(Col.driverApplications);
  CollectionReference<Map<String, dynamic>> get _passengers =>
      _db.collection(Col.passengers);

  User? get _user => FirebaseAuth.instance.currentUser;
  String get adminLabel => _user?.email ?? _user?.uid ?? 'admin';

  // ------------------------------------------------------------- admin

  Future<bool> isAdmin(String uid) async {
    final s = await _db.collection(Col.admins).doc(uid).get();
    return s.exists;
  }

  /// Best effort: an audit failure never blocks the action itself.
  Future<void> _audit(String action, String targetType, String targetId,
      [Map<String, dynamic> details = const {}]) async {
    try {
      await _db.collection(Col.adminAudit).add({
        'action': action,
        'targetType': targetType,
        'targetId': targetId,
        'details': details,
        'adminUid': _user?.uid,
        'adminEmail': _user?.email,
        'at': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  // ------------------------------------------------------------- rides

  Stream<List<AdminRide>> watchRecentRides(int limit) => _rides
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(AdminRide.fromDoc).toList());

  Stream<List<AdminRide>> watchRidesSince(DateTime since) => _rides
      .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
      .orderBy('createdAt', descending: true)
      .limit(5000)
      .snapshots()
      .map((s) => s.docs.map(AdminRide.fromDoc).toList());

  Stream<List<AdminRide>> watchActiveRides() => _rides
      .where('status', whereIn: RideStatus.activeNames)
      .snapshots()
      .map((s) => s.docs.map(AdminRide.fromDoc).toList());

  Stream<AdminRide?> watchRide(String id) => _rides
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? AdminRide.fromDoc(s) : null);

  Stream<List<AdminRide>> watchRidesOfPassenger(String uid) =>
      _watchSorted(_rides.where('passengerId', isEqualTo: uid));

  Stream<List<AdminRide>> watchRidesOfDriver(String uid) =>
      _watchSorted(_rides.where('driverId', isEqualTo: uid));

  Stream<List<AdminRide>> _watchSorted(Query<Map<String, dynamic>> q) =>
      q.limit(200).snapshots().map((s) {
        final list = s.docs.map(AdminRide.fromDoc).toList()
          ..sort((a, b) => (b.createdAt ?? DateTime(2000))
              .compareTo(a.createdAt ?? DateTime(2000)));
        return list;
      });

  /// Cancels a ride on behalf of the passenger and driver. The driver's
  /// current-trip record is removed so the driver app returns to idle.
  Future<void> cancelRide(AdminRide ride, String reason) async {
    await _db.runTransaction((tx) async {
      final ref = _rides.doc(ride.id);
      final snap = await tx.get(ref);
      final status = RideStatus.fromValue(snap.data()?['status'] as String?);
      if (!snap.exists || !status.isActive) {
        throw StateError('This ride is already ${status.label.toLowerCase()}.');
      }
      final driverId = snap.data()?['driverId'] as String?;
      DocumentReference<Map<String, dynamic>>? tripRef;
      if (driverId != null && driverId.isNotEmpty) {
        tripRef = _db.collection(Col.driverTrips).doc(driverId);
        final trip = await tx.get(tripRef);
        final tripRide = trip.data()?['rideId'] ?? trip.data()?['id'];
        if (!trip.exists || tripRide != ride.id) tripRef = null;
      }
      tx.update(ref, {
        'status': RideStatus.cancelled.name,
        'cancelledBy': 'admin',
        'cancelReason': reason,
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancellationFee': 0,
        'adminActionBy': adminLabel,
      });
      if (tripRef != null) tx.delete(tripRef);
    });
    await _audit('ride.cancel', 'ride', ride.id, {'reason': reason});
  }

  /// Takes the ride away from its driver (if any) and puts it back into the
  /// dispatch pool so the server finds a new driver (same write the
  /// passenger app uses to retry an expired search).
  Future<void> reassignRide(AdminRide ride) async {
    await _db.runTransaction((tx) async {
      final ref = _rides.doc(ride.id);
      final snap = await tx.get(ref);
      final status = RideStatus.fromValue(snap.data()?['status'] as String?);
      if (!snap.exists || !status.canReassign) {
        throw StateError('A ride that is ${status.label.toLowerCase()} cannot be reassigned.');
      }
      final oldDriver = snap.data()?['driverId'] as String?;
      DocumentReference<Map<String, dynamic>>? tripRef;
      if (oldDriver != null && oldDriver.isNotEmpty) {
        tripRef = _db.collection(Col.driverTrips).doc(oldDriver);
        final trip = await tx.get(tripRef);
        final tripRide = trip.data()?['rideId'] ?? trip.data()?['id'];
        if (!trip.exists || tripRide != ride.id) tripRef = null;
      }
      tx.update(ref, {
        'status': RideStatus.searching.name,
        'driverId': null,
        'driverName': FieldValue.delete(),
        'driverPhone': FieldValue.delete(),
        'vehicle': FieldValue.delete(),
        'plate': FieldValue.delete(),
        'driverPhotoUrl': FieldValue.delete(),
        'vehiclePhotoUrl': FieldValue.delete(),
        'driverRating': FieldValue.delete(),
        'driverRatingCount': FieldValue.delete(),
        'acceptedAt': FieldValue.delete(),
        'arrivedAt': FieldValue.delete(),
        'cancelledBy': FieldValue.delete(),
        'cancelledAt': FieldValue.delete(),
        'cancelReason': FieldValue.delete(),
        'expiresAt': Timestamp.fromDate(DateTime.now().add(kSearchWindow)),
        'reassignCount': FieldValue.increment(1),
        'reassignedFrom': oldDriver,
        'adminActionBy': adminLabel,
      });
      if (tripRef != null) tx.delete(tripRef);
    });
    await _audit('ride.reassign', 'ride', ride.id, {'from': ride.driverId});
  }

  // ------------------------------------------------------------- drivers

  Stream<List<DriverApp>> watchDrivers() => _drivers
      .limit(1000)
      .snapshots()
      .map((s) => s.docs.map(DriverApp.fromDoc).toList());

  Stream<DriverApp?> watchDriver(String id) => _drivers
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? DriverApp.fromDoc(s) : null);

  Stream<List<DriverLocation>> watchDriverLocations() => _db
      .collection(Col.driverLocations)
      .where('online', isEqualTo: true)
      .snapshots()
      .map((s) => s.docs.map(DriverLocation.fromDoc).whereType<DriverLocation>().toList());

  /// Moves a driver to [status]. `statusReason` is shown to the driver in the
  /// app (rejected / needs changes / suspended).
  Future<void> setDriverStatus(DriverApp d, DriverStatus status, {String? reason}) async {
    await _drivers.doc(d.id).set({
      'status': status.value,
      'statusReason': (reason == null || reason.trim().isEmpty)
          ? FieldValue.delete()
          : reason.trim(),
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedBy': adminLabel,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _audit('driver.status', 'driver', d.id,
        {'from': d.status.value, 'to': status.value, 'reason': reason});
  }

  Future<void> reviewDocument(DriverApp d, String key, DocReview review,
      {String note = ''}) async {
    await _drivers.doc(d.id).set({
      'documentReviews': {
        key: {
          'status': review.name,
          'note': note.trim(),
          'reviewedAt': FieldValue.serverTimestamp(),
          'reviewedBy': adminLabel,
        },
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _audit('driver.document', 'driver', d.id,
        {'document': key, 'review': review.name, 'note': note});
  }

  Future<void> setApprovedCategories(DriverApp d, List<String> categories) async {
    await _drivers.doc(d.id).set({
      'approvedCategories': categories,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _audit('driver.categories', 'driver', d.id, {'categories': categories});
  }

  // ------------------------------------------------------------- customers

  Stream<List<Passenger>> watchPassengers() => _passengers
      .limit(1000)
      .snapshots()
      .map((s) => s.docs.map(Passenger.fromDoc).toList());

  Stream<Passenger?> watchPassenger(String id) => _passengers
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? Passenger.fromDoc(s) : null);

  Future<void> setPassengerBlocked(Passenger p, bool blocked, {String? reason}) async {
    await _passengers.doc(p.id).set({
      'blocked': blocked,
      if (blocked) ...{
        'blockedReason': (reason ?? '').trim(),
        'blockedAt': FieldValue.serverTimestamp(),
        'blockedBy': adminLabel,
      } else ...{
        'blockedReason': FieldValue.delete(),
        'blockedAt': FieldValue.delete(),
        'blockedBy': FieldValue.delete(),
      },
    }, SetOptions(merge: true));
    await _audit(blocked ? 'customer.block' : 'customer.unblock', 'customer', p.id,
        {'reason': reason});
  }

  // ------------------------------------------------------------- pricing

  Stream<PricingConfig> watchPricing() => _db
      .collection(Col.config)
      .doc('pricing')
      .snapshots()
      .map((s) => s.exists ? PricingConfig.fromMap(s.data()) : PricingConfig.defaults);

  Future<void> savePricing(PricingConfig c) async {
    await _db.collection(Col.config).doc('pricing').set({
      ...c.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': adminLabel,
    }, SetOptions(merge: true));
    await _audit('pricing.save', 'config', 'pricing', {
      'commission': c.commission,
      'surge': c.surge,
      'economy': c.tariffs['economy']?.toMap(),
    });
  }
}
