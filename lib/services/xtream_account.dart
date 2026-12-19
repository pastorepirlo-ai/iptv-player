/// Xtream hesabinin bitis tarihi ve baglanti limiti (player_api.php user_info).
class XtreamAccount {
  const XtreamAccount({
    this.expires,
    this.maxConnections,
    this.activeConnections,
    this.status,
  });

  /// Bitis zamani (UTC). null ise bilinmiyor ya da sinirsiz.
  final DateTime? expires;
  final int? maxConnections;
  final int? activeConnections;
  final String? status;

  /// Ekranda gosterilen kisa ozet. Tarih UTC'ye gore gosterilir.
  String summary() {
    final parts = <String>[];
    final st = status;
    if (st != null && st.isNotEmpty) parts.add('Durum: $st');
    final e = expires;
    if (e != null) {
      String two(int n) => n.toString().padLeft(2, '0');
      parts.add('Bitiş: ${two(e.day)}.${two(e.month)}.${e.year}');
    } else {
      parts.add('Bitiş: süresiz veya bilinmiyor');
    }
    final max = maxConnections;
    if (max != null) parts.add('Bağlantı: ${activeConnections ?? 0}/$max');
    return parts.join(' · ');
  }
}

/// Sunucunun player_api.php yanitindan hesap bilgisini okur.
/// Beklenen bicim yoksa null doner.
XtreamAccount? parseXtreamAccount(dynamic data) {
  if (data is! Map) return null;
  final info = data['user_info'];
  if (info is! Map) return null;
  int? toInt(dynamic v) => v == null ? null : int.tryParse(v.toString().trim());
  final exp = toInt(info['exp_date']);
  final status = info['status']?.toString().trim();
  return XtreamAccount(
    expires: (exp == null || exp <= 0)
        ? null
        : DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true),
    maxConnections: toInt(info['max_connections']),
    activeConnections: toInt(info['active_cons']),
    status: (status == null || status.isEmpty) ? null : status,
  );
}
