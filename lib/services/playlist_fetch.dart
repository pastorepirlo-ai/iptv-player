/// M3U listesini adresten indirir: adres turu denetimi, boyut siniri ve
/// "bu gercekten bir liste mi" kontrolu ile.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'net_guard.dart';
import 'url_guard.dart';

/// Hata mesajlarinda adres, kullanici adi ya da sifre yer almaz.
Future<String> downloadPlaylistText(String url, String userAgent) async {
  final v = checkWebUrl(url, allowLocal: true);
  if (!v.ok) throw NetGuardException(v.reason);
  final client = http.Client();
  try {
    return await _go(client, url, userAgent).timeout(const Duration(seconds: 120));
  } finally {
    client.close();
  }
}

Future<String> _go(http.Client client, String url, String userAgent) async {
  final req = http.Request('GET', Uri.parse(url))..headers['User-Agent'] = userAgent;
  final res = await client.send(req);
  if (res.statusCode != 200) {
    throw Exception('Sunucu hata verdi (${res.statusCode})');
  }
  final len = res.contentLength;
  if (len != null && len > kMaxPlaylistBytes) {
    throw const NetGuardException('Liste çok büyük, okuma durduruldu');
  }
  final bytes = await readLimited(res.stream, kMaxPlaylistBytes, what: 'Liste');
  return _checked(utf8.decode(bytes, allowMalformed: true));
}

/// Yerel M3U dosyasini okur (boyut siniri ve icerik kontrolu ile).
Future<String> readPlaylistFile(String path) async {
  final f = File(path);
  if (await f.length() > kMaxPlaylistBytes) {
    throw const NetGuardException('Liste çok büyük, okuma durduruldu');
  }
  return _checked(utf8.decode(await f.readAsBytes(), allowMalformed: true));
}

String _checked(String text) {
  if (!looksLikeM3u(text)) {
    throw const NetGuardException(
      'Bu adres bir M3U listesi döndürmedi (giriş ya da hata sayfası olabilir)',
    );
  }
  return text;
}
