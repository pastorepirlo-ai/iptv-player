import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'resume_dialog.dart';
import 'series_page.dart';
import 'watch_page.dart';

/// Bir kanal, film ya da diziyi acar (oynatir ya da detay sayfasina gider).
/// Yarim birakilmis film/bolumde once "devam et / bastan basla" sorulur.
Future<void> openItem(BuildContext context, Channel item) async {
  final app = context.read<AppState>();
  switch (item.type) {
    case ContentType.series:
      if (item.url.isEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => SeriesPage(series: item)),
        );
        break;
      }
      // "Devam edenler"den gelen tek bolum: dogrudan oynat.
      await _watch(context, app, item);
    case ContentType.movie:
      await _watch(context, app, item);
    case ContentType.live:
      if (app.section != ContentType.live) app.setSection(ContentType.live);
      app.play(item);
  }
}

Future<void> _watch(BuildContext context, AppState app, Channel item) async {
  final go = await askResume(context, key: item.key, name: item.name);
  if (go == null || !context.mounted) return;
  app.play(item, resume: go);
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const WatchPage()),
  );
}
