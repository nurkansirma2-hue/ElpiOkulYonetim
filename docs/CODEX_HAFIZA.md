# Okul Yönetim çalışma hafızası

Son güncelleme 16 Aralık 2026. Bu özet, yeni bir bilgisayarda çalışmaya devam etmek için hazırlanmıştır. Güncel durumu proje dosyaları ve Git geçmişiyle doğrula.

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
