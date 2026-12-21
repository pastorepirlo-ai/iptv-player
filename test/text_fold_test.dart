import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/sorting.dart';
import 'package:iptv_player/services/text_fold.dart';

Channel film(String n) =>
    Channel(name: n, url: 'http://x/$n', group: 'g', type: ContentType.movie);

void main() {
  test('Turkce I harfleri buyuk/kucuk farki olmadan eslesir', () {
    for (final s in ['İSTANBUL', 'Istanbul', 'istanbul', 'ıstanbul']) {
      expect(searchFold(s), 'istanbul');
    }
    expect(searchFold('IŞIK'), searchFold('ışık'));
  });

  test('Turkce harfler ASCII karsiligiyla bulunur', () {
    expect(searchFold('ÇĞÖŞÜ çğöşü'), 'cgosu cgosu');
    expect(searchFold('Çukur').contains(searchFold('cukur')), isTrue);
  });

  test('ASCII, Kiril ve simge (cift kod birimi) bozulmaz', () {
    expect(searchFold('TRT 1 HD'), 'trt 1 hd');
    expect(searchFold('Первый'), 'первый');
    expect(searchFold('TR 🎬'), 'tr 🎬');
    expect(searchFold(''), '');
  });

  test('A-Z siralamasinda Turkce harfler sona atilmaz', () {
    final l = [film('Zor'), film('Çukur'), film('İnce'), film('Ada')];
    expect([for (final c in sortChannels(l, SortMode.name)) c.name],
        ['Ada', 'Çukur', 'İnce', 'Zor']);
  });
}
