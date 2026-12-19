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

import 'package:shared_preferences/shared_preferences.dart';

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

/// Bugunku adimlar. Henuz yok: yerlesim [kBaseSchema] ile ayni.
final List<Migration> kMigrations = <Migration>[];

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
