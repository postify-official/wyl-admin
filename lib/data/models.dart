import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../core/config.dart';
import '../core/theme.dart';

// ---------------------------------------------------------------- helpers

DateTime? _dt(dynamic v) => v is Timestamp ? v.toDate() : null;
double _d(dynamic v, [double def = 0]) => v is num ? v.toDouble() : def;
int _i(dynamic v, [int def = 0]) => v is num ? v.round() : def;
String _s(dynamic v, [String def = '']) => v is String ? v : def;
Map<String, dynamic> _m(dynamic v) =>
    v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

LatLng? _latLng(dynamic v) =>
    v is GeoPoint ? LatLng(v.latitude, v.longitude) : null;

// ---------------------------------------------------------------- rides

/// Same values the apps store by name in `rides/{id}.status`.
enum RideStatus {
  searching('Searching', Brand.sky),
  accepted('Accepted', Brand.violet),
  arrived('Arrived', Brand.warning),
  inProgress('In progress', Brand.primary),
  completed('Completed', Brand.success),
  cancelled('Cancelled', Brand.danger),
  expired('Expired', Color(0xFF8D9BB5));

  const RideStatus(this.label, this.color);
  final String label;
  final Color color;

  bool get isActive =>
      this == searching || this == accepted || this == arrived || this == inProgress;

  /// Admin may cancel while nothing is finished.
  bool get canCancel => isActive;

  /// Admin may send the ride back to dispatch.
  bool get canReassign =>
      this == accepted || this == arrived || this == expired || this == searching;

  static const activeNames = ['searching', 'accepted', 'arrived', 'inProgress'];

  static RideStatus fromValue(String? v) => values.firstWhere(
        (s) => s.name == v,
        orElse: () => RideStatus.cancelled,
      );
}

class RidePlace {
  const RidePlace(this.address, this.point);
  final String address;
  final LatLng? point;

  factory RidePlace.fromMap(dynamic m) {
    final map = _m(m);
    return RidePlace(_s(map['address']), _latLng(map['location']));
  }
}

