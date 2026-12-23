/// Oynatici ayarlarinin saf (arayuzsuz) yardimcilari: tampon profilleri, dil
/// secenekleri, User-Agent dogrulama, oynatma hizi, yeniden baglanma, canli
/// yayin adresi secimi, EPG kaydirma ve istatistik metni.
library;

import '../models.dart';

/// Canli yayin adresi bicimi. [auto]: once .ts, olmazsa .m3u8 (eski davranis).
enum LiveFormat {
  auto('Otomatik', '.ts dener, olmazsa .m3u8'),
  ts('TS', 'Yalnızca .ts'),
  hls('HLS', 'Yalnızca .m3u8');

  const LiveFormat(this.label, this.hint);

  final String label;
  final String hint;
}

/// Video cozucu. [auto] cihazin donanim cozucusu; [copy] donanim cozucu ama
/// goruntu islemciye kopyalanir (bazi cihazlarda donma ve bozulmayi giderir);
/// [software] yalnizca islemci. [nvdecCopy] yalnizca Windows'ta sunulur.
///
/// v0.3.14: "D3D11VA" ve "NVIDIA NVDEC" secenekleri kaldirildi. Windows testinde
/// (Faz W1/W1c) ikisi de bu uygulamanin goruntu yolunda (libmpv + ANGLE) sessizce
/// yazilima dusuyordu; yani "donanim" gorunup islemciyi yoruyorlardi.
enum HwDec {
  auto('Otomatik', 'Cihazın donanım çözücüsü', 'auto-safe'),
  copy('Uyumlu', 'Donanım çözücü, görüntü kopyalanarak (donma ve bozulmada dene)', 'auto-copy'),
  software('Yazılım', 'Yalnızca işlemci (güçlü cihaz gerekir)', 'no'),
  nvdecCopy('NVDEC Copy', 'NVIDIA, görüntü kopyalanarak (NVDEC sorun çıkarırsa)', 'nvdec-copy',
      windowsOnly: true);

  const HwDec(this.label, this.hint, this.mpvValue, {this.windowsOnly = false});

  final String label;
  final String hint;

  /// mpv `hwdec` degeri.
  final String mpvValue;

  /// Yalnizca Windows'ta gecerli (Android'de [auto] kullanilir).
  final bool windowsOnly;

  /// Bu platformda mpv'ye verilecek deger.
  String valueFor({required bool windows}) =>
      windowsOnly && !windows ? HwDec.auto.mpvValue : mpvValue;

  /// Bu platformda sunulan secenekler.
  static List<HwDec> choices({required bool windows}) =>
      [for (final h in values) if (windows || !h.windowsOnly) h];

  /// Kaldirilan eski secenekler ([name] -> yerine gecen). Kayitli ayarda bunlar
  /// varsa donanim cozucu korunsun diye "Uyumlu"ya tasinir.
  static const Map<String, HwDec> removed = {'d3d11': HwDec.copy, 'nvdec': HwDec.copy};

  /// Kayitli ada karsilik gelen secenek; bilinmiyorsa null. Kaldirilmis eski
  /// adlar [removed] ile yerine gecenine cevrilir.
  static HwDec? fromName(Object? name) {
    if (name is! String) return null;
    for (final h in values) {
      if (h.name == name) return h;
    }
    return removed[name];
  }
}

/// Takilma bekcisi secenekleri (saniye; 0 kapali).
const List<int> kStallChoices = [0, 8, 12, 20, 30];

/// Ag zaman asimi secenekleri (saniye). mpv'nin varsayilani 60'tir.
const List<int> kNetTimeoutChoices = [5, 10, 20, 30, 60];

/// mpv'nin kendi ag zaman asimi varsayilani (saniye).
const int kMpvNetTimeout = 60;

/// ffmpeg'in kendi yeniden baglanma ayari (HTTP akislari icin).
const String kFfReconnectOpts =
    'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5';

/// Yayin acilirken ilk goruntu icin taninan ek bekleme (saniye).
const int kStallOpenGrace = 15;

