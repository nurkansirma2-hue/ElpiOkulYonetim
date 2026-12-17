# 05 — Otomatik BEP Planı Oluşturma

17 Aralık 2026. Ana proje: `C:\OkulYonetim`. Uygulandı; kullanıcı bu aşamanın commit/push işlemini YAZ ile onayladı. Bu rapor aynı teslim kapsamındadır; gönderim durumu Git geçmişinden doğrulanır. Önceki 04 aşamasının tabanı `70a75a8` kaydıdır.

## Standartlar ve önceki aşamalar

AGENTS.md, CALISMA_STANDARDI, KOMUTLAR, OZ_DENETIM_STANDARDI ve CODEX_HAFIZA ile MIMARI_STANDARDI, VERITABANI_STANDARDI, YETKILENDIRME_STANDARDI, TEST_VE_REGRESYON, KOD_SUNUM_STANDARDI, GITHUB_CODEX_STANDARDI, UI_STANDARDI ve GORSEL_UYGULAMA esas alındı. Mevcut amaç havuzu/import altyapısı korundu; bu aşamada yeni import/export akışı veya dış servis eklenmedi.

İşlem öncesinde BEP listesi/sihirbazı ile amaç havuzunun 25 testi geçti. Son uygulamayla aynı 25 test yeniden geçti. Önceki aşamaların bütün uygulamada sorunsuz olduğu varsayılmadı; bakım/sıfırlama grubunun önceki teslimde belgelenmiş sorunları devam eden ayrı konulardır.

## Kullanım ve geliştirme

BEP Planları ana düzeni korunur. Satırları seçip **İşlemler → Seçilenler için otomatik plan oluştur** yoluyla bir veya çok öğrenci/ders için üretim yapılır. Sihirbazın son adımındaki **Otomatik plan oluştur** aynı servise gider. İlk ekranda üretilecek plan listesi ve sayısı gösterilir; üretim tek başına veritabanına yazmaz.

Önizlemede kaynak yıllık plan seçimi, kazanım başına destek değerlendirmesi, amaç adayının açık seçimi, manuel amaç girişi, performans/müdür eksiklerini tamamlama, materyal uygunluğu doğrulama ve tarih düzeltmeleri vardır. Havuzdan aynı uzun amaca bağlı birden çok kısa amaç taşınır. Manuel giriş temel amaç tamamlama içindir; kapsamlı 06 düzenleyicisi değildir.

Sonuçta kazanım/eşleşme/uzun amaç/kısa amaç/eksik/değerlendirilmemiş sayıları ve plan durumu görülür. Eksik planlar kaydedilebilir; onaylanamaz. Kayıtlı planlar önizleme düğmesinden revizyon seçilerek açılır. Açılan görünüm kaydedilmiş anlık kopyayı gösterir; havuz değişiklikleri görüntülemeyle plana taşınmaz.

Aynı öğrenci/ders/yıl için kayıt varsa önce mevcut planı açma, düzenlenebilir taslağı güncelleme veya yeni revizyon seçimi gerekir; iptal her zaman mümkündür. Onaylı/arşiv kayıtlar içerik güncellemesine kapalıdır. Onay bekleme ve öğretmen onayı ayrı, açık işlemlerdir. Uygulama öğretmen onayını resmî BEP geliştirme birimi onayı veya imza olarak sunmaz. Arşiv durumu veri modelinde korunur; arşiv yönetimi bu aşamanın dışındadır.

## Algoritma ve kullanılan servisler

`BepPlanlariService` öğretmen/okul/yıl ve ders kapsamını, `BepSihirbazService.dogrula` güncel BEP öğrenci atamasını doğrular. Güncel öğrenci kimliği, sınıfı ve okul numarası veritabanından okunur. Her öğrenci/dersin kendi `BepPlanTaslak` performans ve destek girdileri kullanılır; başka öğrencinin performansı kopyalanmaz. Müdür bilgisi `BireyselOkulBilgiService` üzerinden gelir.

