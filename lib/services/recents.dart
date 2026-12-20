import '../models.dart';

/// "Son izlenenler" listesine [c]'yi ekler: en yeni basta, ayni icerik bir kez,
/// her tur (canli, film, dizi) icin ayri olarak en cok [perType] kayit.
/// Turler ayri sayildigi icin cok kanal gezmek film ve dizi gecmisini silmez.
List<Channel> pushRecent(List<Channel> list, Channel c, {int perType = 50}) {
  final out = <Channel>[];
  final count = <ContentType, int>{};
  for (final r in [c, ...list.where((r) => r.key != c.key)]) {
    final n = (count[r.type] ?? 0) + 1;
    count[r.type] = n;
    if (n <= perType) out.add(r);
  }
  return out;
}
