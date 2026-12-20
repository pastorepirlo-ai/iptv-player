import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/item_info.dart';
import '../services/library_prefs.dart';
import '../state/app_state.dart';
import 'item_details.dart';
import 'resume_dialog.dart';
import 'watch_page.dart';

/// Bir dizinin bilgi sayfasi ve sezon/bolum listesi. Bolume dokununca yalnizca
/// secilir; oynatma alttaki "Oynat" dugmesiyle baslar.
class SeriesPage extends StatefulWidget {
  const SeriesPage({super.key, required this.series});

  final Channel series;

  @override
  State<SeriesPage> createState() => _SeriesPageState();
}

class _SeriesPageState extends State<SeriesPage> {
  late final Future<SeriesData> _future;
  int? _season;

  /// Secili bolumun adresi (bolum anahtari); secim yoksa null.
  String? _selected;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().loadSeries(widget.series);
  }

  Future<void> _play(List<Episode> list, int i, ItemInfo? info) async {
    final series = widget.series;
    final app = context.read<AppState>();
    final e = list[i];
    final go = await askResume(
      context,
      key: e.url,
      name: '${series.name} · ${e.title}',
    );
    if (go == null || !mounted) return;
    app.playEpisodes(series, list, i, resume: go);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WatchPage(series: series, seriesInfo: info),
      ),
    );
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
          final loading = snap.connectionState != ConnectionState.done;
          final data = snap.data;
          final all = data?.episodes ?? const <Episode>[];
          final info = data?.info;
          final seasons = all.map((e) => e.season).toSet().toList()..sort();
          final sel = seasons.isEmpty
              ? 0
              : (seasons.contains(_season) ? _season! : seasons.first);
          final list = all.where((e) => e.season == sel).toList()
            ..sort((a, b) => a.number.compareTo(b.number));
          final selIdx = _selected == null
              ? -1
              : list.indexWhere((e) => e.url == _selected);
          final plot = info?.plot ?? series.plot;

          return Column(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: CustomScrollView(
                      slivers: [
                        // Bilgi hemen gorunur; bolumler gelene kadar beklenmez.
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                            child: ItemDetails(
                              base: series,
                              info: info,
                              loading: loading,
                              showTitle: false,
                              maxPlotLines: 4,
                            ),
                          ),
                        ),
                        if (plot != null)
                          SliverToBoxAdapter(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () => showPlotDialog(
                                  context,
                                  series.name,
                                  [
                                    plot,
                                    if (info?.cast != null)
                                      '\nOyuncular: ${info!.cast}',
                                    if (info?.director != null)
                                      'Yönetmen: ${info!.director}',
                                  ].join('\n'),
                                ),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8),
                                  child: Text('Konunun tamamını oku'),
                                ),
                              ),
                            ),
                          ),
                        if (loading)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          )
                        else if (snap.hasError)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Bölümler alınamadı.\n'
                                '${context.read<AppState>().describeError(snap.error!)}',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        else if (all.isEmpty)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(child: Text('Bölüm bulunamadı')),
                            ),
                          )
                        else ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: DropdownButton<int>(
                                isExpanded: true,
                                value: sel,
                                items: [
                                  for (final s in seasons)
                                    DropdownMenuItem(
                                        value: s, child: Text('Sezon $s')),
                                ],
                                onChanged: (v) => setState(() {
                                  _season = v;
                                  _selected = null;
                                }),
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Consumer<AppState>(
                              builder: (context, app, _) {
                                final done = list
                                    .where((e) => app.isWatchedKey(e.url))
                                    .length;
                                final allDone = done == list.length;
                                return Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '$done/${list.length} bölüm izlendi',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.white54),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => app.setWatchedKeys(
                                            [for (final e in list) e.url],
                                            !allDone),
                                        child: Text(allDone
                                            ? 'İzlendi işaretini kaldır'
                                            : 'Sezonu izlendi işaretle'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                          SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, i) => _episodeTile(context, list, i),
                              childCount: list.length,
                            ),
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 12)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (!loading && !snap.hasError && all.isNotEmpty)
                _playBar(context, sel, list, selIdx, info),
            ],
          );
        },
      ),
    );
  }

  Widget _episodeTile(BuildContext context, List<Episode> list, int i) {
    final e = list[i];
    final sub = [durationText(e.duration), e.plot]
        .where((s) => s != null && s.isNotEmpty)
        .join(' · ');
    final hasPlot = e.plot != null && e.plot!.isNotEmpty;
    return Selector<AppState, bool>(
      selector: (_, a) => a.isWatchedKey(e.url),
      builder: (context, watched, _) => ListTile(
        selected: e.url == _selected,
        selectedTileColor: Colors.white10,
        leading: CircleAvatar(
          backgroundColor: watched ? Colors.green.shade700 : null,
          child: watched
              ? const Icon(Icons.check, size: 20)
              : Text('${e.number}'),
        ),
        title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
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
                onPressed: () => showPlotDialog(context, e.title, e.plot!),
              ),
            IconButton(
              tooltip:
                  watched ? 'İzlendi işaretini kaldır' : 'İzlendi olarak işaretle',
              icon: Icon(
                  watched ? Icons.check_circle : Icons.check_circle_outline),
              color: watched ? Colors.greenAccent : null,
              onPressed: () =>
                  context.read<AppState>().setWatchedKeys([e.url], !watched),
            ),
          ],
        ),
        // Dokunmak yalnizca secer; oynatma "Oynat" dugmesiyle baslar.
        onTap: () => setState(() => _selected = e.url),
      ),
    );
  }

  Widget _playBar(
    BuildContext context,
    int season,
    List<Episode> list,
    int selIdx,
    ItemInfo? info,
  ) {
    final chosen = selIdx >= 0 ? list[selIdx] : null;
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Consumer<AppState>(
            builder: (context, app, _) {
              final pos = chosen == null ? null : app.savedPosition(chosen.url);
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          chosen?.title ?? 'Oynatmak için bir bölüm seç',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (chosen != null)
                          Text(
                            [
                              'Sezon $season · Bölüm ${chosen.number}',
                              if (pos != null) 'kaldığın yer ${formatClock(pos)}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white54),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Oynat'),
                    onPressed:
                        chosen == null ? null : () => _play(list, selIdx, info),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
