import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/recents.dart';

Channel live(int i) =>
    Channel(name: 'K$i', url: 'http://x/live/$i', group: 'g');

Channel movie(int i) => Channel(
    name: 'F$i', url: 'http://x/movie/$i.mkv', group: 'g', type: ContentType.movie);

Channel show(String id) => Channel(
    name: 'D$id', url: '', group: 'g', type: ContentType.series, seriesId: id);

void main() {
  group('pushRecent (son izlenenler)', () {
    test('en yeni basta, eskiler arkada', () {
      var l = <Channel>[];
      l = pushRecent(l, movie(1));
      l = pushRecent(l, movie(2));
      l = pushRecent(l, show('7'));
      expect(l.map((c) => c.name), ['D7', 'F2', 'F1']);
    });

    test('ayni icerik tekrar izlenince bir kez kalir ve basa tasinir', () {
      var l = <Channel>[];
      l = pushRecent(l, show('7'));
      l = pushRecent(l, show('8'));
      l = pushRecent(l, show('7'));
      expect(l.map((c) => c.name), ['D7', 'D8']);
    });

    test('dizi kaydi dizi kimligiyle ayirt edilir (adres bos)', () {
      expect(show('7').key, 'series:7');
      var l = pushRecent(const [], show('7'));
      l = pushRecent(l, show('8'));
      expect(l.length, 2);
    });

    test('her tur kendi sinirinda: cok kanal gezmek film ve dizi gecmisini silmez', () {
      var l = <Channel>[];
      l = pushRecent(l, movie(1), perType: 3);
      l = pushRecent(l, show('1'), perType: 3);
      for (var i = 0; i < 10; i++) {
        l = pushRecent(l, live(i), perType: 3);
      }
      expect(l.where((c) => c.type == ContentType.live).length, 3);
      expect(l.where((c) => c.type == ContentType.movie).length, 1);
      expect(l.where((c) => c.type == ContentType.series).length, 1);
      // Sinirin disinda kalan en eski canli kanallar atilir.
      expect(l.where((c) => c.type == ContentType.live).map((c) => c.name),
          ['K9', 'K8', 'K7']);
    });

    test('varsayilan sinir tur basina 50', () {
      var l = <Channel>[];
      for (var i = 0; i < 60; i++) {
        l = pushRecent(l, movie(i));
      }
      expect(l.length, 50);
      expect(l.first.name, 'F59');
      expect(l.last.name, 'F10');
    });

    test('verilen liste degistirilmez', () {
      final base = [movie(1)];
      pushRecent(base, movie(2));
      expect(base.length, 1);
    });
  });
}
