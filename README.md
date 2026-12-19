# IPTV Oynatıcı

Kişisel kullanım için Android ve Windows IPTV oynatıcısı (Flutter + libmpv).
Uygulama yalnızca bir oynatıcıdır; içerik ve abonelik sana aittir.

## Özellikler
- M3U linki, M3U dosyası ve Xtream Codes girişi
- Üç ayrı bölüm: **Canlı TV, Filmler, Diziler**
- Her bölümde önce **ülke**, sonra o ülkenin **kategorisi** seçilir (ör. Türkiye → Haber)
- Ülke, kategori adından otomatik bulunur: `TR | Haber`, `|DE| Filme`, `[UK] Sports`, `Turkish Series`, bayrak emojisi vb.
- Diziler: sezon ve bölüm listesi, bölüm bitince sonrakine geçiş
- Filmler ve dizilerde ilerleme çubuğu, 10 sn ileri/geri
- Arama ve favoriler
- EPG (XMLTV): kanal listesinde ve oynatıcıda "şimdi / sonra"
- Kanal listesi önbelleği (uygulama açılışta hızlı başlar)
- Tam ekran, ses, kanal değiştirme

## Windows klavye kısayolları
Boşluk: oynat/duraklat · F: tam ekran · Esc: tam ekrandan çık · ↑/↓ veya PgUp/PgDn: kanal/bölüm değiştir · ←/→: 10 sn geri/ileri · M: sessiz · Çift tık: tam ekran

## Film / dizi nasıl ayrılır?
- **Xtream:** sunucunun kendi canlı, film ve dizi bölümleri kullanılır.
- **M3U:** adres `/movie/` veya `/series/` içeriyorsa ya da dosya uzantısı video ise (`.mp4`, `.mkv`…) film/dizi sayılır. `Dizi Adı S01E02` biçimindeki bölümler dizide toplanır. Diğer her şey canlı TV'dir.
- Ülkesi bulunamayan her şey **Diğer** altında listelenir.

## Derleme
GitHub Actions her `main` push'unda APK (Android) ve zip (Windows) üretir.
Çıktılar, çalışmanın sayfasında **Artifacts** bölümündedir. `v0.1.0` gibi bir etiket
(tag) gönderilirse aynı dosyalar **Releases** sayfasına da konur.

Yerelde derlemek istersen:

```
flutter create --platforms=android,windows --org com.kisisel --project-name iptv_player .
python tool/patch_android.py
flutter pub get
flutter run -d windows
```

## Güncelleme
Menü → **Sürüm ve yenilikler…** → **Güncellemeleri denetle**. Uygulama yalnızca bu düğmeye basınca
GitHub Releases sayfasına bakar; indirilen dosya GitHub'ın verdiği SHA-256 ile doğrulanmadan kurulmaz.

Yeni sürüm yayınlamak: `pubspec.yaml` ve `lib/version.dart` içindeki sürüm numarasını artırıp `main`'e
göndermek yeterli; CI `vX.Y.Z` Release'ini kendisi oluşturur (aynı sürüm zaten yayınlanmışsa atlar).
Release yalnızca kalıcı anahtarla imzalanmış APK ile yayınlanır; çünkü Android, farklı anahtarla
imzalanmış sürümü mevcut kurulumun üstüne kurmaz. Bunun için GitHub Secrets'ta
`ANDROID_KEYSTORE_BASE64` ve `ANDROID_KEYSTORE_PASSWORD` tanımlı olmalıdır
(`tool/android_signing.py`). Anahtar ve parola depoya yazılmaz; anahtarın yedeği sizde durur.

