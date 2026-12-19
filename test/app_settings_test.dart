import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/app_settings.dart';

void main() {
  group('AppSettings', () {
    test('varsayilanlar', () {
      const s = AppSettings();
      expect(s.autoPlayNext, isTrue);
      expect(s.skipSeconds, 10);
      expect(s.startSection, ContentType.live);
      expect(s.defaultSourceId, isNull);
    });

    test('kaydet ve oku (gidis-donus)', () {
      const s = AppSettings(
        autoPlayNext: false,
        skipSeconds: 30,
        startSection: ContentType.series,
        defaultSourceId: 'abc',
      );
      final r = AppSettings.parse(s.encode());
      expect(r.autoPlayNext, isFalse);
      expect(r.skipSeconds, 30);
      expect(r.startSection, ContentType.series);
      expect(r.defaultSourceId, 'abc');
    });

    test('bos, bozuk ya da yanlis turde metin varsayilana doner', () {
      for (final raw in [null, '', 'bozuk{', '[]', '"x"', '123']) {
        final s = AppSettings.parse(raw);
        expect(s.autoPlayNext, isTrue, reason: '$raw');
        expect(s.skipSeconds, 10, reason: '$raw');
        expect(s.startSection, ContentType.live, reason: '$raw');
        expect(s.defaultSourceId, isNull, reason: '$raw');
      }
    });

    test('gecersiz alanlar yalniz kendi varsayilanina doner', () {
      final s = AppSettings.parse(
        '{"autoPlayNext":"evet","skipSeconds":7,"startSection":"radyo",'
        '"defaultSourceId":""}',
      );
      expect(s.autoPlayNext, isTrue);
      expect(s.skipSeconds, 10);
      expect(s.startSection, ContentType.live);
      expect(s.defaultSourceId, isNull);

      final t = AppSettings.parse('{"skipSeconds":60,"startSection":"movie"}');
      expect(t.skipSeconds, 60);
      expect(t.startSection, ContentType.movie);
    });

    test('atlama sureleri listesi', () {
      expect(kSkipChoices, [5, 10, 15, 30, 60]);
    });

    test('copyWith: alan degisir, acilis listesi temizlenir', () {
      const s = AppSettings(defaultSourceId: 'x');
      expect(s.copyWith(skipSeconds: 5).defaultSourceId, 'x');
      expect(s.copyWith(skipSeconds: 5).skipSeconds, 5);
      expect(s.copyWith(clearDefaultSource: true).defaultSourceId, isNull);
      expect(s.copyWith(defaultSourceId: 'y').defaultSourceId, 'y');
    });

    test('kaydedilen metinde gizli bilgi alani yok', () {
      final raw = const AppSettings(defaultSourceId: 'id1').encode();
      expect(raw.contains('http'), isFalse);
      expect(raw.contains('password'), isFalse);
    });
  });
}
