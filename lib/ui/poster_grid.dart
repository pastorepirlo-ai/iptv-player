import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'open_item.dart';

/// Film ve diziler icin afis izgarasi.
class PosterGrid extends StatelessWidget {
  const PosterGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final items = app.visible;
    if ((app.catLoading || app.loading) && items.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Yükleniyor…', style: TextStyle(color: Colors.white54)),
          ],
        ),
      );
    }
    if (items.isEmpty) {
      return Center(
        child: Text(
          app.emptyMessage,
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }
    return Column(
      children: [
        if (app.catLoading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              childAspectRatio: 0.52,
              crossAxisSpacing: 10,
              mainAxisSpacing: 12,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => _PosterCard(items[i]),
          ),
        ),
      ],
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard(this.item);

  final Channel item;

  @override
  Widget build(BuildContext context) {
    final fav = context.select<AppState, bool>((a) => a.isFavorite(item));
    final isMovie = item.type == ContentType.movie;
    final watched = context
        .select<AppState, bool>((a) => isMovie && a.isWatched(item));
    final inProgress =
        context.select<AppState, bool>((a) => a.isInProgress(item));
    final rating = double.tryParse((item.rating ?? '').trim()) ?? 0;
    final sub = [item.year, item.country]
        .where((s) => s != null && s.isNotEmpty && s != 'Diğer')
        .join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => openItem(context, item),
      // Filmde uzun basma: izlendi isaretini koyar / kaldirir.
      onLongPress: isMovie
          ? () => context.read<AppState>().toggleWatched(item)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  NetImage(item.logo),
                  if (rating > 0)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star,
                                size: 12, color: Colors.amber),
                            const SizedBox(width: 3),
                            Text(
                              rating.toStringAsFixed(1),
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (inProgress)
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'DEVAM EDİYOR',
                          style: TextStyle(
                              fontSize: 9.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    )
                  else if (watched)
                    const Positioned(
                      left: 6,
                      bottom: 6,
                      child: Icon(Icons.check_circle,
                          size: 22, color: Colors.greenAccent),
                    ),
                  Positioned(
                    right: 2,
                    top: 2,
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 20,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black45,
                      ),
                      color: fav ? Colors.redAccent : Colors.white,
                      icon: Icon(fav ? Icons.favorite : Icons.favorite_border),
                      onPressed: () =>
                          context.read<AppState>().toggleFavorite(item),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          if (sub.isNotEmpty)
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
        ],
      ),
    );
  }
}
