import 'dart:convert';

import '../models.dart';
import 'play_options.dart';

export 'play_options.dart'
    show BufferProfile, HwDec, LiveFormat, kNetTimeoutChoices, kStallChoices;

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
    this.reconnectTries = 3,
    this.reconnectDelaySec = 2,
    this.bufferProfile = BufferProfile.standard,
    this.userAgent,
    this.liveFormat = LiveFormat.auto,
    this.epgShiftHours = 0,
    this.hwdec = HwDec.auto,
    this.deinterlace = false,
    this.audioLang,
    this.subLang,
    this.stallSeconds = 12,
    this.netTimeoutSec = 20,
    this.ffReconnect = true,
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

  /// Varsayilan ses ve altyazi dili ([kLangChoices] anahtari, null: otomatik).
  final String? audioLang;
  final String? subLang;

  /// Canli yayinda goruntu bu kadar saniye ilerlemezse yeniden baglan (0: kapali).
  final int stallSeconds;

  /// Ag okuma zaman asimi (saniye). Takili bir baglanti bu surede hata verir.
  final int netTimeoutSec;

  /// ffmpeg'in kendi yeniden baglanmasi (kisa kopmalarda yayini surdurur).
  final bool ffReconnect;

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
    String? audioLang,
    bool clearAudioLang = false,
    String? subLang,
    bool clearSubLang = false,
    int? stallSeconds,
    int? netTimeoutSec,
    bool? ffReconnect,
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
        audioLang: clearAudioLang ? null : (audioLang ?? this.audioLang),
        subLang: clearSubLang ? null : (subLang ?? this.subLang),
        stallSeconds: stallSeconds ?? this.stallSeconds,
        netTimeoutSec: netTimeoutSec ?? this.netTimeoutSec,
        ffReconnect: ffReconnect ?? this.ffReconnect,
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
        'audioLang': audioLang,
        'subLang': subLang,
        'stallSeconds': stallSeconds,
        'netTimeoutSec': netTimeoutSec,
        'ffReconnect': ffReconnect,
      };

  String encode() => jsonEncode(toJson());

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
        hwdec: HwDec.values.where((t) => t.name == hw).firstOrNull ??
            (legacySw == true ? HwDec.software : d.hwdec),
        deinterlace: di is bool ? di : d.deinterlace,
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
      );
    } catch (_) {
      return d;
    }
  }
}
