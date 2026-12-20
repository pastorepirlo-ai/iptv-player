/// Oturum izi: uygulama calisirken birkac saniyede bir diske yazilan kucuk kayit
/// (bellek, gorsel onbellegi, kanal sayisi, hangi ekranda ve ne oynarken).
/// Uygulama beklenmedik kapanirsa (cokme) bir sonraki acilista "son kayit"
/// gosterilir; boylece bellek sismesi gibi sebepler anlasilabilir.
/// Adres, kullanici adi ya da sifre yazilmaz.
library;

import 'dart:convert';

import 'refresh_policy.dart' show updateWhen;

/// Tek bir kayit.
class SessionTrace {
  const SessionTrace({
    required this.started,
    required this.last,
    required this.rssMb,
    required this.peakMb,
    required this.imageMb,
    required this.images,
    required this.channels,
    required this.where,
  });

  /// Oturumun basladigi ve son kayit zamani.
  final DateTime started;
  final DateTime last;

  /// Isleme ait bellek (MB) ve oturumdaki en yuksek degeri.
  final int rssMb;
  final int peakMb;

  /// Gorsel onbellegi: boyut (MB) ve gorsel sayisi.
  final int imageMb;
  final int images;

  /// Bellekteki kanal sayisi.
  final int channels;

  /// Ekran ve oynatma ozeti (adres icermez).
  final String where;
}

const int kTraceMaxChars = 16 * 1024;

String encodeTrace(SessionTrace t) => jsonEncode({
      'v': 1,
      's': t.started.millisecondsSinceEpoch,
      'l': t.last.millisecondsSinceEpoch,
      'r': t.rssMb,
      'p': t.peakMb,
      'i': t.imageMb,
      'n': t.images,
      'c': t.channels,
      'w': t.where.length > 200 ? t.where.substring(0, 200) : t.where,
    });

/// Bozuk, bos ya da cok buyuk metinde null doner; hata firlatmaz.
SessionTrace? decodeTrace(String? raw) {
  if (raw == null || raw.isEmpty || raw.length > kTraceMaxChars) return null;
  try {
    final j = jsonDecode(raw);
    if (j is! Map<String, dynamic>) return null;
    int? n(String k) {
      final v = j[k];
      return v is int && v >= 0 ? v : null;
    }

    final s = n('s');
    final l = n('l');
    final r = n('r');
    if (s == null || l == null || r == null || l < s) return null;
    final w = j['w'];
    return SessionTrace(
      started: DateTime.fromMillisecondsSinceEpoch(s),
      last: DateTime.fromMillisecondsSinceEpoch(l),
      rssMb: r,
      peakMb: n('p') ?? r,
      imageMb: n('i') ?? 0,
      images: n('n') ?? 0,
      channels: n('c') ?? 0,
      where: w is String ? (w.length > 200 ? w.substring(0, 200) : w) : '',
    );
  } catch (_) {
    return null;
  }
}

String _dur(Duration d) {
  final m = d.inMinutes;
  if (m < 1) return '1 dakikadan az';
  if (m < 60) return '$m dk';
  return '${m ~/ 60} sa ${m % 60} dk';
}

/// Kullaniciya gosterilecek tek satir.
String describeTrace(SessionTrace t, DateTime now) {
  final b = StringBuffer(
    'Son kayıt ${updateWhen(t.last, now)}, açık kalma süresi ${_dur(t.last.difference(t.started))}. '
    'Bellek ${t.rssMb} MB (en yüksek ${t.peakMb} MB), '
    'görsel önbelleği ${t.imageMb} MB (${t.images} görsel), ${t.channels} kanal bellekte.',
  );
  if (t.where.isNotEmpty) b.write(' Ekran: ${t.where}.');
  return b.toString();
}
