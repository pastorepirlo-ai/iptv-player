/// Uygulama surumu. pubspec.yaml'daki `version: X.Y.Z+N` ile ayni olmali
/// (test/migrations_test.dart bunu kontrol eder).
/// Uygulamanin gorunen adi (pencere basligi, Android'de simge alti).
const String kAppName = 'Dilmurod iptv';

const String kAppVersion = '0.3.14';
const int kAppBuild = 21;

/// Iki surum metnini karsilastirir: a < b ise negatif, esitse 0, a > b ise pozitif.
/// `v` oneki ve `+derleme` eki yok sayilir; eksik parcalar 0 kabul edilir
/// (`1.2` == `1.2.0`); sayi olmayan parca 0 sayilir.
int compareVersions(String a, String b) {
  List<int> parts(String s) {
    var t = s.trim();
    if (t.startsWith('v') || t.startsWith('V')) t = t.substring(1);
    final plus = t.indexOf('+');
    if (plus >= 0) t = t.substring(0, plus);
    final dash = t.indexOf('-');
    if (dash >= 0) t = t.substring(0, dash);
    return [for (final p in t.split('.')) int.tryParse(p) ?? 0];
  }

  final x = parts(a);
  final y = parts(b);
  final n = x.length > y.length ? x.length : y.length;
  for (var i = 0; i < n; i++) {
    final xi = i < x.length ? x[i] : 0;
    final yi = i < y.length ? y[i] : 0;
    if (xi != yi) return xi < yi ? -1 : 1;
  }
  return 0;
}
