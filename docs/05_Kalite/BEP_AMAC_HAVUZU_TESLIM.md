# BEP Amaç ve Kazanım Havuzu — yerel uygulama

Tarih: 16 Aralık 2026. Çalışma kökü: `C:\OkulYonetim`.
Dayanak: `master`, `c441564`. Kullanıcı bu teslim kapsamının commit/push edilmesini YAZ ile onayladı; güncel gönderim durumu Git geçmişinden doğrulanır.

## Kapsam ve kullanım

BEP Planları → İşlemler → Amaç ve Kazanım Havuzu.

- Amaç ekleme, düzenleme, kaydetmeden önce kopyalama, arama; ders, sınıf seviyesi ve destek düzeyi filtreleri.
- Pasife alma ve pasif kayıtları göstererek yeniden düzenleme/etkinleştirme. Kayıt silinmez.
- Bir uzun amaca birden fazla kısa amaç; her kısa amaçta ayrı destek, ölçüt, yöntem, materyal ve değerlendirme.
- Yıllık plandan yalnız gerçek `Kazanim` veya `OgrenmeCiktisi` metinleri alınır. Konu başlığı kazanım sayılmaz; belirsiz sınıf seviyesi atlanır ve kaynak bulunamazsa kullanıcıya bildirilir.
- Yıllık plan kazanımından yoğun, kısmi ve bağımsız destek düzeylerinde üç genel, düzenlenebilir öneri hazırlanır. Bu işlem öğrenciye düzey atamaz. Uzun amaç kaynaktaki kazanımdan başlatılır; ölçüt üretilmez. Yöntem, materyal ve değerlendirme yalnız kaynakta varsa getirilir.
- Öğretmen öneriyi inceleyip kaydeder. Eksik ölçüt/yöntem/materyal/değerlendirme bulunan amaç öğretmen onaylı yapılamaz. Bu onay resmî BEP geliştirme birimi onayı değildir.
- Hazır şablon, mevcut BEP'ten kişisel bilgi içermeyen genel amaç ve manuel kaynak bilgisi girilebilir. Mevcut öğrenci taslakları otomatik taranıp havuza aktarılmaz; önceki sihirbaz taslaklarında henüz uzun/kısa amaç verisi bulunmuyor.
- Öğrenciye özel otomatik plan üretimi, Word/PDF ve arşiv yönetimi bu aşamada eklenmedi.

## Kaynaklar ve başlangıç içeriği

Paylaşılan MEB yol haritasının 10–14. sayfalarındaki performans → uzun/kısa amaç → yöntem/materyal yaklaşımı ve 13–14. sayfalardaki gözlenebilir, ölçülebilir amaç ilkeleri incelendi. Excel şablonunun `III-Eğitim Planı` sayfasındaki alanlar ve DOCX'teki eğitim planı tabloları karşılaştırıldı. Eski `.doc` dosyası yardımcı metin olarak incelendi; görsel sayfa düzeni doğrulanmadı. Referans belgeler değiştirilmedi; örnek kurum/öğrenci bilgileri uygulamaya taşınmadı.

Paylaşılan dosyalar kılavuz ve boş BEP şablonlarıdır; aşağıdaki dersler için doğrulanmış yıllık plan kazanımı sağlamaz. Gerçek kullanıcı veritabanı başlangıç içerik üretmek amacıyla açılmadı/değiştirilmedi. Bu nedenle uygulamaya gömülü başlangıç kayıtları:

| Ders | Kaydedilen hazır amaç |
| --- | ---: |
| 9. sınıf Bilgisayarlı Tasarım Uygulamaları | 0 |
| 9. sınıf Programlama Temelleri | 0 |
| 10. sınıf Nesne Tabanlı Programlama | 0 |
| 11. sınıf Mobil Uygulamalar | 0 |
| 12. sınıf Dijital Tasarım | 0 |

Uygulamada öğretmenin kendi kayıtlı yıllık planı seçildiğinde kazanım başına üç öneri hazırlanabilir; yalnız öğretmen kaydederse havuza girer. Bunlar doğrulanmış resmî BEP amaçları diye etiketlenmez. Başka branşlarda da aynı mekanizma kullanılır.

## Eşleştirme ve ortak sistemler

`BepAmacService` ekran kodundan bağımsızdır. Türkçe karakter, büyük/küçük harf ve boşluk normalizasyonunda mevcut `importNormalize` kullanılır. Önce ders/sınıf/destek kapsamı daraltılır; kaynak kimliği, kazanım metni, sonra konu eşleşmesi sıralanır. Değişmiş kazanım aynı kaynak satırı kimliğiyle kesin eşleştirilmez. Kesin eşleşme yalnız öğretmen onaylı amaçlarda; konu eşleşmesi ve onaysız kayıtlar öğretmen kararı bekleyen önerilerdir. Pasif/örnek amaçlar eşleştirmeye girmez. Değerlendirilmemiş kazanıma düzey atanmaz; eşleşmeme kullanıcıya gösterilir.

Import için `ImportTanimi`, `OrtakImportScreen`, `OrtakImportService` kullanıldı. Mevcut cihaz/Belgelerim/Drive kaynak seçimi, kolon eşleştirme, önizleme, satır hataları, seçim ve onay akışı korundu. Her satır bir kısa amaçtır; aynı uzun amacın satırları birlikte kaydedilir. Mükerrer/çelişkili kayıtlar bildirilir. Toplu aktarım transaction içindedir ve eski kayıtların üzerine yazmaz. İçe aktarılan öğretmen onayı otomatik devralınmaz; kayıt öneri olur. Örnek kayıt örnek kalır.

