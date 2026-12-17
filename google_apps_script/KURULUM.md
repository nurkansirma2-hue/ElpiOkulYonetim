# Google Forms yanıt silme bağlantısı

## 21 Kasım 2026 — Proje Ödevleri için doğrudan yanıt kimliği

Kaynak kod ve canlı dağıtım durumu aşağıda ayrı belirtilmiştir.

- Proje Ödevleri → Yanıtlar listesi `okulYanitlariOku(formId)` ile okunur.
  Liste ve silme aynı `FormResponse.getId()` değerini kullanır. İlk seçilen satır
  silinir; ikinci bir seçim listesi açılmaz. Eski REST kimlikleri dönüştürülmez.
- Okuma sonucu `okul-yanitlar/v2`, silme sonucu `okul-yanit-sil/v2` protokolündedir.
  Kaynak sürümü `native-response-2026-11-20` olarak doğrulanır. Salt okunur
  kurulum kontrolündeki `nativeImplementation` ve `capabilities` bunu ayrıca bildirir.
- Mevcut `okulYanitSil` işlevinin üçüncü parametresi, listede okunan hedefin anlık
  görüntüsüdür. Betik kimliği ve içeriği yeniden denetler; değişen hedefi silmez.
  Eski iki parametreli çağrılar korunur; diğer modüller kendiliğinden değiştirilmez.
- Silme sonrasında yokluk aynı kaynaktan bağımsız okunur. SQLite temizliği ayrıca
  REST tam liste + ilgili REST kimliğine GET 404 kanıtıyla yapılır. Native kimlikle
  REST sorgusu yapılmaz. REST 200, yetki/ağ hatası veya eksik listede ham kayıt korunur.
- Tercih onayları ve yerel düzeltmeler mevcut Tercih Kontrolü bölümünde korunur.
  Öğrenci ana/ek bilgileri, mevcut onaylar ve eski yedekler dönüştürülmez.
- Tam liste güvenlik sınırı 5000 yanıt ve 5 milyon JSON karakteri'dır; parçalı sonuç başarı sayılmaz.
  Proje formunun metin/liste cevapları desteklenir; desteklenmeyen cevap türünde
  sessiz atlama veya tahmini eşleme yapılmaz.
- Canlı kullanım için mevcut API dağıtımı aynı kimlik korunarak bu `Code.gs`
  sürümüne bir kez güncellenmeli ve Flutter'ın yeni kodu çalıştırılmalıdır.
  Eski dağıtımı tekrar tekrar denemek bu protokolü eklemez. Yeni paket, SQLite
  şeması, OAuth kapsamı veya Cloud proje değişikliği gerekmez.
- Manifestteki `MYSELF` erişimi değiştirilmedi. Bu çalışma çok kullanıcılı hazır
  olduğu iddiası taşımaz. Gerçek hesapta dağıtım ve ayrı test formunda silme ayrıca
  yetkilendirilip doğrulanmadan üretimde çalıştığı söylenemez.

### Canlı dağıtım — 21 Kasım 2026, 12:07 (Europe/Istanbul)

- Kullanıcının ayrı canlı dağıtım onayıyla mevcut betiğin `Kod.gs` dosyası,
  bu klasördeki `Code.gs` içeriğiyle güncellendi; aktarılan metnin eşitliği denetlendi.
- Mevcut API dağıtımı **8 → 9 numaralı sürüm** olarak güncellendi.
  Google arayüzünde “Dağıtım başarıyla güncellendi” sonucu görüldü.
- Dağıtım kimliği değişmedi:
  `AKfycbzqt5tBBAmgmHmmpPjWVxc7cNqpQF2YtcnXS9GDHSp6BJ5Rs21OUkhJsxOVNFp7jpRf`.
- `OgretmenGorus.gs`, manifest, OAuth kapsamları ve `MYSELF` erişimi değiştirilmedi.
- Bu doğrulama kod aktarımı ve sürüm yayımlama sonucunu kapsar. Yayımlanmış
  API'ye uygulamadan salt okunur çağrı ve telefondan uçtan uca silme henüz
  doğrulanmadı; gerçek öğrenci yanıtı silinmedi.
