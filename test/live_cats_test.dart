import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/country.dart';
import 'package:iptv_player/services/library_prefs.dart';
import 'package:iptv_player/services/live_cats.dart';
import 'package:iptv_player/services/m3u_parser.dart';
import 'package:iptv_player/services/xtream_api.dart';

Channel _live(
  String name, {
  String? catId,
  String? catName,
  int? catOrder,
  String country = 'Türkiye',
  String group = 'Haber',
}) =>
    Channel(
      name: name,
      url: 'http://demo.example/$name.ts',
      group: group,
      country: country,
      type: ContentType.live,
      catId: catId,
      catName: catName,
      catOrder: catOrder,
    );

void main() {
  group('buildLiveCats', () {
    test('saglayicinin kategori sirasi ve tam adlari korunur', () {
      final cats = buildLiveCats([
        // Kanallar karisik gelir; sira kategori sirasindan cikar.
        _live('a', catId: '30', catName: 'DE ⚡ Sky Sport', catOrder: 2),
        _live('b', catId: '10', catName: 'TR ⚡ Ulusal [ QHD ]', catOrder: 0),
        _live('c', catId: '20', catName: 'TR ⚡ Haber', catOrder: 1),
        _live('d', catId: '10', catName: 'TR ⚡ Ulusal [ QHD ]', catOrder: 0),
      ]);
      expect([for (final c in cats) c.name],
          ['TR ⚡ Ulusal [ QHD ]', 'TR ⚡ Haber', 'DE ⚡ Sky Sport']);
      expect([for (final c in cats) c.count], [2, 1, 1]);
    });

    test('ayni ulkenin kategorileri birlestirilmez, farkli ulkeler karismaz', () {
      // Eski siniflandirma bunlari "Diger" altinda toplardi.
      final cats = buildLiveCats([
        _live('a',
            catId: '1',
            catName: 'SP ⚡ Sport 4K and RAW',
            catOrder: 0,
            country: kOther,
            group: 'SP ⚡ Sport 4K and RAW'),
        _live('b',
            catId: '2',
            catName: 'EU ⚡ World Sport',
            catOrder: 1,
            country: kOther,
            group: 'EU ⚡ World Sport'),
      ]);
      expect(cats.length, 2);
      expect(cats.first.name, 'SP ⚡ Sport 4K and RAW');
    });

    test('ayni adli iki kategori kategori numarasiyla ayri kalir', () {
      final cats = buildLiveCats([
        _live('a', catId: '1', catName: 'Sport', catOrder: 0),
        _live('b', catId: '2', catName: 'Sport', catOrder: 1),
      ]);
      expect(cats.length, 2);
      expect(cats[0].key, isNot(cats[1].key));
    });

    test('sirasi bilinmeyen kanallar sona, ilk goruldukleri sirayla gider', () {
      final cats = buildLiveCats([
        _live('x', group: 'Eski A'),
        _live('a', catId: '5', catName: 'Yeni', catOrder: 0),
        _live('y', group: 'Eski B'),
      ]);
      expect(cats.first.name, 'Yeni');
      expect(cats.length, 3);
      expect(cats[1].name, 'Türkiye · Eski A');
      expect(cats[2].name, 'Türkiye · Eski B');
    });

    test('eski onbellekteki kanal: ulke Diger ise yalniz grup adi gorunur', () {
      final c = _live('x', country: kOther, group: 'Spor');
      expect(liveCatName(c), 'Spor');
      expect(liveCatKey(c), 'g:$kOther|Spor');
    });

    test('bos liste bos doner', () {
      expect(buildLiveCats(const []), isEmpty);
    });
  });

  group('etiketler', () {
    test('canlida saglayici kategorisi, filmde ulke ve grup', () {
      final live = _live('a', catName: 'TR ⚡ Haber', catId: '1', catOrder: 0);
      expect(groupLabel(live), 'TR ⚡ Haber');
      expect(placeLabel(live), 'TR ⚡ Haber');
      const movie = Channel(
        name: 'F',
        url: 'http://demo.example/f.mp4',
        group: 'Aksiyon',
        country: 'Türkiye',
        type: ContentType.movie,
      );
      expect(groupLabel(movie), 'Aksiyon');
      expect(placeLabel(movie), 'Türkiye · Aksiyon');
    });
  });

  group('Channel JSON', () {
    test('kategori alanlari gidip gelir', () {
      final c = _live('a', catId: '7', catName: 'TR ⚡ Spor+', catOrder: 9);
      final r = Channel.fromJson(
          jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
      expect(r.catId, '7');
      expect(r.catName, 'TR ⚡ Spor+');
      expect(r.catOrder, 9);
    });

    test('eski onbellek (kategori alani yok) bozulmadan okunur', () {
      final r = Channel.fromJson({
        'n': 'A',
        'u': 'http://demo.example/a.ts',
        'g': 'Haber',
        'c': 'Türkiye',
        't': 'live',
      });
      expect(r.catId, isNull);
      expect(r.catName, isNull);
      expect(r.catOrder, isNull);
    });
  });

  group('gizli kategori anahtari', () {
    test('saglayici kategorisi ayri bir anahtar turudur', () {
      final k = hiddenCategoryKey(ContentType.live, 'sentinel', 'TR ⚡ Haber');
      final h = parseHiddenKey(k)!;
      expect(h.type, ContentType.live);
      expect(h.country, 'sentinel');
      expect(h.group, 'TR ⚡ Haber');
    });
  });

  group('M3U', () {
    test('canli kanalda ham grup adi ve ilk gorulme sirasi tutulur', () {
      const text = '''#EXTM3U
#EXTINF:-1 group-title="TR | Haber",A
http://demo.example/a.ts
#EXTINF:-1 group-title="DE | Sky",B
http://demo.example/b.ts
#EXTINF:-1 group-title="TR | Haber",C
http://demo.example/c.ts
#EXTINF:-1,D
http://demo.example/d.ts
''';
      final ch = parseM3u(text).channels;
      expect(ch[0].catName, 'TR | Haber');
      expect(ch[2].catName, 'TR | Haber');
      expect(ch[0].catOrder, 0);
      expect(ch[1].catOrder, 1);
      expect(ch[2].catOrder, 0);
      expect(ch[3].catName, kLiveOtherCat);
      expect(ch[3].catOrder, 2);
      final cats = buildLiveCats(ch);
      expect([for (final c in cats) c.name],
          ['TR | Haber', 'DE | Sky', kLiveOtherCat]);
      expect(cats.first.count, 2);
    });

    test('film kaydinda canli kategori alani yoktur', () {
      const text = '''#EXTM3U
#EXTINF:-1 group-title="Filmler",Bir Film (2020)
http://demo.example/movie/1.mkv
''';
      final ch = parseM3u(text).channels;
      expect(ch.single.type, ContentType.movie);
      expect(ch.single.catName, isNull);
    });
  });

  group('Xtream canli kanallar', () {
    test('kategori sirasi get_live_categories sirasidir', () async {
      Future<http.Response> handler(http.Request req) async {
        final action = req.url.queryParameters['action'];
        if (action == 'get_live_categories') {
          return http.Response(
            jsonEncode([
              {'category_id': '9', 'category_name': 'TR ⚡ Ulusal [ QHD ]'},
              {'category_id': '3', 'category_name': 'SP ⚡ Sport 4K and RAW'},
              {'category_id': '5', 'category_name': 'DE ⚡ Sky Sport'},
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (action == 'get_live_streams') {
          return http.Response(
            jsonEncode([
              {'stream_id': 1, 'name': 'DE: Sky 1', 'category_id': '5'},
              {'stream_id': 2, 'name': 'TR: TRT 1', 'category_id': '9'},
              {'stream_id': 3, 'name': 'Sport A', 'category_id': '3'},
              {'stream_id': 4, 'name': 'Bilinmeyen', 'category_id': '77'},
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('[]', 200);
      }

      final api = XtreamApi(
        server: 'demo.example',
        username: 'demo',
        password: 'demo',
      );
      final ch = await http.runWithClient(
        () => api.liveChannels(GeoClassifier()),
        () => MockClient(handler),
      );
      final cats = buildLiveCats(ch);
      expect([for (final c in cats) c.name], [
        'TR ⚡ Ulusal [ QHD ]',
        'SP ⚡ Sport 4K and RAW',
        'DE ⚡ Sky Sport',
        kLiveOtherCat,
      ]);
      // "SP" ve "EU" gibi bilinmeyen onekler artik "Diger" altinda kaybolmaz.
      expect(cats[1].count, 1);
      expect(ch.firstWhere((c) => c.name == 'Sport A').catId, '3');
    });
  });
}
