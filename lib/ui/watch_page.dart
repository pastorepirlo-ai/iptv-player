import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/item_info.dart';
import '../services/remote_keys.dart';
import '../state/app_state.dart';
import 'item_details.dart';
import 'player_view.dart';
import 'resume_dialog.dart';

/// Film ya da bolumu oynatir ve izleme sayfasini acar. Yarim birakilmissa once
/// "devam et / bastan basla" sorar; vazgecilirse hicbir sey oynatilmaz.
Future<void> startWatch(BuildContext context, Channel item) async {
  final app = context.read<AppState>();
  final go = await askResume(context, key: item.key, name: item.name);
  if (go == null || !context.mounted) return;
  app.play(item, resume: go);
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const WatchPage()),
  );
}

/// Film ya da dizi bolumu izleme sayfasi.
class WatchPage extends StatelessWidget {
  const WatchPage({super.key, this.series, this.seriesInfo});

  /// Dizi izleniyorsa dizinin kendisi (ozet bilgisi icin).
  final Channel? series;

  /// Dizinin konu/tur/oyuncu bilgisi (biliniyorsa).
  final ItemInfo? seriesInfo;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final ch = app.current;

    final back = backStepFor(
      menuOpen: app.remoteMenuOpen,
      fullscreen: app.fullscreen,
    );
    return PopScope(
      canPop: back == BackStep.leave,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          app.stopPlayback();
        } else if (back == BackStep.closeMenu) {
          app.setRemoteMenu(false);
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
                  final details = _Details(
                    series: series,
                    seriesInfo: seriesInfo,
                    current: ch,
                  );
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
  const _Details({required this.series, required this.seriesInfo, required this.current});

  final Channel? series;
  final ItemInfo? seriesInfo;
  final Channel? current;

  @override
  Widget build(BuildContext context) {
    final cur = current;
    final ser = series;

    // Dizi bolumu: once bolumun ozeti, sonra dizinin bilgisi.
    if (ser != null) {
      final plot = cur?.plot;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (cur != null)
            Text(
              cur.name,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          if (plot != null && plot.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              plot,
              style: const TextStyle(color: Colors.white70, height: 1.35),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1),
          ),
          Text(
            'Dizi: ${ser.name}',
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
          const SizedBox(height: 10),
          ItemDetails(base: ser, info: seriesInfo, showTitle: false),
        ],
      );
    }

    if (cur == null) return const SizedBox.shrink();
    return _MovieDetails(key: ValueKey(cur.key), item: cur);
  }
}

/// Oynayan filmin bilgisi. Istek yalnizca sayfa ya da film degisince yapilir:
/// izleme sayfasi oynatma boyunca sik cizilir, alinamayan bilgi her cizimde
/// yeniden istenmemeli.
class _MovieDetails extends StatefulWidget {
  const _MovieDetails({super.key, required this.item});

  final Channel item;

  @override
  State<_MovieDetails> createState() => _MovieDetailsState();
}

class _MovieDetailsState extends State<_MovieDetails> {
  Future<ItemInfo?>? _info;

  @override
  void initState() {
    super.initState();
    if (widget.item.type == ContentType.movie) {
      _info = context.read<AppState>().movieInfo(widget.item);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ItemInfo?>(
      future: _info,
      builder: (context, snap) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ItemDetails(
            base: widget.item,
            info: snap.data,
            loading: snap.connectionState == ConnectionState.waiting,
          ),
        ],
      ),
    );
  }
}
