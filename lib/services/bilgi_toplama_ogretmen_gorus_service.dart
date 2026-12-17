import 'bireysel_bilgi_toplama_service.dart';
import 'bireysel_rehberlik_service.dart';
import 'ogretmen_gorus_google_service.dart';
import 'ogretmen_gorus_esitleme.dart';
import '../models/mesajlasma.dart';

/// Ortak form modülünün fotoğraflı öğretmen görüşü şablonunu yürütür.
/// Fotoğraf aktarımı için mevcut Apps Script adaptörü ve mevcut toplantı kaydı kullanılır.
class BilgiToplamaOgretmenGorusService {
  /// Ad eşleşmesi hatırlatma tahminidir, yanıtlayan hesabı doğrulamaz.
  static ({Set<String> tekil, Set<String> belirsiz}) hatirlatmaEslesmesi(
    Iterable<MesajKisi> ogretmenler,
    Iterable<Map<String, dynamic>> yanitlar,
  ) {
    String ad(String s) => s
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .toLowerCase();
    final adlar = yanitlar
        .map((y) => ad('${y['ogretmen'] ?? ''}'))
        .where((s) => s.isNotEmpty)
        .toSet();
    final gruplar = <String, Set<String>>{};
    for (final k in ogretmenler) {
      final anahtar = ad(k.ad);
      if (k.tur == MesajKisiTuru.ogretmen && adlar.contains(anahtar)) {
        (gruplar[anahtar] ??= {}).add(k.kisiId);
      }
    }
    return (
      tekil: {
        for (final g in gruplar.values)
          if (g.length == 1) g.single,
      },
      belirsiz: {
        for (final g in gruplar.values)
          if (g.length > 1) ...g,
      },
    );
  }

  static Set<String> yanitlayanOgretmenIdleri(
    Iterable<MesajKisi> ogretmenler,
    Iterable<Map<String, dynamic>> yanitlar,
  ) => hatirlatmaEslesmesi(ogretmenler, yanitlar).tekil;

  BilgiToplamaOgretmenGorusService({
    required this.formlar,
    required this.kaynak,
    required this.baglam,
    required this.atamaId,
    required this.toplantiId,
    required this.google,
    this.hassasOnay = false,
  });
  final BireyselBilgiToplamaService formlar;
  final BireyselRehberlikService kaynak;
  final BireyselRehberlikBaglami baglam;
  final int atamaId, toplantiId;
  final bool hassasOnay;
  final OgretmenGorusGoogleService google;
  static final _aktif = <String>{};
  GorusSayilari? sayilar;
  String? sonEsitleme;

  Future<void> _kontrol({bool yazma = false}) async {
    final b = await formlar.hazirla();
    if (b.okulId != baglam.okulId ||
        b.profilId != baglam.ogretmenProfilId ||
        b.yil != baglam.egitimOgretimYili) {
      throw StateError(
        'Formun okul, öğretmen veya eğitim yılı kapsamı değişti.',
      );
    }
    await kaynak.ogretmenGorusDurumu(
      baglam,
      atamaId,
      toplantiId,
      yazma: yazma,
      hassasOnay: hassasOnay,
    );
  }

  Future<void> baglantiyiHazirla() async {
    await _kontrol();
    final b = await formlar.hazirla();
    google.baglantiyiKullan(await formlar.silmeBaglantisi(b));
    await _kontrol();
  }

