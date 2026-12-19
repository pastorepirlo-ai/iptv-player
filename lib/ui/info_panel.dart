import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/live_cats.dart';
import '../state/app_state.dart';
import 'channel_panel.dart' show hm;
import 'common.dart';

/// Canli TV'de oynatilan kanalin bilgisi ve yayin akisi.
class LiveInfoPanel extends StatefulWidget {
  const LiveInfoPanel({super.key});

  @override
  State<LiveInfoPanel> createState() => _LiveInfoPanelState();
}

class _LiveInfoPanelState extends State<LiveInfoPanel> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final ch = app.current;
    if (ch == null) {
      return const Center(
        child: Text('İzlemek için bir kanal seç',
            style: TextStyle(color: Colors.white54)),
      );
    }
    final now = app.nowOf(ch);
    final schedule = app.scheduleOf(ch);
    final upcoming = schedule.skip(now != null ? 1 : 0).toList();
    final shown = _all ? upcoming : upcoming.take(4).toList();
    final scheme = Theme.of(context).colorScheme;
    final utc = DateTime.now().toUtc();

    var progress = 0.0;
    var left = 0;
    if (now != null) {
      final total = now.stop.difference(now.start).inSeconds;
      if (total > 0) {
        progress = (utc.difference(now.start).inSeconds / total)
            .clamp(0.0, 1.0)
            .toDouble();
      }
      left = now.stop.difference(utc).inMinutes;
    }
    final today = DateTime.now();
    final dayText =
        '${today.day} ${trMonthsShort[today.month - 1].toUpperCase()} ${today.year}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        Row(
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: NetImage(ch.logo,
                  fit: BoxFit.contain, icon: Icons.tv, cacheWidth: 120),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ch.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    placeLabel(ch),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Favori',
              icon: Icon(
                app.isFavorite(ch) ? Icons.favorite : Icons.favorite_border,
                color: app.isFavorite(ch) ? Colors.redAccent : null,
              ),
              onPressed: () => app.toggleFavorite(ch),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (now != null) ...[
          Text(
            'ŞİMDİ OYNATILIYOR',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(now.title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('${hm(now.start)} – ${hm(now.stop)}',
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              const Spacer(),
              Text('$left dk kaldı',
                  style: TextStyle(
                      color: scheme.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: progress, minHeight: 4),
          if (now.desc != null && now.desc!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(now.desc!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70)),
          ],
        ] else
          const Text('Bu kanal için program bilgisi yok',
              style: TextStyle(color: Colors.white54)),
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'SIRADAKİ · $dayText · ${ch.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 11,
                letterSpacing: 1.0,
                fontWeight: FontWeight.w700,
                color: Colors.white54),
          ),
          const SizedBox(height: 6),
          for (final p in shown)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(hm(p.start),
                        style: const TextStyle(color: Colors.white54)),
                  ),
                  Expanded(
                    child: Text(p.title,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
          if (upcoming.length > 4)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _all = !_all),
                child: Text(_all
                    ? 'Daha az göster'
                    : 'Tüm programı göster · ${upcoming.length - 4} daha'),
              ),
            ),
        ],
      ],
    );
  }
}
