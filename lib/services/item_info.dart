import '../models.dart';

/// Film ya da dizinin "ne hakkinda" bilgisi (konu, tur, oyuncular...).
class ItemInfo {
  const ItemInfo({
    this.plot,
    this.genre,
    this.cast,
    this.director,
    this.year,
    this.rating,
    this.duration,
    this.country,
    this.poster,
  });

  final String? plot;
  final String? genre;
  final String? cast;
  final String? director;
  final String? year;
  final String? rating;
  final String? duration;
  final String? country;
  final String? poster;

  bool get isEmpty =>
      plot == null &&
      genre == null &&
      cast == null &&
      director == null &&
      year == null &&
      rating == null &&
      duration == null &&
      country == null &&
      poster == null;
}

/// Bir dizinin bolumleri ve (varsa) ozet bilgisi.
class SeriesData {
  const SeriesData(this.episodes, this.info);

  final List<Episode> episodes;
  final ItemInfo? info;
}

String? _s(Object? v) {
  if (v == null || v is Map || v is List) return null;
  final s = v.toString().replaceAll('\r', '').trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return s;
}

String? _first(Map m, List<String> keys) {
  for (final k in keys) {
    final v = _s(m[k]);
    if (v != null) return v;
  }
  return null;
}

String? _yearOf(String? raw) {
  if (raw == null || raw.length < 4) return null;
  final y = raw.substring(0, 4);
  final n = int.tryParse(y);
  return n != null && n >= 1880 && n <= 2100 ? y : null;
}

/// Xtream `info` blogunu cozer (film: get_vod_info, dizi: get_series_info).
/// Beklenmeyen bicimde ya da bos ise null doner.
ItemInfo? parseInfoMap(Object? raw) {
  if (raw is! Map) return null;
  final info = ItemInfo(
    plot: _first(raw, ['plot', 'description', 'overview']),
    genre: _first(raw, ['genre', 'genres']),
    cast: _first(raw, ['cast', 'actors']),
    director: _first(raw, ['director']),
    year: _yearOf(_first(raw, ['releasedate', 'releaseDate', 'release_date', 'year'])),
    rating: _first(raw, ['rating', 'rating_imdb']),
    duration: _first(raw, ['duration', 'episode_run_time']),
    country: _first(raw, ['country']),
    poster: _first(raw, ['movie_image', 'cover_big', 'cover']),
  );
  return info.isEmpty ? null : info;
}

/// get_vod_info yanitindan film bilgisi.
ItemInfo? parseVodInfo(Object? json) =>
    json is Map ? parseInfoMap(json['info']) : null;

final RegExp _vodIdRe = RegExp(r'/movie/[^/]+/[^/]+/(\d+)\.[A-Za-z0-9]+(?:$|[?#])');

/// Xtream film adresinden (/movie/kullanici/sifre/ID.uzanti) film kimligi.
String? vodIdOf(String url) => _vodIdRe.firstMatch(url)?.group(1);

/// Duzen: 5.5 -> "5.5", "0" ya da bos -> null.
String? ratingText(String? raw) {
  final v = double.tryParse((raw ?? '').trim());
  if (v == null || v <= 0) return null;
  return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

/// Saglayicinin sure alani bos ya da sifirsa ("0", "00:00:00") null: ekranda
/// anlamsiz "0" etiketi gorunmesin. Digerleri oldugu gibi doner.
String? durationText(String? raw) {
  final t = (raw ?? '').trim();
  if (t.isEmpty || RegExp(r'^[0:.\s]+$').hasMatch(t)) return null;
  return t;
}

/// [primary]'deki bilgiler korunur; eksik alanlar [fallback]'ten doldurulur.
ItemInfo? mergeInfo(ItemInfo? primary, ItemInfo? fallback) {
  if (primary == null) return fallback;
  if (fallback == null) return primary;
  return ItemInfo(
    plot: primary.plot ?? fallback.plot,
    genre: primary.genre ?? fallback.genre,
    cast: primary.cast ?? fallback.cast,
    director: primary.director ?? fallback.director,
    year: primary.year ?? fallback.year,
    rating: ratingText(primary.rating) != null ? primary.rating : fallback.rating,
    duration: primary.duration ?? fallback.duration,
    country: primary.country ?? fallback.country,
    poster: primary.poster ?? fallback.poster,
  );
}
