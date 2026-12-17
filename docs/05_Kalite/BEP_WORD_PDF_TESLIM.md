# BEP 07 — Word ve PDF

## Kullanım

- BEP Planları listesinden öğrenci/ders satırları seçilir; Word veya PDF düğmesi kullanılır. Birden çok kayıt varsa her satır için revizyon seçilir. Kayıtlı planı olmayan bir satır toplu çıktıyı durdurur.
- Kayıtlı planı önizlerken Word/PDF düğmeleri yalnız kaydedilmiş revizyonu aktarır. Kaydedilmemiş düzenleme veya önizleme içeriği aktarılmaz.
- Çıktılar düzenlenebilir DOCX ve A4 PDF'dir. İkisi aynı kayıtlı içerikten oluşur; her plan yeni sayfadan başlar. Eksikler açıkça belirtilir. Bu çıktı, resmî MEB formunun birebir kopyası veya resmî kurul onayı değildir.
- Dosya adı öğrenci bilgisi içermez. Dosya şifresizdir ve özel öğrenci bilgisi içerebilir; uygun saklama konumunu seçin. Dosya yalnız isteğe bağlı kaydedilir; otomatik paylaşım veya arşivleme yoktur.

## Güvenlik ve kapsam

- Kaydetmeden önce aktif okul/öğretmen, sınıf kaydı ve BEP ataması, ders kapsamı, plan kimliği, revizyon, sürüm ve durum kontrol edilir. Dosya seçimi dönüşünde kontrol tekrar edilir.
- Android'de dosya seçiciye önce yalnız dosya adı/biçimi gider. Dosyanın içeriği ikinci kontrolden önce yazılmaz. Android köprüsü yalnız o seçimle edinilen hedefi bir kez kullanır. Windows/Linux/macOS'ta ikinci kontrolden sonra seçilen dosya yolu yazılır. Diğer platformlarda aktarım açılmaz.
- Öğrenci veritabanı, yıllık plan, amaç havuzu, revizyon ve arşiv değiştirilmez. Yeni bağımlılık, şema değişikliği, gerçek öğrenci verisi veya ağ hizmeti yoktur.

## Doğrulama

- Üç BEP test dosyasında 60 test geçti. Yeni testler aktarımda revizyon değişikliği ve kaldırılan BEP atamasını, Word içeriğini ve PDF üretimini denetler.
- Yapay iki planla ayrıca DOCX XML ve PDF metni karşılaştırıldı: Türkçe karakterler, özel karakterler, ayrı plan başlangıçları ve uzun metnin devamı doğrulandı. Üç PDF sayfasında metin sınırları A4 içinde kaldı.
- Hedefli Dart analizinde hata/uyarı yok; mevcut Material SDK bildirimleri var. Android dosya seçicisi gerçek cihazda ve Windows kaydetme diyaloğu bu ortamda denenmedi. APK üretilmedi.
