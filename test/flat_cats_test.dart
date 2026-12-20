import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/country.dart';
import 'package:iptv_player/services/library_prefs.dart';
import 'package:iptv_player/services/live_cats.dart';
import 'package:iptv_player/services/xtream_api.dart';

LazyCat _lc(String id, int order, {String name = '', String group = 'g'}) =>
    LazyCat(
      id: id,
      type: ContentType.movie,
      country: 'Türkiye',
      group: group,
      name: name,
      order: order,
    );

http.Response _json(Object body) => http.Response(jsonEncode(body), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  group('Tüm filmler / Tüm diziler: sumCatCounts ve bulkApplyDue', () {
    test('adetlerin toplami', () {
      expect(sumCatCounts(const [LiveCat('a', 'A', 3), LiveCat('b', 'B', 0), LiveCat('c', 'C', 7)]), 10);
    });

    test('biri bile bilinmiyorsa ya da liste bossa null', () {
      expect(sumCatCounts(const [LiveCat('a', 'A', 3), LiveCat('b', 'B', null)]), isNull);
      expect(sumCatCounts(const <LiveCat>[]), isNull);
    });

    test('sunucu sayilari varsa yuklenmemis kategoriler de toplama girer', () {
      final cats = [_lc('1', 0, name: 'A'), _lc('2', 1, name: 'B'), _lc('3', 2, name: 'C')];
      final out = buildLazyFlatCats(
        cats,
        loaded: const {},
        counts: const {},
        hidden: (_) => false,
        totals: const {'1': 100, '2': 250, '3': 5},
      );
      expect(sumCatCounts(out), 355);
    });

    test('gizli kategori toplama girmez', () {
      final cats = [_lc('1', 0, name: 'A'), _lc('2', 1, name: 'B')];
      final out = buildLazyFlatCats(
        cats,
        loaded: const {},
        counts: const {},
        hidden: (c) => c.id == '2',
        totals: const {'1': 100, '2': 250},
      );
      expect(sumCatCounts(out), 100);
    });

    test('sunucu sayisi yoksa yuklenmemisler bilinmez: toplam yok', () {
      final cats = [_lc('1', 0, name: 'A'), _lc('2', 1, name: 'B')];
      final out = buildLazyFlatCats(
        cats,
        loaded: const {'movie:1'},
        counts: const {'id:1': 4},
        hidden: (_) => false,
      );
      expect(sumCatCounts(out), isNull);
    });

    test('tek kategoride liste hemen yenilenir', () {
      final t = DateTime(2026, 12, 20, 10);
      expect(bulkApplyDue(bulk: false, stillLoading: true, now: t, last: t), isTrue);
    });

    test('toplu yuklemede en gec 2 saniyede bir yenilenir', () {
      final t = DateTime(2026, 12, 20, 10);
      expect(
        bulkApplyDue(
            bulk: true, stillLoading: true, now: t.add(const Duration(milliseconds: 1999)), last: t),
        isFalse,
      );
      expect(
        bulkApplyDue(
            bulk: true, stillLoading: true, now: t.add(const Duration(seconds: 2)), last: t),
        isTrue,
      );
    });

    test('toplu yukleme bitince son kategoride hemen yenilenir', () {
      final t = DateTime(2026, 12, 20, 10);
      expect(bulkApplyDue(bulk: true, stillLoading: false, now: t, last: t), isTrue);
    });
  });

  group('buildLazyFlatCats', () {
    test('saglayici sirasi ve tam adlar, ulkeye bolunmez', () {
      final cats = [
        _lc('9', 2, name: 'TR/Film ⚡ Komedi'),
        _lc('3', 0, name: 'Günlük ⚡ Pazartesi'),
        _lc('5', 1, name: 'TR/Film ⚡ Aksiyon'),
      ];
      final out = buildLazyFlatCats(cats,
          loaded: {}, counts: {}, hidden: (_) => false);
      expect([for (final e in out) e.name],
          ['Günlük ⚡ Pazartesi', 'TR/Film ⚡ Aksiyon', 'TR/Film ⚡ Komedi']);
      expect([for (final e in out) e.key], ['id:3', 'id:5', 'id:9']);
    });

    test('sayi yalniz yuklenen kategoride bilinir, yuklenen bos kategori 0', () {
      final a = _lc('1', 0, name: 'A');
      final b = _lc('2', 1, name: 'B');
      final c = _lc('3', 2, name: 'C');
      final out = buildLazyFlatCats([a, b, c],
          loaded: {a.key, b.key}, counts: {'id:1': 40}, hidden: (_) => false);
      expect([for (final e in out) e.count], [40, 0, null]);
    });

    test('sunucudan sayilan adet varsa herkes icin gosterilir, yuklenmis olsa da', () {
      final a = _lc('1', 0, name: 'A');
      final b = _lc('2', 1, name: 'B');
      final c = _lc('3', 2, name: 'C');
      final out = buildLazyFlatCats([a, b, c],
          loaded: {a.key},
          counts: {'id:1': 7},
          hidden: (_) => false,
          totals: {'1': 2137, '2': 50});
      // A yuklu ama sunucu sayisi tercih edilir; C sayimda yok -> 0.
      expect([for (final e in out) e.count], [2137, 50, 0]);
    });

    test('sayimda olmayan ama yuklenmis kategori kesin adedi gosterir', () {
      final a = _lc('1', 0, name: 'A');
      final out = buildLazyFlatCats([a],
          loaded: {a.key},
          counts: {'id:1': 7},
          hidden: (_) => false,
          totals: {'9': 1});
      expect(out.single.count, 7);
    });

    test('gizli kategori listede olmaz', () {
      final a = _lc('1', 0, name: 'A');
      final b = _lc('2', 1, name: 'B');
      final out = buildLazyFlatCats([a, b],
          loaded: {}, counts: {}, hidden: (c) => c.id == '1');
      expect([for (final e in out) e.name], ['B']);
    });

    test('ad bossa gruba duser', () {
      final out = buildLazyFlatCats([_lc('1', 0, group: 'Netflix')],
          loaded: {}, counts: {}, hidden: (_) => false);
      expect(out.single.name, 'Netflix');
    });

    test('LazyCat.flatKey, o kategoriden gelen icerigin anahtariyla ayni', () {
      final lc = _lc('42', 0, name: 'X');
      final ch = Channel(
        name: 'f',
        url: 'u',
        group: 'g',
        type: ContentType.movie,
        catId: lc.id,
      );
      expect(liveCatKey(ch), lc.flatKey);
    });
  });

  group('Xtream film ve dizi kategorileri', () {
    final api = XtreamApi(server: 'demo.example', username: 'demo', password: 'demo');

    test('kategori adi ve saglayici sirasi korunur', () async {
      final cats = await http.runWithClient(
        () => api.movieCategories(GeoClassifier()),
        () => MockClient((r) async => _json([
              {'category_id': '30', 'category_name': ' Günlük ⚡ Pazartesi '},
              {'category_id': '4', 'category_name': 'TR/Film ⚡ Short Filmler'},
              {'category_id': '17', 'category_name': 'TR/Film ⚡ 4K HDR Filmler'},
            ])),
      );
      expect([for (final c in cats) c.id], ['30', '4', '17']);
      expect([for (final c in cats) c.order], [0, 1, 2]);
      expect(cats[0].name, 'Günlük ⚡ Pazartesi');
      expect(cats[0].title, 'Günlük ⚡ Pazartesi');
    });

    test('film: kategori kimligi, adi, sirasi ve eklenme zamani islenir', () async {
      final cat = _lc('5', 7, name: 'TR/Film ⚡ Aksiyon');
      final movies = await http.runWithClient(
        () => api.moviesIn(cat),
        () => MockClient((r) async => _json([
              {'stream_id': 1, 'name': 'A', 'added': '1700000000'},
              {'stream_id': 2, 'name': 'B', 'added': 'x'},
              {'stream_id': 3, 'name': 'C'},
            ])),
      );
      expect(movies[0].catId, '5');
      expect(movies[0].catName, 'TR/Film ⚡ Aksiyon');
      expect(movies[0].catOrder, 7);
      expect(movies[0].added, 1700000000);
      expect(movies[1].added, isNull);
      expect(movies[2].added, isNull);
      expect(liveCatKey(movies[0]), cat.flatKey);
    });

    test('dizi: eklenme zamani last_modified alanindan gelir', () async {
      final cat = LazyCat(
        id: '8',
        type: ContentType.series,
        country: 'Türkiye',
        group: 'g',
        name: 'TR/Dizi ⚡ Netflix',
        order: 1,
      );
      final list = await http.runWithClient(
        () => api.seriesIn(cat),
        () => MockClient((r) async => _json([
              {'series_id': 11, 'name': 'S1', 'last_modified': '1710000000'},
              {'series_id': 12, 'name': 'S2'},
            ])),
      );
      expect(list[0].added, 1710000000);
      expect(list[1].added, isNull);
      expect(list[0].catName, 'TR/Dizi ⚡ Netflix');
    });

    test('categoryCounts: tum listeyi akitip kategori basina sayar', () async {
      final body = jsonEncode([
        {'stream_id': 1, 'name': 'Ürün ⚡', 'category_id': '5'},
        {'stream_id': 2, 'name': 'B', 'category_id': '5'},
        {'stream_id': 3, 'name': 'C', 'category_id': 12},
        {'stream_id': 4, 'name': 'D', 'category_id': null},
        {'stream_id': 5, 'name': 'E', 'category_ids': [5]},
      ]);
      final counts = await http.runWithClient(
        () => api.categoryCounts(ContentType.movie),
        () => MockClient((r) async {
          expect(r.url.queryParameters['action'], 'get_vod_streams');
          expect(r.url.queryParameters.containsKey('category_id'), isFalse);
          return http.Response.bytes(utf8.encode(body), 200);
        }),
      );
      expect(counts, {'5': 2, '12': 1});
    });

    test('categoryCounts: dizi icin get_series istenir', () async {
      String? action;
      await http.runWithClient(
        () => api.categoryCounts(ContentType.series),
        () => MockClient((r) async {
          action = r.url.queryParameters['action'];
          return _json([
            {'series_id': 1, 'category_id': '3'}
          ]);
        }),
      );
      expect(action, 'get_series');
    });

    test('categoryCounts: web sayfasi, hata kodu ve bos yanit hata verir', () async {
      Future<void> run(http.Response r) => http.runWithClient(
            () => api.categoryCounts(ContentType.movie),
            () => MockClient((_) async => r),
          );
      await expectLater(
          run(http.Response('<html><body>Giris</body></html>', 200)), throwsException);
      await expectLater(run(http.Response('x', 503)), throwsException);
      await expectLater(run(http.Response('[]', 200)), throwsException);
    });

    test('Channel JSON gidis donus: added korunur, eski kayitta null', () {
      const c = Channel(name: 'n', url: 'u', group: 'g', added: 123);
      expect(Channel.fromJson(c.toJson()).added, 123);
      final old = Map<String, dynamic>.from(c.toJson())..remove('ad');
      expect(Channel.fromJson(old).added, isNull);
    });
  });

  group('hasUnfinished (DEVAM EDIYOR rozeti)', () {
    ProgressEntry e(Channel c, {int pos = 60000, int dur = 600000}) =>
        ProgressEntry(channel: c, posMs: pos, durMs: dur, savedAtMs: 1);

    const movie = Channel(
        name: 'Matrix', url: 'http://x/m.mkv', group: 'g', type: ContentType.movie);
    const series = Channel(
        name: 'Dizi A', url: '', seriesId: '5', group: 'g', type: ContentType.series);
    const ep = Channel(
        name: 'Dizi A  S01E02',
        url: 'http://x/e.mkv',
        group: 'g',
        type: ContentType.series);

    test('film: kayit varsa true, yoksa false', () {
      expect(hasUnfinished(movie, [e(movie)]), isTrue);
      expect(hasUnfinished(movie, const []), isFalse);
    });

    test('dizi: herhangi bir bolumun kaydi yeter', () {
      expect(hasUnfinished(series, [e(ep)]), isTrue);
    });

    test('baska dizinin bolumu sayilmaz', () {
      const other = Channel(
          name: 'Dizi AB  S01E01', url: 'u2', group: 'g', type: ContentType.series);
      // "Dizi A  S" oneki "Dizi AB  S01E01" ile eslesmemeli.
      expect(hasUnfinished(series, [e(other)]), isFalse);
    });

    test('cok az ya da bitmis izleme sayilmaz', () {
      expect(hasUnfinished(movie, [e(movie, pos: 5000)]), isFalse);
      expect(hasUnfinished(movie, [e(movie, pos: 590000)]), isFalse);
    });
  });
}
