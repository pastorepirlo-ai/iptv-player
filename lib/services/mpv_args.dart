/// Elle yazilan mpv secenekleri (Ayarlar > Oynatici > Gelismis). Her satir bir
/// secenek: `cache-secs=60`, `--deband=yes` ya da `--no-interpolation`.
///
/// Guvenlik: yalnizca asagidaki GUVENLI LISTEDEKI secenekler kabul edilir.
/// Betik, dosya, adres, cerez, baslik, filtre zinciri ve cikis surucusu
/// secenekleri listede yoktur; deger de yalnizca harf, rakam ve `. , + -`
/// icerebilir (adres ya da sifre yazilamaz). Bu metin yedege girmez.
library;

/// Kabul edilen mpv secenekleri.
const Set<String> kMpvArgAllow = {
  // Onbellek ve okuma
  'cache',
  'cache-secs',
  'cache-pause',
  'cache-pause-wait',
  'cache-pause-initial',
  'demuxer-readahead-secs',
  'demuxer-max-bytes',
  'demuxer-max-back-bytes',
  'demuxer-seekable-cache',
  'demuxer-donate-buffer',
  'demuxer-lavf-probesize',
  'demuxer-lavf-analyzeduration',
  'demuxer-lavf-probe-info',
  'stream-buffer-size',
  // Goruntu
  'deband',
  'deband-iterations',
  'deband-threshold',
  'deband-range',
  'deband-grain',
  'interpolation',
  'video-sync',
  'tscale',
  'dscale',
  'correct-downscaling',
  'linear-downscaling',
  'sigmoid-upscaling',
  'dither-depth',
  'dither',
  'framedrop',
  'hr-seek',
  'video-latency-hacks',
  'video-aspect-override',
  'panscan',
  'video-zoom',
  'hdr-compute-peak',
  'vd-lavc-fast',
  'vd-lavc-skiploopfilter',
  'vd-lavc-skipframe',
  'vd-lavc-threads',
  'vd-lavc-dr',
  // Ses
  'audio-delay',
  'audio-buffer',
  'audio-pitch-correction',
  'audio-channels',
  'audio-normalize-downmix',
  'audio-exclusive',
  // Altyazi
  'sub-delay',
  'sub-scale',
  'sub-pos',
  'sub-font-size',
  'sub-color',
  'sub-border-size',
  'sub-ass-override',
  'blend-subtitles',
  // Hazir profil (yalnizca asagidaki adlar)
  'profile',
};

/// `profile` seceneginde kabul edilen profil adlari.
const Set<String> kMpvProfiles = {
  'gpu-hq',
  'fast',
  'default',
  'low-latency',
  'sw-fast',
};

/// Geri yuklenemeyen secenekler: satiri silince eski deger donmez, uygulama
/// yeniden acilinca sifirlanir.
const Set<String> kMpvNoRestore = {'profile'};

const int kMpvArgMaxLines = 40;
const int kMpvArgMaxChars = 2000;
const int kMpvArgMaxValue = 60;

final RegExp _keyRe = RegExp(r'^[a-z0-9][a-z0-9-]*$');
final RegExp _valueRe = RegExp(r'^[A-Za-z0-9.,+\-]+$');

/// [parseMpvArgs] sonucu: gecerli secenekler ve satir hatalari.
class MpvArgsResult {
  const MpvArgsResult(this.props, this.problems);

  /// Secenek -> deger (ayni secenek tekrar yazilirsa sonuncusu gecerli).
  final Map<String, String> props;

  /// Turkce hata metinleri ("Satır 3: ...").
  final List<String> problems;

  bool get ok => problems.isEmpty;
}

