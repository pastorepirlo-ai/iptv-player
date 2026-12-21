/// Sunucudan gelen yanitlar icin boyut / sure siniri ve "bu beklenen icerik
/// mi" kontrolleri. Saf Dart: ag baglantisi kurmaz, yalnizca verilen akisi
/// okur; bu yuzden birim testi kolaydir.
///
/// Amac: bozuk ya da kotu niyetli bir sunucunun (ya da araya giren bir giris
/// sayfasinin) bellegi doldurmasini, uygulamayi sonsuz okumaya sokmasini ya da
/// "liste" diye bir web sayfasi vermesini yakalamak. Sunucunun YALAN soyledigi
/// ama bicimi gecerli icerigi bu katman ayirt edemez.
library;

import 'dart:typed_data';

/// Mesaji sabit ve gizli bilgi icermeyen ag guvenlik hatasi.
class NetGuardException implements Exception {
  const NetGuardException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Xtream API yanitinin en buyuk boyutu (bayt).
const int kMaxApiBytes = 200 * 1024 * 1024;

/// M3U listesinin en buyuk boyutu (bayt).
const int kMaxPlaylistBytes = 200 * 1024 * 1024;

/// EPG (XMLTV) indirmesinde en buyuk ag boyutu ve acilmis (gzip sonrasi) boyut.
const int kMaxEpgWireBytes = 150 * 1024 * 1024;
const int kMaxEpgXmlBytes = 800 * 1024 * 1024;

/// EPG indirme + ayristirma icin toplam sure siniri.
const Duration kMaxEpgTime = Duration(minutes: 10);

/// Sure siniri olan indirmelerde sunucunun hic veri yollamadigi en uzun sure.
const Duration kMaxIdle = Duration(seconds: 60);

/// Film/dizi kategori sayilari icin tum listeyi akitirken toplam sure siniri.
const Duration kMaxCountTime = Duration(minutes: 6);

/// Bir listede en cok bu kadar yayin satiri okunur.
const int kMaxPlaylistEntries = 400000;

/// GitHub surum yanitinin en buyuk boyutu.
const int kMaxReleaseJsonBytes = 2 * 1024 * 1024;

/// [s] akisini aynen iletir; [maxBytes] asilirsa ya da [maxTime] dolarsa
/// [NetGuardException] atar.
Stream<List<int>> limitStream(
  Stream<List<int>> s,
  int maxBytes, {
  String what = 'Yanıt',
  Duration? maxTime,
  Duration maxIdle = kMaxIdle,
}) async* {
  var n = 0;
  final clock = Stopwatch()..start();
  // Sure siniri yalnizca veri geldikce denetlenir; sunucu susarsa okuma sonsuza
  // kadar beklemesin diye sessizlik de sinirlanir.
  final src = maxTime == null
      ? s
      : s.timeout(maxIdle, onTimeout: (sink) {
          sink
            ..addError(NetGuardException('$what gelmiyor, okuma durduruldu'))
            ..close();
        });
  await for (final chunk in src) {
    n += chunk.length;
    if (n > maxBytes) {
      throw NetGuardException('$what çok büyük, okuma durduruldu');
    }
    if (maxTime != null && clock.elapsed > maxTime) {
      throw NetGuardException('$what çok uzun sürdü, okuma durduruldu');
    }
    yield chunk;
  }
}

/// Akisin tamamini [maxBytes] siniri ile bellege okur.
Future<Uint8List> readLimited(
  Stream<List<int>> s,
  int maxBytes, {
  String what = 'Yanıt',
}) async {
  final b = BytesBuilder(copy: false);
  await for (final c in limitStream(s, maxBytes, what: what)) {
    b.add(c);
  }
  return b.takeBytes();
}

/// Icerik bir isaretleme (HTML/XML) ile basliyor mu? BOM ve bosluk yok sayilir.
/// JSON bekleyen yerde HTML gelmesi tipik olarak giris/hata/yonlendirme
/// sayfasidir.
bool startsWithMarkup(List<int> bytes) {
  var i = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    i = 3;
  }
  while (i < bytes.length && i < 64) {
    final c = bytes[i];
    if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
      i++;
      continue;
    }
    return c == 0x3C; // '<'
  }
  return false;
}

/// JSON bekleyen yanit web sayfasi cikarsa [NetGuardException] atar.
void ensureNotMarkup(List<int> bytes) {
  if (startsWithMarkup(bytes)) {
    throw const NetGuardException(
      'Sunucu beklenen veri yerine bir web sayfası döndürdü '
      '(giriş ya da hata sayfası olabilir)',
    );
  }
}

/// Metin bir M3U listesine benziyor mu: `#EXTM3U`/`#EXTINF` ya da en az bir
/// adres satiri icermeli ve HTML ile baslamamali.
bool looksLikeM3u(String text) {
  final head = text.length > 8192 ? text.substring(0, 8192) : text;
  final t = head.trimLeft();
  if (t.startsWith('<')) return false;
  final low = head.toLowerCase();
  return low.contains('#extm3u') || low.contains('#extinf') || low.contains('://');
}