/// Konum bu sureden uzun ilerlemediyse yayin takilmis sayilir. Yayin henuz
/// hic ilerlemediyse (aciliyor) ek bekleme taninir. [seconds] 0 ise hicbir
/// zaman takilmis sayilmaz.
bool isStalled({
  required Duration idle,
  required int seconds,
  required bool advancedOnce,
}) {
  if (seconds <= 0) return false;
  final limit = seconds + (advancedOnce ? 0 : kStallOpenGrace);
  return idle >= Duration(seconds: limit);
}

/// Otomatik biciminde, yeniden baglanmada sirayla TS ve HLS denenir:
/// 1. deneme ilk adres, 2. alternatif adres, 3. ilk adres... [attempt] 1'den baslar.
bool useAltOnReconnect({
  required LiveFormat format,
  required bool hasAlt,
  required int attempt,
}) =>
    format == LiveFormat.auto && hasAlt && attempt.isEven;

/// Oynatici uzerindeki istatistik kutusunun son satiri.
String reliabilityLine(int stalls, int reconnects) =>
    'Takılma: $stalls · Yeniden bağlanma: $reconnects';

/// Oynatilacak adresi secer. [alt] true ise (otomatik yedek deneme) alternatif
/// adres kullanilir. Yalnizca canli yayinda ve alternatif adres varsa
/// [format] etkili olur.
String chooseStreamUrl({
  required String url,
  String? altUrl,
  required bool live,
  required LiveFormat format,
  bool alt = false,
}) {
  if (altUrl == null) return url;
  if (alt) return altUrl;
  if (live && format == LiveFormat.hls) return altUrl;
  return url;
}

/// Yayini durdurmayan mpv hatalari: tek bir bozuk ses/goruntu karesi ya da
/// desteklenmeyen sarma. Bunlarda yayin yeniden acilmaz.
const List<String> _transientErrors = [
  'error decoding audio',
  'error while decoding',
  'converting libavcodec frame',
  'could not copy back hardware decoded frame',
  'cannot seek',
  'invalid seek',
];

bool isTransientPlayerError(String text) {
  final low = text.toLowerCase();
  return _transientErrors.any(low.contains);
}

/// Hata aninda yedek (alternatif) adres denenmeli mi?
bool shouldTryAlt({
  required bool triedAlt,
  required bool hasAlt,
  required LiveFormat format,
}) =>
    !triedAlt && hasAlt && format == LiveFormat.auto;

/// Canli yayin koparsa yeniden baglanilmali mi? [used]: bu yayin icin
/// simdiye kadar yapilan deneme sayisi.
bool shouldReconnect({
  required bool enabled,
  required bool live,
  required int used,
  required int max,
}) =>
    enabled && live && used < max;

/// EPG programlarini [hours] saat kaydirir (negatif: geriye). Degisiklik yoksa
/// ayni nesneyi dondurur; kaynak degismez.
Map<String, List<Programme>> shiftEpg(
  Map<String, List<Programme>> src,
  int hours,
) {
  if (hours == 0 || src.isEmpty) return src;
  final d = Duration(hours: hours);
  return {
    for (final e in src.entries)
      e.key: [
        for (final p in e.value)
          Programme(
            start: p.start.add(d),
            stop: p.stop.add(d),
            title: p.title,
            desc: p.desc,
          ),
      ],
  };
}

/// "+2 sa", "-3 sa", "0 sa".
String formatShift(int hours) => hours > 0 ? '+$hours sa' : '$hours sa';

/// Yayin tamponu profili. [standard] mpv'nin ve media_kit'in kendi
/// varsayilanidir; uygulama acilirken hicbir sey degistirilmez.
enum BufferProfile {
  standard('Standart', 'Seçili oynatma moduna göre (Otomatik modda varsayılan)'),
  medium('Orta (20 sn)', 'Çoğu yayın için dengeli'),
  large('Büyük (60 sn)', 'Kesilen, kararsız yayınlar için'),
  lowLatency('Düşük gecikme', 'Canlı yayına en yakın; kesilme olabilir');

