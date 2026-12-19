import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/library_prefs.dart';

Channel _movie(String id) => Channel(
      name: 'Film $id',
      url: 'http://demo.example/movie/u/p/$id.mp4',
      group: 'Aksiyon',
      type: ContentType.movie,
    );

const int _min = 60 * 1000;

void main() {
  group('izleme ilerlemesi', () {
    test('bitti sayilma siniri', () {
      expect(isFinished(95 * _min, 100 * _min), isTrue);
      expect(isFinished(94 * _min, 100 * _min), isFalse);
      expect(isFinished(10, 0), isFalse);
    });

    test('cok az izlenen ya da bitmis kayit tutulmaz', () {
      expect(worthTracking(10 * 1000, 100 * _min), isFalse); // 20 sn altinda
      expect(worthTracking(20 * 1000, 100 * _min), isTrue);
      expect(worthTracking(96 * _min, 100 * _min), isFalse);
      expect(worthTracking(5 * _min, 0), isFalse);
    });

    test('applyProgress: ekler, gunceller, en yeni sonda', () {
      final a = _movie('1');
      final b = _movie('2');
      var m = <String, ProgressEntry>{};
      m = applyProgress(m, a, posMs: 5 * _min, durMs: 100 * _min, nowMs: 1);
      m = applyProgress(m, b, posMs: 7 * _min, durMs: 100 * _min, nowMs: 2);
      expect(m.keys.toList(), [a.key, b.key]);

      // a tekrar izlenince sona gecer ve konumu guncellenir.
      m = applyProgress(m, a, posMs: 9 * _min, durMs: 100 * _min, nowMs: 3);
      expect(m.keys.toList(), [b.key, a.key]);
      expect(m[a.key]!.posMs, 9 * _min);
      expect(m[a.key]!.savedAtMs, 3);
    });

    test('applyProgress: degisiklik yoksa ayni nesne doner', () {
      final a = _movie('1');
      final m = <String, ProgressEntry>{};
      expect(
        identical(applyProgress(m, a, posMs: 0, durMs: 100 * _min, nowMs: 1), m),
        isTrue,
      );
      expect(
        identical(applyProgress(m, a, posMs: 5 * _min, durMs: 0, nowMs: 1), m),
        isTrue,
      );
      expect(
        identical(applyProgress(m, a, posMs: 1000, durMs: 100 * _min, nowMs: 1), m),
        isTrue,
      );
      // Zaten kayitsiz bitmis film: degisiklik yok.
      expect(
        identical(applyProgress(m, a, posMs: 99 * _min, durMs: 100 * _min, nowMs: 1), m),
        isTrue,
      );
    });

    test('applyProgress: bitince kayit silinir', () {
      final a = _movie('1');
      var m = applyProgress(
        <String, ProgressEntry>{},
        a,
        posMs: 5 * _min,
        durMs: 100 * _min,
        nowMs: 1,
      );
      expect(m, isNotEmpty);
      m = applyProgress(m, a, posMs: 98 * _min, durMs: 100 * _min, nowMs: 2);
      expect(m, isEmpty);
    });

    test('applyProgress: en fazla maxEntries, en eskisi silinir', () {
      var m = <String, ProgressEntry>{};
      for (var i = 0; i < 5; i++) {
        m = applyProgress(
          m,
          _movie('$i'),
          posMs: 5 * _min,
          durMs: 100 * _min,
          nowMs: i,
          maxEntries: 3,
        );
      }
      expect(m.length, 3);
      expect(m.containsKey(_movie('0').key), isFalse);
      expect(m.containsKey(_movie('4').key), isTrue);
    });

    test('resumeStart: biraz geriden baslar, uygun degilse null', () {
      ProgressEntry e(int pos, int dur) => ProgressEntry(
            channel: _movie('1'),
            posMs: pos,
            durMs: dur,
            savedAtMs: 0,
          );
      expect(resumeStart(null), isNull);
      expect(resumeStart(e(60000, 6000000)), const Duration(seconds: 57));
      expect(resumeStart(e(5000, 6000000)), isNull);
      expect(resumeStart(e(99 * _min, 100 * _min)), isNull);
      // 20 sn: 3 sn geri sarma sifirin altina inmez.
      expect(resumeStart(e(20000, 6000000)), const Duration(seconds: 17));
    });

    test('ProgressEntry JSON gidis-donus', () {
      final e = ProgressEntry(
        channel: _movie('9'),
        posMs: 123000,
        durMs: 456000,
        savedAtMs: 7,
      );
      final r = ProgressEntry.fromJson(e.toJson());
      expect(r.channel.url, e.channel.url);
      expect(r.posMs, 123000);
      expect(r.durMs, 456000);
      expect(r.savedAtMs, 7);
      expect(r.fraction, closeTo(0.2697, 0.001));
    });
  });

  group('gizli kategoriler', () {
    test('anahtar ve geri cozme', () {
      final k = hiddenCategoryKey(ContentType.movie, 'Türkiye', 'Aksiyon');
      expect(k, 'movie|Türkiye|Aksiyon');
      final h = parseHiddenKey(k)!;
      expect(h.type, ContentType.movie);
      expect(h.country, 'Türkiye');
      expect(h.group, 'Aksiyon');
    });

    test('grup adinda | olsa da dogru cozulur', () {
      final h = parseHiddenKey(hiddenCategoryKey(ContentType.live, 'TR', 'A|B'))!;
      expect(h.country, 'TR');
      expect(h.group, 'A|B');
    });

    test('bozuk anahtar null', () {
      expect(parseHiddenKey('bozuk'), isNull);
      expect(parseHiddenKey('live|yalniz'), isNull);
      expect(parseHiddenKey('radyo|TR|X'), isNull);
    });
  });

  group('reorderInSlots', () {
    // Sayilar secili bolumun ogeleri (tek), harfler baska bolumun ogeleri.
    final all = ['a', '1', 'b', '2', '3', 'c'];
    bool isNum(String s) => int.tryParse(s) != null;

    test('ilk oge sona tasinir, digerleri yerinde kalir', () {
      expect(reorderInSlots(all, isNum, 0, 3), ['a', '2', 'b', '3', '1', 'c']);
    });

    test('son oge basa tasinir', () {
      expect(reorderInSlots(all, isNum, 2, 0), ['a', '3', 'b', '1', '2', 'c']);
    });

    test('ReorderableListView kurali: asagi tasirken newIndex bir fazladir', () {
      // 1 ogesini 2'nin altina koy: oldIndex 0, newIndex 2.
      expect(reorderInSlots(all, isNum, 0, 2), ['a', '2', 'b', '1', '3', 'c']);
    });

    test('gecersiz indeks listeyi degistirmez', () {
      expect(reorderInSlots(all, isNum, 9, 0), all);
      expect(reorderInSlots(all, isNum, -1, 0), all);
    });

    test('eleman sayisi ve ogeler korunur', () {
      final r = reorderInSlots(all, isNum, 1, 99);
      expect(r.length, all.length);
      expect(r.toSet(), all.toSet());
    });
  });

  group('uyku taymeri', () {
    test('secenekler', () {
      expect(kSleepChoices, [15, 30, 45, 60, 90, 120]);
    });

    test('kalan sure metni yukari yuvarlanir', () {
      expect(formatRemaining(const Duration(minutes: 28, seconds: 1)), '29 dk');
      expect(formatRemaining(const Duration(minutes: 5)), '5 dk');
      expect(formatRemaining(const Duration(seconds: 1)), '1 dk');
      expect(formatRemaining(Duration.zero), '0 dk');
      expect(formatRemaining(const Duration(seconds: -5)), '0 dk');
    });
  });

  group('formatClock', () {
    test('saat varsa h:mm:ss, yoksa mm:ss', () {
      expect(formatClock(const Duration(seconds: 3907)), '1:05:07');
      expect(formatClock(const Duration(seconds: 307)), '05:07');
      expect(formatClock(Duration.zero), '00:00');
      expect(formatClock(const Duration(seconds: -4)), '00:00');
      expect(formatClock(const Duration(hours: 10, minutes: 1, seconds: 1)), '10:01:01');
    });
  });

  group('izlendi isaretleri', () {
    test('ekler, ayni nesneyi dondurur degisiklik yoksa', () {
      const prev = <String>{'a'};
      final n = applyWatched(prev, ['b', 'c'], true);
      expect(n, {'a', 'b', 'c'});
      expect(prev, {'a'}); // eski kume degismez
      expect(identical(applyWatched(n, ['b'], true), n), isTrue);
      expect(identical(applyWatched(n, const [], true), n), isTrue);
    });

    test('kaldirir; olmayan anahtarda ayni nesne', () {
      final prev = <String>{'a', 'b'};
      expect(applyWatched(prev, ['a'], false), {'b'});
      expect(identical(applyWatched(prev, ['z'], false), prev), isTrue);
    });

    test('en yeni sonda; sinir asilinca en eskiler silinir', () {
      var s = <String>{};
      for (var i = 0; i < 5; i++) {
        s = applyWatched(s, ['k$i'], true, max: 3);
      }
      expect(s.toList(), ['k2', 'k3', 'k4']);
      // zaten isaretli olani yeniden isaretlemek hicbir sey degistirmez
      expect(identical(applyWatched(s, ['k2'], true, max: 3), s), isTrue);
      // yeni isaret en eskiyi siler
      s = applyWatched(s, ['k5'], true, max: 3);
      expect(s.toList(), ['k3', 'k4', 'k5']);
    });
  });
}
