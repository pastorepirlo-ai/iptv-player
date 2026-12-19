import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/app_settings.dart';
import '../services/play_options.dart';
import '../state/app_state.dart';

const TextStyle _hint = TextStyle(fontSize: 12, color: Colors.white54);
const TextStyle _heading = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);

/// Ayarlar > Oynatici: baglanti, tampon, cozucu ve User-Agent.
class PlayerExtraSettings extends StatelessWidget {
  const PlayerExtraSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        const Text('Bağlantı ve takılma koruması', style: _heading),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            icon: const Icon(Icons.shield_outlined),
            label: const Text('Kararlı yayın ayarlarını uygula'),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await app.updateSettings(s.copyWith(
                autoReconnect: true,
                reconnectTries: 5,
                reconnectDelaySec: 2,
                stallSeconds: 12,
                netTimeoutSec: 20,
                ffReconnect: true,
                bufferProfile: BufferProfile.large,
              ));
              messenger.showSnackBar(const SnackBar(
                content: Text(
                    'Uygulandı: yeniden bağlanma 5x, takılma bekçisi 12 sn, büyük arabellek.'),
              ));
            },
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Yeniden bağlanma, takılma bekçisi, ağ zaman aşımı ve büyük arabelleği bir '
          'seferde önerilen değerlere getirir.',
          style: _hint,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Canlı yayın koparsa yeniden bağlan'),
          subtitle: const Text('Yayın kesilince kendiliğinden tekrar dener'),
          value: s.autoReconnect,
          onChanged: (v) => app.updateSettings(s.copyWith(autoReconnect: v)),
        ),
        if (s.autoReconnect) ...[
          const Text('Deneme sayısı'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final n in const [1, 2, 3, 5, 8, 10])
                ChoiceChip(
                  label: Text('$n'),
                  selected: s.reconnectTries == n,
                  onSelected: (_) =>
                      app.updateSettings(s.copyWith(reconnectTries: n)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('Denemeler arası bekleme'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final n in const [1, 2, 3, 5, 10])
                ChoiceChip(
                  label: Text('$n sn'),
                  selected: s.reconnectDelaySec == n,
                  onSelected: (_) =>
                      app.updateSettings(s.copyWith(reconnectDelaySec: n)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Yayın 30 saniye kesintisiz sürerse deneme sayacı sıfırlanır. '
            'Otomatik biçimde ikinci denemede diğer adres (TS ↔ HLS) denenir. '
            'Oynatıcıdaki ⋮ menüsünden yayını elle de yenileyebilirsin.',
            style: _hint,
          ),
          const SizedBox(height: 14),
          const Text('Takılma bekçisi'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final n in kStallChoices)
                ChoiceChip(
                  label: Text(n == 0 ? 'Kapalı' : '$n sn'),
                  selected: s.stallSeconds == n,
                  onSelected: (_) =>
                      app.updateSettings(s.copyWith(stallSeconds: n)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Canlı yayında görüntü bu kadar saniye ilerlemezse (bağlantı sessizce '
            'takıldıysa) yayın kendiliğinden yeniden bağlanır. Duraklattığında karışmaz. '
            'Kısa değer daha hızlı kurtarır ama yavaş açılan kanalda gereksiz yenileme yapabilir.',
            style: _hint,
          ),
        ],
        const SizedBox(height: 14),
        const Text('Ağ zaman aşımı'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final n in kNetTimeoutChoices)
              ChoiceChip(
                label: Text('$n sn'),
                selected: s.netTimeoutSec == n,
                onSelected: (_) =>
                    app.updateSettings(s.copyWith(netTimeoutSec: n)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Sunucu veri göndermeyi bıraktığında bağlantının ne kadar sonra '
          'hata vereceği (60 sn: eski davranış). Kısa değer takılmayı daha çabuk fark eder.',
          style: _hint,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Kısa kopmalarda bağlantıyı sürdür'),
          subtitle: const Text(
              'ffmpeg bağlantı koparsa yayını kesmeden yeniden bağlanır. Sonraki yayında etkili olur'),
          value: s.ffReconnect,
          onChanged: (v) => app.updateSettings(s.copyWith(ffReconnect: v)),
        ),
        const Divider(height: 32),
        const Text('Yayın arabelleği', style: _heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final b in BufferProfile.values)
              ChoiceChip(
                label: Text(b.label),
                selected: s.bufferProfile == b,
                onSelected: (_) =>
                    app.updateSettings(s.copyWith(bufferProfile: b)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${s.bufferProfile.hint}. Kesilen yayınlarda büyük arabelleği dene; '
          'sonraki yayında etkili olur.',
          style: _hint,
        ),
        const Divider(height: 32),
        const Text('Canlı yayın biçimi', style: _heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final f in LiveFormat.values)
              ChoiceChip(
                label: Text(f.label),
                selected: s.liveFormat == f,
                onSelected: (_) => app.updateSettings(s.copyWith(liveFormat: f)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${s.liveFormat.hint}. Yalnızca Xtream listelerinde geçerlidir.',
          style: _hint,
        ),
        const Divider(height: 32),
        const Text('Görüntü çözücü', style: _heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final h in HwDec.values)
              ChoiceChip(
                label: Text(h.label),
                selected: s.hwdec == h,
                onSelected: (_) => app.updateSettings(s.copyWith(hwdec: h)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${s.hwdec.hint}. Görüntü donuyor, bozuluyor ya da siyah kalıyorsa '
          '"Uyumlu"yu dene. Sonraki yayında etkili olur.',
          style: _hint,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Görüntü şeritlerini gider (deinterlace)'),
          subtitle: const Text('Eski, taramalı (interlaced) yayınlar için'),
          value: s.deinterlace,
          onChanged: (v) => app.updateSettings(s.copyWith(deinterlace: v)),
        ),
        const Divider(height: 32),
        const _UserAgentField(),
      ],
    );
  }
}

class _UserAgentField extends StatefulWidget {
  const _UserAgentField();

  @override
  State<_UserAgentField> createState() => _UserAgentFieldState();
}

class _UserAgentFieldState extends State<_UserAgentField> {
  late final TextEditingController _c;
  String? _msg;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(
      text: context.read<AppState>().settings.userAgent ?? '',
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = context.read<AppState>();
    final raw = _c.text;
    if (raw.trim().isEmpty) {
      await app.updateSettings(app.settings.copyWith(clearUserAgent: true));
      if (!mounted) return;
      setState(() => _msg = 'Varsayılan User-Agent kullanılacak.');
      return;
    }
    final ua = cleanUserAgent(raw);
    if (ua == null) {
      setState(() => _msg = 'Geçersiz: en çok 200 karakter, satır sonu olmamalı.');
      return;
    }
    await app.updateSettings(app.settings.copyWith(userAgent: ua));
    if (!mounted) return;
    setState(() => _msg = 'Kaydedildi. Sonraki yayında ve liste yenilemede kullanılır.');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('User-Agent', style: _heading),
        const SizedBox(height: 8),
        TextField(
          controller: _c,
          maxLength: 200,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: kUserAgent,
            counterText: '',
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Bazı sağlayıcılar yalnızca belirli oynatıcılara izin verir. Boş bırakırsan '
          'varsayılan kullanılır. Kanalın kendi User-Agent\'ı varsa o öncelikli olur.',
          style: _hint,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.tonal(onPressed: _save, child: const Text('Kaydet')),
            const SizedBox(width: 12),
            Expanded(
              child: Text(_msg ?? '', style: _hint),
            ),
          ],
        ),
      ],
    );
  }
}

/// Ayarlar > Genel: varsayilan dil, EPG saat kaydirma ve yedek.
class LibraryExtraSettings extends StatelessWidget {
  const LibraryExtraSettings({super.key});

  Widget _langChips(
    String? selected,
    void Function(String?) onPick,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        ChoiceChip(
          label: const Text('Otomatik'),
          selected: selected == null,
          onSelected: (_) => onPick(null),
        ),
        for (final e in kLangChoices.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: selected == e.key,
            onSelected: (_) => onPick(e.key),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Varsayılan ses dili', style: _heading),
        const SizedBox(height: 8),
        _langChips(
          s.audioLang,
          (k) => app.updateSettings(
            k == null ? s.copyWith(clearAudioLang: true) : s.copyWith(audioLang: k),
          ),
        ),
        const SizedBox(height: 16),
        const Text('Varsayılan altyazı dili', style: _heading),
        const SizedBox(height: 8),
        _langChips(
          s.subLang,
          (k) => app.updateSettings(
            k == null ? s.copyWith(clearSubLang: true) : s.copyWith(subLang: k),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Yayında bu dilde ses ya da altyazı varsa kendiliğinden seçilir. '
          'Altyazı dili seçilirse eşleşen altyazı otomatik gösterilir. '
          'Sonraki yayında etkili olur.',
          style: _hint,
        ),
        const SizedBox(height: 24),
        const Text('EPG saat kaydırma', style: _heading),
        const SizedBox(height: 4),
        Row(
          children: [
            IconButton.outlined(
              tooltip: '1 saat geri',
              icon: const Icon(Icons.remove),
              onPressed: s.epgShiftHours <= kMinEpgShift
                  ? null
                  : () => app.updateSettings(
                      s.copyWith(epgShiftHours: s.epgShiftHours - 1)),
            ),
            SizedBox(
              width: 80,
              child: Text(
                formatShift(s.epgShiftHours),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            IconButton.outlined(
              tooltip: '1 saat ileri',
              icon: const Icon(Icons.add),
              onPressed: s.epgShiftHours >= kMaxEpgShift
                  ? null
                  : () => app.updateSettings(
                      s.copyWith(epgShiftHours: s.epgShiftHours + 1)),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: s.epgShiftHours == 0
                  ? null
                  : () => app.updateSettings(s.copyWith(epgShiftHours: 0)),
              child: const Text('Sıfırla'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Program saatleri gerçek saatten kayıksa düzeltir (ör. +2 sa: programlar '
          '2 saat ileri alınır).',
          style: _hint,
        ),
        const SizedBox(height: 24),
        const _BackupCard(),
      ],
    );
  }
}

class _BackupCard extends StatefulWidget {
  const _BackupCard();

  @override
  State<_BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<_BackupCard> {
  String? _msg;
  bool _busy = false;

  Future<void> _export() async {
    final app = context.read<AppState>();
    final text = app.backupText();
    if (text == null) {
      setState(() => _msg =
          'Yedek hazırlanamadı: içinde gizli bilgi bulundu, güvenlik için iptal edildi.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _msg =
        'Yedek panoya kopyalandı. Bir yere (not defteri, e-posta) yapıştırıp sakla. '
        'Adres, kullanıcı adı ve şifre içermez.');
  }

  Future<void> _import() async {
    final app = context.read<AppState>();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = clip?.text;
    if (text == null || text.trim().isEmpty) {
      setState(() => _msg = 'Pano boş. Önce yedek metnini kopyala.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yedek geri yüklensin mi?'),
        content: const Text(
          'Panodaki yedek, ayarların ve eşleşen listelerin favori, kaldığı yer, '
          'gizli kategori ve izlendi bilgilerinin üzerine yazılır. Liste adresleri '
          've şifreler değişmez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Geri yükle'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final (_, msg) = await app.restoreBackup(text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = msg;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Yedek', style: _heading),
        const SizedBox(height: 6),
        const Text(
          'Ayarlar, favoriler, kaldığın yerler, gizli kategoriler ve izlendi '
          'işaretleri metin olarak panoya kopyalanır. Başka cihazda aynı adlı '
          'listeye geri yüklenir. Liste adresi, kullanıcı adı, şifre ve TMDb '
          'anahtarı yedeğe girmez.',
          style: _hint,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _export,
              icon: const Icon(Icons.copy),
              label: const Text('Yedeği kopyala'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _import,
              icon: const Icon(Icons.paste),
              label: const Text('Panodan geri yükle'),
            ),
          ],
        ),
        if (_msg != null) ...[
          const SizedBox(height: 8),
          Text(_msg!, style: _hint),
        ],
      ],
    );
  }
}
