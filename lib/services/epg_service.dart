import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../models.dart';
import 'net_guard.dart';
import 'url_guard.dart';

/// Bir kanal icin tutulan en cok program ve toplam program sayisi.
const int kMaxProgrammesPerChannel = 3000;
const int kMaxProgrammesTotal = 400000;

/// XMLTV yayin akisini indirir. Dosya cok buyuk olabildigi icin ayri bir
/// isolate icinde, akis (stream) halinde okunur ve yalnizca listedeki
/// kanallarin yakin zamandaki programlari tutulur.
class EpgService {
  /// [allowLocal]: EPG adresi yerel aga isaret edebilir mi (yalnizca liste
  /// kaynagi da yerel agdaysa true).
  static Future<Map<String, List<Programme>>> load(
    String url,
    Set<String> wantedIds, {
    bool allowLocal = false,
  }) {
    final v = checkWebUrl(url, allowLocal: allowLocal);
    if (!v.ok) return Future.error(NetGuardException(v.reason));
    return Isolate.run(() => _download(url, wantedIds));
  }
}

Future<Map<String, List<Programme>>> _download(
  String url,
  Set<String> wanted,
) async {
  final client = http.Client();
  try {
    final req = http.Request('GET', Uri.parse(url))
      ..headers['User-Agent'] = kUserAgent;
    final res = await client.send(req).timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('EPG indirilemedi (${res.statusCode})');
    }

    // Ag boyutu, acilmis boyut ve toplam sure sinirlidir: bozuk ya da kotu
    // niyetli bir sunucu (ya da gzip bombasi) bellegi/islemciyi tuketemez.
    Stream<List<int>> bytes =
        limitStream(res.stream, kMaxEpgWireBytes, what: 'EPG', maxTime: kMaxEpgTime);
    bytes = limitStream(
      gunzipIfNeeded(bytes),
      kMaxEpgXmlBytes,
      what: 'EPG',
      maxTime: kMaxEpgTime,
    );

    final now = DateTime.now().toUtc();
    final from = now.subtract(const Duration(hours: 3));
    final to = now.add(const Duration(hours: 36));
    final out = <String, List<Programme>>{};
    var total = 0;

    final nodes = bytes
        .transform(const Utf8Decoder(allowMalformed: true))
        .toXmlEvents()
        .normalizeEvents()
        .selectSubtreeEvents((e) => e.name == 'programme')
        .toXmlNodes()
        .flatten();

    await for (final node in nodes) {
      if (node is! XmlElement) continue;
      final ch = node.getAttribute('channel')?.toLowerCase();
      if (ch == null || !wanted.contains(ch)) continue;
      final start = _parseTime(node.getAttribute('start'));
      final stop = _parseTime(node.getAttribute('stop'));
      if (start == null || stop == null) continue;
      if (stop.isBefore(from) || start.isAfter(to)) continue;
      final list = out.putIfAbsent(ch, () => <Programme>[]);
      if (total >= kMaxProgrammesTotal || list.length >= kMaxProgrammesPerChannel) {
        continue;
      }
      total++;
      final title = node.getElement('title')?.innerText.trim() ?? '';
      final desc = node.getElement('desc')?.innerText.trim();
      list.add(Programme(
            start: start,
            stop: stop,
            title: title.isEmpty ? 'Program' : title,
            desc: (desc == null || desc.isEmpty) ? null : desc,
          ));
    }

    for (final list in out.values) {
      list.sort((a, b) => a.start.compareTo(b.start));
    }
    return out;
  } finally {
    client.close();
  }
}

/// Veri gzip ise acar, degilse aynen iletir. Adres ya da basliga degil ilk iki
/// bayta bakilir: ".gz" adresi acilmis XML, duz adres sikistirilmis veri verebilir.
Stream<List<int>> gunzipIfNeeded(Stream<List<int>> s) async* {
  final it = StreamIterator<List<int>>(s);
  try {
    final head = <int>[];
    while (head.length < 2 && await it.moveNext()) {
      head.addAll(it.current);
    }
    Stream<List<int>> all() async* {
      if (head.isNotEmpty) yield head;
      while (await it.moveNext()) {
        yield it.current;
      }
    }

    if (head.length >= 2 && head[0] == 0x1F && head[1] == 0x8B) {
      yield* all().transform(gzip.decoder);
    } else {
      yield* all();
    }
  } finally {
    await it.cancel();
  }
}

final RegExp _timeRe =
    RegExp(r'^\s*(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*([+-]\d{4})?');

/// XMLTV zamani: 20240131203000 +0300
DateTime? _parseTime(String? s) {
  if (s == null) return null;
  final m = _timeRe.firstMatch(s);
  if (m == null) return null;
  var dt = DateTime.utc(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
    int.parse(m.group(4)!),
    int.parse(m.group(5)!),
    m.group(6) == null ? 0 : int.parse(m.group(6)!),
  );
  final tz = m.group(7);
  if (tz != null) {
    final sign = tz.startsWith('-') ? -1 : 1;
    final h = int.parse(tz.substring(1, 3));
    final mi = int.parse(tz.substring(3, 5));
    dt = dt.subtract(Duration(minutes: sign * (h * 60 + mi)));
  }
  return dt;
}
