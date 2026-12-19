import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/item_info.dart';
import '../state/app_state.dart';
import 'item_details.dart';
import 'resume_dialog.dart';
import 'watch_page.dart';

/// Bir dizinin sezon ve bolum listesi. Bolume dokununca oynatilir.
class SeriesPage extends StatefulWidget {
  const SeriesPage({super.key, required this.series});

  final Channel series;

  @override
  State<SeriesPage> createState() => _SeriesPageState();
}

class _SeriesPageState extends State<SeriesPage> {
  late final Future<SeriesData> _future;
  int? _season;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().loadSeries(widget.series);
  }

  @override
  Widget build(BuildContext context) {
    final series = widget.series;
    return Scaffold(
      appBar: AppBar(
        title: Text(series.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Consumer<AppState>(
            builder: (context, app, _) => IconButton(
              tooltip: 'Favori',
              icon: Icon(
                app.isFavorite(series) ? Icons.favorite : Icons.favorite_border,
                color: app.isFavorite(series) ? Colors.redAccent : null,
              ),
              onPressed: () => app.toggleFavorite(series),
            ),
          ),
        ],
      ),
      body: FutureBuilder<SeriesData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Bölümler alınamadı.\n'
                  '${context.read<AppState>().describeError(snap.error!)}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final data = snap.data;
          final all = data?.episodes ?? const <Episode>[];
          final info = data?.info;
          if (all.isEmpty) {
            return const Center(child: Text('Bölüm bulunamadı'));
          }
          final seasons = all.map((e) => e.season).toSet().toList()..sort();
          final sel = seasons.contains(_season) ? _season! : seasons.first;
          final list = all.where((e) => e.season == sel).toList()
            ..sort((a, b) => a.number.compareTo(b.number));

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ItemDetails(
                  base: series,
                  info: info,
                  showTitle: false,
                  maxPlotLines: 4,
                ),
              ),
              if ((info?.plot ?? series.plot) != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => showPlotDialog(
                      context,
                      series.name,
                      [
                        info?.plot ?? series.plot!,
                        if (info?.cast != null) '\nOyuncular: ${info!.cast}',
                        if (info?.director != null) 'Yönetmen: ${info!.director}',
                      ].join('\n'),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('Konunun tamamını oku'),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<int>(
                  isExpanded: true,
                  value: sel,
                  items: [
                    for (final s in seasons)
                      DropdownMenuItem(value: s, child: Text('Sezon $s')),
                  ],
                  onChanged: (v) => setState(() => _season = v),
                ),
              ),
              Consumer<AppState>(
                builder: (context, app, _) {
                  final done = list.where((e) => app.isWatchedKey(e.url)).length;
                  final allDone = done == list.length;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$done/${list.length} bölüm izlendi',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white54),
                          ),
                        ),
                        TextButton(
                          onPressed: () => app.setWatchedKeys(
                              [for (final e in list) e.url], !allDone),
                          child: Text(allDone
                              ? 'İzlendi işaretini kaldır'
                              : 'Sezonu izlendi işaretle'),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final e = list[i];
                    final sub = [e.duration, e.plot]
                        .where((s) => s != null && s.isNotEmpty)
                        .join(' · ');
                    final hasPlot = e.plot != null && e.plot!.isNotEmpty;
                    return Selector<AppState, bool>(
                      selector: (_, a) => a.isWatchedKey(e.url),
                      builder: (context, watched, _) => ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            watched ? Colors.green.shade700 : null,
                        child: watched
                            ? const Icon(Icons.check, size: 20)
                            : Text('${e.number}'),
                      ),
                      title: Text(e.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: sub.isEmpty
                          ? null
                          : Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasPlot)
                            IconButton(
                              tooltip: 'Bölümün konusu',
                              icon: const Icon(Icons.info_outline),
                              onPressed: () =>
                                  showPlotDialog(context, e.title, e.plot!),
                            ),
                          IconButton(
                            tooltip: watched
                                ? 'İzlendi işaretini kaldır'
                                : 'İzlendi olarak işaretle',
                            icon: Icon(watched
                                ? Icons.check_circle
                                : Icons.check_circle_outline),
                            color: watched ? Colors.greenAccent : null,
                            onPressed: () => context
                                .read<AppState>()
                                .setWatchedKeys([e.url], !watched),
                          ),
                          const Icon(Icons.play_arrow),
                        ],
                      ),
                      onTap: () async {
                        final app = context.read<AppState>();
                        final go = await askResume(
                          context,
                          key: e.url,
                          name: '${series.name} · ${e.title}',
                        );
                        if (go == null || !context.mounted) return;
                        app.playEpisodes(series, list, i, resume: go);
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                WatchPage(series: series, seriesInfo: info),
                          ),
                        );
                      },
                    ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
