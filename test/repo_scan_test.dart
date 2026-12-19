import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Koda yanlislikla gercek bir sifre, anahtar ya da kimlik bilgili adres
/// yazilmasin diye kaynak dosyalari tarar. Kalip tabanlidir: bilinmeyen
/// bir degeri bulamaz, yalnizca tipik sizintilari yakalar.
final _patterns = <String, RegExp>{
  'adreste kullanici:sifre@':
      RegExp(r'://[A-Za-z0-9._~%-]+:[A-Za-z0-9._~%!$&*+,;=-]{3,}@'),
  'sabit username=/password= degeri':
      RegExp(r'\b(username|password)=[A-Za-z0-9_.~%-]{4,}', caseSensitive: false),
  'sabit Xtream oynatma yolu':
      RegExp(r'/(live|movie|series)/[A-Za-z0-9_.~%-]{2,}/[A-Za-z0-9_.~%-]{2,}/\d'),
  'ozel anahtar': RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----'),
  'GitHub token': RegExp(r'\bgh[pousr]_[A-Za-z0-9]{30,}'),
  'AWS anahtari': RegExp(r'\bAKIA[0-9A-Z]{16}\b'),
  'uzun gizli deger atamasi': RegExp(
    "(secret|token|api[_-]?key|passwd)\\s*[:=]\\s*['\"][A-Za-z0-9+/_=-]{20,}['\"]",
    caseSensitive: false,
  ),
};

// Testlerde yalnizca anahtar/token kaliplari aranir (uydurma deger kullanilir).
const _testPatterns = {'ozel anahtar', 'GitHub token', 'AWS anahtari'};

const _allowedExt = {'.dart', '.yaml', '.yml', '.py', '.md', '.json', '.txt', '.kts', '.gradle'};

Iterable<File> _files(String path) sync* {
  final d = Directory(path);
  if (d.existsSync()) {
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      if (e is File && _allowedExt.any(e.path.endsWith)) yield e;
    }
  } else if (File(path).existsSync()) {
    yield File(path);
  }
}

List<String> _scan(Iterable<File> files, Iterable<String> names) {
  final hits = <String>[];
  for (final f in files) {
    final text = f.readAsStringSync();
    for (final name in names) {
      if (_patterns[name]!.hasMatch(text)) {
        hits.add('${f.path}: $name');
      }
    }
  }
  return hits;
}

void main() {
  test('uygulama kodunda gomulu sifre, anahtar ya da kimlikli adres yok', () {
    final files = [
      ..._files('lib'),
      ..._files('tool'),
      ..._files('.github'),
      ..._files('pubspec.yaml'),
    ];
    expect(files, isNotEmpty);
    expect(_scan(files, _patterns.keys), isEmpty);
  });

  test('testlerde gercek anahtar ya da token yok', () {
    expect(_scan(_files('test'), _testPatterns), isEmpty);
  });

  test('.gitignore anahtar ve gizli dosya turlerini kapsar', () {
    final f = File('.gitignore');
    expect(f.existsSync(), isTrue);
    final lines = f.readAsLinesSync().map((e) => e.trim()).toSet();
    for (final p in ['*.jks', '*.keystore', '*.pem', '*.key', 'key.properties', '.env']) {
      expect(lines.contains(p), isTrue, reason: p);
    }
  });
}
