/// Otomatik takilma korumasi (saf, arayuzsuz): tamponlama ile gercek takilmayi
/// ayirma, "ses suruyor, goruntu donuk" tespiti, sonsuz yeniden baglanma
/// dongusunu onleme ve cihazda ogrenilen cozucu kademesi. Kullaniciya ayar
/// sunulmaz; hepsi varsayilan olarak acik ve otomatiktir.
///
/// Bu dosyadaki esikler bir cihazda OLCULMEDI; testler yalnizca mantigi dogrular.
/// Saglayicidan gelen bozuk yayin uygulama tarafindan duzeltilemez: burada
/// yalnizca uygulamanin KENDI hatasi (cozucu, tampon, yeniden baglanma) ele alinir.
library;

import 'dart:convert';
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
// Goruntu donarken ses suruyor mu? (mpv `demuxer-cache-state`, akis basina)

/// Bir akisin demuxer durumu: [reader] cozucunun okudugu son paketin zamani
/// (`reader-pts`), [end] tamponlanmis son zaman (`cache-end`).
class TrackProgress {
  const TrackProgress({required this.reader, this.end});

  final double reader;
  final double? end;
}

class StreamProgress {
  const StreamProgress({this.video, this.audio});

  final TrackProgress? video;
  final TrackProgress? audio;
}

double? _num(Object? x) => x is num ? x.toDouble() : null;

/// Akis kayitlarindan ([type]: video/audio, [reader]: `reader-pts`, [end]:
/// `cache-end`) ilerleme ozeti kurar. Ilk video ve ilk ses kaydi gecerlidir;
/// ikisi de yoksa null.
StreamProgress? progressFromEntries(
  Iterable<({String type, double? reader, double? end})> entries,
) {
  TrackProgress? v;
  TrackProgress? a;
  for (final e in entries) {
    final r = e.reader;
    if (r == null) continue;
    final t = TrackProgress(reader: r, end: e.end);
    if (e.type == 'video') {
      v ??= t;
    } else if (e.type == 'audio') {
      a ??= t;
    }
  }
  if (v == null && a == null) return null;
  return StreamProgress(video: v, audio: a);
}

/// mpv `demuxer-cache-state` degerini (JSON metni) okur. Okunamazsa ya da
/// beklenen alanlar yoksa null: bu durumda hicbir sey tetiklenmez.
StreamProgress? parseStreamProgress(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  Object? j;
  try {
    j = jsonDecode(raw);
  } catch (_) {
    return null;
  }
  if (j is! Map) return null;
  final list = j['ts-per-stream'];
  if (list is! List) return null;
  return progressFromEntries([
    for (final e in list)
      if (e is Map)
        (
          type: e['type'] is String ? e['type'] as String : '',
          reader: _num(e['reader-pts']),
          end: _num(e['cache-end']),
        ),
  ]);
}

/// Okuma basarisizsa istatistik kutusunda gosterilecek kisa teshis (en cok ~90
/// karakter). Yalnizca anahtar adlari ve sayilar icerir; adres/parola icermez.
/// Basa `!` konmus metin okuma hatasidir (ornegin `!StateError`).
String describeProbe(String? raw) {
  String cut(String t) {
    final one = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return one.length > 90 ? '${one.substring(0, 90)}…' : one;
  }

  if (raw == null) return 'okunamadı';
  if (raw.startsWith('!')) return 'okuma hatası ${cut(raw.substring(1))}';
  if (raw.trim().isEmpty) return 'boş değer';
  Object? j;
  try {
    j = jsonDecode(raw);
  } catch (_) {
    return 'JSON değil: ${cut(raw)}';
  }
  if (j is! Map) return 'JSON ama harita değil: ${cut(raw)}';
  final list = j['ts-per-stream'];
  if (list == null) return 'ts-per-stream yok, anahtarlar: ${cut(j.keys.join(','))}';
  if (list is! List) return 'ts-per-stream liste değil';
  if (list.isEmpty) return 'ts-per-stream boş';
  final first = list.first;
  final keys = first is Map ? cut(first.keys.join(',')) : 'harita değil';
  final p = parseStreamProgress(raw);
  if (p == null) return 'akış kaydı eksik, alanlar: $keys';
  return 'video=${p.video != null ? 'var' : 'yok'}, ses=${p.audio != null ? 'var' : 'yok'}';
}

/// Goruntu donmasi turu:
/// - [decoder]: goruntu paketleri tamponda bekliyor ama cozucu/goruntu ilerlemiyor
///   (uygulama/cihaz tarafi).
/// - [providerVideo]: goruntu paketi hic gelmiyor, ses geliyor (saglayici tarafi;
///   uygulama duzeltemez, en cok bir kez yeniden baglanilir).
/// - [unknown]: tamponun durumu okunamadi.
enum VideoFreeze { decoder, providerVideo, unknown }

/// Goruntu bu sure ilerlemezken ses ilerliyorsa goruntu donmus sayilir.
const Duration kVideoFreezeAfter = Duration(seconds: 8);

/// Goruntunun bu kadar (saniye) ilerledigi gorulmeden donma sayilmaz. Boylece
/// tek karelik kapak resmi olan radyo kanallari yanlis alarm vermez.
const double kVideoSeenSeconds = 3.0;

/// Bundan kucuk okuma konumu degisimi "ilerleme" sayilmaz (saniye).
const double kVideoMoveEps = 0.05;

/// Ard arda iki olcum arasi bundan uzunsa (uygulama uyudu) olcum bastan baslar.
const Duration kProbeGap = Duration(seconds: 20);

/// Tamponda cozucuyu bekleyen en az veri (saniye); altindaysa paket gelmiyordur.
const double kVideoAheadMin = 0.75;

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

  /// Bir olcum ekler; goruntu donmussa turunu doner. Ses de durduysa genel bir
  /// takilmadir, burada degil konum bekcisinde ele alinir (null doner).
  VideoFreeze? add(DateTime now, StreamProgress? p) {
    final v = p?.video;
    final a = p?.audio;
    if (v == null || a == null) {
      reset();
      return null;
    }
    final last = _last;
    if (last == null || now.difference(last) > kProbeGap) {
      _last = now;
      _vReader = v.reader;
      _vMovedAt = now;
      _aAtMove = a.reader;
      _seen = 0;
      return null;
    }
    _last = now;
    final dv = v.reader - _vReader;
    _vReader = v.reader;
    if (dv < 0 || dv > kVideoMoveEps) {
      if (dv > 0) _seen += dv;
      _vMovedAt = now;
      _aAtMove = a.reader;
      return null;
    }
    if (!seen) return null;
    final idle = now.difference(_vMovedAt);
    if (idle < freezeAfter) return null;
    final audioAdv = a.reader - _aAtMove;
    if (audioAdv < idle.inMilliseconds / 1000.0 * 0.5) return null;
    final end = v.end;
    if (end == null) return VideoFreeze.unknown;
    return (end - v.reader) >= kVideoAheadMin
        ? VideoFreeze.decoder
        : VideoFreeze.providerVideo;
  }
}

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
