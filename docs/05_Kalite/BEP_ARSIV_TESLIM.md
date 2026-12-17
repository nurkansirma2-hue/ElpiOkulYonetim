# BEP 08: Arşiv Yönetimi

- BEP Planları ekranındaki **Arşiv** düğmesi seçili eğitim yılının arşivini açar. Arşivde eğitim yılı seçilir ve öğrenci, okul numarası, sınıf veya derse göre aranır.
- Kayıtlı planın önizlemesinde **Arşive kaldır** seçilir. Onay, yalnız o revizyonu etkin listeden çıkarır; planı veya başka revizyonları silmez. Arşivde plan görüntülenebilir, ayrı bir yeni taslağa kopyalanabilir veya **Arşivden çıkar** ile etkin listeye döndürülebilir.
- Arşiv öncesi durum, plan alanlarından ayrı saklanır. Öğretmen onayı alınmış ve hâlâ eksiksiz olan kayıt, arşivden çıktığında önceki durumunu korur. Önceki durumu bilinmeyen eski arşiv kaydı kendiliğinden onaylanmaz. Arşiv kaydından yeni revizyon üretildiğinde yeni kayıt onaylı sayılmaz. Word/PDF çıktısı için önce kayıt arşivden çıkarılır.
- Öğretmenin güncel okul, ders, öğrenci ve BEP ataması kapsamı ile revizyon/sürüm kontrol edilir. Erişim kalkınca eski kayıt korunur ancak gösterilmez. Uygulama arka plana alınınca arşiv görünümü gizlenir, dönüşte kapsam yeniden okunur.
- SQLite 36 değişmedi; yeni tablo, bağımlılık, otomatik silme, otomatik arşivleme veya canlı öğrenci verisi kullanımı yoktur.

## Doğrulama

64 BEP Flutter testi geçti. Eklenen dört kontrol; arşivden dönüşte öğretmen onayı ve revizyonun korunması, farklı öğrenci/eski sürüm/kaldırılan ders erişiminin engellenmesi, eski arşivin onay varsaymaması ve 320 px ekranda arşivden geri alma akışını kapsar. Hedefli Dart analizinde hata veya uyarı yok (mevcut SDK bilgi bildirimleri var). Fiziksel cihaz ve APK testi yapılmadı.
