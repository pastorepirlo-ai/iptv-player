/// Kalici takilma gecmisi (saf, arayuzsuz): ne zaman, hangi turde, hangi kanalda
/// bir takilma oldu. Amac, sorunun saglayici/agdan mi yoksa cihazdan mi geldigini
/// zamanla gostermek. Adres, kullanici adi ve sifre KAYDEDILMEZ; kanal adi kisaltilir.
///
/// Sonuc bir TAHMINDIR: "ag" olarak sayilan bir olay cihaz kaynakli da olabilir.
library;

import 'dart:convert';

/// Olayin muhtemel kaynagi.
enum JournalBlame {
  network('ağ / sağlayıcı'),
  device('cihaz'),
  unknown('belirsiz');

  const JournalBlame(this.label);

  final String label;
}

enum JournalKind {
  network('ağ kesintisi', JournalBlame.network),
  buffering('yavaş tamponlama', JournalBlame.network),
  dropped('yayın kesildi', JournalBlame.network),
  decoder('çözücü takılması', JournalBlame.device),
  stutter('kasma (kare kaybı)', JournalBlame.device),
  freeze('görüntü donması', JournalBlame.unknown),
  gaveUp('kurtarma tükendi', JournalBlame.unknown);

  const JournalKind(this.label, this.blame);

  final String label;
  final JournalBlame blame;

  static JournalKind? fromName(Object? n) {
    for (final k in values) {
      if (k.name == n) return k;
    }
    return null;
  }
}

class JournalEvent {
  const JournalEvent(this.time, this.kind, this.channel, this.detail);

  final DateTime time;
  final JournalKind kind;
  final String channel;
  final String detail;
}

/// Kayit sayisi ve saklama suresi sinirlari.
const int kJournalMax = 200;
const Duration kJournalKeep = Duration(days: 7);
const int kJournalTextMax = 60;

String _cut(String s, int max) {
  final one = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return one.length <= max ? one : '${one.substring(0, max)}…';
}

/// Kayitlari sinirlar icinde tutar: [keep]'ten eskiler atilir, en yeni [max] kalir.
List<JournalEvent> trimJournal(
  List<JournalEvent> events,
  DateTime now, {
  int max = kJournalMax,
  Duration keep = kJournalKeep,
}) {
  final fresh = events.where((e) => now.difference(e.time) <= keep).toList();
  return fresh.length <= max ? fresh : fresh.sublist(fresh.length - max);
}

String encodeJournal(List<JournalEvent> events) => jsonEncode({
      'v': 1,
      'e': [
        for (final e in events)
          [
            e.time.millisecondsSinceEpoch,
            e.kind.name,
            _cut(e.channel, kJournalTextMax),
            _cut(e.detail, kJournalTextMax),
          ],
      ],
    });

/// Bozuk ya da yabanci surumlu metinde bos liste doner.
List<JournalEvent> decodeJournal(String? text) {
  if (text == null || text.isEmpty) return [];
  try {
    final j = jsonDecode(text);
    if (j is! Map || j['v'] != 1 || j['e'] is! List) return [];
    final out = <JournalEvent>[];
    for (final row in j['e'] as List) {
      if (row is! List || row.length < 4) continue;
      final ms = row[0];
      final kind = JournalKind.fromName(row[1]);
      if (ms is! int || kind == null) continue;
      out.add(JournalEvent(
        DateTime.fromMillisecondsSinceEpoch(ms),
        kind,
        row[2] is String ? row[2] as String : '-',
        row[3] is String ? row[3] as String : '',
      ));
    }
    return out;
  } catch (_) {
    return [];
  }
}

/// Son [window] icindeki olaylarin ozeti.
class JournalSummary {
  const JournalSummary(this.counts, this.network, this.device, this.unknown);

  final Map<JournalKind, int> counts;
  final int network;
  final int device;
  final int unknown;

  int get total => network + device + unknown;

  /// Tek cumlelik yorum. Kesin degil, tahmindir.
  String get verdict {
    if (total == 0) return 'Son 24 saatte takılma kaydı yok.';
    if (device == 0 && network > 0) {
      return 'Takılmalar ağ ya da sağlayıcı tarafında görünüyor ($network). '
          'Cihaz kaynaklı kayıt yok.';
    }
    if (network == 0 && device > 0) {
      return 'Takılmalar bu cihazda görünüyor ($device): çözücü ya da kare kaybı. '
          'Ayarlar → Oynatıcı → Çözücü seçeneğini değiştirmeyi dene.';
    }
    if (network > 0 && device > 0) {
      return 'Karışık: ağ/sağlayıcı $network, cihaz $device olay var.';
    }
    return 'Sebebi ayırt edilemeyen $unknown olay var.';
  }

  /// Rapor satiri: "ağ kesintisi 3 · kasma (kare kaybı) 1".
  String get line {
    final parts = [
      for (final k in JournalKind.values)
        if ((counts[k] ?? 0) > 0) '${k.label} ${counts[k]}',
    ];
    return parts.isEmpty ? 'kayıt yok' : parts.join(' · ');
  }
}

JournalSummary summarizeJournal(
  List<JournalEvent> events,
  DateTime now, {
  Duration window = const Duration(hours: 24),
}) {
  final counts = <JournalKind, int>{};
  var net = 0, dev = 0, unk = 0;
  for (final e in events) {
    final age = now.difference(e.time);
    if (age > window || age.isNegative) continue;
    counts[e.kind] = (counts[e.kind] ?? 0) + 1;
    switch (e.kind.blame) {
      case JournalBlame.network:
        net++;
      case JournalBlame.device:
        dev++;
      case JournalBlame.unknown:
        unk++;
    }
  }
  return JournalSummary(counts, net, dev, unk);
}