  const BufferProfile(this.label, this.hint);

  final String label;
  final String hint;
}

/// Profilin mpv degerleri (secenek adi -> deger). mpv'de onbellek aciksa
/// (agdan yayinda varsayilan) okuma suresini `cache-secs` belirler;
/// `demuxer-readahead-secs` yalnizca onbellek kapaliyken gecerlidir.
Map<String, String> bufferProps(BufferProfile p) {
  switch (p) {
    case BufferProfile.standard:
      return const {
        'demuxer-readahead-secs': '1',
        'demuxer-max-bytes': '32MiB',
        'demuxer-max-back-bytes': '150MiB',
        'cache-secs': '1000000000',
        'cache-pause': 'yes',
        'cache-pause-wait': '1',
        'cache-pause-initial': 'no',
      };
    case BufferProfile.medium:
      return const {
        'demuxer-readahead-secs': '20',
        'demuxer-max-bytes': '64MiB',
        'demuxer-max-back-bytes': '16MiB',
        'cache-secs': '20',
        'cache-pause': 'yes',
        'cache-pause-wait': '1',
        'cache-pause-initial': 'no',
      };
    case BufferProfile.large:
      return const {
        'demuxer-readahead-secs': '60',
        'demuxer-max-bytes': '150MiB',
        'demuxer-max-back-bytes': '50MiB',
        'cache-secs': '60',
        'cache-pause': 'yes',
        'cache-pause-wait': '1',
        'cache-pause-initial': 'no',
      };
    case BufferProfile.lowLatency:
      return const {
        'demuxer-readahead-secs': '1',
        'demuxer-max-bytes': '8MiB',
        'demuxer-max-back-bytes': '4MiB',
        'cache-secs': '2',
        'cache-pause': 'no',
        'cache-pause-wait': '1',
        'cache-pause-initial': 'no',
      };
  }
}

/// Canli geri sarma tamponu secenekleri (dakika). 0: kapali.
const List<int> kRewindChoices = [0, 2, 5];

/// Bir dakikalik yayin icin ayrilan geri tampon (MiB). Bellekte tutulur; kabaca
/// 5-8 Mb/sn'lik bir yayina denk gelir.
const int kRewindMibPerMin = 60;

String rewindLabel(int minutes) => minutes <= 0 ? 'Kapalı' : '~$minutes dk (bellekte)';

/// Yayin tamponu profili ile canli geri sarma tamponunun birlesik mpv degerleri.
/// Geri sarma aciksa geri tampon [minutes] x [kRewindMibPerMin] MiB olur ve
/// onbellekte atlama (seekable cache) acilir; kapaliysa mpv'nin otomatigi.
Map<String, String> playbackProps(BufferProfile p, int minutes) =>
    withRewind(bufferProps(p), minutes);

/// [base] arabellek degerlerine canli geri sarma tamponunu ekler.
Map<String, String> withRewind(Map<String, String> base, int minutes) {
  final m = Map<String, String>.of(base);
  if (minutes > 0) {
    final back = minutes * kRewindMibPerMin;
    m['demuxer-max-back-bytes'] = '${back}MiB';
    m['demuxer-seekable-cache'] = 'yes';
  } else {
    m['demuxer-seekable-cache'] = 'auto';
  }
  return m;
}

/// Canli yayinda geri/ileri atlama hedefi. [pos]: simdiki konum, [delta]:
/// atlama (negatif geri), [cacheEndSec]: tamponlanmis verinin bitis zamani
/// (mpv `demuxer-cache-time`, saniye; bilinmiyorsa null). Geri atlama 0'dan
/// asagi inmez. Ileri atlama tamponun bitisinin 2 sn gerisinde durur; atlanacak
/// yer yoksa (zaten canliya yakinsin) null doner.
Duration? liveSeekTarget({
  required Duration pos,
  required Duration delta,
  double? cacheEndSec,
}) {
  if (delta.isNegative) {
    final t = pos + delta;
    return t < Duration.zero ? Duration.zero : t;
  }
  if (cacheEndSec == null || cacheEndSec <= 0) return null;
  final limit = Duration(milliseconds: ((cacheEndSec - 2) * 1000).round());
  if (pos >= limit) return null;
  final t = pos + delta;
  return t > limit ? limit : t;
}

