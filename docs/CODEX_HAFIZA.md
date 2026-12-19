# Okul Yönetim çalışma hafızası

Son güncelleme 17 Aralık 2026. Bu özet, yeni bir bilgisayarda çalışmaya devam etmek için hazırlanmıştır. Güncel durumu proje dosyaları ve Git geçmişiyle doğrula.

## Paylaşılan kararlar ve tamamlanan işler

- Ana dal `master`. Son kontrolde yerel HEAD ve GitHub aynı kayıttaydı (`3c9d376`).
- `bb28ef1` ile Flutter MCP çalışma standardı eklendi. Flutter görevlerinde kullanıcıdan ayrıca MCP komutu beklenmez. Her bilgisayarda araç erişimi ve debug bağlantısı ayrı doğrulanır.
- `3c9d376` ile BEP planı oluşturma sihirbazı ve ders bazlı SQLite taslakları eklendi. Bu kayıt, tüm BEP akışlarının test edildiği anlamına gelmez.

## Yerel çalışma ve doğrulama

15 Aralık kontrolünde 22 Dart dosyasındaki temizlik henüz GitHub’a gönderilmemişti. Yıllık plan içe aktarımında ekran kapandıktan sonra pencere açılması önlendi. Kullanılmayan kodlar ve Bilgi Toplama ekranındaki gereksiz özet sorguları kaldırıldı. Başka bilgisayarda bu değişikliklerin bulunup bulunmadığını kontrol et.

- Temizlik sonrası Flutter analizi (`lib` ve `test`) ve değişen dosyaların MCP analizi temizdi. Hedefli 29 test geçti.
- Geniş çalıştırmada 152 test geçti, 36 başarısızlık kaydedildi. Bazı testler tamamlanmadı. Bazı hatalar temizlik öncesi kopyada da görüldü. Disk alanı yetersizliği tam karşılaştırmayı engelledi.
- Debug bağlantısı olmadığı için canlı ekran kontrolü ve Hot Reload yapılmadı. Son BEP kaydından sonra bu sonuçlar yeniden doğrulanmadı.

## Açık işler

1. Regresyon incelemesinde önce boş disk alanını kontrol et. Aynı sürüm ve koşullarda küçük test gruplarıyla başla. Yedek sürümü beklentilerini, mesajlaşma ve ders uygulama ekranı hatalarını ayrı değerlendir.
2. Debug oturumu varsa yıllık plan dosyası okunurken ekrandan çıkışı ve normal sütun seçimini doğrula.
3. Temizlik için gönderim istendiğinde yalnızca onaylanan dosyaları ayır. Makineye özgü ayarları ve ilgisiz yerel değişiklikleri dahil etme.

## 16 Aralık — BEP Amaç ve Kazanım Havuzu (YAZ onaylı teslim)

- Klonlama sonrası temel kayıt `c441564`; görev başlangıcında GitHub master ile eşitliği doğrulandı. Kullanıcı bu havuz geliştirmesinin commit/push edilmesini YAZ ile onayladı. Bu not aynı teslim kapsamındadır; başka bilgisayarda kaynakların varlığını güncel Git geçmişiyle doğrula.
- Kullanıcının 04. aşama UYGULA talebiyle amaç havuzu, yönetim ekranı ve kazanım eşleştirme servisi eklendi. Giriş: BEP Planları → İşlemler → Amaç ve Kazanım Havuzu. Ana BEP tasarımı korunarak yalnız menü bağlantısı eklendi.
- SQLite 35, `BepAmac` / `BepKisaAmac`: öğretmen/okul kapsamı, bir uzun amaca çok kısa amaç, ayrı destek/ölçüt/yöntem/materyal/değerlendirme, pasif kayıt, mükerrer ve sürüm denetimi. Önceki BEP taslakları değiştirilmez. Yedek uyumluluğu ve bakım envanteri güncellendi.
- Kaynaklı yıllık plan kazanımından üç düzeyde genel öneri hazırlanır; öğrenci performansı tahmin edilmez, ölçüt uydurulmaz ve kendiliğinden onaylanmaz. Konu başlığı kazanım değildir. Gömülü, kaynaksız branş amaçları eklenmedi. Mevcut BEP kaynak türü manuel, kişisel bilgi içermeyen şablon aktarımını destekler; mevcut sihirbaz taslakları henüz amaç içermez.
- Ortak import ekranı/okuyucusu ve ortak Excel export servisi kullanıldı. İçe aktarılan onaylı içerik yeniden öğretmen onayı bekler; mevcut kayıtlar ezilmez. Örnek amaçlar otomatik eşleştirilmez. Kaynak/sürüm ve kısa amaçlar `anlikKopya()` ile sonraki plan aşamasına sunulur.
- Yeni havuzun 12 testi geçti. Hedefli Flutter analizi temiz. Seçilmiş mevcut regresyon: 110 geçti, 11 başarısız (bakım/sıfırlama). Önceden görülen bakım paneli hatası ve sıfırlama envanterindeki mevcut şeflik tablosu eksikliği ayrı sorunlar; kapsam dışı düzeltme yapılmadı. Değişiklik öncesi ayrı test kopyası yüklemede kaldığından tamamlanmış karşılaştırma sayılmaz.
- Gerçek cihaz/Flutter MCP, Hot Reload, Drive hesabıyla canlı import ve görsel ekran karşılaştırması yapılmadı. Gerçek kullanıcı verileri değiştirilmedi; migration ve geri yükleme testleri geçici SQLite dosyalarında yapıldı. APK oluşturulmadı.
- Ayrıntılı teslim ve dosya listesi: `docs/05_Kalite/BEP_AMAC_HAVUZU_TESLIM.md`.
- Sonraki geliştirme: 05 Otomatik BEP Planı Oluşturma. Bu aşama henüz uygulanmadı; öğrenciye özel üretim, plan düzenleyici, Word/PDF ve arşiv yönetimi ayrıca ele alınacak. YAZ olmadan commit/push yapma.