class AdminRide {
  const AdminRide({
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
    required this.currency,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.polyline,
    required this.fareLines,
    required this.priceMultiplier,
    required this.cancellationFee,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.vehicle,
    this.plate,
    this.createdAt,
    this.acceptedAt,
    this.arrivedAt,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
    this.cancelledBy,
    this.cancelReason,
    this.rating,
    this.driverRating,
    this.reassignCount = 0,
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
  final int fare;
  final int driverEarning;
  final String currency;
  final String paymentMethod;
  final String paymentStatus;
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
  final DateTime? acceptedAt;
  final DateTime? arrivedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final String? cancelledBy;
  final String? cancelReason;

  /// Stars the passenger gave the trip (1-5).
  final int? rating;
  final double? driverRating;
  final int reassignCount;

  bool get hasDriver => driverId != null && driverId!.isNotEmpty;

  /// Platform share of a finished trip.
  int get commission => (fare - driverEarning).clamp(0, 1 << 30);

  factory AdminRide.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final mult = _d(m['priceMultiplier']);
    return AdminRide(
      id: doc.id,
      passengerId: _s(m['passengerId']),
      passengerName: _s(m['passengerName']),
      passengerPhone: _s(m['passengerPhone']),
      status: RideStatus.fromValue(m['status'] as String?),
      category: _s(m['category'], 'economy'),
      pickup: RidePlace.fromMap(m['pickup']),
      dropoff: RidePlace.fromMap(m['dropoff']),
      distanceKm: _d(m['distanceKm']),
      durationMin: _i(m['durationMin']),
      fare: _i(m['fare']),
      driverEarning: _i(m['driverEarning']),
      currency: _s(m['currency'], 'NOK'),
      paymentMethod: _s(m['paymentMethod'], 'card'),
      paymentStatus: _s(m['paymentStatus']),
      polyline: _s(m['polyline']),
      fareLines: m['fareLines'] is List
          ? (m['fareLines'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : const [],
      priceMultiplier: mult == 0 ? 1 : mult,
      cancellationFee: _i(m['cancellationFee']),
      driverId: m['driverId'] as String?,
      driverName: m['driverName'] as String?,
      driverPhone: m['driverPhone'] as String?,
      vehicle: m['vehicle'] as String?,
      plate: m['plate'] as String?,
      createdAt: _dt(m['createdAt']),
      acceptedAt: _dt(m['acceptedAt']),
      arrivedAt: _dt(m['arrivedAt']),
      startedAt: _dt(m['startedAt']),
      completedAt: _dt(m['completedAt']),
      cancelledAt: _dt(m['cancelledAt']),
      cancelledBy: m['cancelledBy'] as String?,
      cancelReason: m['cancelReason'] as String?,
      rating: m['rating'] is num ? (m['rating'] as num).round() : null,
      driverRating: m['driverRating'] is num ? (m['driverRating'] as num).toDouble() : null,
      reassignCount: _i(m['reassignCount']),
    );
  }
}

// ---------------------------------------------------------------- drivers

enum DriverStatus {
  pendingReview('pending_review', 'Needs review', Brand.warning),
  onboarding('onboarding', 'Setting up', Color(0xFF8D9BB5)),
  activationReview('activation_review', 'Needs review', Brand.warning),
  active('active', 'Active', Brand.success),
  rejected('rejected', 'Rejected', Brand.danger),
  suspended('suspended', 'Suspended', Brand.violet);

  const DriverStatus(this.value, this.label, this.color);
  final String value;
  final String label;
  final Color color;

  bool get isInReview => this == pendingReview || this == activationReview;

  static DriverStatus fromValue(String? v) => values.firstWhere(
        (s) => s.value == v,
        orElse: () => DriverStatus.pendingReview,
      );
}

enum DocReview { pending, approved, rejected }

class DriverDoc {
  const DriverDoc({
    required this.key,
    required this.title,
    required this.group,
    required this.url,
    this.uploadedAt,
    this.review = DocReview.pending,
    this.note = '',
  });

  final String key;
  final String title;
  final String group;
  final String url;
  final DateTime? uploadedAt;
  final DocReview review;
  final String note;
}

/// Documents the driver app asks for, per group.
abstract final class DocSpec {
  static const driver = [
    'drivingLicenceFront',
    'drivingLicenceBack',
    'taxiDriverPermit',
    'identityFront',
    'identityBack',
  ];
  static const vehicle = [
    'taxiOperatorLicence',
    'companyRegistration',
    'vehicleInsurance',
    'vehicleRegistration',
    'taximeter',
  ];

  static const titles = {
    'drivingLicenceFront': 'Driving licence (front)',
    'drivingLicenceBack': 'Driving licence (back)',
    'taxiDriverPermit': 'Taxi driver permit',
    'identityFront': 'ID card (front)',
    'identityBack': 'ID card (back)',
    'taxiOperatorLicence': 'Taxi operator licence',
    'companyRegistration': 'Company registration',
    'vehicleInsurance': 'Vehicle insurance',
    'vehicleRegistration': 'Vehicle registration',
    'taximeter': 'Taximeter information',
  };

  /// Required documents for an operator type (fleet drivers need no vehicle papers).
  static List<String> requiredFor(String operatorType) => [
        ...driver,
        if (operatorType != 'fleet_driver') ...vehicle,
      ];
}

class DriverApp {
  const DriverApp({
    required this.id,
    required this.status,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.phoneVerified,
    required this.operatorType,
    required this.documents,
    required this.vehicle,
    required this.address,
    required this.approvedCategories,
    required this.photoUrl,
    required this.fleetName,
    required this.hasAgreement,
    this.reason,
    this.createdAt,
    this.submittedAt,
    this.reviewedAt,
    this.reviewedBy,
  });

  final String id;
  final DriverStatus status;
  final String? reason;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final bool phoneVerified;
  final String operatorType;
  final Map<String, DriverDoc> documents;
  final Map<String, dynamic> vehicle;
  final Map<String, dynamic> address;
  final List<String> approvedCategories;
  final String photoUrl;
  final String fleetName;
  final bool hasAgreement;
  final DateTime? createdAt;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final String? reviewedBy;

  String get fullName {
    final n = '$firstName $lastName'.trim();
    return n.isEmpty ? 'Driver ${id.substring(0, id.length < 6 ? id.length : 6)}' : n;
  }

  String get initials {
    final a = firstName.isEmpty ? '' : firstName[0];
    final b = lastName.isEmpty ? '' : lastName[0];
    final s = (a + b).toUpperCase();
    return s.isEmpty ? 'D' : s;
  }

  String get operatorLabel => switch (operatorType) {
        'fleet_driver' => 'Fleet driver',
        'fleet_owner' => 'Fleet owner',
        _ => 'Independent',
      };

  bool get isFleetDriver => operatorType == 'fleet_driver';

  List<String> get requiredDocs => DocSpec.requiredFor(operatorType);

  int get uploadedRequired => requiredDocs.where(documents.containsKey).length;

  int get approvedRequired => requiredDocs
      .where((k) => documents[k]?.review == DocReview.approved)
      .length;

  bool get hasRejectedDoc =>
      documents.values.any((d) => d.review == DocReview.rejected);

  bool get allDocsUploaded => uploadedRequired == requiredDocs.length;
  bool get allDocsApproved => approvedRequired == requiredDocs.length;

  String get vehicleSummary {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = vehicle[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
        if (v is num) return '$v';
      }
      return '';
    }

    final parts = [
      pick(['make', 'brand']),
      pick(['model']),
      pick(['year']),
    ].where((e) => e.isNotEmpty).toList();
    final plate = pick(['plate', 'plateNumber', 'registrationNumber', 'licencePlate']);
    final car = parts.join(' ');
    if (car.isEmpty && plate.isEmpty) return '-';
    return plate.isEmpty ? car : (car.isEmpty ? plate : '$car · $plate');
  }

  factory DriverApp.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final personal = _m(m['personal']);
    final reviews = _m(m['documentReviews']);
    final docs = <String, DriverDoc>{};
    _m(m['documents']).forEach((key, value) {
      final d = _m(value);
      final r = _m(reviews[key]);
      docs[key] = DriverDoc(
        key: key,
        title: _s(d['title'], DocSpec.titles[key] ?? key),
        group: _s(d['group']),
        url: _s(d['url']),
        uploadedAt: _dt(d['uploadedAt']),
        review: switch (_s(r['status'])) {
          'approved' => DocReview.approved,
          'rejected' => DocReview.rejected,
          _ => DocReview.pending,
        },
        note: _s(r['note']),
      );
    });
    return DriverApp(
      id: doc.id,
      status: DriverStatus.fromValue(m['status'] as String?),
      reason: m['statusReason'] as String?,
      firstName: _s(personal['firstName']),
      lastName: _s(personal['lastName']),
      email: _s(personal['email']),
      phone: _s(personal['phone']),
      phoneVerified: m['phoneVerified'] == true,
      operatorType: _s(_m(m['operator'])['type'], 'independent'),
      documents: docs,
      vehicle: _m(m['vehicle']),
      address: _m(m['address']),
      approvedCategories:
          (m['approvedCategories'] as List?)?.whereType<String>().toList() ?? const [],
      photoUrl: _s(_m(m['profilePhoto'])['url']),
      fleetName: _s(_m(m['fleet'])['companyName']),
      hasAgreement: _m(m['agreement']).isNotEmpty,
      createdAt: _dt(m['createdAt']),
      submittedAt: _dt(m['submittedAt']),
      reviewedAt: _dt(m['reviewedAt']),
      reviewedBy: m['reviewedBy'] as String?,
    );
  }
}

class DriverLocation {
  const DriverLocation({
    required this.id,
    required this.point,
    required this.heading,
    required this.speed,
    required this.online,
    required this.busy,
    required this.categories,
    this.updatedAt,
  });

