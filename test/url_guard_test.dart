import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/url_guard.dart';

void main() {
  group('checkStreamUrl: adres turu', () {
    test('izin verilen turler gecer', () {
      for (final u in [
        'http://example.com/a.ts',
        'https://example.com:8443/x.m3u8',
        'rtmp://example.com/live/x',
        'rtsp://example.com/x',
        'udp://@239.1.1.1:1234',
        'RTMP://example.com/x',
        'http://user:pw@example.com/a.ts',
      ]) {
        expect(checkStreamUrl(u, allowLocal: false).ok, isTrue, reason: u);
      }
    });

    test('yerel dosya ve komut calistiran turler engellenir', () {
      for (final u in [
        'file:///etc/passwd',
        'file:///C:/Users/x/a.mp4',
        'smb://host/share/a.mp4',
        'ftp://example.com/a.ts',
        'edl://%5%http://a.com/b',
        'ytdl://http://a.com',
        'concat:a.ts|b.ts',
        'lavf://http://a.com',
        'fd://3',
        'memory://abc',
        'data:text/plain,hi',
        'javascript:alert(1)',
        'C:\\Windows\\a.mp4',
        '/etc/passwd',
        'a.ts',
        '',
        '   ',
      ]) {
        expect(checkStreamUrl(u, allowLocal: true).ok, isFalse, reason: u);
      }
    });

    test('denetim karakteri, ters bolu ve asiri uzun adres engellenir', () {
      expect(checkStreamUrl('http://a.com/x\ny', allowLocal: true).ok, isFalse);
      expect(checkStreamUrl('http://a.com\\@127.0.0.1/', allowLocal: true).ok, isFalse);
      expect(
        checkStreamUrl('http://a.com/${'x' * 9000}', allowLocal: true).ok,
        isFalse,
      );
    });

    test('sunucu adi olmayan adres engellenir', () {
      expect(checkStreamUrl('http:///x', allowLocal: true).ok, isFalse);
    });
  });

  group('yerel ag denetimi', () {
    const locals = [
      'http://127.0.0.1:8080/x',
      'http://localhost/x',
      'http://[::1]/x',
      'http://192.168.1.1/reboot',
      'http://10.0.0.5/a',
      'http://172.16.0.1/a',
      'http://172.31.255.255/a',
      'http://169.254.169.254/latest',
      'http://router/admin',
      'http://nas.local/a',
      'http://2130706433/',
      'http://127.1/',
      'http://0x7f.0.0.1/',
      'http://0177.0.0.1/',
      'http://[::ffff:127.0.0.1]/',
      'http://[fe80::1]/',
      'http://[fd00::1]/',
      'http://0.0.0.0/',
      'http://100.64.0.1/',
    ];

    test('yerel adresler allowLocal=false iken engellenir', () {
      for (final u in locals) {
        expect(checkStreamUrl(u, allowLocal: false).ok, isFalse, reason: u);
        expect(checkWebUrl(u, allowLocal: false).ok, isFalse, reason: u);
      }
    });

    test('ayni adresler allowLocal=true iken gecer', () {
      for (final u in locals) {
        expect(checkStreamUrl(u, allowLocal: true).ok, isTrue, reason: u);
      }
    });

    test('internetteki adresler allowLocal=false iken gecer', () {
      for (final u in [
        'http://iptv.example.com:8080/live/a/b/1.ts',
        'https://cdn.example.com/logo.png',
        'http://8.8.8.8/a',
        'http://203.0.113.5/a',
        'http://172.32.0.1/a',
        'http://100.128.0.1/a',
        'udp://@239.1.1.1:1234',
      ]) {
        expect(checkStreamUrl(u, allowLocal: false).ok, isTrue, reason: u);
      }
    });

    test('mesaj adresin kendisini ya da sifreyi icermez', () {
      final r = checkStreamUrl('http://kullanici:gizlisifre@192.168.7.7/x', allowLocal: false);
      expect(r.ok, isFalse);
      expect(r.reason.contains('gizlisifre'), isFalse);
      expect(r.reason.contains('192.168.7.7'), isFalse);
    });

    test('urlHostIsLocal semasiz adresi de anlar', () {
      expect(urlHostIsLocal('http://192.168.1.2:8080'), isTrue);
      expect(urlHostIsLocal('192.168.1.2:8080'), isTrue);
      expect(urlHostIsLocal('iptv.example.com:8080'), isFalse);
      expect(urlHostIsLocal('demo.example'), isFalse);
      expect(urlHostIsLocal(''), isTrue);
    });
  });

  group('checkWebUrl', () {
    test('yalnizca http ve https', () {
      expect(checkWebUrl('https://a.com/x.png', allowLocal: false).ok, isTrue);
      expect(checkWebUrl('rtmp://a.com/x', allowLocal: false).ok, isFalse);
      expect(checkWebUrl('file:///x.png', allowLocal: true).ok, isFalse);
      expect(checkWebUrl('data:image/png;base64,AAAA', allowLocal: true).ok, isFalse);
    });
  });

  group('yardimcilar', () {
    test('safeHeaderValue satir sonu ve denetim karakterlerini atar', () {
      expect(safeHeaderValue('Foo\r\nX-Evil: 1'), 'FooX-Evil: 1');
      expect(safeHeaderValue(null), isNull);
      expect(safeHeaderValue('  '), isNull);
      expect(safeHeaderValue('a' * 1000)!.length, 300);
      expect(safeHeaderValue('VLC/3.0.20 LibVLC/3.0.20'), 'VLC/3.0.20 LibVLC/3.0.20');
    });

    test('safeReferrer yalnizca http(s) adresi kabul eder', () {
      expect(safeReferrer('http://a.com/'), 'http://a.com/');
      expect(safeReferrer('file:///x'), isNull);
      expect(safeReferrer('x\ny'), isNull);
      expect(safeReferrer(null), isNull);
    });

    test('safeSegment normal kimligi degistirmez, eğik cizgiyi kodlar', () {
      expect(safeSegment('12345'), '12345');
      expect(safeSegment('abc_1-2'), 'abc_1-2');
      expect(safeSegment('1/../x').contains('/'), isFalse);
      expect(safeSegment('a b'), 'a%20b');
    });

    test('safeExtension', () {
      expect(safeExtension('MP4'), 'mp4');
      expect(safeExtension('m3u8'), 'm3u8');
      expect(safeExtension('mkv?x=1'), 'mp4');
      expect(safeExtension('../x', fallback: 'ts'), 'ts');
      expect(safeExtension(null), 'mp4');
      expect(safeExtension(''), 'mp4');
    });
  });
}
