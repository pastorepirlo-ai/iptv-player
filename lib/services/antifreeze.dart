/// Otomatik takilma korumasi (saf, arayuzsuz): tamponlama ile gercek takilmayi
/// ayirma, "ses suruyor, goruntu donuk" tespiti, sonsuz yeniden baglanma
/// dongusunu onleme ve cihazda ogrenilen cozucu kademesi. Kullaniciya ayar
/// sunulmaz; hepsi varsayilan olarak acik ve otomatiktir.
///
/// Bu dosyadaki esikler bir cihazda OLCULMEDI; testler yalnizca mantigi dogrular.
/// Saglayicidan gelen bozuk yayin uygulama tarafindan duzeltilemez: burada
/// yalnizca uygulamanin KENDI hatasi (cozucu, tampon, yeniden baglanma) ele alinir.
library;

import 'dart:math' as math;

// ---------------------------------------------------------------------------
// Tamponlama mi, gercek takilma mi?

/// Konum ilerlemedigi halde sebep:
/// - [buffering]: veri geliyor (tampon doluyor), yavas ama canli; BEKLE.
/// - [network]: veri gelmiyor (baglanti ya da saglayici); yeniden baglan.
/// - [decoder]: tamponda veri var ama oynatma ilerlemiyor (cozucu/goruntu).
enum StallKind {
  buffering('tamponlanıyor'),
  network('ağ'),
  decoder('çözücü');

  const StallKind(this.label);

  final String label;
}

/// Tamponun "buyuyor" sayilmasi icin gereken en az artis (saniye).
const double kCacheGrowthMin = 0.5;

/// Tamponda bu kadar veri varken konum ilerlemiyorsa sorun cozucudedir.
const double kDecoderCacheSecs = 3.0;

/// Veri gelirken (yavas tamponlama) yeniden baglanmadan once beklenen en az sure.
int bufferingPatience(int stallSeconds) => math.max(30, stallSeconds * 3);

/// Konum [stallSeconds]'den uzun ilerlemedi; sebebi bul.
///
/// [pausedForCache]: mpv `paused-for-cache`. [cacheSecs]: `demuxer-cache-duration`.
/// [cacheGrowthSecs]: takilma penceresinde `demuxer-cache-time` artisi (bilinmiyorsa
/// null). [buffering]: kesintisiz tamponlama suresi. Emin degilse AG sayilir
/// (cozucu yedegine yalnizca acik kanitla gecilir).
StallKind judgeStall({
  required bool pausedForCache,
  double? cacheSecs,
  double? cacheGrowthSecs,
  Duration buffering = Duration.zero,
  int patienceSecs = 30,
}) {
  final growing = cacheGrowthSecs != null && cacheGrowthSecs >= kCacheGrowthMin;
  final patient = buffering.inSeconds < patienceSecs;
  if (pausedForCache) {
    return growing && patient ? StallKind.buffering : StallKind.network;
  }
  if (cacheSecs != null && cacheSecs >= kDecoderCacheSecs) return StallKind.decoder;
  if (growing && patient) return StallKind.buffering;
  return StallKind.network;
}

// ---------------------------------------------------------------------------
// Goruntu donarken ses suruyor mu?
//
// Kullanilan mpv sinyalleri (mpv 0.35 kaynak kodundan okundu; cihazda dogrulama
// icin istatistik kutusundaki "goruntu izleme" satirina bakilir):
// - `time-pos`: goruntu varken SON GOSTERILEN KAREnin zamani (video_pts). Cozucu
//   ya da goruntu yuzeyi donarsa durur.
// - `audio-pts`: sesin gercek calma konumu; goruntuden bagimsiz ilerler.
// Ikisi birlikte "ses suruyor, goruntu donuk" durumunu gosterir. `demuxer-cache-
// state` icindeki akis basina bilgi (`ts-per-stream`) mpv'ye cok sonra eklendi;
// Windows'ta 0.3.7 teshisi bu libmpv'de olmadigini gosterdi. Bu yuzden donmanin
// sebebi (cozucu mu, saglayici mi) ayirt EDILEMEZ; tek guvenli adim yeniden acmaktir.

