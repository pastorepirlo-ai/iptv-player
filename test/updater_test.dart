import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iptv_player/services/updater.dart';

const _repo = 'pastorepirlo-ai/iptv-player';

String _hex(List<int> b) => sha256.convert(b).toString();

Map<String, Object?> _asset(String tag, String name, List<int> bytes,
        {String? url, String? digest}) =>
    {
      'name': name,
      'size': bytes.length,
      'browser_download_url':
          url ?? 'https://github.com/$_repo/releases/download/$tag/$name',
      'digest': digest ?? 'sha256:${_hex(bytes)}',
    };

Map<String, Object?> _release(
  String tag,
  List<Map<String, Object?>> assets, {
  bool draft = false,
  bool prerelease = false,
}) =>
    {
      'tag_name': tag,
      'draft': draft,
      'prerelease': prerelease,
      'body': 'notlar',
      'assets': assets,
    };

void main() {
  final zip = utf8.encode('windows paket icerigi');
  final apk = utf8.encode('android paket icerigi');

  group('parseRelease', () {
    test('gecerli kaydi okur, SHA-256 kucuk harfe cevrilir', () {
      final r = parseRelease(_release('v0.3.0', [
        _asset('v0.3.0', 'iptv-windows.zip', zip,
            digest: 'sha256:${_hex(zip).toUpperCase()}'),
      ]))!;
      expect(r.version, '0.3.0');
      expect(r.tag, 'v0.3.0');
      expect(r.assets.single.sha256, _hex(zip));
      expect(r.notes, 'notlar');
    });

    test('taslak ve on surum yok sayilir', () {
      expect(parseRelease(_release('v1.0.0', [], draft: true)), isNull);
      expect(parseRelease(_release('v1.0.0', [], prerelease: true)), isNull);
    });

    test('surum bicimine uymayan etiket yok sayilir', () {
      expect(parseRelease(_release('latest', [])), isNull);
      expect(parseRelease(_release('v1.2', [])), isNull);
      expect(parseRelease(_release('v1.2.3-beta', [])), isNull);
    });

    test('yapi bozuksa hata verir', () {
      expect(() => parseRelease('metin'), throwsA(isA<UpdateException>()));
      expect(() => parseRelease({'x': 1}), throwsA(isA<UpdateException>()));
    });

    test('baska siteye ait adres olan dosya atlanir', () {
      final r = parseRelease(_release('v0.3.0', [
        _asset('v0.3.0', 'iptv-windows.zip', zip,
            url: 'https://evil.example/iptv-windows.zip'),
      ]))!;
      expect(r.assets, isEmpty);
    });

    test('baska depoya ya da baska etikete ait adres atlanir', () {
      final r = parseRelease(_release('v0.3.0', [
        _asset('v0.3.0', 'a.zip', zip,
            url: 'https://github.com/baska/depo/releases/download/v0.3.0/a.zip'),
        _asset('v0.3.0', 'b.zip', zip,
            url: 'https://github.com/$_repo/releases/download/v0.1.0/b.zip'),
        _asset('v0.3.0', 'c.zip', zip,
            url: 'http://github.com/$_repo/releases/download/v0.3.0/c.zip'),
      ]))!;
      expect(r.assets, isEmpty);
    });

    test('yol gecen dosya adi atlanir', () {
      final r = parseRelease(_release('v0.3.0', [
        _asset('v0.3.0', '../x.apk', apk),
        _asset('v0.3.0', 'a/b.apk', apk),
      ]))!;
      expect(r.assets, isEmpty);
    });

    test('bozuk digest null olur (kurulum sonra reddedilir)', () {
      final r = parseRelease(_release('v0.3.0', [
        _asset('v0.3.0', 'iptv-windows.zip', zip, digest: 'md5:abc'),
      ]))!;
      expect(r.assets.single.sha256, isNull);
    });
  });

  group('pickAsset ve ABI', () {
    final r = parseRelease(_release('v0.3.0', [
      _asset('v0.3.0', 'iptv-windows.zip', zip),
      _asset('v0.3.0', 'app-arm64-v8a-release.apk', apk),
      _asset('v0.3.0', 'app-armeabi-v7a-release.apk', apk),
    ]))!;

    test('Windows icin zip secilir', () {
      expect(pickAsset(r, UpdatePlatform.windows)!.name, 'iptv-windows.zip');
    });

    test('Android icin ABI ye uygun APK secilir', () {
      expect(
        pickAsset(r, UpdatePlatform.android, androidAbi: 'arm64-v8a')!.name,
        'app-arm64-v8a-release.apk',
      );
      expect(
        pickAsset(r, UpdatePlatform.android, androidAbi: 'armeabi-v7a')!.name,
        'app-armeabi-v7a-release.apk',
      );
    });

    test('paket yoksa ya da ABI bilinmiyorsa null', () {
      expect(pickAsset(r, UpdatePlatform.android, androidAbi: 'x86_64'), isNull);
      expect(pickAsset(r, UpdatePlatform.android), isNull);
    });

    test('ABI adi cevirisi', () {
      expect(androidAbiName('android_arm64'), 'arm64-v8a');
      expect(androidAbiName('android_arm'), 'armeabi-v7a');
      expect(androidAbiName('android_x64'), 'x86_64');
      expect(androidAbiName('android_ia32'), isNull);
      expect(androidAbiName('windows_x64'), isNull);
      expect(androidAbiName('linux_arm64'), isNull);
    });
  });

  group('UpdateService.latestNewer', () {
    UpdateService svc(http.Response Function(http.Request) h) =>
        UpdateService(client: MockClient((req) async => h(req)));

    http.Response ok(Map<String, Object?> j) =>
        http.Response(jsonEncode(j), 200, headers: {'content-type': 'application/json'});

    test('daha yeni surum bulunursa dondurur', () async {
      final s = svc((_) => ok(_release('v0.3.0', [])));
      expect((await s.latestNewer('0.2.0'))!.version, '0.3.0');
    });

    test('ayni ya da eski surumde null', () async {
      expect(await svc((_) => ok(_release('v0.2.0', []))).latestNewer('0.2.0'), isNull);
      expect(await svc((_) => ok(_release('v0.1.0', []))).latestNewer('0.2.0'), isNull);
    });

    test('0.10 surumu 0.9 dan yeni sayilir', () async {
      final s = svc((_) => ok(_release('v0.10.0', [])));
      expect(await s.latestNewer('0.9.0'), isNotNull);
    });

    test('istek yalnizca bu deponun releases/latest adresine gider', () async {
      Uri? seen;
      final s = svc((req) {
        seen = req.url;
        return ok(_release('v0.1.0', []));
      });
      await s.latestNewer('0.2.0');
      expect(seen.toString(),
          'https://api.github.com/repos/$_repo/releases/latest');
    });

    test('henuz Release yoksa (404) "guncel" denmez, hata mesaji verilir', () async {
      await expectLater(
        svc((_) => http.Response('', 404)).latestNewer('0.2.0'),
        throwsA(isA<UpdateException>()),
      );
    });

    test('istek siniri ve sunucu hatasi anlasilir mesaj verir', () async {
      await expectLater(
        svc((_) => http.Response('', 403)).latestNewer('0.2.0'),
        throwsA(isA<UpdateException>()),
      );
      await expectLater(
        svc((_) => http.Response('', 500)).latestNewer('0.2.0'),
        throwsA(isA<UpdateException>()),
      );
    });

    test('bozuk JSON hata verir', () async {
      await expectLater(
        svc((_) => http.Response('{bozuk', 200)).latestNewer('0.2.0'),
        throwsA(isA<UpdateException>()),
      );
    });

    test('ag hatasi UpdateException olur, adres mesaja sizmaz', () async {
      final s = UpdateService(
        client: MockClient((_) async => throw http.ClientException('x', Uri.parse('http://gizli.example/?password=abc123'))),
      );
      try {
        await s.latestNewer('0.2.0');
        fail('hata beklenirdi');
      } on UpdateException catch (e) {
        expect(e.message.contains('abc123'), isFalse);
        expect(e.message.contains('gizli.example'), isFalse);
      }
    });
  });

  group('UpdateService.download', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('upd_dl'));
    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    ReleaseAsset asset(List<int> bytes, {String? digest, int? size}) =>
        ReleaseAsset(
          name: 'iptv-windows.zip',
          url: 'https://github.com/$_repo/releases/download/v0.3.0/iptv-windows.zip',
          size: size ?? bytes.length,
          sha256: digest ?? _hex(bytes),
        );

    List<String> left() =>
        dir.listSync().map((e) => e.path.split(Platform.pathSeparator).last).toList();

    test('dogru dosya indirilir, gecici dosya kalmaz', () async {
      final s = UpdateService(
        client: MockClient((_) async => http.Response.bytes(zip, 200)),
      );
      final seen = <int>[];
      final f = await s.download(asset(zip), dir, onProgress: (g, t) => seen.add(g));
      expect(await f.readAsBytes(), zip);
      expect(left(), ['iptv-windows.zip']);
      expect(seen.last, zip.length);
    });

    test('SHA-256 uyusmazsa dosya silinir ve hata verilir', () async {
      final s = UpdateService(
        client: MockClient((_) async => http.Response.bytes(utf8.encode('degismis paket'), 200)),
      );
      final a = asset(zip, size: utf8.encode('degismis paket').length);
      await expectLater(s.download(a, dir), throwsA(isA<UpdateException>()));
      expect(left(), isEmpty);
    });

    test('SHA-256 degeri yoksa istek bile atilmaz', () async {
      var calls = 0;
      final s = UpdateService(
        client: MockClient((_) async {
          calls++;
          return http.Response.bytes(zip, 200);
        }),
      );
      final a = ReleaseAsset(
        name: 'iptv-windows.zip',
        url: 'https://github.com/$_repo/releases/download/v0.3.0/iptv-windows.zip',
        size: zip.length,
      );
      await expectLater(s.download(a, dir), throwsA(isA<UpdateException>()));
      expect(calls, 0);
      expect(left(), isEmpty);
    });

    test('eksik inen paket reddedilir', () async {
      final s = UpdateService(
        client: MockClient((_) async => http.Response.bytes(zip.sublist(0, 5), 200)),
      );
      await expectLater(s.download(asset(zip), dir), throwsA(isA<UpdateException>()));
      expect(left(), isEmpty);
    });

    test('beklenenden buyuk paket durdurulur', () async {
      final big = [...zip, ...zip];
      final s = UpdateService(
        client: MockClient((_) async => http.Response.bytes(big, 200)),
      );
      await expectLater(s.download(asset(zip), dir), throwsA(isA<UpdateException>()));
      expect(left(), isEmpty);
    });

    test('HTTP hatasi dosya birakmaz', () async {
      final s = UpdateService(client: MockClient((_) async => http.Response('', 404)));
      await expectLater(s.download(asset(zip), dir), throwsA(isA<UpdateException>()));
      expect(left(), isEmpty);
    });

    test('gecersiz boyut reddedilir', () async {
      final s = UpdateService(client: MockClient((_) async => http.Response.bytes(zip, 200)));
      await expectLater(
        s.download(asset(zip, size: kMaxUpdateBytes + 1), dir),
        throwsA(isA<UpdateException>()),
      );
    });
  });
}
