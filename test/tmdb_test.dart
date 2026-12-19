import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iptv_player/services/item_info.dart';
import 'package:iptv_player/services/tmdb.dart';

// Butun anahtarlar uydurmadir.
const _v3Key = 'fake-v3-key-0123456789abcdef0123';
final _v4Key = 'fake-v4-token-${'x' * 60}';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  group('titleCandidates', () {
    test('on ek, yil ve kalite etiketi temizlenir', () {
      final c = titleCandidates('TR - Kurtlar Vadisi (2003) 4K', maxYear: 2027);
      expect(c.first.title, 'Kurtlar Vadisi');
      expect(c.first.year, '2003');
      expect(c.first.strict, isTrue);
      expect(c[1].title, 'TR - Kurtlar Vadisi');
      expect(c[1].strict, isFalse);
    });

    test('koseli parantez etiketi ve kalite', () {
      final c = titleCandidates('[TR] Inception FHD', maxYear: 2027);
      expect(c.length, 1);
      expect(c.single.title, 'Inception');
      expect(c.single.year, isNull);
      expect(c.single.strict, isFalse);
    });

    test('noktali dosya adi', () {
      final c = titleCandidates('Inception.2010.1080p', maxYear: 2027);
      expect(c.single.title, 'Inception');
      expect(c.single.year, '2010');
      final d = titleCandidates('Movie.Name.2020.WEB-DL', maxYear: 2027);
      expect(d.single.title, 'Movie Name');
      expect(d.single.year, '2020');
    });

    test('basligin parcasi olan sayi yil sayilmaz', () {
      final a = titleCandidates('Blade Runner 2049', maxYear: 2027);
      expect(a.single.title, 'Blade Runner 2049');
      expect(a.single.year, isNull);
      final b = titleCandidates('2012', maxYear: 2027);
      expect(b.single.title, '2012');
      expect(b.single.year, isNull);
      final c = titleCandidates('1917 (2019)', maxYear: 2027);
      expect(c.single.title, '1917');
      expect(c.single.year, '2019');
    });

    test('4 harfli on ek (NCIS) silinmez', () {
      final c = titleCandidates('NCIS - Los Angeles', maxYear: 2027);
      expect(c.length, 1);
      expect(c.single.title, 'NCIS - Los Angeles');
      expect(c.single.strict, isFalse);
    });

    test('FBI: Most Wanted: once siki aday, sonra tam ad', () {
      final c = titleCandidates('FBI: Most Wanted', maxYear: 2027);
      expect(c.map((e) => e.title).toList(), ['Most Wanted', 'FBI: Most Wanted']);
      expect(c[0].strict, isTrue);
      expect(c[1].strict, isFalse);
    });

    test('boru isaretli on ek', () {
      final c = titleCandidates('|TR| Dark', maxYear: 2027);
      expect(c.first.title, 'Dark');
      expect(c.first.strict, isTrue);
    });

    test('yil ipucu yalnizca 4 haneli sayi ise kullanilir', () {
      expect(titleCandidates('Film', yearHint: '2018').single.year, '2018');
      expect(titleCandidates('Film', yearHint: 'abc').single.year, isNull);
      expect(titleCandidates('Film (2020)', yearHint: '2018').single.year, '2020');
    });

    test('bos ad', () {
      expect(titleCandidates('   '), isEmpty);
      expect(titleCandidates(''), isEmpty);
    });
  });

  group('pickBestResult', () {
    final results = [
      {'id': 1, 'title': 'Inception: Making Of', 'original_title': 'Inception: Making Of'},
      {'id': 2, 'title': 'Inception', 'original_title': 'Inception'},
    ];

    test('birebir eslesen, ilk sonuc olmasa da secilir', () {
      expect(pickBestResult(results, 'Inception', tv: false)!['id'], 2);
      expect(pickBestResult(results, 'inception', tv: false, strict: true)!['id'], 2);
    });

    test('siki modda birebir yoksa null', () {
      expect(pickBestResult(results, 'Incep', tv: false, strict: true), isNull);
    });

    test('gevsek modda ad icerme kabul edilir', () {
      final r = [
        {'id': 5, 'title': 'Inception: Director Cut'},
      ];
      expect(pickBestResult(r, 'Inception', tv: false)!['id'], 5);
    });

    test('cok kisa adlar icerme ile eslesmez', () {
      final r = [
        {'id': 7, 'title': 'Cup'},
      ];
      expect(pickBestResult(r, 'Up', tv: false), isNull);
    });

    test('dizilerde name alani kullanilir', () {
      final r = [
        {'id': 9, 'name': 'Dark', 'original_name': 'Dark'},
      ];
      expect(pickBestResult(r, 'Dark', tv: true)!['id'], 9);
      expect(pickBestResult(r, 'Dark', tv: false), isNull);
    });

    test('bos ya da bozuk sonuc', () {
      expect(pickBestResult(null, 'x', tv: false), isNull);
      expect(pickBestResult([], 'x', tv: false), isNull);
      expect(pickBestResult('x', 'x', tv: false), isNull);
      expect(pickBestResult(results, '', tv: false), isNull);
    });
  });

  group('parseTmdbDetails', () {
    test('film', () {
      final i = parseTmdbDetails({
        'overview': 'Rüya içinde rüya.',
        'genres': [
          {'id': 1, 'name': 'Aksiyon'},
          {'id': 2, 'name': 'Bilim Kurgu'},
        ],
        'runtime': 148,
        'release_date': '2010-07-15',
        'vote_average': 8.37,
        'poster_path': '/abc.jpg',
        'credits': {
          'cast': [
            {'name': 'A'},
            {'name': 'B'},
          ],
          'crew': [
            {'job': 'Producer', 'name': 'P'},
            {'job': 'Director', 'name': 'D'},
          ],
        },
      }, tv: false)!;
      expect(i.plot, 'Rüya içinde rüya.');
      expect(i.genre, 'Aksiyon, Bilim Kurgu');
      expect(i.duration, '148 dk');
      expect(i.year, '2010');
      expect(i.rating, '8.4');
      expect(i.poster, 'https://image.tmdb.org/t/p/w342/abc.jpg');
      expect(i.cast, 'A, B');
      expect(i.director, 'D');
    });

    test('dizi', () {
      final i = parseTmdbDetails({
        'overview': 'Dizi konusu',
        'first_air_date': '2016-07-15',
        'episode_run_time': [50, 45],
        'created_by': [
          {'name': 'Kardeşler'},
        ],
        'genres': [
          {'name': 'Dizi'},
        ],
        'vote_average': 0,
      }, tv: true)!;
      expect(i.year, '2016');
      expect(i.duration, '50 dk');
      expect(i.director, 'Kardeşler');
      expect(i.rating, isNull);
    });

    test('bos ve bozuk yanitlar null', () {
      expect(parseTmdbDetails(null, tv: false), isNull);
      expect(parseTmdbDetails('x', tv: false), isNull);
      expect(parseTmdbDetails({}, tv: false), isNull);
      expect(parseTmdbDetails({'overview': '  '}, tv: false), isNull);
    });
  });

  group('mergeInfo', () {
    test('birincil alanlar korunur, eksikler doldurulur', () {
      final m = mergeInfo(
        const ItemInfo(plot: 'Kendi konu', year: '2019'),
        const ItemInfo(plot: 'TMDb konu', genre: 'Dram', year: '2020'),
      )!;
      expect(m.plot, 'Kendi konu');
      expect(m.year, '2019');
      expect(m.genre, 'Dram');
    });

    test('puan 0 ise yedekten alinir', () {
      final m = mergeInfo(
        const ItemInfo(rating: '0'),
        const ItemInfo(rating: '7.5'),
      )!;
      expect(m.rating, '7.5');
    });

    test('null durumlari', () {
      expect(mergeInfo(null, null), isNull);
      const a = ItemInfo(plot: 'a');
      expect(identical(mergeInfo(a, null), a), isTrue);
      expect(identical(mergeInfo(null, a), a), isTrue);
    });
  });

  group('TmdbClient', () {
    test('v3 anahtari api_key olarak, uzun belirtec Authorization basligi olarak gider', () async {
      http.Request? short;
      http.Request? long;
      await TmdbClient(_v3Key, client: MockClient((r) async {
        short = r;
        return _json({'images': {}});
      })).check();
      await TmdbClient(_v4Key, client: MockClient((r) async {
        long = r;
        return _json({'images': {}});
      })).check();

      expect(short!.url.queryParameters['api_key'], _v3Key);
      expect(short!.headers.containsKey('Authorization'), isFalse);
      expect(short!.url.host, 'api.themoviedb.org');
      expect(short!.url.scheme, 'https');

      expect(long!.url.queryParameters.containsKey('api_key'), isFalse);
      expect(long!.headers['Authorization'], 'Bearer $_v4Key');
      expect(long!.url.toString().contains(_v4Key), isFalse);
    });

    test('401 anahtar gecersiz; mesajda anahtar yok', () async {
      final c = TmdbClient(_v3Key, client: MockClient((r) async => _json({}, 401)));
      try {
        await c.check();
        fail('hata beklenirdi');
      } on TmdbException catch (e) {
        expect(e.message, 'Anahtar geçersiz');
        expect(e.toString().contains(_v3Key), isFalse);
      }
    });

    test('ag hatasinda mesaj istek adresini (anahtari) icermez', () async {
      final c = TmdbClient(_v3Key, client: MockClient((r) async {
        throw http.ClientException(
          'Connection failed',
          Uri.parse('https://api.themoviedb.org/3/x?api_key=$_v3Key'),
        );
      }));
      try {
        await c.movie('Inception');
        fail('hata beklenirdi');
      } on TmdbException catch (e) {
        expect(e.message.contains(_v3Key), isFalse);
        expect(e.message.contains('api_key'), isFalse);
      }
    });

    test('film: arama + ayrinti, Turkce konu', () async {
      final seen = <String>[];
      final c = TmdbClient(_v3Key, client: MockClient((r) async {
        seen.add(r.url.path);
        if (r.url.path == '/3/search/movie') {
          return _json({
            'results': [
              {'id': 27205, 'title': 'Inception', 'original_title': 'Inception'},
            ],
          });
        }
        expect(r.url.path, '/3/movie/27205');
        expect(r.url.queryParameters['language'], 'tr-TR');
        expect(r.url.queryParameters['append_to_response'], 'credits');
        return _json({
          'overview': 'Türkçe konu',
          'genres': [
            {'name': 'Aksiyon'},
          ],
          'runtime': 148,
          'release_date': '2010-07-15',
        });
      }));
      final i = await c.movie('TR - Inception (2010) 4K');
      expect(i!.plot, 'Türkçe konu');
      expect(i.genre, 'Aksiyon');
      expect(seen, ['/3/search/movie', '/3/movie/27205']);
    });

    test('Turkce konu yoksa Ingilizcesi alinir', () async {
      final langs = <String?>[];
      final c = TmdbClient(_v3Key, client: MockClient((r) async {
        if (r.url.path == '/3/search/movie') {
          return _json({
            'results': [
              {'id': 1, 'title': 'Film'},
            ],
          });
        }
        langs.add(r.url.queryParameters['language']);
        return _json({
          'overview': r.url.queryParameters['language'] == 'en-US' ? 'English plot' : '',
          'release_date': '2001-01-01',
        });
      }));
      final i = await c.movie('Film');
      expect(i!.plot, 'English plot');
      expect(i.year, '2001');
      expect(langs, ['tr-TR', 'en-US']);
    });

    test('yilli arama sonuc vermezse yilsiz yeniden denenir', () async {
      final queries = <Map<String, String>>[];
      final c = TmdbClient(_v3Key, client: MockClient((r) async {
        if (r.url.path == '/3/search/movie') {
          queries.add(r.url.queryParameters);
          final hasYear = r.url.queryParameters.containsKey('year');
          return _json({
            'results': hasYear
                ? []
                : [
                    {'id': 3, 'title': 'Film'},
                  ],
          });
        }
        return _json({'overview': 'Konu'});
      }));
      final i = await c.movie('Film (2018)');
      expect(i!.plot, 'Konu');
      expect(queries.length, 2);
      expect(queries[0]['year'], '2018');
      expect(queries[1].containsKey('year'), isFalse);
    });

    test('dizi: siki aday eslesmezse tam adla yeniden aranir', () async {
      final searched = <String>[];
      final c = TmdbClient(_v3Key, client: MockClient((r) async {
        if (r.url.path == '/3/search/tv') {
          searched.add(r.url.queryParameters['query']!);
          return _json({
            'results': [
              {'id': 9, 'name': 'FBI: Most Wanted'},
            ],
          });
        }
        expect(r.url.path, '/3/tv/9');
        return _json({'overview': 'FBI konu', 'first_air_date': '2020-01-07'});
      }));
      final i = await c.tv('FBI: Most Wanted');
      expect(i!.plot, 'FBI konu');
      expect(searched, ['Most Wanted', 'FBI: Most Wanted']);
    });

    test('uygun sonuc yoksa null (yanlis konu gosterilmez)', () async {
      final c = TmdbClient(_v3Key, client: MockClient((r) async {
        return _json({
          'results': [
            {'id': 4, 'title': 'Tamamen Baska Bir Film'},
          ],
        });
      }));
      expect(await c.movie('Inception'), isNull);
    });
  });
}