/// Bir olcum: [video] son gosterilen karenin zamani, [audio] sesin konumu (sn).
/// Okunamayan deger null'dir.
class StreamProgress {
  const StreamProgress({this.video, this.audio});

  final double? video;
  final double? audio;
}

double? _secs(String? raw) {
  final n = double.tryParse(raw?.trim() ?? '');
  return (n != null && n.isFinite) ? n : null;
}

/// mpv `time-pos` ve `audio-pts` metinlerini sayiya cevirir. Okunamayan ya da
/// beklenmeyen metin null olur: bu durumda hicbir sey tetiklenmez.
StreamProgress parsePositions(String? timePos, String? audioPts) =>
    StreamProgress(video: _secs(timePos), audio: _secs(audioPts));

/// Okuma basarisizsa istatistik kutusunda gosterilecek kisa teshis. Yalnizca
/// ozellik adlari ve kisaltilmis deger icerir; adres/parola icermez. Basa `!`
/// konmus metin okuma hatasidir (ornegin `!StateError`).
String describeProbe(String? timePos, String? audioPts) {
  String cut(String t) {
    final one = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return one.length > 30 ? '${one.substring(0, 30)}…' : one;
  }

  String one(String name, String? raw) {
    if (raw == null) return '$name okunamadı';
    if (raw.startsWith('!')) return '$name okuma hatası ${cut(raw.substring(1))}';
    if (raw.trim().isEmpty) return '$name boş değer';
    if (_secs(raw) == null) return '$name sayı değil: ${cut(raw)}';
    return '';
  }

  final parts = [one('time-pos', timePos), one('audio-pts', audioPts)]
      .where((t) => t.isNotEmpty);
  return parts.isEmpty ? 'okunuyor' : parts.join(' · ');
}

/// Goruntu bu sure ilerlemezken ses ilerliyorsa goruntu donmus sayilir.
const Duration kVideoFreezeAfter = Duration(seconds: 8);

/// Goruntunun bu kadar (saniye) ilerledigi gorulmeden donma sayilmaz. Boylece
/// tek karelik kapak resmi olan radyo kanallari yanlis alarm vermez.
const double kVideoSeenSeconds = 3.0;

/// Bundan kucuk okuma konumu degisimi "ilerleme" sayilmaz (saniye).
const double kVideoMoveEps = 0.05;

/// Ard arda iki olcum arasi bundan uzunsa (uygulama uyudu) olcum bastan baslar.
const Duration kProbeGap = Duration(seconds: 20);

class VideoFreezeDetector {
  VideoFreezeDetector({this.freezeAfter = kVideoFreezeAfter});

  final Duration freezeAfter;

  DateTime? _last;
  double _vReader = 0;
  DateTime _vMovedAt = DateTime.fromMillisecondsSinceEpoch(0);
  double _aAtMove = 0;
  double _seen = 0;

  /// Bu oynatmada goruntunun ilerledigi yeterince gorulduyse true.
  bool get seen => _seen >= kVideoSeenSeconds;

  /// Kanal degisti, duraklatildi, atlandi ya da uygulama arka plana gitti.
  void reset() {
    _last = null;
    _seen = 0;
  }

