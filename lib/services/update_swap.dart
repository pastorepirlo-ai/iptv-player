/// Windows'ta calisan uygulamanin dosyalarini yenileriyle degistirme ve
/// yarida kalirsa eski haline dondurme.
///
/// Calisan .exe ve yuklu .dll dosyalari silinemez ya da ustune yazilamaz ama
/// ADI DEGISTIRILEBILIR. Bu yuzden her dosya once `<ad>.old-update` adina
/// tasinir, yenisi yerine konur. Hata olursa ters sirayla geri alinir.
/// Degisiklik listesi (gunluk) uygulama verisi klasorunde tutulur; elektrik
/// kesilmesi gibi bir durumda sonraki acilista [recoverUpdate] eski surumu
/// geri getirir.
///
/// Kullanici verisi (kaynaklar, favoriler, ayarlar) uygulama klasorunde degil,
/// kullanici profilinde ve guvenli depodadir; bu islem ona dokunmaz.
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import 'updater.dart';

/// Degistirilen dosyanin eski halinin gecici adi sonu.
const String kOldSuffix = '.old-update';

const String _phaseSwapping = 'swapping';
const String _phaseDone = 'done';

String _join(String a, String rel) =>
    '$a${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}';

String _relative(String root, String path) {
  var r = path.substring(root.length);
  while (r.startsWith('/') || r.startsWith('\\')) {
    r = r.substring(1);
  }
  return r.replaceAll('\\', '/');
}

/// Paket icindeki yol klasorun disina cikamaz.
bool isSafeRelativePath(String rel) {
  if (rel.isEmpty || rel.startsWith('/') || rel.startsWith('\\')) return false;
  if (RegExp(r'^[A-Za-z]:').hasMatch(rel)) return false;
  if (rel.contains('\u0000')) return false;
  return !rel.replaceAll('\\', '/').split('/').any((s) => s == '..');
}

/// Zip dosyasini [dest] icine acar. Klasor disina cikan yol (zip-slip) varsa
/// hicbir sey acilmadan [UpdateException] atar.
Future<void> extractZipSafe(File zip, Directory dest) async {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(await zip.readAsBytes());
  } catch (_) {
    throw const UpdateException('Paket açılamadı (bozuk zip)');
  }
  for (final f in archive.files) {
    final rel = f.name.replaceAll('\\', '/');
    if (rel.isEmpty) continue;
    if (!isSafeRelativePath(rel)) {
      throw const UpdateException('Paket güvensiz bir dosya yolu içeriyor');
    }
  }
  final root = dest.absolute.path;
  await dest.create(recursive: true);
  for (final f in archive.files) {
    final rel = f.name.replaceAll('\\', '/');
    if (rel.isEmpty) continue;
    final target = _join(root, rel);
    if (f.isFile) {
      final file = File(target);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(f.content as List<int>);
    } else {
      await Directory(target).create(recursive: true);
    }
  }
}

class _Entry {
  const _Entry(this.rel, this.hadOld);

  final String rel;
  final bool hadOld;
}

Future<void> _writeJournal(File journal, Map<String, Object?> data) async {
  await journal.parent.create(recursive: true);
  await journal.writeAsString(jsonEncode(data), flush: true);
}

Future<void> _moveFile(File from, File to) async {
  try {
    await from.rename(to.path);
  } on FileSystemException {
    // Farkli surucu: kopyala ve sil.
    await from.copy(to.path);
    await from.delete();
  }
}