  Future<Map<String, dynamic>> hazirla(
    String token,
    String hesap,
    Map<String, dynamic> istek,
  ) async {
    await _kontrol(yazma: true);
    await google.kontrol(token);
    final kayit = await kaynak.ogretmenGorusIstegiKaydet(
      baglam,
      atamaId,
      toplantiId,
      hesap: hesap,
      istek: istek,
      hassasOnay: hassasOnay,
    );
    final sabitIstek = Map<String, dynamic>.from(kayit['istek'] as Map);
    // Kısıtlı yanıtlayıcı erişimi hazır olmayan taslakta fotoğraf gönderilmez.
    final googleIstegi = {
      ...sabitIstek,
      'ogrenciler': [
        for (final o in sabitIstek['ogrenciler'] as List)
          Map<String, dynamic>.from(o as Map)..remove('foto'),
      ],
    };
    final sonuc = await google.olustur(token, googleIstegi);
    await _sonucKaydet(hesap, '${sabitIstek['requestId']}', sonuc);
    return sonuc;
  }

  Future<void> _sonucKaydet(
    String hesap,
    String requestId,
    Map<String, dynamic> sonuc,
  ) async {
    await _kontrol(yazma: true);
    await kaynak.ogretmenGorusSonucKaydet(
      baglam,
      atamaId,
      toplantiId,
      requestId: requestId,
      hesap: hesap,
      sonuc: sonuc,
      hassasOnay: hassasOnay,
    );
  }

  Future<Map> _kaydiDogrula(
    String requestId,
    String formId, {
    String? hesap,
  }) async {
    final durum = await kaynak.ogretmenGorusDurumu(
      baglam,
      atamaId,
      toplantiId,
      hassasOnay: hassasOnay,
    );
    final kayit = durum['form'] as Map?;
    if (kayit == null ||
        (kayit['istek'] as Map?)?['requestId'] != requestId ||
        (kayit['sonuc'] as Map?)?['formId'] != formId ||
        (hesap != null && kayit['hesap'] != hesap)) {
      throw StateError(
        'Form, toplantı veya Google hesabı eşleşmiyor. İşlem durduruldu.',
      );
    }
    return kayit;
  }

  Future<List<String>> yayinaErisimiDogrula(
    String token,
    String hesap,
    String requestId,
    String formId,
  ) async {
    await _kontrol(yazma: true);
    await _kaydiDogrula(requestId, formId, hesap: hesap);
    return google.erisimiDogrula(token, requestId, formId);
  }

  Future<Map<String, dynamic>> yayinaHazirla(
    String token,
    String hesap,
    String requestId,
    String formId,
    List<String> onayliAlicilar,
  ) async {
    await _kontrol(yazma: true);
    await _kaydiDogrula(requestId, formId, hesap: hesap);
    final kayit =
        (await kaynak.ogretmenGorusDurumu(
              baglam,
              atamaId,
              toplantiId,
              hassasOnay: hassasOnay,
            ))['form']
            as Map;
    if ((kayit['yonetim'] as Map?)?['acik'] == false ||
        (kayit['yonetim'] as Map?)?['arsiv'] == true) {
      throw StateError('Önce formun yanıt alımını açın.');
    }
    final sonuc = await google.yayinla(
      token,
      requestId,
      formId,
      onayliAlicilar,
    );
    // Adaptörün kontrolüne ek olarak mesajlaşma geçidinde de zorunlu doğrulama.
    if (sonuc['published'] != true || sonuc['acceptingResponses'] != true) {
      throw StateError('Form yayımlanmadı; mesajlaşma açılmadı.');
    }
    OgretmenGorusGoogleService.baglanti('${sonuc['responderUrl']}');
    await _sonucKaydet(hesap, requestId, sonuc);
    return sonuc;
  }

  Future<List<Map<String, dynamic>>> yanitlar(
    String token,
    String requestId,
    String formId,
  ) async {
    if (!_aktif.add(formId)) {
      throw StateError('Bu formun yanıtları zaten güncelleniyor.');
    }
    try {
      return await _esitle(token, requestId, formId);
    } finally {
      _aktif.remove(formId);
    }
  }

