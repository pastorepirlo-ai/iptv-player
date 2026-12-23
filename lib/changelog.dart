/// Surum gecmisi (en yenisi uste). Her surumde buraya bir kayit eklenir.
class ChangelogEntry {
  const ChangelogEntry(this.version, this.date, this.items);

  final String version;
  final String date;
  final List<String> items;
}

const List<ChangelogEntry> kChangelog = [
  ChangelogEntry('0.3.27', '2026-12-23', [
    'Windows: canlı kanallar da tam ekranda daha keskin; en çok 1080p ve altındaki kanallarda fark edilir. '
        'Kasma olursa Ayarlar → Oynatıcı → "Canlı kanallarda keskin görüntü" kapatılabilir.',
    'Windows: farklı çözünürlükteki kanallar arasında geçerken ekran kartı belleğinin giderek dolması azaltıldı.',
  ]),
  ChangelogEntry('0.3.26', '2026-12-23', [
    'Windows: kanallar arasında hızlı geçerken uygulamanın kapanması giderildi. Hata video eklentisindeydi; '
        'görüntü boyutu değişirken oluşuyordu. Aynı eklentideki ekran kartı belleği sızıntısı da kapatıldı.',
    'Film ve diziler büyük ekranda daha keskin: görüntü artık ekran boyutunda çiziliyor (Windows ve Android). '
        'Kasma olursa Ayarlar → Oynatıcı → "Film ve dizilerde keskin görüntü" kapatılabilir. Canlı yayın değişmedi.',
    '4K HDR filmler artık soluk ve karanlık görünmüyor; 4K görüntü ekrana sığdırılırken ince ayrıntılar '
        'daha iyi korunuyor.',
    'Film bilgisi bir kez alınamazsa sayfa yeniden açılınca tekrar isteniyor.',
    'Güncelleme indirilirken pencere kapatılırsa indirme iptal ediliyor; önceden arkada sürüp uygulamayı '
        'habersiz yeniden başlatabiliyordu.',
  ]),
  ChangelogEntry('0.3.25', '2026-12-22', [
    'Windows: tam ekranda oyuncuların ve hareketli kenarların titremesi giderildi. Geçmeli (1080i) yayınlar artık '
        'kendiliğinden tanınıp düzeltiliyor ve saniyede 50 kare akıcılıkla gösteriliyor.',
    'Windows: oynatıcı kütüphanesi (mpv) tam sürümle değiştirildi; eskisinde bu düzeltme için gereken filtre yoktu.',
  ]),
  ChangelogEntry('0.3.24', '2026-12-22', [
    'Canlı yayın: tek bir bozuk ses karesi artık yayını baştan açtırmıyor. Bir kopma tek deneme sayılıyor; '
        'önceden aynı kopma birkaç deneme hakkını birden harcayabiliyor ve çalışan yedek adresi bozabiliyordu.',
    'Uyku zamanlayıcısı durdurduktan sonra yayın yeniden bağlanıp kendiliğinden açılmıyor.',
    'Bölümler arasında hızlı geçişte önceki bölümün konumu ya da "izlendi" işareti yeni bölüme yazılmıyor.',
    'Arama ve A-Z sıralaması Türkçe harfleri tanıyor: "istanbul" yazınca "İSTANBUL" da bulunuyor.',
    'Film ya da dizi yüklenirken liste yenilenince aynı içerik iki kez görünmüyor.',
    'Yayın akışı: hızlı liste değişiminde rehber boş kalmıyor, sunucu susarsa yükleme sonsuza kadar beklemiyor, '
        'sıkıştırılmış rehber adresinden bağımsız tanınıyor.',
    'Liste şifresi ya da adresi değiştirilince favoriler ve geçmiş yeni bilgilerle çalışıyor; eski şifre '
        'kayıtlarda açık kalmıyor.',
  ]),
  ChangelogEntry('0.3.23', '2026-12-21', [
    'Android TV: Kaynak ekle ekranında kumandayla yazma düzeltildi. Kutuda yazarken kumanda klavyeye takılıp '
        'kalıyordu. Artık TV kumandasıyla kutular birer satır olarak gezilir; OK tuşu bir yazma penceresi açar, '
        'ekran klavyesi orada çıkar. Klavyedeki "İleri" tuşu sonraki kutunun penceresini açar, Geri ya da "Tamam" '
        'pencereyi kapatır (yazılan korunur), klavye gerekirse OK ile yeniden açılır. Telefon, tablet ve Windows '
        'eskisi gibi kutuda yazılır. Otomatik algılanmazsa üst çubuktaki klavye simgesi ile elle açılabilir.',
  ]),
  ChangelogEntry('0.3.22', '2026-12-21', [
    'Android TV: bir metin kutusuna yazdıktan sonra kumanda kullanılamıyordu. Artık kutudayken aşağı ve yukarı '
        'tuşu sonraki ya da önceki kutuya, en altta "Ekle" düğmesine geçer (Kaynak ekle dahil tüm metin kutuları). '
        'Ekran klavyesi Geri ile kapanınca kumandanın OK tuşu klavyeyi yeniden açar. Klavyedeki "İleri" tuşu da '
        'sonraki kutuya geçer. Yalnızca Android\'de çalışır; Windows ve yayın ayarlarına dokunulmadı.',
    'Ayarlar → Oynatıcı → "Büyütme kalitesi": tam ekranda hareketli sahneler titriyor ya da kasıyorsa '
        '"Normal (hafif)" seçilerek denenebilir. Varsayılan "Yüksek (keskin)" olarak kalır, yayının kendi '
        'kalitesine ve görüntü kalitesi ayarına dokunulmaz.',
  ]),
  ChangelogEntry('0.3.21', '2026-12-21', [
    'Oturum izi: uygulama çalışırken 15 saniyede bir bellek kullanımı, görsel önbelleği, bellekteki kanal sayısı '
        've hangi ekranda ne oynadığı küçük bir dosyaya yazılır (adres, kullanıcı adı ve şifre yok). Uygulama '
        'beklenmedik kapanırsa bir sonraki açılışta Ayarlar → Sorun giderme\'de "Önceki oturumun son kaydı" olarak '
        'görünür; tanılama raporuna da eklenir. Yayına ve görüntü kalitesine dokunulmaz.',
  ]),
  ChangelogEntry('0.3.20', '2026-12-21', [
    'Windows: kanal ya da kategori değişirken oluşan kasma ve uygulamadan atılma ihtimaline karşı, 0.3.19\'daki '
        '"görüntüyü ekran boyutunda çiz" özelliği artık varsayılan kapalı ve Ayarlar → Oynatıcı\'da "deneysel" bir '
        'anahtar. Görüntü kalitesi ayarına ve yayının kendisine dokunulmadı; sağlayıcının verdiği kalite aynen oynar.',
    'Kanaldan kanala hızlı geçişte ara kanallar artık hiç açılmıyor; son seçilen kanal yarım saniyeden kısa '
        'bir beklemeyle açılır. Çözücüyü ve bağlantıyı boşuna aç-kapa yapmamak için (atılma ihtimaline karşı).',
  ]),
  ChangelogEntry('0.3.19', '2026-12-21', [
    'Windows: büyük ekranda bulanıklık giderildi. Video kendi boyutunda çizilip ekrana Flutter tarafından '
        'büyütülüyor ya da küçültülüyordu (ör. 4K yayın dizüstü ekranında). Artık görüntü kalitesi "Kalite" iken '
        '(Windows\'ta varsayılan) video ekrandaki boyutuna yakın çiziliyor; büyütmeyi ve küçültmeyi oynatıcının '
        'keskin ölçekleyicisi yapıyor (büyütmede üst sınır 2560×1440). "Varsayılan" seçilirse eski davranışa döner. '
        'Android\'de değişiklik yok.',
  ]),
  ChangelogEntry('0.3.18', '2026-12-21', [
    'Görüntü keskinliği: video ekrana büyütülürken Flutter\'ın en düşük kaliteli (bulanık) ölçeklemesi kullanılıyordu; '
        'sağlayıcının yayını aynı olsa da başka uygulamalara göre yumuşak görünebiliyordu. Artık yüksek kaliteli '
        '(bikübik) ölçekleme kullanılıyor. Yayına, çözücüye ve ses ayarlarına dokunulmadı.',
    'Windows: görüntü kalitesi ayarı bir kez "Kalite" yapıldı (daha keskin renk geçişleri ve ölçekleme). '
        'İstersen Ayarlar → Oynatıcı\'dan "Varsayılan"a döndürebilirsin; Android\'e dokunulmadı.',
  ]),
  ChangelogEntry('0.3.17', '2026-12-21', [
    'Kasma (kare kaybı) algılama: yayın akarken kareler çok atlanıyor ve tamponda veri varsa, sorun ağda değil '
        'bu cihazın görüntüyü çözmesindedir. Uygulama bunu istatistik kutusunda ("Kasma: ...") ve takılma '
        'geçmişinde gösterir; yayına ve çözücü seçimine kendiliğinden dokunmaz. Canlı yayında, film ve dizide çalışır.',
    'Takılma geçmişi: ağ kesintisi, yavaş tamponlama, çözücü takılması, görüntü donması ve kasma kalıcı olarak '
        'kaydedilir (son 7 gün, adres ve şifre yok). Ayarlar → Sorun giderme sayfasında son 24 saatin özeti ve '
        'tahmini yorum görünür ("ağ/sağlayıcı" mı "cihaz" mı); özet tanılama raporuna da yazılır.',
    'Son kanal: oynatıcıda "Son kanal" düğmesi ve kumandada ya da klavyede 0 tuşu, bir önce izlediğin canlı '
        'kanala döner (TV kumandalarındaki "recall" gibi).',
    'Android: yayın oynarken Wi-Fi\'ın uykuya geçip yayını koparması engellenir (Wi-Fi kilidi; yalnızca oynarken '
        'tutulur, durunca bırakılır). Yerel kod bir cihazda denenmedi; çalışmazsa oynatma etkilenmez.',
    'Arama kutusunda her harfte tüm liste yeniden süzülmüyor: yazmayı bırakınca (250 ms) bir kez süzülür. '
        'Büyük listelerde yazarken oluşan takılma azalır.',
  ]),
  ChangelogEntry('0.3.16', '2026-12-20', [
    'Uygulama açılırken kanal listesi artık hiç kendiliğinden indirilmiyor: kayıtlı liste hemen açılır '
        '(yalnızca küçük film/dizi kategori adları alınır). Listeyi sen ⟳ düğmesiyle yenilersin; simgenin '
        'üzerine gelince ya da basılı tutunca "son güncelleme" saati görünür, Ayarlar → Çalma listeleri bölümünde de yazar. '
        'İlk açılışta (kayıtlı liste yokken) liste yine indirilir.',
    'Kanal listesi otomatik güncelleme aralığı "Kapalı" yapıldı (bir kez; sonra başka aralık seçersen korunur). '
        'Bu aralık yalnızca uygulama açık kalırken geçerlidir.',
    'EPG (program rehberi) diske kaydedilir: açılırken kayıtlı rehber yeterince tazeyse yeniden indirilmez. '
        'Rehber seçtiğin aralıktan (ya da "Kapalı"da 30 saatten) eskiyse açılışta bir kez sessizce indirilir; '
        '⟳ düğmesi rehberi de yeniden indirir.',
    'Ayarlar sayfasındaki güncelleme açıklamaları yeni davranışa göre düzeltildi.',
  ]),
  ChangelogEntry('0.3.15', '2026-12-20', [
    'Uygulama her açıldığında kanal listesi artık yeniden indirilmiyor: liste 6 saatten tazeyse kayıtlı liste '
        'hemen açılır, yalnızca küçük film/dizi kategori adları alınır. Liste 6 saat ya da daha eskiyse '
        'açılışta güncellenir. Ayarlar → Genel → Kanal listesi güncelleme aralığını "Kapalı" yaparsan liste '
        'yalnızca ⟳ düğmesine basınca güncellenir. Uygulama açıldıktan 5 dakika sonra gelen ek liste indirmesi '
        'de kaldırıldı.',
    'Çözücü seçimin (Otomatik, Uyumlu, Yazılım, Windows\'ta NVDEC Copy) uygulama yeniden başlayınca '
        'kayboluyordu: görüntü bileşeni kurulurken mpv\'nin çözücüsünü kendi varsayılanına sıfırlıyordu. '
        'Seçim artık açılışta uygulanır (Windows ve Android). Windows\'ta "Otomatik" açılışta da gerçekten '
        '"auto-safe" olur.',
  ]),
  ChangelogEntry('0.3.14', '2026-12-20', [
    'Android TV: uygulama TV ana ekranında kendi afişiyle görünür ve kumandayla kullanılır. OK tuşu oynatıcı '
        'menüsünü açar; menüde yön tuşlarıyla düğmeler arasında gezilir, OK çalıştırır. Oynat/duraklat, ileri/geri '
        'sar, kanal artı/eksi ve sonraki/önceki tuşları çalışır. Geri tuşu önce menüyü, sonra tam ekranı kapatır. '
        'Odaktaki öğe beyaz çerçeveyle görünür. Telefon ve Windows kullanımı değişmedi.',
    'Android: uygulama arka plandan dönünce yayın kendiliğinden devam eder. Canlı yayın 15 saniyeden uzun '
        'aradan sonra yeniden açılıp canlıya döner; film ve dizi bölümü kaldığı yerden sürer. Duraklattıysan '
        'dokunulmaz.',
    'Film ve dizi kenar çubuğunda "Tüm filmler" ve "Tüm diziler" satırı: bütün kategorilerin içeriği tek listede, '
        'kategoriler arka planda 3\'er 3\'er yüklenir (üstte kaç kategorinin yüklendiği yazar). Çok büyük '
        'listelerde yükleme zaman alabilir.',
    'Windows: oynatıcı ayarındaki D3D11VA ve NVDEC seçenekleri kaldırıldı; bunlar gerçekte yazılım çözücüye '
        'düşüyordu. Bu seçenekleri kullananların ayarı "Uyumlu"ya taşınır (donanım çözücü korunur). '
        'Yayın bilgisindeki "Çözücü" satırında seçimin yanında mpv\'nin gerçekte kullandığı değer de yazar; '
        'Sorun giderme raporuna da eklenir.',
    'Geliştirme: otomatik derlemede analiz hatası ya da başarısız test artık yayını durdurur; testler Windows\'ta da çalışır.',
  ]),
  ChangelogEntry('0.3.13', '2026-12-20', [
    'Film ve dizi kategorilerinin yanında içerik sayısı hep görünür (örnek: "TR/Film ⚡ Aksiyon Filmleri 2137"), '
        'kategoriyi açmadan da. Sayılar sağlayıcıdan tek istekle sayılır (liste belleğe alınmaz) ve kaydedilir; '
        'bir sonraki açılışta hemen görünür.',
    'Sayılar kendiliğinden yenilenir: sağlayıcı içerik eklediğinde ya da sildiğinde, otomatik liste güncellemesi '
        'aralığında (Ayarlar → Genel) ve sen "Listeyi yenile"ye bastığında. Güncelleme sürerken kategori başlığında '
        'küçük bir dönen simge görünür; hata olursa eski sayılar kalır.',
    'Oynatma sırasında eski sayıları yenilemek için büyük indirme yapılmaz; ilk sayım ise bekletilmez.',
  ]),
  ChangelogEntry('0.3.12', '2026-12-20', [
    'Film ve dizi kategorileri artık sağlayıcının kendi adları ve kendi sırasıyla düz liste olarak görünür '
        '(örnek: "TR/Film ⚡ Aksiyon Filmleri"); ülkeye göre bölünmez. Kategori sayısı kenar çubuğunun '
        'başlığında yazar. Bir kategorinin içerik sayısı, kategori açılınca görünür.',
    'Sıralama menüsü: A-Z, Z-A, Son eklenenler (varsayılan), En yüksek puan, En düşük puan. Seçili sıralama '
        'düğmede yazar. Favoriler, sıralamayı sen seçmedikçe verdiğin sırada kalır.',
    'Yarım bıraktığın film ve dizilerin afişinde "DEVAM EDİYOR" rozeti çıkar.',
    'Film ve dizi adları olduğu gibi gösterilir (TR, TR-SUB gibi etiketler silinmez).',
    'Kategoriyi gizlemek için kenar çubuğunda üzerine uzun bas (Windows\'ta sağ tık); geri getirmek için '
        'Ayarlar → Genel → Gizli kategoriler.',
  ]),
  ChangelogEntry('0.3.11', '2026-12-20', [
    'Tam ekranda izlerken (canlı TV, film, dizi) sol üstte Geri oku çıkar. Canlı TV\'de tam ekrandan çıkar; '
        'film ve dizide tam ekrandan çıkıp izleme sayfasından geri döner.',
    'Güvenlik: oynatma listesindeki yayın adresleri denetlenir. Yerel dosya ya da komut çalıştıran adres '
        'türleri (file://, smb://, edl:// gibi) oynatıcıya hiç verilmez; atlanan satır sayısı Sorun giderme '
        'raporunda görünür.',
    'Güvenlik: internetten gelen bir liste, kendi yerel ağındaki cihazlara (modem, yazıcı, 192.168.x.x, '
        '127.0.0.1) logo, EPG ya da yayın adresiyle istek açtıramaz. Liste kendi yerel ağındaysa ya da '
        'kendi dosyan ise bu kısıt uygulanmaz.',
    'Güvenlik: liste, Xtream ve EPG yanıtlarına boyut ve süre sınırı kondu; liste yerine web sayfası '
        '(giriş ya da hata sayfası) dönerse anlaşılır bir hata gösterilir.',
    'Güvenlik: sağlayıcının gönderdiği yayın kimliği ve dosya uzantısı adrese güvenli yazılır; '
        'listedeki User-Agent ve Referer değerlerinden denetim karakterleri atılır.',
  ]),
  ChangelogEntry('0.3.10', '2026-12-20', [
    'Dizi izlediğinde, favoriye eklemesen de "Son izlenenler" listesine eklenir (dizinin kendisi; dokununca dizi sayfası açılır). '
        'Filmler de aynı listede kalır.',
    'Geçmiş artık tür başına 50 kayıt tutar: çok kanal gezmek film ve dizi geçmişini silmez.',
    '"Son izlenenler" ve "Devam edenler" listesi seçili sıralamadan etkilenmez; en son izlenen başta kalır.',
  ]),
  ChangelogEntry('0.3.9', '2026-12-20', [
    'Dizi ve film sayfasında sağlayıcı süreyi "0" gönderince görünen anlamsız "0" etiketi gizlendi.',
    'Canlı TV program tablosunda "şimdi" etiketi saat yazısının üstüne binmiyor.',
  ]),
  ChangelogEntry('0.3.8', '2026-12-20', [
    'Görüntü izleme düzeltildi: Windows teşhisi, kullanılan mpv sürümünde akış başına tampon bilgisinin '
        'olmadığını gösterdi. Görüntü donması artık son gösterilen kare zamanı ile ses konumu karşılaştırılarak '
        'tespit edilir.',
    'Bu mpv sürümünde donmanın sebebi (çözücü mü, sağlayıcı mı) ayırt edilemez: yayın önce aynı çözücüyle '
        'yeniden açılır; 10 dakikada ikinci kez olursa çözücü bir kademe yedeğe alınır.',
  ]),
  ChangelogEntry('0.3.7', '2026-12-20', [
    'Gerçek Windows denemesinde "görüntü izleme" okunamadı: ham değer artık yayın bilgisi kutusunda '
        'kısa bir teşhis satırı olarak gösterilir ve akış bilgisi ikinci bir yoldan da okunur.',
  ]),
  ChangelogEntry('0.3.6', '2026-12-20', [
    'Otomatik takılma koruması (ayarsız, hep açık): yavaş ama akan yayın tamponlama sayılır ve '
        'yeniden bağlanmadan beklenir; yalnızca veri gelmiyorsa ya da çözücü donduysa yeniden bağlanır. '
        'Uygulama arka plandayken alarm verilmez.',
    'Görüntü donup ses sürerse (mpv\'nin akış başına okuma konumuyla) tespit edilir; çözücü kaynaklıysa '
        'çözücü yedeğe alınır, sağlayıcı görüntü göndermiyorsa en çok bir kez yeniden bağlanılır.',
    '10 dakikada 4\'ten fazla kesintide kanal durmadan yeniden başlatılmaz; "Tekrar dene" kalır. '
        'Bu cihazda öğrenilen çözücü yedeği 14 gün hatırlanır.',
  ]),
  ChangelogEntry('0.3.5', '2026-12-20', [
    'Oynatma modları: Otomatik, Kararlı, Performans (Ayarlar > Oynatıcı). Her mod arabellek, başlangıç/kopma sonrası '
        'bekleme, takılma bekçisi süresi, ağ zaman aşımı ve deneme sayısını gerçekten değiştirir. '
        'Elle değiştirdiğin ayar moddan önceliklidir.',
    'Otomatik modda arabellek bugünkü ayarla başlar; yayın takılırsa kademeli büyür (Android\'de en çok orta, '
        'Windows\'ta büyük), 20 dakika sakin geçerse küçülür.',
    'Takılma olunca sebebi ayrılır: ağ mı (veri gelmiyor), çözücü mü (veri var ama oynatma ilerlemiyor). '
        'Çözücü kaynaklı takılma 10 dakikada iki kez olursa çözücü bu oturum için otomatik "Uyumlu"ya, '
        'sonra yazılıma düşer.',
    'Yeniden bağlanma beklemesi artık kademeli (2, 4, 8, 16, 20 sn). İnternet yokken deneme hakkı '
        'harcanmaz; bağlantı dönünce kendiliğinden bağlanır (en çok 3 dk).',
    'Android: uygulamayı 15 sn\'den uzun arka plana alıp dönünce canlı yayın yenilenir; arka plan süresi '
        'takılma sayılmaz.',
    'Yayın istatistiğine mod, otomatik kademe ve çözücü yedeği satırı eklendi.',
  ]),
  ChangelogEntry('0.3.4', '2026-12-20', [
    'Otomatik güncelleme: uygulama açıkken EPG (varsayılan 6 saatte bir) ve kanal listesi '
        '(12 saatte bir) arka planda yenilenir. Ayarlar > Genel\'den aralığı seçebilir ya da kapatabilirsin. '
        'Oynatmayı ve seçimini bozmaz.',
    'Açılışta EPG artık iki kez değil, bir kez indirilir.',
    'Zero Player\'daki oynatıcı ayarlarından eklenenler: Windows için D3D11VA / NVDEC / NVDEC Copy çözücüleri, '
        'HDR ton eşleme, hedef tepe parlaklık, işleme kalitesi, bit akışı aktarımı (AC-3/E-AC-3/DTS) ve '
        'ses çıkış aygıtı seçimi (Windows).',
    'Canlı geri sarma tamponu (kapalı / 2 / 5 dk, bellekte): açıkken oynatıcıda ±15 sn ve "Canlıya dön" çıkar.',
    'Gelişmiş mpv seçenekleri: hazır düğmelerle ya da elle satır satır yazılır. Yalnızca güvenli listedeki '
        'seçenekler kabul edilir; adres, şifre, betik ve dosya seçenekleri reddedilir. Yedeğe girmez.',
    'Yayın istatistiklerine ağ hızı ve tampon sınırları eklendi. Ayarlar\'a "Oynatıcı ayarlarını sıfırla" düğmesi eklendi.',
  ]),
  ChangelogEntry('0.3.3', '2026-12-20', [
    'Canlı TV kategorileri artık sağlayıcının kendi sırasıyla ve tam adlarıyla, tek düz liste olarak '
        'görünür (örnek: "TR ⚡ Ulusal [ QHD ]"). Ülkeye göre yeniden gruplama kaldırıldı; '
        'bilinmeyen önekli kategoriler artık "Diğer" altında karışmaz.',
    'Listenin başında "Kategoriler" sayısı ve "Tüm kanallar" satırı var. Kategori adına uzun basarak (Windows\'ta sağ tıkla) gizleyebilirsin.',
    'Film ve dizi kategorileri şimdilik eskisi gibi ülkeye göre gruplu.',
  ]),
  ChangelogEntry('0.3.2', '2026-12-20', [
    'Film ya da diziye dokununca artık oynatma başlamaz: önce bilgi sayfası açılır '
        '(afiş, yıl, puan, konu, oyuncular).',
    'Filmde "Oynat" düğmesine basınca başlar; yarım kaldıysa "Devam et / Baştan başla" sorulur.',
    'Dizide önce bilgi görünür, sonra sezon ve bölüm seçilir; bölüme dokunmak yalnızca seçer, '
        'alttaki "Oynat" düğmesi başlatır.',
  ]),
  ChangelogEntry('0.3.1', '2026-12-20', [
    'Canlı yayında donma için takılma koruması: görüntü 12 saniye (ayarlanabilir) ilerlemezse '
        'yayın kendiliğinden yeniden bağlanır. Duraklattığında karışmaz.',
    'Yeniden bağlanmada ikinci denemede diğer adres (TS ↔ HLS) denenir.',
    'Ağ zaman aşımı (varsayılan 20 sn) ve ffmpeg\'in kısa kopmalarda bağlantıyı sürdürmesi eklendi.',
    'Görüntü çözücü seçimi: Otomatik / Uyumlu / Yazılım. "Uyumlu", bazı cihazlarda görüntü donmasını giderir.',
    'Arabellek profilleri artık okuma süresini (20 / 60 sn) gerçekten sınırlıyor.',
    'Ayarlar → Oynatıcı: "Kararlı yayın ayarlarını uygula" düğmesi. Yayın bilgisi kutusunda takılma ve yeniden bağlanma sayısı görünür.',
  ]),
  ChangelogEntry('0.3.0', '2026-12-20', [
    'Uygulamanın adı "Dilmurod iptv" oldu.',
    'Canlı yayın koparsa kendiliğinden yeniden bağlanır (deneme sayısı ve bekleme Ayarlar → Oynatıcı\'dan). '
        'Oynatıcıdaki ⋮ menüsünden yayını elle de yenileyebilirsin.',
    'Yayın arabelleği (Standart / Orta / Büyük / Düşük gecikme), canlı yayın biçimi (Otomatik / TS / HLS), '
        'özel User-Agent, yazılım çözücü ve görüntü şeridi giderme (deinterlace) ayarları.',
    'Oynatıcıda ⋮ menüsü: film ve dizide oynatma hızı (0.5x–2x) ve yayın bilgisi (görüntü, ses, '
        'çözücü, atlanan kare, tampon).',
    'EPG saat kaydırma: program saatleri kayıksa ±12 saate kadar düzeltilir (Ayarlar → Genel).',
    'Varsayılan ses ve altyazı dili (Ayarlar → Genel). Altyazı dili seçilirse eşleşen altyazı otomatik açılır.',
    'Yedek: ayarlar, favoriler, kaldığın yerler, gizli kategoriler ve izlendi işaretleri panoya '
        'kopyalanır, başka cihazda aynı adlı listeye geri yüklenir. Adres, kullanıcı adı, şifre '
        've TMDb anahtarı yedeğe girmez.',
    'İzlendi işareti: dizide bölümün yanındaki onay simgesi ve "Sezonu izlendi işaretle"; filmde afişe '
        'uzun basma. Sonuna kadar izlenen film ve bölüm kendiliğinden işaretlenir.',
  ]),
  ChangelogEntry('0.2.4', '2026-12-20', [
    'Yarım bırakılmış film ya da bölüm açılırken "Devam et / Baştan başla" sorulur.',
    'TMDb desteği: sağlayıcı konu bilgisi vermezse film ve dizinin konusu, türü, oyuncuları '
        'TMDb\'den alınır. Anahtarı Ayarlar → Genel bölümünden girersin; şifreli depoda saklanır. '
        'TMDb\'ye yalnızca film/dizi adı ve yıl gönderilir. Ad tam eşleşmezse bilgi gösterilmez.',
  ]),
  ChangelogEntry('0.2.3', '2026-12-20', [
    'Film ve dizilerde konu, tür, oyuncular, yönetmen, yıl ve puan gösterilir '
        '(sağlayıcı bilgi veriyorsa). Dizi bölümlerinin kendi özeti de görünür.',
    'Kaldığın yerden devam: film ve dizi bölümleri yarım bırakılınca aynı yerden açılır. '
        'Kenar çubuğunda "Devam edenler" listesi var.',
    'Uyku zamanlayıcısı: oynatıcıdaki ay simgesinden 15–120 dakika seçilir, süre dolunca yayın duraklatılır.',
    'Kategori gizleme: kenar çubuğunda kategoriye (ya da ülke adına) uzun bas; Windows\'ta sağ tık. '
        'Geri getirmek için Ayarlar → Genel → Gizli kategoriler.',
    'Favorileri sürükleyerek sıralama (Favoriler satırındaki ok simgesi).',
  ]),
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
