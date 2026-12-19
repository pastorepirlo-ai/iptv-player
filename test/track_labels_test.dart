import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/services/track_labels.dart';

void main() {
  group('languageName', () {
    test('bilinen kodlar Turkce ada cevrilir', () {
      expect(languageName('tur'), 'Türkçe');
      expect(languageName('ENG'), 'İngilizce');
      expect(languageName(' rus '), 'Rusça');
      expect(languageName('uzb'), 'Özbekçe');
    });

    test('bilinmeyen kod aynen gosterilir', () {
      expect(languageName('xyz'), 'xyz');
    });

    test('bos veya belirsiz dil null doner', () {
      expect(languageName(null), isNull);
      expect(languageName(''), isNull);
      expect(languageName('und'), isNull);
      expect(languageName('  '), isNull);
    });
  });

  group('trackLabel', () {
    test('ozel kimlikler', () {
      expect(trackLabel(id: 'auto', kind: 'Ses', number: 0), 'Otomatik');
      expect(trackLabel(id: 'no', kind: 'Altyazı', number: 0), 'Kapalı');
    });

    test('dil ve baslik birlikte', () {
      expect(
        trackLabel(
            id: '2', language: 'tur', title: 'Stereo', kind: 'Ses', number: 1),
        'Türkçe · Stereo',
      );
    });

    test('yalniz dil veya yalniz baslik', () {
      expect(
          trackLabel(id: '1', language: 'eng', kind: 'Ses', number: 1),
          'İngilizce');
      expect(
          trackLabel(id: '1', title: 'Yorumlu', kind: 'Ses', number: 1),
          'Yorumlu');
    });

    test('baslik dilin tekrari ise bir kez yazilir', () {
      expect(
        trackLabel(
            id: '1', language: 'tur', title: 'Türkçe', kind: 'Ses', number: 1),
        'Türkçe',
      );
    });

    test('hicbir bilgi yoksa tur ve sira numarasi', () {
      expect(trackLabel(id: '3', kind: 'Ses', number: 2), 'Ses 2');
      expect(
          trackLabel(id: '4', language: 'und', kind: 'Altyazı', number: 1),
          'Altyazı 1');
    });
  });
}
