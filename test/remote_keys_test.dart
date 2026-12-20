import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/remote_keys.dart';

void main() {
  group('remoteActionFor', () {
    test('OK / Sec / Enter: menu kapaliyken menuyu acar', () {
      for (final k in [
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.gameButtonA,
      ]) {
        expect(remoteActionFor(k, menuOpen: false), RemoteAction.openMenu);
      }
    });

    test('menu aciksa OK tusunu oynatici yakalamaz (dugme calisir)', () {
      for (final k in [
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.gameButtonA,
      ]) {
        expect(remoteActionFor(k, menuOpen: true), RemoteAction.none);
      }
    });

    test('medya tuslari menu acik ya da kapali ayni isi yapar', () {
      final expected = <LogicalKeyboardKey, RemoteAction>{
        LogicalKeyboardKey.mediaPlayPause: RemoteAction.togglePlay,
        LogicalKeyboardKey.mediaPlay: RemoteAction.play,
        LogicalKeyboardKey.mediaPause: RemoteAction.pause,
        LogicalKeyboardKey.mediaFastForward: RemoteAction.seekForward,
        LogicalKeyboardKey.mediaRewind: RemoteAction.seekBack,
        LogicalKeyboardKey.mediaTrackNext: RemoteAction.zapNext,
        LogicalKeyboardKey.mediaTrackPrevious: RemoteAction.zapPrev,
        LogicalKeyboardKey.channelUp: RemoteAction.zapNext,
        LogicalKeyboardKey.channelDown: RemoteAction.zapPrev,
      };
      expected.forEach((k, a) {
        expect(remoteActionFor(k, menuOpen: false), a, reason: k.debugName);
        expect(remoteActionFor(k, menuOpen: true), a, reason: k.debugName);
      });
    });

    test('yon oklari, Space ve harfler bu tabloda yok (mevcut baglamalar kalir)', () {
      for (final k in [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.keyF,
        LogicalKeyboardKey.escape,
      ]) {
        expect(remoteActionFor(k, menuOpen: false), RemoteAction.none);
        expect(remoteActionFor(k, menuOpen: true), RemoteAction.none);
        expect(kRemoteKeys.contains(k), isFalse);
      }
    });

    test('0 tusu (ust sira ve sayisal tus takimi): son kanala doner', () {
      for (final k in [LogicalKeyboardKey.digit0, LogicalKeyboardKey.numpad0]) {
        expect(remoteActionFor(k, menuOpen: false), RemoteAction.zapLast);
        expect(remoteActionFor(k, menuOpen: true), RemoteAction.zapLast);
        expect(kRemoteKeys.contains(k), isTrue);
      }
    });

    test('diger rakam tuslari bir sey yapmaz', () {
      for (final k in [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit9,
        LogicalKeyboardKey.numpad5,
      ]) {
        expect(remoteActionFor(k, menuOpen: false), RemoteAction.none);
        expect(kRemoteKeys.contains(k), isFalse);
      }
    });

    test('kRemoteKeys listesindeki her tus menu kapaliyken bir is yapar', () {
      expect(kRemoteKeys.toSet().length, kRemoteKeys.length, reason: 'tekrar yok');
      for (final k in kRemoteKeys) {
        expect(remoteActionFor(k, menuOpen: false), isNot(RemoteAction.none),
            reason: k.debugName);
      }
    });
  });

  group('overlayHideAfter', () {
    test('menu aciksa daha uzun bekler', () {
      expect(overlayHideAfter(menuOpen: false), const Duration(seconds: 4));
      expect(overlayHideAfter(menuOpen: true), const Duration(seconds: 8));
      expect(kMenuHideAfter > kOverlayHideAfter, isTrue);
    });
  });

  group('backStepFor', () {
    test('once menu kapanir', () {
      expect(backStepFor(menuOpen: true, fullscreen: true), BackStep.closeMenu);
      expect(backStepFor(menuOpen: true, fullscreen: false), BackStep.closeMenu);
    });

    test('menu yoksa tam ekrandan cikilir', () {
      expect(backStepFor(menuOpen: false, fullscreen: true), BackStep.exitFullscreen);
    });

    test('hicbiri yoksa sayfadan cikilir', () {
      expect(backStepFor(menuOpen: false, fullscreen: false), BackStep.leave);
    });
  });

  group('horizontalArrowsMoveFocus', () {
    test('yalnizca TV + gomulu + canli', () {
      expect(horizontalArrowsMoveFocus(tv: true, fullscreen: false, live: true), isTrue);
      expect(horizontalArrowsMoveFocus(tv: true, fullscreen: true, live: true), isFalse);
      expect(horizontalArrowsMoveFocus(tv: true, fullscreen: false, live: false), isFalse);
      expect(horizontalArrowsMoveFocus(tv: false, fullscreen: false, live: true), isFalse);
    });
  });
}
