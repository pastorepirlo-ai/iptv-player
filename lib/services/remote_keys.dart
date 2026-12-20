import 'package:flutter/services.dart' show LogicalKeyboardKey;

/// Android TV kumandasi ve medya tuslarinin oynaticidaki karsiligi. Saf mantik:
/// widget yalnizca bu tablodan baglama kurar, boylece cihazsiz sinanabilir.
enum RemoteAction {
  none,

  /// OK / Sec: oynatici menusunu ac (menu aciksa dugmeyi calistirmak dugmenin isi).
  openMenu,

  togglePlay,
  play,
  pause,
  seekForward,
  seekBack,
  zapNext,
  zapPrev,

  /// 0 tusu: son izlenen kanala don (TV kumandalarindaki "recall" davranisi).
  zapLast,
}

/// Kumanda tuslari. Yon oklari ve Space/F/M/A mevcut klavye baglamalarinda kalir.
const List<LogicalKeyboardKey> kRemoteKeys = <LogicalKeyboardKey>[
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.gameButtonA,
  LogicalKeyboardKey.mediaPlayPause,
  LogicalKeyboardKey.mediaPlay,
  LogicalKeyboardKey.mediaPause,
  LogicalKeyboardKey.mediaFastForward,
  LogicalKeyboardKey.mediaRewind,
  LogicalKeyboardKey.mediaTrackNext,
  LogicalKeyboardKey.mediaTrackPrevious,
  LogicalKeyboardKey.channelUp,
  LogicalKeyboardKey.channelDown,
  LogicalKeyboardKey.digit0,
  LogicalKeyboardKey.numpad0,
];

/// [menuOpen]: oynatici menusu aciksa OK/Sec tusu odaktaki dugmeyi calistirir;
/// oynatici bunu yakalamaz.
RemoteAction remoteActionFor(LogicalKeyboardKey key, {required bool menuOpen}) {
  if (key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.gameButtonA) {
    return menuOpen ? RemoteAction.none : RemoteAction.openMenu;
  }
  if (key == LogicalKeyboardKey.mediaPlayPause) return RemoteAction.togglePlay;
  if (key == LogicalKeyboardKey.mediaPlay) return RemoteAction.play;
  if (key == LogicalKeyboardKey.mediaPause) return RemoteAction.pause;
  if (key == LogicalKeyboardKey.mediaFastForward) return RemoteAction.seekForward;
  if (key == LogicalKeyboardKey.mediaRewind) return RemoteAction.seekBack;
  // Kanal +/- ve sonraki/onceki: listede bir sonraki / bir onceki yayin.
  if (key == LogicalKeyboardKey.mediaTrackNext ||
      key == LogicalKeyboardKey.channelUp) {
    return RemoteAction.zapNext;
  }
  if (key == LogicalKeyboardKey.mediaTrackPrevious ||
      key == LogicalKeyboardKey.channelDown) {
    return RemoteAction.zapPrev;
  }
  if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
    return RemoteAction.zapLast;
  }
  return RemoteAction.none;
}

/// Oynatici katmani (kumanda menusu dahil) bu sureden sonra kendiliginden kapanir.
/// Menu acikken kumandayla gezmek icin daha uzun sure verilir.
const Duration kOverlayHideAfter = Duration(seconds: 4);
const Duration kMenuHideAfter = Duration(seconds: 8);

Duration overlayHideAfter({required bool menuOpen}) =>
    menuOpen ? kMenuHideAfter : kOverlayHideAfter;

/// Geri tusuna basilinca yapilacak ilk is: once menu, sonra tam ekran, en son cikis.
enum BackStep { closeMenu, exitFullscreen, leave }

BackStep backStepFor({required bool menuOpen, required bool fullscreen}) {
  if (menuOpen) return BackStep.closeMenu;
  if (fullscreen) return BackStep.exitFullscreen;
  return BackStep.leave;
}

/// Sol/Sag oku gomulu (tam ekran olmayan) canli oynaticida TV'de odagi listeye
/// tasir: canli yayinda sarma yok, yon oklarindan cikis yolu da yoktur. Tam ekranda,
/// film/dizide ve Windows'ta ok ileri/geri sarar.
bool horizontalArrowsMoveFocus({
  required bool tv,
  required bool fullscreen,
  required bool live,
}) =>
    tv && !fullscreen && live;
