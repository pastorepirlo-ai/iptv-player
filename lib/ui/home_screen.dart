import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'channel_panel.dart';
import 'player_view.dart';
import 'sources_page.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopScope(
      canPop: !app.fullscreen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) app.setFullscreen(false);
      },
      child: _body(context, app),
    );
  }

  Widget _body(BuildContext context, AppState app) {
    if (!app.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (app.sources.isEmpty) return const _Welcome();

    if (app.fullscreen) {
      return const Scaffold(backgroundColor: Colors.black, body: PlayerView());
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(app.active?.name ?? 'IPTV Oynatıcı'),
        actions: [
          if (app.loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Listeyi yenile',
              icon: const Icon(Icons.refresh),
              onPressed: app.refresh,
            ),
          IconButton(
            tooltip: 'Kaynaklar',
            icon: const Icon(Icons.playlist_play),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SourcesPage()),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 700 && c.maxWidth > c.maxHeight;
          if (wide) {
            final w = (c.maxWidth * 0.38).clamp(300.0, 420.0).toDouble();
            return Row(
              children: [
                SizedBox(width: w, child: const ChannelPanel()),
                const VerticalDivider(width: 1),
                Expanded(
                  child: app.current == null
                      ? const _PickChannel()
                      : const PlayerView(),
                ),
              ],
            );
          }
          return Column(
            children: [
              if (app.current != null)
                const AspectRatio(aspectRatio: 16 / 9, child: PlayerView()),
              const Expanded(child: ChannelPanel()),
            ],
          );
        },
      ),
    );
  }
}

class _PickChannel extends StatelessWidget {
  const _PickChannel();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.live_tv, size: 64, color: Colors.white38),
          SizedBox(height: 12),
          Text('İzlemek için soldan bir kanal seç',
              style: TextStyle(color: Colors.white54)),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.live_tv, size: 80),
              const SizedBox(height: 16),
              Text('IPTV Oynatıcı',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              const Text(
                'Başlamak için M3U listeni veya Xtream giriş bilgilerini ekle.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Kaynak ekle'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AddSourcePage(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
