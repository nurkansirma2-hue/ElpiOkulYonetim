# Okul Yönetim çalışma hafızası

Son güncelleme 15 Aralık 2026. Bu özet, yeni bir bilgisayarda çalışmaya devam etmek için hazırlanmıştır. Güncel durumu proje dosyaları ve Git geçmişiyle doğrula.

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
