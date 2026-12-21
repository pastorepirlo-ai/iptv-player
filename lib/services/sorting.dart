import '../models.dart';
import 'text_fold.dart';

/// Film ve dizi listesi siralamasi (Zero Player'daki 5 secenek).
enum SortMode { added, name, nameDesc, rating, ratingAsc }

/// Menude gorunen ad.
String sortLabel(SortMode m) => switch (m) {
      SortMode.name => 'A-Z',
      SortMode.nameDesc => 'Z-A',
      SortMode.added => 'Son eklenenler',
      SortMode.rating => 'En yüksek puan',
      SortMode.ratingAsc => 'En düşük puan',
    };

/// Menudeki sira: A-Z, Z-A, Son eklenenler, En yuksek puan, En dusuk puan.
const List<SortMode> kSortMenu = [
  SortMode.name,
  SortMode.nameDesc,
  SortMode.added,
  SortMode.rating,
  SortMode.ratingAsc,
];

double _num(String? s) => double.tryParse((s ?? '').trim()) ?? 0;

/// [list]'i [mode]'a gore siralanmis YENI liste olarak verir. Esit olanlar ve
/// bilgisi olmayanlar (eklenme zamani, puan) once geldikleri sirayi korur;
/// puani olmayanlar iki puan siralamasinda da sona gider.
List<Channel> sortChannels(List<Channel> list, SortMode mode) {
  final idx = <int>[for (var i = 0; i < list.length; i++) i];
  int byIndex(int a, int b) => a.compareTo(b);

  switch (mode) {
    case SortMode.name:
    case SortMode.nameDesc:
      final keys = [for (final c in list) searchFold(c.name)];
      final sign = mode == SortMode.name ? 1 : -1;
      idx.sort((a, b) {
        final o = keys[a].compareTo(keys[b]);
        return o != 0 ? o * sign : byIndex(a, b);
      });
    case SortMode.added:
      final keys = [for (final c in list) c.added ?? 0];
      idx.sort((a, b) {
        final o = keys[b].compareTo(keys[a]);
        return o != 0 ? o : byIndex(a, b);
      });
    case SortMode.rating:
    case SortMode.ratingAsc:
      final keys = [for (final c in list) _num(c.rating)];
      final asc = mode == SortMode.ratingAsc;
      idx.sort((a, b) {
        final ra = keys[a];
        final rb = keys[b];
        // Puani olmayan (0) hep sonda.
        if ((ra <= 0) != (rb <= 0)) return ra <= 0 ? 1 : -1;
        final o = asc ? ra.compareTo(rb) : rb.compareTo(ra);
        return o != 0 ? o : byIndex(a, b);
      });
  }
  return [for (final i in idx) list[i]];
}
