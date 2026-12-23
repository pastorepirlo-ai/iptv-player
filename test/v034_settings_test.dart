import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/app_settings.dart';
import 'package:iptv_player/services/backup.dart';
import 'package:iptv_player/services/play_options.dart';

void main() {
  group('HwDec (Windows ek cozuculer)', () {
    test('Windows disinda yalnizca uc genel secenek sunulur', () {
      expect(HwDec.choices(windows: false), [HwDec.auto, HwDec.copy, HwDec.software]);
    });

    test('Windows tum secenekleri sunar; D3D11VA ve NVDEC artik yok', () {
      expect(HwDec.choices(windows: true), HwDec.values);
      expect(HwDec.values, [HwDec.auto, HwDec.copy, HwDec.software, HwDec.nvdecCopy]);
      expect(HwDec.values.map((h) => h.name), isNot(contains('d3d11')));
      expect(HwDec.values.map((h) => h.name), isNot(contains('nvdec')));
    });

    test('mpv degerleri', () {
      expect(HwDec.nvdecCopy.valueFor(windows: true), 'nvdec-copy');
      expect(HwDec.auto.mpvValue, 'auto-safe');
    });

    test('Windows\'a ozel secenek baska platformda otomatige duser', () {
      expect(HwDec.nvdecCopy.valueFor(windows: false), 'auto-safe');
      expect(HwDec.software.valueFor(windows: false), 'no');
      expect(HwDec.copy.valueFor(windows: false), 'auto-copy');
    });

    test('kayitli yeni deger okunur', () {
      expect(AppSettings.parse('{"hwdec":"nvdecCopy"}').hwdec, HwDec.nvdecCopy);
      expect(AppSettings.parse('{"hwdec":"software"}').hwdec, HwDec.software);
      expect(AppSettings.parse('{"hwdec":"auto"}').hwdec, HwDec.auto);
    });

    test('kaldirilan D3D11VA ve NVDEC kaydi Uyumlu\'ya tasinir (donanim korunur)', () {
      expect(AppSettings.parse('{"hwdec":"d3d11"}').hwdec, HwDec.copy);
      expect(AppSettings.parse('{"hwdec":"nvdec"}').hwdec, HwDec.copy);
      expect(HwDec.fromName('d3d11'), HwDec.copy);
      expect(HwDec.fromName('nvdec'), HwDec.copy);
    });

    test('bilinmeyen ya da gecersiz ad varsayilana (Otomatik) doner', () {
      expect(AppSettings.parse('{"hwdec":"yok"}').hwdec, HwDec.auto);
      expect(AppSettings.parse('{"hwdec":5}').hwdec, HwDec.auto);
      expect(AppSettings.parse('{"hwdec":null}').hwdec, HwDec.auto);
      expect(HwDec.fromName(null), isNull);
      expect(HwDec.fromName('yok'), isNull);
    });

    test('eski yazilim cozucu ayari hala yazilim olur; yeni ad ustun gelir', () {
      expect(AppSettings.parse('{"softwareDecode":true}').hwdec, HwDec.software);
      expect(AppSettings.parse('{"softwareDecode":true,"hwdec":"nvdec"}').hwdec, HwDec.copy);
    });

    test('gidis-donus tum guncel secenekler icin', () {
      for (final h in HwDec.values) {
        final r = AppSettings.parse(AppSettings(hwdec: h).encode());
        expect(r.hwdec, h, reason: h.name);
      }
    });
  });

  group('cozucu satiri: secim ve gercek yan yana (Windows)', () {
    test('secim verilmezse satir eskisi gibi (Android degismez)', () {
      final l = statsLines({'hwdec-current': 'mediacodec', 'hwdec': 'auto-safe'});
      expect(l, contains('Çözücü: mediacodec'));
      expect(l.any((x) => x.contains('seçim')), isFalse);
    });

    test('NVDEC Copy secili, gercekte d3d11va-copy: ikisi de gorunur', () {
      final l = statsLines(
        {'hwdec-current': 'd3d11va-copy', 'hwdec': 'nvdec-copy'},
        choice: HwDec.nvdecCopy.label,
      );
      expect(l, contains('Çözücü: d3d11va-copy (seçim: NVDEC Copy · mpv: nvdec-copy)'));
    });

    test('yazilim secili: "yazılım" ve mpv no', () {
      final l = statsLines({'hwdec-current': 'no', 'hwdec': 'no'}, choice: HwDec.software.label);
      expect(l, contains('Çözücü: yazılım (seçim: Yazılım · mpv: no)'));
    });

    test('ham deger okunamazsa yalnizca secim yazilir', () {
      final l = statsLines({'hwdec-current': 'd3d11va-copy'}, choice: HwDec.auto.label);
      expect(l, contains('Çözücü: d3d11va-copy (seçim: Otomatik)'));
    });

    test('ham hwdec ozelligi ayri bir sabit; Android listesine girmez', () {
      expect(kHwdecRawProp, 'hwdec');
      expect(kStatsProps, isNot(contains(kHwdecRawProp)));
    });
  });

  group('canli geri sarma tamponu', () {
    test('kapaliyken seekable-cache otomatik, geri tampon profilin degeri', () {
      final m = playbackProps(BufferProfile.large, 0);
      expect(m['demuxer-seekable-cache'], 'auto');
      expect(m['demuxer-max-back-bytes'], bufferProps(BufferProfile.large)['demuxer-max-back-bytes']);
    });

    test('aciksa geri tampon dakikaya gore ve seekable-cache acik', () {
      final m2 = playbackProps(BufferProfile.standard, 2);
      expect(m2['demuxer-max-back-bytes'], '${2 * kRewindMibPerMin}MiB');
      expect(m2['demuxer-seekable-cache'], 'yes');
      final m5 = playbackProps(BufferProfile.lowLatency, 5);
      expect(m5['demuxer-max-back-bytes'], '${5 * kRewindMibPerMin}MiB');
      // Profilin diger degerleri korunur.
      expect(m5['cache-pause'], 'no');
      expect(m5['cache-secs'], '2');
    });

    test('etiketler', () {
      expect(rewindLabel(0), 'Kapalı');
      expect(rewindLabel(5), '~5 dk (bellekte)');
      expect(kRewindChoices, [0, 2, 5]);
    });

    group('liveSeekTarget', () {
      const pos = Duration(seconds: 100);

      test('geri atlama konumdan cikarilir, 0\'in altina inmez', () {
        expect(
          liveSeekTarget(pos: pos, delta: const Duration(seconds: -15)),
          const Duration(seconds: 85),
        );
        expect(
          liveSeekTarget(pos: const Duration(seconds: 5), delta: const Duration(seconds: -15)),
          Duration.zero,
        );
      });

      test('tampon bitisi bilinmiyorsa ileri atlanmaz', () {
        expect(liveSeekTarget(pos: pos, delta: const Duration(seconds: 15)), isNull);
        expect(
          liveSeekTarget(pos: pos, delta: const Duration(seconds: 15), cacheEndSec: 0),
          isNull,
        );
      });

      test('ileri atlama tamponun bitisinin 2 sn gerisinde durur', () {
        expect(
          liveSeekTarget(pos: pos, delta: const Duration(seconds: 15), cacheEndSec: 200),
          const Duration(seconds: 115),
        );
        expect(
          liveSeekTarget(pos: pos, delta: const Duration(seconds: 15), cacheEndSec: 108),
          const Duration(seconds: 106),
        );
      });

      test('zaten canliya yakinsa ileri atlanmaz', () {
        expect(
          liveSeekTarget(pos: pos, delta: const Duration(seconds: 15), cacheEndSec: 101),
          isNull,
        );
        expect(
          liveSeekTarget(pos: pos, delta: const Duration(seconds: 15), cacheEndSec: 102),
          isNull,
        );
      });
    });
  });

  group('extraProps', () {
    Map<String, String> f({
      HdrTone hdr = HdrTone.auto,
      int peak = 0,
      RenderQuality q = RenderQuality.standard,
      bool pass = false,
      bool win = true,
      bool vod = false,
      Map<String, String> custom = const {},
    }) =>
        extraProps(
          hdr: hdr,
          peak: peak,
          quality: q,
          passthrough: pass,
          windows: win,
          sharpVod: vod,
          custom: custom,
        );

    test('varsayilanlarda hicbir secenek yazilmaz (mpv varsayilani korunur)', () {
      expect(f(), isEmpty);
    });

    test('film keskinligi: spline36, Kalite secimi onceliklidir', () {
      expect(f(vod: true), {
        'scale': 'spline36',
        'dscale': 'catmull_rom',
        'correct-downscaling': 'yes',
        'dither': 'fruit',
        'tone-mapping': 'mobius',
      });
      final high = f(vod: true, q: RenderQuality.high);
      expect(high['scale'], 'ewa_lanczossharp');
      expect(high['dscale'], 'catmull_rom');
    });

    test('film: elle secilen HDR yontemi korunur', () {
      expect(f(vod: true, hdr: HdrTone.hable)['tone-mapping'], 'hable');
    });

    test('HDR, tepe parlaklik, kalite, gecis', () {
      expect(f(hdr: HdrTone.bt2446a)['tone-mapping'], 'bt.2446a');
      expect(f(hdr: HdrTone.hable)['tone-mapping'], 'hable');
      expect(f(hdr: HdrTone.mobius)['tone-mapping'], 'mobius');
      expect(f(peak: 400)['target-peak'], '400');
      final q = f(q: RenderQuality.high);
      expect(q['scale'], 'ewa_lanczossharp');
      expect(q['cscale'], 'ewa_lanczossharp');
      expect(q['dscale'], 'mitchell');
      expect(q['correct-downscaling'], 'yes');
      expect(f()['dscale'], isNull);
      expect(f(pass: true)['audio-spdif'], 'ac3,eac3,dts');
    });

    test('bit akisi aktarimi yalnizca Windows\'ta uygulanir', () {
      expect(f(pass: true, win: false), isEmpty);
    });

    test('elle yazilan secenek yapisal ayarin ustune yazar', () {
      final m = f(q: RenderQuality.high, custom: const {'scale': 'bilinear', 'deband': 'yes'});
      expect(m['scale'], 'bilinear');
      expect(m['deband'], 'yes');
      expect(m['cscale'], 'ewa_lanczossharp');
    });

    test('secenek listeleri ve etiketler', () {
      expect(kTargetPeakChoices.first, 0);
      expect(peakLabel(0), 'Otomatik');
      expect(peakLabel(600), '600 nits');
      expect(HdrTone.values.map((t) => t.mpvValue), ['auto', 'hable', 'mobius', 'bt.2446a']);
    });
  });

  group('istatistik: ag hizi ve tampon sinirlari', () {
    test('cache-speed bayt/sn Mb/sn olarak gosterilir', () {
      final l = statsLines({'cache-speed': '1250000'});
      expect(l, contains('Ağ hızı: 10.00 Mb/sn'));
    });

    test('hiz 0 ya da yoksa satir yok', () {
      expect(statsLines({'cache-speed': '0'}).any((x) => x.startsWith('Ağ hızı')), isFalse);
      expect(statsLines({}).any((x) => x.startsWith('Ağ hızı')), isFalse);
    });

    test('tampon siniri satiri', () {
      final l = statsLines({
        'cache-secs': '60',
        'demuxer-readahead-secs': '60',
        'demuxer-max-bytes': '314572800',
        'demuxer-max-back-bytes': '104857600',
      });
      expect(
        l.last,
        'Tampon sınırı: önbellek 60 sn · önceden 60 sn · ileri 300 MiB · geri 100 MiB',
      );
    });

    test('cok buyuk saniye degeri "sinirsiz" gorunur', () {
      final l = statsLines({'cache-secs': '1e+09'});
      expect(l.last, 'Tampon sınırı: önbellek sınırsız');
    });

    test('mibLabel', () {
      expect(mibLabel('33554432'), '32 MiB');
      expect(mibLabel('4194304'), '4.0 MiB');
      expect(mibLabel('abc'), 'abc');
    });

    test('yeni mpv ozellikleri okunacaklar listesinde', () {
      for (final k in ['cache-speed', 'cache-secs', 'demuxer-max-bytes', 'demuxer-max-back-bytes']) {
        expect(kStatsProps, contains(k));
      }
    });
  });

  group('AppSettings: v0.3.4 alanlari', () {
    test('varsayilanlar', () {
      const s = AppSettings();
      expect(s.epgRefreshHours, 6);
      expect(s.listRefreshHours, 0);
      expect(s.liveRewindMin, 0);
      expect(s.hdrTone, HdrTone.auto);
      expect(s.targetPeak, 0);
      expect(s.renderQuality, RenderQuality.standard);
      expect(s.passthrough, isFalse);
      expect(s.audioDevice, isNull);
      expect(s.mpvArgs, '');
    });

    test('eski ayar metni yeni alanlari varsayilana birakir', () {
      final s = AppSettings.parse('{"autoPlayNext":false}');
      expect(s.epgRefreshHours, 6);
      expect(s.listRefreshHours, 0);
      expect(s.mpvArgs, '');
    });

    test('gidis-donus', () {
      const s = AppSettings(
        epgRefreshHours: 3,
        listRefreshHours: 0,
        liveRewindMin: 5,
        hdrTone: HdrTone.mobius,
        targetPeak: 600,
        renderQuality: RenderQuality.high,
        passthrough: true,
        audioDevice: 'wasapi/abc',
        mpvArgs: 'deband=yes\ncache-secs=30',
      );
      final r = AppSettings.parse(s.encode());
      expect(r.epgRefreshHours, 3);
      expect(r.listRefreshHours, 0);
      expect(r.liveRewindMin, 5);
      expect(r.hdrTone, HdrTone.mobius);
      expect(r.targetPeak, 600);
      expect(r.renderQuality, RenderQuality.high);
      expect(r.passthrough, isTrue);
      expect(r.audioDevice, 'wasapi/abc');
      expect(r.mpvArgs, 'deband=yes\ncache-secs=30');
    });

    test('gecersiz degerler varsayilana doner', () {
      final s = AppSettings.parse(
        '{"epgRefreshHours":7,"listRefreshHours":"x","liveRewindMin":3,'
        '"hdrTone":"yok","targetPeak":123,"renderQuality":1,"passthrough":"e",'
        '"audioDevice":"","mpvArgs":5}',
      );
      expect(s.epgRefreshHours, 6);
      expect(s.listRefreshHours, 0);
      expect(s.liveRewindMin, 0);
      expect(s.hdrTone, HdrTone.auto);
      expect(s.targetPeak, 0);
      expect(s.renderQuality, RenderQuality.standard);
      expect(s.passthrough, isFalse);
      expect(s.audioDevice, isNull);
      expect(s.mpvArgs, '');
    });

    test('cok uzun elle secenek metni ve bozuk aygit adi atilir', () {
      final long = 'a' * 2100;
      expect(AppSettings.parse('{"mpvArgs":"$long"}').mpvArgs, '');
      expect(AppSettings.parse('{"audioDevice":"a\\nb"}').audioDevice, isNull);
      expect(AppSettings.parse('{"audioDevice":"${'x' * 201}"}').audioDevice, isNull);
    });

    test('resetPlayer oynatici ayarlarini sifirlar, kutuphane ayarlarini korur', () {
      const s = AppSettings(
        autoPlayNext: false,
        skipSeconds: 30,
        defaultSourceId: 'x',
        epgShiftHours: 2,
        audioLang: 'rus',
        subLang: 'tur',
        epgRefreshHours: 24,
        listRefreshHours: 0,
        hwdec: HwDec.nvdecCopy,
        deinterlace: true,
        bufferProfile: BufferProfile.large,
        userAgent: 'X/1',
        stallSeconds: 30,
        netTimeoutSec: 60,
        ffReconnect: false,
        autoReconnect: false,
        reconnectTries: 9,
        liveRewindMin: 5,
        hdrTone: HdrTone.hable,
        targetPeak: 400,
        renderQuality: RenderQuality.high,
        passthrough: true,
        audioDevice: 'wasapi/z',
        mpvArgs: 'deband=yes',
      );
      final r = s.resetPlayer();
      const d = AppSettings();
      // korunanlar
      expect(r.autoPlayNext, isFalse);
      expect(r.skipSeconds, 30);
      expect(r.defaultSourceId, 'x');
      expect(r.epgShiftHours, 2);
      expect(r.audioLang, 'rus');
      expect(r.subLang, 'tur');
      expect(r.epgRefreshHours, 24);
      expect(r.listRefreshHours, 0);
      // sifirlananlar
      expect(r.hwdec, d.hwdec);
      expect(r.deinterlace, d.deinterlace);
      expect(r.bufferProfile, d.bufferProfile);
      expect(r.userAgent, isNull);
      expect(r.stallSeconds, d.stallSeconds);
      expect(r.netTimeoutSec, d.netTimeoutSec);
      expect(r.ffReconnect, d.ffReconnect);
      expect(r.autoReconnect, d.autoReconnect);
      expect(r.reconnectTries, d.reconnectTries);
      expect(r.liveRewindMin, 0);
      expect(r.hdrTone, HdrTone.auto);
      expect(r.targetPeak, 0);
      expect(r.renderQuality, RenderQuality.standard);
      expect(r.passthrough, isFalse);
      expect(r.audioDevice, isNull);
      expect(r.mpvArgs, '');
    });

    test('copyWith: ses aygitini temizler', () {
      const s = AppSettings(audioDevice: 'a');
      expect(s.copyWith(clearAudioDevice: true).audioDevice, isNull);
      expect(s.copyWith(liveRewindMin: 2).audioDevice, 'a');
    });
  });

  group('yedek: cihaza ozel ve elle yazilan alanlar girmez', () {
    test('ses aygiti ve mpv metni yedek metninde yok, geri okununca bos', () {
      const s = AppSettings(
        audioDevice: 'wasapi/gizli-aygit',
        mpvArgs: 'cache-secs=45\ndeband=yes',
        liveRewindMin: 2,
        epgRefreshHours: 12,
      );
      final text = buildBackup(
        settings: s,
        picture: const {},
        scale: 'fit',
        volume: 50,
        sources: const [],
        now: DateTime.utc(2026, 12, 20),
      );
      expect(text, isNotNull);
      expect(text!.contains('wasapi/gizli-aygit'), isFalse);
      expect(text.contains('cache-secs=45'), isFalse);
      expect(text.contains('mpvArgs'), isFalse);
      expect(text.contains('audioDevice'), isFalse);
      final back = parseBackup(text);
      expect(back, isNotNull);
      expect(back!.settings.mpvArgs, '');
      expect(back.settings.audioDevice, isNull);
      // diger yeni ayarlar yedege girer
      expect(back.settings.liveRewindMin, 2);
      expect(back.settings.epgRefreshHours, 12);
    });
  });
}