## 17 Aralık 2026 — 05 Otomatik BEP Planı Oluşturma (YAZ teslimi)

- Kullanıcının 05 aşamasını uygulama ve yarım kalan işi tamamlama talebiyle C:\OkulYonetim içinde geliştirildi. 04 aşaması tabanı 70a75a8; Kullanıcı 05 değişikliklerinin commit/push işlemini YAZ ile onayladı. Bu not aynı teslim kapsamındadır; başka bilgisayarda güncel Git geçmişiyle doğrula.
- Yeni BepOtomatikPlanService, mevcut yıllık kaynak, amaç havuzu ve öğrenciye/dersine özel performans girdilerinden çevrimdışı plan üretir. Kaynak kimliği/metin önceliği, belirsiz aday ve değerlendirilmemiş kazanım denetimleri vardır; tanıdan performans veya eksik ölçüt/tarih üretilmez.
- Liste İşlemler menüsünden çoklu üretim ve sihirbaz son adımından otomatik plan önizlemesi açılır. Kaynak seçimi, destek/amaç/tarih ve temel eksik tamamlama, anlık kopya önizlemesi, atomik toplu taslak kaydı, sürüm kontrolü, mevcut taslağı düzenleme/yeni revizyon ve ayrı öğretmen onayı tamamlandı. Onay resmî birim onayı olarak sunulmaz. Ana BEP liste düzeni korundu.
- SQLite 36, BepOlusturulanPlan tablosunu ekler; mevcut veriler ve girdi taslakları korunur. Eski yedek uyumu ve 36 yedek manifesti var. Üretilmiş planlar eski girdi taslaklarından ayrı bakım modülüdür; hiçbir gerçek kullanıcı verisi sıfırlanmadı veya geri yüklenmedi.
- Yeni 20 test ve önceki BEP/havuzun 25 testi geçti. Ek seçilmiş regresyon 96 geçti/1 başarısız: önceki teslimde de görülen bakım paneli scrollUntilVisible / No element testi. Önceki sıfırlama envanteri bulgusu bu kapsamda giderilmedi.
- Son hedefli CLI analizi 12 kaynak/test dosyasında temiz; git diff --check temiz. Uygulama ve kayıtlı plan önizlemesi arka plandan döndüğünde kapsam tekrar doğrulanır; değişen kapsamda öğrenci içeriği gizlenir.
- Flutter MCP ve bağlı debug oturumu yoktu; CLI doğrulaması kullanıldı. Gerçek cihaz, canlı görsel/widget ağacı, Hot Reload, APK ve gerçek kullanıcı verisinde migration/geri yükleme yapılmadı. Sentetik geçici SQLite dosyasında 35→36 geçiş, doğrulanmış geri dönüş yedeği, yeniden açılış ve ZIP geri yükleme testleri geçti.
- Ayrıntılı teslim, dosyalar ve algoritma: docs/05_Kalite/BEP_OTOMATIK_PLAN_TESLIM.md. Önceki tarihli “05 henüz uygulanmadı” notu bu kayıtla güncellenmiştir. Sonraki aşama 06 kapsamlı plan düzenleyici; Word/PDF ve arşiv yönetimi ayrıca yapılacak. 05 kapsamındaki bu teslim YAZ ile onaylandı; sonraki geliştirmeler için yeni kapsam/onay gerekir.

