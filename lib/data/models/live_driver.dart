import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';

/// `driver_locations/{uid}`: written by the driver app while online.
class LiveDriver {
  const LiveDriver({
    required this.uid,
    required this.position,
    required this.online,
    required this.busy,
    required this.heading,
    required this.speed,
    required this.categories,
    this.updatedAt,
  });

  final String uid;
  final LatLng position;
  final bool online;

  /// Set by dispatch while the driver is on a trip.
  final bool busy;
  final double heading;

  /// Metres per second.
  final double speed;
  final List<String> categories;
  final DateTime? updatedAt;

  /// Online AND the last update is recent (a closed app leaves `online: true`
  /// behind, so freshness decides).
  bool isLive(DateTime now) {
    if (!online) return false;
    final at = updatedAt;
    if (at == null) return true;
    return now.difference(at) <= AppConfig.driverFreshness;
  }

  double get speedKmh => speed * 3.6;

  /// Null when the document has no position.
  static LiveDriver? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data();
    if (m == null) return null;
    final loc = m['location'];
    if (loc is! GeoPoint) return null;
    final ts = m['updatedAt'];
    return LiveDriver(
      uid: doc.id,
      position: LatLng(loc.latitude, loc.longitude),
      online: m['online'] == true,
      busy: m['busy'] == true,
      heading: m['heading'] is num ? (m['heading'] as num).toDouble() : 0,
      speed: m['speed'] is num ? (m['speed'] as num).toDouble() : 0,
      categories:
          (m['categories'] as List?)?.whereType<String>().toList() ?? const [],
      updatedAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}
