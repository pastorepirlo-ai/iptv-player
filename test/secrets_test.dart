import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/secrets.dart';

// Butun degerler uydurmadir: gercek sunucu, kullanici ya da sifre degildir.
const _host = 'tv-demo.example';
const _server = 'http://$_host:8080';
const _user = 'demo_user';
const _pass = 'p@ss w/rd&1';

PlaylistSource _xtream({String user = _user, String pass = _pass}) =>
    PlaylistSource(
      id: '1',
      name: 'Demo',
      type: SourceType.xtream,
      url: _server,
      username: user,
      password: pass,
      epgUrl: '$_server/xmltv.php?username=$user&password=$pass',
    );

void main() {
  group('kaynagi ayirma ve birlestirme', () {
    test('gizli alanlar indekse girmez, birlestirince ayni kaynak cikar', () {
      final s = _xtream();
      final index = indexOf(s);
      expect(index.keys.toSet(), {'id', 'name', 'type'});
      expect(index.toString().contains(_pass), isFalse);
      expect(index.toString().contains(_host), isFalse);

      final back = joinSource(index, secretsOf(s));
      expect(back.url, s.url);
      expect(back.username, s.username);
      expect(back.password, s.password);
      expect(back.epgUrl, s.epgUrl);
      expect(back.type, SourceType.xtream);
    });

    test('bos alanlar saklanmaz', () {
      const s = PlaylistSource(
        id: '2',
        name: 'Liste',
        type: SourceType.m3uUrl,
        url: 'http://list.example/a.m3u',
      );
      expect(secretsOf(s).keys.toList(), ['url']);
    });

    test('anahtar adi kaynak ve alan icerir', () {
      expect(secretKey('42', 'pass'), 'iptv.42.pass');
    });
  });

  group('UrlMasker: Xtream', () {
    final m = UrlMasker.forSource(_xtream());
    final live =
        '$_server/live/$_user/${Uri.encodeComponent(_pass)}/123.ts';

    test('oynatma adresi maskelenir ve geri doner', () {
      final masked = m.mask(live);
      expect(masked.contains(_host), isFalse);
      expect(masked.contains(_user), isFalse);
      expect(masked.contains(Uri.encodeComponent(_pass)), isFalse);
      expect(masked.contains('{{IPTV:'), isTrue);
      expect(m.unmask(masked), live);
    });

    test('sorgu bicimindeki sifre de maskelenir', () {
      final q = '$_server/player_api.php?username=$_user'
          '&password=${Uri.encodeQueryComponent(_pass)}';
      final masked = m.mask(q);
      expect(masked.contains(_user), isFalse);
      expect(masked.contains(Uri.encodeQueryComponent(_pass)), isFalse);
      expect(m.unmask(masked), q);
    });

    test('kanal adi gibi alakasiz metinler degismez', () {
      const name = 'Haber Kanali HD';
      expect(m.mask(name), name);
    });

    test('JSON agaci maskelenir, anahtarlar degismez', () {
      final json = {
        'n': 'Kanal',
        'u': live,
        'l': ['$_server/logo.png', 'x'],
        'nested': {'p': live},
      };
      final masked = m.maskJson(json) as Map<String, dynamic>;
      expect(masked.keys.toSet(), json.keys.toSet());
      expect(masked.toString().contains(_user), isFalse);
      expect(masked.toString().contains(_host), isFalse);
      final back = m.unmaskJson(masked) as Map<String, dynamic>;
      expect(back['u'], live);
      expect((back['nested'] as Map)['p'], live);
      expect((back['l'] as List).first, '$_server/logo.png');
    });

    test('bilinmeyen yer tutucu oldugu gibi kalir', () {
      const t = 'x {{IPTV:ZZ9}} y';
      expect(m.unmask(t), t);
    });

    test('redact: adres ve sifre *** olur', () {
      final out = m.redact('hata: $live');
      expect(out.contains(_host), isFalse);
      expect(out.contains(_user), isFalse);
      expect(out.contains('{{IPTV:'), isFalse);
      expect(out.contains('***'), isTrue);
    });
  });

  group('UrlMasker: kisa kullanici adi ve sifre', () {
    final m = UrlMasker.forSource(_xtream(user: 'ab', pass: 'xy'));
    const url = '$_server/live/ab/xy/5.ts';

    test('bilinen kalipta maskelenir ve geri doner', () {
      final masked = m.mask(url);
      expect(masked.contains('/ab/xy/'), isFalse);
      expect(m.unmask(masked), url);
    });

    test('kisa degerler duz metinde aranmaz', () {
      const name = 'ab cable xy';
      expect(m.mask(name), name);
    });

    test('sorgu kalibi maskelenir', () {
      const q = '$_server/get?username=ab&password=xy';
      final masked = m.mask(q);
      expect(masked.contains('username=ab'), isFalse);
      expect(masked.contains('password=xy'), isFalse);
      expect(m.unmask(masked), q);
    });
  });

  group('UrlMasker: M3U baglantisi', () {
    const link = 'http://list.example/get.php?username=alice01'
        '&password=secret99&type=m3u';
    final s = const PlaylistSource(
      id: '3',
      name: 'Liste',
      type: SourceType.m3uUrl,
      url: link,
    );
    final m = UrlMasker.forSource(s);

    test('sorgudaki kullanici adi ve sifre kimlik bilgisi sayilir', () {
      const stream =
          'http://list.example/stream/1.ts?username=alice01&password=secret99';
      final masked = m.mask(stream);
      expect(masked.contains('alice01'), isFalse);
      expect(masked.contains('secret99'), isFalse);
      expect(masked.contains('list.example'), isFalse);
      expect(m.unmask(masked), stream);
    });
  });

  group('UrlMasker: yerel dosya', () {
    test('dosya yolu icin maskeleyici bos', () {
      const s = PlaylistSource(
        id: '4',
        name: 'Dosya',
        type: SourceType.m3uFile,
        url: '/data/app/m3u_4.m3u',
      );
      expect(UrlMasker.forSource(s).isEmpty, isTrue);
    });
  });

  group('redactSecrets', () {
    test('kaynak bilinmese de genel kaliplari temizler', () {
      const text = 'ClientException: Connection closed, uri='
          'http://h.example:80/player_api.php?username=abc123&password=zzz999';
      final out = redactSecrets(text);
      expect(out.contains('abc123'), isFalse);
      expect(out.contains('zzz999'), isFalse);
    });

    test('adres icindeki kullanici:sifre@ temizlenir', () {
      final out = redactSecrets('http://${_user}:topsecret@h.example/x');
      expect(out.contains('topsecret'), isFalse);
      expect(out.contains(_user), isFalse);
    });

    test('Xtream oynatma yolu temizlenir', () {
      final out = redactSecrets('http://h.example/live/userx/passx/9.ts');
      expect(out.contains('userx'), isFalse);
      expect(out.contains('passx'), isFalse);
    });

    test('maskeleyiciyle sunucu adresi de gizlenir', () {
      final m = UrlMasker.forSource(_xtream());
      final out = redactSecrets('Baglanti hatasi $_server/x', maskers: [m]);
      expect(out.contains(_host), isFalse);
    });

    test('sifresiz metin degismez', () {
      const t = 'Zaman asimi: sunucu yanit vermedi';
      expect(redactSecrets(t), t);
    });
  });
}