## 17 Aralık 2026 — 06 Kapsamlı BEP Plan Düzenleyici

- Cloud'da `f44e6fa` tabanında uygulandı. Kullanıcı 06. aşamanın commit ve push işlemini YAZ ile onayladı. Bu not aynı teslim kapsamındadır.
- BEP Planları → ders satırı → Planı düzenle. Birden fazla kayıt varsa revizyon seçilir. Yalnız sihirbaz girdisi bulunan dersler sihirbazda açılır. Kayıtlı planı önizlerken de düzenlemeye geçilebilir.
- Öğretmen performans ve plan bilgilerini, destek düzeyini, tarihleri, uzun ve kısa amaçları, ölçüt, yöntem, materyal ve değerlendirmeyi düzenleyebilir. Kaydetmeden önizleme ve değişikliklerden vazgeçme desteği var. Amaç ve materyal değiştiğinde ilgili doğrulama yenilenir.
- SQLite 36 korundu. Kayıtlı plan kopyası kullanılır. Yıllık kaynak, havuz ve sihirbaz girdileri değiştirilmez. Kayıtta yetki, BEP ataması ve sürüm denetlenir. Onaylı ve arşivlenmiş kayıtlardan yalnız yeni revizyon oluşturulur. Eksik plan onaylanamaz. Öğretmen onayı ayrı adımdır.
- Flutter 3.50.3 CLI ile geçici kopyada önce 45, sonra 54 BEP testi geçti. Altı Dart dosyasının analizinde hata veya uyarı yok. material.dart için dört kullanımdan kaldırma bildirimi var. Test kopyasında SDK uyumu için test_api 0.7.14 ve listen 1.0.1 kullanıldı. Projenin bağımlılık dosyaları değişmedi.
- Flutter MCP ve bağlı debug cihazı yoktu. Canlı cihaz, Hot Reload ve APK kontrolü yapılmadı. Word/PDF ve arşiv yönetimi kapsam dışı kaldı.

## 17 Aralık 2026 — 07 BEP Word ve PDF çıktıları

- BEP Planları'nda seçili öğrenci/ders satırlarından ve kayıtlı plan önizlemesinden Word/PDF aktarılır. Birden çok revizyon varsa seçilir; her plan yeni sayfada başlar. Taslak ve eksikler belgede belirtilir. Bu çıktı resmî MEB formunun birebir kopyası değildir.
- Seçilen planlar dosya seçiminden önce ve sonra güncel öğretmen, sınıf, ders, BEP ataması ve revizyon/sürüm kapsamında doğrulanır. Android önce içeriksiz hedef seçer; dosya yalnız doğrulama sonrası yazılır. SQLite şeması ve mevcut kayıtlar değiştirilmedi.
- 60 Flutter testi geçti; örnek DOCX ve A4 PDF'de Türkçe yazılar ve plan geçişleri doğrulandı. Android dosya seçicisi ve Windows kaydetme diyaloğu gerçek cihazda denenmedi. APK üretilmedi. Ayrıntılar: docs/05_Kalite/BEP_WORD_PDF_TESLIM.md. Arşiv yönetimi bu aşamanın dışında.

## 17 Aralık 2026 — 08 BEP Arşiv Yönetimi

- BEP Planları → Arşiv. Eğitim yılına göre listelenir; öğrenci, okul numarası, ders veya sınıf aranabilir. Kayıtlı plan önizlemesinden seçili revizyon arşive kaldırılabilir veya geri alınabilir. Başka kayıt silinmez ya da değiştirilmez.
- Arşiv öncesi durum ve plan içeriği korunur; geçerli öğretmen onayı arşivden dönünce korunur. Durumu bilinmeyen eski arşiv kaydına onay verilmez. Okul, öğretmen, ders, BEP ataması ve sürüm denetlenir. SQLite şeması ve bağımlılıklar değişmedi.
- 64 BEP Flutter testi geçti; 320 px ekranda geri alma akışı dahil. Gerçek cihaz ve APK testi yapılmadı. Ayrıntılar: docs/05_Kalite/BEP_ARSIV_TESLIM.md.