/// mpv `deinterlace` degeri. Gecmeli (1080i) yayinda hareketli kenarlarda tarak
/// cizgileri olusur ve tam ekranda oyuncular titrer. Windows'ta mpv gecmeli
/// kareyi kendisi tanir (`auto`); normal yayina dokunmaz. [force] her yayinda
/// zorlar. Android'deki libmpv `auto` degerini tanimaz: orada yalnizca ac/kapa.
String deinterlaceValue({required bool force, required bool windows}) =>
    force ? 'yes' : (windows ? 'auto' : 'no');

/// HDR ton esleme algoritmasi (mpv `tone-mapping`).
enum HdrTone {
  auto('Otomatik', 'auto'),
  hable('Hable', 'hable'),
  mobius('Mobius', 'mobius'),
  bt2446a('BT.2446a', 'bt.2446a');

  const HdrTone(this.label, this.mpvValue);

  final String label;
  final String mpvValue;
}

/// Hedef ekran tepe parlakligi secenekleri (nits). 0: otomatik.
const List<int> kTargetPeakChoices = [0, 100, 200, 400, 600, 800, 1000];

String peakLabel(int nits) => nits <= 0 ? 'Otomatik' : '$nits nits';

/// Goruntu isleme kalitesi. [high]: daha keskin olcekleme (daha cok GPU).
enum RenderQuality {
  standard('Varsayılan'),
  high('Kalite (daha keskin ölçekleme)');

  const RenderQuality(this.label);

  final String label;
}

/// Video ekrana buyutulurken (ornegin tam ekran) Flutter'in ornekleme kalitesi.
/// [high]: bikubik, daha keskin (varsayilan). [light]: bilineer, daha hafif;
/// tam ekranda hareket titrerse ekran karti yorulmus olabilir, denemek icin.
enum UpscaleFilter {
  high('Yüksek (keskin)'),
  light('Normal (hafif)');

  const UpscaleFilter(this.label);

  final String label;
}

/// Sesi AC-3/E-AC-3/DTS olarak sikistirilmis haliyle alicina gondeririz
/// (yalnizca Windows). mpv `audio-spdif` degeri.
const String kPassthroughCodecs = 'ac3,eac3,dts';

/// Yapisal ayarlardan (HDR, kalite, gecis) ve elle yazilan guvenli seceneklerden
/// (`custom`) olusan EK mpv degerleri. Elle yazilan, ayni secenekte onceliklidir.
/// Bu haritada olmayan bir secenek mpv'nin kendi varsayilaninda kalir.
Map<String, String> extraProps({
  required HdrTone hdr,
  required int peak,
  required RenderQuality quality,
  required bool passthrough,
  required bool windows,
  bool sharpVod = false,
  Map<String, String> custom = const {},
}) {
  final m = <String, String>{};
  if (hdr != HdrTone.auto) m['tone-mapping'] = hdr.mpvValue;
  if (peak > 0) m['target-peak'] = '$peak';
  // media_kit, mpv'nin kalite ayarlarini kapatir (scale/dscale=bilinear,
  // correct-downscaling=no, dither=no). Film ve dizide geri acilir. Olcekleme
  // yalnizca goruntu ekran boyutunda cizilirken etkilidir; canli yayin kendi
  // boyutunda cizilir.
  if (sharpVod) {
    m['scale'] = 'spline36';
    m['dscale'] = 'catmull_rom';
    m['correct-downscaling'] = 'yes';
    m['dither'] = 'fruit';
    // HDR (4K film): mpv'nin otomatik secimi burada goruntuyu soluk ve karanlik
    // yapiyor (203 nit beyaz 165/255; mobius ile 212).
    if (hdr == HdrTone.auto) m['tone-mapping'] = HdrTone.mobius.mpvValue;
  }
  if (quality == RenderQuality.high) {
    m['scale'] = 'ewa_lanczossharp';
    m['cscale'] = 'ewa_lanczossharp';
    // Buyuk goruntuyu (ornegin 4K) kucultururken: gpu-hq'nun kullandigi ucuz ve
    // keskin suzgec; ewa_lanczossharp ile kucultmek dizustu ekran kartini yorar.
    m.putIfAbsent('dscale', () => 'mitchell');
    m['correct-downscaling'] = 'yes';
  }
  if (passthrough && windows) m['audio-spdif'] = kPassthroughCodecs;
  m.addAll(custom);
  return m;
}

