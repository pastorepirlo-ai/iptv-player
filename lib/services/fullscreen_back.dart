import '../models.dart';

/// Tam ekranda sol ustteki Geri okuna basilinca yapilacak is.
enum FullscreenBack {
  /// Yalnizca tam ekrandan cik (canli TV: yayin liste ekraninda surer).
  exitFullscreen,

  /// Tam ekrandan cik ve izleme sayfasindan geri don (film / dizi bolumu).
  exitAndLeavePage,
}

FullscreenBack fullscreenBackFor(ContentType? type) =>
    (type == null || type == ContentType.live)
        ? FullscreenBack.exitFullscreen
        : FullscreenBack.exitAndLeavePage;
