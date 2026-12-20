import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/sorting.dart';
import '../services/url_guard.dart';
import '../state/app_state.dart';
import 'category_sidebar.dart';

const trMonthsLong = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

const trMonthsShort = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

const trDays = [
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar',
];

/// "19 Ara Cumartesi"
String dateLabel(DateTime l) =>
    '${l.day} ${trMonthsShort[l.month - 1]} ${trDays[l.weekday - 1]}';

/// Afis / logo. Yuklenemezse bos bir kutu gosterir.
class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.icon = Icons.movie_outlined,
    this.cacheWidth = 300,
  });

  final String? url;
  final BoxFit fit;
  final IconData icon;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: const Color(0xFF151D36),
      child: Center(child: Icon(icon, color: Colors.white24, size: 30)),
    );
    final u = url;
    if (u == null || u.isEmpty) return fallback;
    // Yalnizca http(s); internetteki bir liste yerel agdaki cihazlara istek
    // actiramaz (gorseller otomatik yuklendigi icin tiklama gerekmez).
    final local = context.read<AppState>().allowLocalMedia;
    if (!checkWebUrl(u, allowLocal: local).ok) return fallback;
    return Image.network(
      u,
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      errorBuilder: (context, error, stack) => fallback,
    );
  }
}

/// Canli TV / Filmler / Diziler sekmeleri.
class SectionTabs extends StatelessWidget {
  const SectionTabs({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    const items = <(ContentType, String, IconData)>[
      (ContentType.live, 'Canlı TV', Icons.live_tv),
      (ContentType.movie, 'Filmler', Icons.movie_outlined),
      (ContentType.series, 'Diziler', Icons.video_library_outlined),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final it in items)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _Pill(
              label: it.$2,
              icon: compact ? null : it.$3,
              selected: app.section == it.$1,
              onTap: () => app.setSection(it.$1),
            ),
          ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primary : const Color(0x14FFFFFF),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: selected ? scheme.onPrimary : null),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: selected ? scheme.onPrimary : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SearchBox extends StatefulWidget {
  const SearchBox({super.key});

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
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
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: _c.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () {
                  _c.clear();
                  app.setQuery('');
                  setState(() {});
                },
              ),
        filled: true,
        fillColor: const Color(0x14FFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

/// Kenar cubugu gorunmeyen dar ekranlarda kategori panelini acar.
class FilterButton extends StatelessWidget {
  const FilterButton({super.key});

  @override
  Widget build(BuildContext context) {
    final label = context.select<AppState, String>((a) => a.headline);
    return FilledButton.tonalIcon(
      icon: const Icon(Icons.tune, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      onPressed: () => showCategorySheet(context),
    );
  }
}

void showCategorySheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.85,
      child: CategorySidebar(onPicked: () => Navigator.of(ctx).pop()),
    ),
  );
}

class SortButton extends StatelessWidget {
  const SortButton({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopupMenuButton<SortMode>(
      tooltip: 'Sırala',
      initialValue: app.sort,
      onSelected: app.setSort,
      itemBuilder: (context) => [
        for (final m in kSortMenu)
          PopupMenuItem(value: m, child: Text(sortLabel(m))),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sort, size: 20),
            const SizedBox(width: 6),
            Text(sortLabel(app.sort), style: const TextStyle(fontSize: 13)),
            const Icon(Icons.arrow_drop_down, size: 20),
          ],
        ),
      ),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final msg = app.error;
    if (msg == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.errorContainer,
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(msg, style: TextStyle(color: scheme.onErrorContainer)),
          ),
          TextButton(
            onPressed: app.loading ? null : app.refresh,
            child: const Text('Tekrar dene'),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: app.clearError,
          ),
        ],
      ),
    );
  }
}
