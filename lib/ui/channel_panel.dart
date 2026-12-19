import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'series_page.dart';

String hm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// Sol panel: bolum (Canli TV / Filmler / Diziler) -> ulke -> kategori -> liste.
class ChannelPanel extends StatelessWidget {
  const ChannelPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<ContentType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ContentType.live, label: Text('Canlı TV')),
                ButtonSegment(value: ContentType.movie, label: Text('Filmler')),
                ButtonSegment(value: ContentType.series, label: Text('Diziler')),
              ],
              selected: {app.section},
              onSelectionChanged: (s) => app.setSection(s.first),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: _SearchField(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(child: _CountryDropdown(app: app)),
              if (app.country != kFav) ...[
                const SizedBox(width: 8),
                Expanded(child: _CategoryDropdown(app: app)),
              ],
            ],
          ),
        ),
        if (app.error != null)
          Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.errorContainer,
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    app.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: app.loading ? null : app.refresh,
                  child: const Text('Tekrar dene'),
                ),
              ],
            ),
          ),
        Expanded(child: _list(context, app)),
      ],
    );
  }

  Widget _list(BuildContext context, AppState app) {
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
        Theme.of(context).colorScheme.primaryContainer.withAlpha(90);
    return ListView.builder(
      itemCount: items.length,
      itemExtent: 64,
      itemBuilder: (context, i) {
        final c = items[i];
        final live = c.type == ContentType.live;
        final now = live ? app.nowOf(c) : null;
        final selected = live && app.current?.url == c.url;
        final subtitle = live
            ? (now?.title ?? c.group)
            : [c.year, c.rating, c.group]
                .where((s) => s != null && s.isNotEmpty && s != '0')
                .join(' · ');
        return ListTile(
          selected: selected,
          selectedTileColor: selectedColor,
          leading: _Logo(c.logo, poster: !live),
          title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: IconButton(
            tooltip: 'Favori',
            icon: Icon(app.isFavorite(c) ? Icons.star : Icons.star_border),
            onPressed: () => app.toggleFavorite(c),
          ),
          onTap: () {
            if (c.type == ContentType.series) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => SeriesPage(series: c)),
              );
            } else {
              app.play(c);
            }
          },
        );
      },
    );
  }
}

class _CountryDropdown extends StatelessWidget {
  const _CountryDropdown({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String>(
      isExpanded: true,
      value: app.country,
      items: [
        DropdownMenuItem(
          value: kAll,
          child: Text('Tüm ülkeler (${app.sectionCount})',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        DropdownMenuItem(
          value: kFav,
          child: Text('★ Favoriler (${app.favoriteCount})',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        for (final e in app.countryList)
          DropdownMenuItem(
            value: e.name,
            child: Text('${e.name} (${e.count})',
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) app.setCountry(v);
      },
    );
  }
}

class _CategoryDropdown extends StatelessWidget {
  const _CategoryDropdown({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String>(
      isExpanded: true,
      value: app.category,
      items: [
        const DropdownMenuItem(
          value: kAll,
          child: Text('Tüm kategoriler',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        for (final e in app.categoryList)
          DropdownMenuItem(
            value: e.name,
            child: Text('${e.name} (${e.count})',
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) app.setCategory(v);
      },
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField();

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: context.read<AppState>().query);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return TextField(
      controller: _c,
      onChanged: (v) {
        app.setQuery(v);
        setState(() {});
      },
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Ara',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _c.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _c.clear();
                  app.setQuery('');
                  setState(() {});
                },
              ),
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo(this.url, {this.poster = false});

  final String? url;
  final bool poster;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(poster ? Icons.movie_outlined : Icons.tv,
        size: 28, color: Colors.white54);
    final u = url;
    final w = poster ? 40.0 : 44.0;
    final h = poster ? 56.0 : 44.0;
    return SizedBox(
      width: w,
      height: h,
      child: (u == null || u.isEmpty)
          ? fallback
          : ClipRRect(
              borderRadius: BorderRadius.circular(poster ? 4 : 0),
              child: Image.network(
                u,
                fit: poster ? BoxFit.cover : BoxFit.contain,
                cacheWidth: 120,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) => fallback,
              ),
            ),
    );
  }
}