  final String id;
  final LatLng point;
  final double heading;
  final double speed;
  final bool online;
  final bool busy;
  final List<String> categories;
  final DateTime? updatedAt;

  bool get isFresh =>
      updatedAt != null && DateTime.now().difference(updatedAt!) < kDriverStaleAfter;

  /// Online AND recently seen: counts as an active driver.
  bool get isActive => online && isFresh;

  static DriverLocation? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data();
    if (m == null) return null;
    final p = _latLng(m['location']);
    if (p == null) return null;
    return DriverLocation(
      id: doc.id,
      point: p,
      heading: _d(m['heading'], -1),
      speed: _d(m['speed']),
      online: m['online'] == true,
      busy: m['busy'] == true,
      categories: (m['categories'] as List?)?.whereType<String>().toList() ?? const [],
      updatedAt: _dt(m['updatedAt']),
    );
  }
}

// ---------------------------------------------------------------- customers

class Passenger {
  const Passenger({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.language,
    required this.photoUrl,
    required this.savedPlaces,
    required this.blocked,
    this.blockedReason,
    this.blockedAt,
    this.createdAt,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String language;
  final String photoUrl;
  final int savedPlaces;
  final bool blocked;
  final String? blockedReason;
  final DateTime? blockedAt;
  final DateTime? createdAt;

  String get fullName {
    final n = '$firstName $lastName'.trim();
    return n.isEmpty ? 'Customer ${id.substring(0, id.length < 6 ? id.length : 6)}' : n;
  }

  String get initials {
    final a = firstName.isEmpty ? '' : firstName[0];
    final b = lastName.isEmpty ? '' : lastName[0];
    final s = (a + b).toUpperCase();
    return s.isEmpty ? 'C' : s;
  }

  factory Passenger.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final personal = _m(m['personal']);
    return Passenger(
      id: doc.id,
      firstName: _s(personal['firstName']),
      lastName: _s(personal['lastName']),
      email: _s(personal['email']),
      phone: _s(personal['phone']),
      language: _s(_m(m['preferences'])['language'], 'en'),
      photoUrl: _s(_m(m['profilePhoto'])['url']),
      savedPlaces: m['savedPlaces'] is List ? (m['savedPlaces'] as List).length : 0,
      blocked: m['blocked'] == true,
      blockedReason: m['blockedReason'] as String?,
      blockedAt: _dt(m['blockedAt']),
      createdAt: _dt(m['createdAt']),
    );
  }
}

// ---------------------------------------------------------------- pricing

class Tariff {
  const Tariff({
    required this.base,
    required this.perKm,
    required this.perMin,
    required this.minFare,
    required this.bookingFee,
  });

