/// Gizli bilgileri (sunucu, kullanici adi, sifre) ayirma, maskeleme ve
/// metinlerden temizleme. Saf Dart: ekran, platform ya da eklenti yok, bu
/// yuzden birim testleri kolayca yazilir.
library;

import '../models.dart';

/// Guvenli depoda tutulan alanlar ([PlaylistSource] icinden).
const List<String> kSecretFields = ['url', 'user', 'pass', 'epg'];

/// Guvenli depodaki anahtar adi: `iptv.<kaynakId>.<alan>`.
String secretKey(String sourceId, String field) => 'iptv.$sourceId.$field';

/// Kaynagin gizli alanlari. Bos olanlar yer almaz.
Map<String, String> secretsOf(PlaylistSource s) => {
      'url': s.url,
      if (s.username != null && s.username!.isNotEmpty) 'user': s.username!,
      if (s.password != null && s.password!.isNotEmpty) 'pass': s.password!,
      if (s.epgUrl != null && s.epgUrl!.isNotEmpty) 'epg': s.epgUrl!,
    };

/// Kaynagin gizli olmayan kismi (SharedPreferences'ta saklanir).
Map<String, dynamic> indexOf(PlaylistSource s) => {
      'id': s.id,
      'name': s.name,
      'type': s.type.name,
    };

/// [indexOf] ve [secretsOf] ciktilarindan kaynagi yeniden kurar.
PlaylistSource joinSource(Map<String, dynamic> index, Map<String, String> secrets) =>
    PlaylistSource(
      id: index['id'] as String,
      name: index['name'] as String,
      type: SourceType.values.byName(index['type'] as String),
      url: secrets['url'] ?? '',
      username: secrets['user'],
      password: secrets['pass'],
      epgUrl: secrets['epg'],
    );

/// Bu uzunlugun altindaki kullanici adi/sifre duz metin olarak aranmaz
/// (adlar ve basliklarla karisir); yalnizca bilinen kaliplarda yakalanir.
const int _kMinPlain = 4;

final RegExp _tokenRe = RegExp(r'\{\{IPTV:([A-Z0-9]+)\}\}');

/// Sorgu parametresi adi gizli sayilir mi (M3U baglantilari icin).
final RegExp _secretParam = RegExp(
  r'^(user|username|password|pass|pwd|token|key|auth|apikey|api_key|secret|sid|session)$',
  caseSensitive: false,
);

/// Bir kaynagin gizli degerlerini `{{IPTV:X}}` yer tutuculariyla degistirir ve
/// geri koyar. Onbellek, favori ve son izlenen dosyalari oynatma adreslerini
/// (icinde kullanici adi ve sifre olur) acik yazmasin diye kullanilir.
///
/// Yalnizca ``String`` listeleri tuttugu icin isolate'lar arasinda gonderilebilir.
class UrlMasker {
  const UrlMasker._(this._from, this._to, this._tokens, this._values);

  /// Gizli degeri olmayan kaynaklar icin: hicbir sey degistirmez.
  static const UrlMasker none = UrlMasker._(<String>[], <String>[], <String>[], <String>[]);

  final List<String> _from; // aranacak metinler, uzundan kisaya
  final List<String> _to; // her biri icin yer tutucu
  final List<String> _tokens; // yer tutucu adlari
  final List<String> _values; // yer tutucularin gercek degerleri

  bool get isEmpty => _from.isEmpty;

  factory UrlMasker.forSource(PlaylistSource s) => UrlMasker.fromParts(
        url: s.type == SourceType.m3uFile ? null : s.url,
        username: s.username,
        password: s.password,
      );

