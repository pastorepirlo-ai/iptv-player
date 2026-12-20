import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/diagnostics.dart';
import 'package:iptv_player/services/app_settings.dart';
import 'package:iptv_player/services/session_trace.dart';

SessionTrace _t({String where = 'live · live oynuyor · 3840×2160 · çözücü NVDEC Copy'}) =>
    SessionTrace(
      started: DateTime(2026, 12, 21, 1, 0),
      last: DateTime(2026, 12, 21, 2, 7),
      rssMb: 1850,
      peakMb: 2400,
      imageMb: 90,
      images: 640,
      channels: 9700,
      where: where,
    );

void main() {
  group('oturum izi', () {
    test('yazip okuyunca ayni degerler gelir', () {
      final r = decodeTrace(encodeTrace(_t()))!;
      expect(r.rssMb, 1850);
      expect(r.peakMb, 2400);
      expect(r.imageMb, 90);
      expect(r.images, 640);
      expect(r.channels, 9700);
      expect(r.where, contains('3840×2160'));
      expect(r.last.isAfter(r.started), isTrue);
    });

    test('bozuk, bos, buyuk ya da yanlis tipte kayit null verir', () {
      expect(decodeTrace(null), isNull);
      expect(decodeTrace(''), isNull);
      expect(decodeTrace('{bozuk'), isNull);
      expect(decodeTrace('[1,2]'), isNull);
      expect(decodeTrace('{"s":"a","l":1,"r":1}'), isNull);
      expect(decodeTrace('{"s":10,"l":5,"r":1}'), isNull, reason: 'son < baslangic');
      expect(decodeTrace('{"s":1,"l":2,"r":-4}'), isNull);
      expect(decodeTrace('x' * (kTraceMaxChars + 1)), isNull);
    });

    test('eksik alanlar varsayilanla doldurulur', () {
      final r = decodeTrace('{"s":1000,"l":2000,"r":300}')!;
      expect(r.peakMb, 300);
      expect(r.imageMb, 0);
      expect(r.where, '');
    });

    test('uzun ekran metni kisaltilir', () {
      final r = decodeTrace(encodeTrace(_t(where: 'a' * 500)))!;
      expect(r.where.length, 200);
    });

    test('describeTrace bellek ve sureyi yazar, adres icermez', () {
      final s = describeTrace(_t(), DateTime(2026, 12, 21, 3, 0));
      expect(s, contains('1850 MB'));
      expect(s, contains('en yüksek 2400 MB'));
      expect(s, contains('1 sa 7 dk'));
      expect(s, contains('9700 kanal'));
      expect(s, contains('bugün 02:07'));
      expect(s.contains('http'), isFalse);
    });

    test('tanilama raporunda onceki oturum satiri', () {
      final r = buildDiagnosticReport(
        version: '0.3.21',
        build: 28,
        platform: 'Windows',
        osVersion: 'Windows 11',
        sourceTypes: const ['xtream'],
        settings: const AppSettings(),
        errors: const [],
        previousSession: describeTrace(_t(), DateTime(2026, 12, 21, 3, 0)),
      );
      expect(r, contains('Önceki oturum: Son kayıt'));
    });
  });
}
