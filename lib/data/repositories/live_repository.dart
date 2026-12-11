import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/live_driver.dart';

/// Real-time driver positions (`driver_locations`).
class LiveRepository {
  LiveRepository(this._db);
  final FirebaseFirestore _db;

  /// Drivers flagged online. Callers still apply [LiveDriver.isLive] because
  /// a driver whose app was killed keeps `online: true` until a heartbeat is
  /// missed.
  Stream<List<LiveDriver>> watchOnlineDrivers() => _db
      .collection('driver_locations')
      .where('online', isEqualTo: true)
      .snapshots()
      .map(
        (s) => s.docs.map(LiveDriver.fromDoc).whereType<LiveDriver>().toList(),
      );

  /// One driver's position (null when the driver has none).
  Stream<LiveDriver?> watchDriver(String uid) => _db
      .collection('driver_locations')
      .doc(uid)
      .snapshots()
      .map(LiveDriver.fromDoc);
}
