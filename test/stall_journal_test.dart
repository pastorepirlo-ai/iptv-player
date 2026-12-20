import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/stall_journal.dart';

void main() {
  final now = DateTime(2026, 12, 20, 23, 0);
  JournalEvent ev(JournalKind k, {int minutesAgo = 5, String ch = 'TRT 1', String d = ''}) =>
      JournalEvent(now.subtract(Duration(minutes: minutesAgo)), k, ch, d);

  group('takilma gecmisi: saklama', () {
    test('gidis-donus: zaman, tur, kanal ve ayrinti korunur', () {
      final list = [
        ev(JournalKind.network, d: '14 sn'),
        ev(JournalKind.stutter, ch: 'Film', d: '%23 (140 kare)'),
      ];
      final back = decodeJournal(encodeJournal(list));
      expect(back.length, 2);
      expect(back[0].kind, JournalKind.network);
      expect(back[0].time, list[0].time);
      expect(back[0].channel, 'TRT 1');
      expect(back[0].detail, '14 sn');
      expect(back[1].kind, JournalKind.stutter);
      expect(back[1].detail, '%23 (140 kare)');
    });

    test('bozuk, bos ya da yabanci surumlu metin bos liste verir', () {
      expect(decodeJournal(null), isEmpty);
      expect(decodeJournal(''), isEmpty);
      expect(decodeJournal('{bozuk'), isEmpty);
      expect(decodeJournal('[]'), isEmpty);
      expect(decodeJournal('{"v":2,"e":[]}'), isEmpty);
    });

    test('bozuk satirlar atlanir, saglam satirlar kalir', () {
      final back = decodeJournal(
        '{"v":1,"e":[[1,"network","a","b"],["x","network","a","b"],'
        '[1,"bilinmeyen","a","b"],[1,"decoder"],[2,"freeze",5,null]]}',
      );
      expect(back.map((e) => e.kind).toList(), [JournalKind.network, JournalKind.freeze]);
      expect(back[1].channel, '-');
      expect(back[1].detail, '');
    });

    test('uzun kanal adi ve ayrinti kisaltilir', () {
      final long = 'x' * 200;
      final back = decodeJournal(encodeJournal([ev(JournalKind.network, ch: long, d: long)]));
      expect(back.single.channel.length, lessThanOrEqualTo(kJournalTextMax + 1));
      expect(back.single.detail.length, lessThanOrEqualTo(kJournalTextMax + 1));
    });

    test('kayit adres, kullanici adi ya da sifre alani icermez', () {
      final text = encodeJournal([ev(JournalKind.network, d: '14 sn')]);
      expect(text.toLowerCase(), isNot(contains('http')));
      expect(text.toLowerCase(), isNot(contains('password')));
      expect(text.toLowerCase(), isNot(contains('username')));
    });
  });

  group('trimJournal', () {
    test('7 gunden eski olaylar atilir', () {
      final out = trimJournal([
        ev(JournalKind.network, minutesAgo: 60 * 24 * 8),
        ev(JournalKind.network, minutesAgo: 60 * 24 * 6),
      ], now);
      expect(out.length, 1);
    });

    test('en yeni 200 olay kalir', () {
      final list = [
        for (var i = 0; i < 250; i++) ev(JournalKind.network, minutesAgo: 250 - i, d: '$i'),
      ];
      final out = trimJournal(list, now);
      expect(out.length, kJournalMax);
      expect(out.first.detail, '50');
      expect(out.last.detail, '249');
    });
  });

  group('summarizeJournal', () {
    test('kayit yoksa', () {
      final s = summarizeJournal([], now);
      expect(s.total, 0);
      expect(s.verdict, contains('kaydı yok'));
      expect(s.line, 'kayıt yok');
    });

    test('yalniz ag olaylari: sağlayıcı/ağ yorumu', () {
      final s = summarizeJournal([
        ev(JournalKind.network),
        ev(JournalKind.buffering),
        ev(JournalKind.dropped),
      ], now);
      expect(s.network, 3);
      expect(s.device, 0);
      expect(s.verdict, contains('ağ ya da sağlayıcı'));
      expect(s.verdict, contains('Cihaz kaynaklı kayıt yok'));
    });

    test('yalniz cihaz olaylari: cozucu onerisi', () {
      final s = summarizeJournal([ev(JournalKind.stutter), ev(JournalKind.decoder)], now);
      expect(s.device, 2);
      expect(s.verdict, contains('bu cihazda'));
      expect(s.verdict, contains('Çözücü'));
    });

    test('karisik ve belirsiz', () {
      final mixed = summarizeJournal([ev(JournalKind.network), ev(JournalKind.stutter)], now);
      expect(mixed.verdict, contains('Karışık'));
      final unk = summarizeJournal([ev(JournalKind.freeze), ev(JournalKind.gaveUp)], now);
      expect(unk.unknown, 2);
      expect(unk.verdict, contains('ayırt edilemeyen 2'));
    });

    test('24 saatten eski ve gelecekteki olaylar sayilmaz', () {
      final s = summarizeJournal([
        ev(JournalKind.network, minutesAgo: 60 * 25),
        ev(JournalKind.network, minutesAgo: -10),
        ev(JournalKind.network, minutesAgo: 60),
      ], now);
      expect(s.total, 1);
    });

    test('satir: yalniz olan turleri sayar', () {
      final s = summarizeJournal([
        ev(JournalKind.network),
        ev(JournalKind.network),
        ev(JournalKind.stutter),
      ], now);
      expect(s.line, 'ağ kesintisi 2 · kasma (kare kaybı) 1');
    });
  });
}
