import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/services/bireysel_yillik_plan_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  const yil = '2026-2027';

  setUp(() async {
    databaseFactory = WindowsMemoryFactory();
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    db = await LocalDatabase.instance.database;
    await db.insert('OgretmenProfil', {
      'AdSoyad': 'Sentetik öğretmen',
      'Brans': 'Matematik',
      'OkulAdi': 'Test',
      'EgitimOgretimYili': yil,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('Ders', {
      'DersAdi': 'Matematik',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('SinifSube', {
      'SinifKodu': '9/A',
      'SinifSeviyesi': 9,
      'EgitimOgretimYili': yil,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'SiraNo': 1});
    await db.insert('DersProgrami', {
      'DersId': 1,
      'SinifSubeId': 1,
      'DersSaatiId': 1,
      'Gun': 'Pazartesi',
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': yil,
      'OlusturmaTarihi': 'test',
    });
  });
  tearDown(LocalDatabase.instance.close);

  BireyselYillikPlanOnIzleme aday(
    String etiket,
    String konu, {
    bool tarihVar = true,
  }) {
    final bas = tarihVar ? '2026-12-14' : null;
    final son = tarihVar ? '2026-12-18' : null;
    return BireyselYillikPlanOnIzleme(
      dosyaAdi: 'test.xlsx',
      dosyaTuru: 'xlsx',
      baslikSatiri: 1,
      tespitEdilenDersAdi: 'Matematik',
      tespitEdilenSinifSeviyesi: 9,
      hatalar: [],
      kayitlar: [
        BireyselYillikPlanDetayAdayi(
          satirNo: 2,
          haftaNo: 13,
          ay: 'Aralık',
          tarihAraligi: etiket,
          baslangicTarihi: bas,
          bitisTarihi: son,
          saat: '',
          konu: konu,
          unite: '',
          kazanim: konu,
          kazanimAciklamasi: '',
          ogrenmeBirimi: '',
          icerikCercevesi: '',
          ogrenmeCiktisi: '',
          surecBilesenleri: '',
          yontemTeknik: '',
          aracGerec: '',
          degerlendirme: '',
        ),
      ],
      calismaTakvimi: [
        BireyselCalismaTakvimiAdayi(
          haftaNo: 13,
          ay: 'Aralık',
          tarihAraligi: etiket,
          baslangicTarihi: bas,
          bitisTarihi: son,
          kayitTuru: 'DersHaftasi',
          calismaVarMi: true,
          aciklama: '',
          ozelGunAciklamasi: '',
        ),
      ],
    );
  }

  Future<YillikPlanAktarimEslestirmesi> bak(BireyselYillikPlanOnIzleme p) =>
      BireyselYillikPlanService.kayitEslestirmesiniOnizle(
        dersId: 1,
        sinifSeviyesi: 9,
        ogretmenProfilId: 1,
        egitimOgretimYili: yil,
        kayitlar: p.kayitlar,
      );

  Future<int> kaydet(
    BireyselYillikPlanOnIzleme p, [
    YillikPlanAktarimEslestirmesi? eslesme,
  ]) => BireyselYillikPlanService.kaydet(
    dersId: 1,
    sinifSeviyesi: 9,
    ogretmenProfilId: 1,
    egitimOgretimYili: yil,
    onIzleme: p,
    mevcutKayitlariKoru: true,
    beklenenEslesme: eslesme,
  );

  test(
    'Tire değişikliği aynı satırı günceller; takvim ve alt satır korunur',
    () async {
      await kaydet(aday('14-18 Aralık', 'İlk konu'));
      final ilk = (await db.query('YillikPlanDetay')).single;
      final id = ilk['YillikPlanDetayId'];
      await db.insert('YillikPlanDetay', {
        'YillikPlanId': ilk['YillikPlanId'],
        'HaftaNo': 13,
        'BaslangicTarihi': '2026-12-19',
        'BitisTarihi': '2026-12-20',
        'Konu': 'Meşru ayrı satır',
        'OlusturmaTarihi': 'test',
      });
      final duzeltilen = aday('14 – 18 Aralık', 'Düzeltilen konu');
      final eslesme = await bak(duzeltilen);
      expect(eslesme.satirIdleri, [id]);
      await kaydet(duzeltilen, eslesme);
      final sonraki = await db.query(
        'YillikPlanDetay',
        orderBy: 'YillikPlanDetayId',
      );
      expect(sonraki.map((s) => s['Konu']), [
        'Düzeltilen konu',
        'Meşru ayrı satır',
      ]);
      expect(sonraki.first['YillikPlanDetayId'], id);
      expect(await db.query('CalismaTakvimiDetay'), hasLength(1));
      await kaydet(duzeltilen, await bak(duzeltilen));
      expect(
        await db.query('YillikPlanDetay', orderBy: 'YillikPlanDetayId'),
        sonraki,
      );
    },
  );

  test(
    'Belirsiz çoklu eşleşme veya eksik tarihte önceki satırlar korunur',
    () async {
      await kaydet(aday('', 'Tarihsiz konu', tarihVar: false));
      final onceki = await db.query('YillikPlanDetay');
      expect(onceki.single['BaslangicTarihi'], isNull);
      await expectLater(
        bak(aday('', 'Farklı konu', tarihVar: false)),
        throwsStateError,
      );
      expect(await db.query('YillikPlanDetay'), onceki);
      await db.update('YillikPlanDetay', {
        'BaslangicTarihi': '2026-12-14',
        'BitisTarihi': '2026-12-18',
      });
      await db.insert('YillikPlanDetay', {
        ...Map<String, Object?>.from((await db.query('YillikPlanDetay')).single)
          ..remove('YillikPlanDetayId'),
        'Konu': 'Korunacak diğer satır',
      });
      final iki = await db.query('YillikPlanDetay');
      await expectLater(
        kaydet(aday('14-18 Aralık', 'Gelen konu')),
        throwsA(anything),
      );
      expect(await db.query('YillikPlanDetay'), iki);
    },
  );

  test('Önizlemeden sonraki öğretmen düzenlemesi ezilmez', () async {
    await kaydet(aday('14-18 Aralık', 'Önceki konu'));
    final gelen = aday('14 – 18 Aralık', 'Gelen konu');
    final eslesme = await bak(gelen);
    await db.update('YillikPlanDetay', {'Konu': 'Öğretmenin son düzenlemesi'});
    await expectLater(kaydet(gelen, eslesme), throwsA(anything));
    expect(
      (await db.query('YillikPlanDetay')).single['Konu'],
      'Öğretmenin son düzenlemesi',
    );
  });
}
