/// Surum gecmisi (en yenisi uste). Her surumde buraya bir kayit eklenir.
class ChangelogEntry {
  const ChangelogEntry(this.version, this.date, this.items);

  final String version;
  final String date;
  final List<String> items;
}

const List<ChangelogEntry> kChangelog = [
  ChangelogEntry('0.2.2', '2026-12-20', [
    'Ayarlar bölümü eklendi (üst çubuktaki dişli simgesi).',
    'Çalma listeleri: düzenleme, bağlantı testi (Xtream için bitiş tarihi ve bağlantı limiti), '
        'silme ve uygulama açılırken açılacak liste (yıldız).',
    'Genel: başlangıç bölümü seçimi.',
    'Oynatıcı: sonraki bölümü otomatik oynatma ve ileri/geri atlama süresi (5, 10, 15, 30, 60 sn).',
    'Sorun giderme: son oynatma hataları ve panoya kopyalanan tanılama raporu '
        '(adres, kullanıcı adı ve şifre içermez).',
    'Hakkında: sürüm ve güncelleme.',
  ]),
  ChangelogEntry('0.2.1', '2026-12-19', [
    'Oynatıcıya ses dili seçimi eklendi.',
    'Oynatıcıya altyazı seçimi eklendi (altyazı boyutu ekrana göre ayarlanır).',
    'Android sürümleri kalıcı bir anahtarla imzalanabilecek şekilde hazırlandı.',
  ]),
  ChangelogEntry('0.2.0', '2026-12-19', [
    'Sunucu adresi, kullanıcı adı ve şifre artık şifreli güvenli depoda saklanıyor '
        '(Android Keystore / Windows).',
    'Eski kayıtlar ilk açılışta otomatik taşınır; taşınamazsa uyarı gösterilir.',
    'Önbellek, favoriler ve son izlenenlerde adresler gizli saklanır; '
        'hata mesajlarında şifre ve sunucu görünmez.',
    'Android yedeklemesi kapatıldı.',
    'Sürüm ve yenilikler penceresi ile saklanan verinin sürümlenmesi eklendi.',
    'Uygulama içi güncelleme eklendi: GitHub sürümleri denetlenir, indirilen dosya SHA-256 ile '
        'doğrulanır. Windows\'ta hata olursa eski sürüme dönülür. Android\'de kurulum, '
        'sürümler kalıcı bir anahtarla imzalanana kadar çalışmaz.',
  ]),
  ChangelogEntry('0.1.0', '2026-12-19', [
    'M3U linki, M3U dosyası ve Xtream Codes desteği.',
    'Canlı TV, Filmler ve Diziler; ülke ve kategoriye göre gruplama.',
    'Canlı TV çalışma alanı: yayın akışı tablosu, bilgi paneli, son izlenenler, genel arama.',
    'Oynatıcıda ekran ölçekleme ve renk ayarları.',
  ]),
];
