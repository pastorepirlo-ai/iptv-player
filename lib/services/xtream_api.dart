import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import 'cat_counts.dart';
import 'country.dart';
import 'item_info.dart';
import 'live_cats.dart';
import 'net_guard.dart';
import 'url_guard.dart';
import 'xtream_account.dart';

dynamic _decodeJson(Uint8List bytes) =>
    jsonDecode(utf8.decode(bytes, allowMalformed: true));

final RegExp _yearRe = RegExp(r'[\(\[ ]((?:19|20)\d{2})[\)\] ]*$');

/// Xtream Codes uyumlu panellerden canli kanal, film ve dizi listesini ceker.
class XtreamApi {
  XtreamApi({
    required String server,
    required this.username,
    required this.password,
    this.userAgent,
  }) : server = normalizeServer(server);

  final String server;
  final String username;
  final String password;

  /// Ozel User-Agent (null: uygulamanin varsayilani).
  final String? userAgent;

  static String normalizeServer(String input) {
    var s = input.trim();
    if (!s.contains('://')) s = 'http://$s';
    for (final tail in const [
      '/player_api.php',
      '/get.php',
      '/xmltv.php',
      '/panel_api.php',
    ]) {
      final i = s.indexOf(tail);
      if (i > 0) s = s.substring(0, i);
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  String get epgUrl =>
      '$server/xmltv.php?username=${Uri.encodeQueryComponent(username)}&password=${Uri.encodeQueryComponent(password)}';

  String get _u => Uri.encodeComponent(username);
  String get _p => Uri.encodeComponent(password);

  /// Saglayici yerel agdaysa gorsel adresleri de yerel olabilir.
  bool get _localServer => urlHostIsLocal(server);

  /// Saglayicinin yolladigi gorsel adresi: web adresi degilse ya da internetteki
  /// bir saglayici yerel aga isaret ediyorsa atilir.
  String? _img(Object? v) {
    final s = _clean(v);
    if (s == null) return null;
    return checkWebUrl(s, allowLocal: _localServer).ok ? s : null;
  }

  Uri _apiUri(String action, [Map<String, String>? extra]) {
    final v = checkWebUrl(server, allowLocal: true);
    if (!v.ok) throw NetGuardException(v.reason);
    return Uri.parse('$server/player_api.php').replace(queryParameters: {
      'username': username,
      'password': password,
      if (action.isNotEmpty) 'action': action,
      ...?extra,
    });
  }

  Future<dynamic> _get(String action, [Map<String, String>? extra]) async {
    final uri = _apiUri(action, extra);
    final client = http.Client();
    try {
      return await _fetch(client, uri).timeout(const Duration(seconds: 120));
    } finally {
      client.close();
    }
  }

  Future<dynamic> _fetch(http.Client client, Uri uri) async {
    final req = http.Request('GET', uri)
      ..headers['User-Agent'] = userAgent ?? kUserAgent;
    final res = await client.send(req);
    if (res.statusCode != 200) {
      throw Exception('Sunucu hata verdi (${res.statusCode})');
    }
    final len = res.contentLength;
    if (len != null && len > kMaxApiBytes) {
      throw const NetGuardException('Sunucu yanıtı çok büyük, okuma durduruldu');
    }
    final bytes = await readLimited(res.stream, kMaxApiBytes, what: 'Sunucu yanıtı');
    ensureNotMarkup(bytes);
    // Film listeleri onlarca MB olabilir; arayuzu dondurmamak icin ayri isolate.
    if (bytes.length > 200000) {
      return compute(_decodeJson, bytes);
    }
    return _decodeJson(bytes);
  }

  /// Kullanici adi/sifre dogru mu ve hesap aktif mi kontrol eder.
  Future<void> authenticate() async {
    final data = await _get('');
    if (data is! Map) throw Exception('Sunucu yanıtı anlaşılamadı');
    final info = data['user_info'];
    if (info is! Map || info['auth']?.toString() != '1') {
      throw Exception('Kullanıcı adı veya şifre hatalı');
    }
    final status = info['status']?.toString();
    if (status != null &&
        status.isNotEmpty &&
        status.toLowerCase() != 'active') {
      throw Exception('Hesap durumu: $status');
    }
  }

  /// Hesap bilgisi (bitis tarihi, baglanti limiti). Okunamazsa null.
  Future<XtreamAccount?> account() async => parseXtreamAccount(await _get(''));

  Future<Map<String, String>> _categories(String action) async {
    final cats = <String, String>{};
    final data = await _get(action);
    if (data is List) {
      for (final c in data) {
        if (c is Map) {
          cats[c['category_id'].toString()] =
              (c['category_name'] ?? '').toString();
        }
      }
    }
    return cats;
  }

  /// Unix saniyesi olarak gelen sayi ("1700000000" ya da sayi); yoksa null.
  int? _epoch(Object? v) {
    final n = int.tryParse((v ?? '').toString().trim());
    return n == null || n <= 0 ? null : n;
  }

  String? _clean(Object? v) {
    final s = (v ?? '').toString().trim();
    return s.isEmpty ? null : s;
  }

  String? _yearOf(Map s, String name) {
    final y = _clean(s['year']) ?? _clean(s['releaseDate']) ?? _clean(s['releasedate']);
    if (y != null && y.length >= 4 && int.tryParse(y.substring(0, 4)) != null) {
      return y.substring(0, 4);
    }
    return _yearRe.firstMatch(name)?.group(1);
  }

  Future<List<Channel>> liveChannels(GeoClassifier geo) async {
    final cats = await _categories('get_live_categories');
    final data = await _get('get_live_streams');
    if (data is! List) throw Exception('Kanal listesi alınamadı');

    // Saglayicinin kategori sirasi (get_live_categories sirasi) korunur.
    final order = <String, int>{};
    for (final id in cats.keys) {
      order[id] = order.length;
    }

    final out = <Channel>[];
    for (final s in data) {
      if (s is! Map) continue;
      final id = s['stream_id']?.toString();
      if (id == null || id.isEmpty) continue;
      final name = (s['name'] ?? '').toString().trim();
      final catId = s['category_id']?.toString();
      final rawCat = (cats[catId] ?? '').trim();
      final tag = geo.classify(rawCat, name);
      out.add(Channel(
        name: name.isEmpty ? 'Kanal $id' : name,
        url: '$server/live/$_u/$_p/${safeSegment(id)}.ts',
        altUrl: '$server/live/$_u/$_p/${safeSegment(id)}.m3u8',
        group: tag.group,
        country: tag.country,
        type: ContentType.live,
        logo: _img(s['stream_icon']),
        tvgId: _clean(s['epg_channel_id']),
        catId: catId,
        catName: rawCat.isEmpty ? kLiveOtherCat : rawCat,
        catOrder: rawCat.isEmpty ? cats.length : order[catId] ?? cats.length,
      ));
    }
    return out;
  }

  Future<List<LazyCat>> _lazyCats(
    String action,
    ContentType type,
    GeoClassifier geo,
  ) async {
    final data = await _get(action);
    final out = <LazyCat>[];
    if (data is List) {
      for (final c in data) {
        if (c is! Map) continue;
        final id = c['category_id']?.toString();
        if (id == null || id.isEmpty) continue;
        final raw = (c['category_name'] ?? '').toString().trim();
        final tag = geo.classify(raw, '');
        out.add(LazyCat(
          id: id,
          type: type,
          country: tag.country,
          group: tag.group,
          name: raw,
          order: out.length,
        ));
      }
    }
    return out;
  }

  Future<List<LazyCat>> movieCategories(GeoClassifier geo) =>
      _lazyCats('get_vod_categories', ContentType.movie, geo);

  Future<List<LazyCat>> seriesCategories(GeoClassifier geo) =>
      _lazyCats('get_series_categories', ContentType.series, geo);

  /// Film ya da dizi kategorilerinin icerik sayilari (kategori no -> adet).
  /// Tum liste tek istekle istenir ama bellege alinmaz; akarken yalnizca
  /// "category_id" alanlari sayilir. Yanit boyut ve sure sinirina tabidir.
  Future<Map<String, int>> categoryCounts(ContentType type) async {
    final action = type == ContentType.movie ? 'get_vod_streams' : 'get_series';
    final uri = _apiUri(action);
    final client = http.Client();
    try {
      final req = http.Request('GET', uri)
        ..headers['User-Agent'] = userAgent ?? kUserAgent;
      final res = await client.send(req).timeout(const Duration(seconds: 120));
      if (res.statusCode != 200) {
        throw Exception('Sunucu hata verdi (${res.statusCode})');
      }
      final len = res.contentLength;
      if (len != null && len > kMaxApiBytes) {
        throw const NetGuardException('Sunucu yanıtı çok büyük, okuma durduruldu');
      }
      var first = true;
      final guarded = limitStream(
        res.stream,
        kMaxApiBytes,
        what: 'Sunucu yanıtı',
        maxTime: kMaxCountTime,
      ).map((chunk) {
        if (first) {
          first = false;
          ensureNotMarkup(chunk);
        }
        return chunk;
      });
      final counts = await countCategoryIds(guarded);
      if (counts.isEmpty) throw Exception('Kategori sayıları alınamadı');
      return counts;
    } finally {
      client.close();
    }
  }

  /// Tek bir film kategorisinin icerigi.
  Future<List<Channel>> moviesIn(LazyCat cat) async {
    final data = await _get('get_vod_streams', {'category_id': cat.id});
    if (data is! List) return [];

    final out = <Channel>[];
    for (final s in data) {
      if (s is! Map) continue;
      final id = s['stream_id']?.toString();
      if (id == null || id.isEmpty) continue;
      final name = (s['name'] ?? '').toString().trim();
      final ext = safeExtension(_clean(s['container_extension']));
      out.add(Channel(
        name: name.isEmpty ? 'Film $id' : name,
        url: '$server/movie/$_u/$_p/${safeSegment(id)}.$ext',
        group: cat.group,
        country: cat.country,
        type: ContentType.movie,
        logo: _img(s['stream_icon']),
        rating: _clean(s['rating']),
        year: _yearOf(s, name),
        catId: cat.id,
        catName: cat.title,
        catOrder: cat.order,
        added: _epoch(s['added']),
      ));
    }
    return out;
  }

  /// Tek bir dizi kategorisinin icerigi.
  Future<List<Channel>> seriesIn(LazyCat cat) async {
    final data = await _get('get_series', {'category_id': cat.id});
    if (data is! List) return [];

    final out = <Channel>[];
    for (final s in data) {
      if (s is! Map) continue;
      final id = s['series_id']?.toString();
      if (id == null || id.isEmpty) continue;
      final name = (s['name'] ?? '').toString().trim();
      out.add(Channel(
        name: name.isEmpty ? 'Dizi $id' : name,
        url: '',
        seriesId: id,
        group: cat.group,
        country: cat.country,
        type: ContentType.series,
        logo: _img(s['cover']),
        plot: _clean(s['plot']),
        rating: _clean(s['rating']),
        year: _yearOf(s, name),
        catId: cat.id,
        catName: cat.title,
        catOrder: cat.order,
        added: _epoch(s['last_modified']) ?? _epoch(s['added']),
      ));
    }
    return out;
  }

  /// Filmin konusu, turu, oyunculari (get_vod_info). Bilgi yoksa null.
  Future<ItemInfo?> vodInfo(String vodId) async =>
      parseVodInfo(await _get('get_vod_info', {'vod_id': vodId}));

  /// Bir dizinin tum bolumleri (sezon sirasiyla).
  Future<List<Episode>> seriesEpisodes(String seriesId) async =>
      (await seriesData(seriesId)).episodes;

  /// Dizinin bolumleri ve ozet bilgisi (tek istekle).
  Future<SeriesData> seriesData(String seriesId) async {
    final data = await _get('get_series_info', {'series_id': seriesId});
    if (data is! Map) return const SeriesData([], null);
    final eps = data['episodes'];
    final out = <Episode>[];

    void addAll(Object? list, int? seasonHint) {
      if (list is! List) return;
      for (final e in list) {
        if (e is! Map) continue;
        final id = e['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final ext = safeExtension(_clean(e['container_extension']));
        final season =
            int.tryParse(e['season']?.toString() ?? '') ?? seasonHint ?? 1;
        final number =
            int.tryParse(e['episode_num']?.toString() ?? '') ?? (out.length + 1);
        final info = e['info'] is Map ? e['info'] as Map : null;
        out.add(Episode(
          title: _clean(e['title']) ?? 'Bölüm $number',
          season: season,
          number: number,
          url: '$server/series/$_u/$_p/${safeSegment(id)}.$ext',
          plot: _clean(info?['plot']),
          duration: _clean(info?['duration']),
        ));
      }
    }

    if (eps is Map) {
      eps.forEach((k, v) => addAll(v, int.tryParse(k.toString())));
    } else if (eps is List) {
      if (eps.isNotEmpty && eps.first is List) {
        for (final v in eps) {
          addAll(v, null);
        }
      } else {
        addAll(eps, null);
      }
    }
    out.sort((a, b) {
      final c = a.season.compareTo(b.season);
      return c != 0 ? c : a.number.compareTo(b.number);
    });
    return SeriesData(out, parseInfoMap(data['info']));
  }
}
