import 'dart:convert';

/// Film/dizi kategorilerinde kac icerik oldugunu bulmak icin tum liste tek
/// istekle istenir ama bellege ALINMAZ: akarken yalnizca her kaydin
/// "category_id" alani sayilir. Sonuc kucuk bir sozluktur (kategori no -> adet).

/// Basarisiz denemeden sonra yeniden denemeden once beklenecek sure.
const Duration kCatCountsRetry = Duration(minutes: 30);

/// Akan metinde `"category_id":"123"` ya da `"category_id":123` kayitlarini
/// sayar. Parca sinirinda bolunen kayit kaybolmaz ve iki kez sayilmaz.
class CategoryIdCounter {
  // Sayidan sonra rakam olmayan bir karakter gelmeli: parca sonunda yarim
  // kalan sayi ("12" | "3") yanlis sayilmasin.
  static final RegExp _re = RegExp(r'"category_id"\s*:\s*"?(\d{1,9})(?=\D)');

  /// Sinirda bolunebilecek en uzun kayit icin saklanan son karakter sayisi.
  static const int _keep = 48;

  final Map<String, int> counts = <String, int>{};
  String _carry = '';

  void add(String chunk) {
    final text = _carry + chunk;
    var end = 0;
    for (final m in _re.allMatches(text)) {
      final id = m.group(1)!;
      counts[id] = (counts[id] ?? 0) + 1;
      end = m.end;
    }
    final tail = text.length - _keep;
    _carry = text.substring(tail > end ? tail : end);
  }

  /// Akis bitti: sonda acik kalan sayiyi kapatir ve sonucu verir.
  Map<String, int> finish() {
    add(' ');
    return counts;
  }
}

/// [bytes] akisindaki kayitlari sayar. category_id yalnizca ASCII oldugundan
/// baytlar latin1 olarak okunur (UTF-8 karakter sinirlari sorun cikarmaz).
Future<Map<String, int>> countCategoryIds(Stream<List<int>> bytes) async {
  final counter = CategoryIdCounter();
  await for (final text in bytes.transform(latin1.decoder)) {
    counter.add(text);
  }
  return counter.finish();
}

/// Kaydedilmis sayilar ve ne zaman hesaplandiklari.
class CatCountsCache {
  const CatCountsCache(this.counts, this.at);

  final Map<String, int> counts;
  final DateTime at;
}

String encodeCatCounts(Map<String, int> counts, DateTime at) =>
    jsonEncode({'t': at.millisecondsSinceEpoch, 'c': counts});

/// Bozuk ya da beklenmeyen veri null doner; gecersiz satirlar atlanir.
CatCountsCache? decodeCatCounts(String raw) {
  try {
    final j = jsonDecode(raw);
    if (j is! Map) return null;
    final t = j['t'];
    final c = j['c'];
    if (t is! int || c is! Map || c.length > 50000) return null;
    final out = <String, int>{};
    for (final e in c.entries) {
      final k = e.key.toString();
      final v = e.value;
      if (k.isEmpty || k.length > 12 || v is! int || v < 0 || v > 50000000) {
        continue;
      }
      out[k] = v;
    }
    return CatCountsCache(out, DateTime.fromMillisecondsSinceEpoch(t));
  } catch (_) {
    return null;
  }
}
