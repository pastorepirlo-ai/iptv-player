import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/fullscreen_back.dart';

void main() {
  test('canli TV: yalnizca tam ekrandan cikar', () {
    expect(fullscreenBackFor(ContentType.live), FullscreenBack.exitFullscreen);
    expect(fullscreenBackFor(null), FullscreenBack.exitFullscreen);
  });

  test('film ve dizi: tam ekrandan cikar ve sayfadan geri doner', () {
    expect(fullscreenBackFor(ContentType.movie), FullscreenBack.exitAndLeavePage);
    expect(fullscreenBackFor(ContentType.series), FullscreenBack.exitAndLeavePage);
  });
}
