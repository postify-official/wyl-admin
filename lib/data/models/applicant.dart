import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/format.dart';
import 'fare_config.dart';

/// Who is being reviewed: a driver (`driver_applications/{uid}`) or a fleet
/// owner (`fleets/{uid}`). Both go through the same admin review.
enum ApplicantKind {
  driver('driver_applications', 'Driver'),
  fleet('fleets', 'Fleet owner');

  const ApplicantKind(this.collection, this.label);
  final String collection;
  final String label;

  /// Field that holds the reason shown to the applicant.
  String get reasonField => this == driver ? 'statusReason' : 'reason';
}

/// Account states, same strings as the driver app's `DriverStatus` and the
/// fleet's `FleetStatus`.
abstract final class AppStatus {
  static const onboarding = 'onboarding';
  static const pendingReview = 'pending_review';
  static const activationReview = 'activation_review';
  static const active = 'active';
  static const rejected = 'rejected';
  static const suspended = 'suspended';

  static const all = [pendingReview, active, onboarding, rejected, suspended];

  static bool inReview(String s) => s == pendingReview || s == activationReview;

  static String label(String s) => switch (s) {
    onboarding => 'Setting up',
    pendingReview || activationReview => 'Under review',
    active => 'Active',
    rejected => 'Rejected',
    suspended => 'Blocked',
    _ => Fmt.humanize(s),
  };
}

/// The documents a driver or fleet owner uploads (keys match the driver app's
/// `DriverDocument` enum).
abstract final class DocCatalog {
  static const _titles = <String, String>{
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

  static const order = [
    'drivingLicenceFront',
    'drivingLicenceBack',
    'taxiDriverPermit',
    'identityFront',
    'identityBack',
    'taxiOperatorLicence',
    'companyRegistration',
    'vehicleInsurance',
    'vehicleRegistration',
    'taximeter',
  ];

  static const _driverKeys = [
    'drivingLicenceFront',
    'drivingLicenceBack',
    'taxiDriverPermit',
    'identityFront',
    'identityBack',
  ];
  static const _vehicleKeys = [
    'taxiOperatorLicence',
    'companyRegistration',
    'vehicleInsurance',
    'vehicleRegistration',
    'taximeter',
  ];
  static const _fleetOwnerKeys = [
    'identityFront',
    'identityBack',
    'taxiOperatorLicence',
    'companyRegistration',
  ];

  /// Documents that carry an expiry date worth tracking.
  static const _expirable = {
    'drivingLicenceFront',
    'taxiDriverPermit',
    'identityFront',
    'taxiOperatorLicence',
    'vehicleInsurance',
    'vehicleRegistration',
    'taximeter',
  };
  static bool expirable(String key) => _expirable.contains(key);

  /// Papers that belong to a car (fleet vehicles are reviewed with these).
  static const vehicleKeys = [
    'vehicleInsurance',
    'vehicleRegistration',
    'taximeter',
  ];

  static String title(String key) => _titles[key] ?? Fmt.humanize(key);

  /// Documents that must exist before an applicant can be approved.
  /// Independent drivers: all ten. Fleet drivers: personal documents only
  /// (the fleet owns the car). Fleet owners: ID + company papers.
  static List<String> requiredFor(ApplicantKind kind, String operatorType) {
    if (kind == ApplicantKind.fleet) return _fleetOwnerKeys;
    if (operatorType == 'fleet_driver') return _driverKeys;
    return [..._driverKeys, ..._vehicleKeys];
  }
}

enum DocState { pending, approved, rejected }

/// One uploaded document together with its review state.
class ApplicantDocument {
  const ApplicantDocument({
    required this.key,
    required this.url,
    required this.state,
    this.uploadedAt,
    this.resubmitted = false,
    this.reason = '',
    this.reviewedAt,
    this.reviewedBy = '',
    this.expiresAt,
  });

  final String key;
  final String url;
  final DocState state;

  /// Optional expiry date an admin entered when approving (licences, permits,
  /// insurance).
  final DateTime? expiresAt;
  final DateTime? uploadedAt;

  /// The applicant uploaded a new file after the last review.
  final bool resubmitted;
  final String reason;
  final DateTime? reviewedAt;
  final String reviewedBy;

  String get title => DocCatalog.title(key);
  bool get hasFile => url.isNotEmpty;

