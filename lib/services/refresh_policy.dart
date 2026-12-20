/// Otomatik guncelleme (EPG ve kanal listesi) icin saf yardimcilar.
library;

/// Secilebilir guncelleme araliklari (saat). 0: kapali.
const List<int> kRefreshChoices = [0, 3, 6, 12, 24];

/// Varsayilan araliklar: EPG 6 saat, kanal listesi kapali (yalnizca elle).
const int kDefaultEpgRefreshHours = 6;
const int kDefaultListRefreshHours = 0;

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

/// Acilista kanal listesi sunucudan indirilmeli mi? Yalnizca kayitli liste hic
/// yoksa (ilk acilis). Kayitli liste varsa acilista indirme YAPILMAZ; liste yalniz
/// kullanici yenileyince (⟳) ya da ayardaki aralik uygulama acikken dolunca yenilenir.
bool launchFetchNeeded({required bool hasCache}) => !hasCache;

/// Diskteki EPG'nin hic program icermeyecek kadar eskimesi: indirildiginde yalnizca
/// ilk ~36 saat kayitlidir, bu yuzden bunun ustu bos rehber gosterirdi.
const Duration kEpgUsefulFor = Duration(hours: 30);

/// Acilista diskteki EPG kullanilabilir mi? [configuredHours]: EPG aralik ayari
/// (0 kapali: aralik yok, yalnizca [kEpgUsefulFor] sinirina bakilir). Saat geriye
/// alinmissa (kayit gelecekte) kullanilmaz.
bool epgCacheUsable({
  required DateTime? cachedAt,
  required DateTime now,
  required int configuredHours,
}) {
  if (cachedAt == null || now.isBefore(cachedAt)) return false;
  final age = now.difference(cachedAt);
  if (age >= kEpgUsefulFor) return false;
  return configuredHours <= 0 || age < Duration(hours: configuredHours);
}

/// Listenin son guncellenme zamani yazisi: "bugun 19:57" ya da "18.12 19:57".
String updateWhen(DateTime at, DateTime now) {
  final l = at.toLocal();
  final n = now.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(l.hour)}:${two(l.minute)}';
  final same = l.year == n.year && l.month == n.month && l.day == n.day;
  return same ? 'bugün $hm' : '${two(l.day)}.${two(l.month)} $hm';
}

/// Yenile simgesinin ipucu; son guncelleme zamani biliniyorsa onu da yazar.
String refreshTooltip(DateTime? updatedAt, DateTime now) => updatedAt == null
    ? 'Listeyi yenile'
    : 'Listeyi yenile (son güncelleme: ${updateWhen(updatedAt, now)})';
