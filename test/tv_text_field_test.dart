import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/ui/tv_text_field.dart';

class _Form extends StatefulWidget {
  const _Form({required this.dialog, required this.a, required this.b});

  final bool? dialog;
  final TextEditingController a;
  final TextEditingController b;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final kB = GlobalKey<TvTextFieldState>();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TvTextField(
          controller: widget.a,
          label: 'Birinci',
          dialogInput: widget.dialog,
          nextField: kB,
        ),
        TvTextField(
          key: kB,
          controller: widget.b,
          label: 'Sifre',
          obscureText: true,
          dialogInput: widget.dialog,
        ),
      ],
    );
  }
}

Widget _app(bool? dialog, TextEditingController a, TextEditingController b) =>
    MaterialApp(home: Scaffold(body: _Form(dialog: dialog, a: a, b: b)));

void main() {
  tearDown(() {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  });

  group('dpadInputMode', () {
    test('kumanda/klavye kipinde true, dokunmada false (Android)', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      expect(dpadInputMode(), isTrue);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
      expect(dpadInputMode(), isFalse);
    });
  });

  group('TvTextField', () {
    testWidgets('kutuda yaz kipinde normal metin kutusudur', (t) async {
      final a = TextEditingController(), b = TextEditingController();
      await t.pumpWidget(_app(false, a, b));
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('pencere kipinde satir gorunur, OK yazma penceresini acar',
        (t) async {
      final a = TextEditingController(), b = TextEditingController();
      await t.pumpWidget(_app(true, a, b));
      expect(find.byType(TextField), findsNothing);

      await t.tap(find.text('Birinci'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('yazilan metin satirda gorunur, sifre maskelenir, Ileri sonrakini acar',
        (t) async {
      final a = TextEditingController(), b = TextEditingController();
      await t.pumpWidget(_app(true, a, b));

      await t.tap(find.text('Birinci'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'uzb');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();

      // Ilk pencere kapandi, ikincisi (sifre) acildi.
      expect(a.text, 'uzb');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.widgetWithText(AlertDialog, 'Sifre'), findsOneWidget);

      await t.enterText(find.byType(TextField), 'abcd');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(b.text, 'abcd');
      expect(find.text('uzb'), findsOneWidget);
      expect(find.text('••••'), findsOneWidget);
      expect(find.text('abcd'), findsNothing);
    });

    testWidgets('Geri ile kapaninca yazilan metin korunur, OK klavyeyi yeniden acar',
        (t) async {
      final a = TextEditingController(), b = TextEditingController();
      await t.pumpWidget(_app(true, a, b));

      await t.tap(find.text('Birinci'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'xyz');
      // Geri: pencereyi kapat.
      final nav = Navigator.of(t.element(find.byType(AlertDialog)));
      nav.pop();
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(a.text, 'xyz');

      // Yeniden ac: klavye (giris baglantisi) yeniden gelir.
      await t.tap(find.text('xyz'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(t.testTextInput.isVisible, isTrue);
    });
  });
}
