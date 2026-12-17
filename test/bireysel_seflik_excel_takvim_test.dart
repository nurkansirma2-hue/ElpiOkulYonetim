import 'dart:typed_data';

import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/services/bireysel_seflik_excel_import_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_seflik_yillik_plan_service.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  const yil = '2026/2027';

  setUp(() async {
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    db = await LocalDatabase.instance.database;
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    await db.insert('OgretmenProfil', {
      'OgretmenProfilId': 1,
      'AdSoyad': 'Deneme Öğretmen',
      'EgitimOgretimYili': yil,
      'Aktif': 1,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('UygulamaAyarlari', {
      'Anahtar': 'MeslekPaketiAktif',
      'Deger': '1',
      'GuncellemeTarihi': 'test',
    });
    for (final gun in ['Pazartesi', 'Çarşamba', 'Cuma']) {
      await db.insert('SeflikProgramSaati', {
        'OgretmenProfilId': 1,
        'EgitimOgretimYili': yil,
        'Gun': gun,
        'DersSaatiNo': 3,
        'Baslangic': '10:00',
        'Bitis': '10:40',
        'BaslangicTarihi': '2026-10-05',
        'BitisTarihi': '2026-10-16',
        'Kaynak': 'Import',
        'HamMetin': 'ATÖLYE ŞEFLİĞİ',
        'Aktif': 1,
        'OlusturmaTarihi': 'test',
      });
    }
  });

  tearDown(() => LocalDatabase.instance.close());

  Future<int> takvimEkle() => db.insert('CalismaTakvimi', {
    'OgretmenProfilId': 1,
    'EgitimOgretimYili': yil,
    'OlusturmaTarihi': 'test',
  });

  Future<int> gunEkle(int takvim, int ilk, int son, bool acik) =>
      db.insert('CalismaTakvimiDetay', {
        'CalismaTakvimiId': takvim,
        'BaslangicTarihi': '2026-10-$ilk',
        'BitisTarihi': '2026-10-$son',
        'CalismaVarMi': acik ? 1 : 0,
        'KayitTuru': 'TEST',
        'OlusturmaTarihi': 'test',
      });

  Future<SeflikExcelImportSonucu> onizle() {
    final excel = Excel.createExcel();
    final tablo = excel['Deneme Öğretmen'];
    for (final satir in [
      ['Şeflik yıllık planı'],
      ['2026-2027 Eğitim yılı'],
      ['Deneme'],
      ['Deneme'],
      ['Deneme'],
      ['Ay', 'Hafta', 'Tarih', 'Saat', 'Yapılacak Çalışmalar'],
      ['Ekim', '1', '12–16 Ekim', '3', 'Laboratuvar kontrolü'],
    ]) {
      tablo.appendRow(satir);
    }
    return BireyselSeflikExcelImportService.onIzleme(
      bytes: Uint8List.fromList(excel.encode()!),
      ogretmenAdi: 'Deneme Öğretmen',
      ogretmenProfilId: 1,
      egitimOgretimYili: yil,
    );
  }

  Future<void> kaydet(SeflikYillikPlanTaslagi taslak) =>
      BireyselSeflikYillikPlanService.onaylaVeKaydet(
        ogretmenProfilId: 1,
        taslak: taslak,
      );

  test(
    'Karma hafta: aynı çalışma takvimi kapalı günün saatini iki akışta da dışlar',
    () async {
      final id = await takvimEkle();
      await gunEkle(id, 12, 16, true);
      await gunEkle(id, 14, 14, false);
      final sonuc = await onizle();
      expect(sonuc.taslak.uyarilar, isEmpty);
      expect(sonuc.bilgiler.join(' '), contains('kapalı'));
      expect(sonuc.taslak.faaliyetler.map((f) => f.tarih.day), [12, 16]);
      final otomatik = await BireyselSeflikYillikPlanService.taslakOlustur(
        ogretmenProfilId: 1,
        egitimOgretimYili: yil,
        ilkGun: DateTime(2026, 10, 12),
        sonGun: DateTime(2026, 10, 16),
      );
      expect(otomatik.faaliyetler.map((f) => f.tarih.day), [12, 16]);
      await kaydet(sonuc.taslak);
      expect(await db.query('SeflikYillikFaaliyet'), hasLength(2));
      await expectLater(kaydet(sonuc.taslak), throwsStateError);
      expect(await db.query('SeflikYillikFaaliyet'), hasLength(2));
    },
  );

  test(
    'Takvim yokluğu ve karma haftadaki tanımsız gün onayı durdurur',
    () async {
      final eksik = await onizle();
      expect(eksik.taslak.faaliyetler, isEmpty);
      expect(eksik.taslak.uyarilar.join(' '), contains('bulunamadı'));
      final id = await takvimEkle();
      await gunEkle(id, 12, 13, true);
      await gunEkle(id, 14, 14, false);
      final karma = await onizle();
      expect(karma.taslak.faaliyetler.single.tarih.day, 12);
      expect(karma.bilgiler.join(' '), contains('14.10.2026: Takvimde kapalı'));
      expect(
        karma.taslak.uyarilar.join(' '),
        contains('16.10.2026: Çalışma takviminde gün tanımlı değil'),
      );
      await expectLater(kaydet(karma.taslak), throwsStateError);
      expect(await db.query('SeflikYillikFaaliyet'), isEmpty);
    },
  );

  test(
    'Onay sınırı takvim değişince eski önizlemeyi atomik reddeder',
    () async {
      final id = await takvimEkle();
      await gunEkle(id, 12, 16, true);
      final kapali = await gunEkle(id, 14, 14, false);
      final eski = await onizle();
      await db.delete(
        'CalismaTakvimiDetay',
        where: 'CalismaTakvimiDetayId = ?',
        whereArgs: [kapali],
      );
      await expectLater(kaydet(eski.taslak), throwsStateError);
      expect(await db.query('SeflikYillikFaaliyet'), isEmpty);
      final taslak = (await onizle()).taslak;
      await gunEkle(id, 16, 16, false);
      // Ekran dışında oluşan taslak kontrol günlerini vermese de kayıt korunur.
      await expectLater(
        kaydet(
          SeflikYillikPlanTaslagi(
            egitimOgretimYili: yil,
            faaliyetler: taslak.faaliyetler,
            uyarilar: [],
          ),
        ),
        throwsStateError,
      );
      expect(await db.query('SeflikYillikFaaliyet'), isEmpty);
    },
  );
}
