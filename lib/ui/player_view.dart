import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/fullscreen_back.dart';
import '../services/remote_keys.dart';
import '../state/app_state.dart';
import 'channel_panel.dart' show hm;
import 'play_more_sheet.dart';
import 'player_settings.dart';
import 'sleep_sheet.dart';
import 'track_sheet.dart';
import 'upscale.dart';

class PlayerView extends StatefulWidget {
  const PlayerView({super.key});

  @override
  State<PlayerView> createState() => _PlayerViewState();
}

class _PlayerViewState extends State<PlayerView> {
  bool _showUi = true;
  Timer? _timer;
  final FocusNode _focus = FocusNode();
  final FocusNode _playFocus = FocusNode(debugLabel: 'oynat');
  late final AppState _app;

  /// Kumanda menusunu bu oynatici acti (secili ogeleri kumandayla gezmek icin).
  bool _ownsMenu = false;

  /// Yalnizca Android'de (TV kumandasi); Windows ve telefon davranisi degismez.
  bool get _tv => Platform.isAndroid;
  bool get _menu => _ownsMenu && _app.remoteMenuOpen;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    FocusManager.instance.addHighlightModeListener(_onHighlight);
    _arm();
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlight);
    _timer?.cancel();
    if (_ownsMenu) {
      final app = _app;
      scheduleMicrotask(() => app.setRemoteMenu(false));
    }
    _focus.dispose();
    _playFocus.dispose();
    super.dispose();
  }

  void _onHighlight(FocusHighlightMode mode) {
    if (mounted) setState(() {});
  }

  void _arm() {
    _timer?.cancel();
    _timer = Timer(overlayHideAfter(menuOpen: _menu), _onHideTimer);
  }

  void _onHideTimer() {
    if (!mounted) return;
    if (_menu) {
      // Ses / altyazi / ayar penceresi aciksa menu acik kalir.
      if (ModalRoute.of(context)?.isCurrent == false) {
        _arm();
        return;
      }
      _closeMenu();
      return;
    }
    setState(() => _showUi = false);
  }

  void _poke() {
    if (!_showUi) setState(() => _showUi = true);
    _arm();
  }

  void _openMenu() {
    _ownsMenu = true;
    _app.setRemoteMenu(true);
    setState(() => _showUi = true);
    _arm();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _menu) _playFocus.requestFocus();
    });
  }

  void _closeMenu() {
    _ownsMenu = false;
    _app.setRemoteMenu(false);
    _focus.requestFocus();
    _timer?.cancel();
    setState(() => _showUi = false);
  }

  void _onFocusChange(bool has) {
    if (!mounted) return;
    setState(() {});
    if (has || !_menu) return;
    // Bir pencere (ses / altyazi / ayar) acildiysa odak geri gelecek.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    // Odak oynaticidan cikti (kumandayla listeye gidildi): menuyu kapat.
    _ownsMenu = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _app.setRemoteMenu(false);
      setState(() => _showUi = false);
    });
  }

  void _remote(RemoteAction a, AppState app) {
    final live = app.current?.type == ContentType.live;
    final skip = Duration(seconds: app.settings.skipSeconds);
    final rewind = live && app.settings.liveRewindMin > 0;
    switch (a) {
      case RemoteAction.none:
        break;
      case RemoteAction.openMenu:
        _openMenu();
      case RemoteAction.togglePlay:
        unawaited(app.player.playOrPause());
        _poke();
      case RemoteAction.play:
        unawaited(app.player.play());
        _poke();
      case RemoteAction.pause:
        unawaited(app.player.pause());
        _poke();
      case RemoteAction.seekForward:
        unawaited(rewind
            ? app.seekLive(const Duration(seconds: 15))
            : app.seekBy(skip));
        _poke();
      case RemoteAction.seekBack:
        unawaited(rewind
            ? app.seekLive(const Duration(seconds: -15))
            : app.seekBy(-skip));
        _poke();
      case RemoteAction.zapNext:
        app.zap(1);
        _poke();
      case RemoteAction.zapPrev:
        app.zap(-1);
        _poke();
      case RemoteAction.zapLast:
        app.zapLast();
        _poke();
    }
  }

  /// Sol/Sag oku: TV'de gomulu canli oynaticida listeye gecmek icin odagi tasir,
  /// aksi halde (tam ekran, film/dizi, Windows) ileri/geri sarar.
  void _horizontal(AppState app, TraversalDirection dir, int sign) {
    final live = app.current?.type == ContentType.live;
    if (horizontalArrowsMoveFocus(
        tv: _tv, fullscreen: app.fullscreen, live: live)) {
      _focus.focusInDirection(dir);
    } else {
      app.seekBy(Duration(seconds: sign * app.settings.skipSeconds));
    }
  }

  bool _ring(AppState app) =>
      _tv &&
      !app.fullscreen &&
      _focus.hasPrimaryFocus &&
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final ch = app.current;

    // Menu aciksa oklar ve Space odaktaki dugmeye (gezinme / calistirma) kalir.
    final menu = _menu;
    if (_ownsMenu && !app.remoteMenuOpen) {
      // Menu disaridan (Geri tusu) kapandi.
      _ownsMenu = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focus.requestFocus();
        setState(() => _showUi = false);
      });
    }
    final bindings = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyF): () =>
          app.setFullscreen(!app.fullscreen),
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          app.setFullscreen(false),
      const SingleActivator(LogicalKeyboardKey.keyM): () => app.toggleMute(),
      const SingleActivator(LogicalKeyboardKey.keyA): () => app.cycleScale(),
      if (!menu) ...{
        const SingleActivator(LogicalKeyboardKey.space): () =>
            app.player.playOrPause(),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => app.zap(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => app.zap(1),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => app.zap(-1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => app.zap(1),
        const SingleActivator(LogicalKeyboardKey.digit0): () => app.zapLast(),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _horizontal(app, TraversalDirection.left, -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _horizontal(app, TraversalDirection.right, 1),
      },
      if (_tv)
        for (final k in kRemoteKeys)
          if (remoteActionFor(k, menuOpen: menu) != RemoteAction.none)
            SingleActivator(k): () =>
                _remote(remoteActionFor(k, menuOpen: menu), app),
    };

    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onFocusChange: _onFocusChange,
        onKeyEvent: (node, event) {
          // Menude kumanda tusuna her basista kapanma suresi yeniden baslar.
          if (_menu && event is! KeyUpEvent) _arm();
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          onHover: (_) => _poke(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_menu) {
                _closeMenu();
                return;
              }
              _focus.requestFocus();
              if (_showUi) {
                setState(() => _showUi = false);
              } else {
                _poke();
              }
            },
            onDoubleTap: () => app.setFullscreen(!app.fullscreen),
            child: ColoredBox(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LayoutBuilder(
                    builder: (context, box) {
                      // Windows: mpv'nin cizim boyutunu ekrandaki video boyutuna yaklastirir.
                      final dpr = MediaQuery.devicePixelRatioOf(context);
                      app.updateRenderBox(box.maxWidth * dpr, box.maxHeight * dpr);
                      return Video(
                      controller: app.video,
                      controls: NoVideoControls,
                      fit: fitOf(app.scaleMode),
                      // Varsayilan FilterQuality.low (bulanik); video ekrana buyutulurken
                      // bikubik ornekleme daha keskin sonuc verir. Ayarlardan hafifi secilebilir.
                      filterQuality: upscaleQuality(app.settings.upscale),
                      aspectRatio: aspectOf(app.scaleMode),
                      // Altyazi boyutu ekran genisligine gore (telefonda 32 px cok buyuk).
                      subtitleViewConfiguration: SubtitleViewConfiguration(
                        style: TextStyle(
                          height: 1.3,
                          fontSize: (box.maxWidth / 28).clamp(14.0, 30.0),
                          color: Colors.white,
                          backgroundColor: const Color(0xaa000000),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                      ),
                    );
                    },
                  ),
                  StreamBuilder<bool>(
                    stream: app.player.stream.buffering,
                    initialData: app.player.state.buffering,
                    builder: (context, snap) => snap.data == true
                        ? const Center(child: CircularProgressIndicator())
                        : const SizedBox.shrink(),
                  ),
                  if (app.reconnecting)
                    StreamBuilder<bool>(
                      stream: app.player.stream.buffering,
                      initialData: app.player.state.buffering,
                      builder: (context, snap) {
                        if (!(app.reconnectWaiting || snap.data == true)) {
                          return const SizedBox.shrink();
                        }
                        return Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xCC000000),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                child: Text(
                                  'Yeniden bağlanılıyor '
                                  '${app.reconnectAttempt}/${app.effectiveTries}',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 13),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  if (app.showStats)
                    const Positioned(
                      left: 12,
                      top: 64,
                      child: IgnorePointer(child: StatsPanel()),
                    ),
                  if (app.playerError != null && ch != null)
                    StreamBuilder<bool>(
                      stream: app.player.stream.playing,
                      initialData: app.player.state.playing,
                      builder: (context, snap) {
                        if (snap.data == true) return const SizedBox.shrink();
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline,
                                  color: Colors.white70, size: 36),
                              const SizedBox(height: 6),
                              Text(app.playerError!,
                                  style: const TextStyle(color: Colors.white)),
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                onPressed: () => app.play(ch),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Tekrar dene'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  AnimatedOpacity(
                    opacity: _showUi ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(
                      ignoring: !_showUi,
                      // TV'de katman gorunmezken dugmeler odak almasin.
                      child: ExcludeFocus(
                        excluding: _tv && !menu,
                        child: _Overlay(
                            app: app, channel: ch, playFocus: _playFocus),
                      ),
                    ),
                  ),
                  if (_ring(app))
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white70, width: 3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Overlay extends StatelessWidget {
  const _Overlay({
    required this.app,
    required this.channel,
    required this.playFocus,
  });

  final AppState app;
  final Channel? channel;

  /// Kumanda menusu acilinca ilk odak burada (oynat / duraklat).
  final FocusNode playFocus;

  /// Tam ekranda Geri oku: tam ekrandan cikar; film/dizi bolumunde ayrica
  /// izleme sayfasindan geri doner (izleme sayfasinin kendi geri islemi
  /// yayini durdurur ve kaldigi yeri kaydeder).
  void _goBack(BuildContext context) {
    final nav = Navigator.of(context);
    final action = fullscreenBackFor(channel?.type);
    app.setFullscreen(false);
    if (action == FullscreenBack.exitAndLeavePage) {
      // Tam ekran kapaninca sayfa yeniden kurulur; geri islemi o kare
      // cizildikten sonra yapilir (tam ekranda sayfa geri gitmeyi engeller).
      WidgetsBinding.instance.addPostFrameCallback((_) => nav.maybePop());
    }
  }

  Widget _btn(IconData icon, String tip, VoidCallback onTap,
      {double size = 32, FocusNode? focusNode}) {
    return IconButton(
      focusNode: focusNode,
      color: Colors.white,
      iconSize: size,
      tooltip: tip,
      icon: Icon(icon),
      onPressed: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ch = channel;
    final live = ch == null || ch.type == ContentType.live;
    final now = (ch != null && live) ? app.nowOf(ch) : null;
    final next = (ch != null && live) ? app.nextOf(ch) : null;
    const white = TextStyle(color: Colors.white);

    return LayoutBuilder(
      builder: (context, c) {
        final tall = c.maxHeight >= 300;
        final wide = c.maxWidth >= 600;
        return DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xCC000000),
                Color(0x00000000),
                Color(0x00000000),
                Color(0xCC000000),
              ],
              stops: [0.0, 0.3, 0.7, 1.0],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(app.fullscreen ? 4 : 16, 8, 4, 0),
                  child: Row(
                    children: [
                      if (app.fullscreen)
                        IconButton(
                          color: Colors.white,
                          tooltip: 'Geri',
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => _goBack(context),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ch?.name ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: white.copyWith(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (now != null)
                              Text(
                                '${hm(now.start)} - ${hm(now.stop)}  ${now.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: white.copyWith(
                                    fontSize: 13, color: Colors.white70),
                              ),
                            if (next != null && tall)
                              Text(
                                'Sonra ${hm(next.start)}  ${next.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: white.copyWith(
                                    fontSize: 12, color: Colors.white60),
                              ),
                          ],
                        ),
                      ),
                      if (ch != null && ch.type != ContentType.series)
                        IconButton(
                          color: Colors.white,
                          tooltip: 'Favori',
                          icon: Icon(app.isFavorite(ch)
                              ? Icons.star
                              : Icons.star_border),
                          onPressed: () => app.toggleFavorite(ch),
                        ),
                      if (ch != null)
                        IconButton(
                          color: Colors.white,
                          tooltip: live ? 'Yenile ve yayın bilgisi' : 'Hız ve yayın bilgisi',
                          icon: const Icon(Icons.more_vert),
                          onPressed: () => showPlayMoreSheet(context),
                        ),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (app.canZap)
                      _btn(Icons.skip_previous, 'Önceki', () => app.zap(-1)),
                    if (live && app.settings.liveRewindMin > 0)
                      _btn(Icons.fast_rewind, '15 sn geri',
                          () => app.seekLive(const Duration(seconds: -15))),
                    if (!live)
                      _btn(
                          _skipIcon(app.settings.skipSeconds, back: true),
                          '${app.settings.skipSeconds} sn geri',
                          () => app.seekBy(
                              Duration(seconds: -app.settings.skipSeconds))),
                    StreamBuilder<bool>(
                      stream: app.player.stream.playing,
                      initialData: app.player.state.playing,
                      builder: (context, snap) => _btn(
                        snap.data == true
                            ? Icons.pause_circle
                            : Icons.play_circle,
                        'Oynat / duraklat',
                        () => app.player.playOrPause(),
                        size: 52,
                        focusNode: playFocus,
                      ),
                    ),
                    if (live && app.settings.liveRewindMin > 0)
                      _btn(Icons.fast_forward, '15 sn ileri',
                          () => app.seekLive(const Duration(seconds: 15))),
                    if (!live)
                      _btn(
                          _skipIcon(app.settings.skipSeconds, back: false),
                          '${app.settings.skipSeconds} sn ileri',
                          () => app.seekBy(
                              Duration(seconds: app.settings.skipSeconds))),
                    if (app.canZap)
                      _btn(Icons.skip_next, 'Sonraki', () => app.zap(1)),
                    if (live && app.lastLive != null)
                      _btn(Icons.history, 'Son kanal (0)', app.zapLast),
                  ],
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!live)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _SeekBar(player: app.player),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                      child: Row(
                        children: [
                          IconButton(
                            color: Colors.white,
                            tooltip: 'Sessiz',
                            icon: Icon(app.muted || app.volume == 0
                                ? Icons.volume_off
                                : Icons.volume_up),
                            onPressed: () => app.toggleMute(),
                          ),
                          if (wide)
                            SizedBox(
                              width: 140,
                              child: Slider(
                                value: app.muted ? 0 : app.volume,
                                min: 0,
                                max: 100,
                                onChanged: (v) => app.setVolume(v),
                              ),
                            ),
                          const Spacer(),
                          if (live && ch != null && app.settings.liveRewindMin > 0)
                            if (wide)
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                    foregroundColor: Colors.white),
                                onPressed: () => app.reloadStream(),
                                icon: const Icon(Icons.fiber_manual_record,
                                    size: 12, color: Colors.redAccent),
                                label: const Text('Canlıya dön'),
                              )
                            else
                              IconButton(
                                tooltip: 'Canlıya dön',
                                onPressed: () => app.reloadStream(),
                                icon: const Icon(Icons.fiber_manual_record,
                                    size: 18, color: Colors.redAccent),
                              ),
                          IconButton(
                            color: Colors.white,
                            tooltip: app.sleepAt == null
                                ? 'Uyku zamanlayıcısı'
                                : 'Uyku zamanlayıcısı (açık)',
                            icon: Icon(app.sleepAt == null
                                ? Icons.bedtime_outlined
                                : Icons.bedtime),
                            onPressed: () => showSleepSheet(context),
                          ),
                          IconButton(
                            color: Colors.white,
                            tooltip: 'Ses dili',
                            icon: const Icon(Icons.audiotrack),
                            onPressed: () =>
                                showTrackSheet(context, TrackKind.audio),
                          ),
                          IconButton(
                            color: Colors.white,
                            tooltip: 'Altyazı',
                            icon: const Icon(Icons.subtitles),
                            onPressed: () =>
                                showTrackSheet(context, TrackKind.subtitle),
                          ),
                          IconButton(
                            color: Colors.white,
                            tooltip: 'Görüntü ayarları',
                            icon: const Icon(Icons.tune),
                            onPressed: () => showPlayerSettings(context),
                          ),
                          IconButton(
                            color: Colors.white,
                            tooltip: 'Tam ekran',
                            icon: Icon(app.fullscreen
                                ? Icons.fullscreen_exit
                                : Icons.fullscreen),
                            onPressed: () => app.setFullscreen(!app.fullscreen),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Atlama suresine uygun simge (5, 10, 30 icin hazir simge var).
IconData _skipIcon(int seconds, {required bool back}) {
  switch (seconds) {
    case 5:
      return back ? Icons.replay_5 : Icons.forward_5;
    case 10:
      return back ? Icons.replay_10 : Icons.forward_10;
    case 30:
      return back ? Icons.replay_30 : Icons.forward_30;
    default:
      return back ? Icons.fast_rewind : Icons.fast_forward;
  }
}

String _fmt(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Film ve dizi bolumleri icin ilerleme cubugu.
class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.player});

  final Player player;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    const style = TextStyle(color: Colors.white, fontSize: 12);
    return StreamBuilder<Duration>(
      stream: p.stream.duration,
      initialData: p.state.duration,
      builder: (context, ds) {
        final dur = ds.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: p.stream.position,
          initialData: p.state.position,
          builder: (context, ps) {
            final total = dur.inMilliseconds.toDouble();
            final pos = (ps.data ?? Duration.zero).inMilliseconds.toDouble();
            final max = total > 0 ? total : 1.0;
            final value = (_drag ?? pos).clamp(0.0, max).toDouble();
            return Row(
              children: [
                Text(_fmt(Duration(milliseconds: value.toInt())), style: style),
                Expanded(
                  child: Slider(
                    value: value,
                    min: 0,
                    max: max,
                    onChanged:
                        total > 0 ? (v) => setState(() => _drag = v) : null,
                    onChangeEnd: (v) {
                      p.seek(Duration(milliseconds: v.toInt()));
                      setState(() => _drag = null);
                    },
                  ),
                ),
                Text(_fmt(dur), style: style),
              ],
            );
          },
        );
      },
    );
  }
}
