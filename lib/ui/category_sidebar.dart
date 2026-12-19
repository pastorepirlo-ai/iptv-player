import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'reorder_sheet.dart';

/// Ulke -> kategori listesi (sol panel ya da alttan acilan sayfa).
class CategorySidebar extends StatefulWidget {
  const CategorySidebar({super.key, this.onPicked});

  final VoidCallback? onPicked;

  @override
  State<CategorySidebar> createState() => _CategorySidebarState();
}

class _CategorySidebarState extends State<CategorySidebar> {
  String _q = '';

  void _pick(AppState app, String country, [String cat = kAll]) {
    app.select(country, cat);
    widget.onPicked?.call();
  }

  Widget _row({
    required BuildContext context,
    required String label,
    int? count,
    IconData? icon,
    required bool selected,
    required VoidCallback onTap,
    double indent = 0,
    Widget? trailingAction,
    VoidCallback? onMenu,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final tile = ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.only(left: 16 + indent, right: 14),
      selected: selected,
      selectedTileColor: scheme.primary.withAlpha(45),
      leading: icon == null ? null : Icon(icon, size: 20),
      horizontalTitleGap: 8,
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailingAction ??
          (count == null
              ? null
              : Text('$count',
                  style: const TextStyle(color: Colors.white54, fontSize: 12))),
      onTap: onTap,
      onLongPress: onMenu,
    );
    if (onMenu == null) return tile;
    // Windows'ta sag tik, telefonda uzun basma.
    return GestureDetector(onSecondaryTap: onMenu, child: tile);
  }

  Future<void> _confirmHide(
    BuildContext context,
    AppState app,
    String country,
    List<String> groups,
    String what,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gizlensin mi?'),
        content: Text(
          '$what\n\nBu kategori listelerde ve aramada görünmez. '
          'Geri getirmek için: Ayarlar → Genel → Gizli kategoriler.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Gizle'),
          ),
        ],
      ),
    );
    if (ok == true) await app.hideCategories(country, groups);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final q = _q.trim().toLowerCase();

    final nodes = <Widget>[];
    for (final n in app.tree) {
      final countryHit = q.isEmpty || n.name.toLowerCase().contains(q);
      final cats = [
        for (final e in n.cats)
          if (countryHit || e.name.toLowerCase().contains(q)) e,
      ];
      if (!countryHit && cats.isEmpty) continue;
      final here = app.country == n.name;
      nodes.add(
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey('${app.section.name}|${n.name}|${q.isEmpty}'),
            initiallyExpanded: here || q.isNotEmpty,
            tilePadding: const EdgeInsets.only(left: 16, right: 14),
            title: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () => _confirmHide(
                context,
                app,
                n.name,
                [for (final e in n.cats) e.name],
                '${n.name}: tüm kategoriler (${n.cats.length})',
              ),
              onSecondaryTap: () => _confirmHide(
                context,
                app,
                n.name,
                [for (final e in n.cats) e.name],
                '${n.name}: tüm kategoriler (${n.cats.length})',
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      n.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: here ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (n.count != null)
                    Text('${n.count}',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),
            children: [
              _row(
                context: context,
                label: 'Tümü',
                count: n.count,
                selected: here && app.category == kAll,
                indent: 12,
                onTap: () => _pick(app, n.name),
              ),
              for (final e in cats)
                _row(
                  context: context,
                  label: e.name,
                  count: e.count,
                  selected: here && app.category == e.name,
                  indent: 12,
                  onTap: () => _pick(app, n.name, e.name),
                  onMenu: () => _confirmHide(
                    context,
                    app,
                    n.name,
                    [e.name],
                    '${n.name} · ${e.name}',
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Kategori ara',
              prefixIcon: const Icon(Icons.search, size: 20),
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
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              if (!app.lazySection)
                _row(
                  context: context,
                  icon: Icons.apps,
                  label: 'Tümü',
                  count: app.sectionCount,
                  selected: app.country == kAll,
                  onTap: () => _pick(app, kAll),
                ),
              _row(
                context: context,
                icon: Icons.favorite_border,
                label: 'Favoriler',
                count: app.favoriteCount,
                selected: app.country == kFav,
                onTap: () => _pick(app, kFav),
                trailingAction: app.favoriteCount < 2
                    ? null
                    : IconButton(
                        tooltip: 'Sırala',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.swap_vert),
                        onPressed: () => showFavoritesReorder(context),
                      ),
              ),
              if (app.section != ContentType.live)
                _row(
                  context: context,
                  icon: Icons.play_circle_outline,
                  label: 'Devam edenler',
                  count: app.continueCount,
                  selected: app.country == kContinue,
                  onTap: () => _pick(app, kContinue),
                  trailingAction: app.continueCount == 0
                      ? null
                      : IconButton(
                          tooltip: 'Listeyi temizle',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: app.clearContinue,
                        ),
                ),
              _row(
                context: context,
                icon: Icons.history,
                label: 'Son izlenenler',
                count: app.recentCount,
                selected: app.country == kRecent,
                onTap: () => _pick(app, kRecent),
                trailingAction: app.recentCount == 0
                    ? null
                    : IconButton(
                        tooltip: 'Geçmişi temizle',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: app.clearRecents,
                      ),
              ),
              const Divider(height: 16),
              if (nodes.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    app.loading ? 'Yükleniyor…' : 'Kategori bulunamadı',
                    style: const TextStyle(color: Colors.white54),
                  ),
                ),
              ...nodes,
            ],
          ),
        ),
      ],
    );
  }
}
