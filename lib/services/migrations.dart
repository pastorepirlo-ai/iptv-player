/// Saklanan verinin surumu ve surumler arasi tasima adimlari.
///
/// Yeni bir surum kayit bicimini degistirirse (anahtar adi, JSON alani, yeni
/// gizli deger...) [kMigrations] listesinin SONUNA bir [Migration] eklenir.
/// Kurallar:
/// - `to` oncekinden buyuk olmali (2'den sonra 3, 4...).
/// - Adim tekrar calistirilabilir (idempotent) olmali: yarida kesilirse bir
///   sonraki acilista bastan denenir.
/// - Hata metninde adres, kullanici adi ya da sifre bulunmaz.
library;

import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'play_options.dart' show RenderQuality;
import 'secret_store.dart';

/// Surum numarasinin saklandigi anahtar.
const String kSchemaKey = 'schema_version';

/// Surum isareti konmadan onceki yerlesim. Eski acik metin kayit
/// ([Storage] icinde `sources` -> `sources_v2`) bu surume yukseltilmis sayilir.
const int kBaseSchema = 2;

class MigrationContext {
  const MigrationContext(this.prefs, this.secrets);

  final SharedPreferences prefs;
  final SecretStore secrets;
}

class Migration {
  const Migration(this.to, this.name, this.run);

  /// Bu adim tamamlaninca veri surumu.
  final int to;

  /// Sabit, gizli bilgi icermeyen kisa ad (uyari metninde gorunur).
  final String name;

  final Future<void> Function(MigrationContext ctx) run;
}

/// Surum 3: kanal listesinin otomatik guncellemesi kapatildi (kullanici listeyi
/// kendisi yenilemek istiyor). Kayitli ayardaki aralik bir kez "Kapali" yapilir;
/// kullanici sonradan baska aralik secerse korunur (adim tekrar calismaz).
Future<void> _listRefreshOff(MigrationContext ctx) async {
  final raw = ctx.prefs.getString('app_settings');
  if (raw == null || raw.isEmpty) return;
  final j = jsonDecode(raw);
  if (j is! Map<String, dynamic> || j['listRefreshHours'] == 0) return;
  j['listRefreshHours'] = 0;
  await ctx.prefs.setString('app_settings', jsonEncode(j));
}

/// Saf yardimci: kayitli ayar haritasinda goruntu kalitesini "Kalite" yapar.
/// Degisiklik yapildiysa true doner.
bool setRenderQualityHigh(Map<String, dynamic> j) {
  if (j['renderQuality'] == RenderQuality.high.name) return false;
  j['renderQuality'] = RenderQuality.high.name;
  return true;
}

/// Surum 4: Windows'ta goruntu kalitesi "Kalite" olur (daha keskin renk ve
/// olcekleme; masaustu ekran karti bunu rahat tasir). Kullanici sonradan
/// "Varsayilan"a donerse korunur (adim tekrar calismaz). Android'e dokunulmaz:
/// zayif TV kutularinda kare atlamasina yol acabilir, isteyen ayardan acar.
Future<void> _renderQualityHigh(MigrationContext ctx) async {
  if (!Platform.isWindows) return;
  final raw = ctx.prefs.getString('app_settings');
  Map<String, dynamic> j = <String, dynamic>{};
  if (raw != null && raw.isNotEmpty) {
    final d = jsonDecode(raw);
    if (d is! Map<String, dynamic>) return;
    j = d;
  }
  if (!setRenderQualityHigh(j)) return;
  await ctx.prefs.setString('app_settings', jsonEncode(j));
}

/// Saf yardimci: kayitli ayar haritasinda goruntu kalitesini "Varsayilan" yapar.
bool setRenderQualityStandard(Map<String, dynamic> j) {
  final q = j['renderQuality'];
  if (q == null || q == RenderQuality.standard.name) return false;
  j['renderQuality'] = RenderQuality.standard.name;
  return true;
}

/// Surum 5: Windows'ta goruntu kalitesi tekrar "Varsayilan" olur. Surum 4'un
/// "Kalite" secimi agir golgelendiriciler (ewa_lanczossharp) kullanir; kanal
/// degisince kasmaya yol acabilecegi icin kaldirildi. Isteyen Ayarlar'dan
/// yeniden "Kalite"yi secebilir (adim tekrar calismaz).
Future<void> _renderQualityStandard(MigrationContext ctx) async {
  if (!Platform.isWindows) return;
  final raw = ctx.prefs.getString('app_settings');
  if (raw == null || raw.isEmpty) return;
  final d = jsonDecode(raw);
  if (d is! Map<String, dynamic>) return;
  if (!setRenderQualityStandard(d)) return;
  await ctx.prefs.setString('app_settings', jsonEncode(d));
}

/// Bugunku adimlar.
final List<Migration> kMigrations = <Migration>[
  Migration(3, 'liste-yenileme-kapali', _listRefreshOff),
  Migration(4, 'goruntu-kalitesi-yuksek', _renderQualityHigh),
  Migration(5, 'goruntu-kalitesi-varsayilan', _renderQualityStandard),
];

int schemaTarget([List<Migration>? steps]) {
  final list = steps ?? kMigrations;
  return list.isEmpty ? kBaseSchema : list.last.to;
}

/// Bekleyen adimlari sirayla calistirir. Basarili her adimdan sonra surum
/// isaretini ilerletir. Sorun olursa kullaniciya gosterilecek uyari metnini
/// dondurur (sorun yoksa null); uygulama yine eski veriyle acilir.
Future<String?> runMigrations(
  MigrationContext ctx, {
  List<Migration>? steps,
}) async {
  final list = steps ?? kMigrations;
  final target = schemaTarget(list);
  final stored = ctx.prefs.getInt(kSchemaKey);
  final current = stored ?? kBaseSchema;

  if (current > target) {
    return 'Veriler bu sürümden daha yeni bir sürümle kaydedilmiş. '
        'Bazı ayarlar görünmeyebilir; uygulamayı güncellemen önerilir.';
  }

  // Isaret yoksa once tabani yaz: adim basarisiz olsa da durum belli olsun.
  if (stored == null) await ctx.prefs.setInt(kSchemaKey, current);

  var v = current;
  for (final m in list) {
    if (m.to <= v) continue;
    try {
      await m.run(ctx);
    } catch (_) {
      return 'Veri güncellemesi tamamlanamadı (${m.name}). '
          'Uygulama eski veriyle çalışıyor, sonraki açılışta tekrar denenecek.';
    }
    v = m.to;
    await ctx.prefs.setInt(kSchemaKey, v);
  }
  if (stored != v) await ctx.prefs.setInt(kSchemaKey, v);
  return null;
}