  /// Bir olcum ekler; goruntu donmus, ses suruyorsa true doner. Ses de
  /// durduysa genel bir takilmadir, burada degil konum bekcisinde ele alinir.
  bool add(DateTime now, StreamProgress? p) {
    final v = p?.video;
    final a = p?.audio;
    if (v == null || a == null) {
      reset();
      return false;
    }
    final last = _last;
    if (last == null || now.difference(last) > kProbeGap) {
      _last = now;
      _vReader = v;
      _vMovedAt = now;
      _aAtMove = a;
      _seen = 0;
      return false;
    }
    _last = now;
    final dv = v - _vReader;
    _vReader = v;
    if (dv < 0 || dv > kVideoMoveEps) {
      if (dv > 0) _seen += dv;
      _vMovedAt = now;
      _aAtMove = a;
      return false;
    }
    if (!seen) return false;
    final idle = now.difference(_vMovedAt);
    if (idle < freezeAfter) return false;
    final audioAdv = a - _aAtMove;
    return audioAdv >= idle.inMilliseconds / 1000.0 * 0.5;
  }
}

// ---------------------------------------------------------------------------
// Kasma: konum ilerliyor ama kareler atlaniyor

/// Kasma olcum penceresi. Pencerenin en az %75'i dolmadan karar verilmez.
const Duration kStutterWindow = Duration(seconds: 20);

/// Pencerede beklenen karenin bu orani ve en az [kStutterMinDrops] kare atlandiysa
/// kasma sayilir.
const double kStutterDropRatio = 0.15;
const int kStutterMinDrops = 30;

/// Ayni oynatmada kasma uyarisi bu sureden sik verilmez.
const Duration kStutterCooldown = Duration(minutes: 2);

/// [StutterDetector.add] sonucu: pencerede atlanan kare ve beklenen kareye orani.
class StutterHit {
  const StutterHit(this.drops, this.ratio);

  final int drops;
  final double ratio;

  /// "%23 (140 kare)".
  String get text => '%${(ratio * 100).round()} ($drops kare)';
}

/// Atlanan kare sayaci (mpv `frame-drop-count` + `decoder-frame-drop-count`)
/// uzerinden kasmayi bulur. Yalnizca tamponda yeterli veri VARKEN sayar: veri
/// yoksa sorun agdadir ve bekciye birakilir. Esikler bir cihazda OLCULMEDI.
class StutterDetector {
  StutterDetector({this.window = kStutterWindow});

  final Duration window;

  final List<(DateTime, int)> _s = [];
  DateTime? _firedAt;

  void reset() {
    _s.clear();
  }

  /// Bir olcum ekler; kasma bulunduysa [StutterHit], yoksa null doner.
  /// [drops]: sayacin toplami (okunamadiysa null). [fps]: yayinin kare hizi
  /// (bilinmiyorsa 25 sayilir). [cacheHealthy]: tamponda yeterli veri var ve
  /// mpv "onbellek icin duraklamis" degil.
  StutterHit? add(
    DateTime now, {
    required int? drops,
    required double? fps,
    required bool cacheHealthy,
  }) {
    if (drops == null || !cacheHealthy) {
      reset();
      return null;
    }
    if (_s.isNotEmpty) {
      final last = _s.last;
      // Sayac azaldiysa yeni oynatma; uzun bosluk varsa (uyku, duraklatma) bastan.
      if (drops < last.$2 || now.difference(last.$1) > kProbeGap) _s.clear();
    }
    _s.add((now, drops));
    _s.removeWhere((e) => now.difference(e.$1) > window);
    final first = _s.first;
    final span = now.difference(first.$1);
    if (span.inMilliseconds < window.inMilliseconds * 0.75) return null;
    final f = (fps != null && fps.isFinite && fps >= 5 && fps <= 120) ? fps : 25.0;
    final expected = f * span.inMilliseconds / 1000.0;
    final dropped = drops - first.$2;
    final ratio = expected <= 0 ? 0.0 : dropped / expected;
    if (dropped < kStutterMinDrops || ratio < kStutterDropRatio) return null;
    final fired = _firedAt;
    if (fired != null && now.difference(fired) < kStutterCooldown) return null;
    _firedAt = now;
    _s.clear();
    return StutterHit(dropped, ratio);
  }
}

