import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/live_cats.dart';
import '../state/app_state.dart';
import 'common.dart';

String hm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// Canli kanal listesi (secili ulke/kategori icin).
class LiveList extends StatelessWidget {
  const LiveList({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.loading && app.channels.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Liste yükleniyor…', style: TextStyle(color: Colors.white54)),
          ],
        ),
      );
    }
    final items = app.visible;
    if (items.isEmpty) {
      return Center(
        child: Text(
          app.emptyMessage,
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }
    final selectedColor =
        Theme.of(context).colorScheme.primary.withAlpha(45);
    return ListView.builder(
      itemCount: items.length,
      itemExtent: 64,
      itemBuilder: (context, i) {
        final c = items[i];
        final now = app.nowOf(c);
        final selected = app.current?.url == c.url;
        return ListTile(
          selected: selected,
          selectedTileColor: selectedColor,
          leading: SizedBox(
            width: 44,
            height: 44,
            child: NetImage(
              c.logo,
              fit: BoxFit.contain,
              icon: Icons.tv,
              cacheWidth: 120,
            ),
          ),
          title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            now?.title ?? groupLabel(c),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: 'Favori',
            icon: Icon(
              app.isFavorite(c) ? Icons.favorite : Icons.favorite_border,
              color: app.isFavorite(c) ? Colors.redAccent : null,
              size: 20,
            ),
            onPressed: () => app.toggleFavorite(c),
          ),
          onTap: () => app.play(c),
        );
      },
    );
  }
}