- Telefonda güncel uygulamadan **Yanıtları Getir** ile liste yeniden okunmalıdır.
  Toplu Sil, doğrudan yanıt listesi başarıyla doğrulanınca etkinleşir.

Bu klasördeki `Code.gs` ve `appsscript.json`, Flutter uygulamasındaki
**Google Forms ve uygulamadan sil** işlemi içindir. SQL/API veya paket değişikliği yoktur.

## 22 Ekim 2026 kurulum durumu

- Google hesabında **Okul Yönetim - Google Yanıt Silme** projesi oluşturuldu.
- Kullanıcı onayıyla `809052042804` / `okulyonetim-512219` Cloud projesine bağlandı.
- Apps Script API etkinleştirildi; mevcut Forms kapsamlarına `auth/forms` eklendi.
- **Çalıştırılabilir API** olarak, **Yalnızca ben** erişimiyle sürüm 1 dağıtıldı.
- Dağıtım kimliği:
  `AKfycbzqt5tBBAmgmHmmpPjWVxc7cNqpQF2YtcnXS9GDHSp6BJ5Rs21OUkhJsxOVNFp7jpRf`
- Üretimde kullanılan `BireyselBilgiToplamaService.instance` bu kimliği varsayılan
  olarak kullanır. Kaydedilmiş profil ayarı önceliklidir; derlemede
  `GOOGLE_FORMS_DELETE_DEPLOYMENT_ID` ile varsayılan değiştirilebilir.
- `okulYanitSilKurulumKontrol` Google editöründe başarıyla çalıştı; hiçbir yanıt silinmedi.
- Telefon üzerinden OAuth/Apps Script API çağrısı ve gerçek silme testi henüz yapılmadı.
  Android Studio'da uygulamayı durdurup yeniden çalıştırın; yalnız hot reload yeterli değildir.
  Form sahibi hesapla Google iznini verip yalnız seçilmiş deneme yanıtını silerek doğrulayın.

