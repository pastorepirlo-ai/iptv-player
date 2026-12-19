import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/backup.dart';
import 'package:iptv_player/services/library_prefs.dart';
import 'package:iptv_player/services/secret_store.dart';
import 'package:iptv_player/services/secrets.dart';
import 'package:iptv_player/services/storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Butun degerler uydurmadir.
const _server = 'http://tv-demo.example:8080';
const _user = 'demo_user';
const _pass = 'demo_pass_1';

const _legacy = PlaylistSource(
  id: '1',
  name: 'Demo',
  type: SourceType.xtream,
  url: _server,
  username: _user,
  password: _pass,
  epgUrl: 'http://tv-demo.example:8080/xmltv.php',
);

Channel _channel() => Channel(
      name: 'Kanal',
      url: '$_server/live/$_user/$_pass/7.ts',
      group: 'Haber',
      country: 'TR',
      type: ContentType.live,
    );

/// Yazma isteklerini reddeden depo (guvenli depo bozuk gibi).
class _BrokenStore implements SecretStore {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async =>
      throw const SecretStoreException('Güvenli depoya yazılamadı');

  @override
  Future<void> delete(String key) async {}
}

Future<Storage> _open(SecretStore store, Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final s = Storage(secrets: store);
  await s.init();
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('eski acik metin kayit guvenli depoya tasinir', () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {
      'sources': jsonEncode([_legacy.toJson()]),
    });

    final list = await storage.loadSources();
    expect(list.single.password, _pass);
    expect(storage.warning, isNull);

    // Sifre ve adres guvenli depoda.
    expect(store.data[secretKey('1', 'pass')], _pass);
    expect(store.data[secretKey('1', 'user')], _user);
    expect(store.data[secretKey('1', 'url')], _server);

    // Tercihlerde acik metin kalmaz.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('sources'), isFalse);
    final index = prefs.getString('sources_v2')!;
    expect(index.contains(_pass), isFalse);
    expect(index.contains(_user), isFalse);
    expect(index.contains('tv-demo.example'), isFalse);
  });

  test('tasimadan sonra tekrar acinca ayni kaynak okunur', () async {
    final store = MemorySecretStore();
    var storage = await _open(store, {
      'sources': jsonEncode([_legacy.toJson()]),
    });
    await storage.loadSources();

    final prefs = await SharedPreferences.getInstance();
    final snapshot = {
      for (final k in prefs.getKeys()) k: prefs.get(k)!,
    };
    storage = await _open(store, snapshot);
    final again = await storage.loadSources();
    expect(again.single.url, _server);
    expect(again.single.username, _user);
    expect(again.single.password, _pass);
    expect(again.single.epgUrl, _legacy.epgUrl);
  });

  test('tasima basarisiz olursa eski kayit korunur ve uyari verilir', () async {
    final storage = await _open(_BrokenStore(), {
      'sources': jsonEncode([_legacy.toJson()]),
    });
    final list = await storage.loadSources();
    expect(list.single.password, _pass);
    expect(storage.warning, isNotNull);
    expect(storage.warning!.contains(_pass), isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('sources'), isTrue);
    expect(prefs.containsKey('sources_v2'), isFalse);
  });

  test('saveSources sifreyi tercihlere yazmaz', () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);

    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      final v = prefs.get(k).toString();
      expect(v.contains(_pass), isFalse, reason: k);
      expect(v.contains('tv-demo.example'), isFalse, reason: k);
    }
    expect(store.data[secretKey('1', 'pass')], _pass);
  });

  test('guvenli depo yazilamazsa saveSources atar, acik metne dusmez', () async {
    final storage = await _open(_BrokenStore(), {});
    await storage.loadSources();
    await expectLater(
      storage.saveSources([_legacy]),
      throwsA(isA<SecretStoreException>()),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('sources'), isFalse);
    expect(prefs.containsKey('sources_v2'), isFalse);
  });

  test('silinen kaynagin sifreleri depodan da silinir', () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);
    expect(store.data, isNotEmpty);

    await storage.saveSources([]);
    expect(store.data.keys.where((k) => k.startsWith('iptv.1.')), isEmpty);
  });

  test('favoriler maskeli yazilir ve acik okunur', () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);

    final c = _channel();
    await storage.saveFavorites('1', [c]);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('fav_1')!.join();
    expect(raw.contains(_pass), isFalse);
    expect(raw.contains(_user), isFalse);
    expect(raw.contains('tv-demo.example'), isFalse);

    final back = storage.loadFavorites('1').values.single;
    expect(back.url, c.url);
  });

  test('son izlenenler maskeli yazilir ve acik okunur', () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);

    final c = _channel();
    await storage.saveRecents('1', [c]);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('rec_1')!.join().contains(_pass), isFalse);
    expect(storage.loadRecents('1').single.url, c.url);
  });

  test('tasima sirasinda eski favori ve son izlenenler maskelenir', () async {
    final c = _channel();
    final store = MemorySecretStore();
    final storage = await _open(store, {
      'sources': jsonEncode([_legacy.toJson()]),
      'fav_1': [jsonEncode(c.toJson())],
      'rec_1': [jsonEncode(c.toJson())],
    });
    await storage.loadSources();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('fav_1')!.join().contains(_pass), isFalse);
    expect(prefs.getStringList('rec_1')!.join().contains(_pass), isFalse);
    expect(storage.loadFavorites('1').values.single.url, c.url);
  });

  test('kaldigi yer maskeli yazilir ve acik okunur', () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);

    final movie = Channel(
      name: 'Film',
      url: '$_server/movie/$_user/$_pass/55.mp4',
      group: 'Aksiyon',
      type: ContentType.movie,
    );
    await storage.saveProgress('1', [
      ProgressEntry(channel: movie, posMs: 600000, durMs: 6000000, savedAtMs: 1),
    ]);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('prog_1')!.join();
    expect(raw.contains(_pass), isFalse);
    expect(raw.contains(_user), isFalse);
    expect(raw.contains('tv-demo.example'), isFalse);

    final back = storage.loadProgress('1').single;
    expect(back.channel.url, movie.url);
    expect(back.posMs, 600000);
    expect(back.durMs, 6000000);
  });

  test('gizli kategoriler kaydedilir; kaynak silinince kaldigi yer ve gizli silinir',
      () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);

    await storage.saveHidden('1', {'live|TR|Spor', 'movie|TR|Korku'});
    expect(storage.loadHidden('1'), {'live|TR|Spor', 'movie|TR|Korku'});

    await storage.deleteCache('1');
    expect(storage.loadHidden('1'), isEmpty);
    expect(storage.loadProgress('1'), isEmpty);
  });

  test('izlendi isaretleri maskeli yazilir, acik okunur ve kaynak silinince silinir',
      () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);

    final key = '$_server/series/$_user/$_pass/9.mkv';
    await storage.saveWatched('1', [key, 'series:42']);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('wat_1')!.join();
    expect(raw.contains(_pass), isFalse);
    expect(raw.contains(_user), isFalse);
    expect(raw.contains('tv-demo.example'), isFalse);

    expect(storage.loadWatched('1').toList(), [key, 'series:42']);

    await storage.deleteCache('1');
    expect(storage.loadWatched('1'), isEmpty);
  });

  test('yedek icin disari verilen listeler maskeli; geri yuklenince acik okunur',
      () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    await storage.loadSources();
    await storage.saveSources([_legacy]);

    final c = _channel();
    await storage.saveFavorites('1', [c]);
    await storage.saveWatched('1', [c.url]);
    await storage.saveHidden('1', {'live|TR|Spor'});

    final out = storage.exportPerSource('1');
    expect(out.keys.toSet(), kPerSourceKeys.toSet());
    final text = jsonEncode(out);
    expect(text.contains(_pass), isFalse);
    expect(text.contains(_user), isFalse);
    expect(text.contains('tv-demo.example'), isFalse);
    // Yedegin kendi guvenlik kontrolu de temiz bulur.
    expect(storage.allMaskers.every((m) => m.mask(text) == text), isTrue);

    // Baska bir (bos) cihaza geri yukleme: ayni kimlik bilgisiyle acik okunur.
    final other = await _open(MemorySecretStore(), {});
    await other.loadSources();
    await other.saveSources([_legacy]);
    await other.importPerSource('1', out);
    expect(other.loadFavorites('1').values.single.url, c.url);
    expect(other.loadWatched('1'), {c.url});
    expect(other.loadHidden('1'), {'live|TR|Spor'});
  });

  test('TMDb anahtari yalnizca guvenli depoda durur', () async {
    final store = MemorySecretStore();
    final storage = await _open(store, {});
    expect(await storage.readTmdbKey(), isNull);

    await storage.writeTmdbKey('fake-tmdb-key-123');
    expect(await storage.readTmdbKey(), 'fake-tmdb-key-123');

    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      expect('${prefs.get(k)}'.contains('fake-tmdb-key-123'), isFalse);
    }

    // Kaynak listesini kaydetmek anahtari silmez.
    await storage.saveSources([_legacy]);
    await storage.saveSources([]);
    expect(await storage.readTmdbKey(), 'fake-tmdb-key-123');

    await storage.deleteTmdbKey();
    expect(await storage.readTmdbKey(), isNull);
  });
}
