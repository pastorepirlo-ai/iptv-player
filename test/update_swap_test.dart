import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/update_swap.dart';
import 'package:iptv_player/services/updater.dart';

const _sep = '/';

Future<void> _write(Directory d, String rel, String text) async {
  final f = File('${d.path}$_sep$rel');
  await f.parent.create(recursive: true);
  await f.writeAsString(text);
}

Future<String?> _read(Directory d, String rel) async {
  final f = File('${d.path}$_sep$rel');
  return await f.exists() ? f.readAsString() : null;
}

Future<Map<String, String>> _snapshot(Directory d) async {
  final out = <String, String>{};
  await for (final e in d.list(recursive: true)) {
    if (e is File) {
      out[e.path.substring(d.path.length + 1)] = await e.readAsString();
    }
  }
  return out;
}

void main() {
  late Directory root;
  late Directory install;
  late Directory staging;
  late File journal;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('upd_swap');
    install = Directory('${root.path}/install')..createSync();
    staging = Directory('${root.path}/staging')..createSync();
    journal = File('${root.path}/data/update_journal.json');
    await _write(install, 'app.exe', 'eski-exe');
    await _write(install, 'data/lib.dll', 'eski-dll');
    await _write(install, 'keep.txt', 'dokunulmaz');
    await _write(staging, 'app.exe', 'yeni-exe');
    await _write(staging, 'data/lib.dll', 'yeni-dll');
    await _write(staging, 'new.bin', 'yeni-dosya');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<void> swap() => swapInstall(
        install: install,
        staging: staging,
        journal: journal,
        fromVersion: '0.2.0',
        toVersion: '0.3.0',
        entryName: 'app.exe',
      );

  group('swapInstall ve recoverUpdate', () {
    test('basarili degisim: yeni dosyalar yerinde, eskiler yedekte, diger dosyaya dokunulmaz', () async {
      await swap();
      expect(await _read(install, 'app.exe'), 'yeni-exe');
      expect(await _read(install, 'data/lib.dll'), 'yeni-dll');
      expect(await _read(install, 'new.bin'), 'yeni-dosya');
      expect(await _read(install, 'keep.txt'), 'dokunulmaz');
      expect(await _read(install, 'app.exe$kOldSuffix'), 'eski-exe');
      expect(await _read(install, 'data/lib.dll$kOldSuffix'), 'eski-dll');
    });

    test('sonraki acilista tamamlanma bildirilir ve yedekler temizlenir', () async {
      await swap();
      final r = await recoverUpdate(journal, install);
      expect(r.outcome, RecoveryOutcome.completed);
      expect(r.from, '0.2.0');
      expect(r.to, '0.3.0');
      expect(await journal.exists(), isFalse);
      expect(await _read(install, 'app.exe$kOldSuffix'), isNull);
      expect(await _read(install, 'app.exe'), 'yeni-exe');
    });

    test('gunluk yoksa hicbir sey yapmaz ve artik yedekleri siler', () async {
      await _write(install, 'x.dll$kOldSuffix', 'artik');
      final r = await recoverUpdate(journal, install);
      expect(r.outcome, RecoveryOutcome.none);
      expect(await _read(install, 'x.dll$kOldSuffix'), isNull);
      expect(await _read(install, 'keep.txt'), 'dokunulmaz');
    });

    test('pakette uygulama dosyasi yoksa baslamadan reddedilir', () async {
      File('${staging.path}/app.exe').deleteSync();
      final before = await _snapshot(install);
      await expectLater(swap(), throwsA(isA<UpdateException>()));
      expect(await _snapshot(install), before);
      expect(await journal.exists(), isFalse);
    });

    test('degisim yarida hata verirse her sey eski haline doner', () async {
      // 'sub' bir dosya oldugu icin 'sub/file.txt' yazilamaz: son adimda hata.
      await _write(install, 'sub', 'dosya-klasor-degil');
      await _write(staging, 'sub/file.txt', 'x');
      final before = await _snapshot(install);

      await expectLater(swap(), throwsA(isA<UpdateException>()));

      expect(await _snapshot(install), before);
      expect(await _read(install, 'new.bin'), isNull);
      expect(await journal.exists(), isFalse);
    });

    test('elektrik kesilmesi: yarim kalan degisim sonraki acilista geri alinir', () async {
      final before = await _snapshot(install);
      await swap();
      // Tamamlandi isaretinden once kesildigini taklit et.
      final j = jsonDecode(await journal.readAsString()) as Map<String, dynamic>;
      j['phase'] = 'swapping';
      await journal.writeAsString(jsonEncode(j));

      final r = await recoverUpdate(journal, install);

      expect(r.outcome, RecoveryOutcome.rolledBack);
      expect(await _snapshot(install), before);
      expect(await journal.exists(), isFalse);
    });

    test('revertSwap tamamlanmis degisimi geri alir', () async {
      final before = await _snapshot(install);
      await swap();
      await revertSwap(journal, install);
      expect(await _snapshot(install), before);
    });

    test('baska klasore ait gunluk uygulanmaz', () async {
      await swap();
      final j = jsonDecode(await journal.readAsString()) as Map<String, dynamic>;
      j['phase'] = 'swapping';
      j['install'] = '/baska/klasor';
      await journal.writeAsString(jsonEncode(j));
      final snap = await _snapshot(install);

      final r = await recoverUpdate(journal, install);

      expect(r.outcome, RecoveryOutcome.failed);
      expect(await _snapshot(install), snap);
    });

    test('klasor disina cikan yollu gunluk dosya silmez', () async {
      final outside = File('${root.path}/disarida.txt')..writeAsStringSync('kalsin');
      await journal.parent.create(recursive: true);
      await journal.writeAsString(jsonEncode({
        'phase': 'swapping',
        'from': '0.2.0',
        'to': '0.3.0',
        'install': install.absolute.path,
        'entries': [
          {'rel': '../disarida.txt', 'hadOld': false},
        ],
      }));

      final r = await recoverUpdate(journal, install);

      expect(r.outcome, RecoveryOutcome.failed);
      expect(outside.existsSync(), isTrue);
    });

    test('bozuk gunluk sonuc failed olur ve silinir', () async {
      await journal.parent.create(recursive: true);
      await journal.writeAsString('{bozuk');
      final r = await recoverUpdate(journal, install);
      expect(r.outcome, RecoveryOutcome.failed);
      expect(await journal.exists(), isFalse);
    });
  });

  group('extractZipSafe', () {
    Future<File> makeZip(Map<String, String> files) async {
      final a = Archive();
      files.forEach((name, text) {
        final bytes = utf8.encode(text);
        a.addFile(ArchiveFile(name, bytes.length, bytes));
      });
      final out = File('${root.path}/paket.zip');
      await out.writeAsBytes(ZipEncoder().encode(a)!);
      return out;
    }

    test('dosyalar yerlerine acilir', () async {
      final z = await makeZip({'iptv_player.exe': 'e', 'data/a.dll': 'd'});
      final dest = Directory('${root.path}/out');
      await extractZipSafe(z, dest);
      expect(await _read(dest, 'iptv_player.exe'), 'e');
      expect(await _read(dest, 'data/a.dll'), 'd');
    });

    test('klasor disina cikan yol (zip-slip) hicbir sey acmadan reddedilir', () async {
      final z = await makeZip({'ok.txt': 'a', '../disarida.txt': 'kotu'});
      final dest = Directory('${root.path}/out');
      await expectLater(extractZipSafe(z, dest), throwsA(isA<UpdateException>()));
      expect(File('${root.path}/disarida.txt').existsSync(), isFalse);
      expect(File('${dest.path}/ok.txt').existsSync(), isFalse);
    });

    test('mutlak yol reddedilir', () async {
      final z = await makeZip({'/tmp/kotu.txt': 'x'});
      await expectLater(
        extractZipSafe(z, Directory('${root.path}/out')),
        throwsA(isA<UpdateException>()),
      );
    });

    test('bozuk zip anlasilir hata verir', () async {
      final z = File('${root.path}/bozuk.zip')..writeAsStringSync('zip degil');
      await expectLater(
        extractZipSafe(z, Directory('${root.path}/out')),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  test('isSafeRelativePath', () {
    expect(isSafeRelativePath('a/b.txt'), isTrue);
    expect(isSafeRelativePath('../a'), isFalse);
    expect(isSafeRelativePath('a/../../b'), isFalse);
    expect(isSafeRelativePath('/etc/passwd'), isFalse);
    expect(isSafeRelativePath('C:/x'), isFalse);
    expect(isSafeRelativePath('a\\..\\b'), isFalse);
    expect(isSafeRelativePath(''), isFalse);
  });
}
