import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

import '../models.dart';
import '../services/antifreeze.dart';
import '../services/app_settings.dart';
import '../services/backup.dart';
import '../services/cat_counts.dart';
import '../services/country.dart';
import '../services/diagnostics.dart';
import '../services/epg_service.dart';
import '../services/item_info.dart';
import '../services/library_prefs.dart';
import '../services/live_cats.dart';
import '../services/m3u_parser.dart';
import '../services/mpv_args.dart';
import '../services/play_options.dart';
import '../services/playback_policy.dart';
import '../services/playlist_fetch.dart';
import '../services/recents.dart';
import '../services/refresh_policy.dart';
import '../services/render_size.dart';
import '../services/retry_cache.dart';
import '../services/secret_store.dart';
import '../services/session_trace.dart';
import '../services/secrets.dart';
import '../services/sorting.dart';
import '../services/stall_journal.dart';
import '../services/storage.dart';
import '../services/text_fold.dart';
import '../services/tmdb.dart';
import '../services/update_install.dart';
import '../services/url_guard.dart';
import '../services/wifi_lock.dart';
import '../version.dart';
import '../services/xtream_api.dart';

const String kAll = '__all__';
const String kFav = '__fav__';
const String kRecent = '__recent__';
const String kContinue = '__continue__';

/// Canli TV'de saglayicinin kendi kategorisi secili (kategori anahtari
/// [AppState.category]'de tutulur).
const String kCats = '__cats__';

/// Film ve dizide "Tüm filmler" / "Tüm diziler": saglayicinin butun kategorileri
/// birlikte. Secilince [AppState.country] [kCats], [AppState.category] bu deger olur.
const String kAllLazy = '__alllazy__';

/// Kategori satiri. [count] null ise henuz yuklenmedigi icin bilinmiyor.
class CountEntry {
  const CountEntry(this.name, this.count);

  final String name;
  final int? count;
}

/// Kenar cubugundaki bir ulke ve altindaki kategoriler.
class CountryNode {
  const CountryNode(this.name, this.count, this.cats);

  final String name;
  final int? count;
  final List<CountEntry> cats;
}

/// Goruntunun ekrana oturtulma bicimi.
enum ScaleMode { fit, fill, stretch, r169, r43 }

