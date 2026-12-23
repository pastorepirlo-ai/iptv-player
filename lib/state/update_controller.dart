import 'dart:io';

import 'package:flutter/foundation.dart';

import '../services/update_install.dart';
import '../services/updater.dart';
import '../version.dart';

enum UpdatePhase { idle, checking, upToDate, available, downloading, installing, error }

/// Surum penceresinin guncelleme durumu. Hicbir sey kendiliginden indirilmez
/// ya da kurulmaz: denetim ve kurulum kullanici dugmesiyle baslar.
class UpdateController extends ChangeNotifier {
  UpdateController({
    UpdateService? service,
    UpdatePlatform? platform,
    String? androidAbi,
    String currentVersion = kAppVersion,
    Future<Directory> Function(UpdatePlatform p)? workDir,
    Future<void> Function(File pkg, ReleaseInfo r, UpdatePlatform p)? installer,
  })  : _service = service ?? UpdateService(),
        platform = platform ?? currentUpdatePlatform(),
        _abi = androidAbi ?? currentAndroidAbi(),
        _current = currentVersion,
        _workDir = workDir ?? updateWorkDir,
        _installer = installer ?? installPackage;

  final UpdateService _service;
  final String? _abi;
  final String _current;
  final Future<Directory> Function(UpdatePlatform p) _workDir;
  final Future<void> Function(File pkg, ReleaseInfo r, UpdatePlatform p) _installer;

  /// Bu cihazda guncelleme desteklenmiyorsa null.
  final UpdatePlatform? platform;

  UpdatePhase phase = UpdatePhase.idle;
  ReleaseInfo? release;
  ReleaseAsset? asset;
  String? message;
  double progress = 0;

  bool get busy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.installing;

  /// Pencere kapandi: indirme durur, kurulum baslamaz.
  bool _closed = false;

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  void _set(UpdatePhase p, {String? msg}) {
    phase = p;
    message = msg;
    if (!_closed) notifyListeners();
  }

  Future<void> check() async {
    final p = platform;
    if (p == null || busy) return;
    release = null;
    asset = null;
    _set(UpdatePhase.checking);
    try {
      final r = await _service.latestNewer(_current);
      if (r == null) {
        _set(UpdatePhase.upToDate);
        return;
      }
      final a = pickAsset(r, p, androidAbi: _abi);
      if (a == null) {
        _set(
          UpdatePhase.error,
          msg: 'Sürüm ${r.version} var, ama bu cihaz için paket bulunamadı.',
        );
        return;
      }
      release = r;
      asset = a;
      _set(UpdatePhase.available);
    } on UpdateException catch (e) {
      _set(UpdatePhase.error, msg: e.message);
    } catch (_) {
      _set(UpdatePhase.error, msg: 'Sürüm denetimi başarısız');
    }
  }

  Future<void> downloadAndInstall() async {
    final p = platform;
    final r = release;
    final a = asset;
    if (p == null || r == null || a == null || busy) return;
    progress = 0;
    _set(UpdatePhase.downloading);
    try {
      final dir = await _workDir(p);
      final file = await _service.download(a, dir, onProgress: (got, total) {
        // Hata, indirmeyi keser ve yarim dosyayi sildirir.
        if (_closed) throw const UpdateException('İndirme iptal edildi');
        progress = total == 0 ? 0 : got / total;
        notifyListeners();
      });
      if (_closed) return;
      _set(UpdatePhase.installing);
      await _installer(file, r, p);
      // Android'de kurulum ekrani acildi; Windows'ta bu satira gelinmez.
      _set(
        UpdatePhase.available,
        msg: 'Kurulum ekranı açıldı. Onaylarsan uygulama yenilenir.',
      );
    } on UpdateException catch (e) {
      _set(UpdatePhase.error, msg: e.message);
    } catch (_) {
      _set(UpdatePhase.error, msg: 'Güncelleme tamamlanamadı');
    }
  }
}
