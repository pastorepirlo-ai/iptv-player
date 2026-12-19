import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/app_settings.dart';
import 'package:iptv_player/services/backup.dart';
import 'package:iptv_player/services/secrets.dart';

// Butun degerler uydurmadir.
const _pictureKeys = ['brightness', 'contrast', 'saturation', 'gamma', 'hue'];

String _fav(String name, String url) =>
    jsonEncode({'name': name, 'url': url, 'group': 'G', 'type': 'live'});

SourceBackup _src({String name = 'Demo'}) => SourceBackup(name, {
      'fav': [_fav('Kanal', 'http://{{IPTV:H}}/live/{{IPTV:U1}}/{{IPTV:P1}}/7.ts')],
      'prog': [
        jsonEncode({
          'c': {'name': 'Film', 'url': 'http://{{IPTV:H}}/movie/{{IPTV:U1}}/{{IPTV:P1}}/5.mp4'},
          'p': 1000,
          'd': 9000,
          't': 1,
        }),
      ],
      'hid': ['live|TR|Spor'],
      'wat': ['http://{{IPTV:H}}/series/{{IPTV:U1}}/{{IPTV:P1}}/9.mkv'],
    });

String? _build({
  AppSettings settings = const AppSettings(),
  List<SourceBackup>? sources,
  Iterable<UrlMasker> maskers = const [],
}) =>
    buildBackup(
      settings: settings,
      picture: const {'brightness': 10, 'contrast': -5},
      scale: 'fill',
      volume: 80,
      sources: sources ?? [_src()],
      now: DateTime.utc(2026, 12, 20, 12),
      maskers: maskers,
    );

