import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Kumandanin yukari/asagi tusu icin odak yonu; baska tus icin null.
TraversalDirection? dpadVerticalDirection(LogicalKeyboardKey key) {
  if (key == LogicalKeyboardKey.arrowDown) return TraversalDirection.down;
  if (key == LogicalKeyboardKey.arrowUp) return TraversalDirection.up;
  return null;
}

/// Kumandanin OK tusu (DPAD_CENTER) ya da oyun kolu A tusu mu?
bool isDpadOk(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.gameButtonA;

/// Android TV kumandasi icin metin kutusu duzeltmeleri (yalniz odak tek
/// satirlik bir metin kutusundayken):
/// - Yukari/asagi tusu imlec hareketi sayilip yutuluyor, odak kutudan
///   cikamiyordu. Artik odagi komsu ogeye (kutu, dugme) tasir.
/// - Ekran klavyesi Geri ile kapaninca kumandadan geri acilamiyordu. Artik
///   OK tusu klavyeyi yeniden acar (klavye aciksa OK tusunu zaten klavye alir).
/// Cok satirlik kutulara ve metin disi ogelere dokunmaz. Yazma ve yayin
/// davranisi degismez.
class DpadTextNav extends StatelessWidget {
  const DpadTextNav({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  static KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final dir = dpadVerticalDirection(key);
    final ok = isDpadOk(key);
    if (dir == null && !ok) return KeyEventResult.ignored;
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (primary == null || ctx == null) return KeyEventResult.ignored;
    final editable = ctx.findAncestorWidgetOfExactType<EditableText>();
    if (editable == null || editable.maxLines != 1) {
      return KeyEventResult.ignored;
    }
    if (ok) {
      if (event is! KeyDownEvent) return KeyEventResult.handled;
      ctx.findAncestorStateOfType<EditableTextState>()?.requestKeyboard();
      return KeyEventResult.handled;
    }
    return primary.focusInDirection(dir!)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: child,
    );
  }
}
