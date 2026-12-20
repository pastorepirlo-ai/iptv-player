/// Oynatma kararlari (saf, arayuzsuz): oynatma modlari, uyarlanir arabellek,
/// takilma sebebi siniflandirma, cozucu yedek sirasi ve kademeli yeniden
/// baglanma beklemesi. Bu dosyadaki hicbir sayi bir cihazda OLCULMEDI; hepsi
/// baslangic degeridir ve testleri yalnizca mantigi dogrular.
library;

import 'dart:math' as math;

import 'play_options.dart';

/// Varsayilan degerler ([AppSettings] ayni sabitleri kullanir). Elle bunlardan
/// farkli bir deger secilirse mod degil o deger gecerli olur.
const int kDefaultStallSeconds = 12;
const int kDefaultNetTimeoutSec = 20;
const int kDefaultReconnectTries = 3;

/// Oynatma modu. Uc modun arabellek, takilma bekcisi, ag zaman asimi ve yeniden
/// deneme sayisi gercekten farklidir ([effectivePlayback]).
enum PlayMode {
  auto(
    'Otomatik',
    'Bugünkü ayarla başlar; yayın sık takılırsa arabelleği kendiliğinden büyütür, '
        '20 dakika sakin geçerse küçültür. Android\'de en çok orta, Windows\'ta büyük arabelleğe çıkar.',
  ),
  stable(
    'Kararlı',
    'Büyük arabellek (25 sn), başta ve kopmadan sonra birkaç saniye bekleyip doldurur, '
        'daha sabırlı takılma bekçisi (15 sn), 8 yeniden deneme. Kanal birkaç sn geç açılır.',
  ),
  performance(
    'Performans',
    'Küçük arabellek (5 sn), hızlı kanal geçişi ve düşük gecikme, takılma bekçisi 8 sn, '
        '3 deneme. Zayıf ağda daha sık kesilebilir.',
  );

  const PlayMode(this.label, this.hint);

  final String label;
  final String hint;
}

/// Bir modun mpv arabellek degerleri. [level] yalnizca [PlayMode.auto] icin
/// (0: bugunku varsayilan, 1: orta, 2: buyuk).
Map<String, String> modeBuffer(PlayMode mode, {int level = 0}) {
  switch (mode) {
    case PlayMode.performance:
      return const {
        'demuxer-readahead-secs': '3',
        'demuxer-max-bytes': '16MiB',
        'demuxer-max-back-bytes': '8MiB',
        'cache-secs': '5',
        'cache-pause': 'yes',
        'cache-pause-wait': '1',
        'cache-pause-initial': 'no',
      };
    case PlayMode.stable:
      return const {
        'demuxer-readahead-secs': '25',
        'demuxer-max-bytes': '96MiB',
        'demuxer-max-back-bytes': '32MiB',
        'cache-secs': '25',
        'cache-pause': 'yes',
        'cache-pause-wait': '5',
        'cache-pause-initial': 'yes',
      };
    case PlayMode.auto:
      switch (math.min(2, math.max(0, level))) {
        case 0:
          return bufferProps(BufferProfile.standard);
        case 1:
          return const {
            'demuxer-readahead-secs': '25',
            'demuxer-max-bytes': '96MiB',
            'demuxer-max-back-bytes': '32MiB',
            'cache-secs': '25',
            'cache-pause': 'yes',
            'cache-pause-wait': '3',
            'cache-pause-initial': 'no',
          };
        default:
          return const {
            'demuxer-readahead-secs': '60',
            'demuxer-max-bytes': '150MiB',
            'demuxer-max-back-bytes': '50MiB',
            'cache-secs': '60',
            'cache-pause': 'yes',
            'cache-pause-wait': '5',
            'cache-pause-initial': 'no',
          };
      }
  }
}

/// Gecerli (etkin) oynatma degerleri.
class EffectivePlayback {
  const EffectivePlayback({
    required this.buffer,
    required this.stallSeconds,
    required this.netTimeoutSec,
    required this.reconnectTries,
  });

  final Map<String, String> buffer;
  final int stallSeconds;
  final int netTimeoutSec;
  final int reconnectTries;
}

