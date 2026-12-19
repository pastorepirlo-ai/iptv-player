import 'package:flutter/material.dart';

import '../changelog.dart';
import '../version.dart';

/// Surum numarasi ve surum gecmisi.
Future<void> showVersionDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('IPTV Oynatıcı'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sürüm $kAppVersion (derleme $kAppBuild)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final e in kChangelog) ...[
                Text(
                  '${e.version} · ${e.date}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 4),
                for (final item in e.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('• $item', style: const TextStyle(fontSize: 13)),
                  ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Kapat'),
        ),
      ],
    ),
  );
}
