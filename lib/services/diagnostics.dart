import '../version.dart';
import 'app_settings.dart';

/// Bir oynatma hatasi kaydi. Mesaj kaydedilmeden once adres ve sifreden arindirilir.
class PlayerErrorEntry {
  const PlayerErrorEntry(this.time, this.channel, this.message);

  final DateTime time;
  final String channel;
  final String message;
}

/// Ayar ekranindaki "baglantiyi sına" sonucu.
class SourceCheck {
  const SourceCheck(this.ok, this.message);

  final bool ok;
  final String message;
}

final RegExp _urlRe = RegExp(r'(?:https?|rtmp|rtsp|udp)://\S+', caseSensitive: false);
final RegExp _paramRe =
    RegExp(r'\b(username|password|user|pass|token)=[^&\s]+', caseSensitive: false);

/// Metindeki her adresi "[adres]" yapar ve acik kullanici/sifre degerlerini
/// gizler. Tani raporunda sunucu ya da hesap bilgisi kalmamasi icin son guvence.
String scrubUrls(String text) {
  final s = text.replaceAll(_urlRe, '[adres]');
  return s.replaceAllMapped(_paramRe, (m) => '${m[1]}=***');
}

String _two(int n) => n.toString().padLeft(2, '0');

String _stamp(DateTime t) =>
    '${t.year}-${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

String _short(String s, int max) => s.length <= max ? s : '${s.substring(0, max)}…';

/// Kullanicinin bana (gelistiriciye) yapistirabilecegi tani raporu.
/// Adres, kullanici adi ve sifre icermez.
String buildDiagnosticReport({
  required String version,
  required int build,
  required String platform,
  required String osVersion,
  required List<String> sourceTypes,
  required AppSettings settings,
  required List<PlayerErrorEntry> errors,
  int maxErrors = 20,
  int skippedUnsafe = 0,
  String? journalSummary,
  String? previousSession,
  String? hwdecRequested,
  String? hwdecActive,
  bool includeDecoder = false,
}) {
  final b = StringBuffer()
    ..writeln('$kAppName tanılama raporu')
    ..writeln('Sürüm: $version (derleme $build)')
    ..writeln('Platform: $platform')
    ..writeln('Sistem: ${_short(scrubUrls(osVersion), 120)}')
    ..writeln('Liste sayısı: ${sourceTypes.length}'
        '${sourceTypes.isEmpty ? '' : ' (${sourceTypes.join(', ')})'}')
    ..writeln('Ayarlar: sonraki bölümü otomatik oynat=${settings.autoPlayNext}, '
        'atlama=${settings.skipSeconds} sn, başlangıç bölümü=${settings.startSection.name}, '
        'açılış listesi=${settings.defaultSourceId == null ? 'yok' : 'var'}, '
        'yeniden bağlanma=${settings.autoReconnect ? '${settings.reconnectTries}x/${settings.reconnectDelaySec} sn' : 'kapalı'}, '
        'tampon=${settings.bufferProfile.name}, canlı biçim=${settings.liveFormat.name}, '
        'EPG kaydırma=${settings.epgShiftHours} sa, '
        'çözücü=${settings.hwdec.name}, deinterlace=${settings.deinterlace}, '
        'takılma bekçisi=${settings.stallSeconds} sn, ağ zaman aşımı=${settings.netTimeoutSec} sn, '
        'ffmpeg yeniden bağlanma=${settings.ffReconnect}, '
        'özel User-Agent=${settings.userAgent == null ? 'yok' : 'var'}, '
        'otomatik güncelleme: EPG=${settings.epgRefreshHours} sa, liste=${settings.listRefreshHours} sa, '
        'geri sarma=${settings.liveRewindMin} dk, HDR=${settings.hdrTone.name}, '
        'tepe parlaklık=${settings.targetPeak}, kalite=${settings.renderQuality.name}, büyütme=${settings.upscale.name}, film keskin=${settings.sharpVod ? 'açık' : 'kapalı'}, '
        'canlı keskin=${settings.sharpLive ? 'açık' : 'kapalı'}, '
        'bit akışı=${settings.passthrough}, ses aygıtı=${settings.audioDevice == null ? 'varsayılan' : 'seçili'}, '
        'özel mpv satırı=${_mpvLineCount(settings.mpvArgs)}, '
        'oynatma modu=${settings.playMode.name}');

  if (includeDecoder) {
    // mpv'nin ham `hwdec` degeri (istenen) ile `hwdec-current` (gercek); ikisi
    // farkliysa secilen cozucu uygulanmamis demektir. Yalnizca cozucu adlari.
    String dec(String? v) {
      final t = (v ?? '').trim();
      return t.isEmpty ? 'okunamadı' : _short(scrubUrls(t), 40);
    }

    final active = (hwdecActive ?? '').trim();
    final shown = active.isEmpty
        ? 'yok (yayın açık değil)'
        : (active == 'no' ? 'yazılım' : dec(active));
    b.writeln('Çözücü (mpv): istenen=${dec(hwdecRequested)}, gerçek=$shown');
  }

  if (skippedUnsafe > 0) {
    b.writeln('Güvenlik: $skippedUnsafe yayın satırı izin verilmeyen adres türü '
        'nedeniyle atlandı');
  }

  if (journalSummary != null && journalSummary.isNotEmpty) {
    b.writeln('Takılma geçmişi (24 sa): ${_short(scrubUrls(journalSummary), 300)}');
  }
  if (previousSession != null && previousSession.isNotEmpty) {
    b.writeln('Önceki oturum: ${_short(scrubUrls(previousSession), 400)}');
  }

  final recent = errors.reversed.take(maxErrors).toList();
  b.writeln('Son oynatma hataları (${recent.length}):');
  if (recent.isEmpty) {
    b.writeln('  yok');
  } else {
    for (final e in recent) {
      b.writeln('  ${_stamp(e.time)}  ${_short(scrubUrls(e.channel), 60)}: '
          '${_short(scrubUrls(e.message), 200)}');
    }
  }
  return b.toString();
}

/// Elle yazilan mpv seceneklerinin satir sayisi (icerik rapora yazilmaz).
int _mpvLineCount(String raw) => raw
    .split(RegExp(r'\r?\n'))
    .where((l) => l.trim().isNotEmpty && !l.trim().startsWith('#'))
    .length;
