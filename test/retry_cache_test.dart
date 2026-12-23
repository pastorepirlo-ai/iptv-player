import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/retry_cache.dart';

void main() {
  test('tamamlanan sonuc (bos olsa da) bir kez istenir', () async {
    final c = RetryCache<String>();
    var n = 0;
    Future<(String?, bool)> load() async {
      n++;
      return (null, true);
    }

    expect(await c.get('a', load), isNull);
    expect(await c.get('a', load), isNull);
    expect(n, 1);
  });

  test('alinamayan sonuc sonraki istekte yeniden denenir', () async {
    final c = RetryCache<String>();
    var n = 0;
    Future<(String?, bool)> load() async {
      n++;
      return n == 1 ? (null, false) : ('konu', true);
    }

    expect(await c.get('a', load), isNull);
    expect(await c.get('a', load), 'konu');
    expect(await c.get('a', load), 'konu');
    expect(n, 2);
  });

  test('yarim sonuc verilir ama saklanmaz', () async {
    final c = RetryCache<String>();
    var n = 0;
    Future<(String?, bool)> load() async {
      n++;
      return ('yarim', false);
    }

    expect(await c.get('a', load), 'yarim');
    expect(await c.get('a', load), 'yarim');
    expect(n, 2);
  });

  test('hata cagirana iletilmez ve saklanmaz', () async {
    final c = RetryCache<String>();
    expect(await c.get('a', () async => throw Exception('ag')), isNull);
    expect(await c.get('a', () => throw Exception('ag')), isNull);
    expect(await c.get('a', () async => ('konu', true)), 'konu');
  });

  test('suren istek paylasilir', () async {
    final c = RetryCache<String>();
    final gate = Completer<(String?, bool)>();
    var n = 0;
    Future<(String?, bool)> load() {
      n++;
      return gate.future;
    }

    final a = c.get('a', load);
    final b = c.get('a', load);
    gate.complete(('konu', true));
    expect(await a, 'konu');
    expect(await b, 'konu');
    expect(n, 1);
  });

  test('temizlikten sonra biten eski istek yeni kaydi silmez', () async {
    final c = RetryCache<String>();
    final old = Completer<(String?, bool)>();
    final first = c.get('a', () => old.future);
    c.clear();
    expect(await c.get('a', () async => ('yeni', true)), 'yeni');
    old.complete((null, false));
    expect(await first, isNull);
    expect(await c.get('a', () async => ('baska', true)), 'yeni');
  });
}
