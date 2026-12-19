import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';

class CachedList {
  const CachedList(this.channels, this.epgUrl);

  final List<Channel> channels;
  final String? epgUrl;
}

// Buyuk listeler (yuz binlerce film) arayuzu dondurmasin diye ayri isolate'ta.
CachedList _decodeCache(String text) {
  final j = jsonDecode(text) as Map<String, dynamic>;
  final list = (j['channels'] as List)
      .map((e) => Channel.fromJson(e as Map<String, dynamic>))
      .toList();
  return CachedList(list, j['epgUrl'] as String?);
}

String _encodeCache(CachedList c) => jsonEncode({
      'epgUrl': c.epgUrl,
      'channels': c.channels.map((e) => e.toJson()).toList(),
    });

/// Ayarlar (SharedPreferences) ve kanal listesi onbellegi (dosya).
class Storage {
  late SharedPreferences _p;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
  }

  List<PlaylistSource> loadSources() {
    final raw = _p.getString('sources');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => PlaylistSource.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSources(List<PlaylistSource> sources) =>
      _p.setString('sources', jsonEncode(sources.map((e) => e.toJson()).toList()));

  /// Favoriler kaynak basina, icerigin kendisiyle saklanir (film/dizi
  /// listeleri tamamen yuklenmedigi icin yalnizca anahtar yetmez).
  Map<String, Channel> loadFavorites(String sourceId) {
    final out = <String, Channel>{};
    for (final raw in _p.getStringList('fav_$sourceId') ?? const <String>[]) {
      try {
        final c = Channel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        out[c.key] = c;
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveFavorites(String sourceId, Iterable<Channel> items) =>
      _p.setStringList(
        'fav_$sourceId',
        [for (final c in items) jsonEncode(c.toJson())],
      );

  /// Son izlenenler (kaynak basina).
  List<Channel> loadRecents(String sourceId) {
    final out = <Channel>[];
    for (final raw in _p.getStringList('rec_$sourceId') ?? const <String>[]) {
      try {
        out.add(Channel.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveRecents(String sourceId, List<Channel> items) =>
      _p.setStringList(
        'rec_$sourceId',
        [for (final c in items) jsonEncode(c.toJson())],
      );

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
      return await compute(_decodeCache, await f.readAsString());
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
        await compute(_encodeCache, CachedList(channels, epgUrl)),
      );
    } catch (_) {
      // Onbellek yazilamazsa uygulama yine de calisir.
    }
  }

  Future<void> deleteCache(String id) async {
    try {
      final f = await _cacheFile(id);
      if (await f.exists()) await f.delete();
      await _p.remove('fav_$id');
      await _p.remove('rec_$id');
      final dir = await _dir();
      final m3u = File('${dir.path}${Platform.pathSeparator}m3u_$id.m3u');
      if (await m3u.exists()) await m3u.delete();
    } catch (_) {}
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
