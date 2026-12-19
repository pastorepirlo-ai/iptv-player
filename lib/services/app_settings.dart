import 'dart:convert';

import '../models.dart';

/// Ileri/geri atlama suresi secenekleri (saniye).
const List<int> kSkipChoices = [5, 10, 15, 30, 60];

/// Kullanici ayarlari. Gizli bilgi icermez; tek bir JSON olarak saklanir.
/// Bozuk ya da bilinmeyen degerler varsayilana doner (uygulama acilisi bozulmaz).
class AppSettings {
  const AppSettings({
    this.autoPlayNext = true,
    this.skipSeconds = 10,
    this.startSection = ContentType.live,
    this.defaultSourceId,
  });

  /// Dizide bolum bitince siradaki bolume gec.
  final bool autoPlayNext;

  /// Film/dizi oynatirken ileri-geri atlama suresi.
  final int skipSeconds;

  /// Uygulama acilirken ve liste degisirken acilan bolum.
  final ContentType startSection;

  /// Uygulama acilirken otomatik acilacak liste (yildizli liste).
  final String? defaultSourceId;

  AppSettings copyWith({
    bool? autoPlayNext,
    int? skipSeconds,
    ContentType? startSection,
    String? defaultSourceId,
    bool clearDefaultSource = false,
  }) =>
      AppSettings(
        autoPlayNext: autoPlayNext ?? this.autoPlayNext,
        skipSeconds: skipSeconds ?? this.skipSeconds,
        startSection: startSection ?? this.startSection,
        defaultSourceId:
            clearDefaultSource ? null : (defaultSourceId ?? this.defaultSourceId),
      );

  Map<String, dynamic> toJson() => {
        'autoPlayNext': autoPlayNext,
        'skipSeconds': skipSeconds,
        'startSection': startSection.name,
        'defaultSourceId': defaultSourceId,
      };

  String encode() => jsonEncode(toJson());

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
      return AppSettings(
        autoPlayNext: auto is bool ? auto : d.autoPlayNext,
        skipSeconds: skip is int && kSkipChoices.contains(skip) ? skip : d.skipSeconds,
        startSection: ContentType.values.where((t) => t.name == sec).firstOrNull ??
            d.startSection,
        defaultSourceId: def is String && def.isNotEmpty ? def : null,
      );
    } catch (_) {
      return d;
    }
  }
}