/// Varsayilan ses/altyazi dili secenekleri: ayar anahtari -> gosterilen ad.
const Map<String, String> kLangChoices = {
  'tur': 'Türkçe',
  'uzb': 'Özbekçe',
  'rus': 'Rusça',
  'eng': 'İngilizce',
  'deu': 'Almanca',
  'aze': 'Azerice',
  'ara': 'Arapça',
};

/// mpv'nin `alang` / `slang` seceneginde kullanilan dil kodlari (iki ve uc harf).
const Map<String, String> _langCodes = {
  'tur': 'tur,tr',
  'uzb': 'uzb,uz',
  'rus': 'rus,ru',
  'eng': 'eng,en',
  'deu': 'deu,ger,de',
  'aze': 'aze,az',
  'ara': 'ara,ar',
};

/// Ayardaki dil anahtarini mpv dil listesine cevirir; bilinmiyorsa bos metin
/// (mpv'de "otomatik" anlamina gelir).
String mpvLangList(String? key) => _langCodes[key] ?? '';

/// Kayitli dil anahtari gecerli mi.
String? validLang(Object? v) => v is String && _langCodes.containsKey(v) ? v : null;

/// Ozel User-Agent'i temizler. Bos ya da gecersizse (kontrol karakteri,
/// 200 karakterden uzun) null doner.
String? cleanUserAgent(String? raw) {
  if (raw == null) return null;
  final t = raw.trim();
  if (t.isEmpty || t.length > 200) return null;
  for (final r in t.runes) {
    if (r < 0x20 || r == 0x7f) return null;
  }
  return t;
}

/// Oynatma hizi secenekleri (film ve dizi).
const List<double> kSpeedChoices = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// 1.0 -> "1x", 0.75 -> "0.75x", 1.5 -> "1.5x".
String formatSpeed(double v) {
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  return '${s}x';
}