  final double base;
  final double perKm;
  final double perMin;
  final double minFare;
  final double bookingFee;

  Map<String, dynamic> toMap() => {
        'base': base,
        'perKm': perKm,
        'perMin': perMin,
        'minFare': minFare,
        'bookingFee': bookingFee,
      };

  factory Tariff.fromMap(dynamic raw, Tariff fallback) {
    final m = _m(raw);
    return Tariff(
      base: _d(m['base'], fallback.base),
      perKm: _d(m['perKm'], fallback.perKm),
      perMin: _d(m['perMin'], fallback.perMin),
      minFare: _d(m['minFare'], fallback.minFare),
      bookingFee: _d(m['bookingFee'], fallback.bookingFee),
    );
  }
}

/// `config/pricing`: the same document both apps read. Defaults are the
/// built-in defaults of the apps, so a missing document shows real values.
class PricingConfig {
  const PricingConfig({
    required this.tariffs,
    required this.nightMultiplier,
    required this.weekendNightMultiplier,
    required this.peakMultiplier,
    required this.surge,
    required this.surgeCap,
    required this.airportFee,
    required this.commission,
    required this.freeCancelSeconds,
    required this.cancelFeeEnRoute,
    required this.cancelFeeArrived,
    required this.trafficFactorPeak,
    this.exists = true,
  });

