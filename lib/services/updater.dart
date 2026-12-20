/// Surum denetimi, indirme ve dogrulama (ag ve dosya islemleri).
///
/// Guvenlik ilkeleri:
/// - Yalnizca bu deponun GitHub Releases sayfasi kullanilir.
/// - Indirme adresi `https://github.com/<depo>/releases/download/<etiket>/<ad>`
///   bicimine birebir uymiyorsa o dosya yok sayilir.
/// - Indirilen dosya, GitHub'in verdigi SHA-256 degeriyle eslesmezse silinir
///   ve kurulmaz. Deger yoksa kurulum reddedilir (dogrulanamayan dosya kurulmaz).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../version.dart';
import 'net_guard.dart';

const String kUpdateRepo = 'pastorepirlo-ai/iptv-player';
const String _apiLatest =
    'https://api.github.com/repos/$kUpdateRepo/releases/latest';
const String _downloadPrefix = 'https://github.com/$kUpdateRepo/releases/download/';

/// Bundan buyuk paket indirilmez.
const int kMaxUpdateBytes = 400 * 1024 * 1024;

/// Windows paketinin Release'teki adi (CI bunu uretir).
const String kWindowsAssetName = 'iptv-windows.zip';

enum UpdatePlatform { windows, android }

/// Mesaji sabit ve gizli bilgi icermeyen guncelleme hatasi.
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.url,
    required this.size,
    this.sha256,
  });

  final String name;
  final String url;
  final int size;

  /// 64 haneli kucuk harfli SHA-256 (GitHub `digest` alanindan), yoksa null.
  final String? sha256;
}

class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.tag,
    required this.notes,
    required this.pageUrl,
    required this.assets,
  });

  final String version;
  final String tag;
  final String notes;
  final String pageUrl;
  final List<ReleaseAsset> assets;
}

final RegExp _tagRe = RegExp(r'^v?(\d+\.\d+\.\d+)$');
final RegExp _nameRe = RegExp(r'^[A-Za-z0-9._-]{1,100}$');
final RegExp _digestRe = RegExp(r'^sha256:([0-9a-fA-F]{64})$');

/// GitHub `releases/latest` yanitini dogrular ve okur.
/// Taslak, on surum ya da gecersiz etiketli kayit icin null doner.
/// Yapi bozuksa [UpdateException] atar.
ReleaseInfo? parseRelease(Object? json) {
  if (json is! Map) throw const UpdateException('Sürüm bilgisi okunamadı');
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'];
  if (tag is! String) throw const UpdateException('Sürüm bilgisi okunamadı');
  final m = _tagRe.firstMatch(tag);
  if (m == null) return null;

  final assets = <ReleaseAsset>[];
  final raw = json['assets'];
  if (raw is List) {
    for (final a in raw) {
      if (a is! Map) continue;
      final name = a['name'];
      final url = a['browser_download_url'];
      final size = a['size'];
      if (name is! String || url is! String || size is! int) continue;
      if (!_nameRe.hasMatch(name)) continue;
      // Adres tam olarak bu deponun bu etiketine ait olmali.
      if (url != '$_downloadPrefix$tag/$name') continue;
      final d = a['digest'];
      final dm = d is String ? _digestRe.firstMatch(d) : null;
      assets.add(ReleaseAsset(
        name: name,
        url: url,
        size: size,
        sha256: dm?.group(1)!.toLowerCase(),
      ));
    }
  }
  final notes = json['body'];
  return ReleaseInfo(
    version: m.group(1)!,
    tag: tag,
    notes: notes is String ? notes : '',
    pageUrl: 'https://github.com/$kUpdateRepo/releases/tag/$tag',
    assets: assets,
  );
}

/// `dart:ffi` Abi metnini Release'teki APK adinda gecen ABI adina cevirir.
String? androidAbiName(String abi) {
  final a = abi.toLowerCase();
  if (!a.contains('android')) return null;
  if (a.contains('arm64')) return 'arm64-v8a';
  if (a.contains('x64')) return 'x86_64';
  if (a.endsWith('arm')) return 'armeabi-v7a';
  return null;
}

/// Bu cihazin ABI'si (yalnizca Android'de anlamli).
String? currentAndroidAbi() {
  try {
    return androidAbiName(Abi.current().toString());
  } catch (_) {
    return null;
  }
}

UpdatePlatform? currentUpdatePlatform() {
  if (Platform.isWindows) return UpdatePlatform.windows;
  if (Platform.isAndroid) return UpdatePlatform.android;
  return null;
}

