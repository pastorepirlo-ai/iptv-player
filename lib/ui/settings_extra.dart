import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/app_settings.dart';
import '../services/mpv_args.dart';
import '../services/play_options.dart';
import '../services/refresh_policy.dart';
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
        const Text('Oynatma modu', style: _heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final m in PlayMode.values)
              ChoiceChip(
                label: Text(m.label),
                selected: s.playMode == m,
                onSelected: (_) => app.updateSettings(s.copyWith(playMode: m)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${s.playMode.hint} Aşağıda elle değiştirdiğin arabellek, takılma bekçisi, ağ '
          'zaman aşımı ve deneme sayısı moddan önceliklidir; "Standart" arabellek ve '
          'varsayılan değerlerde mod belirler.',
          style: _hint,
        ),
        const Divider(height: 32),
        const Text('Bağlantı ve takılma koruması', style: _heading),
        const SizedBox(height: 8),
        const Text(
          'Takılma koruması her zaman otomatik çalışır: yavaş tamponlamayı gerçek '
          'takılmadan ayırır, yayını gereksiz yere yeniden başlatmaz, görüntü donup '
          'ses sürerse çözücüyü toparlar. Burada ayarlanacak bir şey yok; aşağıdakiler '
          'yalnızca isteğe bağlı ince ayardır.',
          style: _hint,
        ),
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
            'İlk bekleme yukarıdaki süredir; sonraki denemelerde bekleme iki katına çıkar '
            '(en çok 20 sn). İnternet yokken deneme hakkı harcanmaz, bağlantı dönünce '
            'yeniden bağlanır (en çok 3 dk beklenir). '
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
            for (final h in HwDec.choices(windows: Platform.isWindows))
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
          title: Text(Platform.isWindows
              ? 'Görüntü şeritlerini her yayında gider (deinterlace)'
              : 'Görüntü şeritlerini gider (deinterlace)'),
          subtitle: Text(Platform.isWindows
              ? 'Geçmeli (1080i) yayınlar zaten kendiliğinden düzeltilir. Yalnızca '
                  'hareketli kenarlarda hâlâ yatay çizgi görüyorsan aç'
              : 'Eski, taramalı (interlaced) yayınlar için'),
          value: s.deinterlace,
          onChanged: (v) => app.updateSettings(s.copyWith(deinterlace: v)),
        ),
        const SizedBox(height: 4),
        const Text('Büyütme kalitesi'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final u in UpscaleFilter.values)
              ChoiceChip(
                label: Text(u.label),
                selected: s.upscale == u,
                onSelected: (_) => app.updateSettings(s.copyWith(upscale: u)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Görüntü ekrana büyütülürken kullanılır (ör. tam ekran). "Yüksek" daha keskin çizer ama '
          'ekran kartını daha çok yorar. Tam ekranda hareketli sahneler titriyor ya da kasıyorsa '
          '"Normal"i dene. Yayının kendi kalitesine dokunmaz.',
          style: _hint,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Film ve dizilerde keskin görüntü'),
          subtitle: const Text(
            'Görüntü tam ekrana daha keskin bir yöntemle sığdırılır; 4K HDR filmler daha canlı '
            'gösterilir. Film kasıyorsa kapat. '
            'Sonraki film ya da bölümde etkili olur.',
          ),
          value: s.sharpVod,
          onChanged: (v) => app.updateSettings(s.copyWith(sharpVod: v)),
        ),
        if (Platform.isWindows)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Canlı yayını da ekran boyutunda çiz (deneysel)'),
            subtitle: const Text(
              'Büyük ekranda bulanıklığı azaltmayı dener. Kasma ya da donma olursa kapat. '
              'Kanal ya da pencere boyutu değişince etkili olur.',
            ),
            value: s.renderFit,
            onChanged: (v) => app.updateSettings(s.copyWith(renderFit: v)),
          ),
        const Divider(height: 32),
        const Text('HDR ve görüntü kalitesi', style: _heading),
        const SizedBox(height: 8),
        const Text('HDR ton eşleme'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final t in HdrTone.values)
              ChoiceChip(
                label: Text(t.label),
                selected: s.hdrTone == t,
                onSelected: (_) => app.updateSettings(s.copyWith(hdrTone: t)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('Hedef ekran tepe parlaklığı'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final n in kTargetPeakChoices)
              ChoiceChip(
                label: Text(peakLabel(n)),
                selected: s.targetPeak == n,
                onSelected: (_) => app.updateSettings(s.copyWith(targetPeak: n)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('İşleme kalitesi'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final q in RenderQuality.values)
              ChoiceChip(
                label: Text(q.label),
                selected: s.renderQuality == q,
                onSelected: (_) => app.updateSettings(s.copyWith(renderQuality: q)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Ton eşleme, SDR ekranlarda HDR içeriği etkiler. Kalite seçeneği renkleri ve kenarları '
          'daha keskin çözer ama daha fazla GPU kullanır; zayıf telefonlarda ve TV kutularında '
          'takılma yapabilir. Windows\'ta varsayılan olarak Kalite seçilidir. Seçimi geri alınca '
          'eski değer döner.',
          style: _hint,
        ),
        const Divider(height: 32),
        const Text('Canlı geri sarma tamponu', style: _heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final n in kRewindChoices)
              ChoiceChip(
                label: Text(rewindLabel(n)),
                selected: s.liveRewindMin == n,
                onSelected: (_) => app.updateSettings(s.copyWith(liveRewindMin: n)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Açıkken canlı yayını geri sarıp duraklatabilirsin (oynatıcıda ±15 sn '
          'düğmeleri ve "Canlıya dön" çıkar). Yayın, izlemeye başladığın andan itibaren '
          'bellekte tutulur; kanal değişince sıfırlanır. Her dakika yaklaşık '
          '$kRewindMibPerMin MiB bellek kullanır, zayıf telefonlarda kapalı tut. '
          'Sağlayıcı sunucusu izin vermezse geri sarma çalışmayabilir. Sonraki yayında etkili olur.',
          style: _hint,
        ),
        if (Platform.isWindows) ...[
          const Divider(height: 32),
          const _AudioSection(),
        ],
        const Divider(height: 32),
        const _MpvArgsField(),
        const Divider(height: 32),
        const _UserAgentField(),
        const Divider(height: 32),
        const _ResetPlayerButton(),
      ],
    );
  }
}

/// Windows: ses cikis aygiti ve sikistirilmis ses gecisi (AC-3/E-AC-3/DTS).
class _AudioSection extends StatelessWidget {
  const _AudioSection();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    final devices = app.audioDevices;
    final saved = s.audioDevice;
    final missing = saved != null && !devices.any((d) => d.name == saved);
    final current = devices.any((d) => d.name == app.audioDeviceName)
        ? app.audioDeviceName
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ses çıkışı', style: _heading),
        const SizedBox(height: 8),
        const Text('Ses çıkış aygıtı'),
        DropdownButton<String>(
          isExpanded: true,
          value: current,
          hint: const Text('Sistem varsayılanı'),
          items: [
            for (final d in devices)
              DropdownMenuItem(
                value: d.name,
                child: Text(
                  d.description.isEmpty ? d.name : d.description,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) app.setAudioOutput(v == 'auto' ? null : v);
          },
        ),
        if (missing) ...[
          const SizedBox(height: 6),
          const Text(
            'Tercih edilen aygıt bağlı değil; sistem varsayılanı kullanılıyor.',
            style: _hint,
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bit akışı aktarımı (AC-3, E-AC-3, DTS)'),
          subtitle: const Text(
              'Sıkıştırılmış sesi alıcına gönderir; ses düzeyi ve sessize alma uygulama yerine alıcıdan denetlenir. Sonraki yayında etkili olur'),
          value: s.passthrough,
          onChanged: (v) => app.updateSettings(s.copyWith(passthrough: v)),
        ),
      ],
    );
  }
}

/// Elle yazilan guvenli mpv secenekleri + hazir dugmeler.
class _MpvArgsField extends StatefulWidget {
  const _MpvArgsField();

  @override
  State<_MpvArgsField> createState() => _MpvArgsFieldState();
}

class _MpvArgsFieldState extends State<_MpvArgsField> {
  late final TextEditingController _c;
  List<String> _problems = const [];
  String? _msg;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: context.read<AppState>().settings.mpvArgs);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _apply({bool reload = false}) async {
    final app = context.read<AppState>();
    final r = parseMpvArgs(_c.text);
    await app.updateSettings(app.settings.copyWith(mpvArgs: _c.text));
    if (reload && app.current?.type == ContentType.live) {
      await app.reloadStream();
    }
    if (!mounted) return;
    setState(() {
      _problems = r.problems;
      _msg = '${r.props.length} seçenek uygulandı.'
          '${r.problems.isEmpty ? '' : ' ${r.problems.length} satır atlandı.'}';
    });
  }

  Future<void> _clear() async {
    _c.clear();
    await _apply();
    if (!mounted) return;
    setState(() => _msg = 'Temizlendi; seçenekler eski değerine döndü.');
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<AppState>().current?.type == ContentType.live;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Gelişmiş mpv seçenekleri', style: _heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final p in kMpvPresets)
              ActionChip(
                label: Text(p.label),
                onPressed: () => setState(() {
                  _c.text = mergePreset(_c.text, p.lines);
                  _msg = 'Satırlar eklendi. Uygulamak için "Uygula"ya bas.';
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _c,
          minLines: 4,
          maxLines: 8,
          maxLength: kMpvArgMaxChars,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Her satıra bir seçenek (örnek: cache-secs=60)',
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Yalnızca güvenli listedeki seçenekler (önbellek, görüntü, ses, altyazı) '
          'kabul edilir; adres, kullanıcı adı ya da şifre yazma. Satırı silip uygulayınca '
          'eski değer döner (profile hariç; o, uygulama yeniden açılınca sıfırlanır). '
          'Önbellek seçenekleri sonraki yayında etkili olur. Bu metin yedeğe girmez.',
          style: _hint,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: () => _apply(),
              child: const Text('Uygula'),
            ),
            OutlinedButton(
              onPressed: live ? () => _apply(reload: true) : null,
              child: const Text('Uygula + yayını yenile'),
            ),
            TextButton(onPressed: _clear, child: const Text('Temizle')),
          ],
        ),
        if (_msg != null) ...[
          const SizedBox(height: 8),
          Text(_msg!, style: _hint),
        ],
        for (final p in _problems)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(p, style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
          ),
      ],
    );
  }
}

