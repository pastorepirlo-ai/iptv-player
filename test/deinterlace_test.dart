import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/play_options.dart';

void main() {
  test('Windows: gecmeli yayin varsayilan ayarda kendiliginden duzeltilir', () {
    expect(deinterlaceValue(force: false, windows: true), 'auto');
    expect(deinterlaceValue(force: true, windows: true), 'yes');
  });

  test('Android: libmpv auto degerini tanimadigi icin yalnizca ac/kapa', () {
    expect(deinterlaceValue(force: false, windows: false), 'no');
    expect(deinterlaceValue(force: true, windows: false), 'yes');
  });
}