Yıllık kaynaklar mevcut öğretmen, ders, sınıf/seviye ve normalleştirilmiş eğitim yılıyla sınırlandırılır. Birden çok uygun yıllık plan varsa öğretmen seçer. Gerçek Kazanim/OgrenmeCiktisi satırları hafta ve detay sırasıyla işlenir; yalnız konu başlığı kazanıma dönüştürülmez. Tarihler yalnız doğrulanabilen YYYY-MM-DD başlangıç/bitiş değerlerinden alınır; eksik tarih, tatil veya başarı ölçütü üretilmez. Kaynak detaylarının tamamı da anlık kopyaya alınır.

`BepAmacService.eslestir` aynı ders/seviye ve kazanım için çalışır. Öncelik öğretmen onaylı kaynak kimliği, ardından öğretmen onaylı kazanım metnidir. En yüksek öncelikte birden çok aday varsa otomatik seçim yapılmaz. Konu eşleşmeleri öneridir; öğretmenin açık seçimi gerekir. Örnek/pasif amaçlar otomatik alınmaz. Kısa amaçlar kazanıma özel destek düzeyiyle filtrelenir. Destek değerlendirilmediyse amaç uydurulmaz; eksik işaretlenir. Tanıdan performans çıkarılmaz.

`BepOtomatikPlanService` çevrimdışı ve deterministik üretir. Kaynak, havuz veya mevcut kayıt önizlemeden sonra değişirse kayıt durur ve yeniden üretim istenir. Toplu kayıt tek transaction içindedir; son satırdaki hata ilk satırları da geri alır. Kayıtlar revizyon ve iyimser sürüm kontrolüyle korunur. Kaydedilmiş taslağı açarken öğretmen düzeltmeleri taşınır; kaynak kazanım metni değişmişse eski amaç seçimi sessizce uygulanmaz.

## Veri sürekliliği

SQLite **35 → 36** veri koruyan geçişle yalnız `BepOlusturulanPlan` tablosunu ekler. Mevcut öğrenci, girdi taslağı, yıllık plan ve amaç havuzu boşaltılmaz. Açılıştaki doğrulanmış geri dönüş yedeği mekanizması korunur. Yeni tabloda öğretmen/okul/öğrenci kayıt/ders/yıl, revizyon, durum, JSON anlık kopya, sürüm ve zaman alanları bulunur. Öğrenci/ders/revizyon benzersizliği ve referans bütünlüğü veritabanında da denetlenir.

Yedek manifesti 36'dır. 35 ve daha eski desteklenen paketlerde yeni tablo boş eklenerek uyumluluk sağlanır; eski sürüm etiketiyle yeni tablo taşıyan paket reddedilir. Oluşturulan planlar bakım envanterinde **ayrı** modüldür; yalnız eski girdi taslaklarını seçmek onaylı planları kapsamaz. Gerçek veride sıfırlama veya geri yükleme çalıştırılmadı. Kurumsal SQL Server verisi değiştirilmedi.

## Örnek sonuç

Sentetik testte 10. sınıf Türk Dili, “Şiirin temasını belirler.” kazanımı ve kısmi destek değerlendirmesiyle “Şiiri yorumlar.” uzun amacı altında yalnız kısmi destekli “Temayı söyler.” kısa amacı seçildi. Ölçüt havuzdaki “3 gözlemin 2’sinde”; yöntem soru-cevap, materyal şiir metni, değerlendirme gözlem ve tarihler yıllık plandaki 14–18 Eylül 2026 oldu. Bir kazanım, bir eşleşme, bir uzun ve bir kısa amaç; performans/müdür/materyal kontrolü tamamlandığında eksik yok, durum **Taslak**. Bu örnek gerçek öğrenci verisi değildir.

## Dosyalar

Tam kaynaklar proje içinde gerçek uzantılarıyla teslim edilmiştir:

