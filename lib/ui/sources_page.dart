import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/xtream_api.dart';
import '../state/app_state.dart';
import 'tv_text_field.dart';

class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key});

  static IconData _icon(SourceType t) {
    switch (t) {
      case SourceType.m3uUrl:
        return Icons.link;
      case SourceType.m3uFile:
        return Icons.insert_drive_file_outlined;
      case SourceType.xtream:
        return Icons.dns_outlined;
    }
  }

  static String _label(SourceType t) {
    switch (t) {
      case SourceType.m3uUrl:
        return 'M3U linki';
      case SourceType.m3uFile:
        return 'M3U dosyası';
      case SourceType.xtream:
        return 'Xtream';
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Kaynaklar')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Kaynak ekle'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AddSourcePage()),
        ),
      ),
      body: ListView(
        children: [
          for (final s in app.sources)
            ListTile(
              leading: Icon(_icon(s.type)),
              title: Text(s.name),
              subtitle: Text(_label(s.type)),
              selected: app.active?.id == s.id,
              onTap: () {
                app.selectSource(s);
                Navigator.of(context).pop();
              },
              trailing: IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Kaynak silinsin mi?'),
                      content: Text(s.name),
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
                  if (ok == true) await app.removeSource(s);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class AddSourcePage extends StatefulWidget {
  const AddSourcePage({super.key});

  @override
  State<AddSourcePage> createState() => _AddSourcePageState();
}

class _AddSourcePageState extends State<AddSourcePage> {
  SourceType _type = SourceType.m3uUrl;
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _epg = TextEditingController();
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  String? _filePath;
  bool _busy = false;
  String? _error;

  // Kumanda girisi: null otomatik, true yazma penceresi, false kutuda yaz.
  bool? _dialogInput;
  final _kName = GlobalKey<TvTextFieldState>();
  final _kUrl = GlobalKey<TvTextFieldState>();
  final _kEpg = GlobalKey<TvTextFieldState>();
  final _kServer = GlobalKey<TvTextFieldState>();
  final _kUser = GlobalKey<TvTextFieldState>();
  final _kPass = GlobalKey<TvTextFieldState>();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _epg.dispose();
    _server.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  String _defaultName() {
    switch (_type) {
      case SourceType.m3uUrl:
        final h = Uri.tryParse(_url.text.trim())?.host ?? '';
        return h.isEmpty ? 'M3U listesi' : h;
      case SourceType.m3uFile:
        final p = _filePath ?? '';
        final i = p.lastIndexOf(RegExp(r'[\\/]'));
        return i >= 0 ? p.substring(i + 1) : 'M3U dosyası';
      case SourceType.xtream:
        final h = Uri.tryParse(XtreamApi.normalizeServer(_server.text))?.host ?? '';
        return h.isEmpty ? 'Xtream' : h;
    }
  }

  Future<void> _save() async {
    final app = context.read<AppState>();
    final nav = Navigator.of(context);

    String url;
    switch (_type) {
      case SourceType.m3uUrl:
        url = _url.text.trim();
        if (!url.startsWith('http://') && !url.startsWith('https://')) {
          setState(() => _error = 'Geçerli bir http(s) adresi gir');
          return;
        }
      case SourceType.m3uFile:
        url = _filePath ?? '';
        if (url.isEmpty) {
          setState(() => _error = 'Bir M3U dosyası seç');
          return;
        }
      case SourceType.xtream:
        url = XtreamApi.normalizeServer(_server.text);
        if (_server.text.trim().isEmpty ||
            _user.text.trim().isEmpty ||
            _pass.text.isEmpty) {
          setState(() => _error = 'Sunucu, kullanıcı adı ve şifre gerekli');
          return;
        }
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final name = _name.text.trim().isEmpty ? _defaultName() : _name.text.trim();
    final source = PlaylistSource(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      type: _type,
      url: url,
      username: _type == SourceType.xtream ? _user.text.trim() : null,
      password: _type == SourceType.xtream ? _pass.text : null,
      epgUrl: (_type != SourceType.xtream && _epg.text.trim().isNotEmpty)
          ? _epg.text.trim()
          : null,
    );

    final err = await app.addSource(source);
    if (!mounted) return;
    if (err == null) {
      nav.popUntil((r) => r.isFirst);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kaynak ekle'),
        actions: [
          IconButton(
            tooltip: 'Kumanda ile yazma penceresi (TV): '
                '${_dialogInput == true ? 'açık' : _dialogInput == false ? 'kapalı' : 'otomatik'}',
            icon: Icon(
              _dialogInput == true ? Icons.keyboard_alt : Icons.keyboard_alt_outlined,
            ),
            onPressed: () => setState(() {
              _dialogInput = switch (_dialogInput) {
                null => true,
                true => false,
                false => null,
              };
            }),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<SourceType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: SourceType.m3uUrl, label: Text('M3U link')),
              ButtonSegment(value: SourceType.xtream, label: Text('Xtream')),
            ],
            selected: {_type},
            onSelectionChanged: _busy
                ? null
                : (s) => setState(() {
                      _type = s.first;
                      _error = null;
                    }),
          ),
          const SizedBox(height: 16),
          TvTextField(
            key: _kName,
            controller: _name,
            label: 'Ad (isteğe bağlı)',
            dialogInput: _dialogInput,
            nextField: _type == SourceType.xtream ? _kServer : _kUrl,
          ),
          const SizedBox(height: 12),
          if (_type == SourceType.m3uUrl)
            TvTextField(
              key: _kUrl,
              controller: _url,
              label: 'M3U adresi',
              hint: 'http://...',
              keyboardType: TextInputType.url,
              dialogInput: _dialogInput,
              nextField: _kEpg,
            ),
          if (_type == SourceType.xtream) ...[
            TvTextField(
              key: _kServer,
              controller: _server,
              label: 'Sunucu adresi',
              hint: 'http://sunucu.com:8080',
              keyboardType: TextInputType.url,
              dialogInput: _dialogInput,
              nextField: _kUser,
            ),
            const SizedBox(height: 12),
            TvTextField(
              key: _kUser,
              controller: _user,
              label: 'Kullanıcı adı',
              autocorrect: false,
              dialogInput: _dialogInput,
              nextField: _kPass,
            ),
            const SizedBox(height: 12),
            TvTextField(
              key: _kPass,
              controller: _pass,
              label: 'Şifre',
              obscureText: true,
              autocorrect: false,
              dialogInput: _dialogInput,
            ),
          ],
          if (_type != SourceType.xtream) ...[
            const SizedBox(height: 12),
            TvTextField(
              key: _kEpg,
              controller: _epg,
              label: 'EPG (XMLTV) adresi — isteğe bağlı',
              helper: 'Boş bırakırsan listenin içindeki adres kullanılır',
              keyboardType: TextInputType.url,
              dialogInput: _dialogInput,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Ekle'),
          ),
        ],
      ),
    );
  }
}
