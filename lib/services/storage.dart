import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import 'backup.dart' show kPerSourceKeys;
import 'cat_counts.dart';
import 'epg_cache.dart';
import 'library_prefs.dart';
import 'migrations.dart';
import 'secret_store.dart';
import 'secrets.dart';

class CachedList {
  const CachedList(this.channels, this.epgUrl);

  final List<Channel> channels;
  final String? epgUrl;
}

class _EncodeJob {
  const _EncodeJob(this.list, this.masker);

  final CachedList list;
  final UrlMasker masker;
}

class _DecodeJob {
  const _DecodeJob(this.text, this.masker);

  final String text;
  final UrlMasker masker;
}

// Buyuk listeler (yuz binlerce film) arayuzu dondurmasin diye ayri isolate'ta.
CachedList _decodeCache(_DecodeJob job) {
  final j = job.masker.unmaskJson(jsonDecode(job.text)) as Map<String, dynamic>;
  final list = (j['channels'] as List)
      .map((e) => Channel.fromJson(e as Map<String, dynamic>))
      .toList();
  return CachedList(list, j['epgUrl'] as String?);
}

String _encodeCache(_EncodeJob job) => jsonEncode(job.masker.maskJson({
      'epgUrl': job.list.epgUrl,
      'channels': job.list.channels.map((e) => e.toJson()).toList(),
    }));

const String _kIndexKey = 'sources_v2';
const String _kLegacyKey = 'sources';

/// Ayarlar (SharedPreferences), kanal listesi onbellegi (dosya) ve gizli
/// bilgiler (guvenli depo).
///
/// Kaynagin sunucu adresi, kullanici adi, sifresi ve EPG adresi yalnizca
/// guvenli depoda durur; SharedPreferences'ta sadece id, ad ve tur vardir.
/// Onbellek, favori ve son izlenenlerdeki oynatma adreslerinde bu degerler
/// `{{IPTV:X}}` yer tutucusuna cevrilerek yazilir.
class Storage {
  Storage({SecretStore? secrets}) : _secrets = secrets ?? FlutterSecretStore();

  final SecretStore _secrets;
  late SharedPreferences _p;

  final Map<String, UrlMasker> _maskers = {};

  // Guvenli depodan okunamayan kaynaklar: bunlarin gizli alanlari bos
  // gorundugu icin uzerine yazilmamali.
  final Set<String> _unreadable = {};