  bool isExpired(DateTime now) =>
      state == DocState.approved &&
      expiresAt != null &&
      expiresAt!.isBefore(now);

  /// Approved, not yet expired, but expiring within [days].
  bool expiresSoon(DateTime now, {int days = 30}) =>
      state == DocState.approved &&
      expiresAt != null &&
      !expiresAt!.isBefore(now) &&
      expiresAt!.difference(now).inDays <= days;

  /// Counts as fully approved: approved and not expired.
  bool isValid(DateTime now) => state == DocState.approved && !isExpired(now);
}

/// A review decision on something other than a single file: the vehicle of an
/// independent driver (`driver_applications/{uid}.vehicleReview`).
class ReviewInfo {
  const ReviewInfo({
    this.status = pending,
    this.reason = '',
    this.reviewedAt,
    this.reviewedBy = '',
  });

  static const pending = 'pending';
  static const approved = 'approved';
  static const rejected = 'rejected';
  static const changesRequested = 'changes_requested';

  final String status;
  final String reason;
  final DateTime? reviewedAt;
  final String reviewedBy;

  bool get isApproved => status == approved;
  bool get isRejected => status == rejected;

  String get label => switch (status) {
    approved => 'Approved',
    rejected => 'Rejected',
    changesRequested => 'Changes requested',
    _ => 'To review',
  };

  factory ReviewInfo.fromMap(dynamic raw) {
    if (raw is! Map) return const ReviewInfo();
    final at = raw['reviewedAt'];
    return ReviewInfo(
      status: raw['status'] as String? ?? pending,
      reason: raw['reason'] as String? ?? '',
      reviewedAt: at is Timestamp ? at.toDate() : null,
      reviewedBy: raw['reviewedByName'] as String? ?? '',
    );
  }
}

class VehicleInfo {
  const VehicleInfo({
    this.make = '',
    this.model = '',
    this.year = 0,
    this.plate = '',
    this.color = '',
    this.fuelType = '',
    this.seats = 0,
    this.photos = const {},
  });

  final String make;
  final String model;
  final int year;
  final String plate;
  final String color;
  final String fuelType;
  final int seats;

  /// Photo slot -> download URL.
  final Map<String, String> photos;

  bool get isEmpty => make.isEmpty && model.isEmpty && plate.isEmpty;

  /// "Toyota Camry 2021" (shown to passengers as the vehicle).
  String get title => [make, model].where((s) => s.isNotEmpty).join(' ');

  /// Best photo to show the passenger (front if it exists).
  String get mainPhoto {
    if (photos.isEmpty) return '';
    return photos['front'] ?? photos.values.first;
  }

  factory VehicleInfo.fromMap(dynamic raw) {
    if (raw is! Map) return const VehicleInfo();
    final photos = <String, String>{};
    final p = raw['photos'];
    if (p is Map) {
      p.forEach((k, v) {
        final url = v is Map ? v['url'] : null;
        if (url is String && url.isNotEmpty) photos['$k'] = url;
      });
    }
    return VehicleInfo(
      make: raw['make'] as String? ?? '',
      model: raw['model'] as String? ?? '',
      year: (raw['year'] as num?)?.toInt() ?? 0,
      plate: raw['registrationPlate'] as String? ?? '',
      color: raw['color'] as String? ?? '',
      fuelType: raw['fuelType'] as String? ?? '',
      seats: (raw['seats'] as num?)?.toInt() ?? 0,
      photos: photos,
    );
  }
}

/// Admin read model of a driver application or a fleet owner.
class Applicant {
  const Applicant({
    required this.id,
    required this.kind,
    required this.status,
    required this.name,
    required this.operatorType,
    required this.documents,
    required this.missing,
    this.reason = '',
    this.contactName = '',
    this.email = '',
    this.phone = '',
    this.city = '',
    this.street = '',
    this.postalCode = '',
    this.photoUrl = '',
    this.createdAt,
    this.phoneVerified = false,
    this.vehicle = const VehicleInfo(),
    this.fleetName = '',
    this.orgNumber = '',
    this.approvedCategories = const [],
    this.vehicleReview = const ReviewInfo(),
  });

  final String id;
  final ApplicantKind kind;
  final String status;
  final String reason;

  /// Driver's full name, or the company name for a fleet owner.
  final String name;

