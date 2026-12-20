/// Otomatik guncelleme (EPG ve kanal listesi) icin saf yardimcilar.
library;

/// Secilebilir guncelleme araliklari (saat). 0: kapali.
const List<int> kRefreshChoices = [0, 3, 6, 12, 24];

/// Varsayilan araliklar: EPG 6 saat, kanal listesi 12 saat.
const int kDefaultEpgRefreshHours = 6;
const int kDefaultListRefreshHours = 12;

/// Son deneme basarisiz olduysa yeniden deneme bekleme suresi ust siniri.
const Duration kRetryAfterFailure = Duration(minutes: 30);

/// Ayardaki deger gecerli bir secenek mi; degilse [fallback].
int validRefreshHours(Object? v, int fallback) =>
    v is int && kRefreshChoices.contains(v) ? v : fallback;

/// "Kapalı", "3 saatte bir" ...
String refreshLabel(int hours) => hours <= 0 ? 'Kapalı' : '$hours saatte bir';

/// Guncelleme zamani geldi mi?
///
/// [last]: son DENEMENIN zamani (basarisiz olsa da); hic denenmediyse null.
/// [hours]: ayarlanan aralik (0: kapali, hicbir zaman). [lastFailed]: son deneme
/// basarisizsa en gec 30 dakika sonra yeniden denenir (her kontrolde degil,
/// sunucuyu yormamak icin). Saat geriye alinmissa (son > simdi) zamani gelmis sayilir.
bool refreshDue({
  required DateTime? last,
  required DateTime now,
  required int hours,
  bool lastFailed = false,
}) {
  if (hours <= 0) return false;
  if (last == null) return true;
  if (now.isBefore(last)) return true;
  final full = Duration(hours: hours);
  final wait = lastFailed && full > kRetryAfterFailure ? kRetryAfterFailure : full;
  return now.difference(last) >= wait;
}

/// Acilista EPG iki kez indirilmesin diye: son basarili yuklemeden bu kadar
/// kisa sure gectiyse ve ayni liste ve adres icinse yeniden indirilmez.
const Duration kEpgFreshFor = Duration(minutes: 10);

/// EPG yeniden indirilmeli mi? [force]: kullanici elle yeniledi ya da zamanlayici
/// zamani geldi dedi.
bool epgNeedsDownload({
  required bool force,
  required DateTime? loadedAt,
  required String? loadedSourceId,
  required String? loadedUrl,
  required String? sourceId,
  required String? url,
  required DateTime now,
}) {
  if (force) return true;
  if (loadedAt == null) return true;
  if (loadedSourceId != sourceId || loadedUrl != url) return true;
  if (now.isBefore(loadedAt)) return true;
  return now.difference(loadedAt) >= kEpgFreshFor;
}