  factory UrlMasker.fromParts({String? url, String? username, String? password}) {
    final byValue = <String, String>{}; // deger -> yer tutucu adi
    final rules = <String, String>{}; // aranan -> degistirilen

    String tokenFor(String name, String value) =>
        byValue.putIfAbsent(value, () => name);
    String wrap(String name) => '{{IPTV:$name}}';
    void addPlain(String name, String value) {
      if (value.length < _kMinPlain) return;
      rules[value] = wrap(tokenFor(name, value));
    }

    var user = username;
    var pass = password;

    // Sunucu adresi ve M3U baglantisindaki sorgu parametreleri.
    final raw = (url ?? '').trim();
    if (raw.isNotEmpty) {
      final uri = Uri.tryParse(raw.contains('://') ? raw : 'http://$raw');
      final host = uri?.host ?? '';
      if (uri != null && host.isNotEmpty && !host.contains(':')) {
        final authority = uri.hasPort ? '$host:${uri.port}' : host;
        addPlain('H', authority);
        if (authority != host) addPlain('N', host);

        var n = 0;
        uri.queryParameters.forEach((k, v) {
          if (v.isEmpty || !_secretParam.hasMatch(k)) return;
          final lk = k.toLowerCase();
          if ((lk == 'username' || lk == 'user') && (user == null || user!.isEmpty)) {
            user = v;
          } else if ((lk == 'password' || lk == 'pass' || lk == 'pwd') &&
              (pass == null || pass!.isEmpty)) {
            pass = v;
          } else {
            addPlain('Q$n', v);
            addPlain('Q${n}E', Uri.encodeQueryComponent(v));
            n++;
          }
        });
      }
    }

    List<(String, String)> variants(String v) => [
          ('', v),
          ('E', Uri.encodeComponent(v)),
          ('Q', Uri.encodeQueryComponent(v)),
        ];

    final uv = (user == null || user!.isEmpty) ? <(String, String)>[] : variants(user!);
    final pv = (pass == null || pass!.isEmpty) ? <(String, String)>[] : variants(pass!);

    for (final (s, v) in uv) {
      addPlain('U$s', v);
    }
    for (final (s, v) in pv) {
      addPlain('P$s', v);
    }
    // Kisa degerler icin yalnizca bilinen kaliplar: sorgu ve Xtream yolu.
    for (final (s, v) in uv) {
      rules['username=$v'] = 'username=${wrap(tokenFor('U$s', v))}';
    }
    for (final (s, v) in pv) {
      rules['password=$v'] = 'password=${wrap(tokenFor('P$s', v))}';
    }
    if (uv.isNotEmpty && pv.isNotEmpty) {
      for (var i = 0; i < uv.length; i++) {
        final a = uv[i];
        final b = pv[i];
        rules['/${a.$2}/${b.$2}/'] =
            '/${wrap(tokenFor('U${a.$1}', a.$2))}/${wrap(tokenFor('P${b.$1}', b.$2))}/';
      }
    }

    if (rules.isEmpty) return UrlMasker.none;

    final keys = rules.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    return UrlMasker._(
      keys,
      [for (final k in keys) rules[k]!],
      byValue.values.toList(),
      byValue.keys.toList(),
    );
  }

  static Object? _walk(Object? v, String Function(String) f) {
    if (v is String) return f(v);
    if (v is List) return <Object?>[for (final e in v) _walk(e, f)];
    if (v is Map) {
      return <String, dynamic>{
        for (final e in v.entries) e.key.toString(): _walk(e.value, f),
      };
    }
    return v;
  }

  String Function(String) _maskFn() {
    final re = RegExp(_from.map(RegExp.escape).join('|'));
    final map = {for (var i = 0; i < _from.length; i++) _from[i]: _to[i]};
    return (s) => s.replaceAllMapped(re, (m) => map[m[0]!] ?? m[0]!);
  }

  String Function(String) _unmaskFn() {
    final map = {
      for (var i = 0; i < _tokens.length; i++) '{{IPTV:${_tokens[i]}}}': _values[i],
    };
    return (s) => s.contains('{{IPTV:')
        ? s.replaceAllMapped(_tokenRe, (m) => map[m[0]!] ?? m[0]!)
        : s;
  }

  /// Tek bir metindeki gizli degerleri yer tutucuyla degistirir.
  String mask(String s) => (_from.isEmpty || s.isEmpty) ? s : _maskFn()(s);

  /// [mask]'in tersi.
  String unmask(String s) => _tokens.isEmpty ? s : _unmaskFn()(s);

  /// JSON agacindaki (Map, List, String) butun metinleri maskeler.
  Object? maskJson(Object? v) => _from.isEmpty ? v : _walk(v, _maskFn());

  /// [maskJson]'un tersi.
  Object? unmaskJson(Object? v) => _tokens.isEmpty ? v : _walk(v, _unmaskFn());

  /// Gizli degerleri `***` ile degistirir (hata metinleri ve raporlar icin).
  String redact(String s) =>
      mask(s).replaceAllMapped(_tokenRe, (_) => '***');
}

// Bilinen bir kaynak yokken de calisan genel kaliplar.
final RegExp _userinfoRe = RegExp(r'(?<=://)[^/\s:@]+:[^/\s@]*@');
final RegExp _paramRe = RegExp(
  r'\b(username|user|password|pass|pwd|token|apikey|api_key|secret|key|auth)=[^&\s"\x27]+',
  caseSensitive: false,
);
final RegExp _pathRe = RegExp(r'/(live|movie|series|timeshift)/[^/\s]+/[^/\s]+/');

/// Metindeki parola, kullanici adi, sunucu ve oynatma adresindeki gizli
/// kisimlari temizler. Hata mesajlari, tani raporlari ve gunlukler icin.
String redactSecrets(String text, {Iterable<UrlMasker> maskers = const []}) {
  var s = text;
  for (final m in maskers) {
    s = m.redact(s);
  }
  s = s.replaceAll(_userinfoRe, '***@');
  s = s.replaceAllMapped(_paramRe, (m) => '${m[1]}=***');
  s = s.replaceAllMapped(_pathRe, (m) => '/${m[1]}/***/***/');
  return s;
}