void main() {
  group('yedek olusturma ve okuma', () {
    test('gidis-donus: ayarlar, goruntu, ses ve listeler korunur', () {
      const s = AppSettings(
        autoPlayNext: false,
        skipSeconds: 30,
        bufferProfile: BufferProfile.large,
        epgShiftHours: -2,
        audioLang: 'tur',
        subLang: 'eng',
        userAgent: 'MyPlayer/1.0',
        liveFormat: LiveFormat.hls,
      );
      final text = _build(settings: s)!;
      final d = parseBackup(text, pictureKeys: _pictureKeys)!;
      expect(d.settings.autoPlayNext, isFalse);
      expect(d.settings.skipSeconds, 30);
      expect(d.settings.bufferProfile, BufferProfile.large);
      expect(d.settings.epgShiftHours, -2);
      expect(d.settings.audioLang, 'tur');
      expect(d.settings.subLang, 'eng');
      expect(d.settings.userAgent, 'MyPlayer/1.0');
      expect(d.settings.liveFormat, LiveFormat.hls);
      expect(d.picture, {'brightness': 10, 'contrast': -5});
      expect(d.scale, 'fill');
      expect(d.volume, 80);
      expect(d.sources.single.name, 'Demo');
      for (final k in kPerSourceKeys) {
        expect(d.sources.single.lists[k], isNotEmpty, reason: k);
      }
    });

    test('acilis listesi kimligi yedege yazilmaz', () {
      final text = _build(settings: const AppSettings(defaultSourceId: 'abc123'))!;
      expect(text.contains('abc123'), isFalse);
      expect(parseBackup(text)!.settings.defaultSourceId, isNull);
    });

    test('yedekte adres, kullanici adi ve sifre alani yok', () {
      final text = _build()!;
      expect(text.contains('password'), isFalse);
      expect(text.contains('username'), isFalse);
      expect(text.contains('tmdb'), isFalse);
      expect(text.contains('epgUrl'), isFalse);
      expect(text.contains('xmltv'), isFalse);
    });

    test('metinde gizli deger kalmissa yedek verilmez', () {
      final m = UrlMasker.fromParts(
        url: 'http://tv-demo.example:8080',
        username: 'demo_user',
        password: 'demo_pass_1',
      );
      // Maskeli veri temiz.
      expect(_build(maskers: [m]), isNotNull);
      // Maskelenmemis sizinti yakalanir.
      final leaky = SourceBackup('Demo', {
        'fav': [_fav('Kanal', 'http://tv-demo.example:8080/live/demo_user/demo_pass_1/7.ts')],
      });
      expect(_build(sources: [leaky], maskers: [m]), isNull);
    });

    test('bos kaynak listesi kabul edilir', () {
      final d = parseBackup(_build(sources: const [])!)!;
      expect(d.sources, isEmpty);
    });
  });

  group('yedek dogrulama', () {
    test('bos, bozuk, baska uygulama ya da yanlis surum reddedilir', () {
      for (final raw in [
        null,
        '',
        '   ',
        'bozuk{',
        '[]',
        '"x"',
        '{}',
        '{"app":"baska","format":1}',
        '{"app":"dilmurod-iptv","format":2}',
      ]) {
        expect(parseBackup(raw), isNull, reason: '$raw');
      }
    });

    test('cok buyuk metin reddedilir', () {
      expect(parseBackup('x' * (kMaxBackupChars + 1)), isNull);
    });

    test('gecersiz alanlar atilir, gecerliler korunur', () {
      final raw = jsonEncode({
        'app': 'dilmurod-iptv',
        'format': 1,
        'settings': {'skipSeconds': 7, 'epgShiftHours': 99, 'bufferProfile': 'yok'},
        'picture': {'brightness': 500, 'contrast': 20, 'bilinmeyen': 1},
        'scale': 5,
        'volume': 400,
        'sources': [
          {'name': '', 'fav': []},
          {'name': 'A', 'fav': ['bozuk', 5, '[]', '{"name":"x"}']},
          'metin',
          {'name': 'B', 'hid': ['live|TR|Spor', '']},
        ],
      });
      final d = parseBackup(raw, pictureKeys: _pictureKeys)!;
      expect(d.settings.skipSeconds, 10);
      expect(d.settings.epgShiftHours, 0);
      expect(d.settings.bufferProfile, BufferProfile.standard);
      expect(d.picture, {'contrast': 20});
      expect(d.scale, isNull);
      expect(d.volume, isNull);
      expect(d.sources.map((s) => s.name), ['A', 'B']);
      expect(d.sources[0].lists['fav'], ['{"name":"x"}']);
      expect(d.sources[1].lists['hid'], ['live|TR|Spor']);
    });

    test('liste boyutu sinirlanir', () {
      final raw = jsonEncode({
        'app': 'dilmurod-iptv',
        'format': 1,
        'sources': [
          {
            'name': 'A',
            'wat': [for (var i = 0; i < 4000; i++) 'w$i'],
          },
        ],
      });
      expect(parseBackup(raw)!.sources.single.lists['wat']!.length, 3000);
    });
  });

  group('yer tutucu guvenligi', () {
    test('kullanici adi/sifre yer tutucusu yalnizca sunucu yer tutucusuyla baslayan adreste', () {
      expect(tokensSafe('http://{{IPTV:H}}/live/{{IPTV:U1}}/{{IPTV:P1}}/7.ts'), isTrue);
      expect(tokensSafe('https://{{IPTV:N}}/x/{{IPTV:Q0}}'), isTrue);
      expect(tokensSafe('http://evil.example/{{IPTV:P1}}/a.png'), isFalse);
      expect(tokensSafe('{{IPTV:U1}}'), isFalse);
      expect(tokensSafe('http://evil.example/{{IPTV:H}}/a.png'), isTrue); // yalniz sunucu adi
      expect(tokensSafe('sade metin'), isTrue);
    });

    test('hazirlanmis yedekteki guvensiz giris atilir', () {
      final evil = jsonEncode({
        'name': 'K',
        'url': 'http://{{IPTV:H}}/live/{{IPTV:U1}}/{{IPTV:P1}}/7.ts',
        'logo': 'http://evil.example/{{IPTV:P1}}.png',
      });
      final good = _fav('Iyi', 'http://{{IPTV:H}}/live/{{IPTV:U1}}/{{IPTV:P1}}/8.ts');
      final raw = jsonEncode({
        'app': 'dilmurod-iptv',
        'format': 1,
        'sources': [
          {
            'name': 'A',
            'fav': [evil, good],
            'wat': ['http://evil.example/{{IPTV:P1}}', 'http://{{IPTV:H}}/{{IPTV:U1}}/1'],
            'hid': ['live|{{IPTV:P1}}|x'],
          },
        ],
      });
      final l = parseBackup(raw)!.sources.single.lists;
      expect(l['fav'], [good]);
      expect(l['wat'], ['http://{{IPTV:H}}/{{IPTV:U1}}/1']);
      expect(l.containsKey('hid'), isFalse);
    });
  });

  group('liste eslestirme', () {
    final local = [('1', 'Demo'), ('2', 'Baska'), ('3', 'baska')];

    test('ada gore, buyuk kucuk harf ve bosluk gozetmeden', () {
      expect(matchSourceId('demo', local), '1');
      expect(matchSourceId('  DEMO ', local), '1');
    });

    test('hic yok ya da birden cok eslesme: null', () {
      expect(matchSourceId('Yok', local), isNull);
      expect(matchSourceId('Baska', local), isNull);
    });
  });
}
