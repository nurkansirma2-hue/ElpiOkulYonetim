import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/database/ders_uygulama_kontrol_gecisi.dart';
import 'package:elpi_okul_yonetim/database/ders_uygulama_semasi.dart';
import 'package:elpi_okul_yonetim/core/calisma_modu.dart';
import 'package:elpi_okul_yonetim/models/odev_kontrol.dart';
import 'package:elpi_okul_yonetim/models/ders_uygulama.dart';
import 'package:elpi_okul_yonetim/services/bireysel_odev_kontrol_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_liste_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_profil_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_bakim_service.dart';
import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late BireyselListeOturumu o;
  late int gid, k1, u1, u2;
  setUp(() async {
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    db = await LocalDatabase.instance.database;
    await BireyselProfilService.kaydet(
      adSoyad: 'Öğretmen',
      brans: 'Ders',
      okulAdi: 'Okul',
      okulKisaAdi: 'O',
      egitimOgretimYili: '2026-2027',
      donem: 1,
      meslekPaketiAktif: false,
    );
    await db.insert('Ders', {
      'DersId': 1,
      'DersAdi': 'Ders',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'DersSaatiId': 1, 'SiraNo': 1});
    await db.insert('SinifSube', {
      'SinifSubeId': 1,
      'SinifKodu': '10-D',
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersProgrami', {
      'SinifSubeId': 1,
      'DersId': 1,
      'DersSaatiId': 1,
      'Gun': 'Pazartesi',
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    for (final id in [1, 2]) {
      await db.insert('Ogrenci', {
        'OgrenciId': id,
        'OkulNo': '$id',
        'Ad': 'Öğrenci',
        'Soyad': '$id',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': id,
        'SinifSubeId': 1,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
    }
    o = await BireyselOdevKontrolService.hazirla();
    gid = await BireyselOdevKontrolService.gorevOlustur(
      o,
      sinifSubeId: 1,
      dersId: 1,
      gorevTuru: OdevGorevTuru.rutinKontrol,
      dersUygulamalari: true,
      baslik: 'Ders Uygulamaları',
      baslangicTarihi: DateTime(2026, 9, 1),
      ogrenciIdleri: [1, 2],
      kontrolBaslat: true,
    );
    k1 = (await BireyselOdevKontrolService.kontroller(
      o,
      gid,
    )).single.odevKontrolId;
    u1 = await DersUygulamaIslemleri.uygulamaKaydet(o, gid, 'Değişkenler');
    u2 = await DersUygulamaIslemleri.uygulamaKaydet(o, gid, 'Veri Girişi');
  });
  tearDown(LocalDatabase.instance.close);

  test('kontrol yeniden adlandırma yalnız açıklamayı değiştirir ve kapsamı korur', () async {
    final kid = await DersUygulamaIslemleri.kontrolOlustur(o,gid,u1,
      kontrolTarihi:DateTime(2026,9,2),aciklama:'Eski ad');
    await DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o,gid,u1,kid,
      [UygulamaSonucGirdisi(1,u1,OdevKontrolDurumu.yapti)]);
    final once = await db.query('OdevUygulamaKontrolSonuc');
    await expectLater(DersUygulamaIslemleri.kontrolYenidenAdlandir(o,gid,u2,kid,'Yanlış'),throwsException);
    await expectLater(DersUygulamaIslemleri.kontrolYenidenAdlandir(o,gid,u1,kid,'   '),throwsException);
    final yeni = await DersUygulamaIslemleri.kontrolYenidenAdlandir(o,gid,u1,kid,'  Yeni ad  ');
    expect(yeni.aciklama,'Yeni ad');
    expect(yeni.odevKontrolId,kid);
    expect(yeni.kontrolTarihi,DateTime(2026,9,2));
    expect(await db.query('OdevUygulamaKontrolSonuc'),once);
    await DersUygulamaIslemleri.uygulamaAktifligi(o,gid,u1,false);
    await expectLater(DersUygulamaIslemleri.kontrolYenidenAdlandir(o,gid,u1,kid,'Pasif'),throwsException);
  });

  for (final eski in [32, 33]) {
  test('V$eski sınıf kayıtları v36 geçişinde ve geri dönüş yedeğinde korunur', () async {
    await db.execute('DROP TABLE BepPlanTaslak');
    if (eski == 32) {
      // Windows SQLite eski sürümlerinde DROP COLUMN yok. Yalnız bellek içi test şeması.
      await db.execute('PRAGMA foreign_keys=OFF');
      await db.execute('''CREATE TABLE EskiKayit (
        OgrenciSinifKayitId INTEGER PRIMARY KEY AUTOINCREMENT,
        OgrenciId INTEGER NOT NULL REFERENCES Ogrenci(OgrenciId) ON DELETE RESTRICT,
        SinifSubeId INTEGER NOT NULL REFERENCES SinifSube(SinifSubeId) ON DELETE RESTRICT,
        EgitimOgretimYili TEXT NOT NULL, Aktif INTEGER NOT NULL DEFAULT 1,
        OlusturmaTarihi TEXT NOT NULL, GuncellemeTarihi TEXT,
        UNIQUE(OgrenciId,SinifSubeId,EgitimOgretimYili))''');
      await db.execute('''INSERT INTO EskiKayit SELECT OgrenciSinifKayitId,OgrenciId,
        SinifSubeId,EgitimOgretimYili,Aktif,OlusturmaTarihi,GuncellemeTarihi FROM OgrenciSinifKayit''');
      await db.execute('DROP TABLE OgrenciSinifKayit');
      await db.execute('ALTER TABLE EskiKayit RENAME TO OgrenciSinifKayit');
      await db.execute('PRAGMA foreign_keys=ON');
    } else {
      await db.update('OgrenciSinifKayit', {'BepMi': 1});
    }
    await db.execute('PRAGMA user_version=$eski');
    final once = await db.query('OgrenciSinifKayit');
    expect(once, isNotEmpty);
    final alan = await Directory.systemTemp.createTemp('v32_bep_');
    addTearDown(() async {
      await LocalDatabase.instance.close();
      await alan.delete(recursive: true);
    });
    await db.execute('VACUUM INTO ?', ['${alan.path}/okul_yonetim_bireysel.db']);
    await LocalDatabase.instance.close();
    databaseFactory = _GecisDosyaFactory(alan.path);
    db = await LocalDatabase.instance.database;
    expect(Sqflite.firstIntValue(await db.rawQuery('PRAGMA user_version')), 36);
    expect(await db.query('OgrenciSinifKayit'), [for (final r in once) {...r, 'BepMi': eski == 32 ? 0 : 1}]);
    expect(await db.query('BepPlanTaslak'), isEmpty);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    final dosya = alan.listSync().singleWhere((f) => f.path.contains('v36-oncesi'));
    final yedek = WindowsMemoryDatabase(dosyaYolu: dosya.path);
    try {
      expect(await yedek.getVersion(), eski);
      expect(await yedek.query('OgrenciSinifKayit'), once);
    } finally {
      await yedek.close();
    }
  });
  }

  for (final bozuk in [false,true]) {
    test('gerçek dosyada v31 açılış ve geri dönüş yedeği, bozuk=$bozuk', () async {
      await DersUygulamaIslemleri.sonuclariKaydet(o,k1,
        [UygulamaSonucGirdisi(1,u1,OdevKontrolDurumu.yapti)]);
      final once = await db.query('OdevUygulamaSonuc');
      // Yalnız testteki boş V32 tablolarını kaldırıp gerçek V31 dosyası üretir.
      await db.execute('DROP TABLE BepPlanTaslak');
      await db.execute('DROP TABLE OdevUygulamaKontrolSonuc');
      await db.execute('DROP TABLE OdevUygulamaKontrol');
      await db.execute('PRAGMA user_version=31');
      if (bozuk) {
        await db.execute('PRAGMA foreign_keys=OFF');
        await db.update('OdevUygulamaSonuc',{'UygulamaId':999});
        await db.execute('PRAGMA foreign_keys=ON');
      }
      final alan = await Directory.systemTemp.createTemp('v31_acilis_');
      addTearDown(() async {
        await LocalDatabase.instance.close();
        await alan.delete(recursive:true);
      });
      final hedef = '${alan.path}/okul_yonetim_bireysel.db';
      await db.execute('VACUUM INTO ?', [hedef]);
      await LocalDatabase.instance.close();
      databaseFactory = _GecisDosyaFactory(alan.path);
      if (bozuk) {
        await expectLater(LocalDatabase.instance.database,throwsException);
        final korunmus = WindowsMemoryDatabase(dosyaYolu:hedef);
        try {
          expect(await korunmus.getVersion(),31);
          expect(await korunmus.query('OdevUygulamaSonuc'),hasLength(1));
        } finally { await korunmus.close(); }
      } else {
        db = await LocalDatabase.instance.database;
        expect(Sqflite.firstIntValue(await db.rawQuery('PRAGMA user_version')),36);
        expect(await db.query('OdevUygulamaSonuc'),once);
        expect((await DersUygulamaIslemleri.kontroller(o,gid,u1)),hasLength(1));
        expect((await DersUygulamaIslemleri.uygulamaGecmisi(o,gid)).single.puan,10);
        expect(await db.rawQuery('PRAGMA foreign_key_check'),isEmpty);
        final yedekDosya = alan.listSync().whereType<File>().singleWhere((f)=>f.path.contains('v36-oncesi'));
        final yedek = WindowsMemoryDatabase(dosyaYolu:yedekDosya.path);
        try {
          expect(await yedek.getVersion(),31);
          expect(await yedek.query('OdevUygulamaSonuc'),once);
        } finally { await yedek.close(); }
      }
    });
  }

  test('yükseltme yedeği ayrı dosyada açılır ve kaynak kayıtlar değişmez', () async {
    final alan = await Directory.systemTemp.createTemp('v32_yedek_');
    addTearDown(() => alan.delete(recursive:true));
    final once = await db.query('OdevKontrol');
    final hedef = '${alan.path}/geri-donus.db';
    await DersUygulamaKontrolGecisi.yedekle(db,hedef,
      yedegiAc:(p) async => WindowsMemoryDatabase(dosyaYolu:p));
    await DersUygulamaKontrolGecisi.uygula(db);
    final yedek = WindowsMemoryDatabase(dosyaYolu:hedef);
    try {
      expect(await yedek.query('OdevKontrol'),once);
      expect(await db.query('OdevKontrol'),once);
      expect(await yedek.rawQuery('PRAGMA foreign_key_check'),isEmpty);
      expect((await yedek.rawQuery('PRAGMA integrity_check')).single.values.single,'ok');
    } finally { await yedek.close(); }
    await expectLater(DersUygulamaKontrolGecisi.yedekle(db,hedef,
      yedegiAc:(p) async => WindowsMemoryDatabase(dosyaYolu:p)),throwsStateError);
    expect(await db.query('OdevKontrol'),once);
  });

  test('uygulama kontrolü başka uygulama, öğrenci ve ödeve bağlanamaz', () async {
    final kid = await DersUygulamaIslemleri.kontrolOlustur(o, gid, u1,
      kontrolTarihi: DateTime(2026,9,2), aciklama: 'Yalnız değişkenler');
    await expectLater(DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o, gid, u2, kid,
      [UygulamaSonucGirdisi(1,u2,OdevKontrolDurumu.yapti)]), throwsException);
    await expectLater(DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o, gid, u1, kid,
      [UygulamaSonucGirdisi(1,u2,OdevKontrolDurumu.yapti)]), throwsException);
    await expectLater(db.insert('OdevUygulamaKontrolSonuc', {
      'UygulamaKontrolId':kid, 'OdevId':gid, 'OgrenciId':999,
      'Durum':'Yapti','GuncellemeTarihi':'test'}), throwsStateError);
    await expectLater(db.update('OdevUygulamaKontrol', {'UygulamaId':u2},
      where:'UygulamaKontrolId=?',whereArgs:[kid]), throwsStateError);
    final diger = await BireyselOdevKontrolService.gorevOlustur(o,
      sinifSubeId:1,dersId:1,gorevTuru:OdevGorevTuru.rutinKontrol,
      dersUygulamalari:true,baslik:'Başka ödev',baslangicTarihi:DateTime(2026,9,1),
      ogrenciIdleri:[1],kontrolBaslat:false);
    await expectLater(db.insert('OdevUygulamaKontrol', {
      'UygulamaId':u1,'OdevId':diger,'KontrolTarihi':'2026-09-02',
      'SiraNo':1,'OlusturmaTarihi':'test'}), throwsStateError);
    await expectLater(db.insert('OdevUygulamaKontrolSonuc', {
      'UygulamaKontrolId':kid,'OdevId':diger,'OgrenciId':1,
      'Durum':'Yapti','GuncellemeTarihi':'test'}), throwsStateError);
    expect(await db.query('OdevUygulamaKontrolSonuc'),isEmpty);
    expect(await db.rawQuery('PRAGMA foreign_key_check'),isEmpty);
  });

  test('uygulama başına sıra, tam kontrol sonucu ve silme kapsamı ayrıdır', () async {
    final a = await DersUygulamaIslemleri.kontrolOlustur(o,gid,u1,
      kontrolTarihi:DateTime(2026,9,2),aciklama:'A');
    final b = await DersUygulamaIslemleri.kontrolOlustur(o,gid,u2,
      kontrolTarihi:DateTime(2026,9,2),aciklama:'B');
    final c = await DersUygulamaIslemleri.kontrolOlustur(o,gid,u1,
      kontrolTarihi:DateTime(2026,9,3),aciklama:'C');
    expect((await DersUygulamaIslemleri.kontroller(o,gid,u1)).map((k)=>k.aciklama),['C','A']);
    expect((await DersUygulamaIslemleri.kontroller(o,gid,u2)).single.siraNo,1);
    await DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o,gid,u1,a,
      [UygulamaSonucGirdisi(1,u1,OdevKontrolDurumu.manuel,notDegeri:7,yapilan:2.5,adet:5)]);
    await DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o,gid,u2,b,
      [UygulamaSonucGirdisi(1,u2,OdevKontrolDurumu.gelmedi)]);
    expect(await DersUygulamaIslemleri.uygulamaGecmisi(o,gid,uygulamaId:u1,kontrolId:c),isEmpty);
    expect((await DersUygulamaIslemleri.uygulamaGecmisi(o,gid,guncel:true))
      .where((s)=>s.uygulamaId==u1),isEmpty);
    expect((await DersUygulamaIslemleri.uygulamaGecmisi(o,gid,uygulamaId:u1,kontrolId:a)).single.yapilan,2.5);
    await expectLater(db.update('OdevUygulamaKontrolSonuc',{'UygulamaKontrolId':b},
      where:'UygulamaKontrolId=?',whereArgs:[a]),throwsStateError);
    await expectLater(DersUygulamaIslemleri.kontrolSil(o,gid,u2,a),throwsException);
    await expectLater(db.delete('OdevUygulama',where:'UygulamaId=?',whereArgs:[u1]),throwsStateError);
    await DersUygulamaIslemleri.kontrolSil(o,gid,u1,a);
    expect((await DersUygulamaIslemleri.uygulamaGecmisi(o,gid)).single.uygulamaId,u2);
    expect(await db.rawQuery('PRAGMA foreign_key_check'),isEmpty);
  });

  test('yeni kontrol yetki, pasiflik ve atomik kayıt doğrulaması', () async {
    final k = await DersUygulamaIslemleri.kontrolOlustur(o,gid,u1,kontrolTarihi:DateTime(2026,9,2));
    await expectLater(DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o,gid,u1,k,[
      UygulamaSonucGirdisi(1,u1,OdevKontrolDurumu.yapti),
      UygulamaSonucGirdisi(2,u2,OdevKontrolDurumu.yapti),
    ]),throwsException);
    expect(await db.query('OdevUygulamaKontrolSonuc'),isEmpty);
    await DersUygulamaIslemleri.uygulamaAktifligi(o,gid,u1,false);
    await expectLater(DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o,gid,u1,k,
      [UygulamaSonucGirdisi(1,u1,OdevKontrolDurumu.yapti)]),throwsException);
    await DersUygulamaIslemleri.uygulamaAktifligi(o,gid,u1,true);
    SharedPreferences.setMockInitialValues({'calisma_modu':'kurumsal'});
    await expectLater(DersUygulamaIslemleri.kontroller(o,gid,u1),throwsException);
  });

  test('geçiş ortak kontrolü ayırır ve eski kayıtları aynen korur', () async {
    final k2 = await BireyselOdevKontrolService.kontrolOlustur(
      o,
      gid,
      kontrolTarihi: DateTime(2026, 9, 1),
      aciklama: 'Aynı gün ikinci kontrol',
    );
    await BireyselOdevKontrolService.kontrolOlustur(
      o,
      gid,
      kontrolTarihi: DateTime(2026, 9, 2),
      aciklama: 'Sonuçsuz kontrol',
    );
    await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
      UygulamaSonucGirdisi(
        1,
        u1,
        OdevKontrolDurumu.manuel,
        notDegeri: 6,
        yapilan: 2.5,
        adet: 5,
        aciklama: 'Yarım adet',
      ),
      UygulamaSonucGirdisi(1, u2, OdevKontrolDurumu.gelmedi),
      UygulamaSonucGirdisi(2, u2, OdevKontrolDurumu.yapmadi),
    ]);
    await DersUygulamaIslemleri.sonuclariKaydet(o, k2, [
      UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti),
    ]);
    await DersUygulamaIslemleri.uygulamaAktifligi(o, gid, u2, false);
    await db.update('OdevKontrol', {'Aktif': 0},
        where: 'OdevKontrolId = ?', whereArgs: [k2]);
    final eskiKontroller = await db.query('OdevKontrol');
    final eskiSonuclar = await db.query(
      'OdevUygulamaSonuc',
      orderBy: 'OdevKontrolId, UygulamaId, OgrenciId',
    );

    final rapor = await DersUygulamaKontrolGecisi.uygula(db);
    expect(rapor, (kontroller: 3, sonuclar: 4, eslesmeyenKontroller: 1));
    final yeniKontroller = await db.query('OdevUygulamaKontrol');
    expect(yeniKontroller.where((r) => r['EskiOdevKontrolId'] == k1)
        .map((r) => r['UygulamaId']), unorderedEquals([u1, u2]));
    final ikinci = yeniKontroller.singleWhere((r) => r['EskiOdevKontrolId'] == k2);
    expect(ikinci['KontrolTarihi'], '2026-09-01');
    expect(ikinci['SiraNo'], 2);
    expect(ikinci['Aktif'], 0);
    expect(ikinci['Aciklama'], 'Aynı gün ikinci kontrol');
    expect(await db.rawQuery('''
      SELECT s.OdevId,k.UygulamaId,k.EskiOdevKontrolId AS OdevKontrolId,
        s.OgrenciId,s.Durum,s.NotDegeri,s.Aciklama,s.GuncellemeTarihi,s.Adet,s.Yapilan
      FROM OdevUygulamaKontrolSonuc s
      JOIN OdevUygulamaKontrol k ON k.UygulamaKontrolId=s.UygulamaKontrolId
      ORDER BY k.EskiOdevKontrolId,k.UygulamaId,s.OgrenciId
    '''), eskiSonuclar);
    expect(await db.query('OdevKontrol'), eskiKontroller);
    expect(await db.query('OdevUygulamaSonuc',
        orderBy: 'OdevKontrolId, UygulamaId, OgrenciId'), eskiSonuclar);
    expect(await DersUygulamaKontrolGecisi.uygula(db), rapor);
    expect(await db.query('OdevUygulamaKontrol'), yeniKontroller);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test('geçiş uyuşmazlıkta yeni kopyaları geri alır', () async {
    await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
      UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti),
    ]);
    await DersUygulamaKontrolGecisi.uygula(db);
    final once = await db.query('OdevUygulamaKontrol');
    await db.update('OdevUygulamaKontrolSonuc', {'NotDegeri': 9});
    await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
      UygulamaSonucGirdisi(2, u2, OdevKontrolDurumu.kismen),
    ]);
    final kaynak = await db.query('OdevUygulamaSonuc');

    await expectLater(DersUygulamaKontrolGecisi.uygula(db), throwsStateError);

    expect(await db.query('OdevUygulamaKontrol'), once);
    expect(await db.query('OdevUygulamaKontrolSonuc'), hasLength(1));
    expect(await db.query('OdevUygulamaSonuc'), kaynak);
  });

  test('yarım adet yeniden okumada korunur ve sınır dışı adet reddedilir', () async {
    await DersUygulamaIslemleri.adetKaydet(o, gid, u1, 5);
    await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
      UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.manuel,
          notDegeri: 5, yapilan: 2.5, adet: 5),
    ]);
    final sonuc = (await DersUygulamaIslemleri.gecmis(o, gid, guncel: true)).single;
    expect(sonuc.yapilan, 2.5);
    expect(sonuc.adet, 5);
    expect(sonuc.puan, 5);
    await expectLater(DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
      UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.manuel,
          notDegeri: 5, yapilan: -0.5, adet: 5),
    ]), throwsException);
    expect((await DersUygulamaIslemleri.gecmis(o, gid)).single.yapilan, 2.5);
  });
  test('kayıtsız aktif ve pasif uygulama silinir; diğer veriler korunur', () async {
    final gorevler = await db.query('OdevTanim');
    final kontroller = await db.query('OdevKontrol');
    final katilimcilar = await db.query('OdevOgrenci');
    await DersUygulamaIslemleri.uygulamaSil(o, gid, u1);
    await DersUygulamaIslemleri.uygulamaAktifligi(o, gid, u2, false);
    await DersUygulamaIslemleri.uygulamaSil(o, gid, u2);
    expect(await DersUygulamaIslemleri.uygulamalar(o, gid), isEmpty);
    expect(await db.query('OdevTanim'), gorevler);
    expect(await db.query('OdevKontrol'), kontroller);
    expect(await db.query('OdevOgrenci'), katilimcilar);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
  for (final durum in [
    OdevKontrolDurumu.yapti,
    OdevKontrolDurumu.yapmadi,
    OdevKontrolDurumu.kontrolEdilmedi,
    OdevKontrolDurumu.gelmedi,
  ]) {
    test('${durum.name} kaydı eski kontrolde ve pasif uygulamada da silinmez', () async {
      await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
        UygulamaSonucGirdisi(1, u1, durum),
      ]);
      await BireyselOdevKontrolService.kontrolOlustur(
        o, gid, kontrolTarihi: DateTime(2026, 11, 6),
      );
      final once = await db.query('OdevUygulamaSonuc');
      for (final aktif in [true, false]) {
        await DersUygulamaIslemleri.uygulamaAktifligi(o, gid, u1, aktif);
        await expectLater(
          DersUygulamaIslemleri.uygulamaSil(o, gid, u1),
          throwsA(predicate((e) => '$e'.contains('pasifleştirin'))),
        );
        expect(await db.query('OdevUygulamaSonuc'), once);
        expect(await DersUygulamaIslemleri.uygulamalar(o, gid), hasLength(2));
      }
      await DersUygulamaIslemleri.uygulamaAktifligi(o, gid, u1, true);
      expect(await db.query('OdevUygulamaSonuc'), once);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    });
  }
  test('silme yanlış görev, pasif görev, yıl ve kurumsal modu reddeder', () async {
    final diger = await BireyselOdevKontrolService.gorevOlustur(
      o, sinifSubeId: 1, dersId: 1,
      gorevTuru: OdevGorevTuru.rutinKontrol, dersUygulamalari: true,
      baslik: 'Diğer', baslangicTarihi: DateTime(2026, 9, 1),
      ogrenciIdleri: [1],
    );
    await expectLater(DersUygulamaIslemleri.uygulamaSil(o, diger, u1), throwsException);
    await expectLater(DersUygulamaIslemleri.uygulamaSil(o, gid, 99999), throwsException);
    await db.update('OdevTanim', {'Aktif': 0}, where: 'OdevId=?', whereArgs: [gid]);
    await expectLater(DersUygulamaIslemleri.uygulamaSil(o, gid, u1), throwsException);
    await db.update('OdevTanim', {'Aktif': 1}, where: 'OdevId=?', whereArgs: [gid]);
    await db.update('OgretmenProfil', {'EgitimOgretimYili': '2027-2028'});
    await expectLater(DersUygulamaIslemleri.uygulamaSil(o, gid, u1), throwsException);
    await db.update('OgretmenProfil', {'EgitimOgretimYili': '2026-2027'});
    SharedPreferences.setMockInitialValues({'calisma_modu': 'okul'});
    await expectLater(DersUygulamaIslemleri.uygulamaSil(o, gid, u1), throwsException);
    expect(await db.query('OdevUygulama'), hasLength(2));
  });
  test(
    'adet ve yapılan kalıcıdır, kesirli puan ve eski payda korunur',
    () async {
      await DersUygulamaIslemleri.adetKaydet(o, gid, u1, 7);
      expect((await DersUygulamaIslemleri.uygulamalar(o, gid)).first.adet, 7);
      await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
        UygulamaSonucGirdisi(
          1,
          u1,
          OdevKontrolDurumu.manuel,
          notDegeri: 9,
          yapilan: 6,
          adet: 7,
        ),
      ]);
      final sonuc = (await DersUygulamaIslemleri.gecmis(o, gid)).single;
      expect(sonuc.yapilan, 6);
      expect(sonuc.puan! * 10, closeTo(85.7142857, .00001));
      await DersUygulamaIslemleri.adetKaydet(o, gid, u1, 3);
      expect((await DersUygulamaIslemleri.gecmis(o, gid)).single.adet, 7);
      await expectLater(
        DersUygulamaIslemleri.adetKaydet(o, gid, u1, 0),
        throwsException,
      );
      await expectLater(
        DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
          UygulamaSonucGirdisi(
            1,
            u1,
            OdevKontrolDurumu.manuel,
            notDegeri: 9,
            yapilan: 8,
            adet: 7,
          ),
        ]),
        throwsException,
      );
      expect((await DersUygulamaIslemleri.gecmis(o, gid)).single.yapilan, 6);
    },
  );
  Future<List<UygulamaSonucu>> son({int? kontrol}) =>
      DersUygulamaIslemleri.gecmis(o, gid, guncel: true, kontrolId: kontrol);
  Future<UygulamaIlerleme> ilerleme(int oid) async => UygulamaIlerleme(
    await DersUygulamaIslemleri.uygulamalar(o, gid),
    (await son()).where((s) => s.ogrenciId == oid),
  );
  test(
    'ortak liste, boş sonuç, farklı ilerleme ve eşit ağırlıklı ortalama',
    () async {
      expect(
        (await BireyselOdevKontrolService.gorevGetir(o, gid)).dersUygulamalari,
        isTrue,
      );
      expect((await ilerleme(1)).toplam, 2);
      expect((await ilerleme(2)).ortalama, isNull);
      await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
        UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti),
        UygulamaSonucGirdisi(1, u2, OdevKontrolDurumu.kismen),
        UygulamaSonucGirdisi(2, u1, OdevKontrolDurumu.yapmadi),
      ]);
      expect((await ilerleme(1)).ortalama, 7.5);
      expect((await ilerleme(1)).degerlendirilen, 2);
      expect((await ilerleme(2)).bekleyen, 1);
      expect((await ilerleme(2)).ortalama, 0);
      await DersUygulamaIslemleri.uygulamaKaydet(o, gid, 'If-Else');
      expect((await ilerleme(1)).bekleyen, 1);
      expect((await ilerleme(1)).ortalama, 7.5);
      expect((await ilerleme(2)).toplam, 3);
    },
  );
  test('G/M hesap dışı, manuel puan ve boş değerlendirme', () async {
    await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
      UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.gelmedi),
      UygulamaSonucGirdisi(1, u2, OdevKontrolDurumu.mazeretli),
    ]);
    expect((await ilerleme(1)).ortalama, isNull);
    expect((await ilerleme(1)).hesapDisi, 2);
    await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
      UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.manuel, notDegeri: 8),
      UygulamaSonucGirdisi(1, u2, OdevKontrolDurumu.kontrolEdilmedi),
    ]);
    expect((await ilerleme(1)).ortalama, 8);
    expect((await ilerleme(1)).bekleyen, 1);
  });
  test(
    'tarihli sonuç, aynı gün çoklu uygulama, güncelleme ve kontrol silme',
    () async {
      await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
        UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.kismen),
      ]);
      final k2 = await BireyselOdevKontrolService.kontrolOlustur(
        o,
        gid,
        kontrolTarihi: DateTime(2026, 11, 5),
      );
      await DersUygulamaIslemleri.sonuclariKaydet(o, k2, [
        UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti),
        UygulamaSonucGirdisi(1, u2, OdevKontrolDurumu.yapti),
      ]);
      await DersUygulamaIslemleri.sonuclariKaydet(o, k2, [
        UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.manuel, notDegeri: 9),
      ]);
      expect((await son(kontrol: k1)).single.puan, 5);
      expect((await ilerleme(1)).ortalama, 9.5);
      expect(await DersUygulamaIslemleri.gecmis(o, gid), hasLength(3));
      await BireyselOdevKontrolService.kontrolSil(o, k2);
      expect((await son()).single.puan, 5);
      expect(await DersUygulamaIslemleri.uygulamalar(o, gid), hasLength(2));
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );
  test(
    'mükerrer sonuç reddi atomiktir, yanlış uygulama/öğrenci engellenir',
    () async {
      final s = UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti);
      await expectLater(
        DersUygulamaIslemleri.sonuclariKaydet(o, k1, [s, s]),
        throwsException,
      );
      expect(await son(), isEmpty);
      await expectLater(
        DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
          s,
          UygulamaSonucGirdisi(999, u2, OdevKontrolDurumu.yapti),
        ]),
        throwsException,
      );
      expect(await son(), isEmpty);
      await expectLater(
        DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
          UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti, notDegeri: 11),
        ]),
        throwsException,
      );
    },
  );
  test(
    'ad değişimi ortaktır, boş/tekrar ad reddedilir, pasif geçmiş korunur',
    () async {
      await expectLater(
        DersUygulamaIslemleri.uygulamaKaydet(o, gid, '  '),
        throwsException,
      );
      await expectLater(
        DersUygulamaIslemleri.uygulamaKaydet(o, gid, ' VERİ   GİRİŞİ '),
        throwsException,
      );
      await DersUygulamaIslemleri.uygulamaKaydet(
        o,
        gid,
        'Yeni ad',
        uygulamaId: u1,
      );
      expect(
        (await DersUygulamaIslemleri.uygulamalar(o, gid)).first.ad,
        'Yeni ad',
      );
      await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
        UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti),
      ]);
      await DersUygulamaIslemleri.uygulamaAktifligi(o, gid, u1, false);
      expect((await ilerleme(1)).toplam, 1);
      expect(await DersUygulamaIslemleri.gecmis(o, gid), hasLength(1));
      await expectLater(
        DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
          UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapmadi),
        ]),
        throwsException,
      );
      await DersUygulamaIslemleri.uygulamaAktifligi(o, gid, u1, true);
      expect((await ilerleme(1)).ortalama, 10);
    },
  );
  test('normal ödev ve yetki kapsamı korunur', () async {
    final normal = await BireyselOdevKontrolService.gorevOlustur(
      o,
      sinifSubeId: 1,
      dersId: 1,
      gorevTuru: OdevGorevTuru.normalOdev,
      baslik: 'Normal',
      baslangicTarihi: DateTime(2026, 9, 1),
      ogrenciIdleri: [1],
      kontrolBaslat: true,
    );
    await expectLater(
      DersUygulamaIslemleri.uygulamaKaydet(o, normal, 'X'),
      throwsException,
    );
    final k = (await BireyselOdevKontrolService.kontroller(o, normal)).single;
    await BireyselOdevKontrolService.sonuclariKaydet(o, k.odevKontrolId, [
      const OdevSonucGirdisi(ogrenciId: 1, durum: OdevKontrolDurumu.yapti),
    ]);
    expect(
      (await BireyselOdevKontrolService.sonuclar(
        o,
        k.odevKontrolId,
      )).single.puan,
      10,
    );
    await db.update('OgretmenProfil', {'EgitimOgretimYili': '2027-2028'});
    await expectLater(
      DersUygulamaIslemleri.uygulamalar(o, gid),
      throwsException,
    );
  });
  test(
    'migration tekrar çalışır, eski kayıtlar ve ilişkiler korunur',
    () async {
      final once = await db.query('OdevTanim');
      await db.transaction(DersUygulamaSemasi.hazirla);
      await db.transaction(DersUygulamaSemasi.hazirla);
      expect(await db.query('OdevTanim'), once);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );
  test('v29 şemasına alan ekleme mevcut ödevi ve alt kayıtları korur', () async {
    final eski = WindowsMemoryDatabase();
    addTearDown(eski.close);
    await eski.execute('PRAGMA foreign_keys=ON');
    await eski.execute(
      "CREATE TABLE OdevTanim(OdevId INTEGER PRIMARY KEY, GorevTuru TEXT NOT NULL CHECK(GorevTuru IN ('NormalOdev','RutinKontrol','Proje','Performans')))",
    );
    await eski.execute(
      'CREATE TABLE OdevOgrenci(OdevId INTEGER,OgrenciId INTEGER,UNIQUE(OdevId,OgrenciId),FOREIGN KEY(OdevId) REFERENCES OdevTanim(OdevId))',
    );
    await eski.execute(
      'CREATE TABLE OdevKontrol(OdevKontrolId INTEGER PRIMARY KEY,OdevId INTEGER,UNIQUE(OdevKontrolId,OdevId),FOREIGN KEY(OdevId) REFERENCES OdevTanim(OdevId))',
    );
    await eski.execute("INSERT INTO OdevTanim VALUES(42,'NormalOdev')");
    await eski.execute('INSERT INTO OdevOgrenci VALUES(42,7)');
    await eski.execute('INSERT INTO OdevKontrol VALUES(99,42)');
    await eski.transaction(DersUygulamaSemasi.hazirla);
    expect((await eski.query('OdevTanim')).single, {
      'OdevId': 42,
      'GorevTuru': 'NormalOdev',
      'DersUygulamalari': 0,
    });
    expect((await eski.query('OdevKontrol')).single['OdevKontrolId'], 99);
    expect(await eski.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
  test('aynı gün sıra, geriye tarihli kontrol ve bekleyene çevirme', () async {
    final k2 = await BireyselOdevKontrolService.kontrolOlustur(
      o,
      gid,
      kontrolTarihi: DateTime(2026, 11, 5),
    );
    final k3 = await BireyselOdevKontrolService.kontrolOlustur(
      o,
      gid,
      kontrolTarihi: DateTime(2026, 11, 5),
    );
    final eski = await BireyselOdevKontrolService.kontrolOlustur(
      o,
      gid,
      kontrolTarihi: DateTime(2026, 10, 1),
    );
    for (final (k, d) in [
      (k2, OdevKontrolDurumu.yapti),
      (k3, OdevKontrolDurumu.kismen),
      (eski, OdevKontrolDurumu.yapmadi),
    ]) {
      await DersUygulamaIslemleri.sonuclariKaydet(o, k, [
        UygulamaSonucGirdisi(1, u1, d),
      ]);
    }
    expect((await son()).single.puan, 5);
    expect((await son(kontrol: k2)).single.puan, 10);
    await DersUygulamaIslemleri.sonuclariKaydet(o, k3, [
      UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.kontrolEdilmedi),
    ]);
    expect((await ilerleme(1)).bekleyen, 2);
    expect((await ilerleme(1)).ortalama, isNull);
    await BireyselOdevKontrolService.kontrolSil(o, k3);
    expect((await son()).single.puan, 10);
  });
  test(
    'yanlış ödev kontrolü ve kurumsal mod engellenir; P1/P2 sessiz yanlış hesap yapmaz',
    () async {
      final normal = await BireyselOdevKontrolService.gorevOlustur(
        o,
        sinifSubeId: 1,
        dersId: 1,
        gorevTuru: OdevGorevTuru.proje,
        baslik: 'Proje',
        baslangicTarihi: DateTime(2026, 9, 1),
        ogrenciIdleri: [1],
        kontrolBaslat: true,
      );
      final k = (await BireyselOdevKontrolService.kontroller(o, normal)).single;
      await expectLater(
        DersUygulamaIslemleri.gecmis(o, gid, kontrolId: k.odevKontrolId),
        throwsException,
      );
      final p = await PerformansNotService.oku(o, 1, 1, 1, 1);
      await expectLater(
        PerformansNotService.odevleriSec(o, p, {gid}),
        throwsException,
      );
      SharedPreferences.setMockInitialValues({'calisma_modu': 'kurumsal'});
      await expectLater(
        DersUygulamaIslemleri.uygulamalar(o, gid),
        throwsException,
      );
    },
  );
  for (final tur in ['guncel', 'v29', 'v30', 'v30-eski-durum', 'v31']) {
    final eski = tur == 'v29';
    test('yedek geri yükleme: $tur', () async {
      final alan = await Directory.systemTemp.createTemp('uygulama_test_');
      addTearDown(() => alan.delete(recursive: true));
      final bakim = BireyselBakimService(
        databaseGetir: () async => db,
        alanGetir: () async => alan,
        modGetir: () async => CalismaModu.bireyselOgretmen,
      );
      await DersUygulamaIslemleri.sonuclariKaydet(o, k1, [
        UygulamaSonucGirdisi(1, u1, OdevKontrolDurumu.yapti),
      ]);
      await DersUygulamaKontrolGecisi.uygula(db);
      if (tur == 'guncel') {
        final k = (await DersUygulamaIslemleri.kontroller(o,gid,u1)).single;
        await DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o,gid,u1,k.odevKontrolId,
          [UygulamaSonucGirdisi(1,u1,OdevKontrolDurumu.manuel,notDegeri:7)]);
      }
      final y = await bakim.yedekle();
      var dosya = y.dosya;
      if (eski || tur.startsWith('v30') || tur == 'v31') {
        final archive = ZipDecoder().decodeBytes(await dosya.readAsBytes());
        final m =
            jsonDecode(
                  utf8.decode(
                    archive.findFile('yedek.json')!.content as List<int>,
                  ),
                )
                as Map;
        for (final t in [...DersUygulamaKontrolGecisi.tablolar, 'BepOlusturulanPlan', 'BepKisaAmac', 'BepAmac']) {
          (m['tablolar'] as Map).remove(t);
          (m['kolonlar'] as Map).remove(t);
        }
        if (!eski) {
          m['sema'] = tur == 'v31' ? 31 : 30;
          if (tur == 'v30-eski-durum') {
            for (final r in m['tablolar']['OdevUygulamaSonuc'] as List) {
              r['Durum'] = 'Geldi'; r['NotDegeri'] = -1;
            }
            for (final r in m['tablolar']['OdevKontrolSonuc'] as List) {
              r['Durum'] = 'Yapmadi'; r['NotDegeri'] = -3;
            }
          }
          for (final (table, field) in [
            ('OdevUygulama', 'Adet'),
            ('OdevUygulamaSonuc', 'Adet'),
            ('OdevUygulamaSonuc', 'Yapilan'),
          ]) {
            (m['kolonlar'][table] as List).remove(field);
            for (final row in m['tablolar'][table] as List) {
              (row as Map).remove(field);
            }
          }
        } else {
          m['sema'] = 29;
          for (final t in DersUygulamaSemasi.tablolar) {
            (m['tablolar'] as Map).remove(t);
            (m['kolonlar'] as Map).remove(t);
          }
          (m['kolonlar']['OdevTanim'] as List).remove('DersUygulamalari');
          for (final r in m['tablolar']['OdevTanim'] as List) {
            (r as Map).remove('DersUygulamalari');
          }
        }
        final bytes = utf8.encode(jsonEncode(m));
        dosya = await File('${alan.path}/eski.zip').writeAsBytes(
          ZipEncoder().encode(
            Archive()..addFile(ArchiveFile('yedek.json', bytes.length, bytes)),
          )!,
        );
      }
      await bakim.geriYukle(await bakim.incele(dosya), onayMetni: 'GY');
      if (eski) {
        expect(
          (await BireyselOdevKontrolService.gorevGetir(
            o,
            gid,
          )).dersUygulamalari,
          isFalse,
        );
        expect(await db.query('OdevUygulama'), isEmpty);
      } else if (tur == 'v30-eski-durum') {
        expect((await ilerleme(1)).ortalama, isNull);
        expect((await ilerleme(1)).degerlendirilen, 0);
        for (final t in ['OdevUygulamaSonuc','OdevKontrolSonuc']) {
          expect((await db.query(t)).every((r) => r['Durum']=='KontrolEdilmedi' && r['NotDegeri']==null),isTrue);
        }
      } else {
        expect((await ilerleme(1)).ortalama, 10);
      }
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      if (tur == 'guncel') {
        expect((await DersUygulamaIslemleri.uygulamaGecmisi(o,gid)).single.notDegeri,7);
      }
      if (tur == 'v31') {
        expect((await DersUygulamaIslemleri.uygulamaGecmisi(o,gid)).single.puan,10);
      }
    });
  }
}


// Yalnız testin geçici klasöründeki SQLite dosyalarıyla gerçek açılış çağrıları.
class _GecisDosyaFactory extends WindowsMemoryFactory {
  _GecisDosyaFactory(this.klasor);
  final String klasor;
  @override
  Future<String> getDatabasesPath() async => klasor;
  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) async {
    final database = WindowsMemoryDatabase(dosyaYolu:path);
    try {
      await options?.onConfigure?.call(database);
      final eski = await database.getVersion(), yeni = options?.version;
      if (yeni != null && eski < yeni) {
        await database.transaction((tx) async {
          if (eski == 0) { await options?.onCreate?.call(database,yeni); }
          else { await options?.onUpgrade?.call(database,eski,yeni); }
          await database.execute('PRAGMA user_version=$yeni');
        });
      }
      await options?.onOpen?.call(database);
      return database;
    } catch (_) { await database.close(); rethrow; }
  }
}
