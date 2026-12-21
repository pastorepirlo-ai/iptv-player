import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/live_cats.dart';
import '../services/text_fold.dart';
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

  Widget _favoritesRow(BuildContext context, AppState app) =>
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
    );

  Widget _recentRow(BuildContext context, AppState app) =>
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
    );

  Future<void> _confirmHideProvider(
    BuildContext context,
    AppState app,
    LiveCat cat,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gizlensin mi?'),
        content: Text(
          '${cat.name}\n\nBu kategori listelerde ve aramada görünmez. '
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
    if (ok == true) await app.hideProviderCategory(cat.name);
  }

  Widget _searchField() => Padding(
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
      );

  Widget _continueRow(BuildContext context, AppState app) => _row(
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
      );

  /// Canli TV, Xtream film ve dizi: saglayicinin kategorileri, kendi sirasi ve
  /// tam adlariyla tek duz liste (ulkeye gore yeniden gruplanmaz).
  Widget _buildFlat(BuildContext context, AppState app) {
    final live = app.section == ContentType.live;
    final q = searchFold(_q.trim());
    final cats = [
      for (final e in app.liveCats)
        if (q.isEmpty || searchFold(e.name).contains(q)) e,
    ];
    final fixed = <Widget>[
      _favoritesRow(context, app),
      if (!live) _continueRow(context, app),
      _recentRow(context, app),
      const Divider(height: 16),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 14, 4),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Kategoriler',
                style: TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ),
            if (app.countingCats)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
              ),
            Text(
              '${app.liveCats.length}',
              style: const TextStyle(fontSize: 12, color: Colors.white54),
            ),
          ],
        ),
      ),
      if (live)
        _row(
          context: context,
          icon: Icons.apps,
          label: 'Tüm kanallar',
          count: app.sectionCount,
          selected: app.country == kAll,
          onTap: () => _pick(app, kAll),
        )
      else if (app.lazySection)
        // Butun kategoriler arka planda 3'er 3'er yuklenir (yuz binlerce kayit
        // tek istekle alinmaz); yuklendikce liste dolar.
        _row(
          context: context,
          icon: Icons.apps,
          label: app.section == ContentType.movie ? 'Tüm filmler' : 'Tüm diziler',
          count: app.allLazyCount,
          selected: app.allLazySelected,
          onTap: () => _pick(app, kCats, kAllLazy),
        ),
    ];
    final empty = cats.isEmpty;
    return Column(
      children: [
        _searchField(),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: fixed.length + (empty ? 1 : cats.length),
            itemBuilder: (context, i) {
              if (i < fixed.length) return fixed[i];
              if (empty) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    app.loading ? 'Yükleniyor…' : 'Kategori bulunamadı',
                    style: const TextStyle(color: Colors.white54),
                  ),
                );
              }
              final e = cats[i - fixed.length];
              return _row(
                context: context,
                label: e.name,
                count: e.count,
                selected: app.country == kCats && app.category == e.key,
                onTap: () => _pick(app, kCats, e.key),
                onMenu: () => _confirmHideProvider(context, app, e),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.section == ContentType.live || app.lazySection) {
      return _buildFlat(context, app);
    }
    final q = searchFold(_q.trim());

    final nodes = <Widget>[];
    for (final n in app.tree) {
      final countryHit = q.isEmpty || searchFold(n.name).contains(q);
      final cats = [
        for (final e in n.cats)
          if (countryHit || searchFold(e.name).contains(q)) e,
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
              _favoritesRow(context, app),
              _continueRow(context, app),
              _recentRow(context, app),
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
