import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/refresh_policy.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 10);

  group('refreshDue', () {
    test('kapaliyken (0 saat) hicbir zaman zamani gelmez', () {
      expect(refreshDue(last: null, now: t0, hours: 0), isFalse);
      expect(refreshDue(last: t0.subtract(const Duration(days: 9)), now: t0, hours: 0), isFalse);
    });

    test('hic denenmediyse zamani gelmistir', () {
      expect(refreshDue(last: null, now: t0, hours: 6), isTrue);
    });

    test('aralik dolmadan gelmez, dolunca gelir', () {
      final last = t0.subtract(const Duration(hours: 5, minutes: 59));
      expect(refreshDue(last: last, now: t0, hours: 6), isFalse);
      expect(
        refreshDue(last: last, now: t0.add(const Duration(minutes: 1)), hours: 6),
        isTrue,
      );
    });

    test('basarisiz denemeden 30 dakika sonra yeniden denenir', () {
      final last = t0.subtract(const Duration(minutes: 29));
      expect(refreshDue(last: last, now: t0, hours: 12, lastFailed: true), isFalse);
      expect(
        refreshDue(
          last: t0.subtract(const Duration(minutes: 30)),
          now: t0,
          hours: 12,
          lastFailed: true,
        ),
        isTrue,
      );
    });

    test('saat geriye alinmissa zamani gelmis sayilir', () {
      expect(
        refreshDue(last: t0.add(const Duration(hours: 3)), now: t0, hours: 6),
        isTrue,
      );
    });
  });

  group('secenekler', () {
    test('gecerli deger korunur, gecersiz varsayilana doner', () {
      expect(validRefreshHours(12, 6), 12);
      expect(validRefreshHours(0, 6), 0);
      expect(validRefreshHours(5, 6), 6);
      expect(validRefreshHours('6', 12), 12);
      expect(validRefreshHours(null, 12), 12);
    });

    test('etiketler', () {
      expect(refreshLabel(0), 'Kapalı');
      expect(refreshLabel(6), '6 saatte bir');
    });

    test('varsayilanlar secenekler arasinda', () {
      expect(kRefreshChoices, contains(kDefaultEpgRefreshHours));
      expect(kRefreshChoices, contains(kDefaultListRefreshHours));
    });
  });

  group('epgNeedsDownload (acilista tek indirme)', () {
    bool need({
      bool force = false,
      DateTime? loadedAt,
      String? loadedSid = 'a',
      String? loadedUrl = 'u',
      String? sid = 'a',
      String? url = 'u',
      DateTime? now,
    }) =>
        epgNeedsDownload(
          force: force,
          loadedAt: loadedAt,
          loadedSourceId: loadedSid,
          loadedUrl: loadedUrl,
          sourceId: sid,
          url: url,
          now: now ?? t0,
        );

    test('hic yuklenmediyse indirilir', () {
      expect(need(), isTrue);
    });

    test('az once yuklendiyse (onbellekten acilis sonrasi) tekrar indirilmez', () {
      expect(need(loadedAt: t0.subtract(const Duration(seconds: 20))), isFalse);
    });

    test('elle yenilemede (force) her zaman indirilir', () {
      expect(need(force: true, loadedAt: t0), isTrue);
    });

    test('liste ya da adres degistiyse indirilir', () {
      final at = t0.subtract(const Duration(seconds: 5));
      expect(need(loadedAt: at, sid: 'b'), isTrue);
      expect(need(loadedAt: at, url: 'v'), isTrue);
    });

    test('10 dakikadan eskiyse indirilir', () {
      expect(need(loadedAt: t0.subtract(const Duration(minutes: 11))), isTrue);
    });
  });
}
