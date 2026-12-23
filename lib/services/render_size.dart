/// Windows'ta mpv'nin cizim boyutu. Varsayilan olarak video kendi boyutunda
/// cizilir; ekran videodan buyukse Flutter kucuk goruntuyu buyutur (bulanik),
/// videodan kucukse (ornegin 4K yayin dizustu ekraninda) buyuk goruntuyu ozel
/// bir sure suzgeci olmadan kucultur (kenarlarda kirik ve yumusak gorunum).
/// Burada, ekranda gorunecek boyuta yakin bir cizim boyutu hesaplanir; boylece
/// buyutmeyi de kucultmeyi de mpv'nin kendi olcekleyicisi yapar.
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

/// Film ve dizide (Windows) ust sinir: 4K ekran ya da televizyonda da mpv'nin
/// kendi olcekleyicisi kullanilir.
const int kRenderMaxWidthVod = 3840;
const int kRenderMaxHeightVod = 2160;

/// Bundan dar bir alan gecici sayilir (pencere kucultulmus olabilir).
const int kRenderMinWidth = 320;

/// Ekrandaki video alani [boxW] x [boxH] piksel iken videonun ([videoW] x
/// [videoH]) cizilecegi boyut. Oran yaklasik 1 ise (+-%5) null doner: mpv kendi
/// boyutunda cizer. Buyutmede ust sinir [maxW] x [maxH].
/// [cover]: ekrani dolduracak bicimde kirpilarak gosterilirken (BoxFit.cover)
/// oran daha buyuktur. En-boy orani korunur, boyutlar cift sayidir.
RenderSize? renderSizeFor({
  required int videoW,
  required int videoH,
  required double boxW,
  required double boxH,
  bool cover = false,
  int maxW = kRenderMaxWidth,
  int maxH = kRenderMaxHeight,
}) {
  if (videoW <= 0 || videoH <= 0 || boxW <= 0 || boxH <= 0) return null;
  final sx = boxW / videoW;
  final sy = boxH / videoH;
  var s = cover ? math.max(sx, sy) : math.min(sx, sy);
  // %5'ten kucuk fark icin cizimi degistirmeye degmez.
  if ((s - 1).abs() <= 0.05) return null;
  if (s > 1) {
    final cap = math.min(maxW / (videoW * s), maxH / (videoH * s));
    if (cap < 1) s *= cap;
    if (s <= 1.05) return null;
  }
  int even(double v) {
    final n = v.round();
    return n.isEven ? n : n + 1;
  }

  final w = even(videoW * s);
  final h = even(videoH * s);
  // Alan gecici olarak cok kucukse (pencere kucultuldu) cizimi degistirme.
  if (w < kRenderMinWidth) return null;
  return RenderSize(w, h);
}