  /// Son [loadSources] sirasinda olusan uyari (kullaniciya gosterilir).
  String? warning;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
  }

  UrlMasker _m(String id) => _maskers[id] ?? UrlMasker.none;

  /// Hata metinlerini temizlemek icin butun kaynaklarin maskeleyicileri.
  Iterable<UrlMasker> get allMaskers => _maskers.values;

  void _register(List<PlaylistSource> list) {
    _maskers
      ..clear()
      ..addEntries([
        for (final s in list) MapEntry(s.id, UrlMasker.forSource(s)),
      ]);
  }

  // ---------------------------------------------------------------- Kaynaklar

  Future<List<PlaylistSource>> loadSources() async {
    warning = null;
    _unreadable.clear();
    final list = await _loadSourcesInner();
    // Eski acik metin kayit hala duruyorsa yerlesim henuz guncel degildir;
    // surum adimlari yalnizca guncel yerlesim uzerinde calisir.
    if (_p.getString(_kLegacyKey) == null) {
      final w = await runMigrations(MigrationContext(_p, _secrets));
      warning ??= w;
    }
    return list;
  }

  Future<List<PlaylistSource>> _loadSourcesInner() async {
    final idx = _p.getString(_kIndexKey);
    if (idx != null) return _loadIndexed(idx);
    final legacy = _p.getString(_kLegacyKey);
    if (legacy != null) return _migrate(legacy);
    return [];
  }

  List<Map<String, dynamic>> _parseIndex(String raw) {
    try {
      return [
        for (final e in jsonDecode(raw) as List) Map<String, dynamic>.from(e as Map),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<List<PlaylistSource>> _loadIndexed(String raw) async {
    final out = <PlaylistSource>[];
    for (final idx in _parseIndex(raw)) {
      final id = idx['id'];
      if (id is! String) continue;
      final secrets = <String, String>{};
      try {
        for (final f in kSecretFields) {
          final v = await _secrets.read(secretKey(id, f));
          if (v != null) secrets[f] = v;
        }
      } on SecretStoreException {
        _unreadable.add(id);
        warning = 'Güvenli depoya erişilemedi. Kayıtlı şifreler okunamıyor. '
            'Kaynağı silip yeniden ekleyebilirsin.';
      }
      try {
        out.add(joinSource(idx, secrets));
      } catch (_) {
        // Bozuk kayit: atla.
      }
    }
    _register(out);
    return out;
  }

  /// Eski surumdeki acik metin `sources` kaydini guvenli depoya tasir.
  /// Once yazar ve geri okuyup dogrular; yalnizca basarili olursa acik metni
  /// siler. Basarisiz olursa eski kaydi korur ve uyari verir.
  Future<List<PlaylistSource>> _migrate(String raw) async {
    final List<PlaylistSource> legacy;
    try {
      legacy = [
        for (final e in jsonDecode(raw) as List)
          PlaylistSource.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
    _register(legacy);
    try {
      await _writeSecrets(legacy);
      await _writeIndex(legacy);
      await _p.remove(_kLegacyKey);
    } on SecretStoreException {
      warning = 'Şifreler güvenli depoya taşınamadı. Eski kayıt korunuyor, '
          'sonraki açılışta tekrar denenecek.';
      return legacy;
    }
    await _scrub(legacy);
    return legacy;
  }

  /// Tasimadan sonra: favori ve son izlenenleri maskeli olarak yeniden yazar,
  /// eski (acik adresli) onbellek dosyasini siler.
  Future<void> _scrub(List<PlaylistSource> list) async {
    for (final s in list) {
      try {
        await saveFavorites(s.id, loadFavorites(s.id).values);
        await saveRecents(s.id, loadRecents(s.id));
        await _deleteCacheFile(s.id);
      } catch (_) {
        warning ??= 'Eski önbellek temizlenemedi.';
      }
    }
  }

  Future<void> _writeSecrets(List<PlaylistSource> list) async {
    for (final s in list) {
      if (_unreadable.contains(s.id)) continue;
      final have = secretsOf(s);
      for (final f in kSecretFields) {
        final key = secretKey(s.id, f);
        final v = have[f];
        if (v == null) {
          await _secrets.delete(key);
          continue;
        }
        await _secrets.write(key, v);
        if (await _secrets.read(key) != v) {
          throw const SecretStoreException('Güvenli depo doğrulaması başarısız');
        }
      }
    }
  }

  Future<void> _writeIndex(List<PlaylistSource> list) => _p.setString(
        _kIndexKey,
        jsonEncode([for (final s in list) indexOf(s)]),
      );

  Future<void> _deleteSecrets(String id) async {
    for (final f in kSecretFields) {
      await _secrets.delete(secretKey(id, f));
    }
  }

  /// Kaynak listesini kaydeder; sifreler guvenli depoya, gerisi tercihlere.
  /// Guvenli depo yazilamazsa [SecretStoreException] atar ve acik metne
  /// geri donmez.
  Future<void> saveSources(List<PlaylistSource> sources) async {
    final oldIds = [
      for (final e in _parseIndex(_p.getString(_kIndexKey) ?? '[]'))
        if (e['id'] is String) e['id'] as String,
    ];
    try {
      await _writeSecrets(sources);
      await _writeIndex(sources);
    } on SecretStoreException {
      for (final s in sources) {
        if (!oldIds.contains(s.id)) {
          try {
            await _deleteSecrets(s.id);
          } catch (_) {}
        }
      }
      rethrow;
    }
    await _p.remove(_kLegacyKey);
    final keep = {for (final s in sources) s.id};
    for (final id in oldIds) {
      if (!keep.contains(id)) {
        try {
          await _deleteSecrets(id);
        } catch (_) {}
      }
    }
    _register(sources);
  }

  // ----------------------------------------------------- Favori, son izlenen

  /// Favoriler kaynak basina, icerigin kendisiyle saklanir (film/dizi
  /// listeleri tamamen yuklenmedigi icin yalnizca anahtar yetmez).
  Map<String, Channel> loadFavorites(String sourceId) {
    final m = _m(sourceId);
    final out = <String, Channel>{};
    for (final raw in _p.getStringList('fav_$sourceId') ?? const <String>[]) {
      try {
        final c = Channel.fromJson(
          m.unmaskJson(jsonDecode(raw)) as Map<String, dynamic>,
        );
        out[c.key] = c;
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveFavorites(String sourceId, Iterable<Channel> items) {
    final m = _m(sourceId);
    return _p.setStringList(
      'fav_$sourceId',
      [for (final c in items) jsonEncode(m.maskJson(c.toJson()))],
    );
  }

  /// Son izlenenler (kaynak basina).
  List<Channel> loadRecents(String sourceId) {
    final m = _m(sourceId);
    final out = <Channel>[];
    for (final raw in _p.getStringList('rec_$sourceId') ?? const <String>[]) {
      try {
        out.add(Channel.fromJson(
          m.unmaskJson(jsonDecode(raw)) as Map<String, dynamic>,
        ));
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveRecents(String sourceId, List<Channel> items) {
    final m = _m(sourceId);
    return _p.setStringList(
      'rec_$sourceId',
      [for (final c in items) jsonEncode(m.maskJson(c.toJson()))],
    );
  }

  // ------------------------------------------------- Film/dizi kategori sayilari

  /// Sunucudan sayilmis kategori adetleri (kaynak ve tur basina; gizli bilgi yok).
  CatCountsCache? loadCatCounts(String sourceId, ContentType t) {
    final raw = _p.getString('cnt_${sourceId}_${t.name}');
    return raw == null ? null : decodeCatCounts(raw);
  }

  Future<void> saveCatCounts(
    String sourceId,
    ContentType t,
    Map<String, int> counts,
    DateTime at,
  ) =>
      _p.setString('cnt_${sourceId}_${t.name}', encodeCatCounts(counts, at));

  // ------------------------------------------------------------ TMDb anahtari

  static const String _tmdbKeyName = 'iptv.app.tmdb';

  /// TMDb anahtari yalnizca guvenli depoda durur (kaynaktan bagimsiz).
  Future<String?> readTmdbKey() async {
    try {
      final v = await _secrets.read(_tmdbKeyName);
      return v == null || v.isEmpty ? null : v;
    } on SecretStoreException {
      return null;
    }
  }

  Future<void> writeTmdbKey(String key) async {
    await _secrets.write(_tmdbKeyName, key);
    if (await _secrets.read(_tmdbKeyName) != key) {
      throw const SecretStoreException('Güvenli depo doğrulaması başarısız');
    }
  }

  Future<void> deleteTmdbKey() => _secrets.delete(_tmdbKeyName);

  // ------------------------------------------- Kaldigi yer, gizli kategoriler

  /// Film/bolum ilerlemesi (kaynak basina, en yeni sonda). Oynatma adresleri
  /// favori ve son izlenenlerdeki gibi maskelenerek yazilir.
  List<ProgressEntry> loadProgress(String sourceId) {
    final m = _m(sourceId);
    final out = <ProgressEntry>[];
    for (final raw in _p.getStringList('prog_$sourceId') ?? const <String>[]) {
      try {
        out.add(ProgressEntry.fromJson(
          m.unmaskJson(jsonDecode(raw)) as Map<String, dynamic>,
        ));
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveProgress(String sourceId, Iterable<ProgressEntry> items) {
    final m = _m(sourceId);
    return _p.setStringList(
      'prog_$sourceId',
      [for (final e in items) jsonEncode(m.maskJson(e.toJson()))],
    );
  }

  /// Izlendi olarak isaretlenen film/bolum anahtarlari (kaynak basina, en yeni
  /// sonda). Anahtar oynatma adresidir; favorilerdeki gibi maskelenerek yazilir.
  Set<String> loadWatched(String sourceId) {
    final m = _m(sourceId);
    return {
      for (final raw in _p.getStringList('wat_$sourceId') ?? const <String>[])
        m.unmask(raw),
    };
  }

  Future<void> saveWatched(String sourceId, Iterable<String> keys) {
    final m = _m(sourceId);
    return _p.setStringList('wat_$sourceId', [for (final k in keys) m.mask(k)]);
  }

  /// Yedek icin: kaynagin kayitli listeleri (depoda zaten maskeli halde).
  Map<String, List<String>> exportPerSource(String sourceId) => {
        for (final k in kPerSourceKeys)
          k: List<String>.of(_p.getStringList('${k}_$sourceId') ?? const <String>[]),
      };

  /// Yedekten geri yukleme: verilen listelerin uzerine yazar (bos olanlara dokunmaz).
  Future<void> importPerSource(String sourceId, Map<String, List<String>> lists) async {
    for (final e in lists.entries) {
      if (!kPerSourceKeys.contains(e.key) || e.value.isEmpty) continue;
      await _p.setStringList('${e.key}_$sourceId', e.value);
    }
  }

  /// Gizlenen kategori anahtarlari (yalnizca tur, ulke ve grup adi).
  Set<String> loadHidden(String sourceId) =>
      (_p.getStringList('hid_$sourceId') ?? const <String>[]).toSet();

  Future<void> saveHidden(String sourceId, Set<String> keys) =>
      _p.setStringList('hid_$sourceId', keys.toList()..sort());

  // ------------------------------------------------------------------- Ayarlar

  /// Uygulamanin en son calistigi surum (guncelleme bildirimi icin).
  /// Kullanici ayarlari (AppSettings JSON'u). Gizli bilgi icermez.
  String? get settingsJson => _p.getString('app_settings');

  Future<void> saveSettings(String json) => _p.setString('app_settings', json);

  /// Bu cihazda ogrenilen cozucu yedek kademesi (secret icermez; yedege girmez).
  String? get hwLearn => _p.getString('af_hw');

  Future<void> saveHwLearn(String? v) =>
      v == null ? _p.remove('af_hw') : _p.setString('af_hw', v);

  String? get lastRunVersion => _p.getString('last_version');

  Future<void> setLastRunVersion(String v) => _p.setString('last_version', v);

  String? get activeSourceId => _p.getString('activeSource');

  Future<void> setActiveSourceId(String? id) async {
    if (id == null) {
      await _p.remove('activeSource');
    } else {
      await _p.setString('activeSource', id);
    }
  }

  double get volume => _p.getDouble('volume') ?? 100;

  static const pictureKeys = [
    'brightness',
    'contrast',
    'saturation',
    'gamma',
    'hue',
  ];

  Map<String, int> loadPicture() =>
      {for (final k in pictureKeys) k: _p.getInt('pic_$k') ?? 0};

  Future<void> savePicture(Map<String, int> m) async {
    for (final e in m.entries) {
      await _p.setInt('pic_${e.key}', e.value);
    }
  }

  String? get scaleMode => _p.getString('scale');

  Future<void> saveScaleMode(String name) => _p.setString('scale', name);

  Future<void> saveVolume(double v) => _p.setDouble('volume', v);

  // ------------------------------------------------------------------ Dosyalar

  Future<Directory> _dir() async {
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _cacheFile(String id) async {
    final dir = await _dir();
    return File('${dir.path}${Platform.pathSeparator}cache_$id.json');
  }

  Future<CachedList?> readCache(String id) async {
    try {
      final f = await _cacheFile(id);
      if (!await f.exists()) return null;
      return await compute(
        _decodeCache,
        _DecodeJob(await f.readAsString(), _m(id)),
      );
    } catch (_) {
      return null;
    }
  }

  /// Onbellekteki listenin son yazilma zamani (son basarili indirme); yoksa null.
  Future<DateTime?> cacheTime(String id) async {
    try {
      final f = await _cacheFile(id);
      if (!await f.exists()) return null;
      return await f.lastModified();
    } catch (_) {
      return null;
    }
  }

  Future<void> writeCache(
    String id,
    List<Channel> channels,
    String? epgUrl,
  ) async {
    try {
      final f = await _cacheFile(id);
      await f.writeAsString(
        await compute(_encodeCache, _EncodeJob(CachedList(channels, epgUrl), _m(id))),
      );
    } catch (_) {
      // Onbellek yazilamazsa uygulama yine de calisir.
    }
  }

  // --- Takilma gecmisi: kucuk bir JSON dosyasi (adres/sifre icermez).

  Future<File> _journalFile() async {
    final dir = await _dir();
    return File('${dir.path}${Platform.pathSeparator}stall_journal.json');
  }

  Future<String?> readJournal() async {
    try {
      final f = await _journalFile();
      if (!await f.exists() || await f.length() > 512 * 1024) return null;
      return await f.readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<void> writeJournal(String text) async {
    try {
      await (await _journalFile()).writeAsString(text);
    } catch (_) {
      // Yazilamazsa uygulama yine de calisir.
    }
  }

  // --- Oturum izi: cokme sonrasi son bellek/ekran durumunu gostermek icin.

  Future<File> _traceFile() async {
    final dir = await _dir();
    return File('${dir.path}${Platform.pathSeparator}session_trace.json');
  }

  Future<String?> readTrace() async {
    try {
      final f = await _traceFile();
      if (!await f.exists() || await f.length() > 16 * 1024) return null;
      return await f.readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<void> writeTrace(String text) async {
    try {
      await (await _traceFile()).writeAsString(text);
    } catch (_) {
      // Yazilamazsa uygulama yine de calisir.
    }
  }

  // --- EPG onbellegi: acilista rehberi yeniden indirmemek icin diske yazilir.

  Future<File> _epgFile(String id) async {
    final dir = await _dir();
    return File('${dir.path}${Platform.pathSeparator}epg_$id.json');
  }

  /// Diskteki EPG ve son yazilma zamani; yoksa, bozuksa ya da cok buyukse null.
  Future<(Map<String, List<Programme>>, DateTime)?> readEpgCache(String id) async {
    try {
      final f = await _epgFile(id);
      if (!await f.exists() || await f.length() > kMaxEpgCacheBytes) return null;
      final at = await f.lastModified();
      final data = await compute(decodeEpgCache, await f.readAsString());
      return data == null ? null : (data, at);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeEpgCache(String id, Map<String, List<Programme>> data) async {
    try {
      final f = await _epgFile(id);
      final text = await compute(encodeEpgCache, data);
      if (text.length > kMaxEpgCacheBytes) {
        if (await f.exists()) await f.delete();
        return;
      }
      await f.writeAsString(text);
    } catch (_) {
      // Yazilamazsa uygulama yine de calisir; rehber bir sonraki sefer indirilir.
    }
  }

  Future<void> _deleteCacheFile(String id) async {
    try {
      final f = await _cacheFile(id);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> deleteCache(String id) async {
    await _deleteCacheFile(id);
    try {
      final e = await _epgFile(id);
      if (await e.exists()) await e.delete();
    } catch (_) {}
    try {
      final dir = await _dir();
      final m3u = File('${dir.path}${Platform.pathSeparator}m3u_$id.m3u');
      if (await m3u.exists()) await m3u.delete();
    } catch (_) {}
    await _p.remove('fav_$id');
    await _p.remove('rec_$id');
    await _p.remove('prog_$id');
    await _p.remove('hid_$id');
    await _p.remove('wat_$id');
    for (final t in ContentType.values) {
      await _p.remove('cnt_${id}_${t.name}');
    }
  }

  /// Secilen M3U dosyasini uygulamanin kendi klasorune kopyalar
  /// (Android'de secici gecici bir kopya verir).
  Future<String> importFile(String id, String path) async {
    final dir = await _dir();
    final dest = File('${dir.path}${Platform.pathSeparator}m3u_$id.m3u');
    await File(path).copy(dest.path);
    return dest.path;
  }
}
