/// Settings shared with the WYL and WYL Driver apps.
///
/// Both apps use ONE Firestore database that is not "(default)".
const kFirestoreDatabaseId = 'framriding';

/// Region of the dispatch Cloud Functions (not called by the admin panel,
/// listed here for reference).
const kFunctionsRegion = 'europe-west1';

/// The business runs in Norway. When true, every date in the panel and the
/// "today" boundary use Oslo time (CET/CEST), whatever the admin's own time
/// zone is. Set to false to use the browser's time zone instead.
const kUseOsloTime = true;

/// Drivers whose last position is older than this are treated as offline
/// (same rule as the passenger app).
const kDriverStaleAfter = Duration(minutes: 2);

/// A new ride request is searched for this long (same as the passenger app).
const kSearchWindow = Duration(minutes: 3);

/// Firestore collections written by the two apps.
abstract final class Col {
  static const rides = 'rides';
  static const driverApplications = 'driver_applications';
  static const passengers = 'passengers';
  static const driverLocations = 'driver_locations';
  static const driverTrips = 'driver_trips';
  static const config = 'config';
  static const admins = 'admins';
  static const fleets = 'fleets';

  /// Written by this panel: who changed what.
  static const adminAudit = 'admin_audit';
}

abstract final class RideCategories {
  static const all = ['economy', 'comfort', 'xl', 'electric'];
}

/// Sign-in rule. true (default): the account must have a document in the
/// `admins` collection (admins/{uid}), the same list the apps use for admin
/// push notifications. false: any Firebase account can open the panel (only
/// for a private test setup; Firestore rules still decide what is allowed).
///
///   flutter run -d chrome --dart-define=REQUIRE_ADMIN_DOC=false
const kRequireAdminDoc = bool.fromEnvironment('REQUIRE_ADMIN_DOC', defaultValue: true);