## 17 Aralık 2026 — Görsel denetim düzeltmeleri

- Dar başlık pilotunda sayfaya özgü İşlemler üstte kalır. Alan yetmezse Bildirimler ve gerekirse Ana Sayfa mevcut genel menüye taşınır. BEP'te kopya plan/atama düğmeleri kaldırıldı; arşiv tarihi Türkçe gün.ay.yıl.
- Raporlar başlığı girişle aynı; rapor işlemleri önde ve aktarım ile öğrenci/veli işleri ayrı. Gömülü Öğrenci İşlemleri davranışı korunur. Mesajlaşma Geçmişi açıklaması dar ekranda daha az yer kaplar.
- Aylık Şeflik ve Öğrenci Görüş Geçmişi ortak sayfa kabına alındı. Aylık form kaydırılabilir, dar ekranda dört çıktı eylemi iki sıra. Veri şeması, gönderim, ihracat ve öğrenci gizlilik akışı değişmedi.
- 24 hedefli test ve üç görsel örnek senaryosu geçti. Geniş kontrolde beş önceden mevcut rapor/liste testi aynı şekilde başarısız; ortak sayfa iskeleti artık geçiyor. Cihaz ve APK testi yapılmadı. Ayrıntılar: docs/05_Kalite/GORSEL_DUZELTMELER_17_ARALIK.md.

## 17–18 Aralık 2026 — Görüş geçmişi PDF açma (YAZ teslimi)

- Sınıf Bazlı Görüşler ve aynı ekranın Öğrenci Bazlı Görüşler görünümünde PDF düğmesi, filtrelenmiş raporu uygulamanın geçici dizinine yazıp mevcut open_file eklentisiyle varsayılan PDF uygulamasına gönderir. Kaydetme diyaloğu kaldırıldı; görüntüleyici bulunamazsa açıklayıcı hata gösterilir.
- Görüşlerin güncellik kontrolü, arka plana geçişte gizlilik kilidi ve işlem sırasında tekrar tıklama engeli korunur. Yeni bağımlılık eklenmedi; veritabanı ve gerçek kullanıcı kayıtları değiştirilmedi.
- Değişen iki Dart dosyasının CLI analizi temiz; dört yeni açma testi ile mevcut rapor ve görsel regresyon testlerinin toplamı 16/16 geçti. Dosyanın tamamının yazılması, PDF MIME türü, eksik görüntüleyici ve değişen veride aktarımı engelleme doğrulandı. git diff --check temiz.
- Flutter MCP erişimi olmadığı için canlı cihaz, Hot Reload ve widget ağacı kontrolü yapılamadı. APK oluşturulmadı. Cihazda varsayılan PDF uygulamasının açılması henüz kullanıcı tarafından doğrulanmadı.
- 18 Aralık YAZ kontrolü: PDF ekranı ve dört yeni testin GitHub master ve yerel a965744 kaydında bulunduğu canlı uzak sorgusuyla doğrulandı; ilgili çalışma dosyaları bu kayıtla aynı. Daha önce geçen 16 test ve temiz analizden sonra ilgili Dart dosyalarında yeni değişiklik yok; kontroller gereksiz tekrarlanmadı. Kullanıcının YAZ onayıyla yalnız bu PDF çalışma notu teslim kapsamına alındı; ilgisiz yerel BEP notları ve dosyaları dahil edilmedi.

## 18 Aralık 2026 — Öğretmen görüşleri raporunda imza konumu

- Cloud'da 69d65c1 tabanında hazırlandı.
- Öğretmen imzası etkinleştirildiğinde yorum altı ve son sayfa tablosu birbirini dışlar. Tabloda yalnız rapora giren görüşlerin öğretmenleri ve dersleri yer alır. Kalabalık listede sütun başlıkları tekrarlanır.
- Geçici Flutter 3.50.3 kopyasında 14 rapor ve PDF açma testi geçti. 320 ve 390 piksel genişliklerde seçim ve PDF kaydı, tek öğrenci ve 45 öğretmen örnekleri doğrulandı. Analizde iki material.dart bilgi bildirimi var. Cihaz ve fiziksel yazıcı denenmedi. Projenin bağımlılık dosyaları değişmedi.

## 19 Aralık — Ders Programım görsel pilotu (UYGULA)

