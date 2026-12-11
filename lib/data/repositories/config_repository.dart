import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/format.dart';
import '../models/admin_user.dart';
import '../models/fare_config.dart';
import 'audit_repository.dart';

/// Reads and writes `config/pricing`, the document the passenger app reads
/// before every fare quote.
class ConfigRepository {
  ConfigRepository(this._db, this._admin);

  final FirebaseFirestore _db;
  final AdminUser Function() _admin;

  DocumentReference<Map<String, dynamic>> get _ref =>
      _db.collection(AppConfig.pricingCollection).doc(AppConfig.pricingDoc);

  Stream<FareConfig> watchFareConfig() =>
      _ref.snapshots().map((s) => FareConfig.fromMap(s.data()));

  Future<void> saveFareConfig(FareConfig before, FareConfig after) async {
    final admin = _admin();
    final batch = _db.batch();
    // merge: true keeps any extra field your backend stores in this document.
    batch.set(_ref, {
      ...after.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': admin.uid,
    }, SetOptions(merge: true));
    final changes = describeChanges(before, after);
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: 'fare.update',
        targetType: 'config',
        targetId: AppConfig.pricingDoc,
        summary: changes.isEmpty
            ? 'Saved fare settings (no changes)'
            : changes.join('; '),
      ),
    );
    await batch.commit();
  }

  /// Human readable list of what changed, for the activity log.
  static List<String> describeChanges(FareConfig a, FareConfig b) {
    final out = <String>[];
    void num2(String label, num x, num y, {String Function(num)? f}) {
      if (x != y) {
        final fmt = f ?? (n) => Fmt.decimal(n, 2);
        out.add('$label ${fmt(x)} → ${fmt(y)}');
      }
    }

    for (final c in kRideCategories) {
      final x = a.tariffs[c]!;
      final y = b.tariffs[c]!;
      final n = categoryLabel(c);
      num2('$n base fare', x.base, y.base);
      num2('$n per km', x.perKm, y.perKm);
      num2('$n per min', x.perMin, y.perMin);
      num2('$n minimum fare', x.minFare, y.minFare);
      num2('$n booking fee', x.bookingFee, y.bookingFee);
    }
    String pct(num v) => Fmt.percent(v.toDouble(), 1);
    num2('Commission', a.commission, b.commission, f: pct);
    num2('Surge', a.surge, b.surge);
    num2('Surge cap', a.surgeCap, b.surgeCap);
    num2('Night multiplier', a.nightMultiplier, b.nightMultiplier);
    num2(
      'Weekend night multiplier',
      a.weekendNightMultiplier,
      b.weekendNightMultiplier,
    );
    num2('Peak multiplier', a.peakMultiplier, b.peakMultiplier);
    num2('Airport fee', a.airportFee, b.airportFee);
    num2(
      'Free cancel seconds',
      a.freeCancelSeconds,
      b.freeCancelSeconds,
      f: (n) => n.round().toString(),
    );
    num2('Cancel fee en route', a.cancelFeeEnRoute, b.cancelFeeEnRoute);
    num2('Cancel fee arrived', a.cancelFeeArrived, b.cancelFeeArrived);
    num2('Traffic factor (peak)', a.trafficFactorPeak, b.trafficFactorPeak);
    return out;
  }
}
