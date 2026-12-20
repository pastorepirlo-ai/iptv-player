import '../models.dart';

/// Izleme ilerlemesi, gizli kategoriler, favori siralama ve uyku taymeri icin
/// saf (arayuzsuz) yardimcilar.

/// Bu kadar izlenmeden "kaldigi yer" kaydi tutulmaz.
const Duration kMinTrack = Duration(seconds: 20);

/// Sonuna bu orandan fazla izlendiyse bitmis sayilir.
const double kFinishedRatio = 0.95;

/// En fazla kac film/bolum ilerlemesi saklanir (kaynak basina).
const int kMaxProgress = 40;

/// Devam ederken kaldigi yerden bu kadar geriden baslar.
const Duration kResumeRewind = Duration(seconds: 3);

/// Uyku taymeri secenekleri (dakika).
const List<int> kSleepChoices = [15, 30, 45, 60, 90, 120];

class ProgressEntry {
  const ProgressEntry({
    required this.channel,
    required this.posMs,
    required this.durMs,
    required this.savedAtMs,
  });

  final Channel channel;
  final int posMs;
  final int durMs;
  final int savedAtMs;

  double get fraction =>
      durMs <= 0 ? 0 : (posMs / durMs).clamp(0.0, 1.0).toDouble();

  Map<String, dynamic> toJson() => {
        'c': channel.toJson(),
        'p': posMs,
        'd': durMs,
        't': savedAtMs,
      };

  factory ProgressEntry.fromJson(Map<String, dynamic> j) => ProgressEntry(
        channel: Channel.fromJson(Map<String, dynamic>.from(j['c'] as Map)),
        posMs: (j['p'] as num).toInt(),
        durMs: (j['d'] as num).toInt(),
        savedAtMs: (j['t'] as num).toInt(),
      );
}

bool isFinished(int posMs, int durMs) =>
    durMs > 0 && posMs >= durMs * kFinishedRatio;

/// Kaydedilmeye deger mi: yeterince izlenmis ve bitmemis.
bool worthTracking(int posMs, int durMs) =>
    durMs > 0 && posMs >= kMinTrack.inMilliseconds && !isFinished(posMs, durMs);

/// Kayitli ilerlemeye gore baslangic noktasi; devam edilmeyecekse null.
Duration? resumeStart(ProgressEntry? e) {
  if (e == null || !worthTracking(e.posMs, e.durMs)) return null;
  final ms = e.posMs - kResumeRewind.inMilliseconds;
  return Duration(milliseconds: ms < 0 ? 0 : ms);
}

/// Yeni konumu ilerleme tablosuna isler. Degisiklik yoksa AYNI nesneyi
/// dondurur. En yeni kayit sonda durur; [maxEntries] asilirsa en eski silinir.
Map<String, ProgressEntry> applyProgress(
  Map<String, ProgressEntry> prev,
  Channel c, {
  required int posMs,
  required int durMs,
  required int nowMs,
  int maxEntries = kMaxProgress,
}) {
  if (durMs <= 0 || posMs <= 0) return prev;
  final key = c.key;
  if (isFinished(posMs, durMs)) {
    if (!prev.containsKey(key)) return prev;
    return Map.of(prev)..remove(key);
  }
  if (!worthTracking(posMs, durMs)) return prev;
  final next = Map.of(prev)..remove(key);
  next[key] = ProgressEntry(
    channel: c,
    posMs: posMs,
    durMs: durMs,
    savedAtMs: nowMs,
  );
  while (next.length > maxEntries) {
    next.remove(next.keys.first);
  }
  return next;
}

/// Afiste "DEVAM EDIYOR" rozeti: [c] film ya da dizisinin yarim kalmis bir
/// kaydi var mi. Dizide herhangi bir bolumun kaydi yeter; bolum kayitlarinin
/// adi "<dizi adi>  S01E02" bicimindedir (bkz. AppState.playEpisodes).
bool hasUnfinished(Channel c, Iterable<ProgressEntry> entries) {
  final prefix = '${c.name}  S';
  for (final e in entries) {
    if (!worthTracking(e.posMs, e.durMs)) continue;
    final pc = e.channel;
    if (c.type == ContentType.movie) {
      if (pc.key == c.key) return true;
    } else if (c.type == ContentType.series) {
      if (pc.type == ContentType.series && pc.name.startsWith(prefix)) {
        return true;
      }
    }
  }
  return false;
}

/// Gizli kategori anahtari: tur, ulke ve grup.
String hiddenCategoryKey(ContentType t, String country, String group) =>
    '${t.name}|$country|$group';

class HiddenCategory {
  const HiddenCategory(this.type, this.country, this.group);

  final ContentType type;
  final String country;
  final String group;
}

/// [hiddenCategoryKey]'in tersi; bozuk anahtarda null.
HiddenCategory? parseHiddenKey(String key) {
  final a = key.indexOf('|');
  if (a < 0) return null;
  final b = key.indexOf('|', a + 1);
  if (b < 0) return null;
  final type = ContentType.values.where((t) => t.name == key.substring(0, a));
  if (type.isEmpty) return null;
  return HiddenCategory(
    type.first,
    key.substring(a + 1, b),
    key.substring(b + 1),
  );
}

/// Listenin yalnizca [inGroup] olan ogelerinin kendi aralarindaki sirasini
/// degistirir; digerleri yerinde kalir. [oldIndex]/[newIndex] grubun kendi
/// sirasina gore (ReorderableListView'in verdigi degerler).
List<T> reorderInSlots<T>(
  List<T> all,
  bool Function(T) inGroup,
  int oldIndex,
  int newIndex,
) {
  final group = [for (final e in all) if (inGroup(e)) e];
  if (oldIndex < 0 || oldIndex >= group.length) return List<T>.of(all);
  var to = newIndex;
  if (to > oldIndex) to -= 1;
  if (to < 0) to = 0;
  if (to > group.length - 1) to = group.length - 1;
  final moved = group.removeAt(oldIndex);
  group.insert(to, moved);
  var i = 0;
  return [for (final e in all) inGroup(e) ? group[i++] : e];
}

/// "28 dk" gibi kalan sure metni (yukari yuvarlanir).
String formatRemaining(Duration d) {
  if (d.inSeconds <= 0) return '0 dk';
  return '${(d.inSeconds / 60).ceil()} dk';
}

/// Kaldigi yeri gostermek icin "1:05:07" ya da "05:07".
String formatClock(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = s ~/ 3600;
  final m = ((s % 3600) ~/ 60).toString().padLeft(2, '0');
  final sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$sec' : '$m:$sec';
}

/// En fazla kac "izlendi" isareti saklanir (kaynak basina).
const int kMaxWatched = 3000;

/// [keys] anahtarlarini izlendi kumesine ekler ([watched] true) ya da
/// cikarir. Degisiklik yoksa AYNI nesneyi dondurur (zaten isaretli olan
/// yeniden isaretlenince sirasi degismez). Yeni isaretler sonda durur;
/// [max] asilirsa en eskiler silinir.
Set<String> applyWatched(
  Set<String> prev,
  Iterable<String> keys,
  bool watched, {
  int max = kMaxWatched,
}) {
  final list = keys.toList();
  if (list.isEmpty) return prev;
  if (watched) {
    if (list.every(prev.contains)) return prev;
    final next = Set<String>.of(prev);
    for (final k in list) {
      next.remove(k);
      next.add(k);
    }
    while (next.length > max) {
      next.remove(next.first);
    }
    return next;
  }
  if (!list.any(prev.contains)) return prev;
  return Set<String>.of(prev)..removeAll(list);
}
