/// Oturum onbellegi: tamamlanan sonuc saklanir, alinamayan sonuc saklanmaz.
///
/// Ayni anahtar icin suren istek paylasilir. Istek yarim kalirsa (ag hatasi
/// gibi) kayit silinir; sonraki [get] yeniden dener.
library;

class RetryCache<T> {
  final Map<String, Future<T?>> _items = {};

  /// [load] (sonuc, tamam mi) dondurur. "Tamam" false ise ya da hata atilirsa
  /// eldeki sonuc verilir ama saklanmaz. Hata cagirana iletilmez (null doner).
  Future<T?> get(String key, Future<(T?, bool)> Function() load) {
    final have = _items[key];
    if (have != null) return have;
    final Future<(T?, bool)> raw = Future.sync(load);
    late final Future<T?> f;
    f = raw.then<T?>(
      (r) {
        if (!r.$2) _drop(key, f);
        return r.$1;
      },
      onError: (Object _) {
        _drop(key, f);
        return null;
      },
    );
    _items[key] = f;
    return f;
  }

  /// Onbellek bu arada temizlenip yeniden dolduysa yeni kayda dokunmaz.
  void _drop(String key, Future<T?> f) {
    if (identical(_items[key], f)) _items.remove(key);
  }

  void clear() => _items.clear();
}
