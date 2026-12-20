import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/epg_cache.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 10);

  group('EPG diskte saklama (encodeEpgCache / decodeEpgCache)', () {
    test('gidis-donus: zaman, baslik ve aciklama korunur', () {
      final data = {
        'trt1': [
          Programme(
            start: t0,
            stop: t0.add(const Duration(hours: 1)),
            title: 'Haber',
            desc: 'Gunun haberleri',
          ),
          Programme(
            start: t0.add(const Duration(hours: 1)),
            stop: t0.add(const Duration(hours: 2)),
            title: 'Dizi',
          ),
        ],
        'atv': [
          Programme(
              start: t0, stop: t0.add(const Duration(minutes: 30)), title: 'Film'),
        ],
      };
      final back = decodeEpgCache(encodeEpgCache(data))!;
      expect(back.keys.toSet(), {'trt1', 'atv'});
      expect(back['trt1']!.length, 2);
      expect(back['trt1']![0].start, t0);
      expect(back['trt1']![0].stop, t0.add(const Duration(hours: 1)));
      expect(back['trt1']![0].title, 'Haber');
      expect(back['trt1']![0].desc, 'Gunun haberleri');
      expect(back['trt1']![1].desc, isNull);
      expect(back['atv']![0].title, 'Film');
      expect(back['atv']![0].start.isUtc, isTrue);
    });

    test('bos rehber gidis-donusu bos harita verir', () {
      expect(decodeEpgCache(encodeEpgCache({})), isEmpty);
    });

    test('bozuk ya da yabanci surumlu metinde null doner', () {
      expect(decodeEpgCache(''), isNull);
      expect(decodeEpgCache('{bozuk'), isNull);
      expect(decodeEpgCache('[]'), isNull);
      expect(decodeEpgCache('{"v":2,"p":{}}'), isNull);
      expect(decodeEpgCache('{"v":1}'), isNull);
    });

    test('bozuk satirlar atlanir, saglam satirlar kalir', () {
      final back = decodeEpgCache(
        '{"v":1,"p":{"a":[[1,2,"ok"],["x",2,"bozuk"],[1,2],[3,4,5],[5,6,"son"]],'
        '"b":"liste degil","c":[]}}',
      )!;
      expect(back.keys.toList(), ['a']);
      expect(back['a']!.map((p) => p.title).toList(), ['ok', 'son']);
    });

    test('dosyada adres, kullanici adi ya da sifre alani yoktur', () {
      final text = encodeEpgCache({
        'x': [Programme(start: t0, stop: t0.add(const Duration(hours: 1)), title: 'T')],
      });
      expect(text.toLowerCase(), isNot(contains('http')));
      expect(text.toLowerCase(), isNot(contains('password')));
      expect(text.toLowerCase(), isNot(contains('username')));
    });
  });
}
