import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/play_options.dart';
import '../state/app_state.dart';

/// Oynaticida "daha fazla" menusu: oynatma hizi, yayini yenile, istatistik.
void showPlayMoreSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const _PlayMoreSheet(),
  );
}

class _PlayMoreSheet extends StatelessWidget {
  const _PlayMoreSheet();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final live = app.current?.type == ContentType.live;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!live) ...[
              const Text(
                'Oynatma hızı',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in kSpeedChoices)
                    ChoiceChip(
                      label: Text(formatSpeed(v)),
                      selected: app.speed == v,
                      onSelected: (_) => app.setSpeed(v),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (live)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.refresh),
                title: const Text('Yayını yenile'),
                subtitle: const Text('Yayın donduysa ya da koptuysa yeniden bağlanır'),
                onTap: () {
                  app.reloadStream();
                  Navigator.pop(context);
                },
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.analytics_outlined),
              title: const Text('Yayın bilgisi'),
              subtitle: const Text('Görüntü, ses, hız ve atlanan kare sayısı'),
              value: app.showStats,
              onChanged: (_) => app.toggleStats(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Oynatici uzerinde saniyede bir yenilenen istatistik kutusu.
class StatsPanel extends StatefulWidget {
  const StatsPanel({super.key});

  @override
  State<StatsPanel> createState() => _StatsPanelState();
}

class _StatsPanelState extends State<StatsPanel> {
  Timer? _timer;
  List<String> _lines = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_busy) return;
    _busy = true;
    try {
      final app = context.read<AppState>();
      final stats = await app.readStats();
      if (mounted) {
        setState(() => _lines = [
              ...statsLines(stats, choice: app.decoderChoiceLabel),
              reliabilityLine(app.stallCount, app.reconnectCount),
              app.modeStatsLine,
              app.guardStatsLine,
            ]);
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xCC000000),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _lines.isEmpty ? 'Bilgi alınıyor…' : _lines.join('\n'),
        style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.35),
      ),
    );
  }
}
