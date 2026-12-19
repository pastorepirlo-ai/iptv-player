import 'dart:convert';

import 'package:http/http.dart' as http;

import 'item_info.dart';

/// TMDb'ye (themoviedb.org) yalnizca film/dizi adi ve yil gonderilir. Liste
/// adresi, kullanici adi ve sifre asla gonderilmez. Hata metinleri sabittir;
/// icinde istek adresi (dolayisiyla anahtar) bulunmaz.
class TmdbException implements Exception {
  const TmdbException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Saglayici adindan temizlenmis arama basligi ve (varsa) yil.
class TitleGuess {
  const TitleGuess(this.title, this.year, {this.strict = false});

  final String title;
  final String? year;

  /// Dil/ulke on eki atilarak uretilen aday: yalnizca adi birebir ayni olan
  /// sonuc kabul edilir (yanlis eslesmeyi onlemek icin).
  final bool strict;

  @override
  String toString() => 'TitleGuess($title, $year, strict: $strict)';
}

final RegExp _qualityRe = RegExp(
  r'\b(?:4K|UHD|FHD|HD|SD|HDR|HEVC|x264|x265|1080p|720p|2160p|480p|BluRay|BRRip|WEB-?DL|WEBRip|DUAL|MULTI|TR\s?DUB|DUBLAJ|ALTYAZILI|T[ÜU]RK[ÇC]E|SUB|DUB)\b',
  caseSensitive: false,
);
final RegExp _bracketRe = RegExp(r'\[[^\]]*\]|\{[^}]*\}');
final RegExp _parenYearRe = RegExp(r'\(\s*((?:19|20)\d{2})\s*\)');
final RegExp _prefixRe = RegExp(r'^\s*\|?[A-Z]{2,3}(?:\|\s*|\s*:\s+|\s*-\s+)');
final RegExp _trailYearRe = RegExp(r'\s((?:19|20)\d{2})\s*$');
final RegExp _spaceRe = RegExp(r'\s+');

String _tidy(String s) => s
    .replaceAll(_spaceRe, ' ')
    .replaceAll(RegExp(r'^[\s\-:|.,]+|[\s\-:|.,]+$'), '')
    .trim();

/// Saglayici adini ("TR - Kurtlar Vadisi (2003) 4K") arama adaylarina cevirir.
/// Ilk aday on ek ve kalite etiketleri temizlenmis olandir; ikincisi yalnizca
/// kalite etiketleri temizlenmis, on eki korunmus olandir (ornek: "NCIS - Los
/// Angeles" icin). Ayni basliklar tekrarlanmaz.
List<TitleGuess> titleCandidates(String raw, {String? yearHint, int? maxYear}) {
  final top = maxYear ?? DateTime.now().year + 1;
  var s = raw.trim();
  if (s.isEmpty) return const [];
  if (!s.contains(' ') && (s.contains('.') || s.contains('_'))) {
    s = s.replaceAll(RegExp(r'[._]'), ' ');
  }

  String? year;
  final py = _parenYearRe.firstMatch(s);
  if (py != null) {
    year = py.group(1);
    s = s.replaceAll(_parenYearRe, ' ');
  }
  s = s.replaceAll(_bracketRe, ' ').replaceAll(_qualityRe, ' ');
  s = _tidy(s);

  final ty = _trailYearRe.firstMatch(s);
  if (ty != null) {
    final y = int.parse(ty.group(1)!);
    final rest = _tidy(s.substring(0, ty.start));
    if (rest.isNotEmpty && y <= top) {
      year ??= ty.group(1);
      s = rest;
    }
  }
  year ??= (yearHint != null && RegExp(r'^\d{4}$').hasMatch(yearHint)) ? yearHint : null;

  final out = <TitleGuess>[];
  void add(String t, {required bool strict}) {
    final v = _tidy(t);
    if (v.isEmpty) return;
    if (out.any((g) => g.title.toLowerCase() == v.toLowerCase())) return;
    out.add(TitleGuess(v, year, strict: strict));
  }

  final stripped = _tidy(s.replaceFirst(_prefixRe, ''));
  add(stripped, strict: stripped != s);
  add(s, strict: false);
  return out;
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

/// Arama sonuclarindan uygun olani secer: once adi birebir ayni olan; [strict]
/// degilse ad birbirini iceriyorsa (en az 4 harf) ilk uyan. Uygun sonuc yoksa
/// null doner: yanlis bir konu gostermektense hic gostermemek daha iyidir.
Map? pickBestResult(
  Object? results,
  String wanted, {
  required bool tv,
  bool strict = false,
}) {
  if (results is! List) return null;
  final w = _norm(wanted);
  if (w.isEmpty) return null;
  final list = [for (final r in results) if (r is Map) r];
  List<String> namesOf(Map r) => [
        for (final k in tv ? ['name', 'original_name'] : ['title', 'original_title'])
          if (r[k] != null) _norm(r[k].toString()),
      ];
  for (final r in list) {
    if (namesOf(r).contains(w)) return r;
  }
  if (strict) return null;
  for (final r in list) {
    for (final n in namesOf(r)) {
      final short = n.length < w.length ? n : w;
      if (short.length >= 4 && (n.contains(w) || w.contains(n))) return r;
    }
  }
  return null;
}

String? _str(Object? v) {
  if (v == null || v is Map || v is List) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

List<String> _names(Object? list, {String key = 'name', int max = 8, bool Function(Map)? where}) {
  if (list is! List) return const [];
  final out = <String>[];
  for (final e in list) {
    if (e is! Map) continue;
    if (where != null && !where(e)) continue;
    final n = _str(e[key]);
    if (n != null && !out.contains(n)) out.add(n);
    if (out.length >= max) break;
  }
  return out;
}

/// TMDb film/dizi ayrinti yanitini [ItemInfo]'ya cevirir.
ItemInfo? parseTmdbDetails(Object? raw, {required bool tv}) {
  if (raw is! Map) return null;
  final genres = _names(raw['genres'], max: 6);
  final cast = _names(raw['credits'] is Map ? (raw['credits'] as Map)['cast'] : null, max: 8);
  final directors = tv
      ? _names(raw['created_by'], max: 3)
      : _names(
          raw['credits'] is Map ? (raw['credits'] as Map)['crew'] : null,
          max: 3,
          where: (m) => m['job'] == 'Director',
        );

  final date = _str(raw[tv ? 'first_air_date' : 'release_date']);
  final year = date != null && date.length >= 4 && int.tryParse(date.substring(0, 4)) != null
      ? date.substring(0, 4)
      : null;

  final vote = raw['vote_average'];
  final v = vote is num ? vote.toDouble() : double.tryParse(vote?.toString() ?? '');
  final rating = v == null || v <= 0 ? null : v.toStringAsFixed(1);

  int? minutes;
  if (tv) {
    final rt = raw['episode_run_time'];
    if (rt is List && rt.isNotEmpty && rt.first is num) minutes = (rt.first as num).toInt();
  } else {
    final rt = raw['runtime'];
    if (rt is num) minutes = rt.toInt();
  }

  final poster = _str(raw['poster_path']);
  final info = ItemInfo(
    plot: _str(raw['overview']),
    genre: genres.isEmpty ? null : genres.join(', '),
    cast: cast.isEmpty ? null : cast.join(', '),
    director: directors.isEmpty ? null : directors.join(', '),
    year: year,
    rating: rating,
    duration: minutes != null && minutes > 0 ? '$minutes dk' : null,
    poster: poster == null ? null : 'https://image.tmdb.org/t/p/w342$poster',
  );
  return info.isEmpty ? null : info;
}

/// TMDb istemcisi. [key] v3 API anahtari (32 karakter) ya da "API Read Access
/// Token"dir (uzun, "eyJ" ile baslar); ikincisi basliktan gonderilir.
class TmdbClient {
  TmdbClient(this.key, {http.Client? client}) : _http = client ?? http.Client();

  final String key;
  final http.Client _http;

  static const String _host = 'api.themoviedb.org';

  bool get _bearer => key.length > 40;

  Future<dynamic> _get(String path, Map<String, String> q) async {
    final uri = Uri.https(_host, '/3$path', {
      ...q,
      if (!_bearer) 'api_key': key,
    });
    final http.Response res;
    try {
      res = await _http.get(uri, headers: {
        'accept': 'application/json',
        if (_bearer) 'Authorization': 'Bearer $key',
      }).timeout(const Duration(seconds: 15));
    } catch (_) {
      // Asil hata metni istek adresini (anahtari) icerebilir; atilir.
      throw const TmdbException('TMDb\'ye bağlanılamadı');
    }
    if (res.statusCode == 401) throw const TmdbException('Anahtar geçersiz');
    if (res.statusCode != 200) {
      throw TmdbException('TMDb hata verdi (${res.statusCode})');
    }
    try {
      return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const TmdbException('TMDb yanıtı okunamadı');
    }
  }

  /// Anahtar calisiyor mu? Hata varsa [TmdbException] atar.
  Future<void> check() async {
    await _get('/configuration', const {});
  }

  Future<ItemInfo?> movie(String raw, {String? yearHint}) =>
      _lookup(raw, yearHint, tv: false);

  Future<ItemInfo?> tv(String raw, {String? yearHint}) =>
      _lookup(raw, yearHint, tv: true);

  Future<ItemInfo?> _lookup(String raw, String? yearHint, {required bool tv}) async {
    final kind = tv ? 'tv' : 'movie';
    final yearKey = tv ? 'first_air_date_year' : 'year';
    for (final g in titleCandidates(raw, yearHint: yearHint)) {
      Map? hit;
      for (final withYear in g.year == null ? [false] : [true, false]) {
        final data = await _get('/search/$kind', {
          'query': g.title,
          'language': 'tr-TR',
          'include_adult': 'false',
          if (withYear) yearKey: g.year!,
        });
        hit = pickBestResult(
          data is Map ? data['results'] : null,
          g.title,
          tv: tv,
          strict: g.strict,
        );
        if (hit != null) break;
      }
      final id = hit?['id'];
      if (id is! num) continue;

      final tr = await _get('/$kind/${id.toInt()}', {
        'language': 'tr-TR',
        'append_to_response': 'credits',
      });
      var info = parseTmdbDetails(tr, tv: tv);
      if (info?.plot == null) {
        // Turkce ozet yoksa Ingilizcesini al.
        final en = await _get('/$kind/${id.toInt()}', {'language': 'en-US'});
        info = mergeInfo(info, parseTmdbDetails(en, tv: tv));
      }
      if (info != null) return info;
    }
    return null;
  }
}
