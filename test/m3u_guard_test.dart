import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/m3u_parser.dart';

void main() {
  test('izin verilmeyen adres turleri atilir ve sayilir', () {
    const text = '''#EXTM3U
#EXTINF:-1,A
file:///C:/Windows/system32/a.mp4
#EXTINF:-1,B
http://example.com/b.ts
#EXTINF:-1,C
smb://nas/c.ts
#EXTINF:-1,E
edl://%5%http://example.com/e.ts
#EXTINF:-1,F
relative/path.ts
''';
    final r = parseM3u(text);
    expect([for (final c in r.channels) c.name], ['B']);
    expect(r.skipped, 4);
  });

  test('atlanan satirin bilgileri sonraki yayina sizmaz', () {
    const text = '''#EXTM3U
#EXTINF:-1 tvg-logo="http://x/a.png" group-title="Gizli",Atlanan
#EXTVLCOPT:http-user-agent=Sizinti/1.0
file:///etc/passwd
#EXTINF:-1,Kalan
http://example.com/k.ts
''';
    final r = parseM3u(text);
    expect(r.channels, hasLength(1));
    expect(r.channels.single.name, 'Kalan');
    expect(r.channels.single.userAgent, isNull);
    expect(r.channels.single.logo, isNull);
  });

  test('User-Agent ve Referer degerleri temizlenir', () {
    const text = '#EXTM3U\n'
        '#EXTINF:-1,D\n'
        '#EXTVLCOPT:http-user-agent=Evil\u0001Agent/1.0\n'
        '#EXTVLCOPT:http-referrer=file:///x\n'
        'http://example.com/d.ts\n'
        '#EXTINF:-1,G\n'
        '#EXTVLCOPT:http-referrer=http://site.example/p\n'
        'http://example.com/g.ts\n';
    final r = parseM3u(text);
    expect(r.channels[0].userAgent, 'EvilAgent/1.0');
    expect(r.channels[0].referrer, isNull);
    expect(r.channels[1].referrer, 'http://site.example/p');
  });

  test('temiz listede hicbir sey atlanmaz', () {
    const text = '#EXTM3U\n#EXTINF:-1,A\nhttp://example.com/a.ts\n#EXTINF:-1,B\nhttps://example.com/b.m3u8\n';
    final r = parseM3u(text);
    expect(r.channels, hasLength(2));
    expect(r.skipped, 0);
  });
}
