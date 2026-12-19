/// Ses ve altyazi izlerinin ekranda gorunen adlari (saf fonksiyonlar, testli).

const Map<String, String> _languageNames = {
  'tur': 'Türkçe',
  'tr': 'Türkçe',
  'eng': 'İngilizce',
  'en': 'İngilizce',
  'rus': 'Rusça',
  'ru': 'Rusça',
  'uzb': 'Özbekçe',
  'uz': 'Özbekçe',
  'deu': 'Almanca',
  'ger': 'Almanca',
  'de': 'Almanca',
  'fra': 'Fransızca',
  'fre': 'Fransızca',
  'fr': 'Fransızca',
  'ara': 'Arapça',
  'ar': 'Arapça',
  'spa': 'İspanyolca',
  'es': 'İspanyolca',
  'ita': 'İtalyanca',
  'it': 'İtalyanca',
  'aze': 'Azerice',
  'az': 'Azerice',
  'kaz': 'Kazakça',
  'kk': 'Kazakça',
  'kur': 'Kürtçe',
  'ku': 'Kürtçe',
  'fas': 'Farsça',
  'per': 'Farsça',
  'fa': 'Farsça',
  'por': 'Portekizce',
  'pt': 'Portekizce',
  'nld': 'Felemenkçe',
  'dut': 'Felemenkçe',
  'nl': 'Felemenkçe',
  'pol': 'Lehçe',
  'pl': 'Lehçe',
  'ukr': 'Ukraynaca',
  'uk': 'Ukraynaca',
  'bul': 'Bulgarca',
  'bg': 'Bulgarca',
  'ron': 'Romence',
  'rum': 'Romence',
  'ro': 'Romence',
  'ell': 'Yunanca',
  'gre': 'Yunanca',
  'el': 'Yunanca',
  'jpn': 'Japonca',
  'ja': 'Japonca',
  'kor': 'Korece',
  'ko': 'Korece',
  'zho': 'Çince',
  'chi': 'Çince',
  'zh': 'Çince',
  'hin': 'Hintçe',
  'hi': 'Hintçe',
};

/// Dil kodundan ad: bilinmiyorsa kodun kendisi, bos/belirsizse null.
String? languageName(String? code) {
  final c = (code ?? '').trim().toLowerCase();
  if (c.isEmpty || c == 'und' || c == 'unk' || c == 'mis' || c == 'zxx') {
    return null;
  }
  return _languageNames[c] ?? c;
}

/// Bir izin etiketi. `kind`: 'Ses' veya 'Altyazı'. `number`: gercek izler
/// arasindaki 1 tabanli sira (dil ve baslik yoksa "Ses 2" gibi gosterilir).
String trackLabel({
  required String id,
  String? title,
  String? language,
  required String kind,
  required int number,
}) {
  if (id == 'auto') return 'Otomatik';
  if (id == 'no') return 'Kapalı';
  final lang = languageName(language);
  final t = (title ?? '').trim();
  final parts = <String>[
    if (lang != null) lang,
    // Baslik dilin tekrari ise (ornek: "Turkish" / "tur") ikisini de yazma.
    if (t.isNotEmpty && t.toLowerCase() != (lang ?? '').toLowerCase()) t,
  ];
  return parts.isEmpty ? '$kind $number' : parts.join(' · ');
}