[Google'daki betik projesi](https://script.google.com/home/projects/1gkiBMjOdyGqh0fr0qDsofUMxjOnckZXZtlk0YAi42co7a48bLz38qC5-/edit)

## Hesap kurulumu

### 23 Ekim 2026 — düzeltme bağlantısı

- Mevcut API dağıtımı aynı kimlikle sürüm 2 olarak güncellendi; erişim yine yalnız hesap sahibidir.
- `okulYanitDuzenlemeBaglantisi(formId, responseId)` yalnız verilen yanıtın Google düzenleme bağlantısını döndürür.
- Çağrı sırasında formun yanıt düzenlemesi açılır. Kapalı veya silinmiş yanıt için bağlantı verilmez.
- Flutter, yanıt/öğrenci eşleşmesini ve dönüşteki form/yanıt kimliğini doğrular.
- Yanıttan **Öğrenciye düzeltme bağlantısı gönder** seçilir; mevcut mesajlaşma ekranı yalnız o öğrencinin kayıtlı telefonuyla açılır.
- WhatsApp/SMS gönderimini öğretmen mesajlaşma ekranında onaylar. Bu kurulum sırasında mesaj gönderilmedi.
- Öğrenci Google'daki aynı yanıtını değiştirir. **Yanıtları getir** sonrasında uygulamada yalnız en güncel sürüm görünür; önceki sürüm geçmişte korunur.
- Öğrenci ana ve ek bilgileri yeni yanıt tekrar onaylandığında güncellenir. Yanıt Google'dan silindikten sonra eski bağlantı kullanılamaz.
- Yeni OAuth kapsamı veya veritabanı şeması gerekmez. Gerçek telefondan uçtan uca gönderim/düzeltme testi kullanıcı tarafından yapılmalıdır.

1. Formların sahibi Google hesabıyla [Apps Script](https://script.google.com/home) açılır.
2. Yeni projeye `Code.gs` içeriği eklenir. Proje Ayarları'ndan manifest görünür yapılıp
   `appsscript.json` içeriği kaydedilir. Erişim `MYSELF` olarak kalır; web uygulaması açılmaz.
3. **Proje Ayarları → Google Cloud Platform Projesi → Projeyi değiştir** ile
   Flutter'ın Web/Android OAuth istemcilerinin mevcut Cloud projesine bağlanır.
   Mevcut istemci kimliğinin proje numarası `809052042804`'tür.
   Bu projede **Google Apps Script API** etkinleştirilir. Mevcut OAuth istemcileri değiştirilmez.
   Google, varsayılan Apps Script projesine geri dönülemeyeceğini ve önceki
   betik yetkilendirmelerinin iptal edileceğini bildirir. İlişkilendirme için kullanıcı onayı gerekir.
4. Mevcut OAuth izin ekranına `https://www.googleapis.com/auth/forms` kapsamı eklenir.
   Hesap test modundaysa form sahibi mevcut test kullanıcıları arasında bulunmalıdır.
5. **Dağıt → Yeni dağıtım → API yürütülebilir** seçilir. Erişim yalnız hesap sahibidir.
   Oluşan **Dağıtım kimliği** alınır; betik kimliği veya web uygulaması URL'si kullanılmaz.
6. Yeni hesap için farklı dağıtım kullanılacaksa form detayındaki **Google’dan silme ayarı**
   bölümüne dağıtım kimliği kaydedilir. Kurulmuş mevcut hesapta varsayılan kimlik hazırdır.
   Bu ayar okul ve öğretmen profiline bağlıdır; token saklanmaz.
7. Telefonda form sahibi hesap seçilir ve Google Forms izni kullanıcı tarafından verilir.
   Aynı Cloud projesi ve tüm betik OAuth kapsamları zorunludur.

## İşleyiş ve doğrulama

- Kullanıcı tek yanıt için kalıcı Google silmesini onaylar.
- Uygulama sahiplik, yıl ve ön izleme güncelliğini ağ isteğinden önce denetler.
- Betik yalnız verilen form ve kesin yanıt kimliğiyle çalışır. Benzer ad/okul numarasıyla silmez.
- Betik yanıtın artık bulunmadığını doğrular. Uygulama ayrıca Forms API üzerinden
  forma erişimi ve yanıt için HTTP 404 sonucunu kontrol eder.
- Google silmesi doğrulanmadan yerel yanıt listeden kaldırılmaz.
- Ağ kesilmesi veya Google silmesinden sonra yerel işlem hatası durumunda tekrar denenebilir.
  Betik bulunamayan yanıtı başarı saymaz. Önceden silinmiş yanıtın yeniden
  denenmesinde Flutter, erişilebilir form ve yanıt için HTTP 404 ile yerel işlemi tamamlar.
- Onaylı öğrenci bilgileri ve yerel kayıt geçmişi korunur. Forma bağlı Google E-Tablolar
  kopyaları silinmez; bu, Google'ın `deleteResponse` yönteminin davranışıdır.
- `okulYanitSilKurulumKontrol` hiçbir veriyi değiştirmeden protokolü kontrol etmek içindir.
  Gerçek yanıt silme testi yalnız kullanıcının seçtiği deneme yanıtıyla ve açık onayıyla yapılır.

Hesap ilişkilendirmesi, API dağıtımı ve telefon izni tamamlanmadan canlı entegrasyon
hazır kabul edilmez. Yerel testler Google hesabında canlı silme yapmaz.

## 19 Kasım 2026 — kimlik doğrulaması düzeltmesi (yalnız kaynak kod)

- Önceki kod, `getResponses()` içinde kimlik bulunmayınca silme yapmadan
  `absent:true, deleted:false` döndürebiliyordu. Bu, Forms API'de yanıtın
  bulunmadığını kanıtlamaz. Yeni kod `form.getId()` ve `getResponse(responseId)`
  ile kesin eşleşmeyi doğrular; bulunamayan veya farklı kimlikte silme yapmaz.
  Yanıt kimlikleri dönüştürülmez; ad, sıra, zaman veya öğrenciyle tahmini eşleme yoktur.
- Flutter, yanıt GET isteği HTTP 200 dönerken boş listeyi başarı saymaz.
  Eski betik `deleted:false` döndürür ve API 200 verirse kimlik/dağıtım
  uyuşmazlığı bildirilir; yerel kayıt korunur.
- `okulYanitSilKurulumKontrol` ve başarılı silme sonucu, kaynak sürümünü
  `implementation: exact-response-2026-11-19` alanıyla bildirir. Aynı dağıtım
  kimliği farklı kod sürümlerine işaret edebilir; `devMode:false` yayımlanmış
  sürümü çalıştırır. Editörde kontrolü çalıştırmak dağıtımı doğrulamaz.
- Bu çalışma canlı betiği, dağıtımı veya Google yanıtlarını değiştirmedi.
  Gerçek olayın yanlış form/yanıt kimliğinden mi, eski dağıtımdan mı kaynaklandığı
  canlı salt okunur dağıtım/kimlik kanıtı olmadan kesinleştirilmedi.
  Daha sonraki yetkili kontrolde profil ayarı → derleme varsayılanı sırası,
  kullanılan API dağıtımının bağlı projesi ve sürümü karşılaştırılmalıdır.
  Bu not canlı güncelleme veya gerçek yanıt silme yetkisi vermez.

### Yerel doğrulama sonucu

- `node --test google_apps_script/silme_test.cjs`: 11/11 geçti.
- Silme, yeniden deneme ve veri koruma odaklı Flutter testleri: 19/19 geçti.
- Değişen üç Dart dosyası `dart analyze` ile temiz. `flutter analyze`
  analiz sunucusunda `FormatException: Unexpected end of input` ile kesildi;
  doğrudan Dart analizi başarıyla tamamlandı.
- Dört Flutter test dosyasının tamamı: 86 geçti, 16 başarısız.
  Aynı ortamda değişmemiş `bd02786` kaynağında üç mevcut dosya:
  81 geçti, aynı 16 test başarısız. Başarısız test adları birebir karşılaştırıldı;
  mevcut ekran hataları bu silme düzeltmesinin kapsamına alınmadı.
- Testler Google hesabına bağlanmaz; HTTP taklitleri ve bellek veritabanı kullanır.

## Kaynaklar

- [Apps Script API yürütme koşulları](https://developers.google.com/apps-script/api/how-tos/execute)
- [Dağıtım kimliği ve scripts.run sözleşmesi](https://developers.google.com/apps-script/api/reference/rest/v1/scripts/run)
- [Form.deleteResponse](https://developers.google.com/apps-script/reference/forms/form#deleteResponse(String))


## Öğretmen görüşü yayımlamadan önce erişim kontrolü

GGL-02 sürümünde Apps Script için Drive v3 gelişmiş hizmeti ve seçili dosya
kapsamı (`drive.file`) gerekir. Depoya yazılması canlı dağıtımı güncellemez.
Dağıtım ayrıca güncellendiğinde, form sahibi Google Form düzenleyicisinde
genel erişimi **Kısıtlı** yapmalı ve yalnız ilgili öğretmenlerin Google
hesaplarını **yanıtlayıcı** olarak tek tek eklemelidir. Grup, alan adı, herkese
açık veya başka dosya paylaşımı kabul edilmez. Uygulama doğrulanan adresleri
gösterir; liste değişirse yayımlamayı durdurur. İzin eksikse veya eski dağıtım
yanıt veriyorsa mesajlaşma açılmaz. Uygulama Google paylaşım izinlerini
kendiliğinden değiştirmez ve yeni taslaklara öğrenci fotoğrafı yüklemez.
Mevcut form ve yanıtlar topluca değiştirilmez.

Dayanak: [Google Forms yanıtlayıcı erişimi](https://developers.google.com/workspace/forms/api/guides/publish-form).
