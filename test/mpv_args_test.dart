import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/mpv_args.dart';

void main() {
  group('parseMpvArgs', () {
    test('bos metin: secenek yok, hata yok', () {
      expect(parseMpvArgs(null).props, isEmpty);
      expect(parseMpvArgs('  \n \n').props, isEmpty);
      expect(parseMpvArgs('').ok, isTrue);
    });

    test('Zero Player ornegi satirlari kabul edilir', () {
      final r = parseMpvArgs(
        '--cache=yes\n--cache-secs=60\n--demuxer-readahead-secs=60\n'
        '--demuxer-max-bytes=300MiB\n--demuxer-max-back-bytes=100MiB',
      );
      expect(r.ok, isTrue, reason: r.problems.join('|'));
      expect(r.props, {
        'cache': 'yes',
        'cache-secs': '60',
        'demuxer-readahead-secs': '60',
        'demuxer-max-bytes': '300MiB',
        'demuxer-max-back-bytes': '100MiB',
      });
    });

    test('--ad, --no-ad, tireli ve tiresiz yazimlar', () {
      final r = parseMpvArgs('deband\n--no-interpolation\nvideo-sync = audio\n# yorum');
      expect(r.ok, isTrue);
      expect(r.props, {
        'deband': 'yes',
        'interpolation': 'no',
        'video-sync': 'audio',
      });
    });

    test('ayni secenek iki kez yazilirsa sonuncusu gecerli', () {
      expect(parseMpvArgs('cache-secs=10\ncache-secs=30').props['cache-secs'], '30');
    });

    test('guvenli listede olmayan secenekler reddedilir (betik, dosya, adres, filtre)', () {
      for (final bad in [
        'script=x.lua',
        'scripts=x',
        'include=a.conf',
        'input-ipc-server=pipe',
        'ytdl=yes',
        'log-file=a.txt',
        'external-file=a.srt',
        'http-header-fields=A',
        'cookies=yes',
        'vf=lavfi',
        'af=acompressor',
        'lavfi-complex=x',
        'vo=gpu',
        'ao=null',
        'hwdec=no',
        'stream-lavf-o=headers',
        'sub-auto=all',
        'watch-later-directory=x',
        'config=yes',
      ]) {
        final r = parseMpvArgs(bad);
        expect(r.props, isEmpty, reason: bad);
        expect(r.problems, hasLength(1), reason: bad);
      }
    });

    test('degerde adres, yol, ozel karakter ya da bosluk olamaz', () {
      for (final bad in [
        'cache-secs=http://x',
        'audio-delay=/etc/x',
        'deband=yes;no',
        'sub-color=\$x',
        'video-sync=a b',
        'cache-secs=',
        'sub-font-size="9"',
        'cache-secs=${'9' * 70}',
      ]) {
        final r = parseMpvArgs(bad);
        expect(r.props, isEmpty, reason: bad);
        expect(r.ok, isFalse, reason: bad);
      }
    });

    test('profil yalnizca bilinen adlardan olabilir', () {
      expect(parseMpvArgs('profile=gpu-hq').props['profile'], 'gpu-hq');
      expect(parseMpvArgs('profile=baska').props, isEmpty);
      expect(parseMpvArgs('profile=baska').ok, isFalse);
    });

    test('gecersiz satir gecerli satirlari engellemez', () {
      final r = parseMpvArgs('deband=yes\nscript=x\naudio-delay=0.1');
      expect(r.props, {'deband': 'yes', 'audio-delay': '0.1'});
      expect(r.problems, hasLength(1));
      expect(r.problems.single, contains('Satır 2'));
    });

    test('secenek adi bicimi gecersizse reddedilir', () {
      expect(parseMpvArgs('Cache Secs=1').props, isEmpty);
      expect(parseMpvArgs('=yes').ok, isFalse);
      expect(parseMpvArgs('a/b=1').ok, isFalse);
    });

    test('satir ve karakter sinirlari', () {
      final many = List.generate(kMpvArgMaxLines + 5, (i) => 'cache-secs=${i + 1}').join('\n');
      final r = parseMpvArgs(many);
      expect(r.problems, isNotEmpty);
      expect(r.props, hasLength(1)); // ayni secenek tekrar tekrar; sonuncusu
      final long = 'deband=yes\n' * 300;
      final r2 = parseMpvArgs(long);
      expect(r2.props, isEmpty);
      expect(r2.problems, isNotEmpty);
    });

    test('guvenli listede betik, dosya, adres ve filtre seceneklerinden hic biri yok', () {
      const banned = [
        'script', 'scripts', 'script-opts', 'include', 'config', 'input-ipc-server',
        'input-conf', 'ytdl', 'ytdl-format', 'log-file', 'external-file',
        'external-files', 'sub-file', 'sub-files', 'audio-file', 'audio-files',
        'sub-auto', 'audio-file-auto', 'http-header-fields', 'user-agent', 'referrer',
        'cookies', 'cookies-file', 'tls-verify', 'tls-ca-file', 'vf', 'af',
        'lavfi-complex', 'vo', 'ao', 'gpu-context', 'hwdec', 'stream-lavf-o',
        'demuxer-lavf-o', 'watch-later-directory', 'save-position-on-quit',
        'network-timeout', 'alang', 'slang', 'volume-max', 'idle', 'wid',
      ];
      for (final k in banned) {
        expect(kMpvArgAllow.contains(k), isFalse, reason: k);
      }
    });

    test('hazir dugmelerin tum satirlari gecerlidir', () {
      for (final p in kMpvPresets) {
        final r = parseMpvArgs(p.lines.join('\n'));
        expect(r.ok, isTrue, reason: '${p.label}: ${r.problems.join('|')}');
        expect(r.props, isNotEmpty, reason: p.label);
      }
    });
  });

  group('mergePreset', () {
    test('bos metne ekler', () {
      expect(mergePreset('', ['deband=yes']), 'deband=yes');
    });

    test('ayni secenek varsa yerini degistirir (cift satir olmaz)', () {
      final out = mergePreset('cache-secs=10\ndeband=no', ['deband=yes']);
      expect(out, 'cache-secs=10\ndeband=yes');
    });

    test('--no- ve tireli yazimla yazilmis satirin yerini de bulur', () {
      final out = mergePreset('--no-interpolation', ['interpolation=yes']);
      expect(out, 'interpolation=yes');
      expect(mergePreset('--deband', ['deband=no']), 'deband=no');
    });

    test('yorum satirina dokunmaz, yeni satir ekler', () {
      final out = mergePreset('# deband=no', ['deband=yes']);
      expect(out, '# deband=no\ndeband=yes');
    });

    test('birden cok satirli dugme sirayla eklenir', () {
      final out = mergePreset('audio-delay=0.2', [
        'video-sync=display-resample',
        'interpolation=yes',
      ]);
      expect(out.split('\n'), [
        'audio-delay=0.2',
        'video-sync=display-resample',
        'interpolation=yes',
      ]);
    });
  });
}