- Kaynak: GitHub master `a273bab`. Onay yalnız Ders Programım ana ekranına aittir.
- Yıl, gün ve ders/görev sayısı tek özette; Program Yapısını Yönet, Ders saati ekle ve Programı yükle üst İşlemler menüsünde. Boş programın doğrudan yükleme düğmesi, tablo gezintisi, mevcut veri bağlantıları ve şeflik rehberi korunur.
- Aynı kurgusal 320 px örneğinde tablo 93 mantıksal piksel yukarı başladı. Hücreler, saatlerin okunabilirliği ve yatay kaydırma korunarak koyu görünüm denetlendi. Taslaktaki bütün günlerin tek bakışta görünümü şematiktir.
- Hedefli 42 test geçti; 4 platform koşullu test atlandı. 320–800 px, normal ve %150 yazı, açık/koyu tema ve gerçek Flutter widget görselleri kullanıldı. Fiziksel cihaz testi ve APK yapılmadı.
- Ayrı Excel içe aktarma ekranında 320 px/%150 yazıda önceden olan taşma yeniden görüldü. Bu ekran onay kapsamı dışında bırakıldı; ayrıca tasarlanmalı.
- Değişiklikler doğrulama kopyasında hazırlanmıştır. Windows çalışma kopyasına uygulanmadı, GitHub'a yazılmadı. YAZ bekleniyor.

## 19 Aralık — Öğrenci listesi ve filtreler (UYGULA)

- Kaynak GitHub master `f4ca8c4`. Yalnız Öğrenci İşlemleri → Öğrenciler liste başlığı, filtreleri ve araç konumu onaylandı.
- Tek başlık, üst İşlemler, geniş sınıf ve şube alanları, arama ve okunur görünüm seçimi. Aktif sayısı mevcut kapsamdan gelir. Liste/Kart/Tablo, sayısal sıra, veli girişi ve rapora geçiş korundu.
- Ortak rapor ekranı liste için seçenekli düzen kullanır. Bağımsız Raporlar, gömülü rapor tasarım/yazdırma ve Form İşlemleri ekran düzenleri değiştirilmedi. Veri tabanı, servis ve kişisel veri değişikliği yoktur.
- 16 liste ekranı testi geçti; geniş doğrulama 58 başarılı, temel sürümde de görülen aynı 5 başarısız Ödev Kontrol/PDF testi. 320–900 px ve %100/%160 açık/koyu widget kontrolleri yapıldı. Flutter 3.50.3 test ortamının geçici bağımlılık çözümü yamaya alınmadı.
- Karşılaştırma taslak ve gerçek Flutter widget çıktılarıyla yapıldı. Windows ve fiziksel telefon testi, APK ve GitHub yazımı yapılmadı. YAZ bekleniyor.

## 19 Aralık — Öğrenci İşlemleri / Form İşlemleri listesi (UYGULA)

- Kaynak GitHub master `de93fbd`. Onay yalnız gömülü Form İşlemleri form listesi ve seçim moduna aittir.
- Tek başlık, kompakt toplam/bekleyen/tamamlanan özeti ve üst İşlemler uygulanır. Durum filtresi ve yenileme üstte, Yeni Form altta kalır. Seçim kipinde Arşive Gönder, Vazgeç ve Sil görünür; öğretmen görüşü kayıtları toplu kapsama alınmaz.
- Seçili kayıt ve mevcut onay adımları korunur. Form oluşturma, ayrıntı, bağımsız form listesi görünümü, Raporlar, Google servisleri, gönderim ve veri tabanı değişmedi.
- 9 hedefli Flutter testi geçti (320–800 px, %100/%160, açık/koyu). Silme ve arşiv onayından vazgeçme kurgusal kayıtlarla kontrol edildi. Geniş regresyonda temel sürümle aynı 25 başarısızlık görüldü. Canlı Google veya fiziksel cihaz testi ve APK yapılmadı.
- Görseller Flutter testinden, veri kurgusaldır. Ayrı doğrulama kopyasında uygulandı; Windows çalışma kopyasına veya GitHub’a yazılmadı. YAZ bekleniyor.

## 19 Aralık — Ana menü / Raporlar (UYGULA)

