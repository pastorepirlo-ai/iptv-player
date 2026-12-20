import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/app_settings.dart';
import 'package:iptv_player/services/diagnostics.dart';

void main() {
  group('scrubUrls', () {
    test('adresleri gizler', () {
      expect(
        scrubUrls('Açılamadı: http://sunucu.example:8080/live/kullanici/parola/1.ts bitti'),
        'Açılamadı: [adres] bitti',
      );
      expect(scrubUrls('rtmp://a.b/c ve https://x.y/z?u=1'), '[adres] ve [adres]');
    });

    test('acik kullanici ve sifre degerlerini gizler', () {
      final s = scrubUrls('hata username=ali&password=gizli123 tamam');
      expect(s.contains('ali'), isFalse);
      expect(s.contains('gizli123'), isFalse);
      expect(s.contains('username=***'), isTrue);
    });

    test('duz metne dokunmaz', () {
      expect(scrubUrls('Yayın açılamadı'), 'Yayın açılamadı');
    });
  });

  group('buildDiagnosticReport', () {
    final now = DateTime(2026, 12, 20, 9, 5, 7);

    String build(List<PlayerErrorEntry> errors, {String os = 'Android 14'}) =>
        buildDiagnosticReport(
          version: '0.2.2',
          build: 4,
          platform: 'Android',
          osVersion: os,
          sourceTypes: const ['xtream', 'm3uUrl'],
          settings: const AppSettings(defaultSourceId: 'gizli-id'),
          errors: errors,
        );

    test('surum, platform ve ayarlar yazilir', () {
      final r = build(const []);
      expect(r, contains('Sürüm: 0.2.2 (derleme 4)'));
      expect(r, contains('Platform: Android'));
      expect(r, contains('Liste sayısı: 2 (xtream, m3uUrl)'));
      expect(r, contains('açılış listesi=var'));
      expect(r, contains('yok'));
    });

    test('atlanan guvensiz adres sayisi rapora yazilir, 0 ise yazilmaz', () {
      final with3 = buildDiagnosticReport(
        version: '0.3.11',
        build: 18,
        platform: 'Windows',
        osVersion: 'Windows 11',
        sourceTypes: const ['m3uUrl'],
        settings: const AppSettings(),
        errors: const [],
        skippedUnsafe: 3,
      );
      expect(with3, contains('Güvenlik: 3 yayın satırı'));
      expect(build(const []).contains('Güvenlik:'), isFalse);
    });

    test('liste kimligi raporda gorunmez', () {
      expect(build(const []).contains('gizli-id'), isFalse);
    });

    test('hata kaydindaki adres ve sifre son guvence olarak temizlenir', () {
      final r = build([
        PlayerErrorEntry(
          now,
          'TRT 1 http://sunucu.example/live/ali/parola/9.ts',
          'Failed to open http://sunucu.example:8080/live/ali/parola/9.ts password=parola',
        ),
      ]);
      expect(r.contains('sunucu.example'), isFalse);
      expect(r.contains('parola'), isFalse);
      expect(r, contains('2026-12-20 09:05:07'));
      expect(r, contains('[adres]'));
    });

    test('en yeni hata ustte, en fazla maxErrors adet', () {
      final errs = [
        for (var i = 0; i < 25; i++)
          PlayerErrorEntry(now.add(Duration(seconds: i)), 'K$i', 'hata $i'),
      ];
      final r = build(errs);
      expect(r, contains('Son oynatma hataları (20):'));
      expect(r.indexOf('K24'), lessThan(r.indexOf('K23')));
      expect(r.contains('K4:'), isFalse);
      expect(r, contains('K5:'));
    });

    test('uzun mesaj kisaltilir', () {
      final r = build([PlayerErrorEntry(now, 'K', 'x' * 500)]);
      expect(r.contains('x' * 300), isFalse);
    });
  });
}