Export için `BelgeDisariAktarService.excelOlustur/kaydet` kullanıldı; görünen aktif amaçlar aynı kolonlarla XLSX olarak çıkar. Yeni bağımlılık veya ikinci dosya okuma/aktarma altyapısı eklenmedi. Drive'ın gerçek hesap bağlantısıyla canlı test yapılmadı.

## Veri güvenliği

SQLite 34 → 35: `BepAmac` ve `BepKisaAmac` tabloları eklenir. Mevcut tablolar boşaltılmaz ve `BepPlanTaslak` değiştirilmez. Açılıştaki mevcut doğrulanmış geri dönüş yedeği mekanizması korunur. Yedek manifesti 35'e yükseltildi; eski yedeklere boş havuz tabloları ekleyen uyumluluk ve yanlış eski sürüm etiketi denetimi eklendi. Yeni tablolar mevcut bakım/sıfırlama envanterine tanıtıldı; gerçek veride sıfırlama çalıştırılmadı.

Havuz öğretmen ve okul kapsamında tutulur; ders yazımlarında güncel öğretmen programı ve bireysel mod doğrulanır. Genel havuzda öğrenci veya sağlık sütunu yoktur. Kaynak kazanım metni ve amaç verisi anlık kopyadır; `anlikKopya()` kaynak/sürüm ve tüm kısa amaçları sonraki plan oluşturma aşamasına taşır. Yıllık plan/havuz değişiklikleri eski BEP taslaklarına otomatik uygulanmaz. Ücretli API veya dış yapay zekâ servisi yoktur.

## Değişen kaynaklar

Yeni: `lib/database/bep_amac_semasi.dart`, `lib/models/bep_amac.dart`, `lib/services/bep_amac_service.dart`, `lib/screens/bep_amac_havuzu_screen.dart`, `test/bep_amac_havuzu_test.dart`.

Bağlantı/uyumluluk: `lib/database/local_database.dart`, `lib/screens/bep_planlari_screen.dart`, `lib/services/bireysel_bakim_service.dart`, `lib/services/bireysel_sifirlama_service.dart`, `test/bireysel_bakim_test.dart`, `test/ders_uygulama_service_test.dart`, `test/support/eski_yedek_fixture.dart`.

Önceden oluşmuş platform/Gradle dosyaları ve kullanıcının referans PDF'si bu değişiklik kapsamına alınmadı.

## Doğrulama ve kalanlar

Yeni havuzun 12 testinin tamamı geçti: kayıt/düzenleme, çoklu kısa amaç, mükerrer/eski sürüm denetimi, anlık kopya, yıllık plan kaynak değişimi, üç destek düzeyindeki öneriler, Türkçe eşleştirme ve yanlış ders/sınıfı dışlama, değerlendirilmemiş kazanım, örnek/pasif kayıt, eksik onay alanları, atomik import, Excel export/okuma, bozuk dosya, öğretmen/okul/mod kapsamı, yedek/geri yükleme, gerçek v34 → v35 dosya geçişi ve yeniden açılış, 320 px/büyük yazı/koyu tema ve gerçek form/eşleştirme akışı kapsandı. Testler gerçek öğrenci verisi kullanmaz.

Etkilenen dokuz kaynak/test dosyasının hedefli Flutter analizinde **No issues found** sonucu alındı. `git diff --check` hata vermedi. Testler Flutter 3.47.7 / Dart 3.13.5 ile komut satırından yürütüldü.

Seçilmiş mevcut regresyonlarda **110 geçti, 11 başarısız**: BEP, ders uygulama servisi, bakım, sıfırlama, yıllık plan seçimi/belge önerisi ve ortak import grupları çalıştırıldı. Bakım panelindeki bir başarısızlık bu geliştirmeden önce de görülmüştü. Sıfırlama grubundaki 10 başarısızlık şema/envanter uyuşmazlığıyla ilişkilidir; `SeflikYillikFaaliyet` tablosunun envanterde bulunmaması hem değişiklik öncesi kaynakta hem güncel kaynakta görülür. Bu kapsam dışı hatalar giderilmedi ve tüm regresyonlar temiz diye raporlanmadı. Değişiklik öncesi ayrı kopyada başlatılan bakım/sıfırlama testleri yükleme aşamasını tamamlayamadı; bu ikinci çalıştırma başarı kanıtı sayılmadı.

Gerçek cihaz/debug oturumu ve Flutter MCP bu oturumda erişilebilir değildi. Hot Reload, canlı ekran görsel karşılaştırması, APK, Word/PDF çıktısı ve gerçek Google Drive hesabı testi yapılmadı. Gerçek kullanıcı verileriyle migration/geri yükleme çalıştırılmadı; doğrulamalar geçici SQLite dosyalarında ve bellek içi test verilerinde yapıldı. Testler sırasında otomatik onay incelemesi bir kez kullanım sınırı nedeniyle çalışamadı; kullanıcı devam talebinden sonraki izinli deneme çalıştı ve yukarıdaki regresyon sonuçları alındı.

Sonraki kapsam: 05 Otomatik BEP Planı Oluşturma. Bu aşamadaki veri modeli, eşleştirme ve anlık kopya API'si bunun için kullanılabilir.
