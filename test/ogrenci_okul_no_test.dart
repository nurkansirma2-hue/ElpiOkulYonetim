import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/models/ogrenci_okul_no.dart';
import 'package:elpi_okul_yonetim/models/ortak_import.dart';
import 'package:elpi_okul_yonetim/services/bireysel_import_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_liste_service.dart';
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
    await db.insert('DersSaati', {'SiraNo': 1});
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

  Future<void> ekle(String no, {String ad = 'Sentetik'}) async =>
      BireyselListeService.ogrenciEkle(
        await BireyselListeService.hazirla(),
        sinifId: 1,
        okulNo: no,
        ad: ad,
        soyad: 'Test',
      );

  test(
    '00101 ve 101 tek öğrenci kaydıdır; görüntülenen numara değişmez',
    () async {
      await ekle('00101');
      await expectLater(ekle('101'), throwsStateError);
      await expectLater(ekle('101', ad: 'Başka'), throwsStateError);
      final k = (await db.query('Ogrenci')).single;
      expect(k['OkulNo'], '00101');
      expect(k['Ad'], 'Sentetik');
      expect(await db.query('OgrenciSinifKayit'), hasLength(1));
      expect(OgrenciOkulNo.sayi('00101'), 101);
      expect(OgrenciOkulNo.sayi('101'), 101);
    },
  );

  test('Çakışan eski öğrenci kimlikleri sessizce birleştirilmez', () async {
    for (final no in ['101', '00101']) {
      await db.insert('Ogrenci', {
        'OkulNo': no,
        'Ad': 'Sentetik',
        'Soyad': 'Test',
        'OlusturmaTarihi': 'test',
      });
    }
    await expectLater(
      ekle('101'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'mesaj',
          contains('birden fazla'),
        ),
      ),
    );
    expect(await db.query('Ogrenci'), hasLength(2));
    expect(await db.query('OgrenciSinifKayit'), isEmpty);
  });

  test('Boş, sıfır, negatif, ondalık ve taşan numaralar reddedilir', () async {
    for (final no in ['', '000', '-5', '12.0', '1a', '9223372036854775808']) {
      await expectLater(ekle(no), throwsFormatException);
    }
    expect(await db.query('Ogrenci'), isEmpty);
    await db.insert('Ogrenci', {
      'OkulNo': '9223372036854775808',
      'Ad': 'Eski hatalı',
      'Soyad': 'Test',
      'OlusturmaTarihi': 'test',
    });
    await ekle('9223372036854775807');
    expect(await db.query('Ogrenci'), hasLength(2));
  });
  test('Excel önizlemesi de baştaki sıfırları aynı kimlik sayar', () {
    final sonuc = BireyselImportService.ortakOgrenciSatirlariniDogrula(
      [
        for (final no in ['00101', '101', '12.0'])
          ImportKaynakSatiri(no, 'Satır $no', {
            'okulNo': no,
            'ad': 'Sentetik',
            'soyad': 'Test',
            'sinif': '9/A',
          }),
      ],
      {
        '9a': {'SinifKodu': '9/A'},
      },
    );
    expect(sonuc.first.id, '101');
    expect(sonuc.first.aktarilabilir, isTrue);
    expect(sonuc[1].durum, ImportDurumu.atlanan);
    expect(sonuc.last.durum, ImportDurumu.hatali);
  });
}
