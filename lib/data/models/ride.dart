import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

/// Lifecycle of a ride, stored by name in `rides/{id}.status`.
enum RideStatus {
  searching('Searching'),
  accepted('Driver assigned'),
  arrived('Driver arrived'),
  inProgress('In progress'),
  completed('Completed'),
  cancelled('Cancelled'),
  expired('Expired');

  const RideStatus(this.label);
  final String label;

  bool get isActive =>
      this == searching ||
      this == accepted ||
      this == arrived ||
      this == inProgress;

  /// An admin may hand the ride to another driver until the trip has started.
  bool get canReassign =>
      this == searching || this == accepted || this == arrived;

  static const activeNames = ['searching', 'accepted', 'arrived', 'inProgress'];

  static RideStatus fromValue(String? v) =>
      values.firstWhere((s) => s.name == v, orElse: () => RideStatus.cancelled);
}

class RidePlace {
  const RidePlace({required this.address, required this.point});

  final String address;
  final GeoPoint point;

  LatLng get latLng => LatLng(point.latitude, point.longitude);
  bool get hasLocation => point.latitude != 0 || point.longitude != 0;

  static RidePlace fromMap(dynamic m) {
    if (m is Map && m['location'] is GeoPoint) {
      return RidePlace(
        address: m['address'] as String? ?? '',
        point: m['location'] as GeoPoint,
      );
    }
    return const RidePlace(address: '', point: GeoPoint(0, 0));
  }

  Map<String, dynamic> toMap() => {'address': address, 'location': point};
}

/// Read model of `rides/{id}` (written by the passenger app and the dispatch
/// functions).
class Ride {
  const Ride({
    required this.id,
    required this.passengerId,
    required this.passengerName,
    required this.passengerPhone,
    required this.status,
    required this.category,
    required this.pickup,
    required this.dropoff,
    required this.distanceKm,
    required this.durationMin,
    required this.fare,
    required this.driverEarning,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.pin,
    required this.currency,
    required this.polyline,
    required this.fareLines,
    required this.priceMultiplier,
    required this.cancellationFee,
    required this.pinRequired,
    required this.driverRatingCount,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.vehicle,
    this.plate,
    this.createdAt,
    this.expiresAt,
    this.acceptedAt,
    this.arrivedAt,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
    this.cancelledBy,
    this.cancelReason,
    this.cancelledByAdmin = false,
    this.rating,
    this.driverRating,
    this.paymentError = '',
  });

  final String id;
  final String passengerId;
  final String passengerName;
  final String passengerPhone;
  final RideStatus status;
  final String category;
  final RidePlace pickup;
  final RidePlace dropoff;
  final double distanceKm;
  final int durationMin;

  /// What the passenger pays, whole NOK.
  final int fare;

  /// What the driver earns after commission, whole NOK.
  final int driverEarning;
  final String paymentMethod;
  final String paymentStatus;
  final String paymentError;
  final String pin;
  final bool pinRequired;
  final String currency;
  final String polyline;
  final List<Map<String, dynamic>> fareLines;
  final double priceMultiplier;
  final int cancellationFee;

  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final String? vehicle;
  final String? plate;

  final DateTime? createdAt;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final DateTime? arrivedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final String? cancelledBy;
  final String? cancelReason;
  final bool cancelledByAdmin;

  /// Stars (1..5) given by the passenger after the trip.
  final int? rating;
  final double? driverRating;
  final int driverRatingCount;

  bool get hasDriver => driverId != null && driverId!.isNotEmpty;

  /// Platform share of the fare (what is left after the driver's earning).
  int get commission =>
      status == RideStatus.completed ? fare - driverEarning : 0;

  bool get isLowRated => rating != null && rating! <= 2;

  /// Lower-case text used by the list search.
  String get searchText => [
    id,
    passengerName,
    passengerPhone,
    driverName ?? '',
    driverPhone ?? '',
    plate ?? '',
    pickup.address,
    dropoff.address,
  ].join(' ').toLowerCase();

  static DateTime? _dt(dynamic v) => v is Timestamp ? v.toDate() : null;

  factory Ride.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    num n(String k) => m[k] is num ? m[k] as num : 0;
    final multiplier = n('priceMultiplier').toDouble();
    return Ride(
      id: doc.id,
      passengerId: m['passengerId'] as String? ?? '',
      passengerName: m['passengerName'] as String? ?? '',
      passengerPhone: m['passengerPhone'] as String? ?? '',
      status: RideStatus.fromValue(m['status'] as String?),
      category: m['category'] as String? ?? 'economy',
      pickup: RidePlace.fromMap(m['pickup']),
      dropoff: RidePlace.fromMap(m['dropoff']),
      distanceKm: n('distanceKm').toDouble(),
      durationMin: n('durationMin').round(),
      fare: n('fare').round(),
      driverEarning: n('driverEarning').round(),
      paymentMethod: m['paymentMethod'] as String? ?? 'card',
      paymentStatus: m['paymentStatus'] as String? ?? '',
      paymentError: m['paymentError'] as String? ?? '',
      pin: m['pin'] as String? ?? '',
      pinRequired: m['pinRequired'] != false,
      currency: m['currency'] as String? ?? 'NOK',
      polyline: m['polyline'] as String? ?? '',
      fareLines: (m['fareLines'] is List)
          ? (m['fareLines'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
          : const [],
      priceMultiplier: multiplier == 0 ? 1 : multiplier,
      cancellationFee: n('cancellationFee').round(),
      driverId: m['driverId'] as String?,
      driverName: m['driverName'] as String?,
      driverPhone: m['driverPhone'] as String?,
      vehicle: m['vehicle'] as String?,
      plate: m['plate'] as String?,
      createdAt: _dt(m['createdAt']),
      expiresAt: _dt(m['expiresAt']),
      acceptedAt: _dt(m['acceptedAt']),
      arrivedAt: _dt(m['arrivedAt']),
      startedAt: _dt(m['startedAt']),
      completedAt: _dt(m['completedAt']),
      cancelledAt: _dt(m['cancelledAt']),
      cancelledBy: m['cancelledBy'] as String?,
      cancelReason: m['cancelReason'] as String?,
      cancelledByAdmin: m['cancelledByAdmin'] == true,
      rating: m['rating'] is num ? (m['rating'] as num).round() : null,
      driverRating: m['driverRating'] is num
          ? (m['driverRating'] as num).toDouble()
          : null,
      driverRatingCount: n('driverRatingCount').round(),
    );
  }
}
