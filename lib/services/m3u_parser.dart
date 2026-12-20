import 'dart:convert';

import '../models.dart';
import 'country.dart';
import 'live_cats.dart';
import 'net_guard.dart';
import 'url_guard.dart';

class M3uResult {
  const M3uResult(this.channels, this.epgUrl, {this.skipped = 0});

  final List<Channel> channels;
  final String? epgUrl;

  /// Guvenlik nedeniyle atlanan yayin satiri sayisi (izin verilmeyen adres
  /// turu ya da satir sinirinin asilmasi).
  final int skipped;
}

final RegExp _attrRe = RegExp(r'([A-Za-z0-9_\-]+)="([^"]*)"');

/// Video dosyasi uzantisi: canli yayin degil, film/dizi bolumu demektir.
final RegExp _vodExt =
    RegExp(r'\.(mp4|mkv|avi|mov|wmv|flv|m4v|webm)(\?.*)?$', caseSensitive: false);

/// "Dizi Adi S01E02" kalibi.
final RegExp _epRe =
    RegExp(r'^(.*?)[\s._\-]*[Ss](\d{1,2})\s*[._\-]?\s*[Ee](\d{1,3})');

final RegExp _seriesWord =
    RegExp(r'(SERIES|SERIE|DIZI|TV ?SHOW)', caseSensitive: false);

Map<String, String> _parseAttrs(String line) {
  final out = <String, String>{};
  for (final m in _attrRe.allMatches(line)) {
    out[m.group(1)!.toLowerCase()] = m.group(2)!;
  }
  return out;
}

/// #EXTINF satirinda tirnak disindaki ilk virgulden sonrasi kanal adidir.
String _extractName(String line) {
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      inQuotes = !inQuotes;
    } else if (c == ',' && !inQuotes) {
      return line.substring(i + 1).trim();
    }
  }
  return '';
}

String? _blankToNull(String? s) {
  if (s == null) return null;
  final t = s.trim();
  return t.isEmpty ? null : t;
}

ContentType _detectType(String url, String group, String title) {
  final low = url.toLowerCase();
  if (low.contains('/series/')) return ContentType.series;
  if (low.contains('/movie/')) return ContentType.movie;
  if (_vodExt.hasMatch(low)) {
    return (_seriesWord.hasMatch(group) || _epRe.hasMatch(title))
        ? ContentType.series
        : ContentType.movie;
  }
  return ContentType.live;
}

class _Show {
  _Show(this.name, this.group, this.country, this.logo);

  final String name;
  final String group;
  final String country;
  final String? logo;
  final List<Episode> eps = [];
}

/// Bir M3U / M3U8 oynatma listesini ayristirir. Kanallari canli / film / dizi
/// olarak ayirir, ulkeyi kategori adindan cikarir, dizi bolumlerini dizi
/// altinda toplar.
M3uResult parseM3u(String text) {
  final geo = GeoClassifier();
  final channels = <Channel>[];
  final shows = <String, _Show>{};
  // Canli kategoriler ilk goruldukleri sirayla numaralanir.
  final liveOrder = <String, int>{};
  String? epgUrl;

  Map<String, String>? attrs;
  String? name;
  String? extGroup;
  String? userAgent;
  String? referrer;
  var skipped = 0;
  var entries = 0;

  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty) continue;

    if (line.startsWith('#EXTM3U')) {
      final hdr = _parseAttrs(line);
      var e = hdr['url-tvg'] ?? hdr['x-tvg-url'] ?? hdr['tvg-url'];
      if (e != null && e.contains(',')) e = e.split(',').first;
      epgUrl = _blankToNull(e);
      continue;
    }
    if (line.startsWith('#EXTINF')) {
      attrs = _parseAttrs(line);
      name = _extractName(line);
      continue;
    }
    if (line.startsWith('#EXTGRP:')) {
      extGroup = _blankToNull(line.substring(8));
      continue;
    }
    if (line.startsWith('#EXTVLCOPT:')) {
      final kv = line.substring(11);
      final eq = kv.indexOf('=');
      if (eq > 0) {
        final key = kv.substring(0, eq).trim().toLowerCase();
        final val = kv.substring(eq + 1).trim();
        if (key == 'http-user-agent') userAgent = safeHeaderValue(val);
        if (key == 'http-referrer') referrer = safeReferrer(val);
      }
      continue;
    }
    if (line.startsWith('#')) continue;

    // Buraya gelen satir bir yayin adresidir. Izin verilmeyen adres turleri
    // (file://, smb://, edl:// gibi) oynaticiya hic ulasmasin diye burada atilir.
    if (entries >= kMaxPlaylistEntries || !checkStreamUrl(line, allowLocal: true).ok) {
      skipped++;
      attrs = null;
      name = null;
      extGroup = null;
      userAgent = null;
      referrer = null;
      continue;
    }
    entries++;
    final a = attrs ?? const <String, String>{};
    final title = _blankToNull(name) ?? _blankToNull(a['tvg-name']) ?? line;
    final rawGroup = _blankToNull(a['group-title']) ?? extGroup ?? '';
    final logo = _blankToNull(a['tvg-logo']);

    var tag = geo.classify(rawGroup, title);
    if (tag.country == kOther) {
      final tc = _blankToNull(a['tvg-country']);
      if (tc != null) {
        final t2 = geo.classify(tc, title);
        if (t2.country != kOther) tag = GeoTag(t2.country, tag.group);
      }
    }

    var type = _detectType(line, rawGroup, title);
    final ep = type == ContentType.series ? _epRe.firstMatch(title) : null;
    if (type == ContentType.series && ep == null) type = ContentType.movie;

    if (ep != null) {
      var showName =
          ep.group(1)!.replaceFirst(RegExp(r'[\s._\-:]+$'), '').trim();
      if (showName.isEmpty) showName = title;
      final show = shows.putIfAbsent(
        '${tag.country}|${tag.group}|${showName.toLowerCase()}',
        () => _Show(showName, tag.group, tag.country, logo),
      );
      show.eps.add(Episode(
        title: title,
        season: int.parse(ep.group(2)!),
        number: int.parse(ep.group(3)!),
        url: line,
      ));
    } else {
      channels.add(Channel(
        name: title,
        url: line,
        group: tag.group,
        country: tag.country,
        type: type,
        logo: logo,
        tvgId: _blankToNull(a['tvg-id']),
        userAgent: userAgent,
        referrer: referrer,
        catName: type == ContentType.live
            ? (rawGroup.trim().isEmpty ? kLiveOtherCat : rawGroup.trim())
            : null,
        catOrder: type == ContentType.live
            ? liveOrder.putIfAbsent(rawGroup.trim(), () => liveOrder.length)
            : null,
      ));
    }

    attrs = null;
    name = null;
    extGroup = null;
    userAgent = null;
    referrer = null;
  }

  for (final s in shows.values) {
    s.eps.sort((x, y) {
      final c = x.season.compareTo(y.season);
      return c != 0 ? c : x.number.compareTo(y.number);
    });
    channels.add(Channel(
      name: s.name,
      url: '',
      group: s.group,
      country: s.country,
      type: ContentType.series,
      logo: s.logo,
      episodes: s.eps,
    ));
  }
  return M3uResult(channels, epgUrl, skipped: skipped);
}
