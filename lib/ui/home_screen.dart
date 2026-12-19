import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import 'category_sidebar.dart';
import 'channel_panel.dart';
import 'common.dart';
import 'info_panel.dart';
import 'player_view.dart';
import 'poster_grid.dart';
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

    // Canli TV tam ekran. Film/dizi tam ekrani izleme sayfasinda.
    if (app.fullscreen && app.current?.type == ContentType.live) {
      return const Scaffold(backgroundColor: Colors.black, body: PlayerView());
    }

    return LayoutBuilder(
      builder: (context, c) {
        final topWide = c.maxWidth >= 700;
        final fixedSidebar = c.maxWidth >= 1000;
        return Scaffold(
          appBar: topWide ? _wideBar(context, app) : _narrowBar(context, app),
          body: _content(context, app, c, fixedSidebar),
        );
      },
    );
  }

  List<Widget> _actions(BuildContext context, AppState app) => [
        if (app.loading || app.catLoading)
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
      ];

  PreferredSizeWidget _wideBar(BuildContext context, AppState app) {
    return AppBar(
      toolbarHeight: 60,
      leadingWidth: 240,
      leading: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            app.active?.name ?? 'IPTV Oynatıcı',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      centerTitle: true,
      title: const SectionTabs(),
      actions: _actions(context, app),
    );
  }

  PreferredSizeWidget _narrowBar(BuildContext context, AppState app) {
    return AppBar(
      title: Text(
        app.active?.name ?? 'IPTV Oynatıcı',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: _actions(context, app),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(52),
        child: Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: SectionTabs(compact: true),
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    AppState app,
    BoxConstraints c,
    bool fixedSidebar,
  ) {
    final sideBySide = c.maxWidth >= 700 && c.maxWidth > c.maxHeight;
    final main = app.section == ContentType.live
        ? _live(app, c, fixedSidebar, sideBySide)
        : _grid(app, fixedSidebar);
    if (!fixedSidebar) return main;
    return Row(
      children: [
        const SizedBox(width: 270, child: CategorySidebar()),
        const VerticalDivider(width: 1),
        Expanded(child: main),
      ],
    );
  }

  Widget _live(
    AppState app,
    BoxConstraints c,
    bool fixedSidebar,
    bool sideBySide,
  ) {
    final list = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              if (!fixedSidebar) ...[
                const Flexible(flex: 2, child: FilterButton()),
                const SizedBox(width: 8),
              ],
              const Expanded(flex: 3, child: SearchBox()),
            ],
          ),
        ),
        const ErrorBanner(),
        const Expanded(child: LiveList()),
      ],
    );

    if (sideBySide) {
      final w = (c.maxWidth * (fixedSidebar ? 0.26 : 0.38))
          .clamp(300.0, 400.0)
          .toDouble();
      return Row(
        children: [
          SizedBox(width: w, child: list),
          const VerticalDivider(width: 1),
          Expanded(child: _PlayerArea(withInfo: fixedSidebar)),
        ],
      );
    }
    return Column(
      children: [
        if (app.current != null)
          const AspectRatio(aspectRatio: 16 / 9, child: PlayerView()),
        Expanded(child: list),
      ],
    );
  }

  Widget _grid(AppState app, bool fixedSidebar) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: fixedSidebar
              ? Row(
                  children: [
                    Expanded(
                      child: Text(
                        app.catLoading
                            ? app.headline
                            : '${app.headline}  ·  ${app.visible.length}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const SizedBox(width: 260, child: SearchBox()),
                    const SortButton(),
                  ],
                )
              : Column(
                  children: [
                    const Row(
                      children: [
                        Expanded(child: FilterButton()),
                        SortButton(),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const SearchBox(),
                  ],
                ),
        ),
        const ErrorBanner(),
        const Expanded(child: PosterGrid()),
      ],
    );
  }
}

/// Canli TV: oynatici + (genis ekranda) kanal bilgisi ve yayin akisi.
class _PlayerArea extends StatelessWidget {
  const _PlayerArea({required this.withInfo});

  final bool withInfo;

  @override
  Widget build(BuildContext context) {
    final hasCurrent =
        context.select<AppState, bool>((a) => a.current != null);
    if (!hasCurrent) return const _PickChannel();
    if (!withInfo) {
      return const Center(
        child: AspectRatio(aspectRatio: 16 / 9, child: PlayerView()),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final h = (c.maxWidth * 9 / 16).clamp(0.0, c.maxHeight * 0.64).toDouble();
        return Column(
          children: [
            SizedBox(height: h, width: double.infinity, child: const PlayerView()),
            const Expanded(child: LiveInfoPanel()),
          ],
        );
      },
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
          Text('İzlemek için listeden bir kanal seç',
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
