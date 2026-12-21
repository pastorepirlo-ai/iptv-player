/// Arama ve A-Z siralamasi icin metni sadelestirir: kucuk harf, Turkce harfler
/// ASCII karsiligina iner ("İSTANBUL", "Istanbul" ve "istanbul" ayni olur).
///
/// Dart'in `toLowerCase` islevi Turkce kurallarini bilmez: "İ" harfini "i" ve ayri
/// bir ust nokta isaretine cevirir, bu yuzden duz karsilastirma eslesmezdi.
library;

const Map<int, int> _fold = {
  0x131: 0x69, // ı -> i
  0x15F: 0x73, // ş -> s
  0xE7: 0x63, // ç -> c
  0x11F: 0x67, // ğ -> g
  0xF6: 0x6F, // ö -> o
  0xFC: 0x75, // ü -> u
  0xE2: 0x61, // â -> a
  0xEE: 0x69, // î -> i
  0xFB: 0x75, // û -> u
};

String searchFold(String s) {
  final low = s.toLowerCase();
  final units = low.codeUnits;
  var plain = true;
  for (final u in units) {
    if (u >= 0x80) {
      plain = false;
      break;
    }
  }
  if (plain) return low;
  return String.fromCharCodes([
    for (final u in units)
      // Birlesen isaretler (ornegin "i" uzerindeki ayri nokta) atilir.
      if (u < 0x300 || u > 0x36F) _fold[u] ?? u,
  ]);
}
