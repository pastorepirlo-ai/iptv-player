import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/open_target.dart';
import '../state/app_state.dart';
import 'movie_page.dart';
import 'series_page.dart';
import 'watch_page.dart';

/// Bir kanal, film ya da diziyi acar. Canli kanal dogrudan oynar; film ve dizi
/// once bilgi sayfasina gider, oynatma o sayfadaki "Oynat" dugmesiyle baslar.
Future<void> openItem(BuildContext context, Channel item) async {
  switch (openTargetFor(item)) {
    case OpenTarget.seriesPage:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => SeriesPage(series: item)),
      );
    case OpenTarget.movieDetail:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => MoviePage(movie: item)),
      );
    case OpenTarget.episodeNow:
      // "Devam edenler"den gelen tek bolum: dogrudan oynat.
      await startWatch(context, item);
    case OpenTarget.liveNow:
      final app = context.read<AppState>();
      if (app.section != ContentType.live) app.setSection(ContentType.live);
      app.play(item);
  }
}
