import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/changelog.dart';
import 'package:iptv_player/services/migrations.dart';
import 'package:iptv_player/services/secret_store.dart';
import 'package:iptv_player/version.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<MigrationContext> _ctx(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return MigrationContext(
    await SharedPreferences.getInstance(),
    MemorySecretStore(),
  );
}

void main() {
  group('veri surumu ve tasima', () {
    test('yeni kurulumda surum isareti konur, adim yoksa uyari yok', () async {
      final ctx = await _ctx({});
      expect(await runMigrations(ctx, steps: <Migration>[]), isNull);
      expect(ctx.prefs.getInt(kSchemaKey), kBaseSchema);
    });

    test('bekleyen adimlar sirayla calisir ve surum ilerler', () async {
      final ctx = await _ctx({});
      final ran = <int>[];
      final steps = [
        Migration(3, 'bir', (c) async => ran.add(3)),
        Migration(4, 'iki', (c) async => ran.add(4)),
      ];
      expect(await runMigrations(ctx, steps: steps), isNull);
      expect(ran, [3, 4]);
      expect(ctx.prefs.getInt(kSchemaKey), 4);
    });

    test('tamamlanmis adimlar tekrar calismaz', () async {
      final ctx = await _ctx({kSchemaKey: 3});
      final ran = <int>[];
      final steps = [
        Migration(3, 'bir', (c) async => ran.add(3)),
        Migration(4, 'iki', (c) async => ran.add(4)),
      ];
      await runMigrations(ctx, steps: steps);
      expect(ran, [4]);
      expect(ctx.prefs.getInt(kSchemaKey), 4);
    });

    test('adim basarisiz olursa surum son basarili adimda kalir', () async {
      final ctx = await _ctx({});
      final steps = [
        Migration(3, 'bir', (c) async {}),
        Migration(4, 'bozuk', (c) async => throw StateError('gizli: abc123')),
        Migration(5, 'uc', (c) async {}),
      ];
      final warn = await runMigrations(ctx, steps: steps);
      expect(warn, isNotNull);
      expect(warn!.contains('bozuk'), isTrue);
      // Istisna metni uyariya sizmaz.
      expect(warn.contains('abc123'), isFalse);
      expect(ctx.prefs.getInt(kSchemaKey), 3);
    });

    test('basarisiz adim bir sonraki acilista tekrar denenir', () async {
      final ctx = await _ctx({});
      var fail = true;
      final steps = [
        Migration(3, 'gecici', (c) async {
          if (fail) throw StateError('x');
        }),
      ];
      expect(await runMigrations(ctx, steps: steps), isNotNull);
      expect(ctx.prefs.getInt(kSchemaKey), kBaseSchema);
      fail = false;
      expect(await runMigrations(ctx, steps: steps), isNull);
      expect(ctx.prefs.getInt(kSchemaKey), 3);
    });

    test('daha yeni surumle kaydedilmis veri degistirilmez', () async {
      final ctx = await _ctx({kSchemaKey: 9, 'volume': 55.0});
      final warn = await runMigrations(ctx, steps: [
        Migration(3, 'bir', (c) async => throw StateError('calismamali')),
      ]);
      expect(warn, isNotNull);
      expect(ctx.prefs.getInt(kSchemaKey), 9);
      expect(ctx.prefs.getDouble('volume'), 55.0);
    });

    test('gercek adim listesi artan sirada ve tabanin ustunde', () {
      var prev = kBaseSchema;
      for (final m in kMigrations) {
        expect(m.to, greaterThan(prev), reason: m.name);
        prev = m.to;
      }
      expect(schemaTarget(), prev);
    });
  });

  group('surum 3: liste otomatik guncellemesi kapatilir', () {
    Future<MigrationContext> ctxWith(String? settings) =>
        _ctx({kSchemaKey: 2, if (settings != null) 'app_settings': settings});

    test('kayitli 12 saat araligi bir kez 0 yapilir, diger ayarlar korunur', () async {
      final ctx = await ctxWith(
          '{"autoPlayNext":false,"listRefreshHours":12,"epgRefreshHours":3}');
      expect(await runMigrations(ctx), isNull);
      final j = jsonDecode(ctx.prefs.getString('app_settings')!) as Map<String, dynamic>;
      expect(j['listRefreshHours'], 0);
      expect(j['epgRefreshHours'], 3);
      expect(j['autoPlayNext'], false);
      expect(ctx.prefs.getInt(kSchemaKey), schemaTarget());
    });

    test('adim bir kez calisir: sonradan secilen aralik korunur', () async {
      final ctx = await ctxWith('{"listRefreshHours":12}');
      await runMigrations(ctx);
      await ctx.prefs.setString('app_settings', '{"listRefreshHours":6}');
      expect(await runMigrations(ctx), isNull);
      final j = jsonDecode(ctx.prefs.getString('app_settings')!) as Map<String, dynamic>;
      expect(j['listRefreshHours'], 6);
    });

    test('ayar kaydi yoksa ya da bozuksa hata vermez', () async {
      // Yalnizca surum 3 adimi sinanir (surum 4 Windows'ta kayit yoksa da yazar).
      final only3 = kMigrations.where((m) => m.to == 3).toList();
      final a = await ctxWith(null);
      expect(await runMigrations(a, steps: only3), isNull);
      expect(a.prefs.getString('app_settings'), isNull);
      final b = await ctxWith('[1,2]');
      expect(await runMigrations(b, steps: only3), isNull);
      expect(b.prefs.getString('app_settings'), '[1,2]');
    });
  });

  group('surum karsilastirma', () {
    test('sayisal siralama (0.10 > 0.9)', () {
      expect(compareVersions('0.10.0', '0.9.0'), greaterThan(0));
      expect(compareVersions('0.2.0', '0.10.0'), lessThan(0));
    });

    test('v oneki, derleme eki ve eksik parcalar yok sayilir', () {
      expect(compareVersions('v1.2', '1.2.0'), 0);
      expect(compareVersions('1.2.3+7', '1.2.3'), 0);
      expect(compareVersions('V2.0.0', '1.9.9'), greaterThan(0));
    });

    test('anlamsiz parca 0 sayilir ve hata vermez', () {
      expect(compareVersions('abc', '0.0.0'), 0);
      expect(compareVersions('', '0'), 0);
    });
  });

  group('surum bilgisi', () {
    test('kAppVersion ve kAppBuild pubspec.yaml ile ayni', () {
      final text = File('pubspec.yaml').readAsStringSync();
      final m = RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$', multiLine: true)
          .firstMatch(text);
      expect(m, isNotNull);
      expect(m!.group(1), kAppVersion);
      expect(int.parse(m.group(2)!), kAppBuild);
    });

    test('surum gecmisinin ilk kaydi gecerli surumdur', () {
      expect(kChangelog, isNotEmpty);
      expect(kChangelog.first.version, kAppVersion);
    });

    test('surum gecmisi yeniden eskiye dizili ve bos kayit yok', () {
      for (var i = 0; i < kChangelog.length; i++) {
        final e = kChangelog[i];
        expect(e.items, isNotEmpty, reason: e.version);
        if (i > 0) {
          expect(
            compareVersions(kChangelog[i - 1].version, e.version),
            greaterThan(0),
            reason: '${kChangelog[i - 1].version} > ${e.version}',
          );
        }
      }
    });
  });

  group('surum 4: goruntu kalitesi', () {
    test('setRenderQualityHigh: varsayilani Kalite yapar, Kalite ise dokunmaz', () {
      final a = <String, dynamic>{'renderQuality': 'standard', 'x': 1};
      expect(setRenderQualityHigh(a), isTrue);
      expect(a['renderQuality'], 'high');
      expect(a['x'], 1);
      expect(setRenderQualityHigh(a), isFalse);
      final b = <String, dynamic>{};
      expect(setRenderQualityHigh(b), isTrue);
      expect(b['renderQuality'], 'high');
    });

    test('adim yalnizca Windows konaginda ayari degistirir', () async {
      final ctx = await _ctx({
        'app_settings': jsonEncode({'renderQuality': 'standard', 'epgRefreshHours': 3}),
      });
      final upTo4 = kMigrations.where((m) => m.to <= 4).toList();
      expect(await runMigrations(ctx, steps: upTo4), isNull);
      final j = jsonDecode(ctx.prefs.getString('app_settings')!) as Map<String, dynamic>;
      expect(j['renderQuality'], Platform.isWindows ? 'high' : 'standard');
      expect(j['epgRefreshHours'], 3);
      expect(ctx.prefs.getInt(kSchemaKey), 4);
    });
  });

  group('surum 5: goruntu kalitesi tekrar varsayilan', () {
    test('setRenderQualityStandard: Kalite ise Varsayilan yapar', () {
      final a = <String, dynamic>{'renderQuality': 'high', 'x': 1};
      expect(setRenderQualityStandard(a), isTrue);
      expect(a['renderQuality'], 'standard');
      expect(a['x'], 1);
      expect(setRenderQualityStandard(a), isFalse);
      expect(setRenderQualityStandard(<String, dynamic>{}), isFalse);
    });

    test('tum adimlar sonunda: Windows Varsayilan, diger konaklar degismez', () async {
      final ctx = await _ctx({
        'app_settings': jsonEncode({'renderQuality': 'high', 'epgRefreshHours': 3}),
      });
      expect(await runMigrations(ctx), isNull);
      final j = jsonDecode(ctx.prefs.getString('app_settings')!) as Map<String, dynamic>;
      expect(j['renderQuality'], Platform.isWindows ? 'standard' : 'high');
      expect(j['epgRefreshHours'], 3);
      expect(ctx.prefs.getInt(kSchemaKey), 5);
    });
  });
}
