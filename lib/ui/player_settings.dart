import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';

BoxFit fitOf(ScaleMode m) {
  switch (m) {
    case ScaleMode.fit:
      return BoxFit.contain;
    case ScaleMode.fill:
      return BoxFit.cover;
    case ScaleMode.stretch:
    case ScaleMode.r169:
    case ScaleMode.r43:
      return BoxFit.fill;
  }
}

double? aspectOf(ScaleMode m) {
  switch (m) {
    case ScaleMode.r169:
      return 16 / 9;
    case ScaleMode.r43:
      return 4 / 3;
    case ScaleMode.fit:
    case ScaleMode.fill:
    case ScaleMode.stretch:
      return null;
  }
}

const _scaleLabels = {
  ScaleMode.fit: 'Sığdır',
  ScaleMode.fill: 'Doldur',
  ScaleMode.stretch: 'Uzat',
  ScaleMode.r169: '16:9',
  ScaleMode.r43: '4:3',
};

const _pictureLabels = {
  'brightness': 'Parlaklık',
  'contrast': 'Kontrast',
  'saturation': 'Doygunluk',
  'gamma': 'Gama',
  'hue': 'Renk tonu',
};

void showPlayerSettings(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const _SettingsSheet(),
  );
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Ekran ölçeklendirme',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final e in _scaleLabels.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: app.scaleMode == e.key,
                    onSelected: (_) => app.setScaleMode(e.key),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text('Renk ayarları',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                TextButton(
                  onPressed: app.resetPicture,
                  child: const Text('Sıfırla'),
                ),
              ],
            ),
            for (final e in _pictureLabels.entries)
              Row(
                children: [
                  SizedBox(width: 92, child: Text(e.value)),
                  Expanded(
                    child: Slider(
                      value: (app.picture[e.key] ?? 0).toDouble(),
                      min: -100,
                      max: 100,
                      divisions: 200,
                      onChanged: (v) => app.setPicture(e.key, v.round()),
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    child: Text(
                      '${app.picture[e.key] ?? 0}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(color: Colors.white54),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 4),
            const Text(
              'Kısayol: A tuşu ölçeklendirme modunu değiştirir.',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