- Kaynak GitHub master `fd06c4a`. Yalnız ana menüdeki Raporlar ekranının Liste, Tasarım ve Yazdır düzeni onaylandı.
- Sekme ve sınıf alanı ortak; liste ve tasarım ana eylemleri sabit alt alanda. Tasarım bölümleri sade ortak başlıkla açılır. Yazdır ekranında kapsam ve PDF ayrıdır, fotoğraf tercihi aynı kuralla etkinleşir.
- Paylaş ve Yazdır, güncel ön izlemenin aynı PDF baytlarını kullanır. İstem dışı kapsam, şablon, PDF/içe aktarma servisi, veri tabanı veya Öğrenci İşlemleri’ne gömülü ekran değişikliği yoktur.
- 10 hedefli Flutter testi geçti (320–960 px, %100/%160, açık/koyu). PDF, paylaşım/yazdırma ve fotoğraf tercihi kurgusal veriyle doğrulandı. Geniş grupta iki başarısız testin ikisi de temel sürümde görüldü.
- Karşılaştırma gerçek Flutter widget çıktılarından, PDF görüntüleme testte yerel rasterdan. Fiziksel yazıcı/telefon ve APK testi yapılmadı. Windows kopyası veya GitHub güncellenmedi; YAZ bekleniyor.

## 19 Aralık — Ödev Kontrol / Ödevlerim listesi ve filtreler (UYGULA)

- Taban GitHub master `82d7077`. Onay yalnız Ödevlerim listesi ve filtre penceresine ait.
- Tek başlık, görünür arama, durum sayaçları, yıl ve görüntülenen ödev sayısı, Liste/Kart seçimi ve sabit Yeni Ödev eylemi. Filtreler üst İşlemler menüsünde açılır. Sınıfın ders seçenekleri mevcut öğretmen ve eğitim yılı kapsamından gelir; Vazgeç listeyi ve seçimi değiştirmez. Uygula değişen veri filtresini bir kez yükler, durum sekmesini korur; değişmeyen filtre mevcut seçimi bozmaz.
- Ödev tanım ve detay ekranı, onaylı Ders İçi Uygulamalar tablosu, performans hesabı, silme/birleştirme onayları, veritabanı şeması, servisler ve veri kapsamı değiştirilmedi.
- 18 hedefli liste/işlem testi; 320–800 px, açık/koyu, %160 yazı, klavye, filtre iptali ve uygulama. Ayrı sentetik testte Yeni Ödev düğmesi, SQLite kaydı ve aynı kaydın detayına geçiş doğrulandı. Geniş grupta 100 başarılı; kalan 17 başarısız test temel sürümde de vardı. Analizde hata/uyarı yok; mevcut Material içe aktarma bildirimleri var.
- Gerçek Flutter widget görüntüleri 320 px taslakla karşılaştırıldı. Açık görünümde satır ve eylem yerleşimi taslağı izler; koyu ve büyük yazıda seçimler gerekirse alt satıra geçer. Fiziksel telefon, Hot Reload ve APK yok. Windows kopyasına veya GitHub’a yazılmadı; bu kapsam YAZ bekliyor.

## 19 Aralık — Ödev Kontrol / Yeni Ödev formu (UYGULA)

- Taban GitHub master `1a5fd3e`. Onay yalnız yeni ödev oluşturma ekranını ve açık öğrenci seçimi görünümünü kapsar.
- Sınıf, ders, ödev türü ve başlık tek grupta. Öğrenci listesi ve seçili/toplam sayısı hemen altta. Teslim tarihi ve bildirim görünür; açıklama/ek ile dönem/başlangıç alanları açılır bölümlerde. Kaydet sabit alt alandadır; klavye açıkken içerik alanı için gizlenir. Zorunlu başlık, form kaydırılmışken de doğrulanır.
- Ödevi Düzenle görünümü, Ders İçi Uygulamalar tablosu, mevcut kayıt ve bildirim onay kuralları, veri kapsamı ve SQLite şeması değişmedi.
- 7 yeni hedefli Flutter testi geçti: öğrenci seçimi ve sınıf değişimi, boş seçimi engelleme, SQLite kayıt/dosya eki, bildirim ekranına yalnız seçili öğrencilerin aktarılması (mesaj gönderilmedi), teslim tarihi ve 320 px/%160/klavye. Geniş regresyonda 107 başarılı ve temel sürümle aynı 17 başarısızlık. Analizde hata/uyarı yok, Material içe aktarma bilgi bildirimleri var.
- Aynı kurgusal 23 öğrenciyle 320 px açık ve koyu Flutter çıktıları taslakla karşılaştırıldı. Form ve liste düzeni taslağı izler; uzun ders adları dar alanda kısalır ve tam ada araç ipucuyla erişilir. Fiziksel cihaz, canlı dosya seçici, SMS/WhatsApp ve APK test edilmedi. Windows çalışma kopyasına ve GitHub’a yazılmadı; YAZ bekleniyor.