/// Metni secenek listesine cevirir. Gecersiz satirlar [MpvArgsResult.problems]
/// icine yazilir ve uygulanmaz; gecerli satirlar yine de uygulanir.
MpvArgsResult parseMpvArgs(String? raw) {
  final props = <String, String>{};
  final problems = <String>[];
  if (raw == null || raw.trim().isEmpty) return MpvArgsResult(props, problems);
  if (raw.length > kMpvArgMaxChars) {
    return MpvArgsResult(
      props,
      ['Metin çok uzun (en çok $kMpvArgMaxChars karakter).'],
    );
  }
  final lines = raw.split(RegExp(r'\r?\n'));
  var used = 0;
  for (var i = 0; i < lines.length; i++) {
    final n = i + 1;
    var line = lines[i].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    used++;
    if (used > kMpvArgMaxLines) {
      problems.add('En çok $kMpvArgMaxLines satır yazılabilir; fazlası atlandı.');
      break;
    }
    if (line.startsWith('--')) line = line.substring(2);
    String key;
    String value;
    final eq = line.indexOf('=');
    if (eq < 0) {
      if (line.startsWith('no-')) {
        key = line.substring(3).trim();
        value = 'no';
      } else {
        key = line;
        value = 'yes';
      }
    } else {
      key = line.substring(0, eq).trim();
      value = line.substring(eq + 1).trim();
    }
    key = key.toLowerCase();
    if (!_keyRe.hasMatch(key)) {
      problems.add('Satır $n: seçenek adı geçersiz.');
      continue;
    }
    if (!kMpvArgAllow.contains(key)) {
      problems.add('Satır $n: "$key" güvenli listede yok, uygulanmadı.');
      continue;
    }
    if (value.isEmpty || value.length > kMpvArgMaxValue || !_valueRe.hasMatch(value)) {
      problems.add(
          'Satır $n: "$key" değeri geçersiz (yalnızca harf, rakam ve . , + - olabilir).');
      continue;
    }
    if (key == 'profile' && !kMpvProfiles.contains(value)) {
      problems.add('Satır $n: profil "${kMpvProfiles.join(', ')}" olmalı.');
      continue;
    }
    props[key] = value;
  }
  return MpvArgsResult(props, problems);
}

/// Hazir secenek dugmesi: metne eklenecek satirlar.
class MpvPreset {
  const MpvPreset(this.label, this.lines);

  final String label;
  final List<String> lines;
}

const List<MpvPreset> kMpvPresets = [
  MpvPreset('Büyük önbellek (60 sn)', [
    'cache=yes',
    'cache-secs=60',
    'demuxer-readahead-secs=60',
    'demuxer-max-bytes=300MiB',
    'demuxer-max-back-bytes=100MiB',
  ]),
  MpvPreset('Bant gidermeyi aç', ['deband=yes']),
  MpvPreset('GPU HQ profili', ['profile=gpu-hq']),
  MpvPreset('Video eşitleme (ekran)', ['video-sync=display-resample']),
  MpvPreset('Video eşitleme (ses)', ['video-sync=audio']),
  MpvPreset('Hareket yumuşatma', [
    'video-sync=display-resample',
    'interpolation=yes',
    'tscale=oversample',
  ]),
  MpvPreset('Ses gecikmesi +100 ms', ['audio-delay=0.1']),
];

String _keyOfLine(String line) {
  var l = line.trim();
  if (l.startsWith('--')) l = l.substring(2);
  final eq = l.indexOf('=');
  var k = (eq < 0 ? l : l.substring(0, eq)).trim().toLowerCase();
  if (eq < 0 && k.startsWith('no-')) k = k.substring(3);
  return k;
}

/// [preset] satirlarini [current] metnine ekler; ayni secenek zaten varsa o
/// satirin yerine yazar (cift satir olusmaz). Dosya sonuna tek satir sonu konur.
String mergePreset(String current, List<String> lines) {
  final out = current.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
  for (final add in lines) {
    final k = _keyOfLine(add);
    final i = out.indexWhere((l) => !l.trim().startsWith('#') && _keyOfLine(l) == k);
    if (i >= 0) {
      out[i] = add;
    } else {
      out.add(add);
    }
  }
  return out.join('\n');
}
