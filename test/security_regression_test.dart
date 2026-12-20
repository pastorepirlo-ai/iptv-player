import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Uygulama kodunda (lib/) guvenligi sessizce zayiflatacak API'ler eklenirse
/// testin basarisiz olmasi icin kaynak taramasi. Bu bir kod taramasidir:
/// calisan uygulamanin davranisini kanitlamaz, yalnizca geri donusu engeller.
Iterable<File> _lib() sync* {
  for (final e in Directory('lib').listSync(recursive: true, followLinks: false)) {
    if (e is File && e.path.endsWith('.dart')) yield e;
  }
}

List<String> _hits(RegExp re) {
  final out = <String>[];
  for (final f in _lib()) {
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final t = lines[i].trimLeft();
      if (t.startsWith('//')) continue; // yorum satiri
      // Windows'ta yol ayiraci ters bolu olur; sonuclar her yerde ayni gorunsun.
      if (re.hasMatch(lines[i])) out.add('${f.path.replaceAll('\\', '/')}:${i + 1}');
    }
  }
  return out;
}

void main() {
  test('TLS sertifika dogrulamasi hicbir yerde kapatilmaz', () {
    expect(_hits(RegExp(r'badCertificateCallback')), isEmpty);
    expect(_hits(RegExp(r'HttpOverrides')), isEmpty);
    expect(_hits(RegExp(r'withTrustedRoots\s*:\s*false')), isEmpty);
  });

  test('uygulama dinleyen soket ya da yerel sunucu acmaz', () {
    expect(
      _hits(RegExp(r'\b(ServerSocket|RawServerSocket|SecureServerSocket|HttpServer)\b')),
      isEmpty,
    );
  });

  test('konsola yazma yok (adres ve sifre gunluge sizamaz)', () {
    expect(_hits(RegExp(r'\b(print|debugPrint|developer\.log)\s*\(')), isEmpty);
  });

  test('dis surec yalnizca guncelleme yeniden baslatmasinda ve sabit komutla', () {
    expect(_hits(RegExp(r'Process\.(run|runSync)\b')), isEmpty);
    final starts = _hits(RegExp(r'Process\.start\b'));
    expect(starts.length, 1);
    expect(starts.single, startsWith('lib/services/update_install.dart'));
  });

  test('guncelleme adresleri yalnizca https', () {
    final src = File('lib/services/updater.dart').readAsStringSync();
    expect(src.contains("'https://api.github.com/"), isTrue);
    expect(src.contains("'https://github.com/"), isTrue);
    expect(src.contains("'http://"), isFalse);
  });

  test('TMDb yalnizca https ile cagrilir', () {
    final src = File('lib/services/tmdb.dart').readAsStringSync();
    expect(src.contains('Uri.https('), isTrue);
    expect(src.contains('Uri.http('), isFalse);
  });

  test('oynaticiya adres vermeden once adres denetimi yapilir', () {
    final src = File('lib/state/app_state.dart').readAsStringSync();
    final check = src.indexOf('checkStreamUrl(');
    final open = src.indexOf('player.open(');
    expect(check, greaterThan(0));
    expect(open, greaterThan(check));
    expect('player.open('.allMatches(src).length, 1);
  });
}
