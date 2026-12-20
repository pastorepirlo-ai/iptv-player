import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/app_settings.dart';
import '../services/diagnostics.dart';
import '../services/library_prefs.dart';
import '../services/refresh_policy.dart';
import '../services/xtream_api.dart';
import '../state/app_state.dart';
import '../version.dart';
import 'player_settings.dart';
import 'settings_extra.dart';
import 'sources_page.dart' show AddSourcePage;
import 'version_dialog.dart';

enum SettingsSection {
  playlists('Çalma listeleri', Icons.playlist_play),
  general('Genel', Icons.tune),
  player('Oynatıcı', Icons.play_circle_outline),
  troubleshoot('Sorun giderme', Icons.bug_report_outlined),
  about('Hakkında', Icons.info_outline);

  const SettingsSection(this.title, this.icon);

  final String title;
  final IconData icon;
}

/// Ayarlar: genis ekranda solda bolum listesi, sagda icerik; telefonda
/// bolum listesi ve her bolum ayri sayfa.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsSection _sel = SettingsSection.playlists;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900;
        final menu = ListView(
          children: [
            for (final s in SettingsSection.values)
              ListTile(
                leading: Icon(s.icon),
                title: Text(s.title),
                selected: wide && s == _sel,
                trailing: wide ? null : const Icon(Icons.chevron_right),
                onTap: () {
                  if (wide) {
                    setState(() => _sel = s);
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _SectionScaffold(section: s),
                      ),
                    );
                  }
                },
              ),
          ],
        );
        return Scaffold(
          appBar: AppBar(title: const Text('Ayarlar')),
          body: wide
              ? Row(
                  children: [
                    SizedBox(width: 260, child: menu),
                    const VerticalDivider(width: 1),
                    Expanded(child: _SectionBody(section: _sel)),
                  ],
                )
              : menu,
        );
      },
    );
  }
}

class _SectionScaffold extends StatelessWidget {
  const _SectionScaffold({required this.section});

  final SettingsSection section;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(section.title)),
      body: _SectionBody(section: section),
    );
  }
}

class _SectionBody extends StatelessWidget {
  const _SectionBody({required this.section});

  final SettingsSection section;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    switch (section) {
      case SettingsSection.playlists:
        child = const _PlaylistsSection();
      case SettingsSection.general:
        child = const _GeneralSection();
      case SettingsSection.player:
        child = const _PlayerSection();
      case SettingsSection.troubleshoot:
        child = const _TroubleshootSection();
      case SettingsSection.about:
        child = const _AboutSection();
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: child,
      ),
    );
  }
}

const TextStyle _hint = TextStyle(fontSize: 12, color: Colors.white54);
const TextStyle _heading = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);

IconData _typeIcon(SourceType t) {
  switch (t) {
    case SourceType.m3uUrl:
      return Icons.link;
    case SourceType.m3uFile:
      return Icons.insert_drive_file_outlined;
    case SourceType.xtream:
      return Icons.dns_outlined;
  }
}

String _typeLabel(SourceType t) {
  switch (t) {
    case SourceType.m3uUrl:
      return 'M3U linki';
    case SourceType.m3uFile:
      return 'M3U dosyası';
    case SourceType.xtream:
      return 'Xtream';
  }
}

// ------------------------------------------------------------ Çalma listeleri

