import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/epg_service.dart';
import 'package:iptv_player/services/net_guard.dart';

Future<String> read(Stream<List<int>> s) async =>
    utf8.decode([for (final c in await gunzipIfNeeded(s).toList()) ...c]);

void main() {
  const xml = '<tv><programme/></tv>';

  test('gzip veri acilir, ilk iki bayt ayri parcada gelse de', () async {
    final z = gzip.encode(utf8.encode(xml));
    expect(await read(Stream.value(z)), xml);
    expect(
      await read(Stream.fromIterable([z.sublist(0, 1), z.sublist(1, 9), z.sublist(9)])),
      xml,
    );
  });

  test('acik veri ve bos veri aynen gecer', () async {
    expect(await read(Stream.value(utf8.encode(xml))), xml);
    expect(await read(const Stream<List<int>>.empty()), '');
  });

  test('okuma hatasi yutulmaz', () async {
    Stream<List<int>> bad() async* {
      yield utf8.encode('<tv>');
      throw const NetGuardException('kesildi');
    }

    await expectLater(
        gunzipIfNeeded(bad()).toList(), throwsA(isA<NetGuardException>()));
  });

  test('sunucu susarsa sure sinirli okuma hata verir, beklemez', () async {
    final c = StreamController<List<int>>();
    c.add([1]);
    await expectLater(
      limitStream(
        c.stream,
        100,
        maxTime: const Duration(minutes: 1),
        maxIdle: const Duration(milliseconds: 50),
      ).toList(),
      throwsA(isA<NetGuardException>()),
    );
    unawaited(c.close());
  });
}
