import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iptv_player/services/net_guard.dart';
import 'package:iptv_player/services/playlist_fetch.dart';

const _list = '#EXTM3U\n#EXTINF:-1,A\nhttp://a.example/1.ts\n';

Future<String> _get(String url, MockClient c) =>
    http.runWithClient(() => downloadPlaylistText(url, 'UA/1'), () => c);

void main() {
  group('downloadPlaylistText', () {
    test('gecerli liste indirilir ve User-Agent gonderilir', () async {
      final text = await _get('http://list.example/x.m3u', MockClient((r) async {
        expect(r.headers['User-Agent'], 'UA/1');
        return http.Response(_list, 200);
      }));
      expect(text, _list);
    });

    test('web sayfasi donerse liste degil diye reddedilir', () async {
      await expectLater(
        _get('http://list.example/x.m3u',
            MockClient((r) async => http.Response('<html>Giris yapin</html>', 200))),
        throwsA(isA<NetGuardException>()),
      );
    });

    test('M3U olmayan duz metin reddedilir', () async {
      await expectLater(
        _get('http://list.example/x.m3u',
            MockClient((r) async => http.Response('merhaba', 200))),
        throwsA(isA<NetGuardException>()),
      );
    });

    test('HTTP hatasi anlasilir mesajla atilir', () async {
      await expectLater(
        _get('http://list.example/x.m3u', MockClient((r) async => http.Response('', 404))),
        throwsA(predicate((e) => e.toString().contains('404'))),
      );
    });

    test('file:// adresi istek atilmadan reddedilir', () async {
      var called = false;
      await expectLater(
        _get('file:///etc/passwd', MockClient((r) async {
          called = true;
          return http.Response(_list, 200);
        })),
        throwsA(isA<NetGuardException>()),
      );
      expect(called, isFalse);
    });
  });

  group('readPlaylistFile', () {
    test('gecerli dosya okunur, web sayfasi reddedilir', () async {
      final dir = await Directory.systemTemp.createTemp('m3u_guard');
      try {
        final ok = File('${dir.path}/a.m3u')..writeAsStringSync(_list);
        final bad = File('${dir.path}/b.m3u')..writeAsStringSync('<html></html>');
        expect(await readPlaylistFile(ok.path), _list);
        await expectLater(readPlaylistFile(bad.path), throwsA(isA<NetGuardException>()));
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}
