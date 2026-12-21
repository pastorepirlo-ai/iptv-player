import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/play_options.dart';

void main() {
  test('tek karelik cozme ve sarma hatalari yayini yeniden actirmaz', () {
    for (final s in [
      'Error decoding audio.',
      'Error while decoding frame!',
      'Could not copy back hardware decoded frame.',
      'Cannot seek backward in linear streams!',
    ]) {
      expect(isTransientPlayerError(s), isTrue, reason: s);
    }
  });

  test('gercek acilma ve baglanti hatalari gecici sayilmaz', () {
    for (final s in [
      'Failed to open http://x/live/1.ts.',
      'tcp: Connection to tcp://x:80 failed: Connection refused',
      'Could not open codec.',
      '',
    ]) {
      expect(isTransientPlayerError(s), isFalse, reason: s);
    }
  });
}
