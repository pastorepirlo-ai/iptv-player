import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/refresh_policy.dart';
import '../state/app_state.dart';
import 'channel_panel.dart' show hm;
import 'common.dart';
import 'global_search.dart';
import 'info_panel.dart';
import 'player_view.dart';

/// Genis ekranda canli TV: ustte oynatici + bilgi paneli, altta yayin akisi.
class LiveWorkspace extends StatefulWidget {
  const LiveWorkspace({super.key});

  @override
  State<LiveWorkspace> createState() => _LiveWorkspaceState();
}

class _LiveWorkspaceState extends State<LiveWorkspace> {
  double _split = 0.42;
  int _hours = 8;
  int _shift = 0; // saat cinsinden kaydirma
  bool _fullEpg = false;

  DateTime get _winStart {
    final n = DateTime.now();
    final base = DateTime(n.year, n.month, n.day, n.hour)
        .subtract(const Duration(hours: 1))
        .add(Duration(hours: _shift));
    return base.toUtc();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final start = _winStart;
    return LayoutBuilder(
      builder: (context, c) {
        final maxTop = math.max(160.0, c.maxHeight - 220.0);
        final top = (c.maxHeight * _split).clamp(160.0, maxTop).toDouble();
        return Column(
          children: [
            if (!_fullEpg) ...[
              SizedBox(height: top, child: const _TopArea()),
              _Splitter(
                onDrag: (dy) => setState(() {
                  _split = (_split + dy / c.maxHeight).clamp(0.2, 0.7).toDouble();
                }),
              ),
            ],
            _EpgToolbar(
              hours: _hours,
              start: start,
              fullEpg: _fullEpg,
              onHours: (h) => setState(() => _hours = h),
              onShift: (d) => setState(() => _shift += d),
              onNow: () => setState(() => _shift = 0),
              onFull: () => setState(() => _fullEpg = !_fullEpg),
            ),
            const ErrorBanner(),
            Expanded(
              child: EpgGrid(items: app.visible, start: start, hours: _hours),
            ),
          ],
        );
      },
    );
  }
}

class _TopArea extends StatelessWidget {
  const _TopArea();

  @override
  Widget build(BuildContext context) {
    final hasCurrent =
        context.select<AppState, bool>((a) => a.current != null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: hasCurrent ? const PlayerView() : const _NothingPlaying(),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(flex: 4, child: LiveInfoPanel()),
        ],
      ),
    );
  }
}

class _NothingPlaying extends StatelessWidget {
  const _NothingPlaying();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF0E1426),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Hiçbir şey oynatılmıyor',
                style: TextStyle(fontWeight: FontWeight.w700)),
            SizedBox(height: 6),
            Text('Kanal listesinde bir kanala tıklayarak seçim yapın.',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _Splitter extends StatelessWidget {
  const _Splitter({required this.onDrag});

  final void Function(double dy) onDrag;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => onDrag(d.delta.dy),
        child: SizedBox(
          height: 16,
          child: Center(
            child: Container(
              width: 64,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EpgToolbar extends StatelessWidget {
  const _EpgToolbar({
    required this.hours,
    required this.start,
    required this.fullEpg,
    required this.onHours,
    required this.onShift,
    required this.onNow,
    required this.onFull,
  });

  final int hours;
  final DateTime start;
  final bool fullEpg;
  final ValueChanged<int> onHours;
  final ValueChanged<int> onShift;
  final VoidCallback onNow;
  final VoidCallback onFull;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final date = dateLabel(start.toLocal());
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.search, size: 18),
            label: const Text('Küresel Arama'),
            onPressed: () => showGlobalSearch(context),
          ),
          IconButton(
            tooltip: refreshTooltip(app.listUpdatedAt, DateTime.now()),
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: app.refresh,
          ),
          TextButton.icon(
            icon: Icon(fullEpg ? Icons.fullscreen_exit : Icons.fullscreen,
                size: 18),
            label: Text(fullEpg ? 'Küçült' : 'Tam ekran EPG'),
            onPressed: onFull,
          ),
          const SizedBox(width: 8),
          const Text('Saatler', style: TextStyle(color: Colors.white54)),
          const SizedBox(width: 8),
          DropdownButton<int>(
            value: hours,
            underline: const SizedBox.shrink(),
            items: [
              for (final h in const [4, 6, 8, 12, 24])
                DropdownMenuItem(value: h, child: Text('${h}sa')),
            ],
            onChanged: (v) {
              if (v != null) onHours(v);
            },
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 220,
            height: 40,
            child: const SearchBox(),
          ),
          const SizedBox(width: 24),
          const Icon(Icons.calendar_today, size: 16, color: Colors.white54),
          const SizedBox(width: 6),
          Text(date, style: const TextStyle(color: Colors.white70)),
          IconButton(
            tooltip: 'Geri',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onShift(-hours),
          ),
          FilledButton.tonal(onPressed: onNow, child: const Text('Şimdi')),
          IconButton(
            tooltip: 'İleri',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => onShift(hours),
          ),
        ],
      ),
    );
  }
}

