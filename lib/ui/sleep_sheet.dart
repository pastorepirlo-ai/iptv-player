import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/library_prefs.dart';
import '../state/app_state.dart';

/// Uyku taymeri: secilen sure sonunda oynatma duraklatilir.
void showSleepSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const _SleepSheet(),
  );
}

class _SleepSheet extends StatelessWidget {
  const _SleepSheet();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final left = app.sleepRemaining;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Uyku zamanlayıcısı',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              left == null
                  ? 'Kapalı. Süre dolunca yayın duraklatılır.'
                  : 'Kalan: ${formatRemaining(left)}. Süre dolunca yayın duraklatılır.',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in kSleepChoices)
                  ActionChip(
                    label: Text('$m dk'),
                    onPressed: () {
                      app.setSleepTimer(m);
                      Navigator.pop(context);
                    },
                  ),
                if (left != null)
                  ActionChip(
                    avatar: const Icon(Icons.close, size: 16),
                    label: const Text('Kapat'),
                    onPressed: () {
                      app.setSleepTimer(null);
                      Navigator.pop(context);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
