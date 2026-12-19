const String kOther = 'Diğer';

class GeoTag {
  const GeoTag(this.country, this.group);

  /// Gorunen ulke adi (ornek: Türkiye) ya da [kOther].
  final String country;

  /// Ulke oneki atilmis kategori adi (ornek: "TR | Haber" -> "Haber").
  final String group;
}

class _C {
  const _C(this.name, this.codes, this.words);

  final String name;
  final List<String> codes;
  final List<String> words;
}

// Sira onemli: "words" aramasinda ilk eslesen kazanir. Belirgin olanlar
// ("Suudi Arabistan", "Latin Amerika") genel olanlardan ("Arap", "ABD") once.
const List<_C> _table = [
  _C('Türkiye', ['TR', 'TUR'], ['TURKEY', 'TURKIYE', 'TURKISH', 'TURK']),
  _C('Almanya', ['DE', 'GER', 'DEU'], ['GERMAN', 'DEUTSCH', 'ALMAN']),
  _C('Avusturya', ['AT', 'AUT'], ['AUSTRIA', 'OSTERREICH']),
  _C('İsviçre', ['CH', 'SUI'], ['SWITZERLAND', 'SWISS', 'SCHWEIZ']),
  _C('Birleşik Krallık', ['UK', 'GB', 'GBR'],
      ['UNITED KINGDOM', 'ENGLAND', 'BRITISH', 'BRITAIN']),
  _C('Latin Amerika', ['LAT', 'LATAM'], ['LATINO', 'LATIN']),
  _C('ABD', ['US', 'USA'], ['UNITED STATES', 'AMERICA']),
  _C('Kanada', ['CA', 'CAN'], ['CANADA', 'CANADIAN']),
  _C('Fransa', ['FR', 'FRA'], ['FRANCE', 'FRENCH', 'FRANCAIS']),
  _C('İspanya', ['ES', 'ESP'], ['SPAIN', 'SPANISH', 'ESPANA']),
  _C('İtalya', ['IT', 'ITA'], ['ITALY', 'ITALIA', 'ITALIAN']),
  _C('Portekiz', ['PT', 'POR'], ['PORTUGAL', 'PORTUGUESE']),
  _C('Hollanda', ['NL', 'NED'], ['NETHERLAND', 'DUTCH', 'HOLLAND']),
  _C('Belçika', ['BE', 'BEL'], ['BELGIUM', 'BELGIE']),
  _C('İsveç', ['SE', 'SWE'], ['SWEDEN', 'SWEDISH']),
  _C('Norveç', ['NO', 'NOR'], ['NORWAY', 'NORWEGIAN']),
  _C('Danimarka', ['DK', 'DEN'], ['DENMARK', 'DANISH']),
  _C('Finlandiya', ['FI', 'FIN'], ['FINLAND', 'FINNISH']),
  _C('İrlanda', ['IE', 'IRL'], ['IRELAND', 'IRISH']),
  _C('Polonya', ['PL', 'POL'], ['POLAND', 'POLSKA', 'POLISH']),
  _C('Rusya', ['RU', 'RUS'], ['RUSSIA']),
  _C('Ukrayna', ['UA', 'UKR'], ['UKRAINE', 'UKRAIN']),
  _C('Romanya', ['RO', 'ROU'], ['ROMANIA']),
  _C('Bulgaristan', ['BG', 'BGR'], ['BULGARIA']),
  _C('Yunanistan', ['GR', 'GRE', 'GRC'], ['GREECE', 'GREEK']),
  _C('Sırbistan', ['RS', 'SRB'], ['SERBIA']),
  _C('Hırvatistan', ['HR', 'CRO', 'HRV'], ['CROATIA']),
  _C('Bosna Hersek', ['BA', 'BIH'], ['BOSNIA']),
  _C('Arnavutluk', ['AL', 'ALB'], ['ALBANIA']),
  _C('Kuzey Makedonya', ['MK', 'MKD'], ['MACEDONIA']),
  _C('Kosova', ['XK', 'KOS'], ['KOSOVO']),
  _C('Balkanlar', ['EXYU'], ['EX-YU', 'EXYU', 'BALKAN']),
  _C('Macaristan', ['HU', 'HUN'], ['HUNGARY']),
  _C('Çekya', ['CZ', 'CZE'], ['CZECH']),
  _C('Slovakya', ['SK', 'SVK'], ['SLOVAKIA']),
  _C('Slovenya', ['SI', 'SVN'], ['SLOVENIA']),
  _C('Azerbaycan', ['AZ', 'AZE'], ['AZERBAIJAN', 'AZERI']),
  _C('Kazakistan', ['KZ', 'KAZ'], ['KAZAKH']),
  _C('Özbekistan', ['UZ', 'UZB'], ['UZBEK']),
  _C('Gürcistan', [], ['GEORGIA', 'GURCISTAN']),
  _C('Ermenistan', [], ['ARMENIA']),
  _C('İsrail', ['IL', 'ISR'], ['ISRAEL', 'HEBREW']),
  _C('İran', ['IR', 'IRN'], ['IRAN', 'PERSIAN', 'FARSI']),
  _C('Afganistan', ['AF', 'AFG'], ['AFGHAN']),
  _C('Pakistan', ['PK', 'PAK'], ['PAKISTAN']),
  _C('Hindistan', ['IN', 'IND'], ['INDIA', 'HINDI']),
  _C('Bangladeş', ['BD', 'BGD'], ['BANGLADESH']),
  _C('Çin', ['CN', 'CHN'], ['CHINA', 'CHINESE']),
  _C('Japonya', ['JP', 'JPN'], ['JAPAN']),
  _C('Güney Kore', ['KR', 'KOR'], ['KOREA']),
  _C('Tayland', ['TH', 'THA'], ['THAILAND']),
  _C('Vietnam', ['VN', 'VNM'], ['VIETNAM']),
  _C('Endonezya', ['ID', 'IDN'], ['INDONESIA']),
  _C('Malezya', ['MY', 'MYS'], ['MALAYSIA']),
  _C('Filipinler', ['PH', 'PHL'], ['PHILIPP']),
  _C('Brezilya', ['BR', 'BRA'], ['BRAZIL', 'BRASIL']),
  _C('Meksika', ['MX', 'MEX'], ['MEXICO']),
  _C('Arjantin', ['ARG'], ['ARGENTINA']),
  _C('Kolombiya', ['CO', 'COL'], ['COLOMBIA']),
  _C('Şili', ['CL', 'CHL'], ['CHILE']),
  _C('Peru', ['PE', 'PER'], ['PERU']),
  _C('Avustralya', ['AU', 'AUS'], ['AUSTRALIA']),
  _C('Yeni Zelanda', ['NZ', 'NZL'], ['NEW ZEALAND']),
  _C('Suudi Arabistan', ['SA', 'KSA'], ['SAUDI']),
  _C('BAE', ['AE', 'UAE'], ['EMIRATES']),
  _C('Mısır', ['EG', 'EGY'], ['EGYPT']),
  _C('Irak', ['IQ', 'IRQ'], ['IRAQ']),
  _C('Suriye', ['SY', 'SYR'], ['SYRIA']),
  _C('Lübnan', ['LB', 'LBN'], ['LEBANON']),
  _C('Fas', ['MA', 'MAR'], ['MOROCC']),
  _C('Cezayir', ['DZ', 'DZA'], ['ALGERIA']),
  _C('Tunus', ['TN', 'TUN'], ['TUNISIA']),
  _C('Kıbrıs', ['CY', 'CYP'], ['CYPRUS', 'KIBRIS']),
  _C('Arap Dünyası', ['AR', 'ARB', 'ARAB'], ['ARABIC', 'ARABIAN', 'ARAB']),
];

