import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/live_cats.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'open_item.dart';

/// Yuklenmis tum kanal, film ve dizilerde ada gore arama.
void showGlobalSearch(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (_) => _GlobalSearchDialog(parent: context),
  );
}

class _GlobalSearchDialog extends StatefulWidget {
  const _GlobalSearchDialog({required this.parent});

  /// Pencere kapaninca da gecerli kalan ust sayfanin baglami.
  final BuildContext parent;

  @override
  State<_GlobalSearchDialog> createState() => _GlobalSearchDialogState();
}

class _GlobalSearchDialogState extends State<_GlobalSearchDialog> {
  String _q = '';

  String _kind(ContentType t) {
    switch (t) {
      case ContentType.live:
        return 'Canlı';
      case ContentType.movie:
        return 'Film';
      case ContentType.series:
        return 'Dizi';
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final results = _q.trim().length < 2 ? const <Channel>[] : app.searchAll(_q);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 560),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: 'Kanal, film veya dizi ara',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: const Color(0x14FFFFFF),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _q.trim().length < 2
                              ? 'En az 2 harf yaz'
                              : 'Sonuç bulunamadı',
                          style: const TextStyle(color: Colors.white54),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, i) {
                        final c = results[i];
                        final live = c.type == ContentType.live;
                        return ListTile(
                          leading: SizedBox(
                            width: live ? 44 : 36,
                            height: 48,
                            child: NetImage(
                              c.logo,
                              fit: live ? BoxFit.contain : BoxFit.cover,
                              icon: live ? Icons.tv : Icons.movie_outlined,
                              cacheWidth: 120,
                            ),
                          ),
                          title: Text(c.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${_kind(c.type)} · ${placeLabel(c)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            openItem(widget.parent, c);
                          },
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
