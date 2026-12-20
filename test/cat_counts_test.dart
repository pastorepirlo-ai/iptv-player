import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/cat_counts.dart';

Map<String, int> _countWhole(String text) {
  final c = CategoryIdCounter()..add(text);
  return c.finish();
}

Map<String, int> _countChunks(String text, int size) {
  final c = CategoryIdCounter();
  for (var i = 0; i < text.length; i += size) {
    c.add(text.substring(i, i + size > text.length ? text.length : i + size));
  }
  return c.finish();
}

void main() {
  // Karisik bicimler: metin, sayi, bosluklu, cok haneli numara.
  final sample = jsonEncode([
    {'stream_id': 1, 'name': 'A', 'category_id': '5'},
    {'stream_id': 2, 'name': 'B', 'category_id': '5'},
    {'stream_id': 3, 'name': 'C', 'category_id': 12345},
    {'stream_id': 4, 'name': 'D', 'category_id': '12345'},
    {'stream_id': 5, 'name': 'E', 'category_id': null},
    {'stream_id': 6, 'name': 'F', 'category_ids': [5]},
    {'stream_id': 7, 'name': 'xcategory_id', 'xcategory_id': '9'},
    {'stream_id': 8, 'name': 'G', 'category_id': '7'},
  ]);
  const want = {'5': 2, '12345': 2, '7': 1};

  group('CategoryIdCounter', () {
    test('metin ve sayi bicimini sayar, benzer alan adlarini saymaz', () {
      expect(_countWhole(sample), want);
    });

    test('bosluklu JSON da sayilir', () {
      expect(_countWhole('{"category_id" : "8"} {"category_id":  9 }'),
          {'8': 1, '9': 1});
    });

    test('her parca boyutunda sonuc ayni (sinirda bolunme)', () {
      for (var size = 1; size <= 40; size++) {
        expect(_countChunks(sample, size), want, reason: 'parca=$size');
      }
    });

    test('her bolunme noktasinda sonuc ayni', () {
      for (var i = 0; i <= sample.length; i++) {
        final c = CategoryIdCounter()
          ..add(sample.substring(0, i))
          ..add(sample.substring(i));
        expect(c.finish(), want, reason: 'nokta=$i');
      }
    });

    test('yarim kalan sayi yanlis sayilmaz: "12" | "3" -> 123', () {
      final c = CategoryIdCounter()
        ..add('{"category_id":"12')
        ..add('3"}');
      expect(c.finish(), {'123': 1});
    });

    test('akisin sonundaki sayi kapatilir', () {
      expect(_countWhole('{"category_id":42'), {'42': 1});
    });

    test('cok uzun numara (9 haneden fazla) yok sayilir', () {
      expect(_countWhole('{"category_id":"1234567890"}'), isEmpty);
    });
  });

  group('countCategoryIds', () {
    test('UTF-8 gövdeyi tek tek bayt parcalarina bolunmus akistan sayar', () async {
      final body = utf8.encode(jsonEncode([
        for (var i = 0; i < 50; i++)
          {'name': 'Çok güzel film ⚡ $i', 'category_id': '${i % 3}'},
      ]));
      for (final size in [1, 2, 3, 7, 64]) {
        final chunks = <List<int>>[
          for (var i = 0; i < body.length; i += size)
            body.sublist(i, i + size > body.length ? body.length : i + size),
        ];
        final out = await countCategoryIds(Stream.fromIterable(chunks));
        expect(out, {'0': 17, '1': 17, '2': 16}, reason: 'parca=$size');
      }
    });
  });

  group('Kayit (onbellek)', () {
    test('gidis donus', () {
      final at = DateTime.fromMillisecondsSinceEpoch(1700000000000);
      final back = decodeCatCounts(encodeCatCounts({'5': 2137, '9': 0}, at))!;
      expect(back.counts, {'5': 2137, '9': 0});
      expect(back.at, at);
    });

    test('bozuk ya da beklenmeyen veri null verir', () {
      expect(decodeCatCounts('bozuk'), isNull);
      expect(decodeCatCounts('[]'), isNull);
      expect(decodeCatCounts('{"t":"x","c":{}}'), isNull);
      expect(decodeCatCounts('{"t":1}'), isNull);
    });

    test('gecersiz satirlar atilir', () {
      final back = decodeCatCounts(
          '{"t":1,"c":{"5":10,"6":-1,"7":"x","":3,"12345678901234":4,"8":999999999}}')!;
      expect(back.counts, {'5': 10});
    });
  });
}