/// Modun takilma bekcisi, ag zaman asimi ve deneme sayisi.
({int stall, int net, int tries}) _modeNumbers(PlayMode m) {
  switch (m) {
    case PlayMode.auto:
      return (stall: kDefaultStallSeconds, net: kDefaultNetTimeoutSec, tries: 5);
    case PlayMode.stable:
      return (stall: 15, net: 30, tries: 8);
    case PlayMode.performance:
      return (stall: 8, net: 10, tries: 3);
  }
}

/// Mod ve elle yapilan ayarlardan gecerli degerleri bulur. Kural: kullanici bir
/// ayari varsayilandan DEGISTIRDIYSE o deger gecer; varsayilanda biraktiysa mod
/// belirler ("Standart" arabellek = mod belirler).
EffectivePlayback effectivePlayback({
  required PlayMode mode,
  required BufferProfile manualBuffer,
  required int manualStall,
  required int manualNetTimeout,
  required int manualTries,
  int level = 0,
}) {
  final n = _modeNumbers(mode);
  return EffectivePlayback(
    buffer: manualBuffer != BufferProfile.standard
        ? bufferProps(manualBuffer)
        : modeBuffer(mode, level: level),
    stallSeconds: manualStall != kDefaultStallSeconds ? manualStall : n.stall,
    netTimeoutSec:
        manualNetTimeout != kDefaultNetTimeoutSec ? manualNetTimeout : n.net,
    reconnectTries:
        manualTries != kDefaultReconnectTries ? manualTries : n.tries,
  );
}

/// Otomatik modda arabellek kademesi: yayin takilinca bir kademe buyur, uzun
/// sure sakin gecince bir kademe kuculur. Sinirsiz buyumez ([maxLevel]).
const int kAdaptMaxLevelWindows = 2;
const int kAdaptMaxLevelAndroid = 1;

/// Son sorundan bu kadar sure sakin gecerse kademe duser.
const Duration kAdaptCalmAfter = Duration(minutes: 20);

/// Ayni kesinti icin ard arda gelen olaylar tek sorun sayilir.
const Duration kAdaptCooldown = Duration(minutes: 2);

class AdaptiveBuffer {
  AdaptiveBuffer({this.maxLevel = kAdaptMaxLevelAndroid});

  int maxLevel;
  int level = 0;
  DateTime? _lastTrouble;

  /// Sorun (ag takilmasi/kopma) bildirir; kademe degistiyse true.
  bool onTrouble(DateTime now) {
    final last = _lastTrouble;
    _lastTrouble = now;
    if (last != null && now.difference(last) < kAdaptCooldown) return false;
    if (level >= maxLevel) return false;
    level++;
    return true;
  }

  /// Zaman gecisi; sakin gecen sure dolduysa kademe duser, degistiyse true.
  bool tick(DateTime now) {
    final last = _lastTrouble;
    if (level == 0 || last == null) return false;
    if (now.difference(last) < kAdaptCalmAfter) return false;
    level--;
    _lastTrouble = now;
    return true;
  }

  /// Ust siniri degistirir (kademe sinirin ustundeyse indirir).
  void setMaxLevel(int m) {
    maxLevel = m;
    if (level > m) level = m;
  }
}

/// Cozucu yedek sirasi (mpv `hwdec` degerleri): once kullanicinin secimi, sonra
/// uyumlu donanim, en son yazilim. Yazilim zaten seciliyse tek elemanli.
List<String> hwLadder(HwDec configured, {required bool windows}) {
  final first = configured.valueFor(windows: windows);
  if (first == 'no') return const ['no'];
  final out = <String>[first];
  for (final v in const ['auto-copy', 'no']) {
    if (!out.contains(v)) out.add(v);
  }
  return out;
}

/// [level] kademesindeki cozucu degeri (sira disindaysa sonuncu).
String hwAt(List<String> ladder, int level) =>
    ladder[math.min(ladder.length - 1, math.max(0, level))];