  /// Owner's name (fleet owners only).
  final String contactName;
  final String operatorType;
  final String email;
  final String phone;
  final String city;
  final String street;
  final String postalCode;
  final String photoUrl;
  final DateTime? createdAt;
  final bool phoneVerified;
  final VehicleInfo vehicle;
  final String fleetName;
  final String orgNumber;
  final List<String> approvedCategories;

  /// Admin decision on the driver's own car (independent drivers only).
  final ReviewInfo vehicleReview;

  /// Every uploaded document, in catalog order.
  final List<ApplicantDocument> documents;

  /// Required documents that have not been uploaded yet.
  final List<String> missing;

  bool get isDriver => kind == ApplicantKind.driver;
  bool get inReview => AppStatus.inReview(status);
  bool get isActive => status == AppStatus.active;
  bool get isBlocked => status == AppStatus.suspended;

  int get approvedCount {
    final now = DateTime.now();
    return documents.where((d) => d.isValid(now)).length;
  }

  int get rejectedCount =>
      documents.where((d) => d.state == DocState.rejected).length;
  int get pendingCount =>
      documents.where((d) => d.state == DocState.pending).length;
  int get requiredCount => documents.length + missing.length;

  /// Nothing missing and nothing rejected: approval is possible.
  bool get canApprove =>
      missing.isEmpty &&
      rejectedCount == 0 &&
      expiredCount == 0 &&
      !(vehicleNeedsReview && vehicleReview.isRejected);

  int get expiredCount {
    final now = DateTime.now();
    return documents.where((d) => d.isExpired(now)).length;
  }

  int get expiringSoonCount {
    final now = DateTime.now();
    return documents.where((d) => d.expiresSoon(now)).length;
  }

  bool get hasExpiryIssue => expiredCount > 0 || expiringSoonCount > 0;

  /// An independent driver's own car that nobody approved yet.
  bool get vehicleNeedsReview =>
      isDriver &&
      operatorType != 'fleet_driver' &&
      !vehicle.isEmpty &&
      !vehicleReview.isApproved;

  String get searchText => [
    id,
    name,
    contactName,
    email,
    phone,
    vehicle.plate,
    vehicle.title,
    fleetName,
    orgNumber,
  ].join(' ').toLowerCase();

  static DateTime? _dt(dynamic v) => v is Timestamp ? v.toDate() : null;

  static List<String> _missing(
    List<ApplicantDocument> docs,
    List<String> required,
  ) {
    final have = docs.where((d) => d.hasFile).map((d) => d.key).toSet();
    return required.where((k) => !have.contains(k)).toList();
  }

  /// `driver_applications/{uid}`
  factory Applicant.fromDriverDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    Map<String, dynamic> sub(String k) => m[k] is Map
        ? Map<String, dynamic>.from(m[k] as Map)
        : <String, dynamic>{};
    final personal = sub('personal');
    final address = sub('address');
    final operator = sub('operator');
    final type = operator['type'] as String? ?? 'independent';
    final docs = parseDocuments(m);
    final first = personal['firstName'] as String? ?? '';
    final last = personal['lastName'] as String? ?? '';
    return Applicant(
      id: doc.id,
      kind: ApplicantKind.driver,
      status: m['status'] as String? ?? AppStatus.pendingReview,
      reason: m['statusReason'] as String? ?? '',
      name: '$first $last'.trim().isEmpty
          ? 'Unnamed driver'
          : '$first $last'.trim(),
      operatorType: type,
      email: personal['email'] as String? ?? '',
      phone: personal['phone'] as String? ?? '',
      city: address['city'] as String? ?? '',
      street: address['street'] as String? ?? '',
      postalCode: address['postalCode'] as String? ?? '',
      photoUrl: (sub('profilePhoto')['url'] as String?) ?? '',
      createdAt: _dt(m['createdAt']),
      phoneVerified: m['phoneVerified'] == true,
      vehicle: VehicleInfo.fromMap(m['vehicle']),
      fleetName: (sub('fleet')['companyName'] as String?) ?? '',
      orgNumber: (sub('fleet')['organisationNumber'] as String?) ?? '',
      approvedCategories:
          (m['approvedCategories'] as List?)?.whereType<String>().toList(
            growable: false,
          ) ??
          const [],
      vehicleReview: ReviewInfo.fromMap(m['vehicleReview']),
      documents: docs,
      missing: _missing(
        docs,
        DocCatalog.requiredFor(ApplicantKind.driver, type),
      ),
    );
  }

