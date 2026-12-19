import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'series_page.dart';
import 'watch_page.dart';

/// Bir kanal, film ya da diziyi acar (oynatir ya da detay sayfasina gider).
void openItem(BuildContext context, Channel item) {
  final app = context.read<AppState>();
  switch (item.type) {
    case ContentType.series:
      if (item.url.isNotEmpty) {
        // "Devam edenler"den gelen tek bolum: dogrudan oynat.
        app.play(item);
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const WatchPage()),
        );
        break;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => SeriesPage(series: item)),
      );
    case ContentType.movie:
      app.play(item);
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const WatchPage()),
      );
    case ContentType.live:
      if (app.section != ContentType.live) app.setSection(ContentType.live);
      app.play(item);
  }
}
