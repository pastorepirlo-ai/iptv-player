import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/play_options.dart';

Programme _p(int startH, int stopH, String title) => Programme(
      start: DateTime.utc(2026, 1, 1, startH),
      stop: DateTime.utc(2026, 1, 1, stopH),
      title: title,
    );

void main() {
  group('tampon profilleri', () {
    test('her profilin ayni anahtarlari vardir', () {
      final keys = bufferProps(BufferProfile.standard).keys.toSet();
      for (final b in BufferProfile.values) {
        expect(bufferProps(b).keys.toSet(), keys, reason: b.name);
      }
    });

    test('degerler artan sirada: buyuk > orta > standart', () {
      int secs(BufferProfile b) =>
          int.parse(bufferProps(b)['demuxer-readahead-secs']!);
      expect(secs(BufferProfile.large), 60);
      expect(secs(BufferProfile.medium), 20);
      expect(secs(BufferProfile.standard), 1);
      expect(secs(BufferProfile.lowLatency), 1);
    });

    test('yalniz dusuk gecikme duraklamayi kapatir', () {
      for (final b in BufferProfile.values) {
        expect(
          bufferProps(b)['cache-pause'],
          b == BufferProfile.lowLatency ? 'no' : 'yes',
          reason: b.name,
        );
      }
    });

    test('okuma suresi cache-secs ile de sinirlanir (onbellek aciksa o gecerlidir)', () {
      double secs(BufferProfile b) => double.parse(bufferProps(b)['cache-secs']!);
      expect(secs(BufferProfile.large), 60);
      expect(secs(BufferProfile.medium), 20);
      expect(secs(BufferProfile.lowLatency), 2);
      expect(secs(BufferProfile.standard), greaterThan(1e6));
    });

    test('her profilin adi ve aciklamasi var', () {
      for (final b in BufferProfile.values) {
        expect(b.label, isNotEmpty);
        expect(b.hint, isNotEmpty);
      }
    });
  });

  group('video cozucu', () {
    test('mpv degerleri', () {
      expect(HwDec.auto.mpvValue, 'auto-safe');
      expect(HwDec.copy.mpvValue, 'auto-copy');
      expect(HwDec.software.mpvValue, 'no');
    });

    test('her secenegin adi ve aciklamasi var', () {
      for (final h in HwDec.values) {
        expect(h.label, isNotEmpty);
        expect(h.hint, isNotEmpty);
      }
    });
  });

  group('takilma bekcisi', () {
    bool st(int idleSec, int limit, {bool adv = true}) => isStalled(
          idle: Duration(seconds: idleSec),
          seconds: limit,
          advancedOnce: adv,
        );

    test('sinira kadar takilmis sayilmaz, sinirda sayilir', () {
      expect(st(11, 12), isFalse);
      expect(st(12, 12), isTrue);
      expect(st(60, 12), isTrue);
    });

    test('kapaliyken (0) hic tetiklenmez', () {
      expect(st(9999, 0), isFalse);
    });

    test('yayin henuz ilerlemediyse acilis icin ek sure taninir', () {
      expect(st(12, 12, adv: false), isFalse);
      expect(st(12 + kStallOpenGrace - 1, 12, adv: false), isFalse);
      expect(st(12 + kStallOpenGrace, 12, adv: false), isTrue);
    });

    test('secenekler: kapali ile baslar, artan sirada', () {
      expect(kStallChoices.first, 0);
      final sorted = [...kStallChoices]..sort();
      expect(kStallChoices, sorted);
      expect(kNetTimeoutChoices, contains(kMpvNetTimeout));
    });
  });

  group('yeniden baglanmada adres degisimi', () {
    bool alt(int attempt, {LiveFormat f = LiveFormat.auto, bool has = true}) =>
        useAltOnReconnect(format: f, hasAlt: has, attempt: attempt);

    test('otomatikte 1. deneme ilk adres, 2. alternatif, 3. ilk adres', () {
      expect(alt(1), isFalse);
      expect(alt(2), isTrue);
      expect(alt(3), isFalse);
      expect(alt(4), isTrue);
    });

    test('TS/HLS secili ya da alternatif adres yoksa asla degismez', () {
      for (final f in [LiveFormat.ts, LiveFormat.hls]) {
        expect(alt(2, f: f), isFalse);
      }
      expect(alt(2, has: false), isFalse);
    });
  });

  test('guvenilirlik satiri', () {
    expect(reliabilityLine(2, 5), 'Takılma: 2 · Yeniden bağlanma: 5');
    expect(kFfReconnectOpts, contains('reconnect=1'));
    expect(kFfReconnectOpts.contains(' '), isFalse);
  });

  group('dil', () {
    test('bilinen anahtar mpv listesine doner, bilinmeyen bos', () {
      expect(mpvLangList('tur'), 'tur,tr');
      expect(mpvLangList('uzb'), contains('uz'));
      expect(mpvLangList(null), '');
      expect(mpvLangList('xx'), '');
    });

    test('secenekler ve kodlar ayni anahtarlara sahip', () {
      for (final k in kLangChoices.keys) {
        expect(mpvLangList(k), isNotEmpty, reason: k);
        expect(validLang(k), k);
      }
    });

    test('validLang gecersiz degerleri reddeder', () {
      expect(validLang('klingon'), isNull);
      expect(validLang(5), isNull);
      expect(validLang(null), isNull);
    });
  });

  group('User-Agent', () {
    test('kirpilir', () {
      expect(cleanUserAgent('  MyPlayer/1.0  '), 'MyPlayer/1.0');
    });

    test('bos, cok uzun ya da kontrol karakterli metin reddedilir', () {
      expect(cleanUserAgent(null), isNull);
      expect(cleanUserAgent('   '), isNull);
      expect(cleanUserAgent('a' * 201), isNull);
      expect(cleanUserAgent('a' * 200), 'a' * 200);
      expect(cleanUserAgent('x\ny'), isNull);
      expect(cleanUserAgent('x\u0000y'), isNull);
    });
  });

  group('oynatma hizi', () {
    test('secenekler 1x icerir ve artan sirada', () {
      expect(kSpeedChoices, contains(1.0));
      final sorted = [...kSpeedChoices]..sort();
      expect(kSpeedChoices, sorted);
    });

    test('metin bicimi', () {
      expect(formatSpeed(1.0), '1x');
      expect(formatSpeed(2.0), '2x');
      expect(formatSpeed(0.75), '0.75x');
      expect(formatSpeed(1.5), '1.5x');
    });
  });

  group('canli yayin adresi', () {
    const ts = 'http://h/live/1.ts';
    const hls = 'http://h/live/1.m3u8';

    test('otomatik ve TS: ilk adres; yedek denemede ikinci', () {
      for (final f in [LiveFormat.auto, LiveFormat.ts]) {
        expect(chooseStreamUrl(url: ts, altUrl: hls, live: true, format: f), ts);
        expect(
          chooseStreamUrl(url: ts, altUrl: hls, live: true, format: f, alt: true),
          hls,
        );
      }
    });

    test('HLS: canlida dogrudan ikinci adres', () {
      expect(
        chooseStreamUrl(url: ts, altUrl: hls, live: true, format: LiveFormat.hls),
        hls,
      );
    });

    test('film ve dizide bicim ayari etkisiz; yedek yoksa ilk adres', () {
      expect(
        chooseStreamUrl(url: ts, altUrl: hls, live: false, format: LiveFormat.hls),
        ts,
      );
      expect(
        chooseStreamUrl(url: ts, live: true, format: LiveFormat.hls, alt: true),
        ts,
      );
    });

    test('yedek adres yalniz otomatik biciminde denenir', () {
      bool t(LiveFormat f, {bool tried = false, bool has = true}) =>
          shouldTryAlt(triedAlt: tried, hasAlt: has, format: f);
      expect(t(LiveFormat.auto), isTrue);
      expect(t(LiveFormat.ts), isFalse);
      expect(t(LiveFormat.hls), isFalse);
      expect(t(LiveFormat.auto, tried: true), isFalse);
      expect(t(LiveFormat.auto, has: false), isFalse);
    });
  });

  group('yeniden baglanma', () {
    bool r({bool on = true, bool live = true, int used = 0, int max = 3}) =>
        shouldReconnect(enabled: on, live: live, used: used, max: max);

    test('sinira kadar dener', () {
      expect(r(used: 0), isTrue);
      expect(r(used: 2), isTrue);
      expect(r(used: 3), isFalse);
      expect(r(used: 10), isFalse);
    });

    test('kapaliyken ve film/dizide denemez', () {
      expect(r(on: false), isFalse);
      expect(r(live: false), isFalse);
    });
  });

  group('EPG kaydirma', () {
    test('0 saat: ayni nesne', () {
      final src = {'a': [_p(10, 11, 'X')]};
      expect(identical(shiftEpg(src, 0), src), isTrue);
    });

    test('ileri ve geri kaydirir, kaynak degismez', () {
      final src = {
        'a': [_p(10, 11, 'X'), _p(11, 12, 'Y')],
        'b': [_p(0, 1, 'Z')],
      };
      final up = shiftEpg(src, 2);
      expect(up['a']![0].start, DateTime.utc(2026, 1, 1, 12));
      expect(up['a']![0].stop, DateTime.utc(2026, 1, 1, 13));
      expect(up['a']![1].title, 'Y');
      expect(up['b']![0].start, DateTime.utc(2026, 1, 1, 2));
      final down = shiftEpg(src, -3);
      expect(down['a']![0].start, DateTime.utc(2026, 1, 1, 7));
      expect(down['b']![0].start, DateTime.utc(2025, 12, 31, 21));
      // kaynak degismedi
      expect(src['a']![0].start, DateTime.utc(2026, 1, 1, 10));
    });

    test('aciklama korunur; bos veri bos kalir', () {
      final src = {
        'a': [
          Programme(
            start: DateTime.utc(2026, 1, 1),
            stop: DateTime.utc(2026, 1, 1, 1),
            title: 'T',
            desc: 'D',
          ),
        ],
      };
      expect(shiftEpg(src, 1)['a']!.single.desc, 'D');
      expect(shiftEpg(const {}, 5), isEmpty);
    });

    test('metin bicimi', () {
      expect(formatShift(2), '+2 sa');
      expect(formatShift(-3), '-3 sa');
      expect(formatShift(0), '0 sa');
    });
  });

  group('istatistik metni', () {
    test('tam veri', () {
      final lines = statsLines({
        'video-codec': 'h264',
        'video-params/w': '1920',
        'video-params/h': '1080',
        'container-fps': '25',
        'video-bitrate': '4500000',
        'hwdec-current': 'mediacodec',
        'audio-codec-name': 'aac',
        'audio-bitrate': '128000',
        'frame-drop-count': '3',
        'decoder-frame-drop-count': '1',
        'demuxer-cache-duration': '12.34',
      });
      expect(lines[0], 'Görüntü: h264 · 1920×1080 · 25 fps');
      expect(lines, contains('Görüntü hızı: 4.50 Mb/sn'));
      expect(lines, contains('Çözücü: mediacodec'));
      expect(lines, contains('Ses: aac · 128 kb/sn'));
      expect(lines, contains('Atlanan kare: 3 (çözücü 1)'));
      expect(lines, contains('Tamponda: 12.3 sn'));
    });

    test('eksik ve bos degerler atlanir, cozucu yoksa yazilim', () {
      final lines = statsLines({'video-codec': '  ', 'hwdec-current': 'no'});
      expect(lines, ['Çözücü: yazılım']);
      expect(statsLines({}), ['Çözücü: yazılım']);
    });

    test('sayi olmayan degerler cokmeye yol acmaz', () {
      final lines = statsLines({
        'video-bitrate': 'abc',
        'container-fps': '-',
        'demuxer-cache-duration': 'x',
      });
      expect(lines, ['Çözücü: yazılım']);
    });

    test('okunacak ozellikler listesi statsLines anahtarlarini kapsar', () {
      for (final k in [
        'video-codec',
        'video-params/w',
        'video-params/h',
        'container-fps',
        'video-bitrate',
        'hwdec-current',
        'audio-codec-name',
        'audio-bitrate',
        'frame-drop-count',
        'decoder-frame-drop-count',
        'demuxer-cache-duration',
      ]) {
        expect(kStatsProps, contains(k));
      }
    });
  });
}
