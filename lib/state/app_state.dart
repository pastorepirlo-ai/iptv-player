import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

import '../models.dart';
import '../services/country.dart';
import '../services/epg_service.dart';
import '../services/m3u_parser.dart';
import '../services/storage.dart';
import '../services/xtream_api.dart';

const String kAll = '__all__';
const String kFav = '__fav__';

class CountEntry {
  const CountEntry(this.name, this.count);

  final String name;
  final int count;
}

class AppState extends ChangeNotifier {
  final Storage _storage = Storage();

  late final Player player = Player();
  late final VideoController video = VideoController(player);

  bool ready = false;
  List<PlaylistSource> sources = [];
  PlaylistSource? active;

  List<Channel> channels = [];
  Map<ContentType, int> _counts = {};

  // Gorunum: bolum (canli/film/dizi) -> ulke -> kategori -> arama
  ContentType section = ContentType.live;
  String country = kAll;
  String category = kAll;
  String query = '';
  List<CountEntry> countryList = [];
  List<CountEntry> categoryList = [];
  List<Channel> visible = [];
  int sectionCount = 0;

  Set<String> favorites = {};

  Channel? current;
  List<Channel> _queue = [];
  bool loading = false;
  String? error;
  String? playerError;

  bool fullscreen = false;
  double volume = 100;
  bool muted = false;

  Map<String, List<Programme>> epg = {};
  String? _epgUrl;
  bool _epgLoading = false;

  bool _triedAlt = false;
  StreamSubscription<String>? _errSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<bool>? _doneSub;
  Timer? _tick;

