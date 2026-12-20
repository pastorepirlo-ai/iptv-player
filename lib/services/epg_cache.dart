import 'dart:convert';

import '../models.dart';

/// Diskteki EPG dosyasi icin en buyuk boyut. Bundan buyuk yazilmaz ve okunmaz.
const int kMaxEpgCacheBytes = 64 * 1024 * 1024;

/// EPG'yi kucuk bir JSON metnine cevirir: {"v":1,"p":{tvgId:[[basMs,bitMs,baslik,aciklama?]]}}.
/// Icinde adres, kullanici adi ya da sifre yoktur; yalnizca program bilgisi.
String encodeEpgCache(Map<String, List<Programme>> data) => jsonEncode({
      'v': 1,
      'p': {
        for (final e in data.entries)
          e.key: [
            for (final p in e.value)
              [
                p.start.millisecondsSinceEpoch,
                p.stop.millisecondsSinceEpoch,
                p.title,
                if (p.desc != null) p.desc,
              ],
          ],
      },
    });

/// [encodeEpgCache] ciktisini geri okur. Bozuk ya da yabanci surumlu metinde null
/// doner (uygulama EPG'yi yeniden indirir).
Map<String, List<Programme>>? decodeEpgCache(String text) {
  try {
    final j = jsonDecode(text);
    if (j is! Map || j['v'] != 1 || j['p'] is! Map) return null;
    final out = <String, List<Programme>>{};
    (j['p'] as Map).forEach((k, v) {
      if (k is! String || v is! List) return;
      final list = <Programme>[];
      for (final row in v) {
        if (row is! List || row.length < 3) continue;
        final a = row[0];
        final b = row[1];
        final t = row[2];
        if (a is! int || b is! int || t is! String) continue;
        list.add(Programme(
          start: DateTime.fromMillisecondsSinceEpoch(a, isUtc: true),
          stop: DateTime.fromMillisecondsSinceEpoch(b, isUtc: true),
          title: t,
          desc: row.length > 3 && row[3] is String ? row[3] as String : null,
        ));
      }
      if (list.isNotEmpty) out[k] = list;
    });
    return out;
  } catch (_) {
    return null;
  }
}
