import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/live_cats.dart';
import '../state/app_state.dart';
import 'common.dart';

/// Favorileri surukleyerek siralama penceresi.
void showFavoritesReorder(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const _ReorderSheet(),
  );
}

class _ReorderSheet extends StatelessWidget {
  const _ReorderSheet();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final items = app.sectionFavorites;
    final height = MediaQuery.of(context).size.height * 0.7;
    return SafeArea(
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Favorileri sırala',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            const Text(
              'Sürükleyerek sırayı değiştir.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ReorderableListView.builder(
                itemCount: items.length,
                onReorder: app.reorderFavorites,
                itemBuilder: (context, i) {
                  final c = items[i];
                  return ListTile(
                    key: ValueKey(c.key),
                    leading: SizedBox(
                      width: 40,
                      height: 40,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: NetImage(c.logo, cacheWidth: 80),
                      ),
                    ),
                    title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      groupLabel(c),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
