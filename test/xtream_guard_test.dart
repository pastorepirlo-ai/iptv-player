import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/country.dart';
import 'package:iptv_player/services/net_guard.dart';
import 'package:iptv_player/services/xtream_api.dart';

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

MockClient _live(List<Map<String, Object?>> streams) => MockClient((r) async {
      final a = r.url.queryParameters['action'];
      if (a == 'get_live_categories') return _json(const []);
      if (a == 'get_live_streams') return _json(streams);
      return http.Response('[]', 200);
    });

void main() {
  group('saglayici yanitindaki kimlik ve uzanti', () {
    test('canli kanal kimligi adrese guvenli yazilir, normal kimlik degismez', () async {
      final api = XtreamApi(server: 'demo.example', username: 'demo', password: 'demo');
      final ch = await http.runWithClient(
        () => api.liveChannels(GeoClassifier()),
        () => _live([
          {'stream_id': '12/../x', 'name': 'A', 'category_id': '1'},
          {'stream_id': 77, 'name': 'B', 'category_id': '1'},
        ]),
      );
      expect(ch[0].url.contains('/../'), isFalse);
      expect(ch[0].url, startsWith('http://demo.example/live/'));
      expect(ch[0].url, endsWith('.ts'));
      expect(ch[1].url, 'http://demo.example/live/demo/demo/77.ts');
      expect(ch[1].altUrl, 'http://demo.example/live/demo/demo/77.m3u8');
    });

    test('film uzantisi: gecersiz uzanti mp4 olur, buyuk harf kucultulur', () async {
      final api = XtreamApi(server: 'demo.example', username: 'demo', password: 'demo');
      const cat = LazyCat(id: '5', type: ContentType.movie, country: 'TR', group: 'x');
      final movies = await http.runWithClient(
        () => api.moviesIn(cat),
        () => MockClient((r) async => _json([
              {'stream_id': 9, 'name': 'M1', 'container_extension': 'mkv?evil=1'},
              {'stream_id': 10, 'name': 'M2', 'container_extension': 'MKV'},
              {'stream_id': 11, 'name': 'M3'},
            ])),
      );
      expect(movies[0].url, endsWith('/9.mp4'));
      expect(movies[1].url, endsWith('/10.mkv'));
      expect(movies[2].url, endsWith('/11.mp4'));
    });

    test('dizi bolumu kimligi ve uzantisi temizlenir', () async {
      final api = XtreamApi(server: 'demo.example', username: 'demo', password: 'demo');
      final eps = await http.runWithClient(
        () => api.seriesEpisodes('3'),
        () => MockClient((r) async => _json({
              'episodes': {
                '1': [
                  {'id': '501', 'episode_num': 1, 'container_extension': 'mp4'},
                  {'id': 'a/b', 'episode_num': 2, 'container_extension': 'x y'},
                ],
              },
            })),
      );
      expect(eps[0].url, endsWith('/501.mp4'));
      expect(eps[1].url.contains('a/b'), isFalse);
      expect(eps[1].url, endsWith('.mp4'));
    });
  });

  group('gorsel adresleri', () {
    test('file:// ve yerel ag gorseli internetteki saglayicidan atilir', () async {
      final api = XtreamApi(server: 'demo.example', username: 'demo', password: 'demo');
      final ch = await http.runWithClient(
        () => api.liveChannels(GeoClassifier()),
        () => _live([
          {'stream_id': 1, 'name': 'A', 'category_id': '1', 'stream_icon': 'file:///C:/x.png'},
          {'stream_id': 2, 'name': 'B', 'category_id': '1', 'stream_icon': 'http://192.168.1.9/l.png'},
          {'stream_id': 3, 'name': 'C', 'category_id': '1', 'stream_icon': 'https://cdn.example.com/l.png'},
        ]),
      );
      expect(ch[0].logo, isNull);
      expect(ch[1].logo, isNull);
      expect(ch[2].logo, 'https://cdn.example.com/l.png');
    });

    test('saglayici yerel agdaysa yerel gorsele izin verilir', () async {
      final api = XtreamApi(server: '192.168.1.5:8080', username: 'demo', password: 'demo');
      final ch = await http.runWithClient(
        () => api.liveChannels(GeoClassifier()),
        () => _live([
          {'stream_id': 2, 'name': 'B', 'category_id': '1', 'stream_icon': 'http://192.168.1.9/l.png'},
        ]),
      );
      expect(ch[0].logo, 'http://192.168.1.9/l.png');
    });
  });

  group('supheli yanitlar', () {
    test('JSON yerine web sayfasi gelirse anlasilir hata verir', () async {
      final api = XtreamApi(server: 'demo.example', username: 'demo', password: 'demo');
      await expectLater(
        http.runWithClient(
          () => api.authenticate(),
          () => MockClient((r) async => http.Response('<html>Giris</html>', 200)),
        ),
        throwsA(isA<NetGuardException>()),
      );
    });

    test('http(s) disindaki sunucu adresi istek atilmadan reddedilir', () async {
      var called = false;
      final api = XtreamApi(server: 'file:///etc', username: 'demo', password: 'demo');
      await expectLater(
        http.runWithClient(
          () => api.authenticate(),
          () => MockClient((r) async {
            called = true;
            return http.Response('{}', 200);
          }),
        ),
        throwsA(isA<NetGuardException>()),
      );
      expect(called, isFalse);
    });

    test('sunucu hata kodu verirse hata atilir', () async {
      final api = XtreamApi(server: 'demo.example', username: 'demo', password: 'demo');
      await expectLater(
        http.runWithClient(
          () => api.authenticate(),
          () => MockClient((r) async => http.Response('', 503)),
        ),
        throwsA(predicate((e) => e.toString().contains('503'))),
      );
    });
  });
}
