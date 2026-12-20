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

  group('acilista liste indirme (launchFetchNeeded)', () {
    test('kayitli liste yoksa indirilir (ilk acilis)', () {
      expect(launchFetchNeeded(hasCache: false), isTrue);
    });

    test('kayitli liste varsa acilista hic indirilmez', () {
      expect(launchFetchNeeded(hasCache: true), isFalse);
    });

    test('varsayilan liste araligi kapali', () {
      expect(kDefaultListRefreshHours, 0);
    });
  });

  group('diskteki EPG acilista kullanilabilir mi (epgCacheUsable)', () {
    Duration h(num x) => Duration(minutes: (x * 60).round());
    bool usable(num ageHours, int configured) => epgCacheUsable(
          cachedAt: t0.subtract(h(ageHours)),
          now: t0,
          configuredHours: configured,
        );

    test('kayit yoksa kullanilamaz', () {
      expect(epgCacheUsable(cachedAt: null, now: t0, configuredHours: 6), isFalse);
    });

    test('aralik icindeyse kullanilir, dolunca indirilir', () {
      expect(usable(5.9, 6), isTrue);
      expect(usable(6, 6), isFalse);
      expect(usable(2.9, 3), isTrue);
      expect(usable(3, 3), isFalse);
    });

    test('aralik ne olursa olsun 30 saatten eski rehber kullanilmaz', () {
      expect(usable(29, 0), isTrue);
      expect(usable(30, 0), isFalse);
      expect(usable(29, 24), isFalse);
      expect(usable(23.9, 24), isTrue);
    });

    test('kapaliyken (0) 30 saate kadar kullanilir', () {
      expect(usable(0.1, 0), isTrue);
      expect(usable(12, 0), isTrue);
    });

    test('saat geriye alinmissa (kayit gelecekte) kullanilmaz', () {
      expect(
        epgCacheUsable(
            cachedAt: t0.add(h(1)), now: t0, configuredHours: 6),
        isFalse,
      );
    });
  });

  group('son guncelleme yazisi', () {
    final now = DateTime(2026, 12, 20, 23, 7);

    test('bugun', () {
      expect(updateWhen(DateTime(2026, 12, 20, 9, 5), now), 'bugün 09:05');
    });

    test('baska gun: gun.ay saat', () {
      expect(updateWhen(DateTime(2026, 12, 18, 19, 57), now), '18.12 19:57');
    });

    test('ipucu: zaman yoksa yalniz yenile, varsa zamanla', () {
      expect(refreshTooltip(null, now), 'Listeyi yenile');
      expect(
        refreshTooltip(DateTime(2026, 12, 20, 19, 57), now),
        'Listeyi yenile (son güncelleme: bugün 19:57)',
      );
    });
  });
}
