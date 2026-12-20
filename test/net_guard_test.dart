import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/net_guard.dart';

void main() {
  group('limitStream / readLimited', () {
    test('sinir icinde veri aynen iletilir', () async {
      final out = await readLimited(
        Stream.fromIterable([
          [1, 2, 3],
          [4, 5],
        ]),
        5,
      );
      expect(out, [1, 2, 3, 4, 5]);
    });

    test('sinir asilirsa NetGuardException atilir', () async {
      await expectLater(
        readLimited(
          Stream.fromIterable([
            [1, 2, 3],
            [4, 5, 6],
          ]),
          5,
        ),
        throwsA(isA<NetGuardException>()),
      );
    });

    test('sure siniri asilirsa NetGuardException atilir', () async {
      Stream<List<int>> slow() async* {
        yield [1];
        await Future<void>.delayed(const Duration(milliseconds: 80));
        yield [2];
      }

      await expectLater(
        limitStream(slow(), 100, maxTime: const Duration(milliseconds: 20)).toList(),
        throwsA(isA<NetGuardException>()),
      );
    });

    test('hata mesaji sabittir', () {
      expect(
        const NetGuardException('EPG çok büyük').toString(),
        'EPG çok büyük',
      );
    });
  });

  group('icerik kontrolleri', () {
    test('startsWithMarkup HTML ve XML basligini yakalar', () {
      expect(startsWithMarkup(utf8.encode('<html><body>Giris</body></html>')), isTrue);
      expect(startsWithMarkup(utf8.encode('  \n<?xml version="1.0"?>')), isTrue);
      expect(startsWithMarkup([0xEF, 0xBB, 0xBF, 0x3C, 0x68]), isTrue);
    });

    test('startsWithMarkup JSON ve bos icerige dokunmaz', () {
      expect(startsWithMarkup(utf8.encode('{"user_info":{}}')), isFalse);
      expect(startsWithMarkup(utf8.encode('  [1,2]')), isFalse);
      expect(startsWithMarkup(const []), isFalse);
    });

    test('ensureNotMarkup web sayfasinda hata verir', () {
      expect(() => ensureNotMarkup(utf8.encode('<!DOCTYPE html>')),
          throwsA(isA<NetGuardException>()));
      ensureNotMarkup(utf8.encode('{"a":1}'));
    });

    test('looksLikeM3u', () {
      expect(looksLikeM3u('#EXTM3U\n#EXTINF:-1,A\nhttp://a/1.ts\n'), isTrue);
      expect(looksLikeM3u('\uFEFF#EXTM3U\n'), isTrue);
      expect(looksLikeM3u('http://a/1.ts\nhttp://a/2.ts'), isTrue);
      expect(looksLikeM3u('<html><body>Hata</body></html>'), isFalse);
      expect(looksLikeM3u('merhaba dunya'), isFalse);
      expect(looksLikeM3u(''), isFalse);
    });
  });
}
