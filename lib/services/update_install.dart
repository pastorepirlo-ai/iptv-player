/// Platformaya bagli kurulum adimlari (yol bulma, Android kurulum ekrani,
/// Windows'ta degistir ve yeniden baslat). Mantigin test edilebilen kismi
/// [update_swap.dart] ve [updater.dart] icindedir.
library;

import 'dart:async';
import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../version.dart';
import 'update_swap.dart';
import 'updater.dart';

const String _apkMime = 'application/vnd.android.package-archive';

/// Yarim kalmis guncelleme gunlugu (uygulama verisi klasorunde).
Future<File> journalFile() async {
  final dir = await getApplicationSupportDirectory();
  return File('${dir.path}${Platform.pathSeparator}update_journal.json');
}

Directory windowsInstallDir() => File(Platform.resolvedExecutable).parent;

/// Indirme klasoru. Android'de uygulamaya ozel dis depolama (izin gerektirmez,
/// sistem kurulum ekrani dosyayi buradan okuyabilir); olmazsa gecici klasor.
Future<Directory> updateWorkDir(UpdatePlatform p) async {
  Directory base;
  if (p == UpdatePlatform.android) {
    base = await getExternalStorageDirectory() ?? await getTemporaryDirectory();
  } else {
    base = await getApplicationSupportDirectory();
  }
  return Directory('${base.path}${Platform.pathSeparator}update');
}

/// Indirilen paketi kurar.
/// - Android: sistem paket kurucusunu acar (kullanici onaylar).
/// - Windows: dosyalari degistirir, yeni surumu baslatir ve bu islemi kapatir.
Future<void> installPackage(
  File pkg,
  ReleaseInfo release,
  UpdatePlatform platform,
) async {
  switch (platform) {
    case UpdatePlatform.android:
      final r = await OpenFilex.open(pkg.path, type: _apkMime);
      if (r.type != ResultType.done) {
        throw const UpdateException(
          'Kurulum ekranı açılamadı. Ayarlardan bu uygulamaya '
          '"bilinmeyen uygulamaları yükleme" izni verip tekrar dene.',
        );
      }
    case UpdatePlatform.windows:
      final work = pkg.parent;
      final staging = Directory('${work.path}${Platform.pathSeparator}staging');
      if (await staging.exists()) await staging.delete(recursive: true);
      await extractZipSafe(pkg, staging);
      final install = windowsInstallDir();
      final exe = Platform.resolvedExecutable;
      await swapInstall(
        install: install,
        staging: staging,
        journal: await journalFile(),
        fromVersion: kAppVersion,
        toVersion: release.version,
        entryName: exe.split(Platform.pathSeparator).last,
      );
      try {
        await Process.start(
          exe,
          const [],
          workingDirectory: install.path,
          mode: ProcessStartMode.detached,
        );
      } catch (_) {
        // Yeni surum baslatilamadiysa eski haline don.
        await revertSwap(await journalFile(), install);
        throw const UpdateException(
          'Yeni sürüm başlatılamadı, eski sürüm geri yüklendi.',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 600));
      exit(0);
  }
}

/// Acilista cagrilir: yarim kalmis guncellemeyi geri alir, eski dosyalari
/// siler ve indirme klasorunu temizler. Sonucu kullaniciya gosterilecek
/// metin olarak dondurur (bir sey yoksa null).
Future<String?> recoverAtStartup() async {
  String? note;
  try {
    if (Platform.isWindows) {
      final r = await recoverUpdate(await journalFile(), windowsInstallDir());
      note = switch (r.outcome) {
        RecoveryOutcome.completed =>
          'Güncelleme tamamlandı: ${r.from} → ${r.to}',
        RecoveryOutcome.rolledBack =>
          'Önceki güncelleme yarım kalmıştı, eski sürüm geri yüklendi (${r.from}).',
        RecoveryOutcome.failed =>
          'Önceki güncelleme düzenlenemedi. Uygulama klasöründeki '
              '"$kOldSuffix" dosyaları eski sürümün yedeğidir.',
        RecoveryOutcome.none => null,
      };
    }
    await _cleanDownloads();
  } catch (_) {
    // Temizlik hatasi uygulamayi acmayi engellemez.
  }
  return note;
}

Future<void> _cleanDownloads() async {
  final p = currentUpdatePlatform();
  if (p == null) return;
  final dir = await updateWorkDir(p);
  if (await dir.exists()) {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }
}
