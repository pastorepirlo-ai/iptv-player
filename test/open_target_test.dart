import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/open_target.dart';

Channel _c(ContentType t, {String url = 'http://demo.example/a.mp4'}) =>
    Channel(name: 'X', url: url, group: 'G', type: t);

void main() {
  group('dokunma hedefi', () {
    test('film hicbir zaman dogrudan oynamaz, once bilgi sayfasi acilir', () {
      expect(openTargetFor(_c(ContentType.movie)), OpenTarget.movieDetail);
      // Adres bos olsa bile (liste yuklenirken) ayni.
      expect(openTargetFor(_c(ContentType.movie, url: '')), OpenTarget.movieDetail);
    });

    test('adresi olmayan dizi: bilgi ve bolum listesi sayfasi', () {
      expect(openTargetFor(_c(ContentType.series, url: '')), OpenTarget.seriesPage);
    });

    test('adresi olan dizi kaydi tek bolumdur ve dogrudan oynar', () {
      expect(openTargetFor(_c(ContentType.series)), OpenTarget.episodeNow);
    });

    test('canli kanal dogrudan oynar', () {
      expect(openTargetFor(_c(ContentType.live)), OpenTarget.liveNow);
    });

    test('her icerik turu icin bir hedef vardir', () {
      for (final t in ContentType.values) {
        expect(() => openTargetFor(_c(t)), returnsNormally, reason: t.name);
      }
    });
  });
}
