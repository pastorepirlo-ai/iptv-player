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

    test('Windows: istenen ve gercek cozucu rapora yazilir', () {
      final r = buildDiagnosticReport(
        version: '0.3.14',
        build: 21,
        platform: 'Windows',
        osVersion: 'Windows 11',
        sourceTypes: const [],
        settings: const AppSettings(),
        errors: const [],
        includeDecoder: true,
        hwdecRequested: 'nvdec-copy',
        hwdecActive: 'd3d11va-copy',
      );
      expect(r, contains('Çözücü (mpv): istenen=nvdec-copy, gerçek=d3d11va-copy'));
    });

    test('cozucu satiri: yayin yok, yazilim ve okunamayan deger', () {
      String line({String? req, String? act}) => buildDiagnosticReport(
            version: '0.3.14',
            build: 21,
            platform: 'Windows',
            osVersion: 'x',
            sourceTypes: const [],
            settings: const AppSettings(),
            errors: const [],
            includeDecoder: true,
            hwdecRequested: req,
            hwdecActive: act,
          ).split('\n').firstWhere((l) => l.startsWith('Çözücü (mpv)'));
      expect(line(req: 'auto-safe', act: ''), 'Çözücü (mpv): istenen=auto-safe, gerçek=yok (yayın açık değil)');
      expect(line(req: 'no', act: 'no'), 'Çözücü (mpv): istenen=no, gerçek=yazılım');
      expect(line(), 'Çözücü (mpv): istenen=okunamadı, gerçek=yok (yayın açık değil)');
    });

    test('Android raporu degismez: cozucu satiri yok', () {
      expect(build(const []).contains('Çözücü (mpv)'), isFalse);
    });

    test('cozucu satirindaki adres benzeri metin temizlenir', () {
      final r = buildDiagnosticReport(
        version: '0.3.14',
        build: 21,
        platform: 'Windows',
        osVersion: 'x',
        sourceTypes: const [],
        settings: const AppSettings(),
        errors: const [],
        includeDecoder: true,
        hwdecRequested: 'http://sunucu.example/live/kullanici/sifre',
        hwdecActive: 'd3d11va-copy',
      );
      expect(r.contains('sifre'), isFalse);
      expect(r.contains('kullanici'), isFalse);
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

  group('buildDiagnosticReport: takilma gecmisi', () {
    String build({String? journal}) => buildDiagnosticReport(
          version: '0.3.17',
          build: 24,
          platform: 'Android',
          osVersion: 'Android 14',
          sourceTypes: const ['xtream'],
          settings: const AppSettings(),
          errors: const [],
          journalSummary: journal,
        );

    test('ozet varsa rapora yazilir', () {
      final r = build(journal: 'ağ kesintisi 2 · Takılmalar ağ tarafında');
      expect(r, contains('Takılma geçmişi (24 sa): ağ kesintisi 2'));
    });

    test('ozet yoksa satir yazilmaz', () {
      expect(build(), isNot(contains('Takılma geçmişi')));
      expect(build(journal: ''), isNot(contains('Takılma geçmişi')));
    });

    test('adres sizdirmaz', () {
      final r = build(journal: 'hata http://sunucu.example/live/u/p/1.ts');
      expect(r, isNot(contains('sunucu.example')));
    });
  });
}
