import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Kumandanin yukari/asagi tusu icin odak yonu; baska tus icin null.
TraversalDirection? dpadVerticalDirection(LogicalKeyboardKey key) {
  if (key == LogicalKeyboardKey.arrowDown) return TraversalDirection.down;
  if (key == LogicalKeyboardKey.arrowUp) return TraversalDirection.up;
  return null;
}

/// Android TV kumandasi: tek satirlik metin kutusu yukari/asagi tuslarini
/// imlec hareketi sayip yutar, odak kutudan cikamaz. Bu sarmalayici, odak tek
/// satirlik bir metin kutusundayken yukari/asagi tusunda odagi komsu ogeye
/// (kutu, dugme) tasir. Cok satirlik kutulara ve metin disi ogelere dokunmaz.
/// Yazma, klavye ve yayin davranisi degismez.
class DpadTextNav extends StatelessWidget {
  const DpadTextNav({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  static KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final dir = dpadVerticalDirection(event.logicalKey);
    if (dir == null) return KeyEventResult.ignored;
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (primary == null || ctx == null) return KeyEventResult.ignored;
    final editable = ctx.findAncestorWidgetOfExactType<EditableText>();
    if (editable == null || editable.maxLines != 1) {
      return KeyEventResult.ignored;
    }
    return primary.focusInDirection(dir)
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
