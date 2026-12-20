import 'dart:convert';

import 'app_settings.dart';
import 'secrets.dart';

/// Yedek bicimi surumu.
const int kBackupFormat = 1;

/// Yedek metninin en buyuk boyutu (bayt). Bundan buyuk metin reddedilir.
const int kMaxBackupChars = 6 * 1024 * 1024;

/// Kaynak basina saklanan listelerin on ekleri: favori, kaldigi yer, gizli
/// kategori, izlendi isareti. (Son izlenenler yedege girmez.)
const List<String> kPerSourceKeys = ['fav', 'prog', 'hid', 'wat'];

/// Bir listenin (kaynagin) yedegi. [name] kaynagin goruntu adidir; baska
/// cihazda eslestirme bununla yapilir (kimlikler cihaza ozeldir).
/// [lists] degerleri depoda zaten maskeli (yer tutuculu) halde bulunur.
class SourceBackup {
  const SourceBackup(this.name, this.lists);

  final String name;
  final Map<String, List<String>> lists;
}

/// Yedegin okunmus hali.
class BackupData {
  const BackupData({
    required this.settings,
    required this.picture,
    required this.scale,
    required this.volume,
    required this.sources,
  });

  final AppSettings settings;
  final Map<String, int> picture;
  final String? scale;
  final double? volume;
  final List<SourceBackup> sources;
}

/// Yedek metni olusturur. Adres, kullanici adi, sifre, EPG adresi ve TMDb
/// anahtari yedege GIRMEZ. Son bir guvenlik kontrolu olarak, [maskers] ile
/// metinde hala gizli bir deger bulunursa null dondurur (yedek verilmez).
String? buildBackup({
  required AppSettings settings,
  required Map<String, int> picture,
  required String scale,
  required double volume,
  required List<SourceBackup> sources,
  required DateTime now,
  Iterable<UrlMasker> maskers = const [],
}) {
  final st = Map<String, dynamic>.of(settings.toJson())
    ..remove('defaultSourceId') // liste kimligi cihaza ozeldir
    ..remove('audioDevice') // ses aygiti cihaza ozeldir
    ..remove('mpvArgs'); // elle yazilan metin yedege girmez
  final out = jsonEncode({
    'app': 'dilmurod-iptv',
    'format': kBackupFormat,
    'exportedAt': now.toUtc().toIso8601String(),
    'settings': st,
    'picture': picture,
    'scale': scale,
    'volume': volume,
    'sources': [
      for (final s in sources)
        {
          'name': s.name,
          for (final k in kPerSourceKeys) k: s.lists[k] ?? const <String>[],
        },
    ],
  });
  for (final m in maskers) {
    if (m.mask(out) != out) return null;
  }
  return out;
}

/// Yedek metnini okur. Bozuk, buyuk ya da baska uygulamaya ait metinde null.
/// Her deger dogrulanir; gecersiz olanlar atilir (uygulamayi bozamaz).
BackupData? parseBackup(String? raw, {Iterable<String> pictureKeys = const []}) {
  if (raw == null) return null;
  final text = raw.trim();
  if (text.isEmpty || text.length > kMaxBackupChars) return null;
  try {
    final j = jsonDecode(text);
    if (j is! Map) return null;
    if (j['app'] != 'dilmurod-iptv' || j['format'] != kBackupFormat) return null;

    final settingsRaw = j['settings'];
    final settings = AppSettings.parse(
      settingsRaw is Map ? jsonEncode(settingsRaw) : null,
    );

    final pic = <String, int>{};
    final pj = j['picture'];
    if (pj is Map) {
      for (final k in pictureKeys) {
        final v = pj[k];
        if (v is int && v >= -100 && v <= 100) pic[k] = v;
      }
    }

    final vol = j['volume'];
    final scale = j['scale'];
    final sources = <SourceBackup>[];
    final sj = j['sources'];
    if (sj is List) {
      for (final e in sj) {
        if (e is! Map) continue;
        final name = e['name'];
        if (name is! String || name.trim().isEmpty || name.length > 200) continue;
        final lists = <String, List<String>>{};
        for (final k in kPerSourceKeys) {
          final l = _cleanList(k, e[k]);
          if (l.isNotEmpty) lists[k] = l;
        }
        sources.add(SourceBackup(name.trim(), lists));
      }
    }
    return BackupData(
      settings: settings,
      picture: pic,
      scale: scale is String && scale.length <= 20 ? scale : null,
      volume: vol is num && vol >= 0 && vol <= 100 ? vol.toDouble() : null,
      sources: sources,
    );
  } catch (_) {
    return null;
  }
}

const Map<String, int> _maxItems = {
  'fav': 5000,
  'prog': 200,
  'hid': 5000,
  'wat': 3000,
};

final RegExp _tokenRe = RegExp(r'\{\{IPTV:([A-Z0-9]+)\}\}');
final RegExp _hostFirst = RegExp(r'^https?://\{\{IPTV:[HN]\}\}');

/// Yedekteki yer tutucular (`{{IPTV:X}}`) geri yuklenince bu cihazdaki gercek
/// degerlerle degisir. Hazirlanmis bir yedek kimlik bilgisini baska bir
/// sunucuya yonlendiremesin diye: kullanici adi/sifre yer tutucusu yalnizca
/// adresi sunucu yer tutucusuyla ([H] ya da [N]) baslayan metinde olabilir.
bool tokensSafe(String s) {
  var needsHost = false;
  for (final m in _tokenRe.allMatches(s)) {
    final n = m[1]!;
    if (n != 'H' && n != 'N') needsHost = true;
  }
  return !needsHost || _hostFirst.hasMatch(s);
}

bool _allSafe(Object? v) {
  if (v is String) return tokensSafe(v);
  if (v is List) return v.every(_allSafe);
  if (v is Map) return v.keys.every(_allSafe) && v.values.every(_allSafe);
  return true;
}

/// Bir listeyi dogrular: metin olmayanlar, cok uzunlar, guvensiz yer
/// tutuculu olanlar ve (fav/prog icin) JSON nesnesi olmayanlar atilir.
List<String> _cleanList(String key, Object? v) {
  if (v is! List) return const [];
  final max = _maxItems[key] ?? 0;
  final out = <String>[];
  for (final s in v) {
    if (out.length >= max) break;
    if (s is! String || s.isEmpty || s.length > 20000) continue;
    if (key == 'fav' || key == 'prog') {
      try {
        final d = jsonDecode(s);
        if (d is! Map || !_allSafe(d)) continue;
      } catch (_) {
        continue;
      }
    } else if (!tokensSafe(s)) {
      continue;
    }
    out.add(s);
  }
  return out;
}

/// Yedekteki bir listeyi yerel listelerle ada gore eslestirir. Ad eslesmesi
/// tek degilse (ayni adli birden cok liste) ya da hic yoksa null.
String? matchSourceId(String name, Iterable<(String, String)> local) {
  final want = name.trim().toLowerCase();
  String? found;
  for (final (id, n) in local) {
    if (n.trim().toLowerCase() != want) continue;
    if (found != null) return null;
    found = id;
  }
  return found;
}
