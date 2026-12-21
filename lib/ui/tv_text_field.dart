import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

/// Android'de son etkilesim kumanda/klavye tusuysa (dokunma degil) true.
/// TV'de ilk kumanda tusundan sonra true, telefonda dokunmayla false olur.
bool dpadInputMode() =>
    defaultTargetPlatform == TargetPlatform.android &&
    FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

/// Metin kutusu. Telefonda, tablette ve Windows'ta her zamanki gibi yazilir.
/// TV kumandasi kipinde kutu, kumandayla gezilen bir satir olur: OK tusuna
/// basinca yazma penceresi acilir, ekran klavyesi orada cikar. Boylece kumanda
/// hicbir zaman klavyeye bagli bir metin kutusunda takili kalmaz: pencere
/// klavyenin "Ileri/Bitti" tusuyla ya da Geri ile kapanir, odak satira doner,
/// klavye istenince OK ile yeniden acilir.
class TvTextField extends StatefulWidget {
  const TvTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.helper,
    this.keyboardType,
    this.obscureText = false,
    this.autocorrect = true,
    this.nextField,
    this.dialogInput,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helper;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool autocorrect;

  /// "Ileri" ile gidilecek bir sonraki kutu (yoksa son kutudur).
  final GlobalKey<TvTextFieldState>? nextField;

  /// true: her zaman yazma penceresi, false: her zaman kutuda yaz,
  /// null: otomatik (kumanda kipi sayfa acilirken belirlenir).
  final bool? dialogInput;

  @override
  State<TvTextField> createState() => TvTextFieldState();
}

class TvTextFieldState extends State<TvTextField> {
  final FocusNode _node = FocusNode(debugLabel: 'TvTextField');
  // Sayfa acilirken bir kez belirlenir; yazarken kutuyu degistirmemek icin
  // sonradan degismez.
  late final bool _auto = dpadInputMode();
  bool _focused = false;

  bool get _dialog => widget.dialogInput ?? _auto;

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  /// Yazma penceresini acar. Klavyenin "Ileri" tusuyla kapanirsa sonraki
  /// kutunun penceresi de acilir.
  Future<void> open() async {
    final next = widget.nextField;
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.label),
        content: TextField(
          controller: widget.controller,
          autofocus: true,
          obscureText: widget.obscureText,
          autocorrect: widget.autocorrect,
          keyboardType: widget.keyboardType,
          textInputAction: next == null ? TextInputAction.done : TextInputAction.next,
          onSubmitted: (_) => Navigator.of(ctx).pop(true),
          decoration: InputDecoration(
            hintText: widget.hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() {});
    final nextState = next?.currentState;
    if (submitted == true && nextState != null) {
      await nextState.open();
    } else {
      _node.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_dialog) {
      return TextField(
        controller: widget.controller,
        keyboardType: widget.keyboardType,
        obscureText: widget.obscureText,
        autocorrect: widget.autocorrect,
        textInputAction:
            widget.nextField == null ? TextInputAction.done : TextInputAction.next,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          helperText: widget.helper,
          border: const OutlineInputBorder(),
        ),
      );
    }
    final text = widget.controller.text;
    final shown = widget.obscureText ? '•' * text.length : text;
    return InkWell(
      focusNode: _node,
      onTap: open,
      onFocusChange: (f) => setState(() => _focused = f),
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        isFocused: _focused,
        isEmpty: text.isEmpty,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          helperText: widget.helper,
          border: const OutlineInputBorder(),
        ),
        child: Text(shown, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
