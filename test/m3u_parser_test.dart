import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/country.dart';
import 'package:iptv_player/services/m3u_parser.dart';

void main() {
  test('M3U listesi ayristirilir', () {
    const text = '''#EXTM3U url-tvg="http://example.com/epg.xml"
#EXTINF:-1 tvg-id="trt1.tr" tvg-logo="http://x/logo.png" group-title="TR | Ulusal, Haber",TRT 1 HD
http://example.com/trt1.m3u8
#EXTINF:-1 group-title="Spor",Spor 1
#EXTVLCOPT:http-user-agent=Foo/1.0
http://example.com/spor1.ts
#EXTINF:-1,Grupsuz Kanal
http://example.com/x.ts
''';
    final r = parseM3u(text);
    expect(r.epgUrl, 'http://example.com/epg.xml');
    expect(r.channels.length, 3);

    expect(r.channels[0].name, 'TRT 1 HD');
    expect(r.channels[0].country, 'Türkiye');
    expect(r.channels[0].group, 'Ulusal, Haber');
    expect(r.channels[0].tvgId, 'trt1.tr');
    expect(r.channels[0].logo, 'http://x/logo.png');
    expect(r.channels[0].type, ContentType.live);

    expect(r.channels[1].group, 'Spor');
    expect(r.channels[1].country, 'Diğer');
    expect(r.channels[1].userAgent, 'Foo/1.0');
    // Kullanici ajani bir sonraki kanala sizmamali.
    expect(r.channels[2].userAgent, isNull);
    expect(r.channels[2].group, 'Genel');
  });

  test('film ve diziler ayrilir, bolumler dizide toplanir', () {
    const text = '''#EXTM3U
#EXTINF:-1 group-title="DE | Filme",Ein Film (2020)
http://h/movie/u/p/1.mkv
#EXTINF:-1 group-title="TR | Diziler",Kurtlar Vadisi S01E02
http://h/series/u/p/12.mp4
#EXTINF:-1 group-title="TR | Diziler",Kurtlar Vadisi S01E01
http://h/series/u/p/11.mp4
#EXTINF:-1 group-title="TR | Diziler",Kurtlar Vadisi S02E01
http://h/series/u/p/13.mp4
#EXTINF:-1 group-title="TR | Haber",TRT Haber
http://h/live/u/p/5.ts
''';
    final r = parseM3u(text);
    final movies = r.channels.where((c) => c.type == ContentType.movie).toList();
    final series = r.channels.where((c) => c.type == ContentType.series).toList();
    final live = r.channels.where((c) => c.type == ContentType.live).toList();

    expect(movies.length, 1);
    expect(movies.first.country, 'Almanya');
    expect(movies.first.group, 'Filme');

    expect(series.length, 1);
    expect(series.first.name, 'Kurtlar Vadisi');
    expect(series.first.country, 'Türkiye');
    expect(series.first.episodes!.length, 3);
    // Bolumler sezon ve numaraya gore siralanir.
    expect(series.first.episodes!.first.url, 'http://h/series/u/p/11.mp4');
    expect(series.first.episodes!.last.season, 2);

    expect(live.length, 1);
    expect(live.first.country, 'Türkiye');
  });

  test('ulke ve kategori ayrimi', () {
    final g = GeoClassifier();

    var t = g.classify('TR | Haber', 'x');
    expect(t.country, 'Türkiye');
    expect(t.group, 'Haber');

    t = g.classify('|DE| Filme', 'x');
    expect(t.country, 'Almanya');
    expect(t.group, 'Filme');

    t = g.classify('[UK] Sports', 'x');
    expect(t.country, 'Birleşik Krallık');
    expect(t.group, 'Sports');

    t = g.classify('Turkish Series', 'x');
    expect(t.country, 'Türkiye');

    // Kategoride ulke yoksa kanal adindaki onek kullanilir.
    t = g.classify('Spor', 'TR: Bein Sports');
    expect(t.country, 'Türkiye');
    expect(t.group, 'Spor');

    t = g.classify('Netflix', 'Foo');
    expect(t.country, kOther);
    expect(t.group, 'Netflix');

    // "IN" gibi belirsiz kodlar sade bir ingilizce cumlede ulke sayilmaz.
    t = g.classify('IN CINEMAS', 'x');
    expect(t.country, kOther);
    t = g.classify('IN | Hindi Movies', 'x');
    expect(t.country, 'Hindistan');

    t = g.classify('', '');
    expect(t.country, kOther);
    expect(t.group, 'Genel');
  });
}
