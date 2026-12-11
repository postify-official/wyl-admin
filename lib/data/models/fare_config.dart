/// The ride categories (same ladder as the passenger app).
const kRideCategories = ['economy', 'comfort', 'xl', 'electric'];

String categoryLabel(String c) => switch (c) {
  'economy' => 'Economy',
  'comfort' => 'Comfort',
  'xl' => 'XL',
  'electric' => 'Electric',
  _ => c,
};

/// Price list of one category. All amounts are NOK including VAT.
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

  factory Tariff.fromMap(dynamic m, Tariff fallback) {
    if (m is! Map) return fallback;
    double n(String k, double d) => m[k] is num ? (m[k] as num).toDouble() : d;
    return Tariff(
      base: n('base', fallback.base),
      perKm: n('perKm', fallback.perKm),
      perMin: n('perMin', fallback.perMin),
      minFare: n('minFare', fallback.minFare),
      bookingFee: n('bookingFee', fallback.bookingFee),
    );
  }

  Map<String, dynamic> toMap() => {
    'base': base,
    'perKm': perKm,
    'perMin': perMin,
    'minFare': minFare,
    'bookingFee': bookingFee,
  };
}

/// Admin view of `config/pricing`. Field names and defaults are identical to
/// the passenger app's FareConfig, so a value saved here is read there.
class FareConfig {
  const FareConfig({
    required this.tariffs,
    this.nightMultiplier = 1.15,
    this.weekendNightMultiplier = 1.20,
    this.peakMultiplier = 1.10,
    this.surge = 1.0,
    this.surgeCap = 2.0,
    this.airportFee = 45,
    this.commission = 0.20,
    this.freeCancelSeconds = 120,
    this.cancelFeeEnRoute = 30,
    this.cancelFeeArrived = 49,
    this.trafficFactorPeak = 1.15,
  });

  final Map<String, Tariff> tariffs;
  final double nightMultiplier;
  final double weekendNightMultiplier;
  final double peakMultiplier;
  final double surge;
  final double surgeCap;
  final double airportFee;

  /// Platform share of each fare as a fraction (0.20 = 20%).
  final double commission;
  final int freeCancelSeconds;
  final double cancelFeeEnRoute;
  final double cancelFeeArrived;
  final double trafficFactorPeak;

  /// The app limits commission to 0..50% and surge to 1..3.
  static const maxCommission = 0.5;
  static const maxSurgeCap = 3.0;

  static const defaults = FareConfig(
    tariffs: {
      'economy': Tariff(
        base: 25,
        perKm: 10.5,
        perMin: 3.2,
        minFare: 59,
        bookingFee: 9,
      ),
      'comfort': Tariff(
        base: 35,
        perKm: 13.5,
        perMin: 4.0,
        minFare: 89,
        bookingFee: 9,
      ),
      'xl': Tariff(
        base: 45,
        perKm: 15.5,
        perMin: 4.6,
        minFare: 119,
        bookingFee: 12,
      ),
      'electric': Tariff(
        base: 28,
        perKm: 11.3,
        perMin: 3.4,
        minFare: 65,
        bookingFee: 9,
      ),
    },
  );

  factory FareConfig.fromMap(Map<String, dynamic>? m) {
    if (m == null) return defaults;
    double n(String k, double d) => m[k] is num ? (m[k] as num).toDouble() : d;
    final t = m['tariffs'];
    final tariffs = <String, Tariff>{
      for (final c in kRideCategories)
        c: Tariff.fromMap(t is Map ? t[c] : null, defaults.tariffs[c]!),
    };
    return FareConfig(
      tariffs: tariffs,
      nightMultiplier: n('nightMultiplier', defaults.nightMultiplier),
      weekendNightMultiplier: n(
        'weekendNightMultiplier',
        defaults.weekendNightMultiplier,
      ),
      peakMultiplier: n('peakMultiplier', defaults.peakMultiplier),
      surge: n('surge', 1.0),
      surgeCap: n('surgeCap', defaults.surgeCap),
      airportFee: n('airportFee', defaults.airportFee),
      commission: n('commission', defaults.commission),
      freeCancelSeconds: n(
        'freeCancelSeconds',
        defaults.freeCancelSeconds.toDouble(),
      ).round(),
      cancelFeeEnRoute: n('cancelFeeEnRoute', defaults.cancelFeeEnRoute),
      cancelFeeArrived: n('cancelFeeArrived', defaults.cancelFeeArrived),
      trafficFactorPeak: n('trafficFactorPeak', defaults.trafficFactorPeak),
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

  /// Same formula as the passenger app for a plain (no time-of-day, no
  /// airport) trip, used by the preview on the fare screen.
  ({int fare, int driverEarning, int commission}) preview({
    required String category,
    required double km,
    required int minutes,
  }) {
    final t = tariffs[category] ?? defaults.tariffs[category]!;
    final cap = surgeCap.clamp(1.0, maxSurgeCap).toDouble();
    final s = surge.clamp(1.0, cap).toDouble();
    final raw = (t.base + t.perKm * km + t.perMin * minutes) * s + t.bookingFee;
    final fare = (raw < t.minFare ? t.minFare : raw).round();
    final earning = (fare * (1 - commission)).round();
    return (fare: fare, driverEarning: earning, commission: fare - earning);
  }
}
