/// Disaridan gelen adreslerin (oynatma listesi, saglayici yaniti) guvenlik
/// denetimi. Saf Dart: ag, ekran ya da eklenti yok, birim testi kolay.
///
/// Neyi engeller:
/// - Beklenmeyen adres turleri: `file://`, `smb://`, `edl://`, `ytdl://`,
///   `concat:` gibi yerel dosya ya da komut calistiran oynatici adresleri.
/// - Internetten gelen bir listenin kullanicinin KENDI yerel agina
///   (`127.0.0.1`, `192.168.x.x`, `10.x.x.x` ...) istek actirmasi. Yerel agdaki
///   modem ya da yazici arayuzune "tek bir GET ile" islem yaptirmak buna dahildir.
///
/// Neyi YAPAMAZ: bir alan adinin gizlice yerel bir IP'ye cozumlenmesini
/// (DNS rebinding) goremez; yalnizca adresin kendisine bakar.
library;

/// Oynaticiya verilebilen adres turleri.
const Set<String> kStreamSchemes = {
  'http',
  'https',
  'rtmp',
  'rtmps',
  'rtsp',
  'rtsps',
  'udp',
  'rtp',
  'mms',
  'mmsh',
  'mmst',
};

/// Gorsel, liste ve EPG indirmede yalnizca web adresleri.
const Set<String> kWebSchemes = {'http', 'https'};

const int kMaxUrlLength = 8192;

/// Bir adresin neden reddedildigi. Mesajda adresin kendisi YER ALMAZ
/// (icinde kullanici adi ya da sifre olabilir).
class UrlVerdict {
  const UrlVerdict.ok()
      : ok = true,
        reason = '';
  const UrlVerdict.blocked(this.reason) : ok = false;

  final bool ok;
  final String reason;
}

final RegExp _ctrl = RegExp(r'[\u0000-\u001f\u007f]');

String _schemeLabel(String s) {
  final t = s.replaceAll(RegExp(r'[^a-z0-9+.\-]'), '');
  return t.length > 12 ? t.substring(0, 12) : t;
}

UrlVerdict _check(String raw, Set<String> schemes, bool allowLocal) {
  final text = raw.trim();
  if (text.isEmpty) return const UrlVerdict.blocked('Adres boş');
  if (text.length > kMaxUrlLength) {
    return const UrlVerdict.blocked('Adres çok uzun');
  }
  if (_ctrl.hasMatch(text) || text.contains('\\')) {
    return const UrlVerdict.blocked('Adres geçersiz karakter içeriyor');
  }
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasScheme) {
    return const UrlVerdict.blocked('Adres türü belirtilmemiş');
  }
  if (!schemes.contains(uri.scheme)) {
    return UrlVerdict.blocked(
      'Bu adres türü desteklenmiyor (${_schemeLabel(uri.scheme)}); güvenlik için engellendi',
    );
  }
  if (uri.host.isEmpty) return const UrlVerdict.blocked('Adreste sunucu adı yok');
  if (!allowLocal && isLocalHost(uri.host)) {
    return const UrlVerdict.blocked(
      'Liste internetten geldi ama yerel ağ adresine gitmek istiyor; güvenlik için engellendi',
    );
  }
  return const UrlVerdict.ok();
}

/// Oynatma adresi: [kStreamSchemes] icinde olmali; [allowLocal] false ise
/// yerel ag adresi de reddedilir.
UrlVerdict checkStreamUrl(String raw, {required bool allowLocal}) =>
    _check(raw, kStreamSchemes, allowLocal);

/// Gorsel / liste / EPG adresi: yalnizca http ve https.
UrlVerdict checkWebUrl(String raw, {required bool allowLocal}) =>
    _check(raw, kWebSchemes, allowLocal);

/// Adresin sunucusu yerel ag, kendi bilgisayari ya da ozel IP mi?
/// Adres semasiz yazilmissa (`host:port`) `http://` varsayilir.
bool urlHostIsLocal(String url) {
  final t = url.trim();
  final uri = Uri.tryParse(t.contains('://') ? t : 'http://$t');
  final host = uri?.host ?? '';
  return host.isEmpty || isLocalHost(host);
}