/// mpv'den okunan istatistik ozelliklerinin gosterilecek satirlari.
/// [p] anahtarlari mpv ozellik adlaridir; eksik ya da bos olanlar atlanir.
/// [choice] verilirse (yalnizca Windows) cozucu satirina kullanicinin secimi ve
/// mpv'nin ham `hwdec` degeri eklenir; boylece secilen ile gercekte kullanilan
/// yan yana gorunur.
List<String> statsLines(Map<String, String> p, {String? choice}) {
  String? v(String k) {
    final s = p[k];
    if (s == null) return null;
    final t = s.trim();
    return t.isEmpty ? null : t;
  }

  String? bitrate(String k) {
    final n = double.tryParse(v(k) ?? '');
    if (n == null || n <= 0) return null;
    // mpv bit/sn verir.
    return n >= 1e6
        ? '${(n / 1e6).toStringAsFixed(2)} Mb/sn'
        : '${(n / 1e3).round()} kb/sn';
  }

  String? fps(String k) {
    final n = double.tryParse(v(k) ?? '');
    if (n == null || n <= 0) return null;
    return n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2);
  }

  final out = <String>[];
  final codec = v('video-codec');
  final w = v('video-params/w');
  final h = v('video-params/h');
  final size = (w != null && h != null) ? '$w×$h' : null;
  final f = fps('container-fps');
  final vparts = [
    if (codec != null) codec,
    if (size != null) size,
    if (f != null) '$f fps',
  ];
  if (vparts.isNotEmpty) out.add('Görüntü: ${vparts.join(' · ')}');

  final vb = bitrate('video-bitrate');
  if (vb != null) out.add('Görüntü hızı: $vb');

  final hw = v('hwdec-current');
  final hwName = hw == null || hw == 'no' ? 'yazılım' : hw;
  final raw = v(kHwdecRawProp);
  final side = [
    if (choice != null) 'seçim: $choice',
    if (choice != null && raw != null) 'mpv: $raw',
  ];
  out.add('Çözücü: $hwName${side.isEmpty ? '' : ' (${side.join(' · ')})'}');

  final ac = v('audio-codec-name');
  final ab = bitrate('audio-bitrate');
  if (ac != null || ab != null) {
    out.add('Ses: ${[if (ac != null) ac, if (ab != null) ab].join(' · ')}');
  }

  final drops = v('frame-drop-count');
  final ddrops = v('decoder-frame-drop-count');
  if (drops != null || ddrops != null) {
    out.add('Atlanan kare: ${drops ?? '0'} (çözücü ${ddrops ?? '0'})');
  }

  final cache = double.tryParse(v('demuxer-cache-duration') ?? '');
  if (cache != null) out.add('Tamponda: ${cache.toStringAsFixed(1)} sn');

  final speed = double.tryParse(v('cache-speed') ?? '');
  if (speed != null && speed > 0) {
    // mpv bayt/sn verir.
    out.add('Ağ hızı: ${(speed * 8 / 1e6).toStringAsFixed(2)} Mb/sn');
  }

  final limits = [
    if (v('cache-secs') != null) 'önbellek ${_secs(v('cache-secs')!)}',
    if (v('demuxer-readahead-secs') != null) 'önceden ${_secs(v('demuxer-readahead-secs')!)}',
    if (v('demuxer-max-bytes') != null) 'ileri ${mibLabel(v('demuxer-max-bytes')!)}',
    if (v('demuxer-max-back-bytes') != null) 'geri ${mibLabel(v('demuxer-max-back-bytes')!)}',
  ];
  if (limits.isNotEmpty) out.add('Tampon sınırı: ${limits.join(' · ')}');

  return out;
}

/// mpv'nin saniye degerini ("60", "1e+09") kisa gosterir; cok buyukse "sınırsız".
String _secs(String raw) {
  final n = double.tryParse(raw);
  if (n == null) return raw;
  if (n >= 100000) return 'sınırsız';
  return n == n.roundToDouble() ? '${n.round()} sn' : '${n.toStringAsFixed(1)} sn';
}

/// mpv'nin bayt degerini ("314572800") MiB olarak gosterir; sayi degilse
/// oldugu gibi dondurur.
String mibLabel(String raw) {
  final n = int.tryParse(raw);
  if (n == null) return raw;
  final mib = n / (1024 * 1024);
  return mib >= 10 ? '${mib.round()} MiB' : '${mib.toStringAsFixed(1)} MiB';
}

/// mpv'nin ham `hwdec` ozelligi (istenen cozucu). `hwdec-current` ise gercekte
/// kullanilandir. Yalnizca Windows'ta okunur ve gosterilir.
const String kHwdecRawProp = 'hwdec';

/// [statsLines] icin okunacak mpv ozellikleri.
const List<String> kStatsProps = [
  'video-codec',
  'video-params/w',
  'video-params/h',
  'container-fps',
  'video-bitrate',
  'hwdec-current',
  'audio-codec-name',
  'audio-bitrate',
  'frame-drop-count',
  'decoder-frame-drop-count',
  'demuxer-cache-duration',
  'cache-speed',
  'cache-secs',
  'demuxer-readahead-secs',
  'demuxer-max-bytes',
  'demuxer-max-back-bytes',
];
