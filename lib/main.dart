import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'state/app_state.dart';
import 'version.dart';
import 'ui/dpad_text_nav.dart';
import 'ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: const Size(1200, 720),
      minimumSize: const Size(480, 360),
      center: true,
      title: kAppName,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: const IptvApp(),
    ),
  );
}

class IptvApp extends StatelessWidget {
  const IptvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3D5AFE),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0B1020),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0B1020),
          surfaceTintColor: Colors.transparent,
        ),
        dividerColor: const Color(0x1FFFFFFF),
        // Kumanda (Android TV) ve klavye odagi: belirgin beyaz cerceve.
        // Dokunmatik ekranda odak cercevesi cikmaz.
        focusColor: const Color(0x40FFFFFF),
        iconButtonTheme: IconButtonThemeData(
          style: ButtonStyle(
            side: WidgetStateProperty.resolveWith<BorderSide?>(
              (states) => states.contains(WidgetState.focused)
                  ? const BorderSide(color: Colors.white, width: 2)
                  : null,
            ),
          ),
        ),
      ),
      // Android TV kumandasi: metin kutusundan yukari/asagi ile cikabilmek icin.
      builder: (context, child) => DpadTextNav(
        enabled: Platform.isAndroid,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const HomeScreen(),
    );
  }
}