/// Ingilizce cumlelerin basinda da gorunebilen kodlar: yalnizca
/// "IT | Film" gibi guclu bir ayiricidan once ulke sayilir.
const Set<String> _weakCodes = {
  'IN', 'IT', 'NO', 'BE', 'AT', 'ID', 'AL', 'CO', 'PE', 'CA', 'SA', 'AR',
};

final Map<String, String> _byCode = {
  for (final c in _table)
    for (final code in c.codes) code: c.name,
};

final List<MapEntry<String, String>> _words = [
  for (final c in _table)
    for (final w in c.words) MapEntry(w, c.name),
];

final RegExp _prefixRe =
    RegExp(r'^[\s|\[\(\{*\-•:]*([A-Z]{2,5})(?=[\s|\]\)\}:\-_./,]|$)');
final RegExp _leadSep = RegExp(r'^[\s|\]\)\}:\-_./,]+');
final RegExp _flagRe = RegExp('[\u{1F1E6}-\u{1F1FF}]{2}', unicode: true);

const Map<String, String> _trMap = {
  'ü': 'U', 'Ü': 'U', 'ö': 'O', 'Ö': 'O', 'ş': 'S', 'Ş': 'S',
  'ç': 'C', 'Ç': 'C', 'ğ': 'G', 'Ğ': 'G', 'ı': 'I', 'İ': 'I',
};