  Future<List<Map<String, dynamic>>> _esitle(
    String token,
    String requestId,
    String formId,
  ) async {
    await _kontrol();
    final onceki = await _kaydiDogrula(requestId, formId);
    final yanitlar = await google.yanitlar(token, requestId, formId);
    await _kontrol();
    await kaynak.ogretmenGorusYonet(
      baglam,
      atamaId,
      toplantiId,
      requestId: requestId,
      formId: formId,
      hassasOnay: hassasOnay,
      yanitlar: yanitlar,
    );
    final kayit =
        (await kaynak.ogretmenGorusDurumu(
              baglam,
              atamaId,
              toplantiId,
              hassasOnay: hassasOnay,
            ))['form']
            as Map;
    sayilar = gorusSayilari(
      (onceki['yanitlar'] as List? ?? []).cast<Map>(),
      (kayit['yanitlar'] as List).cast<Map>(),
    );
    sonEsitleme = kayit['sonEsitleme'] as String?;
    return (kayit['yanitlar'] as List)
        .map((y) => Map<String, dynamic>.from(y as Map))
        .toList();
  }

  Future<void> durumAyarla(
    String token,
    String requestId,
    String formId,
    String islem, {
    List<String> onayliAlicilar = const [],
  }) async {
    await _kontrol(yazma: true);
    await _kaydiDogrula(requestId, formId);
    if (islem == 'Tamamla' || islem == 'Arşivle') {
      await yanitlar(token, requestId, formId);
    }
    if (islem == 'Aç') {
      await google.yayinla(token, requestId, formId, onayliAlicilar);
    } else if (islem == 'Kapat') {
      await google.yanitAliminiAyarla(token, formId, false);
    }
    await _kontrol(yazma: true);
    await kaynak.ogretmenGorusYonet(
      baglam,
      atamaId,
      toplantiId,
      requestId: requestId,
      formId: formId,
      hassasOnay: hassasOnay,
      islem: islem,
    );
    if (islem == 'Kapat') {
      // Son yanıtları alırken hata olsa da Google'daki kapalı durum korunur.
      try {
        await yanitlar(token, requestId, formId);
      } catch (_) {
        throw StateError(
          'Form kapatıldı. Son yanıtlar alınamadı. Yenile ile tekrar deneyin.',
        );
      }
    }
  }

  Future<List<String>> yanitlariSil(
    String token,
    String requestId,
    String formId,
    Set<String> secilenler, {
    bool Function()? devamEt,
  }) async {
    await _kontrol(yazma: true);
    await _kaydiDogrula(requestId, formId);
    final durum = await kaynak.ogretmenGorusDurumu(
      baglam,
      atamaId,
      toplantiId,
      hassasOnay: hassasOnay,
    );
    final eski = ((durum['form'] as Map)['yanitlar'] as List? ?? [])
        .cast<Map>();
    if (secilenler.isEmpty ||
        !secilenler.every((id) => eski.any((y) => y['responseId'] == id))) {
      throw StateError('Silinecek yanıtları yeniden seçin.');
    }
    final hatalar = <String>[];
    for (final id in secilenler) {
      if (devamEt != null && !devamEt()) {
        hatalar.add('İşlem durduruldu; kalan yanıtlar korundu.');
        break;
      }
      try {
        await _kontrol(yazma: true);
        await google.yanitSil(
          token,
          requestId,
          formId,
          Map<String, dynamic>.from(
            eski.singleWhere((y) => y['responseId'] == id),
          ),
          devamEt: devamEt,
          hedefKontrol: () async {
            await _kontrol(yazma: true);
            await _kaydiDogrula(requestId, formId);
          },
        );
        await _kontrol(yazma: true);
        await kaynak.ogretmenGorusYonet(
          baglam,
          atamaId,
          toplantiId,
          requestId: requestId,
          formId: formId,
          hassasOnay: hassasOnay,
          silinenId: id,
        );
      } catch (_) {
        hatalar.add(
          'Yanıt $id silinemedi. Yerel kayıt korundu; yeniden deneyin.',
        );
      }
    }
    return hatalar;
  }
}
