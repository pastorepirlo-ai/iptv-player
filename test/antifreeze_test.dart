import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/antifreeze.dart';

String js({
  double? vr,
  double? ve,
  double? ar,
  double? ae,
  bool video = true,
  bool audio = true,
}) =>
    jsonEncode({
      'seekable-ranges': [],
      'reader-pts': 1.0,
      'ts-per-stream': [
        if (video)
          {'type': 'video', 'reader-pts': vr, 'cache-end': ve, 'cache-duration': 1.0},
        if (audio)
          {'type': 'audio', 'reader-pts': ar, 'cache-end': ae, 'cache-duration': 1.0},
      ],
    });

StreamProgress prog({
  required double vr,
  double? ve,
  required double ar,
}) =>
    StreamProgress(
      video: TrackProgress(reader: vr, end: ve),
      audio: TrackProgress(reader: ar, end: ar + 1),
    );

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

  group('parseStreamProgress', () {
    test('goruntu ve ses okuma konumlari okunur (int de olur)', () {
      final p = parseStreamProgress(js(vr: 100.5, ve: 110, ar: 100.25, ae: 111.5))!;
      expect(p.video!.reader, 100.5);
      expect(p.video!.end, 110);
      expect(p.audio!.reader, 100.25);
      expect(p.audio!.end, 111.5);
    });

    test('okunamayan ya da beklenmeyen metin null verir (hicbir sey tetiklenmez)', () {
      expect(parseStreamProgress(null), isNull);
      expect(parseStreamProgress(''), isNull);
      expect(parseStreamProgress('  '), isNull);
      expect(parseStreamProgress('not json'), isNull);
      expect(parseStreamProgress('[1,2,3]'), isNull);
      expect(parseStreamProgress('{"seekable-ranges":[]}'), isNull);
      expect(parseStreamProgress('{"ts-per-stream":{}}'), isNull);
      expect(parseStreamProgress('{"ts-per-stream":[]}'), isNull);
    });

    test('reader-pts olmayan kayit atlanir; yalnizca ses varsa goruntu null', () {
      final p = parseStreamProgress(js(vr: null, ar: 5, ae: 6))!;
      expect(p.video, isNull);
      expect(p.audio!.reader, 5);
    });

    test('cache-end yoksa end null', () {
      final p = parseStreamProgress(js(vr: 1, ar: 2))!;
      expect(p.video!.end, isNull);
    });

    test('bilinmeyen tur yok sayilir, ilk goruntu kaydi gecerli', () {
      final raw = jsonEncode({
        'ts-per-stream': [
          {'type': 'sub', 'reader-pts': 9.0},
          {'type': 'video', 'reader-pts': 1.0, 'cache-end': 2.0},
          {'type': 'video', 'reader-pts': 50.0},
          {'type': 'audio', 'reader-pts': 3.0},
          'garbage',
        ],
      });
      final p = parseStreamProgress(raw)!;
      expect(p.video!.reader, 1.0);
      expect(p.audio!.reader, 3.0);
    });
  });

  group('VideoFreezeDetector: ses suruyor, goruntu donuk', () {
    // 4 sn aralikla olcum. Ilk [healthy] sn saglikli; sonra goruntu sabit.
    VideoFreeze? run(
      VideoFreezeDetector d, {
      required int healthy,
      required int total,
      double ahead = 5,
      bool audioFreezes = false,
      bool videoEnd = true,
      int step = 4,
    }) {
      double vr = 100, ar = 100;
      VideoFreeze? out;
      for (var s = 0; s <= total; s += step) {
        if (s > 0) {
          if (s <= healthy) vr += step;
          if (!(audioFreezes && s > healthy)) ar += step;
        }
        final r = d.add(
          at(s),
          prog(vr: vr, ve: videoEnd ? vr + ahead : null, ar: ar),
        );
        out ??= r;
      }
      return out;
    }

    test('saglikli yayinda hicbir zaman tetiklenmez', () {
      expect(run(VideoFreezeDetector(), healthy: 600, total: 600), isNull);
    });

    test('goruntu paketleri tamponda ama ilerlemiyor -> cozucu', () {
      expect(run(VideoFreezeDetector(), healthy: 12, total: 40), VideoFreeze.decoder);
    });

    test('8 sn dolmadan tetiklenmez', () {
      // Son hareket t=12; 16'da bosta 4 sn, 20'de 8 sn.
      final d = VideoFreezeDetector();
      double vr = 100, ar = 100;
      VideoFreeze? last;
      for (var s = 0; s <= 16; s += 4) {
        if (s > 0 && s <= 12) vr += 4;
        if (s > 0) ar += 4;
        last = d.add(at(s), prog(vr: vr, ve: vr + 5, ar: ar));
      }
      expect(last, isNull);
      ar += 4;
      expect(d.add(at(20), prog(vr: vr, ve: vr + 5, ar: ar)), VideoFreeze.decoder);
    });

    test('goruntu paketi hic gelmiyor (tampon bos) -> saglayici tarafi', () {
      expect(run(VideoFreezeDetector(), healthy: 12, total: 40, ahead: 0.1),
          VideoFreeze.providerVideo);
    });

    test('tamponun durumu okunamazsa -> bilinmiyor (cozucuyu suclamaz)', () {
      expect(run(VideoFreezeDetector(), healthy: 12, total: 40, videoEnd: false),
          VideoFreeze.unknown);
    });

    test('ses de durduysa goruntu donmasi sayilmaz (genel takilma baska yerde)', () {
      expect(run(VideoFreezeDetector(), healthy: 12, total: 60, audioFreezes: true),
          isNull);
    });

    test('goruntu hic ilerlemediyse (kapak resimli radyo) hic alarm yok', () {
      expect(run(VideoFreezeDetector(), healthy: 0, total: 300), isNull);
    });

    test('kisa duraksama (4 sn) alarm vermez', () {
      final d = VideoFreezeDetector();
      var vr = 100.0, ar = 100.0;
      for (var s = 0; s <= 80; s += 4) {
        if (s > 0) ar += 4;
        if (s > 0 && s != 40) vr += 4; // yalnizca bir olcumde durdu
        expect(d.add(at(s), prog(vr: vr, ve: vr + 5, ar: ar)), isNull, reason: 's=$s');
      }
    });

    test('ses cok yavas ilerliyorsa (yarisindan az) tetiklenmez', () {
      final d = VideoFreezeDetector();
      var vr = 100.0, ar = 100.0;
      VideoFreeze? r;
      for (var s = 0; s <= 40; s += 4) {
        if (s > 0 && s <= 12) vr += 4;
        if (s > 0) ar += s <= 12 ? 4 : 0.5;
        r = d.add(at(s), prog(vr: vr, ve: vr + 5, ar: ar)) ?? r;
      }
      expect(r, isNull);
    });

    test('goruntu bilgisi yoksa sifirlanir ve tetiklenmez', () {
      final d = VideoFreezeDetector();
      for (var s = 0; s <= 60; s += 4) {
        expect(
          d.add(at(s), StreamProgress(audio: TrackProgress(reader: 100.0 + s))),
          isNull,
        );
      }
      expect(d.seen, isFalse);
      expect(d.add(at(64), null), isNull);
    });

    test('reset sonrasi bastan olcer: hemen tetiklenmez', () {
      final d = VideoFreezeDetector();
      expect(run(d, healthy: 12, total: 40), VideoFreeze.decoder);
      d.reset();
      expect(d.seen, isFalse);
      expect(d.add(at(100), prog(vr: 112, ve: 117, ar: 140)), isNull);
      expect(d.add(at(104), prog(vr: 112, ve: 117, ar: 144)), isNull);
      expect(d.add(at(120), prog(vr: 112, ve: 117, ar: 160)), isNull);
    });

    test('olcumler arasi 20 sn\'den uzun bosluk (uyku) olcumu bastan baslatir', () {
      final d = VideoFreezeDetector();
      var vr = 100.0, ar = 100.0;
      d.add(at(0), prog(vr: vr, ve: vr + 5, ar: ar));
      for (var s = 4; s <= 12; s += 4) {
        vr += 4;
        ar += 4;
        d.add(at(s), prog(vr: vr, ve: vr + 5, ar: ar));
      }
      expect(d.seen, isTrue);
      // 60 sn sonra: goruntu sabit gorunse de bu ilk (taban) olcumdur.
      expect(d.add(at(72), prog(vr: vr, ve: vr + 5, ar: ar + 60)), isNull);
      expect(d.seen, isFalse);
    });

    test('okuma konumu geri giderse (kesinti) hareket sayilir', () {
      final d = VideoFreezeDetector();
      var vr = 100.0, ar = 100.0;
      d.add(at(0), prog(vr: vr, ve: vr + 5, ar: ar));
      for (var s = 4; s <= 12; s += 4) {
        vr += 4;
        ar += 4;
        d.add(at(s), prog(vr: vr, ve: vr + 5, ar: ar));
      }
      // Zaman damgasi basa sardi, sonra yine ilerledi: bu bir donma degil.
      for (var s = 16; s <= 40; s += 4) {
        ar += 4;
        vr = s == 16 ? 10.0 : vr + 4;
        expect(d.add(at(s), prog(vr: vr, ve: vr + 5, ar: ar)), isNull, reason: 's=$s');
      }
    });

    test('esik ozellestirilebilir', () {
      final d = VideoFreezeDetector(freezeAfter: const Duration(seconds: 4));
      expect(run(d, healthy: 12, total: 24), VideoFreeze.decoder);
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

  group('progressFromEntries (alt yol okumasi)', () {
    test('ilk video ve ilk ses alinir; reader olmayan atlanir', () {
      final p = progressFromEntries([
        (type: 'sub', reader: 1.0, end: 2.0),
        (type: 'video', reader: null, end: 5.0),
        (type: 'video', reader: 10.0, end: 12.0),
        (type: 'audio', reader: 9.5, end: null),
        (type: 'video', reader: 99.0, end: 99.0),
      ])!;
      expect(p.video!.reader, 10.0);
      expect(p.video!.end, 12.0);
      expect(p.audio!.reader, 9.5);
      expect(p.audio!.end, isNull);
    });

    test('kayit yoksa ya da yalnizca bilinmeyen turler varsa null', () {
      expect(progressFromEntries(const []), isNull);
      expect(progressFromEntries([(type: 'sub', reader: 1.0, end: 1.0)]), isNull);
    });
  });

  group('describeProbe (teshis metni)', () {
    test('okunamayan degerler', () {
      expect(describeProbe(null), 'okunamadı');
      expect(describeProbe(''), 'boş değer');
      expect(describeProbe('   '), 'boş değer');
      expect(describeProbe('!StateError'), 'okuma hatası StateError');
    });

    test('JSON olmayan metin kisaltilir ve tek satir olur', () {
      final t = describeProbe('seekable-ranges=\n${'x' * 300}');
      expect(t.startsWith('JSON değil: seekable-ranges= xxx'), isTrue);
      expect(t.contains('\n'), isFalse);
      expect(t.length, lessThan(120));
    });

    test('JSON ama beklenen alan yok: anahtar adlari gorunur', () {
      expect(
        describeProbe('{"seekable-ranges":[],"reader-pts":1.0}'),
        'ts-per-stream yok, anahtarlar: seekable-ranges,reader-pts',
      );
      expect(describeProbe('[1]'), startsWith('JSON ama harita değil'));
      expect(describeProbe('{"ts-per-stream":5}'), 'ts-per-stream liste değil');
      expect(describeProbe('{"ts-per-stream":[]}'), 'ts-per-stream boş');
      expect(
        describeProbe('{"ts-per-stream":[{"type":"video"}]}'),
        'akış kaydı eksik, alanlar: type',
      );
    });

    test('okunabiliyorsa hangi akislar var', () {
      expect(describeProbe(js(vr: 1, ar: 2)), 'video=var, ses=var');
      expect(describeProbe(js(vr: 1, ar: 2, audio: false)), 'video=var, ses=yok');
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