/// Bu platform icin Release dosyasini secer; yoksa null.
ReleaseAsset? pickAsset(
  ReleaseInfo r,
  UpdatePlatform p, {
  String? androidAbi,
}) {
  final want = switch (p) {
    UpdatePlatform.windows => kWindowsAssetName,
    UpdatePlatform.android =>
      androidAbi == null ? null : 'app-$androidAbi-release.apk',
  };
  if (want == null) return null;
  for (final a in r.assets) {
    if (a.name == want) return a;
  }
  return null;
}

class UpdateService {
  UpdateService({http.Client? client}) : _c = client ?? http.Client();

  final http.Client _c;

  static const Map<String, String> _headers = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'iptv-player-updater',
  };

  /// Gecerli surumden yeni bir Release varsa dondurur, yoksa null.
  Future<ReleaseInfo?> latestNewer(String currentVersion) async {
    final http.Response res;
    try {
      res = await _c
          .get(Uri.parse(_apiLatest), headers: _headers)
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const UpdateException('Sunucu yanıt vermedi (zaman aşımı)');
    } on SocketException {
      throw const UpdateException('Ağ bağlantısı yok');
    } on http.ClientException {
      throw const UpdateException('Ağ bağlantısı kurulamadı');
    }
    if (res.statusCode == 404) {
      // "Guncelsin" demek yanlis olur: henuz hic Release yayimlanmamis.
      throw const UpdateException('Henüz yayımlanmış bir sürüm bulunamadı');
    }
    if (res.statusCode == 403 || res.statusCode == 429) {
      throw const UpdateException('GitHub istek sınırına ulaşıldı, sonra tekrar dene');
    }
    if (res.statusCode != 200) {
      throw UpdateException('Sürüm denetimi başarısız (HTTP ${res.statusCode})');
    }
    if (res.bodyBytes.length > kMaxReleaseJsonBytes) {
      throw const UpdateException('Sürüm bilgisi beklenenden büyük, okunmadı');
    }
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      throw const UpdateException('Sürüm bilgisi okunamadı');
    }
    final info = parseRelease(body);
    if (info == null) return null;
    return compareVersions(info.version, currentVersion) > 0 ? info : null;
  }

  /// Dosyayi [dir] icine indirir, boyut ve SHA-256 degerini dogrular.
  /// Dogrulama basarisizsa dosya silinir ve [UpdateException] atilir.
  Future<File> download(
    ReleaseAsset a,
    Directory dir, {
    void Function(int received, int total)? onProgress,
  }) async {
    final expected = a.sha256;
    if (expected == null) {
      throw const UpdateException(
        'Sağlama değeri (SHA-256) yok, dosya güvenli doğrulanamadı; kurulmadı',
      );
    }
    if (a.size <= 0 || a.size > kMaxUpdateBytes) {
      throw const UpdateException('Paket boyutu geçersiz');
    }
    await dir.create(recursive: true);
    final part = File('${dir.path}${Platform.pathSeparator}${a.name}.part');
    final dest = File('${dir.path}${Platform.pathSeparator}${a.name}');
    if (await part.exists()) await part.delete();
    if (await dest.exists()) await dest.delete();

    final sink = part.openWrite();
    var sinkOpen = true;
    try {
      final req = http.Request('GET', Uri.parse(a.url))
        ..headers['User-Agent'] = _headers['User-Agent']!;
      final res = await _c.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw UpdateException('İndirme başarısız (HTTP ${res.statusCode})');
      }
      var got = 0;
      await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
        got += chunk.length;
        if (got > a.size) {
          throw const UpdateException('Paket beklenenden büyük, indirme durduruldu');
        }
        sink.add(chunk);
        onProgress?.call(got, a.size);
      }
      await sink.flush();
      await sink.close();
      sinkOpen = false;
      if (got != a.size) {
        throw const UpdateException('Paket eksik indi, kurulmadı');
      }
      final digest = (await sha256.bind(part.openRead()).first).toString();
      if (digest != expected) {
        throw const UpdateException(
          'SHA-256 uyuşmuyor: dosya değişmiş olabilir, kurulmadı',
        );
      }
      await part.rename(dest.path);
      return dest;
    } on TimeoutException {
      throw const UpdateException('İndirme zaman aşımına uğradı');
    } on SocketException {
      throw const UpdateException('Ağ bağlantısı koptu');
    } on http.ClientException {
      throw const UpdateException('Ağ bağlantısı koptu');
    } finally {
      if (sinkOpen) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (await part.exists()) {
        try {
          await part.delete();
        } catch (_) {}
      }
    }
  }
}
