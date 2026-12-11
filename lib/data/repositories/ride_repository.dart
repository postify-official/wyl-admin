import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../models/admin_user.dart';
import '../models/applicant.dart';
import '../models/chat_line.dart';
import '../models/ride.dart';
import 'audit_repository.dart';

/// Rides: live queries for the console plus the two admin interventions,
/// cancel and reassign.
///
/// IMPORTANT: dispatch in your apps is done by Cloud Functions that mirror a
/// ride into `driver_trips/{driverUid}` and flag `driver_locations.busy`.
/// The interventions below write those same documents in one transaction so
/// the driver and passenger apps stay consistent. If you prefer server
/// authority, replace [cancelRide] / [reassignRide] with calls to callable
/// functions: nothing else in the panel depends on how they work.
class RideRepository {
  RideRepository(this._db, this._admin);

  final FirebaseFirestore _db;
  final AdminUser Function() _admin;

  CollectionReference<Map<String, dynamic>> get _rides =>
      _db.collection('rides');
  CollectionReference<Map<String, dynamic>> get _trips =>
      _db.collection('driver_trips');
  CollectionReference<Map<String, dynamic>> get _locations =>
      _db.collection('driver_locations');

  // ----- queries (single-field only, so no composite index is needed)

  /// Rides created in [from, to), newest first.
  Stream<List<Ride>> watchRides({
    required DateTime from,
    DateTime? to,
    int limit = 1000,
  }) {
    Query<Map<String, dynamic>> q = _rides.where(
      'createdAt',
      isGreaterThanOrEqualTo: Timestamp.fromDate(from),
    );
    if (to != null) {
      q = q.where('createdAt', isLessThan: Timestamp.fromDate(to));
    }
    q = q.orderBy('createdAt', descending: true).limit(limit);
    return q.snapshots().map((s) => s.docs.map(Ride.fromDoc).toList());
  }

  Stream<Ride?> watchRide(String id) =>
      _rides.doc(id).snapshots().map((s) => s.exists ? Ride.fromDoc(s) : null);

  /// Searching, accepted, arrived and in-progress rides.
  Stream<List<Ride>> watchActiveRides() => _rides
      .where('status', whereIn: RideStatus.activeNames)
      .snapshots()
      .map((s) => s.docs.map(Ride.fromDoc).toList());

  Stream<List<Ride>> watchPassengerRides(String passengerId) => _rides
      .where('passengerId', isEqualTo: passengerId)
      .limit(300)
      .snapshots()
      .map((s) => _newestFirst(s.docs.map(Ride.fromDoc)));

  Stream<List<Ride>> watchDriverRides(String driverId) => _rides
      .where('driverId', isEqualTo: driverId)
      .limit(300)
      .snapshots()
      .map((s) => _newestFirst(s.docs.map(Ride.fromDoc)));

  static List<Ride> _newestFirst(Iterable<Ride> rides) => rides.toList()
    ..sort(
      (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
        a.createdAt ?? DateTime(2000),
      ),
    );

  Stream<List<ChatLine>> watchChat(String rideId) => _db
      .collection('ride_chats')
      .doc(rideId)
      .collection('messages')
      .orderBy('createdAt')
      .limit(300)
      .snapshots()
      .map((s) => s.docs.map(ChatLine.fromDoc).toList());

  // ----- interventions

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _pendingOffers(
    String rideId,
  ) async {
    final snap = await _db
        .collection('ride_offers')
        .where('rideId', isEqualTo: rideId)
        .get();
    return snap.docs.where((d) => d.data()['status'] == 'pending').toList();
  }

  static bool _tripBelongsTo(
    DocumentSnapshot<Map<String, dynamic>>? s,
    String rideId,
  ) {
    final m = s?.data();
    if (m == null) return false;
    final id = (m['rideId'] ?? m['id']) as String?;
    return id == rideId;
  }