  final Map<String, Tariff> tariffs;
  final double nightMultiplier;
  final double weekendNightMultiplier;
  final double peakMultiplier;
  final double surge;
  final double surgeCap;
  final double airportFee;

  /// Share of the fare kept by the platform, 0.0 - 0.5.
  final double commission;
  final int freeCancelSeconds;
  final double cancelFeeEnRoute;
  final double cancelFeeArrived;
  final double trafficFactorPeak;

  /// False when `config/pricing` does not exist yet (defaults are shown).
  final bool exists;

  static const defaults = PricingConfig(
    tariffs: {
      'economy': Tariff(base: 25, perKm: 10.5, perMin: 3.2, minFare: 59, bookingFee: 9),
      'comfort': Tariff(base: 35, perKm: 13.5, perMin: 4.0, minFare: 89, bookingFee: 9),
      'xl': Tariff(base: 45, perKm: 15.5, perMin: 4.6, minFare: 119, bookingFee: 12),
      'electric': Tariff(base: 28, perKm: 11.3, perMin: 3.4, minFare: 65, bookingFee: 9),
    },
    nightMultiplier: 1.15,
    weekendNightMultiplier: 1.20,
    peakMultiplier: 1.10,
    surge: 1.0,
    surgeCap: 2.0,
    airportFee: 45,
    commission: 0.20,
    freeCancelSeconds: 120,
    cancelFeeEnRoute: 30,
    cancelFeeArrived: 49,
    trafficFactorPeak: 1.15,
    exists: false,
  );

  factory PricingConfig.fromMap(Map<String, dynamic>? m) {
    if (m == null) return defaults;
    final t = _m(m['tariffs']);
    return PricingConfig(
      tariffs: {
        for (final c in RideCategories.all)
          c: Tariff.fromMap(t[c], defaults.tariffs[c]!),
      },
      nightMultiplier: _d(m['nightMultiplier'], defaults.nightMultiplier),
      weekendNightMultiplier:
          _d(m['weekendNightMultiplier'], defaults.weekendNightMultiplier),
      peakMultiplier: _d(m['peakMultiplier'], defaults.peakMultiplier),
      surge: _d(m['surge'], 1.0),
      surgeCap: _d(m['surgeCap'], defaults.surgeCap),
      airportFee: _d(m['airportFee'], defaults.airportFee),
      commission: _d(m['commission'], defaults.commission),
      freeCancelSeconds: _i(m['freeCancelSeconds'], defaults.freeCancelSeconds),
      cancelFeeEnRoute: _d(m['cancelFeeEnRoute'], defaults.cancelFeeEnRoute),
      cancelFeeArrived: _d(m['cancelFeeArrived'], defaults.cancelFeeArrived),
      trafficFactorPeak: _d(m['trafficFactorPeak'], defaults.trafficFactorPeak),
      exists: true,
    );
  }

  Map<String, dynamic> toMap() => {
        'tariffs': {for (final e in tariffs.entries) e.key: e.value.toMap()},
        'nightMultiplier': nightMultiplier,
        'weekendNightMultiplier': weekendNightMultiplier,
        'peakMultiplier': peakMultiplier,
        'surge': surge,
        'surgeCap': surgeCap,
        'airportFee': airportFee,
        'commission': commission,
        'freeCancelSeconds': freeCancelSeconds,
        'cancelFeeEnRoute': cancelFeeEnRoute,
        'cancelFeeArrived': cancelFeeArrived,
        'trafficFactorPeak': trafficFactorPeak,
      };
}