/// Yalnizca oynatici ayarlarini varsayilana dondurur.
class _ResetPlayerButton extends StatelessWidget {
  const _ResetPlayerButton();

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.restart_alt),
            label: const Text('Oynatıcı ayarlarını sıfırla'),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Oynatıcı ayarları sıfırlansın mı?'),
                  content: const Text(
                    'Çözücü, arabellek, bağlantı, HDR, ses ve gelişmiş mpv seçenekleri, '
                    'görüntü rengi ve ölçek varsayılana döner. Listeler, şifreler, '
                    'favoriler ve diğer ayarlar değişmez.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Vazgeç'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Sıfırla'),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              await app.resetPlayerSettings();
              messenger.showSnackBar(const SnackBar(
                content: Text('Oynatıcı ayarları varsayılana döndü.'),
              ));
            },
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Yalnızca oynatıcı ayarları sıfırlanır; sayfayı kapatıp açınca alanlar güncellenir.',
          style: _hint,
        ),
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
        const Text('Otomatik güncelleme', style: _heading),
        const SizedBox(height: 8),
        const Text('EPG (program rehberi)'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final h in kRefreshChoices)
              ChoiceChip(
                label: Text(refreshLabel(h)),
                selected: s.epgRefreshHours == h,
                onSelected: (_) => app.updateSettings(s.copyWith(epgRefreshHours: h)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('Kanal listesi'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final h in kRefreshChoices)
              ChoiceChip(
                label: Text(refreshLabel(h)),
                selected: s.listRefreshHours == h,
                onSelected: (_) => app.updateSettings(s.copyWith(listRefreshHours: h)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Uygulama açılırken kanal listesi hiçbir zaman kendiliğinden indirilmez: '
          'kayıtlı liste hemen açılır. Güncellemek için ⟳ düğmesine bas. Buradaki '
          'aralık yalnızca uygulama açık kalırken geçerlidir; "Kapalı" seçersen liste '
          'sadece sen yenilediğinde güncellenir. Film ve dizi kategorilerine bakarken '
          'liste yenilenmez, canlı bölüme dönünce yenilenir. Hata olursa sessizce 30 '
          'dakika sonra yeniden dener.\n'
          'EPG diske kaydedilir: açılırken kayıtlı rehber yeterince tazeyse '
          '(seçtiğin aralıktan genç, "Kapalı"da en çok 30 saatlik) yeniden indirilmez. '
          'Daha eskiyse açılışta bir kez sessizce indirilir.',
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
