import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/app_settings.dart';
import 'package:iptv_player/services/play_options.dart';
import 'package:iptv_player/services/playback_policy.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 12);

  group('varsayilanlar AppSettings ile ayni', () {
    test('sabitler ve ayar varsayilanlari esit', () {
      const s = AppSettings();
      expect(s.stallSeconds, kDefaultStallSeconds);
      expect(s.netTimeoutSec, kDefaultNetTimeoutSec);
      expect(s.reconnectTries, kDefaultReconnectTries);
      expect(s.playMode, PlayMode.auto);
      expect(kStallChoices, contains(kDefaultStallSeconds));
      expect(kNetTimeoutChoices, contains(kDefaultNetTimeoutSec));
    });

    test('playMode gidis-donus, gecersiz deger varsayilana doner', () {
      for (final m in PlayMode.values) {
        expect(AppSettings.parse(AppSettings(playMode: m).encode()).playMode, m);
      }
      expect(AppSettings.parse('{"playMode":"yok"}').playMode, PlayMode.auto);
      expect(AppSettings.parse('{"playMode":3}').playMode, PlayMode.auto);
      expect(AppSettings.parse('{}').playMode, PlayMode.auto);
    });

    test('resetPlayer modu Otomatik yapar', () {
      expect(const AppSettings(playMode: PlayMode.stable).resetPlayer().playMode,
          PlayMode.auto);
    });
  });

  group('modeBuffer', () {
    final keys = bufferProps(BufferProfile.standard).keys.toSet();

    test('her modun ve kademenin anahtar kumesi profillerle ayni', () {
      expect(keys, containsAll(['cache-pause-wait', 'cache-pause-initial']));
      for (final m in PlayMode.values) {
        for (var l = 0; l <= 2; l++) {
          expect(modeBuffer(m, level: l).keys.toSet(), keys, reason: '${m.name}/$l');
        }
      }
    });

    test('modlar gercekten farkli: performans < kararli arabellek', () {
      int secs(PlayMode m) => int.parse(modeBuffer(m)['cache-secs']!);
      expect(secs(PlayMode.performance), 5);
      expect(secs(PlayMode.stable), 25);
      expect(secs(PlayMode.performance) < secs(PlayMode.stable), isTrue);
    });

    test('yalniz kararli modda baslangic bekleme var; performansta yok', () {
      expect(modeBuffer(PlayMode.stable)['cache-pause-initial'], 'yes');
      expect(modeBuffer(PlayMode.performance)['cache-pause-initial'], 'no');
      expect(modeBuffer(PlayMode.auto)['cache-pause-initial'], 'no');
      expect(int.parse(modeBuffer(PlayMode.stable)['cache-pause-wait']!) >
          int.parse(modeBuffer(PlayMode.performance)['cache-pause-wait']!), isTrue);
    });

    test('otomatik 0. kademe bugunku varsayilan arabellegin aynisi', () {
      expect(modeBuffer(PlayMode.auto, level: 0), bufferProps(BufferProfile.standard));
    });

    test('otomatik kademeler artar; sinir disi kademe kirpilir', () {
      int secs(int l) => int.parse(modeBuffer(PlayMode.auto, level: l)['demuxer-readahead-secs']!);
      expect(secs(0) < secs(1), isTrue);
      expect(secs(1) < secs(2), isTrue);
      expect(modeBuffer(PlayMode.auto, level: 9), modeBuffer(PlayMode.auto, level: 2));
      expect(modeBuffer(PlayMode.auto, level: -3), modeBuffer(PlayMode.auto, level: 0));
    });
  });

  group('effectivePlayback', () {
    EffectivePlayback eff(
      PlayMode m, {
      BufferProfile b = BufferProfile.standard,
      int stall = kDefaultStallSeconds,
      int net = kDefaultNetTimeoutSec,
      int tries = kDefaultReconnectTries,
      int level = 0,
    }) =>
        effectivePlayback(
          mode: m,
          manualBuffer: b,
          manualStall: stall,
          manualNetTimeout: net,
          manualTries: tries,
          level: level,
        );

    test('uc mod sayilari gercekten farkli', () {
      final a = eff(PlayMode.auto);
      final s = eff(PlayMode.stable);
      final p = eff(PlayMode.performance);
      expect([a.stallSeconds, s.stallSeconds, p.stallSeconds], [12, 15, 8]);
      expect([a.netTimeoutSec, s.netTimeoutSec, p.netTimeoutSec], [20, 30, 10]);
      expect([a.reconnectTries, s.reconnectTries, p.reconnectTries], [5, 8, 3]);
      expect(s.buffer['cache-secs'], '25');
      expect(p.buffer['cache-secs'], '5');
    });

    test('elle degistirilen deger moddan onceliklidir', () {
      final e = eff(PlayMode.stable, stall: 30, net: 5, tries: 10, b: BufferProfile.large);
      expect(e.stallSeconds, 30);
      expect(e.netTimeoutSec, 5);
      expect(e.reconnectTries, 10);
      expect(e.buffer, bufferProps(BufferProfile.large));
    });

    test('takilma bekcisi 0 (kapali) moda ragmen kapali kalir', () {
      expect(eff(PlayMode.performance, stall: 0).stallSeconds, 0);
    });

    test('Standart arabellek: mod ve kademe belirler', () {
      expect(eff(PlayMode.auto, level: 2).buffer['cache-secs'], '60');
      expect(eff(PlayMode.auto, level: 0).buffer, bufferProps(BufferProfile.standard));
    });

    test('canli geri sarma modun arabellegine eklenir', () {
      final m = withRewind(eff(PlayMode.stable).buffer, 2);
      expect(m['demuxer-max-back-bytes'], '${2 * kRewindMibPerMin}MiB');
      expect(m['cache-secs'], '25');
    });
  });

  group('AdaptiveBuffer', () {
    test('sorun gelince kademe artar, sinirda durur', () {
      final a = AdaptiveBuffer(maxLevel: 2);
      expect(a.onTrouble(t0), isTrue);
      expect(a.level, 1);
      expect(a.onTrouble(t0.add(const Duration(minutes: 5))), isTrue);
      expect(a.level, 2);
      expect(a.onTrouble(t0.add(const Duration(minutes: 10))), isFalse);
      expect(a.level, 2);
    });

    test('ayni kesintideki ard arda olaylar tek sorun sayilir', () {
      final a = AdaptiveBuffer(maxLevel: 2);
      expect(a.onTrouble(t0), isTrue);
      expect(a.onTrouble(t0.add(const Duration(seconds: 30))), isFalse);
      expect(a.onTrouble(t0.add(const Duration(seconds: 100))), isFalse);
      expect(a.level, 1);
    });

    test('Android siniri 1 kademe', () {
      final a = AdaptiveBuffer(maxLevel: kAdaptMaxLevelAndroid);
      a.onTrouble(t0);
      a.onTrouble(t0.add(const Duration(minutes: 5)));
      expect(a.level, 1);
      expect(kAdaptMaxLevelWindows, 2);
    });

    test('20 dakika sakin gecince bir kademe duser', () {
      final a = AdaptiveBuffer(maxLevel: 2)..onTrouble(t0);
      expect(a.tick(t0.add(const Duration(minutes: 19))), isFalse);
      expect(a.tick(t0.add(const Duration(minutes: 20))), isTrue);
      expect(a.level, 0);
      expect(a.tick(t0.add(const Duration(minutes: 60))), isFalse);
    });

    test('dusus ardindan bir sonraki dusus yine 20 dk sonra', () {
      final a = AdaptiveBuffer(maxLevel: 2)
        ..onTrouble(t0)
        ..onTrouble(t0.add(const Duration(minutes: 5)));
      expect(a.level, 2);
      final t = t0.add(const Duration(minutes: 25));
      expect(a.tick(t), isTrue);
      expect(a.level, 1);
      expect(a.tick(t.add(const Duration(minutes: 5))), isFalse);
      expect(a.tick(t.add(const Duration(minutes: 20))), isTrue);
      expect(a.level, 0);
    });

    test('setMaxLevel kademeyi indirir', () {
      final a = AdaptiveBuffer(maxLevel: 2)
        ..onTrouble(t0)
        ..onTrouble(t0.add(const Duration(minutes: 5)));
      a.setMaxLevel(1);
      expect(a.level, 1);
    });
  });

  group('cozucu yedek sirasi', () {
    test('otomatik: auto-safe, auto-copy, no', () {
      expect(hwLadder(HwDec.auto, windows: false), ['auto-safe', 'auto-copy', 'no']);
    });

    test('uyumlu: tekrarsiz', () {
      expect(hwLadder(HwDec.copy, windows: true), ['auto-copy', 'no']);
    });

    test('yazilim: yedek yok', () {
      expect(hwLadder(HwDec.software, windows: true), ['no']);
    });

    test('Windows ozel cozucu: once o, sonra uyumlu, sonra yazilim', () {
      expect(hwLadder(HwDec.nvdecCopy, windows: true), ['nvdec-copy', 'auto-copy', 'no']);
    });

    test('Windows ozel cozucu Android\'de otomatiğe duser', () {
      expect(hwLadder(HwDec.nvdecCopy, windows: false), ['auto-safe', 'auto-copy', 'no']);
    });

    test('hwAt sinir disi kademeyi kirpar', () {
      const l = ['a', 'b', 'c'];
      expect(hwAt(l, 0), 'a');
      expect(hwAt(l, 2), 'c');
      expect(hwAt(l, 9), 'c');
      expect(hwAt(l, -1), 'a');
    });

    test('iki cozucu takilmasi 10 dk icinde olursa yedege gecilir', () {
      final a = [t0, t0.add(const Duration(minutes: 4))];
      expect(shouldEscalateDecoder(a, t0.add(const Duration(minutes: 5))), isTrue);
    });

    test('tek takilma ya da eski takilmalar yetmez', () {
      expect(shouldEscalateDecoder([t0], t0.add(const Duration(minutes: 1))), isFalse);
      final old = [t0, t0.add(const Duration(minutes: 1))];
      expect(shouldEscalateDecoder(old, t0.add(const Duration(minutes: 30))), isFalse);
      expect(shouldEscalateDecoder(const [], t0), isFalse);
    });
  });

  group('reconnectBackoff', () {
    int s(int base, int attempt, {int cap = 20}) =>
        reconnectBackoff(base, attempt, capSec: cap).inSeconds;

    test('ilk deneme taban, sonrakiler iki kat, tavan 20 sn', () {
      expect([for (var i = 1; i <= 7; i++) s(2, i)], [2, 4, 8, 16, 20, 20, 20]);
    });

    test('farkli taban', () {
      expect([for (var i = 1; i <= 4; i++) s(5, i)], [5, 10, 20, 20]);
      expect(s(1, 3), 4);
    });

    test('taban tavandan buyukse taban (10 sn tavandan dusuk, tavan 20)', () {
      expect(s(10, 1), 10);
      expect(s(10, 2), 20);
      expect(s(10, 3), 20);
      expect(s(30, 1, cap: 20), 30);
    });

    test('gecersiz girdi guvenli: taban 0, deneme 0 ya da negatif, cok buyuk deneme', () {
      expect(s(0, 1), 1);
      expect(s(2, 0), 2);
      expect(s(2, -4), 2);
      expect(s(2, 999), 20);
    });

    test('ag yokken bekleme toplami 3 dakika', () {
      expect(kMaxOfflineWaits * kOfflineRecheck.inSeconds, 180);
    });
  });

  group('shouldRefreshOnResume', () {
    test('Android, oynatiliyor, 15 sn+ arka planda: yenile', () {
      expect(
        shouldRefreshOnResume(away: const Duration(seconds: 15), android: true, playing: true),
        isTrue,
      );
    });

    test('kisa sure, Windows ya da duraklatilmis: yenileme', () {
      expect(
        shouldRefreshOnResume(away: const Duration(seconds: 14), android: true, playing: true),
        isFalse,
      );
      expect(
        shouldRefreshOnResume(away: const Duration(minutes: 5), android: false, playing: true),
        isFalse,
      );
      expect(
        shouldRefreshOnResume(away: const Duration(minutes: 5), android: true, playing: false),
        isFalse,
      );
    });
  });

  group('resumeActionFor (arka plandan donus)', () {
    ResumeAction act(int sec,
            {bool android = true, bool was = true, bool live = true}) =>
        resumeActionFor(
          away: Duration(seconds: sec),
          android: android,
          wasPlaying: was,
          live: live,
        );

    test('canli, oynatiliyordu, kisa ara: kaldigi yerden surdur', () {
      expect(act(3), ResumeAction.play);
      expect(act(14), ResumeAction.play);
    });

    test('canli, oynatiliyordu, 15 sn ve uzeri: yayini yenile', () {
      expect(act(15), ResumeAction.reload);
      expect(act(600), ResumeAction.reload);
    });

    test('film / dizi: ne kadar surerse sursun yenilenmez, kaldigi yerden surer', () {
      expect(act(3, live: false), ResumeAction.play);
      expect(act(600, live: false), ResumeAction.play);
    });

    test('kullanici zaten duraklatmisti: dokunma', () {
      expect(act(3, was: false), ResumeAction.none);
      expect(act(600, was: false), ResumeAction.none);
      expect(act(600, was: false, live: false), ResumeAction.none);
    });

    test('Android disinda hicbir sey yapilmaz', () {
      expect(act(3, android: false), ResumeAction.none);
      expect(act(600, android: false), ResumeAction.none);
      expect(act(600, android: false, live: false), ResumeAction.none);
    });

    test('esik sabiti ile uyumlu', () {
      expect(act(kResumeRefreshAfter.inSeconds), ResumeAction.reload);
      expect(act(kResumeRefreshAfter.inSeconds - 1), ResumeAction.play);
    });
  });

  group('startupHwdec (acilista kayitli cozucu secimi)', () {
    test('Windows: secim ve kademe mpv degerine doner', () {
      expect(startupHwdec(HwDec.auto, 0, windows: true), 'auto-safe');
      expect(startupHwdec(HwDec.copy, 0, windows: true), 'auto-copy');
      expect(startupHwdec(HwDec.software, 0, windows: true), 'no');
      expect(startupHwdec(HwDec.nvdecCopy, 0, windows: true), 'nvdec-copy');
    });

    test('Windows: ogrenilmis yedek kademe uygulanir', () {
      expect(startupHwdec(HwDec.nvdecCopy, 1, windows: true), 'auto-copy');
      expect(startupHwdec(HwDec.nvdecCopy, 2, windows: true), 'no');
      expect(startupHwdec(HwDec.auto, 1, windows: true), 'auto-copy');
      expect(startupHwdec(HwDec.software, 5, windows: true), 'no');
    });

    test('Android: Otomatik media_kit varsayilanina birakilir (null)', () {
      expect(startupHwdec(HwDec.auto, 0, windows: false), isNull);
      // Android'de Windows'a ozel secenek Otomatik'e duser.
      expect(startupHwdec(HwDec.nvdecCopy, 0, windows: false), isNull);
    });

    test('Android: Uyumlu, Yazilim ve ogrenilmis yedek kademe uygulanir', () {
      expect(startupHwdec(HwDec.copy, 0, windows: false), 'auto-copy');
      expect(startupHwdec(HwDec.software, 0, windows: false), 'no');
      expect(startupHwdec(HwDec.auto, 1, windows: false), 'auto-copy');
      expect(startupHwdec(HwDec.auto, 2, windows: false), 'no');
    });
  });

  group('modeLine', () {
    test('otomatik kademe ve cozucu yedegi gorunur', () {
      expect(modeLine(PlayMode.auto, level: 1, hwdecNow: 'auto-safe', hwLevel: 0),
          'Mod: Otomatik (kademe 1)');
      expect(modeLine(PlayMode.auto, level: 0, hwdecNow: 'auto-copy', hwLevel: 1),
          'Mod: Otomatik (kademe 0) · çözücü yedeği: auto-copy');
    });

    test('diger modlarda kademe yazilmaz', () {
      expect(modeLine(PlayMode.stable, level: 2, hwdecNow: 'x', hwLevel: 0), 'Mod: Kararlı');
      expect(modeLine(PlayMode.performance, level: 0, hwdecNow: 'no', hwLevel: 2),
          'Mod: Performans · çözücü yedeği: no');
    });
  });
}