/// Kanallar (solda) x zaman (sagda) yayin akisi tablosu.
class EpgGrid extends StatelessWidget {
  const EpgGrid({
    super.key,
    required this.items,
    required this.start,
    required this.hours,
  });

  final List<Channel> items;
  final DateTime start;
  final int hours;

  static const double nameW = 250;
  static const double rowH = 56;
  static const double headH = 30;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.loading && app.channels.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return Center(
        child: Text(app.emptyMessage,
            style: const TextStyle(color: Colors.white54)),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final tlW = math.max(120.0, c.maxWidth - nameW);
        final ppm = tlW / (hours * 60);
        final now = DateTime.now().toUtc();
        final nowX = now.difference(start).inSeconds / 60 * ppm;
        final showNow = nowX >= 0 && nowX <= tlW;
        return Stack(
          children: [
            Column(
              children: [
                SizedBox(
                  height: headH,
                  child: Row(
                    children: [
                      const SizedBox(
                        width: nameW,
                        child: Padding(
                          padding: EdgeInsets.only(left: 14),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Kanallar',
                                style: TextStyle(
                                    color: Colors.white54, fontSize: 12)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            for (var h = 0; h < hours; h++)
                              // "Simdi" etiketi saat yazisinin ustune binmesin.
                              if (!(showNow &&
                                  h * 60 * ppm + 6 < nowX + 26 &&
                                  h * 60 * ppm + 6 + 40 > nowX - 26))
                                Positioned(
                                  left: h * 60 * ppm + 6,
                                  top: 8,
                                  child: Text(
                                    hm(start.add(Duration(hours: h))),
                                    style: const TextStyle(
                                        color: Colors.white54, fontSize: 12),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: items.length,
                    itemExtent: rowH,
                    itemBuilder: (context, i) => _EpgRow(
                      channel: items[i],
                      start: start,
                      hours: hours,
                      ppm: ppm,
                    ),
                  ),
                ),
              ],
            ),
            if (showNow) ...[
              Positioned(
                left: nameW + nowX - 1,
                top: headH - 4,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(width: 2, color: scheme.primary),
                ),
              ),
              Positioned(
                left: nameW + nowX - 22,
                top: 2,
                child: IgnorePointer(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      hm(now),
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _EpgRow extends StatelessWidget {
  const _EpgRow({
    required this.channel,
    required this.start,
    required this.hours,
    required this.ppm,
  });

  final Channel channel;
  final DateTime start;
  final int hours;
  final double ppm;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final progs = app.programmesFor(channel);
    final selected = app.current?.url == channel.url;
    final fav = app.isFavorite(channel);
    final now = DateTime.now().toUtc();
    final end = start.add(Duration(hours: hours));

    final blocks = <Widget>[];
    for (final p in progs) {
      final s = p.start.isBefore(start) ? start : p.start;
      final e = p.stop.isAfter(end) ? end : p.stop;
      if (!e.isAfter(s)) continue;
      final left = s.difference(start).inSeconds / 60 * ppm;
      final w = e.difference(s).inSeconds / 60 * ppm - 2;
      if (w < 4) continue;
      final isNow = !p.start.isAfter(now) && p.stop.isAfter(now);
      blocks.add(
        Positioned(
          left: left,
          top: 5,
          bottom: 5,
          width: w,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: isNow
                  ? scheme.primary.withAlpha(60)
                  : const Color(0x12FFFFFF),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  p.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
                if (w > 90)
                  Text(
                    '${hm(p.start)} - ${hm(p.stop)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 10, color: Colors.white54),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (blocks.isEmpty) {
      blocks.add(
        const Positioned(
          left: 10,
          top: 0,
          bottom: 0,
          child: Center(
            child: Text('Program bilgisi yok',
                style: TextStyle(fontSize: 11, color: Colors.white30)),
          ),
        ),
      );
    }

    return Material(
      color: selected ? scheme.primary.withAlpha(35) : Colors.transparent,
      child: InkWell(
        onTap: () => app.play(channel),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0x14FFFFFF))),
          ),
          child: Row(
            children: [
              SizedBox(
                width: EpgGrid.nameW,
                child: Padding(
                  padding: const EdgeInsets.only(left: 10, right: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: NetImage(channel.logo,
                            fit: BoxFit.contain,
                            icon: Icons.tv,
                            cacheWidth: 120),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          channel.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        tooltip: 'Favori',
                        color: fav ? Colors.redAccent : Colors.white54,
                        icon: Icon(fav ? Icons.favorite : Icons.favorite_border),
                        onPressed: () => app.toggleFavorite(channel),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: ClipRect(child: Stack(children: blocks))),
            ],
          ),
        ),
      ),
    );
  }
}
