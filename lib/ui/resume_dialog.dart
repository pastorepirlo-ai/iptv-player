import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/library_prefs.dart';
import '../state/app_state.dart';

/// Kayitli "kaldigi yer" varsa sorar. true: devam et, false: bastan basla,
/// null: vazgecti (hicbir sey oynatilmaz). Kayit yoksa sormadan true doner.
Future<bool?> askResume(
  BuildContext context, {
  required String key,
  required String name,
}) async {
  final pos = context.read<AppState>().savedPosition(key);
  if (pos == null) return true;
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Kaldığın yerden devam edilsin mi?'),
      content: Text('$name\n\nKaldığın yer: ${formatClock(pos)}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Baştan başla'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Devam et'),
        ),
      ],
    ),
  );
}
