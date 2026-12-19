import '../models.dart';

/// Bir icerige dokununca nereye gidilecegi.
enum OpenTarget {
  /// Canli kanal: dogrudan oynar.
  liveNow,

  /// Film: once bilgi sayfasi, oynatma "Oynat" dugmesiyle.
  movieDetail,

  /// Dizi: once bilgi ve bolum listesi, oynatma "Oynat" dugmesiyle.
  seriesPage,

  /// Tek bir dizi bolumu ("Devam edenler"den): dogrudan oynar.
  episodeNow,
}

/// [item] icin dokunma hedefi. Film ve dizi hicbir zaman bilgi gosterilmeden
/// oynatilmaz; yalnizca canli kanal ve tek bolum kaydi dogrudan oynar.
OpenTarget openTargetFor(Channel item) {
  switch (item.type) {
    case ContentType.live:
      return OpenTarget.liveNow;
    case ContentType.movie:
      return OpenTarget.movieDetail;
    case ContentType.series:
      return item.url.isEmpty ? OpenTarget.seriesPage : OpenTarget.episodeNow;
  }
}