  /// Cancels a running ride. Free for the passenger (no cancellation fee).
  Future<void> cancelRide(Ride ride, String reason) async {
    final admin = _admin();
    final rideRef = _rides.doc(ride.id);
    final offers = await _pendingOffers(ride.id);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(rideRef);
      if (!snap.exists) throw const AdminActionException('Ride not found.');
      final current = Ride.fromDoc(snap);
      if (!current.status.isActive) {
        throw AdminActionException(
          'This ride is already ${current.status.label.toLowerCase()}.',
        );
      }

      final driverId = current.driverId;
      DocumentSnapshot<Map<String, dynamic>>? tripSnap;
      DocumentSnapshot<Map<String, dynamic>>? locSnap;
      if (driverId != null && driverId.isNotEmpty) {
        tripSnap = await tx.get(_trips.doc(driverId));
        locSnap = await tx.get(_locations.doc(driverId));
      }

      tx.update(rideRef, {
        'status': RideStatus.cancelled.name,
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelledBy': 'system',
        'cancelledByAdmin': true,
        'cancelledByUid': admin.uid,
        'cancelReason': reason,
        'cancellationFee': 0,
      });

      if (driverId != null && _tripBelongsTo(tripSnap, ride.id)) {
        tx.update(_trips.doc(driverId), {
          'status': 'cancelled',
          'cancelledBy': 'system',
          'cancelReason': reason,
        });
        if (locSnap != null && locSnap.exists) {
          tx.update(_locations.doc(driverId), {'busy': false});
        }
      }
      for (final offer in offers) {
        tx.update(offer.reference, {'status': 'closed'});
      }
      tx.set(
        _db.collection(Audit.collection).doc(),
        Audit.entry(
          admin,
          action: 'ride.cancel',
          targetType: 'ride',
          targetId: ride.id,
          summary: 'Cancelled ride ${Fmt.shortId(ride.id)}: $reason',
        ),
      );
    });
  }

  /// Hands a ride that has not started yet to [driver] (who must be active
  /// and free). The previous driver, if any, is released.
  Future<void> reassignRide(Ride ride, Applicant driver, String reason) async {
    final admin = _admin();
    final rideRef = _rides.doc(ride.id);
    final newTripRef = _trips.doc(driver.id);
    final newLocRef = _locations.doc(driver.id);
    final offers = await _pendingOffers(ride.id);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(rideRef);
      if (!snap.exists) throw const AdminActionException('Ride not found.');
      final current = Ride.fromDoc(snap);
      if (!current.status.canReassign) {
        throw AdminActionException(
          'A ride that is ${current.status.label.toLowerCase()} cannot be reassigned.',
        );
      }
      if (current.driverId == driver.id) {
        throw const AdminActionException('This driver already has the ride.');
      }

      final newTrip = await tx.get(newTripRef);
      final newLoc = await tx.get(newLocRef);
      final oldId = current.driverId;
      DocumentSnapshot<Map<String, dynamic>>? oldTrip;
      DocumentSnapshot<Map<String, dynamic>>? oldLoc;
      if (oldId != null && oldId.isNotEmpty) {
        oldTrip = await tx.get(_trips.doc(oldId));
        oldLoc = await tx.get(_locations.doc(oldId));
      }

      final tripData = newTrip.data();
      final tripStatus = tripData?['status'] as String?;
      final tripBusy =
          tripStatus == 'accepted' ||
          tripStatus == 'arrived' ||
          tripStatus == 'inProgress' ||
          tripStatus == 'in_progress';
      if (newTrip.exists && tripBusy && !_tripBelongsTo(newTrip, ride.id)) {
        throw const AdminActionException(
          'That driver is already on another trip. Pick a free driver.',
        );
      }
      if (newLoc.data()?['busy'] == true) {
        throw const AdminActionException(
          'That driver just became busy. Pick another one.',
        );
      }

      tx.update(rideRef, {
        'driverId': driver.id,
        'driverName': driver.name,
        'driverPhone': driver.phone,
        'vehicle': driver.vehicle.title,
        'plate': driver.vehicle.plate,
        'driverPhotoUrl': driver.photoUrl,
        'vehiclePhotoUrl': driver.vehicle.mainPhoto,
        'driverRating': FieldValue.delete(),
        'driverRatingCount': 0,
        'status': RideStatus.accepted.name,
        'acceptedAt': FieldValue.serverTimestamp(),
        'arrivedAt': FieldValue.delete(),
        'reassignedAt': FieldValue.serverTimestamp(),
        'reassignedBy': admin.uid,
        'reassignReason': reason,
        'previousDriverId': oldId ?? '',
      });

      final first = ride.passengerName.trim().split(' ').first;
      tx.set(newTripRef, {
        'rideId': ride.id,
        'status': 'accepted',
        'passengerName': ride.passengerName,
        'passengerFirstName': first.isEmpty ? 'Passenger' : first,
        'passengerPhone': ride.passengerPhone,
        'paymentMethod': ride.paymentMethod,
        'category': ride.category,
        'pickup': ride.pickup.toMap(),
        'dropoff': ride.dropoff.toMap(),
        'fare': ride.fare,
        'driverEarning': ride.driverEarning,
        'polyline': ride.polyline,
        'pinRequired': ride.pinRequired,
        'assignedByAdmin': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (newLoc.exists) tx.update(newLocRef, {'busy': true});

      if (oldId != null && _tripBelongsTo(oldTrip, ride.id)) {
        tx.update(_trips.doc(oldId), {
          'status': 'cancelled',
          'cancelledBy': 'system',
          'cancelReason': 'Reassigned by support',
        });
        if (oldLoc != null && oldLoc.exists) {
          tx.update(_locations.doc(oldId), {'busy': false});
        }
      }
      for (final offer in offers) {
        tx.update(offer.reference, {'status': 'closed'});
      }
      tx.set(
        _db.collection(Audit.collection).doc(),
        Audit.entry(
          admin,
          action: 'ride.reassign',
          targetType: 'ride',
          targetId: ride.id,
          summary:
              'Reassigned ride ${Fmt.shortId(ride.id)} '
              'to ${driver.name}: $reason',
        ),
      );
    });
  }
}
