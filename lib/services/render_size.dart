/// Windows'ta mpv'nin cizim boyutu. Varsayilan olarak video kendi boyutunda
/// cizilir ve ekran buyuk olunca Flutter bu kucuk goruntuyu buyutur (bulanik).
/// Burada, ekranda gorunecek boyuta yakin bir cizim boyutu hesaplanir; boylece
/// buyutmeyi mpv'nin keskin olcekleyicisi yapar.
library;

import 'dart:math' as math;

/// Cizim boyutu (piksel).
class RenderSize {
  const RenderSize(this.width, this.height);

  final int width;
  final int height;

  @override
  bool operator ==(Object other) =>
      other is RenderSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => '${width}x$height';
}

/// Cizim boyutu ust siniri: daha buyuk cizim ekran kartini gereksiz yorar;
/// kalan buyutmeyi Flutter yapar.
const int kRenderMaxWidth = 2560;
const int kRenderMaxHeight = 1440;

/// Ekrandaki video alani [boxW] x [boxH] piksel iken videonun ([videoW] x
/// [videoH]) cizilecegi boyut. Yerel boyut yeterliyse (video ekrandan buyuk ya da
/// esit) null doner: mpv kendi boyutunda cizer. [cover]: ekrani dolduracak
/// bicimde kirpilarak gosterilirken (BoxFit.cover) buyutme orani daha buyuktur.
/// En-boy orani korunur, boyutlar cift sayidir.
RenderSize? renderSizeFor({
  required int videoW,
  required int videoH,
  required double boxW,
  required double boxH,
  bool cover = false,
}) {
  if (videoW <= 0 || videoH <= 0 || boxW <= 0 || boxH <= 0) return null;
  final sx = boxW / videoW;
  final sy = boxH / videoH;
  var s = cover ? math.max(sx, sy) : math.min(sx, sy);
  // %5'ten kucuk buyutme icin cizimi degistirmeye degmez.
  if (s <= 1.05) return null;
  final cap = math.min(kRenderMaxWidth / (videoW * s), kRenderMaxHeight / (videoH * s));
  if (cap < 1) s *= cap;
  if (s <= 1.05) return null;
  int even(double v) {
    final n = v.round();
    return n.isEven ? n : n + 1;
  }

  return RenderSize(even(videoW * s), even(videoH * s));
}
