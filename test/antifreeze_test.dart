import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/antifreeze.dart';

StreamProgress prog({required double v, required double a}) =>
    StreamProgress(video: v, audio: a);

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 12);
  DateTime at(int s) => t0.add(Duration(seconds: s));

  group('judgeStall: tamponlama mi, gercek takilma mi', () {
    test('veri geliyor (onbellekte bekleme) -> tamponlama, beklenir', () {
      expect(
        judgeStall(pausedForCache: true, cacheGrowthSecs: 2.0, cacheSecs: 0.4),
        StallKind.buffering,
      );
    });

    test('veri gelmiyor -> ag', () {
      expect(judgeStall(pausedForCache: true, cacheGrowthSecs: 0.0), StallKind.network);
      expect(judgeStall(pausedForCache: true, cacheGrowthSecs: 0.49), StallKind.network);
      expect(judgeStall(pausedForCache: true), StallKind.network);
    });

    test('artis tam 0.5 sn ise buyuyor sayilir', () {
      expect(judgeStall(pausedForCache: true, cacheGrowthSecs: kCacheGrowthMin),
          StallKind.buffering);
    });

    test('tamponlama sabirla beklenir ama sonsuza kadar degil', () {
      expect(
        judgeStall(
          pausedForCache: true,
          cacheGrowthSecs: 3,
          buffering: const Duration(seconds: 35),
          patienceSecs: 36,
        ),
        StallKind.buffering,
      );
      expect(
        judgeStall(
          pausedForCache: true,
          cacheGrowthSecs: 3,
          buffering: const Duration(seconds: 36),
          patienceSecs: 36,
        ),
        StallKind.network,
      );
    });

    test('bekleme suresi takilma bekcisinden ve en az 30 sn', () {
      expect(bufferingPatience(8), 30);
      expect(bufferingPatience(12), 36);
      expect(bufferingPatience(30), 90);
    });

    test('tamponda veri var ama oynatma ilerlemiyor -> cozucu', () {
      expect(judgeStall(pausedForCache: false, cacheSecs: 3.0), StallKind.decoder);
      expect(judgeStall(pausedForCache: false, cacheSecs: 12, cacheGrowthSecs: 8),
          StallKind.decoder);
    });

    test('tampon bos ve buyumuyor -> ag; buyuyorsa tamponlama', () {
      expect(judgeStall(pausedForCache: false, cacheSecs: 2.9), StallKind.network);
      expect(judgeStall(pausedForCache: false), StallKind.network);
      expect(judgeStall(pausedForCache: false, cacheSecs: 0.2, cacheGrowthSecs: 4),
          StallKind.buffering);
    });
  });

  group('parsePositions (mpv time-pos ve audio-pts)', () {
    test('sayilar okunur (tam sayi, bosluk ve satir sonu da olur)', () {
      final p = parsePositions('123.456000', ' 120.5\n');
      expect(p.video, 123.456);
      expect(p.audio, 120.5);
      expect(parsePositions('7', '8').video, 7);
    });

    test('okunamayan ya da beklenmeyen metin null verir (hicbir sey tetiklenmez)', () {
      for (final bad in <String?>[null, '', '  ', '!StateError', 'abc', 'nan', 'inf', '-inf']) {
        final p = parsePositions(bad, bad);
        expect(p.video, isNull, reason: '$bad');
        expect(p.audio, isNull, reason: '$bad');
      }
    });

    test('biri okunamazsa o alan null, digeri korunur', () {
      final p = parsePositions('10.5', null);
      expect(p.video, 10.5);
      expect(p.audio, isNull);
    });
  });

  group('VideoFreezeDetector: ses suruyor, goruntu donuk', () {
    // 4 sn aralikla olcum. Ilk [healthy] sn saglikli; sonra goruntu sabit.
    bool run(
      VideoFreezeDetector d, {
      required int healthy,
      required int total,
      bool audioFreezes = false,
      int step = 4,
    }) {
      double v = 100, a = 100;
      var out = false;
      for (var s = 0; s <= total; s += step) {
        if (s > 0) {
          if (s <= healthy) v += step;
          if (!(audioFreezes && s > healthy)) a += step;
        }
        if (d.add(at(s), prog(v: v, a: a))) out = true;
      }
      return out;
    }

    test('saglikli yayinda hicbir zaman tetiklenmez', () {
      expect(run(VideoFreezeDetector(), healthy: 600, total: 600), isFalse);
    });

    test('goruntu durdu, ses suruyor -> donma', () {
      expect(run(VideoFreezeDetector(), healthy: 12, total: 40), isTrue);
    });

    test('8 sn dolmadan tetiklenmez', () {
      // Son hareket t=12; 16'da bosta 4 sn, 20'de 8 sn.
      final d = VideoFreezeDetector();
      double v = 100, a = 100;
      var last = false;
      for (var s = 0; s <= 16; s += 4) {
        if (s > 0 && s <= 12) v += 4;
        if (s > 0) a += 4;
        last = d.add(at(s), prog(v: v, a: a));
      }
      expect(last, isFalse);
      a += 4;
      expect(d.add(at(20), prog(v: v, a: a)), isTrue);
    });

    test('ses de durduysa goruntu donmasi sayilmaz (genel takilma baska yerde)', () {
      expect(run(VideoFreezeDetector(), healthy: 12, total: 60, audioFreezes: true),
          isFalse);
    });

    test('goruntu hic ilerlemediyse (kapak resimli radyo) hic alarm yok', () {
      expect(run(VideoFreezeDetector(), healthy: 0, total: 300), isFalse);
    });

    test('kisa duraksama (4 sn) alarm vermez', () {
      final d = VideoFreezeDetector();
      var v = 100.0, a = 100.0;
      for (var s = 0; s <= 80; s += 4) {
        if (s > 0) a += 4;
        if (s > 0 && s != 40) v += 4; // yalnizca bir olcumde durdu
        expect(d.add(at(s), prog(v: v, a: a)), isFalse, reason: 's=$s');
      }
    });

    test('goruntu sese gore sabit bir sure geride ama ilerliyorsa alarm yok', () {
      // Ses-goruntu farki 2.5 sn olsa da ikisi de ilerliyor: donma degil.
      final d = VideoFreezeDetector();
      var v = 100.0, a = 102.5;
      for (var s = 0; s <= 120; s += 4) {
        if (s > 0) {
          v += 4;
          a += 4;
        }
        expect(d.add(at(s), prog(v: v, a: a)), isFalse, reason: 's=$s');
      }
    });

    test('ses cok yavas ilerliyorsa (yarisindan az) tetiklenmez', () {
      final d = VideoFreezeDetector();
      var v = 100.0, a = 100.0;
      var r = false;
      for (var s = 0; s <= 40; s += 4) {
        if (s > 0 && s <= 12) v += 4;
        if (s > 0) a += s <= 12 ? 4 : 0.5;
        r = d.add(at(s), prog(v: v, a: a)) || r;
      }
      expect(r, isFalse);
    });

    test('goruntu ya da ses okunamazsa sifirlanir ve tetiklenmez', () {
      final d = VideoFreezeDetector();
      for (var s = 0; s <= 60; s += 4) {
        expect(d.add(at(s), StreamProgress(audio: 100.0 + s)), isFalse);
      }
      expect(d.seen, isFalse);
      expect(d.add(at(64), StreamProgress(video: 5.0)), isFalse);
      expect(d.add(at(68), null), isFalse);
    });

    test('reset sonrasi bastan olcer: hemen tetiklenmez', () {
      final d = VideoFreezeDetector();
      expect(run(d, healthy: 12, total: 40), isTrue);
      d.reset();
      expect(d.seen, isFalse);
      expect(d.add(at(100), prog(v: 112, a: 140)), isFalse);
      expect(d.add(at(104), prog(v: 112, a: 144)), isFalse);
      expect(d.add(at(120), prog(v: 112, a: 160)), isFalse);
    });

    test('olcumler arasi 20 sn\'den uzun bosluk (uyku) olcumu bastan baslatir', () {
      final d = VideoFreezeDetector();
      var v = 100.0, a = 100.0;
      d.add(at(0), prog(v: v, a: a));
      for (var s = 4; s <= 12; s += 4) {
        v += 4;
        a += 4;
        d.add(at(s), prog(v: v, a: a));
      }
      expect(d.seen, isTrue);
      // 60 sn sonra: goruntu sabit gorunse de bu ilk (taban) olcumdur.
      expect(d.add(at(72), prog(v: v, a: a + 60)), isFalse);
      expect(d.seen, isFalse);
    });

    test('konum geri giderse (kesinti, zaman damgasi sarmasi) hareket sayilir', () {
      final d = VideoFreezeDetector();
      var v = 100.0, a = 100.0;
      d.add(at(0), prog(v: v, a: a));
      for (var s = 4; s <= 12; s += 4) {
        v += 4;
        a += 4;
        d.add(at(s), prog(v: v, a: a));
      }
      // Zaman damgasi basa sardi, sonra yine ilerledi: bu bir donma degil.
      for (var s = 16; s <= 40; s += 4) {
        a += 4;
        v = s == 16 ? 10.0 : v + 4;
        expect(d.add(at(s), prog(v: v, a: a)), isFalse, reason: 's=$s');
      }
    });

    test('esik ozellestirilebilir', () {
      final d = VideoFreezeDetector(freezeAfter: const Duration(seconds: 4));
      expect(run(d, healthy: 12, total: 24), isTrue);
    });
  });

  group('RecoveryBudget', () {
    test('pencerede en cok limit kesinti; fazlasi reddedilir', () {
      final b = RecoveryBudget();
      for (var i = 0; i < 4; i++) {
        expect(b.canRecover(at(i * 60)), isTrue, reason: 'i=$i');
        b.record(at(i * 60));
      }
      expect(b.canRecover(at(240)), isFalse);
      expect(b.used(at(240)), 4);
    });

    test('pencere kayinca hak geri gelir', () {
      final b = RecoveryBudget();
      for (var i = 0; i < 4; i++) {
        b.record(at(i * 10));
      }
      expect(b.canRecover(at(300)), isFalse);
      expect(b.canRecover(at(605)), isTrue); // ilk kayit 10 dk'yi asti
      expect(b.used(at(605)), 3);
      expect(b.used(at(700)), 0);
    });

    test('clear (kullanici kanali yeniden acti) haklari sifirlar', () {
      final b = RecoveryBudget(limit: 2)
        ..record(at(0))
        ..record(at(1));
      expect(b.canRecover(at(2)), isFalse);
      b.clear();
      expect(b.canRecover(at(2)), isTrue);
    });

    test('40 sn\'de bir takilan yayin sonsuza kadar yeniden baslatilmaz', () {
      final b = RecoveryBudget();
      var recoveries = 0;
      for (var s = 0; s < 3600; s += 40) {
        if (b.canRecover(at(s))) {
          b.record(at(s));
          recoveries++;
        }
      }
      // 10 dk'da 4'ten fazla degil; bir saatte en cok 6 pencere x 4.
      expect(recoveries, lessThanOrEqualTo(4 * 7));
      expect(recoveries, greaterThan(0));
    });

    test('mesaj sebep iddia etmez', () {
      expect(kUnstableMessage, isNotEmpty);
      expect(kUnstableMessage.toLowerCase(), isNot(contains('sağlayıcı')));
    });
  });

  group('cihazda ogrenilen cozucu kademesi', () {
    test('gidis-donus', () {
      final raw = encodeHwLearn('auto', 1, at(0));
      expect(
        decodeHwLearn(raw, hwdecName: 'auto', ladderLen: 3, now: at(3600)),
        1,
      );
    });

    test('ayar degistiyse, kademe sigmiyorsa ya da 0 ise yok sayilir', () {
      final raw = encodeHwLearn('auto', 2, at(0));
      expect(decodeHwLearn(raw, hwdecName: 'copy', ladderLen: 3, now: at(1)), 0);
      expect(decodeHwLearn(raw, hwdecName: 'auto', ladderLen: 2, now: at(1)), 0);
      expect(decodeHwLearn(encodeHwLearn('auto', 0, at(0)),
          hwdecName: 'auto', ladderLen: 3, now: at(1)), 0);
    });

    test('14 gun sonra unutulur; tam sinirda hala gecerli', () {
      final raw = encodeHwLearn('auto', 1, t0);
      expect(
        decodeHwLearn(raw,
            hwdecName: 'auto', ladderLen: 3, now: t0.add(kHwLearnTtl)),
        1,
      );
      expect(
        decodeHwLearn(raw,
            hwdecName: 'auto',
            ladderLen: 3,
            now: t0.add(kHwLearnTtl + const Duration(seconds: 1))),
        0,
      );
    });

    test('gelecek tarihli ya da bozuk kayit yok sayilir', () {
      expect(
        decodeHwLearn(encodeHwLearn('auto', 1, at(1000)),
            hwdecName: 'auto', ladderLen: 3, now: at(0)),
        0,
      );
      for (final bad in [null, '', 'x', 'auto|1', 'auto|a|1', 'auto|1|b', 'a|b|c|d']) {
        expect(decodeHwLearn(bad, hwdecName: 'auto', ladderLen: 3, now: at(0)), 0,
            reason: '$bad');
      }
    });

    test('kayit gizli bilgi icermez', () {
      final raw = encodeHwLearn('auto', 1, at(0));
      expect(RegExp(r'^[a-zA-Z]+\|\d+\|\d+$').hasMatch(raw), isTrue);
    });
  });

  group('guardLine', () {
    test('durumlar okunur bicimde yazilir', () {
      expect(
        guardLine(probe: ProbeState.ok, recoveries: 1, waits: 2, unstable: false),
        'Koruma: açık · görüntü izleme: izleniyor · tampon bekleme: 2 · son 10 dk kurtarma: 1',
      );
      expect(
        guardLine(probe: ProbeState.unknown, recoveries: 0, waits: 0, unstable: true),
        'Koruma: açık · görüntü izleme: okunamıyor · tampon bekleme: 0 · son 10 dk kurtarma: 0 · yayın kararsız',
      );
      expect(ProbeState.measuring.label, 'ölçülüyor');
    });
  });

  group('describeProbe (teshis metni)', () {
    test('iki deger de okunuyorsa', () {
      expect(describeProbe('10.5', '10.4'), 'okunuyor');
    });

    test('okunamayan degerler hangi ozellik oldugunu soyler', () {
      expect(describeProbe(null, '1'), 'time-pos okunamadı');
      expect(describeProbe('1', ''), 'audio-pts boş değer');
      expect(describeProbe('1', '   '), 'audio-pts boş değer');
      expect(describeProbe('!StateError', '2'), 'time-pos okuma hatası StateError');
      expect(describeProbe(null, null), 'time-pos okunamadı · audio-pts okunamadı');
    });

    test('sayi olmayan metin kisaltilir ve tek satir olur', () {
      final t = describeProbe('1', 'seekable-ranges=\n${'x' * 300}');
      expect(t.startsWith('audio-pts sayı değil: seekable-ranges= xxx'), isTrue);
      expect(t.contains('\n'), isFalse);
      expect(t.length, lessThan(80));
    });

    test('teshis satiri yalnizca okunamiyorken eklenir', () {
      expect(guardDiagLine(ProbeState.unknown, 'boş değer'),
          '\nKoruma ayrıntısı: boş değer');
      expect(guardDiagLine(ProbeState.unknown, null), '');
      expect(guardDiagLine(ProbeState.unknown, ''), '');
      expect(guardDiagLine(ProbeState.ok, 'boş değer'), '');
      expect(guardDiagLine(ProbeState.measuring, 'x'), '');
    });
  });
}
