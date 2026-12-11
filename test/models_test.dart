import 'package:flutter_test/flutter_test.dart';
import 'package:wyl_admin/core/utils/format.dart';
import 'package:wyl_admin/core/utils/polyline.dart';
import 'package:wyl_admin/core/utils/time.dart';
import 'package:wyl_admin/data/models/applicant.dart';
import 'package:wyl_admin/data/models/fare_config.dart';

void main() {
  group('FareConfig.preview', () {
    test('adds booking fee and splits commission', () {
      // economy: 25 + 10.5*10 + 3.2*20 = 194, + 9 booking = 203
      final p = FareConfig.defaults.preview(
        category: 'economy',
        km: 10,
        minutes: 20,
      );
      expect(p.fare, 203);
      expect(p.driverEarning, 162);
      expect(p.commission, 41);
    });

    test('never goes below the minimum fare', () {
      final p = FareConfig.defaults.preview(
        category: 'economy',
        km: 0.2,
        minutes: 1,
      );
      expect(p.fare, 59);
    });

    test('round-trips through toMap/fromMap', () {
      final again = FareConfig.fromMap(FareConfig.defaults.toMap());
      expect(again.commission, FareConfig.defaults.commission);
      expect(again.tariffs['xl']!.perKm, 15.5);
    });
  });

  group('Oslo time', () {
    test('winter is UTC+1, summer is UTC+2', () {
      expect(osloTime(DateTime.utc(2026, 1, 15, 12)).hour, 13);
      expect(osloTime(DateTime.utc(2026, 7, 1, 12)).hour, 14);
    });

    test('business day starts at Oslo midnight', () {
      expect(
        startOfBusinessDay(DateTime.utc(2026, 1, 15)),
        DateTime.utc(2026, 1, 14, 23),
      );
      expect(
        startOfBusinessDay(DateTime.utc(2026, 7, 1)),
        DateTime.utc(2026, 6, 30, 22),
      );
    });
  });

  group('helpers', () {
    test('decodePolyline (Google reference sample)', () {
      final pts = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
      expect(pts.length, 3);
      expect(pts.first.latitude, closeTo(38.5, 1e-5));
      expect(pts.first.longitude, closeTo(-120.2, 1e-5));
      expect(pts.last.latitude, closeTo(43.252, 1e-5));
    });

    test('humanize and initials', () {
      expect(Fmt.humanize('inProgress'), 'In progress');
      expect(Fmt.humanize('pending_review'), 'Pending review');
      expect(Fmt.initials('Anna Berg'), 'AB');
    });

    test('categories include the lower classes', () {
      expect(expandCategories(['xl']), ['economy', 'comfort', 'xl']);
      expect(expandCategories([]), ['economy']);
    });
  });

  group('document expiry', () {
    final now = DateTime(2026, 12, 8);
    ApplicantDocument doc(DateTime? expires, DocState state) =>
        ApplicantDocument(
          key: 'taxiDriverPermit',
          url: 'x',
          state: state,
          expiresAt: expires,
        );

    test('expired, expiring soon and valid', () {
      expect(
        doc(DateTime(2026, 12, 1), DocState.approved).isExpired(now),
        isTrue,
      );
      expect(
        doc(DateTime(2026, 12, 20), DocState.approved).expiresSoon(now),
        isTrue,
      );
      expect(doc(DateTime(2027, 6, 1), DocState.approved).isValid(now), isTrue);
    });

    test('only approved documents can expire', () {
      expect(
        doc(DateTime(2026, 12, 1), DocState.pending).isExpired(now),
        isFalse,
      );
      expect(doc(null, DocState.approved).isValid(now), isTrue);
    });

    test('expirable documents', () {
      expect(DocCatalog.expirable('vehicleInsurance'), isTrue);
      expect(DocCatalog.expirable('drivingLicenceBack'), isFalse);
    });
  });
}
