import 'package:flutter/painting.dart' show FilterQuality;
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/app_settings.dart';
import 'package:iptv_player/ui/upscale.dart';

void main() {
  group('buyutme kalitesi', () {
    test('varsayilan yuksek (bikubik): kalite kendiliginden dusmez', () {
      expect(const AppSettings().upscale, UpscaleFilter.high);
      expect(upscaleQuality(const AppSettings().upscale), FilterQuality.high);
    });

    test('hafif secenek Flutter eski varsayilanina (bilineer) esleir', () {
      expect(upscaleQuality(UpscaleFilter.light), FilterQuality.low);
    });

    test('eski kayitli ayarda alan yoksa yuksek kalir', () {
      final s = AppSettings.parse('{"skipSeconds":30}');
      expect(s.upscale, UpscaleFilter.high);
    });

    test('kayit ve geri okuma korunur', () {
      final s = const AppSettings().copyWith(upscale: UpscaleFilter.light);
      expect(AppSettings.parse(s.encode()).upscale, UpscaleFilter.light);
    });
  });
}
