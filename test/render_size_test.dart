import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/render_size.dart';

void main() {
  group('renderSizeFor', () {
    test('720p video 1080p alanda: alana yakin boyutta cizilir', () {
      final r = renderSizeFor(videoW: 1280, videoH: 720, boxW: 1920, boxH: 1080);
      expect(r, const RenderSize(1920, 1080));
    });

    test('en-boy orani korunur (alan daha genis: yukseklige gore)', () {
      final r = renderSizeFor(videoW: 1280, videoH: 720, boxW: 2000, boxH: 1080);
      expect(r, const RenderSize(1920, 1080));
    });

    test('video alandan buyuk ya da esitse yerel boyut (null)', () {
      expect(renderSizeFor(videoW: 1920, videoH: 1080, boxW: 1920, boxH: 1080), isNull);
      expect(renderSizeFor(videoW: 1920, videoH: 1080, boxW: 1280, boxH: 720), isNull);
      // %5'ten kucuk buyutme icin degismez.
      expect(renderSizeFor(videoW: 1920, videoH: 1080, boxW: 2000, boxH: 1125), isNull);
    });

    test('ust sinir: 4K ekranda 2560x1440 asilmaz', () {
      final r = renderSizeFor(videoW: 1280, videoH: 720, boxW: 3840, boxH: 2160)!;
      expect(r.width, lessThanOrEqualTo(kRenderMaxWidth));
      expect(r.height, lessThanOrEqualTo(kRenderMaxHeight));
      expect(r, const RenderSize(2560, 1440));
    });

    test('ust sinir sonrasi buyutme kalmazsa null', () {
      expect(renderSizeFor(videoW: 2560, videoH: 1440, boxW: 3840, boxH: 2160), isNull);
    });

    test('4:3 video: oran bozulmaz, boyutlar cift', () {
      final r = renderSizeFor(videoW: 720, videoH: 576, boxW: 1500, boxH: 1080)!;
      expect(r.width.isEven, isTrue);
      expect(r.height.isEven, isTrue);
      expect((r.width / r.height - 720 / 576).abs(), lessThan(0.01));
    });

    test('cover: ekrani dolduracak buyutme orani kullanilir', () {
      final fit = renderSizeFor(videoW: 1280, videoH: 720, boxW: 1500, boxH: 1080)!;
      final cover = renderSizeFor(
          videoW: 1280, videoH: 720, boxW: 1500, boxH: 1080, cover: true)!;
      expect(cover.width, greaterThan(fit.width));
      expect(cover.height, 1080);
    });

    test('gecersiz girdiler null', () {
      expect(renderSizeFor(videoW: 0, videoH: 720, boxW: 1920, boxH: 1080), isNull);
      expect(renderSizeFor(videoW: 1280, videoH: 720, boxW: 0, boxH: 1080), isNull);
      expect(renderSizeFor(videoW: -1, videoH: -1, boxW: 1, boxH: 1), isNull);
    });
  });
}