class _PlaylistsSection extends StatelessWidget {
  const _PlaylistsSection();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (app.sources.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('Henüz liste yok.'),
          ),
        for (final s in app.sources) _SourceTile(source: s),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AddSourcePage()),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Liste ekle'),
            ),
            OutlinedButton.icon(
              onPressed:
                  (app.active == null || app.loading) ? null : () => app.refresh(),
              icon: const Icon(Icons.refresh),
              label: const Text('Etkin listeyi yenile'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Yıldız: uygulama açılırken bu liste açılır. Liste kendiliğinden '
          'yenilenmez; yenilemek için bu düğmeye ya da ⟳ simgesine bas. Yenileme, '
          'etkin listenin kanallarını ve yayın akışını (EPG) yeniden yükler.'
          '${app.listUpdatedAt == null ? '' : '\nSon güncelleme: ${updateWhen(app.listUpdatedAt!, DateTime.now())}'}',
          style: _hint,
        ),
      ],
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source});

  final PlaylistSource source;

  Future<void> _confirmDelete(BuildContext context, AppState app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Liste silinsin mi?'),
        content: Text(
          '${source.name}\n\nKayıtlı şifre ve önbellek de silinir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok == true) await app.removeSource(source);
  }

  void _edit(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EditSourcePage(source: source)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final isActive = app.active?.id == source.id;
    final isDefault = app.settings.defaultSourceId == source.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(_typeIcon(source.type)),
        title: Text(source.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text([
          _typeLabel(source.type),
          if (isActive) 'Etkin',
          if (isDefault) 'Açılışta açılır',
        ].join(' · ')),
        onTap: () => _edit(context),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: isDefault
                  ? 'Açılış listesi: kaldır'
                  : 'Uygulama açılırken bu listeyi aç',
              icon: Icon(isDefault ? Icons.star : Icons.star_border),
              onPressed: () => app.setDefaultSource(isDefault ? null : source.id),
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'open') {
                  app.selectSource(source);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                } else if (v == 'edit') {
                  _edit(context);
                } else if (v == 'delete') {
                  _confirmDelete(context, app);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'open', child: Text('Bu listeyi aç')),
                PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                PopupMenuItem(value: 'delete', child: Text('Sil')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Liste duzenleme: ad, adres/sunucu, kullanici adi, sifre ve EPG adresi.
/// Kayitli sifre ekranda gosterilmez; bos birakilirsa mevcut sifre korunur.
class EditSourcePage extends StatefulWidget {
  const EditSourcePage({super.key, required this.source});

  final PlaylistSource source;

  @override
  State<EditSourcePage> createState() => _EditSourcePageState();
}

class _EditSourcePageState extends State<EditSourcePage> {
  late final TextEditingController _name =
      TextEditingController(text: widget.source.name);
  late final TextEditingController _url =
      TextEditingController(text: widget.source.url);
  late final TextEditingController _user =
      TextEditingController(text: widget.source.username ?? '');
  final TextEditingController _pass = TextEditingController();
  late final TextEditingController _epg =
      TextEditingController(text: widget.source.epgUrl ?? '');
  bool _busy = false;
  String? _error;
  SourceCheck? _check;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    _epg.dispose();
    super.dispose();
  }

  /// Formdaki degerlerden liste olusturur; gecersizse hata yazar ve null doner.
  PlaylistSource? _build() {
    final s = widget.source;
    final name = _name.text.trim().isEmpty ? s.name : _name.text.trim();
    final epg = _epg.text.trim();
    final epgOrNull = epg.isEmpty ? null : epg;
    if (s.type == SourceType.m3uUrl) {
      final u = _url.text.trim();
      if (!u.startsWith('http://') && !u.startsWith('https://')) {
        setState(() => _error = 'Geçerli bir http(s) adresi gir');
        return null;
      }
      return PlaylistSource(
        id: s.id,
        name: name,
        type: s.type,
        url: u,
        epgUrl: epgOrNull,
      );
    }
    if (s.type == SourceType.xtream) {
      if (_url.text.trim().isEmpty || _user.text.trim().isEmpty) {
        setState(() => _error = 'Sunucu ve kullanıcı adı gerekli');
        return null;
      }
      final pass = _pass.text.isEmpty ? (s.password ?? '') : _pass.text;
      if (pass.isEmpty) {
        setState(() => _error = 'Şifre gerekli');
        return null;
      }
      return PlaylistSource(
        id: s.id,
        name: name,
        type: s.type,
        url: XtreamApi.normalizeServer(_url.text),
        username: _user.text.trim(),
        password: pass,
        epgUrl: epgOrNull,
      );
    }
    return PlaylistSource(
      id: s.id,
      name: name,
      type: s.type,
      url: s.url,
      epgUrl: epgOrNull,
    );
  }

  Future<void> _test() async {
    final src = _build();
    if (src == null) return;
    final app = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
      _check = null;
    });
    final r = await app.testSource(src);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _check = r;
    });
  }

  Future<void> _save() async {
    final src = _build();
    if (src == null) return;
    final app = context.read<AppState>();
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await app.updateSource(src);
    if (!mounted) return;
    if (err == null) {
      nav.pop();
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.source;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('${_typeLabel(s.type)} düzenle')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Ad',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              if (s.type == SourceType.m3uUrl)
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'M3U adresi',
                    border: OutlineInputBorder(),
                  ),
                ),
              if (s.type == SourceType.m3uFile)
                const Text(
                  'Bu liste bir dosyadan içe aktarıldı; dosya yolu değiştirilemez.',
                  style: _hint,
                ),
              if (s.type == SourceType.xtream) ...[
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Sunucu adresi',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _user,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Kullanıcı adı',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pass,
                  obscureText: true,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Yeni şifre',
                    helperText: 'Boş bırakırsan mevcut şifre korunur',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _epg,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'EPG (XMLTV) adresi — isteğe bağlı',
                  helperText: 'Boş bırakırsan listenin kendi EPG adresi kullanılır',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_check != null) ...[
                const SizedBox(height: 12),
                Text(
                  _check!.message,
                  style: TextStyle(
                    color: _check!.ok ? Colors.greenAccent : scheme.error,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _test,
                    icon: const Icon(Icons.wifi_tethering),
                    label: const Text('Bağlantıyı test et'),
                  ),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Kaydet'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------- Genel

String _sectionLabel(ContentType t) {
  switch (t) {
    case ContentType.live:
      return 'Canlı TV';
    case ContentType.movie:
      return 'Filmler';
    case ContentType.series:
      return 'Diziler';
  }
}

class _GeneralSection extends StatelessWidget {
  const _GeneralSection();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Başlangıç bölümü', style: _heading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final t in ContentType.values)
              ChoiceChip(
                label: Text(_sectionLabel(t)),
                selected: s.startSection == t,
                onSelected: (_) =>
                    app.updateSettings(s.copyWith(startSection: t)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Uygulama açılırken ve liste değiştirirken bu bölüm açılır. '
          'Listede içeriği yoksa dolu olan bölüme geçilir.',
          style: _hint,
        ),
        const SizedBox(height: 24),
        const Text('Gizli kategoriler', style: _heading),
        const SizedBox(height: 6),
        const Text(
          'Kategoriyi gizlemek için kenar çubuğunda üzerine uzun bas '
          '(Windows\'ta sağ tık). Ülke adına uzun basarsan o ülkenin tüm '
          'kategorileri gizlenir.',
          style: _hint,
        ),
        const SizedBox(height: 8),
        _HiddenCategories(app: app),
        const SizedBox(height: 24),
        const LibraryExtraSettings(),
        const SizedBox(height: 24),
        const _TmdbCard(),
      ],
    );
  }
}