  Future<void> init() async {
    await _storage.init();
    sources = _storage.loadSources();
    favorites = _storage.loadFavorites();
    volume = _storage.volume;
    await player.setVolume(volume);

    _errSub = player.stream.error.listen(_onPlayerError);
    _playSub = player.stream.playing.listen((p) {
      if (p && playerError != null) {
        playerError = null;
        notifyListeners();
      }
    });
    // Bir bolum bitince siradaki bolume gec.
    _doneSub = player.stream.completed.listen((done) {
      if (done && current?.type == ContentType.series) zap(1);
    });
    // Program bilgisinin (simdi/sonra) dakikada bir yenilenmesi icin.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (epg.isNotEmpty) notifyListeners();
    });

    final id = _storage.activeSourceId;
    active = sources.where((s) => s.id == id).firstOrNull ??
        (sources.isNotEmpty ? sources.first : null);
    ready = true;
    notifyListeners();

    if (active != null) {
      await _openSource(active!, useCache: true);
    }
  }

  // ---------------------------------------------------------------- Kaynaklar

  Future<M3uResult> _fetch(PlaylistSource s) async {
    switch (s.type) {
      case SourceType.m3uUrl:
        final res = await http
            .get(Uri.parse(s.url), headers: {'User-Agent': kUserAgent})
            .timeout(const Duration(seconds: 120));
        if (res.statusCode != 200) {
          throw Exception('Sunucu hata verdi (${res.statusCode})');
        }
        final text = utf8.decode(res.bodyBytes, allowMalformed: true);
        return compute(parseM3u, text);
      case SourceType.m3uFile:
        final bytes = await File(s.url).readAsBytes();
        return compute(parseM3u, utf8.decode(bytes, allowMalformed: true));
      case SourceType.xtream:
        final api = XtreamApi(
          server: s.url,
          username: s.username ?? '',
          password: s.password ?? '',
        );
        await api.authenticate();
        final geo = GeoClassifier();
        final live = await api.liveChannels(geo);
        // Film/dizi yoksa ya da hata verirse canli TV yine de acilsin.
        final extra = await Future.wait<List<Channel>>([
          api.movies(geo).catchError((Object _) => <Channel>[]),
          api.seriesList(geo).catchError((Object _) => <Channel>[]),
        ]);
        return M3uResult([...live, ...extra[0], ...extra[1]], api.epgUrl);
    }
  }

  String? _pickEpg(PlaylistSource s, M3uResult r) {
    final own = s.epgUrl?.trim();
    if (own != null && own.isNotEmpty) return own;
    return r.epgUrl;
  }

  Future<void> _openSource(PlaylistSource s, {bool useCache = false}) async {
    loading = true;
    error = null;
    notifyListeners();

    var gotCache = false;
    if (useCache) {
      final c = await _storage.readCache(s.id);
      if (c != null && active?.id == s.id && c.channels.isNotEmpty) {
        _epgUrl =
            (s.epgUrl?.trim().isNotEmpty ?? false) ? s.epgUrl!.trim() : c.epgUrl;
        _setChannels(c.channels);
        gotCache = true;
        notifyListeners();
        _loadEpg();
      }
    }

    try {
      final r = await _fetch(s);
      if (active?.id != s.id) return;
      _epgUrl = _pickEpg(s, r);
      _setChannels(r.channels);
      await _storage.writeCache(s.id, r.channels, _epgUrl);
      _loadEpg();
    } catch (e) {
      if (active?.id == s.id) {
        error = gotCache
            ? 'Liste güncellenemedi, kayıtlı liste gösteriliyor'
            : _friendly(e);
      }
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Yeni kaynak ekler. Basarili olursa null, olmazsa hata metni dondurur.
  Future<String?> addSource(PlaylistSource input) async {
    try {
      var s = input;
      if (s.type == SourceType.m3uFile) {
        s = s.copyWith(url: await _storage.importFile(s.id, s.url));
      }
      final r = await _fetch(s);
      if (r.channels.isEmpty) return 'Listede içerik bulunamadı';

      sources = [...sources, s];
      await _storage.saveSources(sources);
      await _storage.setActiveSourceId(s.id);
      await player.stop();
      active = s;
      current = null;
      epg = {};
      error = null;
      _epgUrl = _pickEpg(s, r);
      _setChannels(r.channels);
      await _storage.writeCache(s.id, r.channels, _epgUrl);
      notifyListeners();
      _loadEpg();
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<void> selectSource(PlaylistSource s) async {
    if (active?.id == s.id) return;
    active = s;
    await _storage.setActiveSourceId(s.id);
    await _reset();
    await _openSource(s, useCache: true);
  }

  Future<void> removeSource(PlaylistSource s) async {
    sources = sources.where((x) => x.id != s.id).toList();
    await _storage.saveSources(sources);
    await _storage.deleteCache(s.id);
    if (active?.id == s.id) {
      active = sources.isNotEmpty ? sources.first : null;
      await _storage.setActiveSourceId(active?.id);
      await _reset();
      if (active != null) await _openSource(active!, useCache: true);
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    final s = active;
    if (s != null) await _openSource(s);
  }

  Future<void> _reset() async {
    await player.stop();
    channels = [];
    _counts = {};
    visible = [];
    countryList = [];
    categoryList = [];
    sectionCount = 0;
    epg = {};
    current = null;
    _queue = [];
    error = null;
    country = kAll;
    category = kAll;
    query = '';
    notifyListeners();
  }

  // ----------------------------------------------------------------- Kanallar

  void _setChannels(List<Channel> list) {
    channels = list;
    final counts = <ContentType, int>{};
    for (final c in list) {
      counts[c.type] = (counts[c.type] ?? 0) + 1;
    }
    _counts = counts;
    // Secili bolum bossa (ornegin yalnizca film iceren liste) dolu olana gec.
    if ((counts[section] ?? 0) == 0) {
      for (final t in ContentType.values) {
        if ((counts[t] ?? 0) > 0) {
          section = t;
          country = kAll;
          category = kAll;
          break;
        }
      }
    }
    _applyFilter();
  }

  static int _countryCompare(String a, String b) {
    if (a == b) return 0;
    if (a == 'Türkiye') return -1;
    if (b == 'Türkiye') return 1;
    if (a == kOther) return 1;
    if (b == kOther) return -1;
    return a.toLowerCase().compareTo(b.toLowerCase());
  }

  void _applyFilter() {
    final inSection = channels.where((c) => c.type == section).toList();
    sectionCount = inSection.length;

    final cc = <String, int>{};
    for (final c in inSection) {
      cc[c.country] = (cc[c.country] ?? 0) + 1;
    }
    final names = cc.keys.toList()..sort(_countryCompare);
    countryList = [for (final n in names) CountEntry(n, cc[n]!)];
    if (country != kAll && country != kFav && !cc.containsKey(country)) {
      country = kAll;
    }

    Iterable<Channel> it = inSection;
    if (country == kFav) {
      it = it.where((c) => favorites.contains(c.key));
      categoryList = [];
    } else {
      if (country != kAll) it = it.where((c) => c.country == country);
      final gc = <String, int>{};
      for (final c in it) {
        gc[c.group] = (gc[c.group] ?? 0) + 1;
      }
      categoryList = [for (final e in gc.entries) CountEntry(e.key, e.value)];
      if (category != kAll && !gc.containsKey(category)) category = kAll;
      if (category != kAll) it = it.where((c) => c.group == category);
    }

    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      it = it.where((c) => c.name.toLowerCase().contains(q));
    }
    visible = it.toList();
  }

  void setSection(ContentType t) {
    if (section == t) return;
    section = t;
    country = kAll;
    category = kAll;
    _applyFilter();
    notifyListeners();
  }

  void setCountry(String c) {
    country = c;
    category = kAll;
    _applyFilter();
    notifyListeners();
  }

  void setCategory(String c) {
    category = c;
    _applyFilter();
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    _applyFilter();
    notifyListeners();
  }

  String get emptyMessage {
    if (country == kFav) return 'Henüz favori yok';
    if (sectionCount == 0) {
      switch (section) {
        case ContentType.live:
          return 'Bu kaynakta canlı kanal yok';
        case ContentType.movie:
          return 'Bu kaynakta film yok';
        case ContentType.series:
          return 'Bu kaynakta dizi yok';
      }
    }
    return 'Sonuç bulunamadı';
  }

  bool isFavorite(Channel c) => favorites.contains(c.key);

  int get favoriteCount => channels
      .where((c) => c.type == section && favorites.contains(c.key))
      .length;

  Future<void> toggleFavorite(Channel c) async {
    if (!favorites.remove(c.key)) favorites.add(c.key);
    _applyFilter();
    notifyListeners();
    await _storage.saveFavorites(favorites);
  }

  // ---------------------------------------------------------------------- EPG

  Future<void> _loadEpg() async {
    final url = _epgUrl;
    if (url == null || url.isEmpty || _epgLoading) return;
    final ids = <String>{
      for (final c in channels)
        if (c.type == ContentType.live && c.tvgId != null && c.tvgId!.isNotEmpty)
          c.tvgId!.toLowerCase(),
    };
    if (ids.isEmpty) return;
    final sid = active?.id;
    _epgLoading = true;
    try {
      final data = await EpgService.load(url, ids);
      if (active?.id == sid) {
        epg = data;
        notifyListeners();
      }
    } catch (_) {
      // Yayin akisi zorunlu degil; alinamazsa sessizce gecilir.
    } finally {
      _epgLoading = false;
    }
  }

  List<Programme>? _programmes(Channel c) {
    final id = c.tvgId;
    if (id == null || id.isEmpty) return null;
    return epg[id.toLowerCase()];
  }

  Programme? nowOf(Channel c) {
    final list = _programmes(c);
    if (list == null) return null;
    final now = DateTime.now().toUtc();
    for (final p in list) {
      if (!p.start.isAfter(now) && p.stop.isAfter(now)) return p;
    }
    return null;
  }

  Programme? nextOf(Channel c) {
    final list = _programmes(c);
    if (list == null) return null;
    final now = DateTime.now().toUtc();
    for (final p in list) {
      if (p.start.isAfter(now)) return p;
    }
    return null;
  }

  // ------------------------------------------------------------------- Diziler

  /// Dizinin bolumlerini dondurur (M3U'da hazir, Xtream'de sunucudan).
  Future<List<Episode>> loadEpisodes(Channel series) async {
    final local = series.episodes;
    if (local != null) return local;
    final s = active;
    final id = series.seriesId;
    if (s == null || s.type != SourceType.xtream || id == null) return [];
    final api = XtreamApi(
      server: s.url,
      username: s.username ?? '',
      password: s.password ?? '',
    );
    return api.seriesEpisodes(id);
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  Future<void> playEpisodes(Channel series, List<Episode> eps, int index) async {
    _queue = [
      for (final e in eps)
        Channel(
          name: '${series.name}  S${_two(e.season)}E${_two(e.number)}',
          url: e.url,
          group: series.group,
          country: series.country,
          type: ContentType.series,
          logo: series.logo,
        ),
    ];
    await play(_queue[index]);
  }

  // ----------------------------------------------------------------- Oynatma

  Future<void> play(Channel c, {bool alt = false}) async {
    current = c;
    playerError = null;
    _triedAlt = alt;
    notifyListeners();
    final url = (alt && c.altUrl != null) ? c.altUrl! : c.url;
    final headers = <String, String>{
      'User-Agent': c.userAgent ?? kUserAgent,
      if (c.referrer != null) 'Referer': c.referrer!,
    };
    await player.open(Media(url, httpHeaders: headers));
  }

  void _onPlayerError(String err) {
    final c = current;
    if (c != null && !_triedAlt && c.altUrl != null) {
      play(c, alt: true);
      return;
    }
    playerError = 'Yayın açılamadı';
    notifyListeners();
  }

  /// Onceki / sonraki kanal ya da bolum (+1 sonraki, -1 onceki).
  bool get canZap {
    final c = current;
    if (c == null) return false;
    if (c.type == ContentType.live) return true;
    if (c.type == ContentType.series) return _queue.length > 1;
    return false;
  }

  void zap(int delta) {
    final cur = current;
    if (cur == null) return;

    if (cur.type == ContentType.series) {
      final i = _queue.indexWhere((c) => c.url == cur.url);
      final n = i + delta;
      if (i < 0 || n < 0 || n >= _queue.length) return;
      play(_queue[n]);
      return;
    }
    if (cur.type == ContentType.movie) return;

    var list = visible.where((c) => c.type == ContentType.live).toList();
    if (!list.any((c) => c.url == cur.url)) {
      list = channels
          .where((c) =>
              c.type == ContentType.live &&
              c.country == cur.country &&
              c.group == cur.group)
          .toList();
    }
    if (list.isEmpty) return;
    final i = list.indexWhere((c) => c.url == cur.url);
    final n = i < 0 ? 0 : (i + delta) % list.length;
    play(list[n]);
  }

  Future<void> seekBy(Duration d) async {
    final pos = player.state.position + d;
    await player.seek(pos < Duration.zero ? Duration.zero : pos);
  }

  Future<void> setVolume(double v) async {
    volume = v;
    muted = false;
    notifyListeners();
    await player.setVolume(v);
    await _storage.saveVolume(v);
  }

  Future<void> toggleMute() async {
    muted = !muted;
    notifyListeners();
    await player.setVolume(muted ? 0 : volume);
  }

  Future<void> setFullscreen(bool v) async {
    if (fullscreen == v) return;
    fullscreen = v;
    notifyListeners();
    if (Platform.isWindows) {
      await windowManager.setFullScreen(v);
    } else if (Platform.isAndroid) {
      if (v) {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } else {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      }
    }
  }

  // -------------------------------------------------------------------- Diger

  String _friendly(Object e) {
    if (e is TimeoutException) return 'Sunucu zamanında yanıt vermedi';
    if (e is SocketException || e is http.ClientException) {
      return 'Sunucuya bağlanılamadı. Adresi ve internet bağlantını kontrol et';
    }
    if (e is HandshakeException) return 'Güvenli bağlantı kurulamadı';
    if (e is FormatException) return 'Liste okunamadı (biçim hatalı)';
    final s = e.toString();
    return s.startsWith('Exception: ') ? s.substring(11) : s;
  }

  @override
  void dispose() {
    _tick?.cancel();
    _errSub?.cancel();
    _playSub?.cancel();
    _doneSub?.cancel();
    player.dispose();
    super.dispose();
  }
}
