/// Build-time and business settings of the admin panel.
abstract final class AppConfig {
  static const appName = 'WYL Admin';

  /// The Firestore database the passenger and driver apps use (not the
  /// "(default)" one). Override with --dart-define=FIRESTORE_DB=...
  static const firestoreDatabaseId = String.fromEnvironment(
    'FIRESTORE_DB',
    defaultValue: 'framriding',
  );

  static const currency = 'kr';

  /// The service runs in Norway. When true, every date in the panel is shown
  /// in Norwegian time (CET/CEST) and "today" means the Oslo business day,
  /// exactly like the driver apps' daily statistics.
  static const useOsloTime = true;

  /// A driver whose last location update is older than this is not "online"
  /// any more (same 2 minute rule the passenger app uses for ETAs).
  static const driverFreshness = Duration(minutes: 2);

  /// Default map position (Oslo).
  static const mapCenterLat = 59.9139;
  static const mapCenterLng = 10.7522;

  /// Free OpenStreetMap based tiles: no API key and no billing account.
  static const lightTiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const darkTiles =
      'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';
  static const tileUserAgent = 'com.wyl.admin';

  /// Pricing document read by the passenger app (`config/pricing`).
  static const pricingCollection = 'config';
  static const pricingDoc = 'pricing';
}