class _TmdbCard extends StatefulWidget {
  const _TmdbCard();

  @override
  State<_TmdbCard> createState() => _TmdbCardState();
}

class _TmdbCardState extends State<_TmdbCard> {
  final TextEditingController _key = TextEditingController();
  bool _busy = false;
  String? _msg;
  bool _ok = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save(AppState app, String? key) async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    final err = await app.setTmdbKey(key);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _ok = err == null;
      _msg = err ?? (app.tmdbEnabled ? 'Anahtar çalışıyor ve kaydedildi.' : 'Anahtar silindi.');
      if (err == null) _key.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Film ve dizi bilgisi (TMDb)', style: _heading),
        const SizedBox(height: 6),
        const Text(
          'Sağlayıcı bir filmin ya da dizinin konusunu vermezse TMDb\'den alınır. '
          'Ücretsiz anahtarı themoviedb.org sitesinde hesabınla Ayarlar → API '
          'bölümünden alabilirsin ("API Anahtarı" ya da "API Okuma Erişim Belirteci" olur). '
          'TMDb\'ye yalnızca film/dizi adı ve yıl gönderilir; liste adresin, kullanıcı adın '
          've şifren gönderilmez.',
          style: _hint,
        ),
        const SizedBox(height: 10),
        Text(
          app.tmdbEnabled ? 'Durum: anahtar kayıtlı' : 'Durum: anahtar yok',
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _key,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: app.tmdbEnabled ? 'Yeni anahtar' : 'TMDb anahtarı',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: (_busy || _key.text.trim().isEmpty)
                  ? null
                  : () => _save(app, _key.text),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Kaydet ve test et'),
            ),
            if (app.tmdbEnabled)
              OutlinedButton(
                onPressed: _busy ? null : () => _save(app, null),
                child: const Text('Anahtarı sil'),
              ),
          ],
        ),
        if (_msg != null) ...[
          const SizedBox(height: 8),
          Text(_msg!, style: TextStyle(color: _ok ? Colors.greenAccent : scheme.error)),
        ],
        const SizedBox(height: 10),
        const Text(
          'Bu ürün TMDB API\'sini kullanır ancak TMDB tarafından onaylanmamıştır.',
          style: _hint,
        ),
      ],
    );
  }
}

String _typeName(ContentType t) => _sectionLabel(t);

