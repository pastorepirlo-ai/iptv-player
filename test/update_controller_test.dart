import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iptv_player/services/updater.dart';
import 'package:iptv_player/state/update_controller.dart';

const _repo = 'pastorepirlo-ai/iptv-player';
const _tag = 'v0.3.0';
const _name = 'iptv-windows.zip';

void main() {
  final bytes = utf8.encode('paket');
  final good = sha256.convert(bytes).toString();
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('upd_ctl'));
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  http.Response _api({String? digest, String tag = _tag}) => http.Response(
        jsonEncode({
          'tag_name': tag,
          'draft': false,
          'prerelease': false,
          'body': '',
          'assets': [
            {
              'name': _name,
              'size': bytes.length,
              'browser_download_url':
                  'https://github.com/$_repo/releases/download/$tag/$_name',
              if (digest != null) 'digest': 'sha256:$digest',
            },
          ],
        }),
        200,
      );

  UpdateController make({
    String? digest,
    List<int>? served,
    String tag = _tag,
    UpdatePlatform? platform = UpdatePlatform.windows,
    List<File>? installed,
  }) {
    final client = MockClient((req) async {
      if (req.url.host == 'api.github.com') return _api(digest: digest, tag: tag);
      return http.Response.bytes(served ?? bytes, 200);
    });
    return UpdateController(
      service: UpdateService(client: client),
      platform: platform,
      currentVersion: '0.2.0',
      workDir: (_) async => dir,
      installer: (f, r, p) async => installed?.add(f),
    );
  }

  // Denetleyici platformu bilmiyorsa calistigi sistemden okur; Windows ve Android
  // konaklarinda "desteklenmeyen platform" durumu kurulamaz (Linux'ta sinanir).
  test(
    'desteklenmeyen platformda hicbir sey yapmaz',
    () async {
      final c = make(platform: null, digest: good);
      await c.check();
      expect(c.phase, UpdatePhase.idle);
    },
    skip: currentUpdatePlatform() != null
        ? 'Bu konakta guncelleme platformu destekli'
        : false,
  );

  test('yeni surum bulunur ve dosya secilir', () async {
    final c = make(digest: good);
    await c.check();
    expect(c.phase, UpdatePhase.available);
    expect(c.release!.version, '0.3.0');
    expect(c.asset!.name, _name);
  });

  test('ayni surumde guncel mesaji', () async {
    final c = make(digest: good, tag: 'v0.2.0');
    await c.check();
    expect(c.phase, UpdatePhase.upToDate);
  });

  test('dogru dosya indirilip kuruluma verilir', () async {
    final installed = <File>[];
    final c = make(digest: good, installed: installed);
    await c.check();
    await c.downloadAndInstall();
    expect(installed, hasLength(1));
    expect(await installed.single.readAsBytes(), bytes);
    expect(c.phase, isNot(UpdatePhase.error));
  });

  test('SHA-256 uyusmazsa kurulum cagrilmaz', () async {
    final installed = <File>[];
    final c = make(
      digest: good,
      served: utf8.encode('paket'.replaceFirst('p', 'q')),
      installed: installed,
    );
    await c.check();
    await c.downloadAndInstall();
    expect(installed, isEmpty);
    expect(c.phase, UpdatePhase.error);
    expect(dir.listSync(), isEmpty);
  });

  test('indirirken pencere kapanirsa indirme durur, kurulum cagrilmaz', () async {
    final installed = <File>[];
    final c = make(digest: good, installed: installed);
    await c.check();
    final job = c.downloadAndInstall();
    c.dispose();
    await job;
    expect(installed, isEmpty);
    expect(dir.listSync(), isEmpty);
  });

  test('denetim surerken pencere kapanirsa hata olmaz', () async {
    final c = make(digest: good);
    final job = c.check();
    c.dispose();
    await job;
    expect(c.phase, UpdatePhase.available);
  });

  test('SHA-256 degeri yoksa kurulum cagrilmaz', () async {
    final installed = <File>[];
    final c = make(digest: null, installed: installed);
    await c.check();
    await c.downloadAndInstall();
    expect(installed, isEmpty);
    expect(c.phase, UpdatePhase.error);
  });

  test('Android icin uygun APK yoksa hata mesaji', () async {
    final c = UpdateController(
      service: UpdateService(client: MockClient((_) async => _api(digest: good))),
      platform: UpdatePlatform.android,
      androidAbi: 'arm64-v8a',
      currentVersion: '0.2.0',
      workDir: (_) async => dir,
      installer: (f, r, p) async {},
    );
    await c.check();
    expect(c.phase, UpdatePhase.error);
  });

  test('kurulum hatasi arayuze mesaj olarak gelir', () async {
    final c = UpdateController(
      service: UpdateService(
        client: MockClient((req) async => req.url.host == 'api.github.com'
            ? _api(digest: good)
            : http.Response.bytes(bytes, 200)),
      ),
      platform: UpdatePlatform.windows,
      currentVersion: '0.2.0',
      workDir: (_) async => dir,
      installer: (f, r, p) async => throw const UpdateException('Dosyalar değiştirilemedi'),
    );
    await c.check();
    await c.downloadAndInstall();
    expect(c.phase, UpdatePhase.error);
    expect(c.message, 'Dosyalar değiştirilemedi');
  });
}