/// [staging] icindeki dosyalari [install] klasorune tasir.
///
/// Hata olursa yapilan her sey geri alinir ve [UpdateException] atilir
/// (eski surum bozulmadan kalir).
Future<void> swapInstall({
  required Directory install,
  required Directory staging,
  required File journal,
  required String fromVersion,
  required String toVersion,
  String entryName = 'iptv_player.exe',
}) async {
  final stageRoot = staging.absolute.path;
  final installRoot = install.absolute.path;
  if (!await File(_join(stageRoot, entryName)).exists()) {
    throw const UpdateException('Pakette uygulama dosyası yok, kurulmadı');
  }

  final rels = <String>[];
  await for (final e in staging.list(recursive: true, followLinks: false)) {
    if (e is File) {
      final rel = _relative(stageRoot, e.path);
      if (!isSafeRelativePath(rel)) {
        throw const UpdateException('Paket güvensiz bir dosya yolu içeriyor');
      }
      rels.add(rel);
    }
  }
  rels.sort();

  final entries = <_Entry>[];
  for (final rel in rels) {
    final target = File(_join(installRoot, rel));
    // Onceki yarim denemeden kalan gecici ad varsa temizle.
    final leftover = File('${target.path}$kOldSuffix');
    if (await leftover.exists()) await leftover.delete();
    entries.add(_Entry(rel, await target.exists()));
  }

  await _writeJournal(journal, {
    'phase': _phaseSwapping,
    'from': fromVersion,
    'to': toVersion,
    'install': installRoot,
    'entries': [
      for (final e in entries) {'rel': e.rel, 'hadOld': e.hadOld},
    ],
  });

  try {
    for (final e in entries) {
      final target = File(_join(installRoot, e.rel));
      await target.parent.create(recursive: true);
      if (e.hadOld) await target.rename('${target.path}$kOldSuffix');
      await _moveFile(File(_join(stageRoot, e.rel)), target);
    }
  } catch (_) {
    try {
      await _rollback(journal, install);
      await journal.delete();
    } catch (_) {
      // Geri alma da yarim kalirsa gunluk durur, sonraki acilista tekrar denenir.
    }
    throw const UpdateException(
      'Dosyalar değiştirilemedi. Eski sürüm geri yüklendi, uygulama çalışmaya devam eder.',
    );
  }

  await _writeJournal(journal, {
    'phase': _phaseDone,
    'from': fromVersion,
    'to': toVersion,
    'install': installRoot,
    'entries': [
      for (final e in entries) {'rel': e.rel, 'hadOld': e.hadOld},
    ],
  });
}

List<_Entry> _readEntries(Map<String, dynamic> j, String installRoot) {
  if (j['install'] != installRoot) {
    throw const UpdateException('Güncelleme günlüğü başka bir klasöre ait');
  }
  final out = <_Entry>[];
  for (final e in (j['entries'] as List)) {
    final m = e as Map;
    final rel = m['rel'];
    if (rel is! String || !isSafeRelativePath(rel)) {
      throw const UpdateException('Güncelleme günlüğü geçersiz');
    }
    out.add(_Entry(rel, m['hadOld'] == true));
  }
  return out;
}

Future<void> _rollback(File journal, Directory install) async {
  final installRoot = install.absolute.path;
  final j = jsonDecode(await journal.readAsString()) as Map<String, dynamic>;
  final entries = _readEntries(j, installRoot);
  for (final e in entries.reversed) {
    final target = File(_join(installRoot, e.rel));
    final old = File('${target.path}$kOldSuffix');
    if (e.hadOld) {
      if (await old.exists()) {
        if (await target.exists()) await target.delete();
        await old.rename(target.path);
      }
    } else if (await target.exists()) {
      await target.delete();
    }
  }
}

/// Tamamlanmis bir degisikligi geri alir (ornegin yeni surum baslatilamazsa).
Future<void> revertSwap(File journal, Directory install) async {
  await _rollback(journal, install);
  await journal.delete();
}

/// Gecici `.old-update` dosyalarini siler (calisan eski .exe kilitliyse atlar).
Future<void> sweepOldFiles(Directory install) async {
  if (!await install.exists()) return;
  await for (final e in install.list(recursive: true, followLinks: false)) {
    if (e is File && e.path.endsWith(kOldSuffix)) {
      try {
        await e.delete();
      } catch (_) {}
    }
  }
}

enum RecoveryOutcome { none, completed, rolledBack, failed }

class RecoveryResult {
  const RecoveryResult(this.outcome, {this.from, this.to});

  final RecoveryOutcome outcome;
  final String? from;
  final String? to;
}

/// Uygulama acilirken cagrilir.
/// - Yarim kalmis degisiklik varsa eski surumu geri getirir.
/// - Tamamlanmis degisiklik varsa gecici dosyalari temizler.
Future<RecoveryResult> recoverUpdate(File journal, Directory install) async {
  if (!await journal.exists()) {
    await sweepOldFiles(install);
    return const RecoveryResult(RecoveryOutcome.none);
  }
  Map<String, dynamic> j;
  try {
    j = jsonDecode(await journal.readAsString()) as Map<String, dynamic>;
  } catch (_) {
    await journal.delete();
    return const RecoveryResult(RecoveryOutcome.failed);
  }
  final from = j['from'] as String?;
  final to = j['to'] as String?;
  try {
    if (j['phase'] == _phaseSwapping) {
      await _rollback(journal, install);
      await journal.delete();
      await sweepOldFiles(install);
      return RecoveryResult(RecoveryOutcome.rolledBack, from: from, to: to);
    }
    await journal.delete();
    await sweepOldFiles(install);
    return RecoveryResult(RecoveryOutcome.completed, from: from, to: to);
  } catch (_) {
    return RecoveryResult(RecoveryOutcome.failed, from: from, to: to);
  }
}
