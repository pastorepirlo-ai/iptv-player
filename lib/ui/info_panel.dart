import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'channel_panel.dart' show hm;
import 'common.dart';

/// Canli TV'de oynatilan kanalin bilgisi ve yayin akisi.
class LiveInfoPanel extends StatelessWidget {
  const LiveInfoPanel({super.key});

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
    final scheme = Theme.of(context).colorScheme;
    final utc = DateTime.now().toUtc();

    var progress = 0.0;
    var left = 0;
    if (now != null) {
      final total = now.stop.difference(now.start).inSeconds;
      if (total > 0) {
        progress =
            (utc.difference(now.start).inSeconds / total).clamp(0.0, 1.0).toDouble();
      }
      left = now.stop.difference(utc).inMinutes;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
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
                        fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${ch.country} · ${ch.group}',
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
        const SizedBox(height: 16),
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
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: progress, minHeight: 4),
          const SizedBox(height: 4),
          Text(
            '${hm(now.start)} – ${hm(now.stop)}  ·  $left dk kaldı',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          if (now.desc != null && now.desc!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(now.desc!,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70)),
          ],
        ] else
          const Text('Bu kanal için program bilgisi yok',
              style: TextStyle(color: Colors.white54)),
        if (schedule.length > (now != null ? 1 : 0)) ...[
          const SizedBox(height: 20),
          const Text(
            'YAYIN AKIŞI',
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: Colors.white54),
          ),
          const SizedBox(height: 6),
          for (final p in schedule.skip(now != null ? 1 : 0))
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
        ],
      ],
    );
  }
}
