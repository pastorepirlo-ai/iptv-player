import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/ui/dpad_text_nav.dart';

Widget _app({required bool wrapped, int? maxLines = 1}) {
  return MaterialApp(
    builder: wrapped
        ? (context, child) => DpadTextNav(child: child ?? const SizedBox.shrink())
        : null,
    home: Scaffold(
      body: ListView(
        children: [
          TextField(key: const Key('a'), maxLines: maxLines),
          const SizedBox(height: 12),
          const TextField(key: Key('b')),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('btn'),
            onPressed: () {},
            child: const Text('Ekle'),
          ),
        ],
      ),
    ),
  );
}

/// Odak, verilen anahtara sahip ogenin icindeki dugumdeyse true.
bool _focused(WidgetTester t, String key) {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  var found = false;
  ctx.visitAncestorElements((e) {
    if (e.widget.key == Key(key)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

void main() {
  group('dpadVerticalDirection', () {
    test('yalniz yukari ve asagi tusu yon verir', () {
      expect(dpadVerticalDirection(LogicalKeyboardKey.arrowDown),
          TraversalDirection.down);
      expect(dpadVerticalDirection(LogicalKeyboardKey.arrowUp),
          TraversalDirection.up);
      expect(dpadVerticalDirection(LogicalKeyboardKey.arrowLeft), isNull);
      expect(dpadVerticalDirection(LogicalKeyboardKey.select), isNull);
    });

    test('OK tusu: select ve oyun kolu A', () {
      expect(isDpadOk(LogicalKeyboardKey.select), isTrue);
      expect(isDpadOk(LogicalKeyboardKey.gameButtonA), isTrue);
      expect(isDpadOk(LogicalKeyboardKey.arrowDown), isFalse);
    });
  });

  group('DpadTextNav', () {
    testWidgets('asagi tusu metin kutusundan sonrakine, oradan dugmeye gecer',
        (t) async {
      await t.pumpWidget(_app(wrapped: true));
      await t.tap(find.byKey(const Key('a')));
      await t.pump();
      expect(_focused(t, 'a'), isTrue);

      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(_focused(t, 'b'), isTrue);

      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(_focused(t, 'btn'), isTrue);
    });

    testWidgets('yukari tusu geri dondurur', (t) async {
      await t.pumpWidget(_app(wrapped: true));
      await t.tap(find.byKey(const Key('b')));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pump();
      expect(_focused(t, 'a'), isTrue);
    });

    testWidgets('cok satirlik kutuda tus imlece birakilir', (t) async {
      await t.pumpWidget(_app(wrapped: true, maxLines: 3));
      await t.tap(find.byKey(const Key('a')));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(_focused(t, 'a'), isTrue);
    });

    testWidgets('klavye kapaninca OK tusu klavyeyi yeniden acar', (t) async {
      await t.pumpWidget(_app(wrapped: true));
      await t.tap(find.byKey(const Key('a')));
      await t.pump();
      expect(t.testTextInput.isVisible, isTrue);

      t.testTextInput.hide();
      expect(t.testTextInput.isVisible, isFalse);

      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pump();
      expect(t.testTextInput.isVisible, isTrue);
      expect(_focused(t, 'a'), isTrue);
    });

    testWidgets('enabled=false iken hicbir sey yapmaz', (t) async {
      await t.pumpWidget(MaterialApp(
        builder: (context, child) =>
            DpadTextNav(enabled: false, child: child ?? const SizedBox()),
        home: const Scaffold(
          body: Column(children: [TextField(key: Key('a')), TextField()]),
        ),
      ));
      await t.tap(find.byKey(const Key('a')));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(_focused(t, 'a'), isTrue);
    });
  });
}