class _HiddenCategories extends StatelessWidget {
  const _HiddenCategories({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final k in app.hiddenCats.toList()..sort())
        if (parseHiddenKey(k) != null) (k, parseHiddenKey(k)!),
    ];
    if (items.isEmpty) return const Text('Gizlenen kategori yok.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (key, h) in items)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              h.country == kCats ? h.group : '${h.country} · ${h.group}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(_typeName(h.type)),
            trailing: TextButton(
              onPressed: () => app.unhideCategory(key),
              child: const Text('Geri getir'),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: app.unhideAll,
            child: const Text('Hepsini göster'),
          ),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------------- Oynatıcı

class _PlayerSection extends StatelessWidget {
  const _PlayerSection();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = app.settings;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sonraki bölümü otomatik oynat'),
          subtitle: const Text('Dizide bölüm bitince sıradaki bölüme geçer'),
          value: s.autoPlayNext,
          onChanged: (v) => app.updateSettings(s.copyWith(autoPlayNext: v)),
        ),
        const SizedBox(height: 12),
        const Text('İleri / geri atlama süresi', style: _heading),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final v in kSkipChoices)
              ButtonSegment<int>(value: v, label: Text('$v sn')),
          ],
          selected: {s.skipSeconds},
          onSelectionChanged: (x) =>
              app.updateSettings(s.copyWith(skipSeconds: x.first)),
        ),
        const SizedBox(height: 6),
        const Text(
          'Film ve dizilerde ok tuşları ve oynatıcıdaki atlama düğmeleri için.',
          style: _hint,
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.tune),
          title: const Text('Görüntü ayarları'),
          subtitle: const Text('Ölçeklendirme ve renk'),
          onTap: () => showPlayerSettings(context),
        ),
        const PlayerExtraSettings(),
      ],
    );
  }
}

// ---------------------------------------------------------------- Sorun giderme

String _hms(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

String _dm(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}.${two(t.month)}';
}

class _TroubleshootSection extends StatelessWidget {
  const _TroubleshootSection();

  Future<void> _copy(BuildContext context, AppState app) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: await app.diagnosticReport()));
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Rapor panoya kopyalandı. Adres ve şifre içermez.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final errs = app.playerErrors.reversed.toList();
    final sum = app.journalSummary;
    final events = app.journal.reversed.take(30).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (app.previousSessionLine != null) ...[
          const Text('Önceki oturumun son kaydı', style: _heading),
          const SizedBox(height: 8),
          Text(app.previousSessionLine!),
          const SizedBox(height: 4),
          const Text(
            'Uygulama beklenmedik kapandıysa kapanmadan önceki son değerler burada görünür. '
            'Bellek çok yüksekse (birkaç GB) sebep bellek şişmesi olabilir.',
            style: _hint,
          ),
          const Divider(height: 32),
        ],
        const Text('Takılma geçmişi (son 24 saat)', style: _heading),
        const SizedBox(height: 8),
        Text(sum.verdict),
        if (sum.total > 0) Text(sum.line, style: _hint),
        const SizedBox(height: 4),
        const Text(
          'Bu bir tahmindir: "ağ" denen bir olay cihaz kaynaklı da olabilir. '
          'Kayıtta adres, kullanıcı adı ya da şifre yoktur; son 7 gün saklanır.',
          style: _hint,
        ),
        for (final e in events)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(e.channel, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${_dm(e.time)} ${_hms(e.time)} · ${e.kind.label}'
                '${e.detail.isEmpty ? '' : ' · ${e.detail}'}'),
          ),
        if (events.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: app.clearJournal,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Geçmişi temizle'),
            ),
          ),
        const SizedBox(height: 24),
        const Text('Son oynatma hataları', style: _heading),
        const SizedBox(height: 8),
        if (errs.isEmpty) const Text('Kayıtlı hata yok.'),
        for (final e in errs)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(e.channel, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${_hms(e.time)} · ${e.message}'),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _copy(context, app),
              icon: const Icon(Icons.copy),
              label: const Text('Raporu kopyala'),
            ),
            OutlinedButton.icon(
              onPressed: errs.isEmpty ? null : app.clearPlayerErrors,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Kaydı temizle'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Rapor; sürüm, sistem, ayarlar ve hata kaydını içerir. Sunucu adresi, '
          'kullanıcı adı ve şifre içermez.',
          style: _hint,
        ),
      ],
    );
  }
}

// -------------------------------------------------------------------- Hakkında

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(kAppName, style: _heading),
        const SizedBox(height: 4),
        Text('Sürüm $kAppVersion (derleme $kAppBuild)'),
        const SizedBox(height: 12),
        const Text(
          'Windows ve Android için kişisel kullanıma yönelik IPTV oynatıcı. '
          'Giriş bilgileri şifreli depoda saklanır.',
          style: _hint,
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => showVersionDialog(context, notice: app.updateNotice),
            icon: const Icon(Icons.system_update_alt),
            label: const Text('Sürüm ve yenilikler / güncelleme'),
          ),
        ),
      ],
    );
  }
}
