import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/sorting.dart';

Channel _c(String name, {String? rating, int? added}) => Channel(
      name: name,
      url: 'http://x/$name',
      group: 'g',
      type: ContentType.movie,
      rating: rating,
      added: added,
    );

List<String> _names(List<Channel> l) => [for (final c in l) c.name];

void main() {
  group('menu', () {
    test('Zero Player ile ayni bes secenek ve ayni sira', () {
      expect([for (final m in kSortMenu) sortLabel(m)], [
        'A-Z',
        'Z-A',
        'Son eklenenler',
        'En yüksek puan',
        'En düşük puan',
      ]);
      expect(kSortMenu.toSet().length, SortMode.values.length);
    });
  });

  group('sortChannels', () {
    test('A-Z ve Z-A buyuk kucuk harfe bakmaz', () {
      final l = [_c('b'), _c('A'), _c('c')];
      expect(_names(sortChannels(l, SortMode.name)), ['A', 'b', 'c']);
      expect(_names(sortChannels(l, SortMode.nameDesc)), ['c', 'b', 'A']);
    });

    test('Son eklenenler: yeni en basta, tarihi bilinmeyen sonda ve sirasi korunur', () {
      final l = [
        _c('x'),
        _c('eski', added: 100),
        _c('yeni', added: 300),
        _c('y'),
        _c('orta', added: 200),
      ];
      expect(_names(sortChannels(l, SortMode.added)),
          ['yeni', 'orta', 'eski', 'x', 'y']);
    });

    test('hicbirinin tarihi yoksa liste oldugu gibi kalir', () {
      final l = [_c('b'), _c('a'), _c('c')];
      expect(_names(sortChannels(l, SortMode.added)), ['b', 'a', 'c']);
    });

    test('En yuksek puan: puansiz sonda', () {
      final l = [_c('a'), _c('b', rating: '5.5'), _c('c', rating: '8'), _c('d', rating: '0')];
      expect(_names(sortChannels(l, SortMode.rating)), ['c', 'b', 'a', 'd']);
    });

    test('En dusuk puan: puansiz yine sonda', () {
      final l = [_c('a'), _c('b', rating: '5.5'), _c('c', rating: '8'), _c('d', rating: '0')];
      expect(_names(sortChannels(l, SortMode.ratingAsc)), ['b', 'c', 'a', 'd']);
    });

    test('esit puanda ilk gelen once kalir (kararli)', () {
      final l = [_c('z', rating: '7'), _c('a', rating: '7'), _c('m', rating: '7')];
      expect(_names(sortChannels(l, SortMode.rating)), ['z', 'a', 'm']);
      expect(_names(sortChannels(l, SortMode.ratingAsc)), ['z', 'a', 'm']);
    });

    test('girdi listesini degistirmez, bos liste sorun cikarmaz', () {
      final l = [_c('b'), _c('a')];
      sortChannels(l, SortMode.name);
      expect(_names(l), ['b', 'a']);
      expect(sortChannels(const [], SortMode.rating), isEmpty);
    });
  });
}
