import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models.dart';
import 'package:iptv_player/services/app_settings.dart';

void main() {
  group('AppSettings', () {
    test('varsayilanlar', () {
      const s = AppSettings();
      expect(s.autoPlayNext, isTrue);
      expect(s.skipSeconds, 10);
      expect(s.startSection, ContentType.live);
      expect(s.defaultSourceId, isNull);
    });

    test('kaydet ve oku (gidis-donus)', () {
      const s = AppSettings(
        autoPlayNext: false,
        skipSeconds: 30,
        startSection: ContentType.series,
        defaultSourceId: 'abc',
      );
      final r = AppSettings.parse(s.encode());
      expect(r.autoPlayNext, isFalse);
      expect(r.skipSeconds, 30);
      expect(r.startSection, ContentType.series);
      expect(r.defaultSourceId, 'abc');
    });

    test('bos, bozuk ya da yanlis turde metin varsayilana doner', () {
      for (final raw in [null, '', 'bozuk{', '[]', '"x"', '123']) {
        final s = AppSettings.parse(raw);
        expect(s.autoPlayNext, isTrue, reason: '$raw');
        expect(s.skipSeconds, 10, reason: '$raw');
        expect(s.startSection, ContentType.live, reason: '$raw');
        expect(s.defaultSourceId, isNull, reason: '$raw');
      }
    });

    test('gecersiz alanlar yalniz kendi varsayilanina doner', () {
      final s = AppSettings.parse(
        '{"autoPlayNext":"evet","skipSeconds":7,"startSection":"radyo",'
        '"defaultSourceId":""}',
      );
      expect(s.autoPlayNext, isTrue);
      expect(s.skipSeconds, 10);
      expect(s.startSection, ContentType.live);
      expect(s.defaultSourceId, isNull);

      final t = AppSettings.parse('{"skipSeconds":60,"startSection":"movie"}');
      expect(t.skipSeconds, 60);
      expect(t.startSection, ContentType.movie);
    });

    test('atlama sureleri listesi', () {
      expect(kSkipChoices, [5, 10, 15, 30, 60]);
    });

    test('copyWith: alan degisir, acilis listesi temizlenir', () {
      const s = AppSettings(defaultSourceId: 'x');
      expect(s.copyWith(skipSeconds: 5).defaultSourceId, 'x');
      expect(s.copyWith(skipSeconds: 5).skipSeconds, 5);
      expect(s.copyWith(clearDefaultSource: true).defaultSourceId, isNull);
      expect(s.copyWith(defaultSourceId: 'y').defaultSourceId, 'y');
    });

    test('kaydedilen metinde gizli bilgi alani yok', () {
      final raw = const AppSettings(defaultSourceId: 'id1').encode();
      expect(raw.contains('http'), isFalse);
      expect(raw.contains('password'), isFalse);
    });
  });

  group('AppSettings: v0.3.0 oynatici ayarlari', () {
    test('varsayilanlar eski davranisa esit', () {
      const s = AppSettings();
      expect(s.autoReconnect, isTrue);
      expect(s.reconnectTries, 3);
      expect(s.reconnectDelaySec, 2);
      expect(s.bufferProfile, BufferProfile.standard);
      expect(s.userAgent, isNull);
      expect(s.liveFormat, LiveFormat.auto);
      expect(s.epgShiftHours, 0);
      expect(s.hwdec, HwDec.auto);
      expect(s.deinterlace, isFalse);
      expect(s.sharpLive, isTrue);
      expect(s.sharpVod, isTrue);
      expect(s.upscale, UpscaleFilter.high);
      expect(s.audioLang, isNull);
      expect(s.subLang, isNull);
      expect(s.stallSeconds, 12);
      expect(s.netTimeoutSec, 20);
      expect(s.ffReconnect, isTrue);
    });

    test('eski surumden kalan ayar metni yeni alanlari varsayilana birakir', () {
      final s = AppSettings.parse(
        '{"autoPlayNext":false,"skipSeconds":30,"startSection":"movie",'
        '"defaultSourceId":"x"}',
      );
      expect(s.autoPlayNext, isFalse);
      expect(s.skipSeconds, 30);
      expect(s.defaultSourceId, 'x');
      expect(s.autoReconnect, isTrue);
      expect(s.reconnectTries, 3);
      expect(s.bufferProfile, BufferProfile.standard);
      expect(s.liveFormat, LiveFormat.auto);
    });

    test('tum yeni alanlar gidis-donus', () {
      const s = AppSettings(
        autoReconnect: false,
        reconnectTries: 8,
        reconnectDelaySec: 5,
        bufferProfile: BufferProfile.lowLatency,
        userAgent: 'MyPlayer/2.0',
        liveFormat: LiveFormat.ts,
        epgShiftHours: 3,
        hwdec: HwDec.copy,
        deinterlace: true,
        sharpLive: false,
        sharpVod: false,
        upscale: UpscaleFilter.light,
        audioLang: 'rus',
        subLang: 'tur',
        stallSeconds: 20,
        netTimeoutSec: 10,
        ffReconnect: false,
      );
      final r = AppSettings.parse(s.encode());
      expect(r.autoReconnect, isFalse);
      expect(r.reconnectTries, 8);
      expect(r.reconnectDelaySec, 5);
      expect(r.bufferProfile, BufferProfile.lowLatency);
      expect(r.userAgent, 'MyPlayer/2.0');
      expect(r.liveFormat, LiveFormat.ts);
      expect(r.epgShiftHours, 3);
      expect(r.hwdec, HwDec.copy);
      expect(r.stallSeconds, 20);
      expect(r.netTimeoutSec, 10);
      expect(r.ffReconnect, isFalse);
      expect(r.deinterlace, isTrue);
      expect(r.sharpLive, isFalse);
      expect(r.sharpVod, isFalse);
      expect(r.upscale, UpscaleFilter.light);
      expect(r.audioLang, 'rus');
      expect(r.subLang, 'tur');
    });

    test('gecersiz yeni alanlar yalniz kendi varsayilanina doner', () {
      final s = AppSettings.parse(
        '{"skipSeconds":60,"autoReconnect":"evet","reconnectTries":99,'
        '"reconnectDelaySec":0,"bufferProfile":"dev","userAgent":"a\\nb",'
        '"liveFormat":"mp4","epgShiftHours":-40,"softwareDecode":1,"stallSeconds":7,"netTimeoutSec":3,"ffReconnect":"x",'
        '"deinterlace":"x","renderFit":false,"sharpLive":"x","sharpVod":"x","upscale":"dev","audioLang":"klingon","subLang":7}',
      );
      expect(s.skipSeconds, 60);
      expect(s.autoReconnect, isTrue);
      expect(s.reconnectTries, 3);
      expect(s.reconnectDelaySec, 2);
      expect(s.bufferProfile, BufferProfile.standard);
      expect(s.userAgent, isNull);
      expect(s.liveFormat, LiveFormat.auto);
      expect(s.epgShiftHours, 0);
      expect(s.hwdec, HwDec.auto);
      expect(s.stallSeconds, 12);
      expect(s.netTimeoutSec, 20);
      expect(s.ffReconnect, isTrue);
      expect(s.deinterlace, isFalse);
      expect(s.sharpLive, isTrue);
      expect(s.sharpVod, isTrue);
      expect(s.upscale, UpscaleFilter.high);
      expect(s.audioLang, isNull);
      expect(s.subLang, isNull);
    });

    test('sinir degerler kabul edilir', () {
      final s = AppSettings.parse(
        '{"reconnectTries":1,"reconnectDelaySec":10,"epgShiftHours":-12}',
      );
      expect(s.reconnectTries, kMinReconnectTries);
      expect(s.reconnectDelaySec, kMaxReconnectDelay);
      expect(s.epgShiftHours, kMinEpgShift);
      final t = AppSettings.parse('{"reconnectTries":10,"epgShiftHours":12}');
      expect(t.reconnectTries, kMaxReconnectTries);
      expect(t.epgShiftHours, kMaxEpgShift);
    });

    test('v0.3.0 yazilim cozucu ayari yeni cozucu secimine tasinir', () {
      expect(AppSettings.parse('{"softwareDecode":true}').hwdec, HwDec.software);
      expect(AppSettings.parse('{"softwareDecode":false}').hwdec, HwDec.auto);
      expect(
        AppSettings.parse('{"softwareDecode":true,"hwdec":"copy"}').hwdec,
        HwDec.copy,
      );
      expect(AppSettings.parse('{"hwdec":"yok"}').hwdec, HwDec.auto);
    });

    test('takilma bekcisi ve ag zaman asimi yalniz listedeki degerleri kabul eder', () {
      for (final n in kStallChoices) {
        expect(AppSettings.parse('{"stallSeconds":$n}').stallSeconds, n);
      }
      for (final n in kNetTimeoutChoices) {
        expect(AppSettings.parse('{"netTimeoutSec":$n}').netTimeoutSec, n);
      }
      expect(AppSettings.parse('{"stallSeconds":0}').stallSeconds, 0);
    });

    test('copyWith: temizleme bayraklari', () {
      const s = AppSettings(userAgent: 'x', audioLang: 'tur', subLang: 'eng');
      expect(s.copyWith(deinterlace: true).userAgent, 'x');
      expect(s.copyWith(clearUserAgent: true).userAgent, isNull);
      expect(s.copyWith(clearAudioLang: true).audioLang, isNull);
      expect(s.copyWith(clearAudioLang: true).subLang, 'eng');
      expect(s.copyWith(clearSubLang: true).subLang, isNull);
      expect(s.copyWith(audioLang: 'rus').audioLang, 'rus');
    });

    test('kaydedilen metinde adres ya da sifre alani yok', () {
      final raw = const AppSettings(userAgent: 'MyPlayer/1.0').encode();
      expect(raw.contains('http'), isFalse);
      expect(raw.contains('password'), isFalse);
    });
  });
}
