import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'player_view.dart';

/// Film ya da dizi bolumu izleme sayfasi.
class WatchPage extends StatelessWidget {
  const WatchPage({super.key, this.series});

  /// Dizi izleniyorsa dizinin kendisi (ozet bilgisi icin).
  final Channel? series;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final ch = app.current;
    final info = series ?? ch;

    return PopScope(
      canPop: !app.fullscreen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          app.stopPlayback();
        } else {
          app.setFullscreen(false);
        }
      },
      child: app.fullscreen
          ? const Scaffold(backgroundColor: Colors.black, body: PlayerView())
          : Scaffold(
              appBar: AppBar(
                title: Text(ch?.name ?? '',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              body: LayoutBuilder(
                builder: (context, c) {
                  final details = _Details(info: info);
                  if (c.maxWidth > c.maxHeight) {
                    final w = (c.maxWidth * 0.32).clamp(240.0, 340.0).toDouble();
                    return Row(
                      children: [
                        const Expanded(child: PlayerView()),
                        SizedBox(width: w, child: details),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: const PlayerView(),
                      ),
                      Expanded(child: details),
                    ],
                  );
                },
              ),
            ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.info});

  final Channel? info;

  @override
  Widget build(BuildContext context) {
    final c = info;
    if (c == null) return const SizedBox.shrink();
    final rating = double.tryParse((c.rating ?? '').trim()) ?? 0;
    final chips = <String>[
      if (c.year != null && c.year!.isNotEmpty) c.year!,
      if (rating > 0) '★ ${rating.toStringAsFixed(1)}',
      if (c.country != 'Diğer') c.country,
      c.group,
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          c.name,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final t in chips)
              Chip(
                label: Text(t, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        if (c.plot != null && c.plot!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(c.plot!, style: const TextStyle(color: Colors.white70)),
        ],
      ],
    );
  }
}