  /// `fleets/{ownerUid}`
  factory Applicant.fromFleetDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    Map<String, dynamic> sub(String k) => m[k] is Map
        ? Map<String, dynamic>.from(m[k] as Map)
        : <String, dynamic>{};
    final owner = sub('owner');
    final address = sub('address');
    final docs = parseDocuments(m);
    final first = owner['firstName'] as String? ?? '';
    final last = owner['lastName'] as String? ?? '';
    final company = m['name'] as String? ?? '';
    return Applicant(
      id: doc.id,
      kind: ApplicantKind.fleet,
      status: m['status'] as String? ?? AppStatus.pendingReview,
      reason: m['reason'] as String? ?? '',
      name: company.isEmpty ? 'Unnamed fleet' : company,
      contactName: '$first $last'.trim(),
      operatorType: 'fleet_owner',
      email: owner['email'] as String? ?? '',
      phone: owner['phone'] as String? ?? '',
      city: address['city'] as String? ?? '',
      street: address['street'] as String? ?? '',
      postalCode: address['postalCode'] as String? ?? '',
      createdAt: _dt(m['createdAt']),
      phoneVerified: m['phoneVerified'] == true,
      orgNumber: m['organisationNumber'] as String? ?? '',
      documents: docs,
      missing: _missing(
        docs,
        DocCatalog.requiredFor(ApplicantKind.fleet, 'fleet_owner'),
      ),
    );
  }
}

/// Adds the lower classes (xl serves comfort serves economy), keeping only
/// known values in a stable order. Same rule as the driver app.
List<String> expandCategories(Iterable<String> categories) {
  final set = categories.where(kRideCategories.contains).toSet();
  if (set.contains('xl')) set.add('comfort');
  if (set.contains('comfort')) set.add('economy');
  set.add('economy');
  return kRideCategories.where(set.contains).toList();
}

/// Categories worked out from the vehicle (seats >= 6 -> xl, year >= 2020 ->
/// comfort, electric fuel -> electric). Used unless an admin overrides it.
List<String> autoCategories(VehicleInfo v) => expandCategories([
  if (v.seats >= 6) 'xl',
  if (v.year >= 2020) 'comfort',
  if (v.fuelType.toLowerCase() == 'electric') 'electric',
]);

DateTime? _tsToDate(dynamic v) => v is Timestamp ? v.toDate() : null;

/// Uploaded documents of a driver, fleet owner or fleet vehicle, in catalog
/// order, each with its review state (`documentReviews.<key>`).
List<ApplicantDocument> parseDocuments(Map<String, dynamic> m) {
  final raw = m['documents'];
  final reviews = m['documentReviews'];
  final out = <ApplicantDocument>[];
  if (raw is! Map) return out;
  final keys = raw.keys.map((k) => '$k').toList()
    ..sort((a, b) {
      final ia = DocCatalog.order.indexOf(a);
      final ib = DocCatalog.order.indexOf(b);
      return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
    });
  for (final key in keys) {
    final d = raw[key];
    if (d is! Map) continue;
    final uploadedAt = _tsToDate(d['uploadedAt']);
    final review = reviews is Map && reviews[key] is Map
        ? Map<String, dynamic>.from(reviews[key] as Map)
        : null;
    var state = DocState.pending;
    var resubmitted = false;
    DateTime? reviewedAt;
    if (review != null) {
      reviewedAt = _tsToDate(review['reviewedAt']);
      final stale =
          uploadedAt != null &&
          reviewedAt != null &&
          uploadedAt.isAfter(reviewedAt);
      if (stale) {
        resubmitted = true;
      } else {
        state = switch (review['status']) {
          'approved' => DocState.approved,
          'rejected' => DocState.rejected,
          _ => DocState.pending,
        };
      }
    }
    out.add(
      ApplicantDocument(
        key: key,
        url: d['url'] as String? ?? '',
        uploadedAt: uploadedAt,
        state: state,
        resubmitted: resubmitted,
        reason: review?['reason'] as String? ?? '',
        reviewedAt: reviewedAt,
        reviewedBy: review?['reviewedByName'] as String? ?? '',
        expiresAt: _tsToDate(review?['expiresAt']),
      ),
    );
  }
  return out;
}