- Yeni: `lib/database/bep_plan_semasi.dart`, `lib/models/bep_otomatik_plan.dart`, `lib/services/bep_otomatik_plan_service.dart`, `lib/screens/bep_otomatik_plan_screen.dart`, `test/bep_otomatik_plan_test.dart`.
- Bağlantı ve uyumluluk: `lib/database/local_database.dart`, `lib/screens/bep_planlari_screen.dart`, `lib/screens/bep_sihirbaz_screen.dart`, `lib/services/bep_planlari_service.dart`, `lib/services/bep_amac_service.dart`, `lib/services/bireysel_bakim_service.dart`, `lib/services/bireysel_sifirlama_service.dart`.
- Eski yedek/migration test uyarlamaları: `test/bep_amac_havuzu_test.dart`, `test/bireysel_bakim_test.dart`, `test/ders_uygulama_service_test.dart`, `test/support/eski_yedek_fixture.dart`.
- Bu rapor ve `docs/CODEX_HAFIZA.md`.

## Doğrulama

Yeni otomatik plan grubunda **20 test geçti**. Önceki BEP listesi/sihirbazı ve amaç havuzunda **25 test geçti**. Kapsanan durumlar: deterministik kesin eşleşme ve öncelik, birden çok aday, eksik/bilinmeyen destek, yanlış derse kaynak taşımama, konu önerisinin açık seçimi, manuel çoklu kısa amaç, iki öğrenci/iki derste dört ayrı plan, öğrenciye özgü performans, kaynak değişikliği, atomik toplu geri alma, mükerrer işlem kararı, sürüm çatışması, onaylı içerik koruması, yeni revizyon, tarihler/ölçüt/materyal eksikleri, yeniden açılan taslak, 35 → 36 dosya geçişi ve geri dönüş yedeği, yeniden açılış, 35 ZIP uyumu, 36 yedek/geri yükleme, 320 px açık/koyu tema, kaydedilmiş önizleme ve açık öğretmen onayı.

Etkilenen 12 kaynak/test dosyasının son hedefli CLI analizinde **No issues found** alındı. `git diff --check` hata vermedi. Kaynaklara ait tam dosyalar yukarıdaki proje yollarındadır; kullanıcının önceden bulunan platform/Gradle dosyaları ve referans PDF'si bu teslim kapsamına alınmadı.

Seçilen ek regresyonlarda **96 geçti, 1 başarısız**. Bakım, ders uygulamaları, yıllık plan seçimi, yıllık belge önerisi ve ortak import çalıştırıldı. Başarısız test: `bireysel_bakim_test.dart` içindeki “Yönetim paneli önce modül seçtirir, sıfırlamadan önce yedek önerir”; `scrollUntilVisible` sırasında `Bad state: No element`. Aynı test önceki aşama raporunda da başarısızdır. Bu çalışma o bakım ekranını değiştirmedi. Kapsam dışı hata düzeltilmedi; bütün uygulama regresyonu temiz kabul edilmez. Önceki rapordaki sıfırlama envanteri sorunu için bu aşamada yeni başarı iddiası yoktur.

Flutter/Dart MCP araçları bu oturumda erişilebilir değildi. CLI analizi/testleri kullanıldı. Gerçek debug oturumu, Hot Reload, canlı widget ağacı, gerçek cihaz, gerçek kullanıcı verisinde migration/geri yükleme veya manuel görsel kabul testi yapılmadı. APK oluşturulmadı. Word/PDF ve MEB şablon görünümü bu aşamanın dışındadır. Veritabanı testleri sentetik bellek içi ve geçici SQLite dosyalarındadır.

Sonraki geliştirme: **06 kapsamlı BEP planı düzenleme**; ardından şablon çıktıları ve arşiv yönetimi. Önceki bakım/sıfırlama bulguları ayrı düzeltme kapsamıdır.