String _norm(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final mapped = _trMap[ch];
    if (mapped != null) {
      b.write(mapped);
      continue;
    }
    final up = ch.toUpperCase();
    b.write(up.length == ch.length ? up : ch);
  }
  return b.toString();
}

String _flagsToCodes(String s) => s.replaceAllMapped(_flagRe, (m) {
      final r = m[0]!.runes.toList();
      final a = String.fromCharCode(0x41 + r[0] - 0x1F1E6);
      final b = String.fromCharCode(0x41 + r[1] - 0x1F1E6);
      return ' $a$b ';
    });

bool _strong(String code, String rest) {
  if (!_weakCodes.contains(code)) return true;
  final t = rest.trimLeft();
  return t.isEmpty || '|:-[]()/'.contains(t[0]);
}

String? _countryFromPrefix(String text) {
  final norm = _norm(text);
  final m = _prefixRe.firstMatch(norm);
  if (m == null) return null;
  final code = m.group(1)!;
  final name = _byCode[code];
  if (name == null || !_strong(code, norm.substring(m.end))) return null;
  return name;
}

/// Kategori adindan (ve gerekirse kanal adindan) ulkeyi bulur.
/// Ornekler: "TR | Haber", "|DE| Filme", "[UK] Sports", "Turkish Series".
class GeoClassifier {
  final Map<String, GeoTag> _cache = {};

  GeoTag classify(String rawGroup, String itemName) {
    final tag = _cache[rawGroup] ??= _classifyGroup(rawGroup);
    if (tag.country == kOther) {
      final c = _countryFromPrefix(itemName);
      if (c != null) return GeoTag(c, tag.group);
    }
    return tag;
  }

  GeoTag _classifyGroup(String raw) {
    final g = _flagsToCodes(raw).trim();
    if (g.isEmpty) return const GeoTag(kOther, 'Genel');

    final norm = _norm(g);
    final src = norm.length == g.length ? g : norm;

    final m = _prefixRe.firstMatch(norm);
    if (m != null) {
      final code = m.group(1)!;
      final name = _byCode[code];
      if (name != null && _strong(code, norm.substring(m.end))) {
        final rest = src.substring(m.end).replaceFirst(_leadSep, '').trim();
        return GeoTag(name, rest.isEmpty ? 'Genel' : rest);
      }
    }
    for (final w in _words) {
      if (norm.contains(w.key)) return GeoTag(w.value, g);
    }
    return GeoTag(kOther, g);
  }
}
