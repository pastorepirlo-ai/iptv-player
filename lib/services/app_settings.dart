import 'dart:convert';

import '../models.dart';
import 'mpv_args.dart';
import 'play_options.dart';
import 'playback_policy.dart';
import 'refresh_policy.dart';

export 'playback_policy.dart' show PlayMode;
export 'play_options.dart'
    show
        BufferProfile,
        HdrTone,
        HwDec,
        LiveFormat,
        RenderQuality,
        UpscaleFilter,
        kNetTimeoutChoices,
        kRewindChoices,
        kStallChoices,
        kTargetPeakChoices;

/// Ileri/geri atlama suresi secenekleri (saniye).
const List<int> kSkipChoices = [5, 10, 15, 30, 60];

/// Yeniden baglanma deneme sayisi ve bekleme suresi sinirlari.
const int kMinReconnectTries = 1;
const int kMaxReconnectTries = 10;
const int kMinReconnectDelay = 1;
const int kMaxReconnectDelay = 10;

/// EPG saat kaydirma sinirlari (saat).
const int kMinEpgShift = -12;
const int kMaxEpgShift = 12;

/// Kullanici ayarlari. Gizli bilgi icermez; tek bir JSON olarak saklanir.
/// Bozuk ya da bilinmeyen degerler varsayilana doner (uygulama acilisi bozulmaz).
class AppSettings {
  const AppSettings({
    this.autoPlayNext = true,
    this.skipSeconds = 10,
    this.startSection = ContentType.live,
    this.defaultSourceId,
    this.autoReconnect = true,
    this.reconnectTries = kDefaultReconnectTries,
    this.reconnectDelaySec = 2,
    this.bufferProfile = BufferProfile.standard,
    this.userAgent,
    this.liveFormat = LiveFormat.auto,
    this.epgShiftHours = 0,
    this.hwdec = HwDec.auto,
    this.deinterlace = false,
    this.sharpLive = true,
    this.sharpVod = true,
    this.audioLang,
    this.subLang,
    this.stallSeconds = kDefaultStallSeconds,
    this.netTimeoutSec = kDefaultNetTimeoutSec,
    this.ffReconnect = true,
    this.epgRefreshHours = kDefaultEpgRefreshHours,
    this.listRefreshHours = kDefaultListRefreshHours,
    this.liveRewindMin = 0,
    this.hdrTone = HdrTone.auto,
    this.targetPeak = 0,
    this.renderQuality = RenderQuality.standard,
    this.upscale = UpscaleFilter.high,
    this.passthrough = false,
    this.audioDevice,
    this.mpvArgs = '',
    this.playMode = PlayMode.auto,
  });

  /// Dizide bolum bitince siradaki bolume gec.
  final bool autoPlayNext;

  /// Film/dizi oynatirken ileri-geri atlama suresi.
  final int skipSeconds;

  /// Uygulama acilirken ve liste degisirken acilan bolum.
  final ContentType startSection;

  /// Uygulama acilirken otomatik acilacak liste (yildizli liste).
  final String? defaultSourceId;

  /// Canli yayin koparsa kendiliginden yeniden baglan.
  final bool autoReconnect;

  /// Yeniden baglanma deneme sayisi ve denemeler arasi bekleme (saniye).
  final int reconnectTries;
  final int reconnectDelaySec;

  /// Yayin tamponu profili.
  final BufferProfile bufferProfile;

  /// Ozel User-Agent (null: uygulamanin varsayilani).
  final String? userAgent;

  /// Xtream canli yayin adresi bicimi.
  final LiveFormat liveFormat;

  /// EPG saat kaydirma (saat, -12..12).
  final int epgShiftHours;

  /// Video cozucu (donanim, uyumlu ya da yazilim).
  final HwDec hwdec;

  /// Goruntu serit (deinterlace) filtresi.
  final bool deinterlace;

  /// Windows: canli yayini da mpv ekran boyutunda, keskin suzgecle cizer. Eski
  /// deneysel `renderFit` anahtarinin yerini alir; onun kayitli degeri okunmaz.
  final bool sharpLive;