/// Sunucu adi yerel mi: `localhost`, tek etiketli ad (`router`), `.local` gibi
/// yerel uzantilar, ozel/ozel-kullanim IPv4 ve IPv6 araliklari. IPv4 su
/// bicimlerde de taninir (isletim sistemi hepsini ayni IP'ye cevirir):
/// `127.1`, `2130706433`, `0x7f.0.0.1`, `0177.0.0.1`.
bool isLocalHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('[') && h.endsWith(']')) h = h.substring(1, h.length - 1);
  while (h.endsWith('.')) {
    h = h.substring(0, h.length - 1);
  }
  if (h.isEmpty) return true;
  if (h == 'localhost' || h.endsWith('.localhost')) return true;
  if (h.contains(':')) return _ipv6Local(h);
  final v4 = _inetAton(h);
  if (v4 != null) return _ipv4Local(v4);
  if (!h.contains('.')) return true;
  const suffixes = [
    '.local',
    '.lan',
    '.home',
    '.internal',
    '.localdomain',
    '.intranet',
    '.corp',
    '.home.arpa',
  ];
  return suffixes.any(h.endsWith);
}

/// C'deki `inet_aton` kurallari: 1-4 parca, onaltilik (0x), sekizlik (0 ile
/// baslayan) ve onluk sayilar. Gecersizse null (alan adi sayilir).
int? _inetAton(String h) {
  final parts = h.split('.');
  if (parts.isEmpty || parts.length > 4) return null;
  final nums = <int>[];
  for (final p in parts) {
    if (p.isEmpty) return null;
    int? n;
    if (RegExp(r'^0[xX][0-9a-fA-F]*$').hasMatch(p)) {
      n = p.length == 2 ? 0 : int.tryParse(p.substring(2), radix: 16);
    } else if (RegExp(r'^0[0-7]+$').hasMatch(p)) {
      n = int.tryParse(p, radix: 8);
    } else if (RegExp(r'^[0-9]+$').hasMatch(p)) {
      n = int.tryParse(p);
    } else {
      return null;
    }
    if (n == null) return null;
    nums.add(n);
  }
  const lastMax = [0, 4294967296, 16777216, 65536, 256];
  const weight = [16777216, 65536, 256];
  final last = nums.last;
  if (last >= lastMax[nums.length]) return null;
  var v = last;
  for (var i = 0; i < nums.length - 1; i++) {
    if (nums[i] > 255) return null;
    v += nums[i] * weight[i];
  }
  return v;
}

bool _ipv4Local(int v) {
  final a = (v >> 24) & 255;
  final b = (v >> 16) & 255;
  if (a == 0 || a == 10 || a == 127) return true;
  if (a == 169 && b == 254) return true; // link-local
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  if (a == 100 && b >= 64 && b <= 127) return true; // CGNAT / Tailscale
  if (a >= 240) return true; // ayrilmis ve yayin (broadcast)
  return false;
}

bool _ipv6Local(String h) {
  final List<int> b;
  try {
    b = Uri.parseIPv6Address(h.split('%').first);
  } on FormatException {
    return true; // cozulemeyen IPv6 adresi guvenli sayilmaz
  }
  if (b.length != 16) return true;
  final allZero = b.every((x) => x == 0);
  final loopback = b.take(15).every((x) => x == 0) && b[15] == 1;
  if (allZero || loopback) return true;
  if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true; // fe80::/10
  if (b[0] == 0xfe && (b[1] & 0xc0) == 0xc0) return true; // fec0::/10
  if ((b[0] & 0xfe) == 0xfc) return true; // fc00::/7
  // ::ffff:a.b.c.d -> IPv4
  final mapped = b.take(10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
  if (mapped) {
    final v4 = (b[12] << 24) | (b[13] << 16) | (b[14] << 8) | b[15];
    return _ipv4Local(v4);
  }
  return false;
}

/// HTTP basligi degeri icin: satir sonu ve denetim karakterlerini atar,
/// uzunlugu sinirlar. Bos kalirsa null.
String? safeHeaderValue(String? v, {int max = 300}) {
  if (v == null) return null;
  var t = v.replaceAll(_ctrl, '').trim();
  if (t.isEmpty) return null;
  if (t.length > max) t = t.substring(0, max);
  return t;
}

/// Referer degeri: yalnizca http(s) adresi olabilir.
String? safeReferrer(String? v) {
  final t = safeHeaderValue(v, max: 500);
  if (t == null) return null;
  return checkWebUrl(t, allowLocal: true).ok ? t : null;
}

/// Saglayicinin yolladigi kimligi adres parcasi olarak guvenli yazar. Normal
/// (rakam ve harf) kimlikler degismez.
String safeSegment(String id) => Uri.encodeComponent(id);

/// Dosya uzantisi: 1-6 harf/rakam, yoksa [fallback].
String safeExtension(String? ext, {String fallback = 'mp4'}) {
  final t = (ext ?? '').trim().toLowerCase();
  return RegExp(r'^[a-z0-9]{1,6}$').hasMatch(t) ? t : fallback;
}