/// Video denetleyicisi olusurken mpv'ye verilecek baslangic `hwdec` degeri.
/// media_kit denetleyiciyi kurarken mpv'nin `hwdec` degerini kendi varsayilanina
/// sifirlar (Windows 'auto', Android 'auto-safe'); uygulama acilirken yazilan
/// kayitli secim (Uyumlu, Yazilim, NVDEC Copy) bu yuzden kaybolurdu. Secim
/// denetleyiciye yapilandirmayla verilir. Android'de deger media_kit'in
/// varsayilani olan 'auto-safe' ise null doner: emulatorde yazilima zorlayan
/// media_kit karari bozulmaz.
String? startupHwdec(HwDec choice, int level, {required bool windows}) {
  final v = hwAt(hwLadder(choice, windows: windows), level);
  if (windows) return v;
  return v == 'auto-safe' ? null : v;
}

/// Cozucu kaynakli takilma [needed] kez, [within] icinde olduysa yedege gec.
bool shouldEscalateDecoder(
  List<DateTime> freezes,
  DateTime now, {
  int needed = 2,
  Duration within = const Duration(minutes: 10),
}) =>
    freezes.where((t) => now.difference(t) <= within).length >= needed;

/// Kademeli yeniden baglanma beklemesi: ilk deneme [baseSec], sonrakiler iki
/// katina cikar, en cok [capSec] (taban daha buyukse taban). [attempt] 1'den baslar.
Duration reconnectBackoff(int baseSec, int attempt, {int capSec = 20}) {
  final base = math.max(1, baseSec);
  final cap = math.max(capSec, base);
  final n = math.max(1, attempt);
  final secs = base * math.pow(2, math.min(n - 1, 10)).toInt();
  return Duration(seconds: math.min(secs, cap));
}

/// Ag yokken yeniden denemeden once beklenen en cok tur sayisi ve araligi
/// (18 x 10 sn = 3 dk). Bu surede deneme hakki harcanmaz.
const int kMaxOfflineWaits = 18;
const Duration kOfflineRecheck = Duration(seconds: 10);

/// Mod satiri (oynatici istatistiginde): mod, otomatik kademe ve cozucu yedegi.
String modeLine(PlayMode mode, {required int level, required String hwdecNow, required int hwLevel}) {
  final lv = mode == PlayMode.auto ? ' (kademe $level)' : '';
  final hw = hwLevel > 0 ? ' · çözücü yedeği: $hwdecNow' : '';
  return 'Mod: ${mode.label}$lv$hw';
}

/// Arka plandan donuste canli yayin bu kadar sureden uzun disarida kaldiysa
/// (yalnizca Android) yayin yeniden acilir: bayat tampon ve kopmus goruntu
/// yuzeyi yerine canli yayina ve temiz bir cozucuye donulur.
const Duration kResumeRefreshAfter = Duration(seconds: 15);

bool shouldRefreshOnResume({
  required Duration away,
  required bool android,
  required bool playing,
}) =>
    android && playing && away >= kResumeRefreshAfter;

/// Arka plandan donuste yapilacak is.
enum ResumeAction {
  /// Hicbir sey (kullanici zaten duraklatmisti ya da Android degil).
  none,

  /// Kaldigi yerden surdur.
  play,

  /// Uzun ara (yalnizca canli yayin): yayini bastan ac, bayat tampon yerine
  /// canliya don.
  reload,
}

/// Arka plandan donuste ne yapilacagi. Android'de video bileseni arka plana
/// girince oynatmayi kendisi duraklatir ve donuste surdurmez; bu yuzden karar,
/// uygulama arka plana gitmeden ONCE oynatilip oynatilmadigina ([wasPlaying])
/// gore verilir, donustaki anlik duruma gore degil. Film ve dizi bolumu her
/// zaman kaldigi yerden surer; yalnizca canli yayin uzun aradan sonra yenilenir.
ResumeAction resumeActionFor({
  required Duration away,
  required bool android,
  required bool wasPlaying,
  required bool live,
}) {
  if (!android || !wasPlaying) return ResumeAction.none;
  if (!live) return ResumeAction.play;
  return shouldRefreshOnResume(away: away, android: android, playing: wasPlaying)
      ? ResumeAction.reload
      : ResumeAction.play;
}

/// Kanal degisiminde son tiklamadan sonra yayini acmadan once beklenen sure.
/// Bu sure icinde baska bir kanal secilirse ara kanal hic acilmaz.
const Duration kOpenSettle = Duration(milliseconds: 150);