  /// Film ve dizide goruntuyu mpv ekran boyutunda, keskin suzgecle cizer
  /// (Windows ve Android). Canli yayin icin bkz. [sharpLive].
  final bool sharpVod;

  /// Varsayilan ses ve altyazi dili ([kLangChoices] anahtari, null: otomatik).
  final String? audioLang;
  final String? subLang;

  /// Canli yayinda goruntu bu kadar saniye ilerlemezse yeniden baglan (0: kapali).
  final int stallSeconds;

  /// Ag okuma zaman asimi (saniye). Takili bir baglanti bu surede hata verir.
  final int netTimeoutSec;

  /// ffmpeg'in kendi yeniden baglanmasi (kisa kopmalarda yayini surdurur).
  final bool ffReconnect;

  /// Otomatik guncelleme araliklari (saat; 0: kapali). Uygulama acikken EPG ve
  /// kanal listesi bu araliklarla kendiliginden yenilenir.
  final int epgRefreshHours;
  final int listRefreshHours;

  /// Canli geri sarma tamponu (dakika, bellekte; 0: kapali).
  final int liveRewindMin;

  /// HDR ton esleme, hedef tepe parlaklik (nits, 0: otomatik) ve isleme kalitesi.
  final HdrTone hdrTone;
  final int targetPeak;
  final RenderQuality renderQuality;

  /// Video ekrana buyutulurken Flutter'in ornekleme kalitesi (varsayilan: yuksek).
  final UpscaleFilter upscale;

  /// AC-3/E-AC-3/DTS sesi sikistirilmis haliyle alicina gonder (yalnizca Windows).
  final bool passthrough;

  /// Secili ses cikis aygiti (mpv aygit adi; null: sistem varsayilani). Cihaza
  /// ozeldir, yedege girmez.
  final String? audioDevice;

  /// Elle yazilan mpv secenekleri (guvenli liste, [parseMpvArgs]). Yedege girmez.
  final String mpvArgs;

  /// Oynatma modu (Otomatik / Kararli / Performans). Takilma bekcisi, ag zaman
  /// asimi, deneme sayisi ve arabellek ayarlarini kullanici elle degistirmediyse
  /// mod belirler ([effectivePlayback]).
  final PlayMode playMode;

  AppSettings copyWith({
    bool? autoPlayNext,
    int? skipSeconds,
    ContentType? startSection,
    String? defaultSourceId,
    bool clearDefaultSource = false,
    bool? autoReconnect,
    int? reconnectTries,
    int? reconnectDelaySec,
    BufferProfile? bufferProfile,
    String? userAgent,
    bool clearUserAgent = false,
    LiveFormat? liveFormat,
    int? epgShiftHours,
    HwDec? hwdec,
    bool? deinterlace,
    bool? sharpLive,
    bool? sharpVod,
    String? audioLang,
    bool clearAudioLang = false,
    String? subLang,
    bool clearSubLang = false,
    int? stallSeconds,
    int? netTimeoutSec,
    bool? ffReconnect,
    int? epgRefreshHours,
    int? listRefreshHours,
    int? liveRewindMin,
    HdrTone? hdrTone,
    int? targetPeak,
    RenderQuality? renderQuality,
    UpscaleFilter? upscale,
    bool? passthrough,
    String? audioDevice,
    bool clearAudioDevice = false,
    String? mpvArgs,
    PlayMode? playMode,
  }) =>
      AppSettings(
        autoPlayNext: autoPlayNext ?? this.autoPlayNext,
        skipSeconds: skipSeconds ?? this.skipSeconds,
        startSection: startSection ?? this.startSection,
        defaultSourceId:
            clearDefaultSource ? null : (defaultSourceId ?? this.defaultSourceId),
        autoReconnect: autoReconnect ?? this.autoReconnect,
        reconnectTries: reconnectTries ?? this.reconnectTries,
        reconnectDelaySec: reconnectDelaySec ?? this.reconnectDelaySec,
        bufferProfile: bufferProfile ?? this.bufferProfile,
        userAgent: clearUserAgent ? null : (userAgent ?? this.userAgent),
        liveFormat: liveFormat ?? this.liveFormat,
        epgShiftHours: epgShiftHours ?? this.epgShiftHours,
        hwdec: hwdec ?? this.hwdec,
        deinterlace: deinterlace ?? this.deinterlace,
        sharpLive: sharpLive ?? this.sharpLive,
        sharpVod: sharpVod ?? this.sharpVod,
        audioLang: clearAudioLang ? null : (audioLang ?? this.audioLang),
        subLang: clearSubLang ? null : (subLang ?? this.subLang),
        stallSeconds: stallSeconds ?? this.stallSeconds,
        netTimeoutSec: netTimeoutSec ?? this.netTimeoutSec,
        ffReconnect: ffReconnect ?? this.ffReconnect,
        epgRefreshHours: epgRefreshHours ?? this.epgRefreshHours,
        listRefreshHours: listRefreshHours ?? this.listRefreshHours,
        liveRewindMin: liveRewindMin ?? this.liveRewindMin,
        hdrTone: hdrTone ?? this.hdrTone,
        targetPeak: targetPeak ?? this.targetPeak,
        renderQuality: renderQuality ?? this.renderQuality,
        upscale: upscale ?? this.upscale,
        passthrough: passthrough ?? this.passthrough,
        audioDevice: clearAudioDevice ? null : (audioDevice ?? this.audioDevice),
        mpvArgs: mpvArgs ?? this.mpvArgs,
        playMode: playMode ?? this.playMode,
      );

