import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/item_info.dart';

void main() {
  group('parseVodInfo', () {
    test('tipik Xtream yaniti', () {
      final i = parseVodInfo({
        'info': {
          'movie_image': 'http://img.example/p.jpg',
          'plot': 'Bir dedektif kayıp bir çocuğu arar.',
          'cast': 'Ali, Veli',
          'director': 'Ayşe',
          'genre': 'Gerilim, Dram',
          'releasedate': '2019-05-17',
          'rating': '7.4',
          'duration': '01:52:10',
          'country': 'Türkiye',
        },
        'movie_data': {'stream_id': 1},
      })!;
      expect(i.plot, 'Bir dedektif kayıp bir çocuğu arar.');
      expect(i.cast, 'Ali, Veli');
      expect(i.director, 'Ayşe');
      expect(i.genre, 'Gerilim, Dram');
      expect(i.year, '2019');
      expect(i.rating, '7.4');
      expect(i.duration, '01:52:10');
      expect(i.country, 'Türkiye');
      expect(i.poster, 'http://img.example/p.jpg');
    });

    test('plot yerine description kullanan saglayici', () {
      final i = parseVodInfo({
        'info': {'description': '  Konu metni \r\n'},
      })!;
      expect(i.plot, 'Konu metni');
    });

    test('bos, null ve beklenmeyen bicimler null doner', () {
      expect(parseVodInfo(null), isNull);
      expect(parseVodInfo('x'), isNull);
      expect(parseVodInfo([]), isNull);
      expect(parseVodInfo({'info': []}), isNull);
      expect(parseVodInfo({'info': {}}), isNull);
      expect(parseVodInfo({'info': {'plot': '', 'cast': 'null'}}), isNull);
    });

    test('gecersiz yil alinmaz', () {
      expect(parseInfoMap({'plot': 'x', 'releasedate': '0000-00-00'})!.year, isNull);
      expect(parseInfoMap({'plot': 'x', 'releaseDate': '2021'})!.year, '2021');
    });

    test('dizi bilgisi: releaseDate ve episode_run_time', () {
      final i = parseInfoMap({
        'plot': 'Dizi konusu',
        'releaseDate': '2020-01-02',
        'episode_run_time': '45',
        'cover': 'http://img.example/c.jpg',
      })!;
      expect(i.plot, 'Dizi konusu');
      expect(i.year, '2020');
      expect(i.duration, '45');
      expect(i.poster, 'http://img.example/c.jpg');
    });
  });

  group('vodIdOf', () {
    test('film adresinden kimlik', () {
      expect(vodIdOf('http://s.example:8080/movie/kullanici/parola/12345.mkv'), '12345');
      expect(vodIdOf('http://s.example/movie/u/p/7.mp4?x=1'), '7');
    });

    test('film olmayan adreslerde null', () {
      expect(vodIdOf('http://s.example/live/u/p/12.ts'), isNull);
      expect(vodIdOf('http://s.example/series/u/p/12.mkv'), isNull);
      expect(vodIdOf(''), isNull);
    });
  });

  group('ratingText', () {
    test('degerler', () {
      expect(ratingText('7.4'), '7.4');
      expect(ratingText('8'), '8');
      expect(ratingText('7.0'), '7');
      expect(ratingText('0'), isNull);
      expect(ratingText(''), isNull);
      expect(ratingText(null), isNull);
      expect(ratingText('abc'), isNull);
    });
  });

  group('durationText', () {
    test('bos ve sifir sureler gizlenir', () {
      expect(durationText(null), isNull);
      expect(durationText(''), isNull);
      expect(durationText('  '), isNull);
      expect(durationText('0'), isNull);
      expect(durationText('00'), isNull);
      expect(durationText('00:00:00'), isNull);
      expect(durationText('0.0'), isNull);
    });

    test('gercek sureler oldugu gibi kalir', () {
      expect(durationText('02:16:20'), '02:16:20');
      expect(durationText(' 00:49:46 '), '00:49:46');
      expect(durationText('45'), '45');
      expect(durationText('01:00'), '01:00');
    });
  });
}
