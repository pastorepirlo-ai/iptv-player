import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/item_info.dart';
import '../services/library_prefs.dart';
import '../state/app_state.dart';
import 'item_details.dart';
import 'watch_page.dart';

/// Filmin bilgi sayfasi: afis, yil, puan, konu, oyuncular. Film burada
/// oynamaya baslamaz; "Oynat" dugmesine basinca baslar.
class MoviePage extends StatefulWidget {
  const MoviePage({super.key, required this.movie});

  final Channel movie;

  @override
  State<MoviePage> createState() => _MoviePageState();
}

class _MoviePageState extends State<MoviePage> {
  late final Future<ItemInfo?> _info;

  @override
  void initState() {
    super.initState();
    _info = context.read<AppState>().movieInfo(widget.movie);
  }

  @override
  Widget build(BuildContext context) {
    final movie = widget.movie;
    return Scaffold(
      appBar: AppBar(
        title: Text(movie.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Consumer<AppState>(
            builder: (context, app, _) => IconButton(
              tooltip: 'Favori',
              icon: Icon(
                app.isFavorite(movie) ? Icons.favorite : Icons.favorite_border,
                color: app.isFavorite(movie) ? Colors.redAccent : null,
              ),
              onPressed: () => app.toggleFavorite(movie),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: FutureBuilder<ItemInfo?>(
                  future: _info,
                  builder: (context, snap) => SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: ItemDetails(
                        base: movie,
                        info: snap.data,
                        loading: snap.connectionState != ConnectionState.done,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Material(
            elevation: 8,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Consumer<AppState>(
                  builder: (context, app, _) {
                    final pos = app.savedPosition(movie.key);
                    final watched = app.isWatched(movie);
                    return Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.play_arrow),
                            label: Text(pos == null
                                ? 'Oynat'
                                : 'Oynat · kaldığın yer ${formatClock(pos)}'),
                            onPressed: () => startWatch(context, movie),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.outlined(
                          tooltip: watched
                              ? 'İzlendi işaretini kaldır'
                              : 'İzlendi olarak işaretle',
                          icon: Icon(watched
                              ? Icons.check_circle
                              : Icons.check_circle_outline),
                          color: watched ? Colors.greenAccent : null,
                          onPressed: () => app.toggleWatched(movie),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