  /// Yalnizca OYNATICI ayarlarini varsayilana dondurur; kutuphane ayarlari
  /// (dil, EPG kaydirma, acilis bolumu, otomatik guncelleme) korunur.
  AppSettings resetPlayer() => AppSettings(
        autoPlayNext: autoPlayNext,
        skipSeconds: skipSeconds,
        startSection: startSection,
        defaultSourceId: defaultSourceId,
        epgShiftHours: epgShiftHours,
        audioLang: audioLang,
        subLang: subLang,
        epgRefreshHours: epgRefreshHours,
        listRefreshHours: listRefreshHours,
      );

  Map<String, dynamic> toJson() => {
        'autoPlayNext': autoPlayNext,
        'skipSeconds': skipSeconds,
        'startSection': startSection.name,
        'defaultSourceId': defaultSourceId,
        'autoReconnect': autoReconnect,
        'reconnectTries': reconnectTries,
        'reconnectDelaySec': reconnectDelaySec,
        'bufferProfile': bufferProfile.name,
        'userAgent': userAgent,
        'liveFormat': liveFormat.name,
        'epgShiftHours': epgShiftHours,
        'hwdec': hwdec.name,
        'deinterlace': deinterlace,
        'sharpLive': sharpLive,
        'sharpVod': sharpVod,
        'audioLang': audioLang,
        'subLang': subLang,
        'stallSeconds': stallSeconds,
        'netTimeoutSec': netTimeoutSec,
        'ffReconnect': ffReconnect,
        'epgRefreshHours': epgRefreshHours,
        'listRefreshHours': listRefreshHours,
        'liveRewindMin': liveRewindMin,
        'hdrTone': hdrTone.name,
        'targetPeak': targetPeak,
        'renderQuality': renderQuality.name,
        'upscale': upscale.name,
        'passthrough': passthrough,
        'audioDevice': audioDevice,
        'mpvArgs': mpvArgs,
        'playMode': playMode.name,
      };

  String encode() => jsonEncode(toJson());

  /// Ses aygiti adi: bos degil, en cok 200 karakter, kontrol karakteri yok.
  static String? _cleanDevice(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    if (t.isEmpty || t.length > 200) return null;
    for (final r in t.runes) {
      if (r < 0x20 || r == 0x7f) return null;
    }
    return t;
  }

  static int _clampInt(Object? v, int lo, int hi, int fallback) =>
      v is int && v >= lo && v <= hi ? v : fallback;