/// Istatistik satiri: kasma hic olmadiysa bos metin.
String stutterLine(int count, String? last) => count <= 0
    ? ''
    : '\nKasma: $count${last == null ? '' : ' · son: kare kaybı $last, ağ sağlıklı'}'
        '\n(Kare kaybı ağdan değil, bu cihazın görüntüyü çözmesinden olabilir)';

// ---------------------------------------------------------------------------
// Sonsuz yeniden baglanma dongusunu onleme

/// Otomatik kurtarma tukenince gosterilen mesaj. Sebebi (ag, saglayici) bilmedigimiz
/// icin yalnizca olguyu soyler.
const String kUnstableMessage = 'Yayın kısa sürede çok kez koptu';

/// Kayan pencerede (varsayilan 10 dk) en cok [limit] kesinti icin otomatik
/// kurtarma yapilir; daha fazlasinda yayin sureli kopuyor demektir ve kanal
/// durmadan yeniden baslatilmaz (elle "Tekrar dene" kalir).
class RecoveryBudget {
  RecoveryBudget({this.limit = 4, this.window = const Duration(minutes: 10)});

  final int limit;
  final Duration window;
  final List<DateTime> _at = [];

  void _prune(DateTime now) => _at.removeWhere((t) => now.difference(t) > window);

  int used(DateTime now) {
    _prune(now);
    return _at.length;
  }

  bool canRecover(DateTime now) => used(now) < limit;

  void record(DateTime now) {
    _prune(now);
    _at.add(now);
  }

  void clear() => _at.clear();
}

// ---------------------------------------------------------------------------
// Cihazda ogrenilen cozucu kademesi

/// Ogrenilen yedek kademe bu sureden sonra unutulur (daha iyi cozucu yeniden denenir).
const Duration kHwLearnTtl = Duration(days: 14);

/// "ayar|kademe|zaman(ms)" biciminde kaydedilir. Secret icermez.
String encodeHwLearn(String hwdecName, int level, DateTime now) =>
    '$hwdecName|$level|${now.millisecondsSinceEpoch}';

/// Kayitli kademeyi doner; ayar degistiyse, suresi dolduysa, bozuksa ya da
/// kademe listeye sigmiyorsa 0 (ogrenilmis yedek yok).
int decodeHwLearn(
  String? raw, {
  required String hwdecName,
  required int ladderLen,
  required DateTime now,
}) {
  if (raw == null) return 0;
  final parts = raw.split('|');
  if (parts.length != 3 || parts[0] != hwdecName) return 0;
  final level = int.tryParse(parts[1]);
  final ms = int.tryParse(parts[2]);
  if (level == null || ms == null) return 0;
  if (level < 1 || level > ladderLen - 1) return 0;
  final age = now.difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (age.isNegative || age > kHwLearnTtl) return 0;
  return level;
}

// ---------------------------------------------------------------------------
// Istatistik satiri

/// Goruntu izleme durumu: [unknown] sinyal okunamiyor (hicbir sey tetiklenmez),
/// [measuring] okunuyor ama goruntunun ilerledigi henuz yeterince gorulmedi,
/// [ok] izleniyor.
enum ProbeState {
  unknown('okunamıyor'),
  measuring('ölçülüyor'),
  ok('izleniyor');

  const ProbeState(this.label);

  final String label;
}

/// Goruntu izleme okunamiyorsa teshis satiri (aksi halde bos metin).
String guardDiagLine(ProbeState probe, String? diag) =>
    probe == ProbeState.unknown && diag != null && diag.isNotEmpty
        ? '\nKoruma ayrıntısı: $diag'
        : '';

String guardLine({
  required ProbeState probe,
  required int recoveries,
  required int waits,
  required bool unstable,
}) {
  final b = StringBuffer('Koruma: açık · görüntü izleme: ${probe.label}')
    ..write(' · tampon bekleme: $waits')
    ..write(' · son 10 dk kurtarma: $recoveries');
  if (unstable) b.write(' · yayın kararsız');
  return b.toString();
}
