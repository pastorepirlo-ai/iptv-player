import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'watch_page.dart';

/// Bir dizinin sezon ve bolum listesi. Bolume dokununca oynatilir.
class SeriesPage extends StatefulWidget {
  const SeriesPage({super.key, required this.series});

  final Channel series;

  @override
  State<SeriesPage> createState() => _SeriesPageState();
}

class _SeriesPageState extends State<SeriesPage> {
  late final Future<List<Episode>> _future;
  int? _season;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().loadEpisodes(widget.series);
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
      body: FutureBuilder<List<Episode>>(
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
          final all = snap.data ?? const <Episode>[];
          if (all.isEmpty) {
            return const Center(child: Text('Bölüm bulunamadı'));
          }
          final seasons = all.map((e) => e.season).toSet().toList()..sort();
          final sel = seasons.contains(_season) ? _season! : seasons.first;
          final list = all.where((e) => e.season == sel).toList()
            ..sort((a, b) => a.number.compareTo(b.number));

          return Column(
            children: [
              if (series.plot != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(
                    series.plot!,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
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
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final e = list[i];
                    final sub = [e.duration, e.plot]
                        .where((s) => s != null && s.isNotEmpty)
                        .join(' · ');
                    return ListTile(
                      leading: CircleAvatar(child: Text('${e.number}')),
                      title: Text(e.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: sub.isEmpty
                          ? null
                          : Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.play_arrow),
                      onTap: () {
                        context.read<AppState>().playEpisodes(series, list, i);
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => WatchPage(series: series),
                          ),
                        );
                      },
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