  /// Saklanan metinden ayarlari okur; bos, bozuk ya da gecersiz degerde
  /// ilgili alan varsayilan olur.
  factory AppSettings.parse(String? raw) {
    const d = AppSettings();
    if (raw == null || raw.isEmpty) return d;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return d;
      final auto = j['autoPlayNext'];
      final skip = j['skipSeconds'];
      final sec = j['startSection'];
      final def = j['defaultSourceId'];
      final rec = j['autoReconnect'];
      final buf = j['bufferProfile'];
      final fmt = j['liveFormat'];
      final hw = j['hwdec'];
      // v0.3.0'dan kalan eski ayar: yazilim cozucu acik/kapali.
      final legacySw = j['softwareDecode'];
      final ff = j['ffReconnect'];
      final di = j['deinterlace'];
      return AppSettings(
        autoPlayNext: auto is bool ? auto : d.autoPlayNext,
        skipSeconds: skip is int && kSkipChoices.contains(skip) ? skip : d.skipSeconds,
        startSection: ContentType.values.where((t) => t.name == sec).firstOrNull ??
            d.startSection,
        defaultSourceId: def is String && def.isNotEmpty ? def : null,
        autoReconnect: rec is bool ? rec : d.autoReconnect,
        reconnectTries: _clampInt(j['reconnectTries'], kMinReconnectTries,
            kMaxReconnectTries, d.reconnectTries),
        reconnectDelaySec: _clampInt(j['reconnectDelaySec'], kMinReconnectDelay,
            kMaxReconnectDelay, d.reconnectDelaySec),
        bufferProfile: BufferProfile.values.where((t) => t.name == buf).firstOrNull ??
            d.bufferProfile,
        userAgent: cleanUserAgent(j['userAgent'] is String ? j['userAgent'] as String : null),
        liveFormat:
            LiveFormat.values.where((t) => t.name == fmt).firstOrNull ?? d.liveFormat,
        epgShiftHours:
            _clampInt(j['epgShiftHours'], kMinEpgShift, kMaxEpgShift, d.epgShiftHours),
        hwdec: HwDec.fromName(hw) ?? (legacySw == true ? HwDec.software : d.hwdec),
        deinterlace: di is bool ? di : d.deinterlace,
        sharpLive: j['sharpLive'] is bool ? j['sharpLive'] as bool : d.sharpLive,
        sharpVod: j['sharpVod'] is bool ? j['sharpVod'] as bool : d.sharpVod,
        audioLang: validLang(j['audioLang']),
        subLang: validLang(j['subLang']),
        stallSeconds: j['stallSeconds'] is int && kStallChoices.contains(j['stallSeconds'])
            ? j['stallSeconds'] as int
            : d.stallSeconds,
        netTimeoutSec:
            j['netTimeoutSec'] is int && kNetTimeoutChoices.contains(j['netTimeoutSec'])
                ? j['netTimeoutSec'] as int
                : d.netTimeoutSec,
        ffReconnect: ff is bool ? ff : d.ffReconnect,
        epgRefreshHours: validRefreshHours(j['epgRefreshHours'], d.epgRefreshHours),
        listRefreshHours: validRefreshHours(j['listRefreshHours'], d.listRefreshHours),
        liveRewindMin:
            j['liveRewindMin'] is int && kRewindChoices.contains(j['liveRewindMin'])
                ? j['liveRewindMin'] as int
                : d.liveRewindMin,
        hdrTone: HdrTone.values.where((t) => t.name == j['hdrTone']).firstOrNull ??
            d.hdrTone,
        targetPeak:
            j['targetPeak'] is int && kTargetPeakChoices.contains(j['targetPeak'])
                ? j['targetPeak'] as int
                : d.targetPeak,
        renderQuality:
            RenderQuality.values.where((t) => t.name == j['renderQuality']).firstOrNull ??
                d.renderQuality,
        upscale: UpscaleFilter.values.where((t) => t.name == j['upscale']).firstOrNull ??
            d.upscale,
        passthrough: j['passthrough'] is bool ? j['passthrough'] as bool : d.passthrough,
        audioDevice: _cleanDevice(j['audioDevice']),
        mpvArgs: j['mpvArgs'] is String && (j['mpvArgs'] as String).length <= kMpvArgMaxChars
            ? j['mpvArgs'] as String
            : d.mpvArgs,
        playMode: PlayMode.values.where((t) => t.name == j['playMode']).firstOrNull ??
            d.playMode,
      );
    } catch (_) {
      return d;
    }
  }
}
