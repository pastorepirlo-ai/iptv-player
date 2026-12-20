import '../models.dart';
import 'country.dart';

/// Kategorisi bilinmeyen canli kanalin kategori adi.
const String kLiveOtherCat = 'Diğer';

/// Canli TV'de kategori listesi: saglayicinin kendi kategorileri, kendi
/// sirasiyla ve tam adlariyla (ulkeye gore yeniden gruplanmaz).
class LiveCat {
  const LiveCat(this.key, this.name, this.count);

  /// Secim ve filtre anahtari (Xtream'de kategori numarasi).
  final String key;

  /// Saglayicinin yazdigi tam ad, ornek: "TR ⚡ Ulusal [ QHD ]".
  final String name;

  /// Kanal/icerik sayisi; film ve dizide kategori henuz yuklenmediyse null.
  final int? count;
}

/// [c] kanalinin kategori anahtari. Eski onbellekte saglayici kategorisi yoksa
/// eski ulke/grup bilgisinden uretilir.
String liveCatKey(Channel c) {
  final id = c.catId;
  if (id != null && id.isNotEmpty) return 'id:$id';
  final n = c.catName;
  if (n != null) return 'n:$n';
  return 'g:${c.country}|${c.group}';
}

/// [c] kanalinin gorunen kategori adi.
String liveCatName(Channel c) {
  final n = c.catName;
  if (n != null && n.trim().isNotEmpty) return n;
  if (c.country == kOther) return c.group;
  return '${c.country} · ${c.group}';
}

/// Kategori etiketi: canlida saglayicinin tam kategori adi, digerlerinde grup.
String groupLabel(Channel c) =>
    c.type == ContentType.live ? liveCatName(c) : c.group;

/// "Nerede" etiketi: canlida saglayici kategorisi, digerlerinde "ulke · grup".
String placeLabel(Channel c) => c.type == ContentType.live
    ? liveCatName(c)
    : '${c.country} · ${c.group}';

/// [live] kanallarindan kategori listesini kurar: saglayici sirasina gore
/// (sirasi bilinmeyenler sona, ilk goruldukleri sirayla), her kategoride kanal
/// sayisiyla. Kanali olmayan kategori listelenmez.
List<LiveCat> buildLiveCats(Iterable<Channel> live) {
  final byKey = <String, _Acc>{};
  var seen = 0;
  for (final c in live) {
    final k = liveCatKey(c);
    final acc = byKey.putIfAbsent(
      k,
      () => _Acc(k, liveCatName(c), c.catOrder ?? (1 << 30), seen++),
    );
    acc.count++;
  }
  final list = byKey.values.toList()
    ..sort((a, b) {
      final o = a.order.compareTo(b.order);
      return o != 0 ? o : a.first.compareTo(b.first);
    });
  return [for (final a in list) LiveCat(a.key, a.name, a.count)];
}

/// Film ve dizide (kategori kategori yuklenen Xtream) kenar cubugu listesi:
/// saglayicinin TUM kategorileri, kendi adlari ve sirasiyla. [loaded]: icerigi
/// yuklenmis kategori anahtarlari ([LazyCat.key]); [counts]: yuklenenlerin kesin
/// adedi ([LazyCat.flatKey] -> adet). Sayi once sunucudan sayilmis [totals]'tan
/// gelir (kategori no -> adet; saglayici guncelleyince yenilenir). Orada yoksa
/// yuklenmisse kesin adet, yuklenmemisse 0; [totals] hic yoksa (null) yuklenmeyen
/// kategorilerde bos kalir. [hidden] gizlenenleri eler.
List<LiveCat> buildLazyFlatCats(
  Iterable<LazyCat> cats, {
  required Set<String> loaded,
  required Map<String, int> counts,
  required bool Function(LazyCat) hidden,
  Map<String, int>? totals,
}) {
  final list = cats.where((c) => !hidden(c)).toList()
    ..sort((a, b) => a.order.compareTo(b.order));
  return [
    for (final c in list)
      LiveCat(
        c.flatKey,
        c.title,
        totals?[c.id] ??
            (loaded.contains(c.key)
                ? (counts[c.flatKey] ?? 0)
                : (totals == null ? null : 0)),
      ),
  ];
}

/// [cats] adetlerinin toplami; biri bile bilinmiyorsa (null) ya da liste bossa null.
/// "Tum filmler/diziler" satirinin adedi icin.
int? sumCatCounts(Iterable<LiveCat> cats) {
  var sum = 0;
  var any = false;
  for (final c in cats) {
    final n = c.count;
    if (n == null) return null;
    sum += n;
    any = true;
  }
  return any ? sum : null;
}

/// "Tum filmler/diziler" yuklenirken liste en cok bu sikliktaki araliklarla
/// yenilenir (her kategoride siralamak yuz binlerce kayitta arayuzu dondurur).
const Duration kBulkApplyEvery = Duration(seconds: 2);

/// Bir kategori yuklenince listenin hemen yenilenip yenilenmeyecegi. Tek
/// kategoride ([bulk] false) hep; toplu yuklemede yalnizca [kBulkApplyEvery]
/// gectiyse ya da yukleme bittiyse ([stillLoading] false).
bool bulkApplyDue({
  required bool bulk,
  required bool stillLoading,
  required DateTime now,
  required DateTime last,
}) =>
    !bulk || !stillLoading || now.difference(last) >= kBulkApplyEvery;

class _Acc {
  _Acc(this.key, this.name, this.order, this.first);

  final String key;
  final String name;
  final int order;
  final int first;
  int count = 0;
}
