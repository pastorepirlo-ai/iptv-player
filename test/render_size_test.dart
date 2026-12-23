import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/render_size.dart';

void main() {
  group('renderSizeFor', () {
    test('ayni oranli 720p, 1080p ve 4K ayni boyutta cizilir (geciste yuzey degismez)', () {
      for (final (w, h) in [(1280, 720), (1920, 1080), (3840, 2160)]) {
        expect(
          renderSizeFor(
            videoW: w,
            videoH: h,
            boxW: 2560,
            boxH: 1600,
            maxW: kRenderMaxWidthWindows,
            maxH: kRenderMaxHeightWindows,
          ),
          const RenderSize(2560, 1440),
        );
      }
    });

    test('Windows ust siniri: 4K ekranda 1080p yayin 4K cizilir', () {
      expect(
        renderSizeFor(
          videoW: 1920,
          videoH: 1080,
          boxW: 3840,
          boxH: 2160,
          maxW: kRenderMaxWidthWindows,
          maxH: kRenderMaxHeightWindows,
        ),
        const RenderSize(3840, 2160),
      );
    });

    test('720p video 1080p alanda: alana yakin boyutta cizilir', () {
      final r = renderSizeFor(videoW: 1280, videoH: 720, boxW: 1920, boxH: 1080);
      expect(r, const RenderSize(1920, 1080));
    });

    test('en-boy orani korunur (alan daha genis: yukseklige gore)', () {
      final r = renderSizeFor(videoW: 1280, videoH: 720, boxW: 2000, boxH: 1080);
      expect(r, const RenderSize(1920, 1080));
    });

    test('oran yaklasik 1 ise yerel boyut (null)', () {
      expect(renderSizeFor(videoW: 1920, videoH: 1080, boxW: 1920, boxH: 1080), isNull);
      // %5'ten kucuk fark icin degismez (buyutme ve kucultme).
      expect(renderSizeFor(videoW: 1920, videoH: 1080, boxW: 2000, boxH: 1125), isNull);
      expect(renderSizeFor(videoW: 1920, videoH: 1080, boxW: 1850, boxH: 1040), isNull);
    });

    test('4K yayin 1080p alanda: alan boyutunda cizilir (mpv kucultur)', () {
      expect(renderSizeFor(videoW: 3840, videoH: 2160, boxW: 1920, boxH: 1080),
          const RenderSize(1920, 1080));
      final r = renderSizeFor(videoW: 3840, videoH: 2160, boxW: 1366, boxH: 768)!;
      expect(r.width, lessThan(3840));
      expect((r.width / r.height - 16 / 9).abs(), lessThan(0.02));
    });

    test('pencere gecici olarak cok kucukse cizim degismez', () {
      expect(renderSizeFor(videoW: 1920, videoH: 1080, boxW: 160, boxH: 90), isNull);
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

    test('ust sinir yalnizca buyutmede gecerli: 4K video 4K ekranda yerel', () {
      expect(renderSizeFor(videoW: 3840, videoH: 2160, boxW: 3840, boxH: 2160), isNull);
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