typedef LazyCats = Map<ContentType, List<LazyCat>>;

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  final Storage _storage = Storage();

  late final Player player = Player();
  late final VideoController video = VideoController(
    player,
    configuration: VideoControllerConfiguration(
      hwdec: startupHwdec(settings.hwdec, _hwLevel, windows: Platform.isWindows),
    ),
  );

  bool ready = false;
  List<PlaylistSource> sources = [];
  PlaylistSource? active;

  List<Channel> channels = [];
  Map<ContentType, int> _counts = {};

  // Xtream'de film/dizi kategorileri ve hangilerinin yuklendigi.
  LazyCats _lazyCats = {};
  final Set<String> _loadedCats = {};
  final Set<String> _loadingCats = {};
  bool catLoading = false;

  // Film/dizi kategori adetleri (sunucudan sayilir, 24 saat saklanir).
  final Map<ContentType, Map<String, int>> _catTotals = {};
  final Map<ContentType, DateTime> _countsAt = {};
  final Map<ContentType, DateTime> _countsTried = {};
  final Set<String> _countsBusy = {};
  bool _countsForce = false;

  /// Gorunen film/dizi bolumunun kategori sayilari su an hesaplaniyor mu?
  bool get countingCats {
    final id = active?.id;
    return id != null && lazySection && _countsBusy.contains('$id:${section.name}');
  }

  // Gorunum: bolum (canli/film/dizi) -> ulke -> kategori -> arama
  ContentType section = ContentType.live;
  String country = kAll;
  String category = kAll;
  String query = '';
  SortMode sort = SortMode.added;

  /// Kullanici siralamayi elle sectiyse true. Favorilerin kendi (elle verilen)
  /// sirasi, ancak o zaman siralamaya gore degistirilir.
  bool _sortTouched = false;
  List<CountryNode> tree = [];

  /// Canli TV'de, Xtream film ve dizide kenar cubugundaki kategori listesi:
  /// saglayicinin kendi adlari ve sirasiyla (ulkeye gore gruplanmaz).
  List<LiveCat> liveCats = [];
  List<Channel> visible = [];
  int sectionCount = 0;

  Map<String, Channel> favorites = {};
  List<Channel> recents = [];

  /// Film ve bolumlerde kaldigi yer (en yeni sonda).
  Map<String, ProgressEntry> _progress = {};

  /// Gizlenen kategoriler (bkz. hiddenCategoryKey).
  Set<String> hiddenCats = {};

  /// Uyku taymeri bitis zamani; null ise kapali.
  DateTime? sleepAt;
  Timer? _sleepTimer;
  Timer? _progTimer;

  Channel? current;
  List<Channel> _queue = [];
  bool loading = false;
  String? error;
  String? playerError;

  bool fullscreen = false;

  /// Android TV kumandasiyla acilan oynatici menusu acik mi. Geri tusu once bunu
  /// kapatir (bkz. backStepFor); menuyu PlayerView acar ve kapatir.
  bool remoteMenuOpen = false;

  void setRemoteMenu(bool v) {
    if (remoteMenuOpen == v) return;
    remoteMenuOpen = v;
    notifyListeners();
  }
  double volume = 100;

  /// Kullanici ayarlari (Ayarlar ekrani).
  AppSettings settings = const AppSettings();

  /// Son oynatma hatalari (adres ve sifreden arindirilmis), en yeni sonda.
  final List<PlayerErrorEntry> playerErrors = [];

  bool muted = false;

  // Goruntu: olcekleme ve renk ayarlari (mpv: -100..100).
  ScaleMode scaleMode = ScaleMode.fit;
  Map<String, int> picture = {
    for (final k in Storage.pictureKeys) k: 0,
  };

  /// Gosterilen EPG (saat kaydirma uygulanmis) ve sunucudan gelen ham hali.
  Map<String, List<Programme>> epg = {};
  Map<String, List<Programme>> _epgRaw = {};
  String? _epgUrl;
  bool _epgLoading = false;

  /// EPG'nin son basarili yuklenmesi (hangi liste ve adres icin) ile son deneme.
  /// Acilista ayni EPG'nin iki kez indirilmesini onler; zamanlayici da kullanir.
  DateTime? _epgLoadedAt;
  String? _epgLoadedSid;
  String? _epgLoadedUrl;
  DateTime? _epgTriedAt;
  bool _epgFailed = false;

  /// Kanal listesinin son BASARILI guncellenme zamani (yenile simgesinin ipucunda
  /// ve ayarlarda gosterilir); bilinmiyorsa null.
  DateTime? listUpdatedAt;

  /// Kanal listesinin son deneme zamani ve sonucu (otomatik guncelleme icin).
  DateTime? _listTriedAt;
  bool _listFailed = false;
  bool _autoBusy = false;
  Timer? _refreshTimer;

  /// mpv'ye uygulanan ek secenekler ve uygulamadan onceki degerleri.
  final Map<String, String> _extraApplied = {};
  final Map<String, String?> _extraOrig = {};

  /// Oynatma politikasi: otomatik mod arabellek kademesi, cozucu yedek kademesi
  /// (yalnizca bu oturum; ayara yazilmaz), cozucu kaynakli takilma kayitlari.
  final AdaptiveBuffer _adapt = AdaptiveBuffer();
  int _hwLevel = 0;
  final List<DateTime> _decoderFreezes = [];
  bool _handlingStall = false;
  int _offlineWaits = 0;
  DateTime? _hiddenAt;
  bool? _playingBeforeHide;

  /// Otomatik takilma korumasi (kullaniciya ayar sunulmaz).
  final VideoFreezeDetector _vfd = VideoFreezeDetector();
  final RecoveryBudget _budget = RecoveryBudget();
  ProbeState probeState = ProbeState.unknown;
  DateTime _playStartedAt = DateTime.now();
  DateTime? _bufferingSince;
  double? _cacheBase;
  int _probeTick = 0;
  bool _probing = false;
  bool _gaveUpUnstable = false;
  int bufferWaits = 0;
  String? _probeDiag;
  int _probeFailures = 0;

  /// Kayitli ses aygiti bir kez uygulanir (liste gec dolabilir).
  bool _deviceApplied = false;
  StreamSubscription<List<AudioDevice>>? _devSub;

  bool _triedAlt = false;

  /// Oynatma hizi (film ve dizi); yeni icerikte 1x'e doner.
  double speed = 1.0;

  /// Canli yayinda otomatik yeniden baglanma durumu: [reconnecting] deneme
  /// sirasinda, [reconnectWaiting] denemeler arasi beklemede true olur.
  bool reconnecting = false;
  bool reconnectWaiting = false;
  int _reconnectUsed = 0;
  Timer? _reconnectTimer;
  Timer? _stableTimer;

  /// Yeniden baglanma sirasi (arayuzde "1/3" gostermek icin).
  int get reconnectAttempt => _reconnectUsed;

  /// Takilma bekcisi: canli yayinda konum ilerlemezse yeniden baglanir.
  /// Sayaclar uygulama acik oldugu surece tutulur (istatistik kutusunda gorunur).
  int stallCount = 0;
  int reconnectCount = 0;

  /// Kasma (kare kaybi) algilayici ve sayaci; ayrintilar istatistik kutusunda.
  final StutterDetector _stutter = StutterDetector();
  int stutterCount = 0;
  String? _stutterLast;
  int _stutterTick = 0;
  bool _stutterBusy = false;

  /// Kalici takilma gecmisi (son 7 gun, en cok 200 olay). Adres icermez.
  List<JournalEvent> _journal = [];

  // --- Oturum izi (bellek ve ekran durumu, cokme sonrasi incelemek icin).
  SessionTrace? previousTrace;
  DateTime _traceStart = DateTime.now();
  Timer? _traceTimer;
  int _peakRssMb = 0;

  /// Onceki oturumun son kaydi (yoksa null).
  String? get previousSessionLine {
    final t = previousTrace;
    return t == null ? null : describeTrace(t, DateTime.now());
  }

  Future<void> _writeTrace() async {
    try {
      final rss = ProcessInfo.currentRss ~/ (1024 * 1024);
      if (rss > _peakRssMb) _peakRssMb = rss;
      final ic = PaintingBinding.instance.imageCache;
      final st = player.state;
      final video = (st.width != null && st.height != null && st.width! > 0)
          ? ' · ${st.width}×${st.height}'
          : '';
      final where = StringBuffer(section.name);
      final cur = current;
      if (cur != null) {
        where.write(' · ${cur.type.name} ${st.playing ? 'oynuyor' : 'duruyor'}$video');
      }
      if (Platform.isWindows) where.write(' · çözücü ${settings.hwdec.label}');
      await _storage.writeTrace(encodeTrace(SessionTrace(
        started: _traceStart,
        last: DateTime.now(),
        rssMb: rss,
        peakMb: _peakRssMb,
        imageMb: ic.currentSizeBytes ~/ (1024 * 1024),
        images: ic.currentSize,
        channels: channels.length,
        where: where.toString(),
      )));
    } catch (_) {
      // Iz yazilamazsa uygulama yine de calisir.
    }
  }
  List<JournalEvent> get journal => List.unmodifiable(_journal);
  JournalSummary get journalSummary => summarizeJournal(_journal, DateTime.now());
  Timer? _watchdog;
  StreamSubscription<Duration>? _posSub;
  Duration _lastPos = Duration.zero;
  DateTime _lastAdvance = DateTime.now();
  bool _advancedOnce = false;

  /// Izlendi olarak isaretlenen film/bolum anahtarlari.
  Set<String> _watched = {};

  /// Oynaticida yayin istatistik kutusu acik mi.
  bool showStats = false;

  void toggleStats() {
    showStats = !showStats;
    notifyListeners();
  }
  StreamSubscription<String>? _errSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<bool>? _doneSub;
  Timer? _tick;

  /// Film ve diziler kategori kategori yuklenir (yalnizca Xtream).
  bool get lazy => active?.type == SourceType.xtream;

  /// Secili bolumde icerik kategori secilince mi geliyor?
  bool get lazySection => lazy && section != ContentType.live;

  /// Surum penceresinde gosterilen son guncelleme bildirimi.
  String? updateNotice;

  /// Guncelleme sorunu (geri alma, yarim kalma) varsa true.
  bool _updateProblem = false;

  Future<void> init() async {
    await _storage.init();
    // Veri surum adimlari loadSources icinde calisir ve ayarlari degistirebilir;
    // bu yuzden ayarlar kaynaklardan SONRA okunur.
    sources = await _storage.loadSources();
    settings = AppSettings.parse(_storage.settingsJson);
    section = settings.startSection;
    _tmdbKey = await _storage.readTmdbKey();
    _journal = trimJournal(
      decodeJournal(await _storage.readJournal()),
      DateTime.now(),
    );
    previousTrace = decodeTrace(await _storage.readTrace());
    _traceStart = DateTime.now();
    _traceTimer = Timer.periodic(const Duration(seconds: 15), (_) => unawaited(_writeTrace()));
    await _checkUpdateResult();
    WidgetsBinding.instance.addObserver(this);
    _adapt.setMaxLevel(
        Platform.isWindows ? kAdaptMaxLevelWindows : kAdaptMaxLevelAndroid);
    volume = _storage.volume;
    await player.setVolume(volume);
    picture = _storage.loadPicture();
    scaleMode = ScaleMode.values.where((m) => m.name == _storage.scaleMode).firstOrNull ??
        ScaleMode.fit;
    for (final e in picture.entries) {
      if (e.value != 0) await _setProp(e.key, e.value);
    }
    // mpv'nin kendi varsayilanindan farkli olan oynatici ayarlari uygulanir.
    await _syncPlayerProps(
      const AppSettings(netTimeoutSec: kMpvNetTimeout, ffReconnect: false),
      settings,
    );
    // Yukaridaki esitleme yalnizca varsayilandan FARKLI ayarlari uygular; gecmeli
    // yayinin otomatik duzeltilmesi varsayilan ayarda da mpv'ye bildirilmelidir.
    await _setStr('deinterlace',
        deinterlaceValue(force: settings.deinterlace, windows: Platform.isWindows));

    _applyLearnedDecoder();
    _errSub = player.stream.error.listen(_onPlayerError);
    _devSub = player.stream.audioDevices.listen((list) {
      _applySavedDevice(list);
      notifyListeners();
    });
    _applySavedDevice(player.state.audioDevices);
    // Canli yayinda goruntu ilerlemesini izler (takilma bekcisi).
    _posSub = player.stream.position.listen((p) {
      if (p != _lastPos) {
        _lastPos = p;
        _lastAdvance = DateTime.now();
        _advancedOnce = true;
        _bufferingSince = null;
        _cacheBase = null;
      }
    });
    _watchdog = Timer.periodic(const Duration(seconds: 2), (_) => _checkStall());
    _initRenderSize();
    _playSub = player.stream.playing.listen((p) {
      // Duraklatmadan donunce bekleme suresi yeniden baslar.
      if (p) {
        _lastAdvance = DateTime.now();
        _slept = false;
      }
      unawaited(setWifiLock(p));
      _vfd.reset();
      _stutter.reset();
      _bufferingSince = null;
      _cacheBase = null;
      if (p && playerError != null) {
        playerError = null;
        notifyListeners();
      }
    });
    // Bir bolum bitince siradaki bolume gec; canli yayin kendiliginden
    // biterse (sunucu baglantiyi kapatti) yeniden baglan.
    _doneSub = player.stream.completed.listen((done) {
      if (!done || _openedSeq != _openSeq || reconnectWaiting) return;
      if (current?.type == ContentType.live) {
        _logPlayerError('Yayın kesildi');
        _note(JournalKind.dropped, 'sunucu bağlantıyı kapattı');
        _noteTrouble(DateTime.now());
        if (!_scheduleReconnect()) _giveUp();
        return;
      }
      if (settings.autoPlayNext && current?.type == ContentType.series) zap(1);
    });
    // Film/bolumde kaldigi yeri 10 saniyede bir kaydet.
    _progTimer = Timer.periodic(const Duration(seconds: 10), (_) => _flushProgress());
    // Program bilgisinin (simdi/sonra) dakikada bir yenilenmesi icin.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (epg.isNotEmpty) notifyListeners();
    });
    // Otomatik guncelleme: beş dakikada bir zamani gelen islem var mi bakar.
    _refreshTimer =
        Timer.periodic(const Duration(minutes: 5), (_) => _autoRefreshTick());

    final id = _storage.activeSourceId;
    final startId = settings.defaultSourceId;
    active = sources.where((s) => s.id == startId).firstOrNull ??
        sources.where((s) => s.id == id).firstOrNull ??
        (sources.isNotEmpty ? sources.first : null);
    _loadLibrary();
    ready = true;
    notifyListeners();

    if (active != null) {
      await _openSource(active!, useCache: true);
    }
    // Guvenli depo uyarisi (ornegin sifreler tasinamadi) en sonda gosterilir,
    // cunku _openSource hata metnini temizler.
    final warn = _storage.warning ?? (_updateProblem ? updateNotice : null);
    if (warn != null && error == null) {
      error = warn;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- Kaynaklar

  Future<(M3uResult, LazyCats)> _fetch(PlaylistSource s) async {
    switch (s.type) {
      case SourceType.m3uUrl:
        final text = await downloadPlaylistText(s.url, settings.userAgent ?? kUserAgent);
        return (await compute(parseM3u, text), const <ContentType, List<LazyCat>>{});
      case SourceType.m3uFile:
        final text = await readPlaylistFile(s.url);
        final r = await compute(parseM3u, text);
        return (r, const <ContentType, List<LazyCat>>{});
      case SourceType.xtream:
        final api = XtreamApi(
          server: s.url,
          username: s.username ?? '',
          password: s.password ?? '',
          userAgent: settings.userAgent,
        );
        await api.authenticate();
        final geo = GeoClassifier();
        final live = await api.liveChannels(geo);
        // Film/dizi kategorileri hafif; icerikleri secilince yuklenir.
        // Hata verirse canli TV yine de acilsin.
        final movieCats = await api
            .movieCategories(geo)
            .catchError((Object _) => <LazyCat>[]);
        final seriesCats = await api
            .seriesCategories(geo)
            .catchError((Object _) => <LazyCat>[]);
        return (
          M3uResult(live, api.epgUrl),
          <ContentType, List<LazyCat>>{
            ContentType.movie: movieCats,
            ContentType.series: seriesCats,
          },
        );
    }
  }

  XtreamApi? _api() {
    final s = active;
    if (s == null || s.type != SourceType.xtream) return null;
    return XtreamApi(
      server: s.url,
      username: s.username ?? '',
      password: s.password ?? '',
      userAgent: settings.userAgent,
    );
  }

  /// Gorsel, EPG ve yayin adresleri yerel aga (192.168.x.x, 127.0.0.1 ...)
  /// gidebilir mi? Yalnizca liste kullanicinin kendi dosyasiysa ya da liste
  /// sunucusunun kendisi yerel agdaysa evet. Internetteki bir liste yerel agdaki
  /// cihazlara istek actiramaz.
  bool get allowLocalMedia {
    final s = active;
    if (s == null) return false;
    if (s.type == SourceType.m3uFile) return true;
    return urlHostIsLocal(s.url);
  }

  /// Son yuklenen listede guvenlik nedeniyle atlanan yayin satiri sayisi.
  int skippedUnsafe = 0;

  String? _pickEpg(PlaylistSource s, M3uResult r) {
    final own = s.epgUrl?.trim();
    if (own != null && own.isNotEmpty) return own;
    return r.epgUrl;
  }

  void _applyFetched(PlaylistSource s, M3uResult r, LazyCats cats) {
    skippedUnsafe = r.skipped;
    _epgUrl = _pickEpg(s, r);
    _lazyCats = cats;
    _resetCats();
    _setChannels(r.channels);
  }

  /// Kanal listesi tazeyken yalnizca film ve dizi kategori adlari (iki kucuk istek)
  /// alinir; kanal listesi yeniden indirilmez, secim ve oynatma bozulmaz.
  Future<void> _loadCategoriesOnly(PlaylistSource s) async {
    if (s.type != SourceType.xtream) return;
    try {
      final api = XtreamApi(
        server: s.url,
        username: s.username ?? '',
        password: s.password ?? '',
        userAgent: settings.userAgent,
      );
      final geo = GeoClassifier();
      final movieCats =
          await api.movieCategories(geo).catchError((Object _) => <LazyCat>[]);
      final seriesCats =
          await api.seriesCategories(geo).catchError((Object _) => <LazyCat>[]);
      if (active?.id != s.id) return;
      _lazyCats = <ContentType, List<LazyCat>>{
        ContentType.movie: movieCats,
        ContentType.series: seriesCats,
      };
      _resetCats();
      notifyListeners();
      unawaited(_ensureLoaded());
    } catch (_) {
      // Kategoriler alinamazsa kayitli canli liste yine gosterilir.
    }
  }

  /// Suren liste yuklemesi. Eski (vazgecilmis) bir yukleme bitince, yeni
  /// listenin "yukleniyor" durumunu kapatmasin diye sayilir.
  int _loadSeq = 0;

  Future<void> _openSource(
    PlaylistSource s, {
    bool useCache = false,
    bool manual = false,
  }) async {
    final loadSeq = ++_loadSeq;
    loading = true;
    error = null;
    notifyListeners();

    var gotCache = false;
    if (useCache) {
      listUpdatedAt = null;
      final c = await _storage.readCache(s.id);
      if (active?.id != s.id) return; // bu sirada baska liste secildi
      if (c != null && c.channels.isNotEmpty) {
        _resetCats();
        _epgUrl =
            (s.epgUrl?.trim().isNotEmpty ?? false) ? s.epgUrl!.trim() : c.epgUrl;
        _setChannels(c.channels);
        gotCache = true;
        listUpdatedAt = await _storage.cacheTime(s.id);
        // Zamanlayici (uygulama acik kalirsa) acilistan itibaren sayar.
        _listTriedAt = DateTime.now();
        _listFailed = false;
        notifyListeners();
        _loadEpg();
      }
    }

    try {
      // Kayitli liste varsa acilista indirme yapilmaz: liste yalniz kullanici
      // yenileyince (manual) ya da ayardaki aralik dolunca guncellenir.
      if (!manual && !launchFetchNeeded(hasCache: gotCache)) {
        await _loadCategoriesOnly(s);
        return;
      }
      final (r, cats) = await _fetch(s);
      if (active?.id != s.id) return;
      _applyFetched(s, r, cats);
      // Elle yenilemede kategori sayilari da hemen yeniden sayilir.
      if (manual) _countsForce = true;
      _listTriedAt = DateTime.now();
      listUpdatedAt = _listTriedAt;
      _listFailed = false;
      await _storage.writeCache(s.id, r.channels, _epgUrl);
      // Onbellekten acilista EPG zaten indirildiyse ikinci kez indirilmez;
      // elle yenilemede (manual) her zaman indirilir.
      _loadEpg(force: manual);
      unawaited(_ensureLoaded());
    } catch (e) {
      _listTriedAt = DateTime.now();
      _listFailed = true;
      if (active?.id == s.id) {
        error = gotCache
            ? 'Liste güncellenemedi, kayıtlı liste gösteriliyor'
            : _friendly(e);
      }
    } finally {
      if (loadSeq == _loadSeq) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Yeni kaynak ekler. Basarili olursa null, olmazsa hata metni dondurur.
  Future<String?> addSource(PlaylistSource input) async {
    try {
      var s = input;
      if (s.type == SourceType.m3uFile) {
        s = s.copyWith(url: await _storage.importFile(s.id, s.url));
      }
      final (r, cats) = await _fetch(s);
      final noCats = cats.values.every((l) => l.isEmpty);
      if (r.channels.isEmpty && noCats) return 'Listede içerik bulunamadı';

      // Once guvenli depoya yaz; basarisiz olursa kaynak listesine eklenmez.
      final next = [...sources, s];
      await _storage.saveSources(next);
      sources = next;
      await _storage.setActiveSourceId(s.id);
      _flushProgress();
      _openSeq++;
      await player.stop();
      _loadSeq++;
      loading = false;
      active = s;
      current = null;
      _infoFutures.clear();
      _seriesTmdb.clear();
      _clearEpg();
      error = null;
      _loadLibrary();
      section = settings.startSection;
      country = kAll;
      category = kAll;
      query = '';
      _applyFetched(s, r, cats);
      _listTriedAt = DateTime.now();
      listUpdatedAt = _listTriedAt;
      _listFailed = false;
      await _storage.writeCache(s.id, r.channels, _epgUrl);
      notifyListeners();
      _loadEpg();
      unawaited(_ensureLoaded());
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<void> selectSource(PlaylistSource s) async {
    if (active?.id == s.id) return;
    _flushProgress();
    active = s;
    await _storage.setActiveSourceId(s.id);
    await _reset();
    await _openSource(s, useCache: true);
  }

  Future<void> removeSource(PlaylistSource s) async {
    _flushProgress();
    final next = sources.where((x) => x.id != s.id).toList();
    try {
      await _storage.saveSources(next);
    } on SecretStoreException catch (e) {
      error = e.message;
      notifyListeners();
      return;
    }
    sources = next;
    if (settings.defaultSourceId == s.id) {
      await updateSettings(settings.copyWith(clearDefaultSource: true));
    }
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
    if (s != null) await _openSource(s, manual: true);
  }

  // ------------------------------------------------------ Otomatik guncelleme

  /// Zamani gelen otomatik guncellemeyi yapar: once kanal listesi, sonra EPG.
  /// Oynatmayi, secimi ve ekrandaki hata satirini etkilemez; hata olursa sessizce
  /// gecilir ve 30 dakika sonra yeniden denenir.
  Future<void> _autoRefreshTick() async {
    final s = active;
    if (s == null || !ready || loading || _autoBusy) return;
    _autoBusy = true;
    try {
      final now = DateTime.now();
      // Film/dizi kategorilerine bakarken liste yenilenmez (liste yenilenince
      // yuklenen kategoriler yeniden yuklenir); canli bolume gecince yapilir.
      final listOk = !lazy || section == ContentType.live;
      if (listOk &&
          refreshDue(
            last: _listTriedAt,
            now: now,
            hours: settings.listRefreshHours,
            lastFailed: _listFailed,
          )) {
        await _silentListRefresh(s);
      }
      // Film/dizi kategori sayilari: listeyi yeniden yuklemez, bu yuzden film ya da
      // dizi sayfasi aciyken de guncellenir.
      if (active?.id == s.id) await _ensureCounts();
      if (active?.id == s.id &&
          refreshDue(
            last: _epgTriedAt,
            now: now,
            hours: settings.epgRefreshHours,
            lastFailed: _epgFailed,
          )) {
        await _loadEpg(force: true);
      }
    } finally {
      _autoBusy = false;
    }
  }

  Future<void> _silentListRefresh(PlaylistSource s) async {
    _listTriedAt = DateTime.now();
    try {
      final (r, cats) = await _fetch(s);
      if (active?.id != s.id) return;
      _applyFetched(s, r, cats);
      await _storage.writeCache(s.id, r.channels, _epgUrl);
      _listFailed = false;
      listUpdatedAt = DateTime.now();
      notifyListeners();
      unawaited(_ensureLoaded());
    } catch (_) {
      _listFailed = true;
    }
  }

  // ------------------------------------------------------------------ Ayarlar

  Future<void> updateSettings(AppSettings s) async {
    final old = settings;
    settings = s;
    if (old.epgShiftHours != s.epgShiftHours) {
      epg = shiftEpg(_epgRaw, s.epgShiftHours);
    }
    notifyListeners();
    await _storage.saveSettings(s.encode());
    await _syncPlayerProps(old, s);
  }

  /// Oynatici ayarlarindan degisenleri mpv'ye uygular. Desteklenmeyen bir
  /// ozellik sessizce atlanir. Donanim cozucu ve dil tercihi bir sonraki
  /// yayinda etkili olur.
  Future<void> _syncPlayerProps(AppSettings old, AppSettings now) async {
    if (old.hwdec != now.hwdec) {
      _hwLevel = 0;
      _decoderFreezes.clear();
      unawaited(_storage.saveHwLearn(null));
      await _setStr('hwdec', now.hwdec.valueFor(windows: Platform.isWindows));
    }
    if (old.ffReconnect != now.ffReconnect) {
      await _setStr('stream-lavf-o', now.ffReconnect ? kFfReconnectOpts : '');
    }
    if (old.deinterlace != now.deinterlace) {
      await _setStr('deinterlace',
          deinterlaceValue(force: now.deinterlace, windows: Platform.isWindows));
    }
    if (old.audioLang != now.audioLang) {
      await _setStr('alang', mpvLangList(now.audioLang));
    }
    if (old.subLang != now.subLang) {
      await _setStr('slang', mpvLangList(now.subLang));
    }
    if (old.playMode != now.playMode ||
        old.bufferProfile != now.bufferProfile ||
        old.liveRewindMin != now.liveRewindMin ||
        old.netTimeoutSec != now.netTimeoutSec) {
      await _applyBuffer();
    }
    await _syncExtra(now);
    _scheduleRenderSize();
  }

  // ------------------------------------------------------- Oynatma politikasi

  /// Mod ve elle ayarlardan gecerli oynatma degerleri.
  EffectivePlayback get _eff => effectivePlayback(
        mode: settings.playMode,
        manualBuffer: settings.bufferProfile,
        manualStall: settings.stallSeconds,
        manualNetTimeout: settings.netTimeoutSec,
        manualTries: settings.reconnectTries,
        level: _adapt.level,
      );

  /// Arayuzde "1/N" gostermek icin gecerli yeniden deneme sayisi.
  int get effectiveTries => _eff.reconnectTries;

  /// Istatistik kutusu icin mod satiri.
  String get modeStatsLine => modeLine(
        settings.playMode,
        level: _adapt.level,
        hwdecNow: hwAt(hwLadder(settings.hwdec, windows: Platform.isWindows), _hwLevel),
        hwLevel: _hwLevel,
      );

  /// Arabellek, onbellek bekleme ve ag zaman asimi degerlerini mpv'ye yazar.
  Future<void> _applyBuffer() async {
    final e = _eff;
    final m = withRewind(e.buffer, settings.liveRewindMin);
    for (final x in m.entries) {
      await _setStr(x.key, x.value);
    }
    await _setStr('network-timeout', e.netTimeoutSec.toString());
    // Elle yazilan secenek ayni anahtardaysa yeniden, ustune yazilsin.
    _extraApplied.removeWhere((k, _) => m.containsKey(k));
    final custom = parseMpvArgs(settings.mpvArgs).props;
    for (final k in custom.keys) {
      if (m.containsKey(k)) {
        await _setStr(k, custom[k]!);
        _extraApplied[k] = custom[k]!;
      }
    }
  }

  /// Ag kaynakli sorun (takilma, kopma): otomatik modda arabellek buyur.
  void _noteTrouble(DateTime now) {
    if (_adapt.onTrouble(now) && settings.playMode == PlayMode.auto) {
      unawaited(_applyBuffer());
    }
  }

  /// Sakin gecen surede otomatik mod arabellegi bir kademe kucultur.
  void _tickAdaptive() {
    if (_adapt.tick(DateTime.now()) && settings.playMode == PlayMode.auto) {
      unawaited(_applyBuffer());
    }
  }

  Future<void> _resetHwFallback() async {
    if (_hwLevel == 0) return;
    _hwLevel = 0;
    _decoderFreezes.clear();
    unawaited(_storage.saveHwLearn(null));
    await _setStr('hwdec', settings.hwdec.valueFor(windows: Platform.isWindows));
  }

  /// Bu cihazda daha once cozucu takilmasi yuzunden dusulen kademeyi (14 gun
  /// gecerli) baslangicta uygular; yeni oturum ayni takilmayi tekrar yasamasin.
  void _applyLearnedDecoder() {
    final ladder = hwLadder(settings.hwdec, windows: Platform.isWindows);
    final lvl = decodeHwLearn(
      _storage.hwLearn,
      hwdecName: settings.hwdec.name,
      ladderLen: ladder.length,
      now: DateTime.now(),
    );
    if (lvl <= 0) return;
    _hwLevel = lvl;
    unawaited(_setStr('hwdec', hwAt(ladder, lvl)));
  }

  /// Cozucu yedek kademesini ogrenilmis olarak kaydeder (ayar sifirlaninca silinir).
  void _saveHwLearn() {
    unawaited(_storage.saveHwLearn(_hwLevel > 0
        ? encodeHwLearn(settings.hwdec.name, _hwLevel, DateTime.now())
        : null));
  }

  // ----------------------------------------------------------- Yasam dongusu

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Video bileseni arka plana girince oynatmayi duraklatir; once oynatilip
      // oynatilmadigini ilk olayda (henuz duraklatilmadan) sakla. Gecici "inactive"
      // (bildirim cubugu) ile donulurse asagida silinir.
      _playingBeforeHide ??= player.state.playing;
    }
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _hiddenAt ??= DateTime.now();
      _vfd.reset();
      _stutter.reset();
    } else if (state == AppLifecycleState.resumed) {
      final at = _hiddenAt;
      final was = _playingBeforeHide ?? false;
      _hiddenAt = null;
      _playingBeforeHide = null;
      if (at != null) _onResumed(DateTime.now().difference(at), wasPlaying: was);
    }
  }

  void _onResumed(Duration away, {required bool wasPlaying}) {
    // Uyku ya da arka plan suresi takilma sayilmasin.
    _lastAdvance = DateTime.now();
    _vfd.reset();
    _stutter.reset();
    _bufferingSince = null;
    _cacheBase = null;
    final c = current;
    if (c == null) return;
    switch (resumeActionFor(
      away: away,
      android: Platform.isAndroid,
      wasPlaying: wasPlaying,
      live: c.type == ContentType.live,
    )) {
      case ResumeAction.none:
        break;
      case ResumeAction.play:
        unawaited(_resumePlay());
      case ResumeAction.reload:
        unawaited(reloadStream());
    }
  }

  Future<void> _resumePlay() async {
    try {
      await player.play();
    } catch (_) {}
  }

  /// HDR, kalite, gecis ve elle yazilan guvenli secenekleri mpv'ye uygular.
  /// Artik istenmeyen secenek, uygulamadan onceki degerine dondurulur (`profile`
  /// gibi geri alinamayanlar uygulama yeniden acilinca sifirlanir).
  Future<void> _syncExtra(AppSettings now) async {
    final want = extraProps(
      hdr: now.hdrTone,
      peak: now.targetPeak,
      quality: now.renderQuality,
      passthrough: now.passthrough,
      windows: Platform.isWindows,
      sharp: now.sharpVod || (Platform.isWindows && now.sharpLive),
      custom: parseMpvArgs(now.mpvArgs).props,
    );
    final base = withRewind(_eff.buffer, now.liveRewindMin);
    for (final k in _extraApplied.keys.toList()) {
      if (want.containsKey(k)) continue;
      final orig = base[k] ?? _extraOrig[k];
      if (orig != null && !kMpvNoRestore.contains(k)) await _setStr(k, orig);
      _extraApplied.remove(k);
    }
    for (final e in want.entries) {
      if (_extraApplied[e.key] == e.value) continue;
      if (!_extraOrig.containsKey(e.key)) _extraOrig[e.key] = await _getStr(e.key);
      await _setStr(e.key, e.value);
      _extraApplied[e.key] = e.value;
    }
  }

  /// Uygulanan ek seceneklerin sayisi (tanilama icin; degerler yazilmaz).
  int get extraPropCount => _extraApplied.length;

  /// Oynatici ayarlarini varsayilana dondurur (kutuphane ayarlari ve listeler
  /// korunur). Goruntu rengi ve olcek de sifirlanir.
  Future<void> resetPlayerSettings() async {
    await updateSettings(settings.resetPlayer());
    await _resetHwFallback();
    await resetPicture();
    await setScaleMode(ScaleMode.fit);
    try {
      await player.setAudioDevice(AudioDevice.auto());
    } catch (_) {}
  }

  // ---------------------------------------------------------------- Ses aygiti

  /// Sistemdeki ses cikis aygitlari (mpv bildirir; Android'de yalnizca otomatik).
  List<AudioDevice> get audioDevices => player.state.audioDevices;

  /// Su an secili aygit adi.
  String get audioDeviceName => player.state.audioDevice.name;

  void _applySavedDevice(List<AudioDevice> list) {
    final n = settings.audioDevice;
    if (n == null || _deviceApplied) return;
    final d = list.where((x) => x.name == n).firstOrNull;
    if (d == null) return;
    _deviceApplied = true;
    unawaited(player.setAudioDevice(d).catchError((Object _) {}));
  }

  /// Ses cikis aygitini secer; null: sistem varsayilani. Secim kaydedilir.
  Future<void> setAudioOutput(String? name) async {
    final AudioDevice? dev = name == null
        ? AudioDevice.auto()
        : audioDevices.where((d) => d.name == name).firstOrNull;
    if (dev == null) return;
    try {
      await player.setAudioDevice(dev);
    } catch (_) {}
    _deviceApplied = true;
    await updateSettings(name == null
        ? settings.copyWith(clearAudioDevice: true)
        : settings.copyWith(audioDevice: name));
  }

  // ------------------------------------------------------- Canli geri sarma

  /// Canli yayinda [delta] kadar atlar (geri sarma tamponu aciksa). Ileri atlama
  /// tamponlanmis verinin sonunda durur; tamponun disina geri atlama sunucu
  /// izin vermezse yapilmaz.
  Future<void> seekLive(Duration delta) async {
    if (current?.type != ContentType.live || settings.liveRewindMin <= 0) return;
    double? end;
    if (!delta.isNegative) {
      end = double.tryParse(await _getStr('demuxer-cache-time') ?? '');
    }
    final t = liveSeekTarget(
      pos: player.state.position,
      delta: delta,
      cacheEndSec: end,
    );
    if (t != null) {
      _vfd.reset();
      _stutter.reset();
      _lastAdvance = DateTime.now();
      await player.seek(t);
    }
  }

  /// Acilista otomatik acilacak listeyi belirler (null: kaldirir).
  Future<void> setDefaultSource(String? id) => updateSettings(
        id == null
            ? settings.copyWith(clearDefaultSource: true)
            : settings.copyWith(defaultSourceId: id),
      );

  /// Duzenlenen listeyi kaydeder (gizli alanlar guvenli depoya yazilir).
  /// Basarili olursa null, olmazsa hata metni dondurur.
  Future<String?> updateSource(PlaylistSource edited) async {
    final i = sources.indexWhere((s) => s.id == edited.id);
    if (i < 0) return 'Liste bulunamadı';
    final old = sources[i];
    final next = [...sources]..[i] = edited;
    final loginChanged = old.url != edited.url ||
        old.username != edited.username ||
        old.password != edited.password;
    final changed =
        loginChanged || (old.epgUrl ?? '') != (edited.epgUrl ?? '');
    final isActive = active?.id == edited.id;
    // Oynayan yayin eski adresi tasir: kaldigi yer eski maskeyle kaydedilsin.
    if (isActive && loginChanged && current != null) await stopPlayback();
    try {
      await _storage.saveSources(next);
    } on SecretStoreException catch (e) {
      return e.message;
    }
    sources = next;
    if (isActive) {
      active = edited;
      if (loginChanged) {
        // Bellekteki favori, gecmis ve liste adresleri eski sifreyi tasir; depodan
        // (yer tutuculu) yeniden okununca yeni bilgilerle kurulur. Aksi halde hem
        // calismaz hem de eski sifre bir sonraki kayitta acik yazilirdi.
        _queue = [];
        _infoFutures.clear();
        _seriesTmdb.clear();
        _loadLibrary();
      }
      notifyListeners();
      if (changed) {
        await _openSource(edited, useCache: loginChanged, manual: loginChanged);
      }
    } else {
      notifyListeners();
    }
    return null;
  }

  /// Listeyi kaydetmeden baglantiyi dener. Mesajda adres ve sifre bulunmaz.
  Future<SourceCheck> testSource(PlaylistSource s) async {
    try {
      if (s.type == SourceType.xtream) {
        final api = XtreamApi(
          server: s.url,
          username: s.username ?? '',
          password: s.password ?? '',
          userAgent: settings.userAgent,
        );
        await api.authenticate();
        final acc = await api.account();
        return SourceCheck(
          true,
          acc == null ? 'Bağlantı tamam' : 'Bağlantı tamam. ${acc.summary()}',
        );
      }
      final (r, _) = await _fetch(s);
      final n = r.channels.length;
      return n > 0
          ? SourceCheck(true, 'Bağlantı tamam: $n kanal')
          : const SourceCheck(false, 'Listede içerik bulunamadı');
    } catch (e) {
      return SourceCheck(false, scrubUrls(_friendly(e)));
    }
  }

  void clearPlayerErrors() {
    playerErrors.clear();
    notifyListeners();
  }

  /// Panoya kopyalanan tani raporu. Adres, kullanici adi ve sifre icermez.
  /// Windows'ta ayrica mpv'nin ham `hwdec` (istenen) ve `hwdec-current` (gercek)
  /// degerleri yazilir: secilen cozucunun gercekten uygulanip uygulanmadigini
  /// gosterir. Android'de rapor degismez.
  Future<String> diagnosticReport() async {
    final withDecoder = Platform.isWindows;
    return buildDiagnosticReport(
      version: kAppVersion,
      build: kAppBuild,
      platform: Platform.isWindows
          ? 'Windows'
          : (Platform.isAndroid ? 'Android' : Platform.operatingSystem),
      osVersion: Platform.operatingSystemVersion,
      sourceTypes: [for (final s in sources) s.type.name],
      settings: settings,
      errors: playerErrors,
      journalSummary: journalSummary.total == 0
          ? null
          : '${journalSummary.line} · ${journalSummary.verdict}',
      previousSession: previousSessionLine,
      skippedUnsafe: skippedUnsafe,
      includeDecoder: withDecoder,
      hwdecRequested: withDecoder ? await _getStr(kHwdecRawProp) : null,
      hwdecActive: withDecoder ? await _getStr('hwdec-current') : null,
    );
  }

  // --------------------------------------------------------------- Yedekleme

  /// Yedek metni (JSON). Adres, kullanici adi, sifre, EPG adresi ve TMDb
  /// anahtari icermez. Hazirlanamazsa ya da metinde gizli bir deger
  /// bulunursa null dondurur.
  String? backupText() {
    _flushProgress();
    return buildBackup(
      settings: settings,
      picture: picture,
      scale: scaleMode.name,
      volume: volume,
      sources: [
        for (final s in sources)
          SourceBackup(s.name, _storage.exportPerSource(s.id)),
      ],
      now: DateTime.now(),
      maskers: _storage.allMaskers,
    );
  }

  /// Panodan alinan yedek metnini geri yukler. Listeler adlarina gore
  /// eslestirilir; eslesmeyen listenin verisi atlanir. Listelerin adresi ve
  /// sifresi bu islemle degismez.
  Future<(bool, String)> restoreBackup(String? raw) async {
    final data = parseBackup(raw, pictureKeys: Storage.pictureKeys);
    if (data == null) {
      return (false, 'Panodaki metin geçerli bir yedek değil. Hiçbir şey değişmedi.');
    }
    // Liste kimligi cihaza ozeldir: yerel acilis listesi korunur.
    var st = data.settings;
    final keepDefault = settings.defaultSourceId;
    if (keepDefault != null) st = st.copyWith(defaultSourceId: keepDefault);
    // Ses aygiti ve elle yazilan mpv secenekleri yedege girmez; yerel olanlar korunur.
    final keepDevice = settings.audioDevice;
    st = st.copyWith(
      mpvArgs: settings.mpvArgs,
      audioDevice: keepDevice,
      clearAudioDevice: keepDevice == null,
    );
    await updateSettings(st);

    for (final e in data.picture.entries) {
      await setPicture(e.key, e.value);
    }
    final sc = ScaleMode.values.where((m) => m.name == data.scale).firstOrNull;
    if (sc != null) await setScaleMode(sc);
    final vol = data.volume;
    if (vol != null) await setVolume(vol);

    final local = [for (final s in sources) (s.id, s.name)];
    var restored = 0;
    var skipped = 0;
    for (final b in data.sources) {
      final id = matchSourceId(b.name, local);
      if (id == null) {
        if (b.lists.isNotEmpty) skipped++;
        continue;
      }
      await _storage.importPerSource(id, b.lists);
      restored++;
    }
    _loadLibrary();
    _applyFilter();
    notifyListeners();
    final tail = skipped > 0 ? ' $skipped listenin verisi, ad eşleşmediği için atlandı.' : '';
    return (true, 'Yedek geri yüklendi: ayarlar ve $restored liste.$tail');
  }

  Future<void> _reset() async {
    _loadSeq++;
    loading = false;
    _openSeq++;
    await player.stop();
    channels = [];
    _counts = {};
    _lazyCats = {};
    _resetCats();
    _catTotals.clear();
    _countsAt.clear();
    _countsTried.clear();
    visible = [];
    tree = [];
    sectionCount = 0;
    _clearEpg();
    current = null;
    _queue = [];
    _infoFutures.clear();
    _seriesTmdb.clear();
    error = null;
    section = settings.startSection;
    country = kAll;
    category = kAll;
    query = '';
    _loadLibrary();
    notifyListeners();
  }

  // ----------------------------------------------------------------- Kanallar

  bool _hasContent(ContentType t) =>
      (_counts[t] ?? 0) > 0 || (_lazyCats[t]?.isNotEmpty ?? false);

  void _setChannels(List<Channel> list) {
    channels = List<Channel>.of(list);
    final counts = <ContentType, int>{};
    for (final c in channels) {
      counts[c.type] = (counts[c.type] ?? 0) + 1;
    }
    _counts = counts;
    // Secili bolum bossa (ornegin yalnizca film iceren liste) dolu olana gec.
    if (!_hasContent(section)) {
      for (final t in ContentType.values) {
        if (_hasContent(t)) {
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

  /// Kenar cubugu agaci: ulke -> kategori (+ sayilar).
  List<CountryNode> _buildTree(List<Channel> inSection) {
    final counts = <String, Map<String, int>>{};
    for (final c in inSection) {
      if (_isHidden(c)) continue;
      final m = counts.putIfAbsent(c.country, () => <String, int>{});
      m[c.group] = (m[c.group] ?? 0) + 1;
    }

    if (!lazySection) {
      final names = counts.keys.toList()..sort(_countryCompare);
      return [
        for (final n in names)
          CountryNode(
            n,
            counts[n]!.values.fold<int>(0, (a, b) => a + b),
            [for (final e in counts[n]!.entries) CountEntry(e.key, e.value)],
          ),
      ];
    }

    // Lazy: kategori listesi sunucudan, sayilar yalnizca yuklenenler icin.
    final cats = _lazyCats[section] ?? const <LazyCat>[];
    final groups = <String, Map<String, bool>>{}; // ulke -> grup -> yuklendi mi
    for (final lc in cats) {
      if (_isHiddenCat(lc.type, lc.country, lc.group)) continue;
      final m = groups.putIfAbsent(lc.country, () => <String, bool>{});
      final done = _loadedCats.contains(lc.key);
      m[lc.group] = (m[lc.group] ?? true) && done;
    }
    final names = groups.keys.toList()..sort(_countryCompare);
    final out = <CountryNode>[];
    for (final n in names) {
      var total = 0;
      var known = true;
      final entries = <CountEntry>[];
      for (final g in groups[n]!.entries) {
        final int? cnt = g.value ? (counts[n]?[g.key] ?? 0) : null;
        if (cnt == null) {
          known = false;
        } else {
          total += cnt;
        }
        entries.add(CountEntry(g.key, cnt));
      }
      out.add(CountryNode(n, known ? total : null, entries));
    }
    return out;
  }

  bool _isHiddenCat(ContentType t, String country, String group) =>
      hiddenCats.isNotEmpty &&
      hiddenCats.contains(hiddenCategoryKey(t, country, group));

  bool _isHidden(Channel c) =>
      _isHiddenCat(c.type, c.country, c.group) ||
      (c.type == ContentType.live &&
          hiddenCats.isNotEmpty &&
          hiddenCats.contains(hiddenCategoryKey(c.type, kCats, liveCatName(c)))) ||
      (c.type != ContentType.live &&
          c.catName != null &&
          hiddenCats.isNotEmpty &&
          hiddenCats.contains(hiddenCategoryKey(c.type, kCats, c.catName!)));

  /// Film/dizi kategorisi gizli mi: eski anahtar (ulke + grup) ya da saglayici
  /// adiyla gizlenmis olabilir.
  bool _isHiddenLazy(LazyCat c) =>
      _isHiddenCat(c.type, c.country, c.group) ||
      (hiddenCats.isNotEmpty &&
          hiddenCats.contains(hiddenCategoryKey(c.type, kCats, c.title)));

  void _applyFilter() {
    final inSection =
        channels.where((c) => c.type == section && !_isHidden(c)).toList();
    sectionCount = inSection.length;
    tree = _buildTree(inSection);
    if (section == ContentType.live) {
      liveCats = buildLiveCats(inSection);
    } else if (lazySection) {
      final counts = <String, int>{};
      for (final c in inSection) {
        final k = liveCatKey(c);
        counts[k] = (counts[k] ?? 0) + 1;
      }
      liveCats = buildLazyFlatCats(
        _lazyCats[section] ?? const <LazyCat>[],
        loaded: _loadedCats,
        counts: counts,
        hidden: _isHiddenLazy,
        totals: _catTotals[section],
      );
    } else {
      liveCats = <LiveCat>[];
    }

    if (country != kAll &&
        country != kFav &&
        country != kRecent &&
        country != kContinue &&
        country != kCats &&
        !tree.any((n) => n.name == country)) {
      country = kAll;
      category = kAll;
    }
    // Secili saglayici kategorisi artik yoksa (gizlendi, liste degisti) "tumu".
    if (country == kCats &&
        !(lazySection && category == kAllLazy) &&
        !liveCats.any((e) => e.key == category)) {
      country = kAll;
      category = kAll;
    }
    // Film/dizide "tumu" secilmez (yuz binlerce kayit); saglayicinin ilk
    // kategorisini ac.
    if (lazySection && country == kAll && liveCats.isNotEmpty) {
      country = kCats;
      category = liveCats.first.key;
    }
    if (country != kFav &&
        country != kAll &&
        country != kRecent &&
        country != kContinue &&
        country != kCats) {
      final node = tree.firstWhere((n) => n.name == country);
      if (category != kAll && !node.cats.any((e) => e.name == category)) {
        category = kAll;
      }
    }

    Iterable<Channel> it;
    if (country == kFav) {
      it = favorites.values.where((c) => c.type == section);
    } else if (country == kRecent) {
      it = recents.where((c) => c.type == section);
    } else if (country == kContinue) {
      it = continueItems;
    } else if (country == kCats) {
      // "Tum filmler/diziler": o ana kadar yuklenen butun (gizli olmayan) icerik.
      it = category == kAllLazy
          ? inSection
          : inSection.where((c) => liveCatKey(c) == category);
    } else {
      it = inSection;
      if (country != kAll) it = it.where((c) => c.country == country);
      if (category != kAll) it = it.where((c) => c.group == category);
    }

    final q = searchFold(query.trim());
    if (q.isNotEmpty) {
      it = it.where((c) => searchFold(c.name).contains(q));
    }
    final list = it.toList();
    // "Son izlenenler" ve "Devam edenler" en yeni basta kalir; siralama
    // uygulanmaz. Favoriler elle verdigin sirada kalir (siralamayi sen secmedikce).
    final keepOrder = country == kRecent ||
        country == kContinue ||
        (country == kFav && !_sortTouched);
    visible = section != ContentType.live && !keepOrder
        ? sortChannels(list, sort)
        : list;
  }

  /// Film ve dizi kategorilerinin adetlerini hazirlar. Kayitli sayilar hemen
  /// gosterilir; sunucudan yeniden sayim, kanal listesiyle ayni aralikta (Ayarlar
  /// > otomatik guncelleme) ya da kullanici listeyi elle yenileyince yapilir.
  /// Hata sessizce gecilir (eski sayilar kalir), en gec 30 dakika sonra yeniden
  /// denenir.
  Future<void> _ensureCounts() async {
    final s = active;
    final api = _api();
    if (s == null || api == null) return;
    final types = [
      for (final t in const [ContentType.movie, ContentType.series])
        if (_lazyCats[t]?.isNotEmpty ?? false) t,
    ];
    if (types.isEmpty) return;

    var shown = false;
    for (final t in types) {
      if (_catTotals.containsKey(t)) continue;
      final saved = _storage.loadCatCounts(s.id, t);
      if (saved == null) continue;
      _catTotals[t] = saved.counts;
      _countsAt[t] = saved.at;
      shown = true;
    }
    if (shown) {
      _applyFilter();
      notifyListeners();
    }

    final force = _countsForce;
    _countsForce = false;
    for (final t in types) {
      if (active?.id != s.id) return;
      await _countOne(s, api, t, force);
    }
  }

  Future<void> _countOne(
    PlaylistSource s,
    XtreamApi api,
    ContentType t,
    bool force,
  ) async {
    final busyKey = '${s.id}:${t.name}';
    if (_countsBusy.contains(busyKey)) return;
    final now = DateTime.now();
    final at = _countsAt[t];
    if (!force) {
      final due = at == null ||
          refreshDue(last: at, now: now, hours: settings.listRefreshHours);
      if (!due) return;
      final tried = _countsTried[t];
      if (tried != null && now.difference(tried) < kCatCountsRetry) return;
      // Eski sayilari yenilemek icin buyuk indirme oynatmayi bozmasin.
      if (at != null && current != null && player.state.playing) return;
    }

    _countsBusy.add(busyKey);
    _countsTried[t] = now;
    notifyListeners();
    try {
      final counts = await api.categoryCounts(t);
      if (active?.id != s.id) return;
      final doneAt = DateTime.now();
      _catTotals[t] = counts;
      _countsAt[t] = doneAt;
      await _storage.saveCatCounts(s.id, t, counts, doneAt);
    } catch (_) {
      // Sayilar olmadan da kategoriler kullanilir; eski sayilar kalir.
    } finally {
      _countsBusy.remove(busyKey);
      if (active?.id == s.id) {
        _applyFilter();
        notifyListeners();
      }
    }
  }

  bool _bulkRunning = false;

  /// Film/dizi icerigi her sifirlandiginda artar: suren eski kategori yuklemesi,
  /// yenilenmis listeye ayni icerigi ikinci kez ekleyemez.
  int _catGen = 0;

  void _resetCats() {
    _catGen++;
    _loadedCats.clear();
    _loadingCats.clear();
    _bulkRunning = false;
    catLoading = false;
  }

  /// Film ya da dizide "Tum filmler/diziler" secili mi.
  bool get allLazySelected =>
      lazySection && country == kCats && category == kAllLazy;

  /// "Tum filmler/diziler" icin yuklenen ve toplam (gizli olmayan) kategori sayisi.
  (int, int) get allLazyProgress {
    var total = 0;
    var loaded = 0;
    for (final c in _lazyCats[section] ?? const <LazyCat>[]) {
      if (_isHiddenLazy(c)) continue;
      total++;
      if (_loadedCats.contains(c.key)) loaded++;
    }
    return (loaded, total);
  }

  /// "Tum filmler/diziler" satirindaki adet; kategori adetlerinin biri bile
  /// bilinmiyorsa null.
  int? get allLazyCount => sumCatCounts(liveCats);

  /// Film/dizi kategorisi secilince icerigini sunucudan alir. "Tum filmler/diziler"
  /// seciliyse butun kategoriler sirayla, ayni anda en fazla 3 istekle yuklenir;
  /// kullanici baska bir yere gecerse kalan kategoriler yuklenmez.
  Future<void> _ensureLoaded() async {
    unawaited(_ensureCounts());
    if (!lazySection ||
        country == kFav ||
        country == kRecent ||
        country == kContinue ||
        country == kAll) {
      return;
    }
    final type = section;
    final bulk = allLazySelected;
    if (bulk && _bulkRunning) return;
    final targets = (_lazyCats[type] ?? const <LazyCat>[])
        .where((c) => bulk
            ? true
            : country == kCats
                ? c.flatKey == category
                : c.country == country && (category == kAll || c.group == category))
        .where((c) =>
            !_loadedCats.contains(c.key) && !_loadingCats.contains(c.key))
        .where((c) => !_isHiddenLazy(c))
        .toList();
    if (targets.isEmpty) return;

    final api = _api();
    final gen = _catGen;
    if (api == null) return;
    for (final c in targets) {
      _loadingCats.add(c.key);
    }
    catLoading = true;
    if (bulk) _bulkRunning = true;
    notifyListeners();

    var lastApply = DateTime.fromMillisecondsSinceEpoch(0);

    Future<void> one(LazyCat c) async {
      try {
        final items = type == ContentType.movie
            ? await api.moviesIn(c)
            : await api.seriesIn(c);
        if (gen != _catGen) return;
        channels.addAll(items);
        _loadedCats.add(c.key);
      } catch (e) {
        if (gen == _catGen) error = 'Kategori yüklenemedi: ${_friendly(e)}';
      } finally {
        if (gen == _catGen) {
          _loadingCats.remove(c.key);
          catLoading = _loadingCats.isNotEmpty;
          final now = DateTime.now();
          // Toplu yuklemede liste her kategoride degil, arada bir yenilenir.
          if (bulkApplyDue(
            bulk: bulk,
            stillLoading: catLoading,
            now: now,
            last: lastApply,
          )) {
            lastApply = now;
            _applyFilter();
            notifyListeners();
          }
        }
      }
    }

    try {
      // Ayni anda en fazla 3 istek.
      for (var i = 0; i < targets.length; i += 3) {
        if (gen != _catGen) return;
        if (bulk && !allLazySelected) break;
        await Future.wait([for (final c in targets.skip(i).take(3)) one(c)]);
      }
    } finally {
      if (gen == _catGen) {
        if (bulk) _bulkRunning = false;
        // Baslamamis (iptal edilen) kategoriler sonra yeniden yuklenebilsin.
        var left = false;
        for (final c in targets) {
          if (_loadingCats.remove(c.key)) left = true;
        }
        if (left) {
          catLoading = _loadingCats.isNotEmpty;
          _applyFilter();
          notifyListeners();
        }
      }
    }
  }

  void setSection(ContentType t) {
    if (section == t) return;
    if (current != null) stopPlayback();
    section = t;
    country = kAll;
    category = kAll;
    error = null;
    _applyFilter();
    notifyListeners();
    unawaited(_ensureLoaded());
  }

  /// Ulke ve kategoriyi birlikte secer.
  void select(String c, [String cat = kAll]) {
    country = c;
    category = cat;
    _applyFilter();
    notifyListeners();
    unawaited(_ensureLoaded());
  }

  void setCountry(String c) => select(c);

  void setCategory(String c) => select(country, c);

  Timer? _queryTimer;

  /// Arama metni degisti. Yazarken her harfte tum listeyi suzmemek icin 250 ms
  /// beklenir (art arda harfler tek suzmeye iner); metin silinince hemen suzulur.
  void setQuery(String q) {
    query = q;
    _queryTimer?.cancel();
    if (q.isEmpty) {
      _applyFilter();
      notifyListeners();
      return;
    }
    _queryTimer = Timer(const Duration(milliseconds: 250), () {
      _applyFilter();
      notifyListeners();
    });
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  void setSort(SortMode m) {
    sort = m;
    _sortTouched = true;
    _applyFilter();
    notifyListeners();
  }

  /// Ust cubuktaki "Tum filmler", "Turkiye - Netflix" gibi baslik.
  String get headline {
    final what = switch (section) {
      ContentType.live => 'kanallar',
      ContentType.movie => 'filmler',
      ContentType.series => 'diziler',
    };
    if (country == kFav) return 'Favori $what';
    if (country == kRecent) return 'Son izlenen $what';
    if (country == kContinue) return 'Devam eden $what';
    if (country == kAll) return 'Tüm $what';
    if (country == kCats) {
      if (lazySection && category == kAllLazy) {
        final (loaded, total) = allLazyProgress;
        return catLoading && total > 0
            ? 'Tüm $what ($loaded/$total kategori yüklendi)'
            : 'Tüm $what';
      }
      for (final e in liveCats) {
        if (e.key == category) return e.name;
      }
      return 'Tüm $what';
    }
    if (category == kAll) return country;
    return '$country · $category';
  }

  String get emptyMessage {
    if (country == kFav) return 'Henüz favori yok';
    if (country == kRecent) return 'Henüz izlediğin bir şey yok';
    if (country == kContinue) return 'Yarım bıraktığın bir şey yok';
    if (lazySection && query.trim().isEmpty && !catLoading) {
      return 'Bu kategoride içerik yok';
    }
    if (sectionCount == 0 && !lazySection) {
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

  bool isFavorite(Channel c) => favorites.containsKey(c.key);

  int get favoriteCount =>
      favorites.values.where((c) => c.type == section).length;

  int get recentCount => recents.where((c) => c.type == section).length;

  void _touchRecent(Channel c) {
    recents = pushRecent(recents, c);
    final id = active?.id;
    if (id != null) unawaited(_storage.saveRecents(id, recents));
    if (country == kRecent) _applyFilter();
  }

  Future<void> clearRecents() async {
    recents.removeWhere((c) => c.type == section);
    _applyFilter();
    notifyListeners();
    final id = active?.id;
    if (id != null) await _storage.saveRecents(id, recents);
  }

  /// Yuklenmis tum iceriklerde ada gore arama (kuresel arama).
  List<Channel> searchAll(String q, {int limit = 120}) {
    final s = searchFold(q.trim());
    if (s.isEmpty) return const [];
    final out = <Channel>[];
    for (final c in channels) {
      if (_isHidden(c)) continue;
      if (searchFold(c.name).contains(s)) {
        out.add(c);
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  Future<void> toggleFavorite(Channel c) async {
    if (favorites.remove(c.key) == null) favorites[c.key] = c;
    _applyFilter();
    notifyListeners();
    final id = active?.id;
    if (id != null) await _storage.saveFavorites(id, favorites.values);
  }

  // ---------------------------------------------------------------------- EPG

  Future<void> _loadEpg({bool force = false}) async {
    final url = _epgUrl;
    if (url == null || url.isEmpty || _epgLoading) return;
    final sid = active?.id;
    if (!epgNeedsDownload(
      force: force,
      loadedAt: _epgLoadedAt,
      loadedSourceId: _epgLoadedSid,
      loadedUrl: _epgLoadedUrl,
      sourceId: sid,
      url: url,
      now: DateTime.now(),
    )) {
      return;
    }
    final ids = <String>{
      for (final c in channels)
        if (c.type == ContentType.live && c.tvgId != null && c.tvgId!.isNotEmpty)
          c.tvgId!.toLowerCase(),
    };
    if (ids.isEmpty) return;
    _epgLoading = true;
    _epgTriedAt = DateTime.now();
    _epgFailed = false;
    try {
      // Acilista (bellekte bu liste icin rehber yokken): diskteki rehber yeterince
      // tazeyse indirmeden onu kullan. Elle yenilemede (force) hep indirilir.
      if (!force && sid != null && _epgLoadedSid != sid) {
        final c = await _storage.readEpgCache(sid);
        if (active?.id != sid) return;
        if (c != null &&
            epgCacheUsable(
              cachedAt: c.$2,
              now: DateTime.now(),
              configuredHours: settings.epgRefreshHours,
            )) {
          _epgRaw = c.$1;
          epg = shiftEpg(c.$1, settings.epgShiftHours);
          _epgLoadedAt = c.$2;
          _epgLoadedSid = sid;
          _epgLoadedUrl = url;
          _epgTriedAt = c.$2;
          notifyListeners();
          return;
        }
      }
      final data = await EpgService.load(url, ids, allowLocal: allowLocalMedia);
      if (active?.id == sid) {
        _epgRaw = data;
        epg = shiftEpg(data, settings.epgShiftHours);
        _epgLoadedAt = DateTime.now();
        _epgLoadedSid = sid;
        _epgLoadedUrl = url;
        notifyListeners();
        if (sid != null) unawaited(_storage.writeEpgCache(sid, data));
      }
    } catch (_) {
      // Yayin akisi zorunlu degil; alinamazsa sessizce gecilir.
      if (active?.id == sid) _epgFailed = true;
    } finally {
      _epgLoading = false;
      // Indirme surerken baska liste secildiyse ya da adres degistiyse, o sirada
      // atlanan yeni rehber simdi alinir.
      if (active?.id != sid || _epgUrl != url) unawaited(_loadEpg());
    }
  }

  void _clearEpg() {
    _epgRaw = {};
    epg = {};
    _epgLoadedAt = null;
    _epgLoadedSid = null;
    _epgLoadedUrl = null;
    _epgTriedAt = null;
    _epgFailed = false;
  }

  List<Programme> programmesFor(Channel c) => _programmes(c) ?? const [];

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

  /// Simdiki ve sonraki programlar (bilgi paneli icin).
  List<Programme> scheduleOf(Channel c) {
    final list = _programmes(c);
    if (list == null) return const [];
    final now = DateTime.now().toUtc();
    return list.where((p) => p.stop.isAfter(now)).take(14).toList();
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
  Future<List<Episode>> loadEpisodes(Channel series) async =>
      (await loadSeries(series)).episodes;

  /// Dizinin bolumleri ve konu/tur/oyuncu bilgisi.
  Future<SeriesData> loadSeries(Channel series) async {
    final local = series.episodes;
    if (local != null) return SeriesData(local, null);
    final id = series.seriesId;
    final api = _api();
    if (api == null || id == null) return const SeriesData([], null);
    final data = await api.seriesData(id);
    if ((data.info?.plot ?? series.plot) != null) return data;
    final extra = await _seriesTmdb.get(
      series.key,
      () => _tmdbLookup(series.name, data.info?.year ?? series.year, tv: true),
    );
    return SeriesData(data.episodes, mergeInfo(data.info, extra));
  }

  final RetryCache<ItemInfo> _infoFutures = RetryCache<ItemInfo>();
  final RetryCache<ItemInfo> _seriesTmdb = RetryCache<ItemInfo>();

  /// TMDb anahtari (yalnizca bellekte; kalici kopya guvenli depoda).
  String? _tmdbKey;

  bool get tmdbEnabled => _tmdbKey != null;

  /// Anahtari dogrulayip kaydeder. Basarili olursa null, olmazsa hata metni.
  /// [key] bos ise kayitli anahtar silinir.
  Future<String?> setTmdbKey(String? key) async {
    final k = (key ?? '').trim();
    try {
      if (k.isEmpty) {
        await _storage.deleteTmdbKey();
        _tmdbKey = null;
      } else {
        await TmdbClient(k).check();
        await _storage.writeTmdbKey(k);
        _tmdbKey = k;
      }
    } on TmdbException catch (e) {
      return e.message;
    } on SecretStoreException catch (e) {
      return e.message;
    }
    _infoFutures.clear();
    _seriesTmdb.clear();
    notifyListeners();
    return null;
  }

  /// Saglayici konu vermediyse TMDb'den alir. Ikinci deger false ise istek
  /// basarisiz oldu (sonuc saklanmaz, sonra yeniden denenir).
  Future<(ItemInfo?, bool)> _tmdbLookup(String name, String? year,
      {required bool tv}) async {
    final k = _tmdbKey;
    if (k == null) return (null, true);
    try {
      final c = TmdbClient(k);
      final info =
          tv ? await c.tv(name, yearHint: year) : await c.movie(name, yearHint: year);
      return (info, true);
    } catch (_) {
      return (null, false);
    }
  }

  /// Filmin konusu, turu ve oyunculari (yalnizca Xtream). Sonuc oturum
  /// boyunca onbellekte tutulur; alinamazsa null doner ve sayfa yeniden
  /// acilinca tekrar denenir. Her cizimde degil, sayfa acilirken cagir.
  Future<ItemInfo?> movieInfo(Channel c) =>
      _infoFutures.get(c.key, () => _loadMovieInfo(c));

  Future<(ItemInfo?, bool)> _loadMovieInfo(Channel c) async {
    ItemInfo? own;
    var ok = true;
    final api = _api();
    final id = vodIdOf(c.url);
    if (api != null && id != null) {
      try {
        own = await api.vodInfo(id);
      } catch (_) {
        ok = false;
      }
    }
    if ((own?.plot ?? c.plot) != null) return (own, ok);
    final (extra, extraOk) =
        await _tmdbLookup(c.name, own?.year ?? c.year, tv: false);
    return (mergeInfo(own, extra), ok && extraOk);
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  Future<void> playEpisodes(
    Channel series,
    List<Episode> eps,
    int index, {
    bool resume = true,
  }) async {
    _queue = [
      for (final e in eps)
        Channel(
          name: '${series.name}  S${_two(e.season)}E${_two(e.number)}',
          url: e.url,
          group: series.group,
          country: series.country,
          type: ContentType.series,
          logo: series.logo,
          plot: e.plot,
        ),
    ];
    // Gecmise bolum degil dizinin kendisi yazilir: dokununca dizi sayfasi acilir.
    _touchRecent(series);
    await play(_queue[index], resume: resume);
  }

  // ------------------------------------------- Kaldigi yer, gizleme, siralama

  void _loadLibrary() {
    final id = active?.id;
    favorites = id == null ? {} : _storage.loadFavorites(id);
    recents = id == null ? [] : _storage.loadRecents(id);
    _progress = id == null
        ? {}
        : {for (final e in _storage.loadProgress(id)) e.channel.key: e};
    hiddenCats = id == null ? {} : _storage.loadHidden(id);
    _watched = id == null ? {} : _storage.loadWatched(id);
  }

  /// Oynatilan film/bolumun konumunu kaydeder (canli yayinda bir sey yapmaz).
  /// [markWatched] true ise sonuna kadar izlenen icerik "izlendi" olur; bunu
  /// yalnizca icerik degisirken ya da kapanirken kullan (yeni icerik acilirken
  /// eski konum okunabilir).
  void _flushProgress({bool markWatched = false}) {
    final c = current;
    final id = active?.id;
    if (c == null || id == null || c.type == ContentType.live) return;
    // Yeni icerik henuz acilmadiysa oynaticidaki konum ONCEKI icerige aittir.
    if (_openedSeq != _openSeq) return;
    final st = player.state;
    // Sonuna kadar izlenen film/bolum otomatik "izlendi" olur.
    if (markWatched &&
        isFinished(st.position.inMilliseconds, st.duration.inMilliseconds)) {
      unawaited(setWatched([c], true));
    }
    final next = applyProgress(
      _progress,
      c,
      posMs: st.position.inMilliseconds,
      durMs: st.duration.inMilliseconds,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (identical(next, _progress)) return;
    _progress = next;
    unawaited(_storage.saveProgress(id, _progress.values));
  }

  /// Seçili bölümde yarım kalanlar, en yenisi başta.
  Iterable<Channel> get continueItems => _progress.values.toList().reversed
      .map((e) => e.channel)
      .where((c) => c.type == section);

  int get continueCount => continueItems.length;

  /// Bu film/bolumde kayitli "kaldigi yer"; devam edilecek bir sey yoksa null.
  Duration? savedPosition(String key) {
    final e = _progress[key];
    if (e == null || !worthTracking(e.posMs, e.durMs)) return null;
    return Duration(milliseconds: e.posMs);
  }

  /// Film/bolumun izlenme orani (0..1); kayit yoksa null.
  double? progressOf(Channel c) {
    final e = _progress[c.key];
    return e == null || !worthTracking(e.posMs, e.durMs) ? null : e.fraction;
  }

  /// Afiste "DEVAM EDIYOR" rozeti icin: yarim kalmis kaydi var mi.
  bool isInProgress(Channel c) => hasUnfinished(c, _progress.values);

  Future<void> clearContinue() async {
    _progress = {
      for (final e in _progress.entries)
        if (e.value.channel.type != section) e.key: e.value,
    };
    _applyFilter();
    notifyListeners();
    final id = active?.id;
    if (id != null) await _storage.saveProgress(id, _progress.values);
  }

  Future<void> _saveHidden() async {
    _applyFilter();
    notifyListeners();
    final id = active?.id;
    if (id != null) await _storage.saveHidden(id, hiddenCats);
    unawaited(_ensureLoaded());
  }

  /// Secili bolumde [groups] kategorilerini gizler.
  Future<void> hideCategories(String country, Iterable<String> groups) {
    hiddenCats = {
      ...hiddenCats,
      for (final g in groups) hiddenCategoryKey(section, country, g),
    };
    return _saveHidden();
  }

  /// Secili bolumde saglayici kategorisini [name] adiyla gizler (canli TV,
  /// Xtream film ve dizi).
  Future<void> hideProviderCategory(String name) {
    hiddenCats = {
      ...hiddenCats,
      hiddenCategoryKey(section, kCats, name),
    };
    return _saveHidden();
  }

  Future<void> unhideCategory(String key) {
    hiddenCats = {...hiddenCats}..remove(key);
    return _saveHidden();
  }

  Future<void> unhideAll() {
    hiddenCats = {};
    return _saveHidden();
  }

  /// Secili bolumun favorileri (siralama penceresi icin).
  List<Channel> get sectionFavorites =>
      favorites.values.where((c) => c.type == section).toList();

  Future<void> reorderFavorites(int oldIndex, int newIndex) async {
    final next = reorderInSlots<Channel>(
      favorites.values.toList(),
      (c) => c.type == section,
      oldIndex,
      newIndex,
    );
    favorites = {for (final c in next) c.key: c};
    _applyFilter();
    notifyListeners();
    final id = active?.id;
    if (id != null) await _storage.saveFavorites(id, favorites.values);
  }

  // -------------------------------------------------------------- Uyku taymeri

  Duration? get sleepRemaining {
    final at = sleepAt;
    if (at == null) return null;
    final d = at.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  /// [minutes] dakika sonra oynatmayi duraklatir; null kapatir.
  void setSleepTimer(int? minutes) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (minutes == null) {
      sleepAt = null;
    } else {
      sleepAt = DateTime.now().add(Duration(minutes: minutes));
      _sleepTimer = Timer(Duration(minutes: minutes), () {
        sleepAt = null;
        _sleepTimer = null;
        // Bekleyen yeniden baglanma, uyku sonrasi yayini kendiliginden acmasin.
        _slept = true;
        _reconnectTimer?.cancel();
        reconnecting = false;
        reconnectWaiting = false;
        _flushProgress();
        unawaited(player.pause());
        notifyListeners();
      });
    }
    notifyListeners();
  }

  // ----------------------------------------------------------------- Oynatma

  /// Uyku taymeri oynatmayi durdurdu; kullanici oynatana kadar yeniden baglanilmaz.
  bool _slept = false;

  /// [resume] false ise kayitli "kaldigi yer" silinir ve bastan baslanir.
  ///
  /// [auto] true ise bu cagri otomatik yeniden baglanmadir: deneme sayaci
  /// sifirlanmaz. Yedek adres denemesi ([alt]) de sayaci sifirlamaz.
  Future<void> play(
    Channel c, {
    bool alt = false,
    bool resume = true,
    bool auto = false,
  }) async {
    // Onceki film/bolumun kaldigi yeri, yeni yayina gecmeden once kaydet.
    if (current?.key != c.key) _flushProgress(markWatched: true);
    if (!auto && !alt) {
      _slept = false;
      _budget.clear();
      _gaveUpUnstable = false;
      _reconnectUsed = 0;
      _offlineWaits = 0;
      _reconnectTimer?.cancel();
      reconnecting = false;
      reconnectWaiting = false;
    }
    current = c;
    playerError = null;
    _triedAlt = alt;
    _lastPos = Duration.zero;
    _lastAdvance = DateTime.now();
    _playStartedAt = _lastAdvance;
    _advancedOnce = false;
    _vfd.reset();
    _stutter.reset();
    _bufferingSince = null;
    _cacheBase = null;
    final seq = ++_openSeq;
    _attachSurfaceFit();
    if (!alt && !auto && c.type != ContentType.series) _touchRecent(c);
    notifyListeners();
    final url = chooseStreamUrl(
      url: c.url,
      altUrl: c.altUrl,
      live: c.type == ContentType.live,
      format: settings.liveFormat,
      alt: alt,
    );
    // Son kapi: onbellekten, favoriden ya da gecmisten gelse de oynaticiya
    // yalnizca izin verilen turde ve (gerekirse) yerel ag disindaki adresler gider.
    final verdict = checkStreamUrl(url, allowLocal: allowLocalMedia);
    if (!verdict.ok) {
      playerError = verdict.reason;
      try {
        await player.stop();
      } catch (_) {}
      notifyListeners();
      return;
    }
    if (!alt && !auto && speed != 1.0) {
      speed = 1.0;
      try {
        await player.setRate(1.0);
      } catch (_) {}
    }
    final referer = safeReferrer(c.referrer);
    final headers = <String, String>{
      'User-Agent': safeHeaderValue(c.userAgent) ?? settings.userAgent ?? kUserAgent,
      if (referer != null) 'Referer': referer,
    };
    // Onceki yayinda secilen ses/altyazi izi yeni yayinda yoksa sessiz kalmasin.
    if (_tracksChosen) {
      _tracksChosen = false;
      await player.setAudioTrack(AudioTrack.auto());
      await player.setSubtitleTrack(SubtitleTrack.auto());
    }
    if (!resume && !alt && _progress.containsKey(c.key)) {
      _progress = Map.of(_progress)..remove(c.key);
      final id = active?.id;
      if (id != null) unawaited(_storage.saveProgress(id, _progress.values));
    }
    final start = c.type == ContentType.live ? null : resumeStart(_progress[c.key]);
    // Hizli kanal gecisinde (ust uste tiklama, yukari/asagi tuslari) ara kanallar
    // acilmaz: yalnizca sonuncusu acilir. Cozucuyu ve baglantiyi bosuna ac-kapa
    // yapmamak icin kisa bir bekleme var; yeniden baglanma ve yedek adreste yok.
    if (!auto && !alt) {
      await Future<void>.delayed(kOpenSettle);
    }
    if (seq != _openSeq) return;
    await player.open(Media(url, httpHeaders: headers, start: start));
    if (seq != _openSeq) return;
    _openedSeq = seq;
    // Film ile canli yayin ayni boyuttaysa boyut olayi gelmez; yine de guncelle.
    _scheduleRenderSize();
    if (c.type == ContentType.live) _armStable();
  }

  /// Her `play` cagrisi artirir; bekleyen eski cagri, yenisi gelince vazgecer.
  int _openSeq = 0;

  /// Oynaticida gercekten acilmis olan cagri. [_openSeq]'ten farkliysa oynaticidan
  /// gelen konum, hata ve "bitti" bilgisi onceki yayina aittir.
  int _openedSeq = 0;

  bool _tracksChosen = false;

  Future<void> setAudioTrack(AudioTrack t) async {
    _tracksChosen = true;
    await player.setAudioTrack(t);
  }

  Future<void> setSubtitleTrack(SubtitleTrack t) async {
    _tracksChosen = true;
    await player.setSubtitleTrack(t);
  }

  /// Takilma gecmisine bir olay yazar (adres/sifre temizlenir, kanal adi kisaltilir).
  void _note(JournalKind kind, String detail) {
    final name = scrubUrls(redactSecrets(current?.name ?? '-', maskers: _storage.allMaskers));
    final text = scrubUrls(redactSecrets(detail, maskers: _storage.allMaskers));
    final now = DateTime.now();
    _journal = trimJournal([..._journal, JournalEvent(now, kind, name, text)], now);
    unawaited(_storage.writeJournal(encodeJournal(_journal)));
  }

  /// Takilma gecmisini siler (Ayarlar → Sorun giderme).
  Future<void> clearJournal() async {
    _journal = [];
    notifyListeners();
    await _storage.writeJournal(encodeJournal(_journal));
  }

  void _logPlayerError(String err) {
    final full = scrubUrls(redactSecrets(err, maskers: _storage.allMaskers));
    final text = full.length > 200 ? full.substring(0, 200) : full;
    // Art arda gelen ayni hata digerlerini listeden itmesin.
    if (playerErrors.isNotEmpty &&
        playerErrors.last.message == text &&
        playerErrors.last.channel == (current?.name ?? '-')) {
      return;
    }
    playerErrors.add(PlayerErrorEntry(
      DateTime.now(),
      current?.name ?? '-',
      text,
    ));
    if (playerErrors.length > 30) playerErrors.removeAt(0);
  }

  void _onPlayerError(String err) {
    _logPlayerError(err);
    // Yayin surerken gelen tek tuk cozme/sarma hatasi: yeniden acma. Gercek
    // takilma ve donmayi bekci yakalar.
    if (isTransientPlayerError(err)) return;
    // Onceki yayindan kalan ya da ayni kopmanin ikinci, ucuncu hatasi: bir kopma
    // tek deneme sayilir, calisan yedek adres de bozulmaz.
    if (_openedSeq != _openSeq || reconnectWaiting || _slept) return;
    _stableTimer?.cancel();
    final c = current;
    if (c != null &&
        shouldTryAlt(
          triedAlt: _triedAlt,
          hasAlt: c.altUrl != null,
          format: settings.liveFormat,
        )) {
      play(c, alt: true);
      return;
    }
    if (_scheduleReconnect()) return;
    reconnecting = false;
    reconnectWaiting = false;
    playerError = _gaveUpUnstable ? kUnstableMessage : 'Yayın açılamadı';
    notifyListeners();
  }

  /// Canli yayin koptuysa, gecerli deneme sinirina kadar KADEMELI beklemeyle
  /// (ilk bekleme ayardaki sure, sonrakiler iki kati, en cok 20 sn) yeniden dener.
  /// Zamanlama yapildiysa true doner.
  bool _scheduleReconnect() {
    if (reconnectWaiting) return true;
    final c = current;
    if (c == null ||
        _slept ||
        !shouldReconnect(
          enabled: settings.autoReconnect,
          live: c.type == ContentType.live,
          used: _reconnectUsed,
          max: _eff.reconnectTries,
        )) {
      return false;
    }
    // Yeni bir kesinti basliyorsa kayan penceredeki kesinti sayisina bakilir:
    // kanal sik sik kopuyorsa durmadan yeniden baslatilmaz.
    if (_reconnectUsed == 0) {
      final now = DateTime.now();
      if (!_budget.canRecover(now)) {
        _gaveUpUnstable = true;
        return false;
      }
      _budget.record(now);
    }
    _reconnectUsed++;
    reconnecting = true;
    reconnectWaiting = true;
    _stableTimer?.cancel();
    _reconnectTimer?.cancel();
    final delay = reconnectBackoff(settings.reconnectDelaySec, _reconnectUsed);
    _reconnectTimer = Timer(delay, () => unawaited(_reconnectNow(c)));
    notifyListeners();
    return true;
  }

  /// Bekleme bitti: once agin var olup olmadigina bakar (DNS cozumu; saglayiciya
  /// baglanilmaz). Ag yoksa deneme hakki harcamadan 10 sn arayla en cok 3 dk
  /// bekler; ag donunce yeniden baglanir.
  Future<void> _reconnectNow(Channel c) async {
    var cur = current;
    if (cur == null || cur.key != c.key) {
      reconnecting = false;
      reconnectWaiting = false;
      notifyListeners();
      return;
    }
    if (!await _networkReachable(cur.url)) {
      cur = current;
      if (cur == null || cur.key != c.key) {
        reconnecting = false;
        reconnectWaiting = false;
        notifyListeners();
        return;
      }
      if (_offlineWaits < kMaxOfflineWaits) {
        // Ag yokken deneme hakki harcanmaz ([_reconnectUsed] degismez).
        _offlineWaits++;
        _reconnectTimer = Timer(kOfflineRecheck, () => unawaited(_reconnectNow(c)));
        notifyListeners();
        return;
      }
      reconnecting = false;
      reconnectWaiting = false;
      playerError = 'Ağ bağlantısı yok';
      notifyListeners();
      unawaited(player.pause());
      return;
    }
    if (_slept) return;
    _offlineWaits = 0;
    reconnectWaiting = false;
    reconnectCount++;
    // Otomatik biciminde 2., 4. ... denemede diger adres (TS <-> HLS) denenir.
    final useAlt = useAltOnReconnect(
      format: settings.liveFormat,
      hasAlt: cur.altUrl != null,
      attempt: _reconnectUsed,
    );
    unawaited(play(cur, auto: true, alt: useAlt));
  }

  /// Saglayici adresinin sunucu adi cozulebiliyor mu (ag var mi). Hata ya da
  /// 3 sn zaman asiminda "yok" sayilir; adres okunamazsa "var" sayilir.
  Future<bool> _networkReachable(String url) async {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return true;
    try {
      final r =
          await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
      return r.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    } catch (_) {
      return true;
    }
  }

  /// Istatistik kutusu icin koruma satiri.
  String get guardStatsLine =>
      guardLine(
        probe: probeState,
        recoveries: _budget.used(DateTime.now()),
        waits: bufferWaits,
        unstable: _gaveUpUnstable,
      ) +
      guardDiagLine(probeState, _probeDiag) +
      stutterLine(stutterCount, _stutterLast);

  /// Canli yayin bekcisi (2 sn'de bir). Hepsi otomatiktir:
  /// - konum ilerlemiyorsa: once SEBEBE bakar (tamponlama mi, ag mi, cozucu mu);
  ///   veri geliyorsa bekler, yalnizca gercek takilmada yeniden baglanir;
  /// - konum ilerliyorsa: goruntu de ilerliyor mu (ses suruyor, goruntu donuk mu)?
  /// Kullanici duraklattiysa ya da uygulama arka plandaysa karismaz.
  void _checkStall() {
    _tickAdaptive();
    final c = current;
    if (c != null) _probeStutter(c);
    if (c == null || c.type != ContentType.live) return;
    if (_hiddenAt != null) return; // arka planda goruntu yuzeyi durur: alarm verme
    if (!settings.autoReconnect || reconnectWaiting || _handlingStall) return;
    if (!player.state.playing || playerError != null) return;
    final now = DateTime.now();
    final idle = now.difference(_lastAdvance);
    if (idle >= const Duration(seconds: 3)) {
      unawaited(_noteCacheBase());
    } else {
      _probeVideo(c);
    }
    if (!isStalled(
      idle: idle,
      seconds: _eff.stallSeconds,
      advancedOnce: _advancedOnce,
    )) {
      return;
    }
    _lastAdvance = now; // ayni takilma icin tekrar tetiklenmesin
    _handlingStall = true;
    unawaited(_handleStall(c, idle).whenComplete(() {
      _handlingStall = false;
    }));
  }

  /// Takilma penceresinin basinda tampon bitis zamanini not eder (buyuyor mu?).
  Future<void> _noteCacheBase() async {
    if (_cacheBase != null) return;
    final v = double.tryParse(await _getStr('demuxer-cache-time') ?? '');
    _cacheBase ??= v;
  }

  Future<void> _handleStall(Channel c, Duration idle) async {
    final pfc = (await _getStr('paused-for-cache')) == 'yes';
    final cache = double.tryParse(await _getStr('demuxer-cache-duration') ?? '');
    final cacheNow = double.tryParse(await _getStr('demuxer-cache-time') ?? '');
    if (current?.key != c.key) return; // bu sirada kanal degisti
    final now = DateTime.now();
    final base = _cacheBase;
    final since = _bufferingSince;
    final kind = judgeStall(
      pausedForCache: pfc,
      cacheSecs: cache,
      cacheGrowthSecs: (cacheNow != null && base != null) ? cacheNow - base : null,
      buffering: since == null ? Duration.zero : now.difference(since),
      patienceSecs: bufferingPatience(_eff.stallSeconds),
    );
    if (kind == StallKind.buffering) {
      // Veri geliyor, yavas ama canli: yeniden baglanmak tamponu bosaltip
      // durumu kotulestirir. Sabirla bekle, sonraki pencerede tekrar bak.
      if (since == null) {
        _bufferingSince = now.subtract(idle);
        bufferWaits++;
        _note(JournalKind.buffering, '${idle.inSeconds} sn');
        _logPlayerError('Yayın yavaş (${idle.inSeconds} sn), tampon doluyor: bekleniyor');
      }
      _cacheBase = cacheNow;
      return;
    }
    _bufferingSince = null;
    stallCount++;
    _logPlayerError('Yayın takıldı (${idle.inSeconds} sn, ${kind.label})');
    _note(
      kind == StallKind.decoder ? JournalKind.decoder : JournalKind.network,
      '${idle.inSeconds} sn',
    );
    if (kind == StallKind.decoder) {
      await _noteDecoderFreeze(now);
    } else {
      _noteTrouble(now);
    }
    if (current?.key != c.key) return;
    if (_scheduleReconnect()) return;
    _giveUp();
  }

  /// Cozucu kaynakli takilmayi kaydeder; 10 dk icinde iki kez olursa cozucu
  /// bu cihaz icin bir kademe yedege alinir (Uyumlu, sonra Yazilim).
  Future<void> _noteDecoderFreeze(DateTime now) async {
    _decoderFreezes
      ..add(now)
      ..removeWhere((t) => now.difference(t) > const Duration(minutes: 10));
    final ladder = hwLadder(settings.hwdec, windows: Platform.isWindows);
    if (_hwLevel < ladder.length - 1 && shouldEscalateDecoder(_decoderFreezes, now)) {
      _hwLevel++;
      _decoderFreezes.clear();
      final v = hwAt(ladder, _hwLevel);
      await _setStr('hwdec', v);
      _saveHwLearn();
      _logPlayerError('Çözücü yedeğe alındı: $v');
    }
  }

  /// Otomatik kurtarma tukendi: durdur, "Tekrar dene" dugmesi gorunsun.
  void _giveUp() {
    _note(JournalKind.gaveUp,
        _gaveUpUnstable ? 'kısa sürede çok kez koptu' : 'otomatik kurtarma tükendi');
    reconnecting = false;
    reconnectWaiting = false;
    playerError = _gaveUpUnstable ? kUnstableMessage : 'Yayın takıldı';
    notifyListeners();
    unawaited(player.pause());
  }

  /// Konum ilerlerken goruntunun de ilerleyip ilerlemedigine bakar (4 sn'de bir):
  /// mpv `time-pos` (son gosterilen kare) ile `audio-pts` (ses) karsilastirilir.
  /// Sinyal okunamazsa hicbir sey yapilmaz.
  void _probeVideo(Channel c) {
    if (_probing || !_advancedOnce) return;
    final now = DateTime.now();
    if (now.difference(_playStartedAt) < const Duration(seconds: kStallOpenGrace)) {
      return;
    }
    _probeTick++;
    if (_probeTick.isOdd) return;
    // Sinyal okunamiyorsa (3 ardisik basarisizlik) dakikada bir denenir.
    if (_probeFailures >= 3 && _probeTick % 30 != 0) return;
    _probing = true;
    unawaited(() async {
      try {
        final tp = await _getRaw('time-pos');
        final ap = await _getRaw('audio-pts');
        if (current?.key != c.key || _hiddenAt != null || !player.state.playing) {
          return;
        }
        final p = parsePositions(tp, ap);
        final ok = p.video != null && p.audio != null;
        _probeFailures = ok ? 0 : _probeFailures + 1;
        _probeDiag = ok
            ? null
            : scrubUrls(redactSecrets(
                describeProbe(tp, ap),
                maskers: _storage.allMaskers,
              ));
        final frozen = _vfd.add(DateTime.now(), p);
        final next = !ok
            ? ProbeState.unknown
            : (_vfd.seen ? ProbeState.ok : ProbeState.measuring);
        if (next != probeState) {
          probeState = next;
          notifyListeners();
        }
        if (frozen) await _onVideoFreeze(c);
      } catch (_) {
        // Olcum hatasi hicbir kurtarma tetiklemez.
      } finally {
        _probing = false;
      }
    }());
  }

  /// Kasma izleme (canli ve film/dizi, 4 sn'de bir): konum ilerlerken atlanan
  /// karelerin orani yuksek VE tamponda veri varsa sorun agda degil, bu cihazin
  /// goruntuyu cozmesindedir. Yalnizca bildirir ve kaydeder; yayina ya da
  /// cozucu secimine dokunmaz. Sinyal okunamazsa hicbir sey yapmaz.
  void _probeStutter(Channel c) {
    if (_stutterBusy || !_advancedOnce || _hiddenAt != null) return;
    if (!player.state.playing || playerError != null || reconnectWaiting) return;
    if (player.state.rate != 1.0) {
      _stutter.reset();
      return;
    }
    final now = DateTime.now();
    if (now.difference(_playStartedAt) < const Duration(seconds: kStallOpenGrace)) {
      return;
    }
    _stutterTick++;
    if (_stutterTick.isOdd) return;
    _stutterBusy = true;
    unawaited(() async {
      try {
        final dr = int.tryParse(await _getRaw('frame-drop-count') ?? '');
        final dd = int.tryParse(await _getRaw('decoder-frame-drop-count') ?? '');
        final fps = double.tryParse(await _getRaw('container-fps') ?? '');
        final cache = double.tryParse(await _getRaw('demuxer-cache-duration') ?? '');
        final pfc = (await _getRaw('paused-for-cache')) == 'yes';
        if (current?.key != c.key || !player.state.playing || _hiddenAt != null) {
          return;
        }
        final drops = (dr == null && dd == null) ? null : (dr ?? 0) + (dd ?? 0);
        final hit = _stutter.add(
          DateTime.now(),
          drops: drops,
          fps: fps,
          cacheHealthy: !pfc && cache != null && cache >= kDecoderCacheSecs,
        );
        if (hit != null) {
          stutterCount++;
          _stutterLast = hit.text;
          _logPlayerError('Kasma: kare kaybı ${hit.text}, tampon sağlıklı');
          _note(JournalKind.stutter, hit.text);
          notifyListeners();
        }
      } catch (_) {
        // Olcum hatasi hicbir sey tetiklemez.
      } finally {
        _stutterBusy = false;
      }
    }());
  }

  /// Ham mpv degeri; okuma hatasinda `!HataTuru` metni doner (teshis icin).
  Future<String?> _getRaw(String key) async {
    try {
      final v = await (player.platform as dynamic).getProperty(key);
      return v?.toString();
    } catch (e) {
      return '!${e.runtimeType}';
    }
  }

  /// Ses suruyor, goruntu donuk. Bu libmpv'de donmanin sebebi (cozucu mu, saglayici
  /// mi) ayirt edilemez; bu yuzden once yayin ayni cozucuyle yeniden acilir. 10 dk
  /// icinde ikinci kez olursa cozucu bir kademe yedege alinir (Uyumlu, sonra
  /// Yazilim). Kesinti butcesi (10 dk'da 4) ve ust uste baglanma siniri gecerlidir.
  Future<void> _onVideoFreeze(Channel c) async {
    _vfd.reset();
    _stutter.reset();
    final now = DateTime.now();
    stallCount++;
    _logPlayerError('Görüntü dondu, ses sürüyor');
    _note(JournalKind.freeze, 'ses sürüyor');
    await _noteDecoderFreeze(now);
    if (current?.key != c.key) return;
    if (_scheduleReconnect()) return;
    _giveUp();
  }

  /// Yayin 30 sn kesintisiz surerse yeniden baglanma sayaci sifirlanir.
  void _armStable() {
    _stableTimer?.cancel();
    _stableTimer = Timer(const Duration(seconds: 30), () {
      // Goruntu hic gelmediyse yayin "kararli" degildir: sayac sifirlanmaz.
      if (current == null) return;
      if (!_advancedOnce) {
        _armStable();
        return;
      }
      _reconnectUsed = 0;
      if (reconnecting) {
        reconnecting = false;
        notifyListeners();
      }
    });
  }

  /// Canli yayini elle yeniler (yayin donmus ya da koptuysa).
  Future<void> reloadStream() async {
    final c = current;
    if (c != null) await play(c);
  }

  // ------------------------------------------------- Hiz, istatistik, izlendi

  Future<void> setSpeed(double v) async {
    if (!kSpeedChoices.contains(v)) return;
    speed = v;
    notifyListeners();
    try {
      await player.setRate(v);
    } catch (_) {}
  }

  /// Oynatici istatistikleri (mpv ozellikleri). Okunamayan ozellikler atlanir.
  Future<Map<String, String>> readStats() async {
    final out = <String, String>{};
    for (final k in [...kStatsProps, if (Platform.isWindows) kHwdecRawProp]) {
      final v = await _getStr(k);
      if (v != null && v.isNotEmpty) out[k] = v;
    }
    return out;
  }

  /// Istatistik satirinda secimin yaninda gosterilecek ad (yalnizca Windows).
  String? get decoderChoiceLabel => Platform.isWindows ? settings.hwdec.label : null;

  bool isWatched(Channel c) => _watched.contains(c.key);

  /// Bolum ve film anahtari (oynatma adresi) ile sorgu; dizi bolumleri icin.
  bool isWatchedKey(String key) => _watched.contains(key);

  /// [items] icin izlendi isaretini koyar ya da kaldirir.
  Future<void> setWatched(Iterable<Channel> items, bool watched) =>
      setWatchedKeys([for (final c in items) c.key], watched);

  Future<void> setWatchedKeys(Iterable<String> keys, bool watched) async {
    final next = applyWatched(_watched, keys, watched);
    if (identical(next, _watched)) return;
    _watched = next;
    notifyListeners();
    final id = active?.id;
    if (id != null) await _storage.saveWatched(id, _watched);
  }

  Future<void> toggleWatched(Channel c) => setWatched([c], !isWatched(c));

  /// Onceki / sonraki kanal ya da bolum (+1 sonraki, -1 onceki).
  bool get canZap {
    final c = current;
    if (c == null) return false;
    if (c.type == ContentType.live) return true;
    if (c.type == ContentType.series) return _queue.length > 1;
    return false;
  }

  /// Son izlenen (simdiki yayindan onceki) canli kanal; yoksa null.
  Channel? get lastLive => previousLive(recents, current?.url);

  /// Son izlenen canli kanala doner.
  void zapLast() {
    final c = lastLive;
    if (c != null) play(c);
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
              liveCatKey(c) == liveCatKey(cur))
          .toList();
    }
    if (list.isEmpty) return;
    final i = list.indexWhere((c) => c.url == cur.url);
    final n = i < 0 ? 0 : (i + delta) % list.length;
    play(list[n]);
  }

  /// Oynatmayi durdurur (film/dizi sayfasindan cikinca).
  Future<void> stopPlayback() async {
    _flushProgress(markWatched: true);
    _openSeq++;
    _reconnectTimer?.cancel();
    _stableTimer?.cancel();
    reconnecting = false;
    reconnectWaiting = false;
    current = null;
    playerError = null;
    notifyListeners();
    await player.stop();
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

  // ------------------------------------------------------------------ Goruntu

  Future<void> _setProp(String key, int value) async {
    try {
      await (player.platform as dynamic).setProperty(key, value.toString());
    } catch (_) {
      // Bu surucu ozelligi desteklemiyorsa sessizce gecilir.
    }
  }

  Future<void> _setStr(String key, String value) async {
    try {
      await (player.platform as dynamic).setProperty(key, value);
    } catch (_) {
      // Bu surucu ozelligi desteklemiyorsa sessizce gecilir.
    }
  }

  Future<String?> _getStr(String key) async {
    try {
      final v = await (player.platform as dynamic).getProperty(key);
      return v?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<void> setPicture(String key, int value) async {
    picture = {...picture, key: value};
    notifyListeners();
    await _setProp(key, value);
    await _storage.savePicture(picture);
  }

  Future<void> resetPicture() async {
    picture = {for (final k in Storage.pictureKeys) k: 0};
    notifyListeners();
    for (final k in Storage.pictureKeys) {
      await _setProp(k, 0);
    }
    await _storage.savePicture(picture);
  }

  // --- Windows: mpv cizim boyutunu ekrandaki video boyutuna yaklastirir. ---
  double _boxW = 0;
  double _boxH = 0;
  Timer? _renderTimer;
  StreamSubscription<int?>? _renderWSub;
  StreamSubscription<int?>? _renderHSub;
  RenderSize? _renderApplied;

  /// Oynatici alaninin fiziksel piksel boyutu (arayuz bildirir). Yalnizca
  /// Windows'ta, keskin cizim ([_wantsFit]) acikken cizim boyutu degisir.
  void updateRenderBox(double wPx, double hPx) {
    if (!Platform.isWindows || !wPx.isFinite || !hPx.isFinite) return;
    if ((wPx - _boxW).abs() < 2 && (hPx - _boxH).abs() < 2) return;
    _boxW = wPx;
    _boxH = hPx;
    _scheduleRenderSize();
  }

  void _initRenderSize() {
    if (!Platform.isWindows) return;
    // Video boyutu degisince (kanal degisimi) media_kit kendi boyutuna doner;
    // istedigimiz boyutu yeniden uygulariz.
    _renderWSub = player.stream.width.listen((_) {
      _renderApplied = null;
      _scheduleRenderSize();
    });
    _renderHSub = player.stream.height.listen((_) {
      _renderApplied = null;
      _scheduleRenderSize();
    });
  }

  /// Oynayan icerik icin ekran boyutunda keskin cizim acik mi? Canli yayinda
  /// yalnizca Windows'ta (Android cihazlarda denenmedi).
  bool get _wantsFit {
    final c = current;
    if (c == null) return false;
    if (c.type == ContentType.live) return Platform.isWindows && settings.sharpLive;
    return settings.sharpVod;
  }

  bool _surfaceFitSet = false;

  /// Video eklentisine cizim yuzeyi boyutunu sorma islevini verir (alan,
  /// tool/patch_media_kit.py ile eklenir). Android'de boyut yayin acilirken bir
  /// kez belirlenir; oynarken yuzey yeniden kurulmaz. Windows'ta kanal gecisinde
  /// yuzey dogrudan ekran boyutunda kalir: her yeniden kurulus ekran karti bellegi
  /// sizdirir (gecis basina 30-50 MB olculdu).
  void _attachSurfaceFit() {
    if (!(Platform.isAndroid || Platform.isWindows) || _surfaceFitSet) return;
    _surfaceFitSet = true;
    unawaited(video.platform.future.then((c) {
      (c as dynamic).surfaceFit = Platform.isWindows ? _windowsSurfaceFit : _androidSurfaceFit;
    }).catchError((Object _) {
      // Alan yoksa video kendi boyutunda cizilir.
    }));
  }

  List<int>? _androidSurfaceFit(int videoW, int videoH) {
    if (!_wantsFit) return null;
    final v = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    if (v == null) return null;
    final s = v.display.size.isEmpty ? v.physicalSize : v.display.size;
    // Tam ekran yatay acilir: cihaz dik tutulurken de yatay boyut kullanilir.
    final r = renderSizeFor(
      videoW: videoW,
      videoH: videoH,
      boxW: s.longestSide,
      boxH: s.shortestSide,
      cover: scaleMode == ScaleMode.fill,
    );
    return r == null ? null : [r.width, r.height];
  }

  List<int>? _windowsSurfaceFit(int videoW, int videoH) {
    final r = _windowsRenderSize(videoW, videoH);
    return r == null ? null : [r.width, r.height];
  }

  RenderSize? _windowsRenderSize(int videoW, int videoH) => _wantsFit
      ? renderSizeFor(
          videoW: videoW,
          videoH: videoH,
          boxW: _boxW,
          boxH: _boxH,
          cover: scaleMode == ScaleMode.fill,
          maxW: kRenderMaxWidthWindows,
          maxH: kRenderMaxHeightWindows,
        )
      : null;

  void _scheduleRenderSize() {
    if (!Platform.isWindows) return;
    _renderTimer?.cancel();
    _renderTimer = Timer(const Duration(milliseconds: 350), () => unawaited(_applyRenderSize()));
  }

  Future<void> _applyRenderSize() async {
    try {
      final want = _windowsRenderSize(player.state.width ?? 0, player.state.height ?? 0);
      if (want == _renderApplied) return;
      _renderApplied = want;
      await video.setSize(width: want?.width, height: want?.height);
    } catch (_) {
      // Cizim boyutu ayari basarisiz olursa video kendi boyutunda cizilir.
    }
  }

  Future<void> setScaleMode(ScaleMode m) async {
    scaleMode = m;
    notifyListeners();
    _scheduleRenderSize();
    await _storage.saveScaleMode(m.name);
  }

  Future<void> cycleScale() =>
      setScaleMode(ScaleMode.values[(scaleMode.index + 1) % ScaleMode.values.length]);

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
    if (e is SecretStoreException) return e.message;
    final s = e.toString();
    final text = s.startsWith('Exception: ') ? s.substring(11) : s;
    // Adres, kullanici adi ve sifre hata metinlerinde gorunmesin.
    return redactSecrets(text, maskers: _storage.allMaskers);
  }

  /// Onceki calistirmadan kalan guncelleme sonucunu okur (Windows'ta yarim
  /// kalan degisikligi geri alir) ve surum degistiyse bildirim hazirlar.
  Future<void> _checkUpdateResult() async {
    final note = await recoverAtStartup();
    final prev = _storage.lastRunVersion;
    if (note != null) {
      updateNotice = note;
      _updateProblem = !note.startsWith('Güncelleme tamamlandı');
    } else if (prev != null && prev != kAppVersion) {
      updateNotice = 'Güncellendi: $prev → $kAppVersion';
    }
    if (prev != kAppVersion) await _storage.setLastRunVersion(kAppVersion);
  }

  /// Arayuzun gosterebilecegi, gizli bilgisi temizlenmis hata metni.
  String describeError(Object e) => _friendly(e);

  @override
  void dispose() {
    _flushProgress(markWatched: true);
    _sleepTimer?.cancel();
    _progTimer?.cancel();
    _reconnectTimer?.cancel();
    _stableTimer?.cancel();
    _watchdog?.cancel();
    _posSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _refreshTimer?.cancel();
    _queryTimer?.cancel();
    _traceTimer?.cancel();
    unawaited(setWifiLock(false));
    _renderTimer?.cancel();
    _renderWSub?.cancel();
    _renderHSub?.cancel();
    _devSub?.cancel();
    _errSub?.cancel();
    _playSub?.cancel();
    _doneSub?.cancel();
    player.dispose();
    super.dispose();
  }
}
