import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Video, Flutter'in Texture'i ile ekrana cizilir; Video'nun varsayilan
/// FilterQuality.low ayari buyutmede bulanik sonuc verir. Oynaticinin tek Video
/// bileseni acikca yuksek kalite ister; bu ayar yanlislikla silinmesin.
void main() {
  test('oynaticidaki Video bileseni yuksek kaliteli olcekleme ister', () {
    final src = File('lib/ui/player_view.dart').readAsStringSync();
    expect(RegExp(r'Video\(').allMatches(src).length, 1);
    // Kalite ayardan gelir (varsayilan yuksek: test/upscale_test.dart); sabit
    // dusuk kalite yazilmamali ve ayar baglantisi silinmemeli.
    expect(src.contains('filterQuality: upscaleQuality(app.settings.upscale)'), isTrue);
    expect(src.contains('filterQuality: FilterQuality.low'), isFalse);
  });

  test('uygulamada baska Video bileseni yok (hepsi player_view uzerinden)', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      if (RegExp(r'\bVideo\(').hasMatch(s)) hits.add(f.path.replaceAll('\\', '/'));
    }
    expect(hits, ['lib/ui/player_view.dart']);
  });
}
