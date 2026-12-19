import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/xtream_account.dart';

void main() {
  group('parseXtreamAccount', () {
    test('tipik yanit', () {
      final a = parseXtreamAccount({
        'user_info': {
          'auth': 1,
          'status': 'Active',
          'exp_date': '1804852800',
          'max_connections': '1',
          'active_cons': '0',
        },
      });
      expect(a, isNotNull);
      expect(a!.status, 'Active');
      expect(a.maxConnections, 1);
      expect(a.activeConnections, 0);
      expect(a.expires, DateTime.utc(2027, 3, 12, 12));
      expect(a.summary(), 'Durum: Active · Bitiş: 12.03.2027 · Bağlantı: 0/1');
    });

    test('sayilar tam sayi olarak da gelebilir', () {
      final a = parseXtreamAccount({
        'user_info': {'exp_date': 1804852800, 'max_connections': 2, 'active_cons': 1},
      });
      expect(a!.maxConnections, 2);
      expect(a.activeConnections, 1);
      expect(a.summary(), contains('Bağlantı: 1/2'));
    });

    test('bitis tarihi yok ya da sifir ise sinirsiz kabul edilir', () {
      for (final exp in [null, '', '0', 'null', -5]) {
        final a = parseXtreamAccount({
          'user_info': {'exp_date': exp, 'status': 'Active'},
        });
        expect(a!.expires, isNull, reason: '$exp');
        expect(a.summary(), contains('süresiz'), reason: '$exp');
      }
    });

    test('beklenen bicim yoksa null', () {
      expect(parseXtreamAccount(null), isNull);
      expect(parseXtreamAccount('x'), isNull);
      expect(parseXtreamAccount([]), isNull);
      expect(parseXtreamAccount({'x': 1}), isNull);
      expect(parseXtreamAccount({'user_info': 'x'}), isNull);
    });

    test('ozet kullanici adi ya da sifre icermez', () {
      final a = parseXtreamAccount({
        'user_info': {
          'username': 'ali',
          'password': 'gizli',
          'status': 'Active',
          'exp_date': '1804852800',
        },
      });
      final s = a!.summary();
      expect(s.contains('ali'), isFalse);
      expect(s.contains('gizli'), isFalse);
    });
  });
}
