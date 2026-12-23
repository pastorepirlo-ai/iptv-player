import 'package:flutter/material.dart';

import '../changelog.dart';
import '../services/updater.dart';
import '../state/update_controller.dart';
import '../version.dart';

/// Surum numarasi, guncelleme denetimi ve surum gecmisi.
Future<void> showVersionDialog(BuildContext context, {String? notice}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _VersionDialog(notice: notice),
  );
}

class _VersionDialog extends StatefulWidget {
  const _VersionDialog({this.notice});

  final String? notice;

  @override
  State<_VersionDialog> createState() => _VersionDialogState();
}

class _VersionDialogState extends State<_VersionDialog> {
  final UpdateController _u = UpdateController();

  @override
  void dispose() {
    _u.dispose();
    super.dispose();
  }

  Widget _update(BuildContext context) {
    if (_u.platform == null) return const SizedBox.shrink();
    final r = _u.release;
    switch (_u.phase) {
      case UpdatePhase.checking:
        return const _Row(spinner: true, text: 'Denetleniyor…');
      case UpdatePhase.upToDate:
        return const _Row(text: 'En son sürümü kullanıyorsun.');
      case UpdatePhase.downloading:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('İndiriliyor… ${(_u.progress * 100).round()}%'),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: _u.progress),
          ],
        );
      case UpdatePhase.installing:
        return const _Row(spinner: true, text: 'Kuruluyor…');
      case UpdatePhase.available:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Yeni sürüm: ${r?.version}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (_u.message != null) Text(_u.message!),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: _u.downloadAndInstall,
              child: Text(
                _u.platform == UpdatePlatform.windows
                    ? 'İndir ve kur (uygulama yeniden açılır)'
                    : 'İndir ve kur',
              ),
            ),
          ],
        );
      case UpdatePhase.error:
        return Text(
          _u.message ?? 'Hata',
          style: const TextStyle(color: Colors.redAccent),
        );
      case UpdatePhase.idle:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Dugmeler de duruma bagli: tum pencere dinler. Kurulum surerken (dosyalar
    // degisirken) pencere kapanmaz; indirirken kapatmak indirmeyi iptal eder.
    return ListenableBuilder(
      listenable: _u,
      builder: (context, _) => PopScope(
        canPop: _u.phase != UpdatePhase.installing,
        child: _dialog(context),
      ),
    );
  }

  Widget _dialog(BuildContext context) {
    return AlertDialog(
      title: const Text(kAppName),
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
              if (widget.notice != null) ...[
                const SizedBox(height: 6),
                Text(widget.notice!),
              ],
              if (_u.platform != null) ...[
                const SizedBox(height: 10),
                _update(context),
                const SizedBox(height: 6),
                OutlinedButton(
                  onPressed: _u.busy ? null : _u.check,
                  child: const Text('Güncellemeleri denetle'),
                ),
              ],
              const SizedBox(height: 14),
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
          onPressed: _u.phase == UpdatePhase.installing
              ? null
              : () => Navigator.of(context).pop(),
          child: Text(
            _u.phase == UpdatePhase.downloading ? 'İptal' : 'Kapat',
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.text, this.spinner = false});

  final String text;
  final bool spinner;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (spinner) ...[
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
        ],
        Flexible(child: Text(text)),
      ],
    );
  }
}
