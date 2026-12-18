import 'dart:convert';
import 'package:elpi_okul_yonetim/screens/ogrenci_gorus_gecmisi_screen.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_rehberlik_dosyasi_screen.dart';
import 'package:elpi_okul_yonetim/screens/ogretmen_gorus_rapor_screen.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';
import 'dart:io';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:elpi_okul_yonetim/models/mesajlasma.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/core/calisma_modu.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/services/bireysel_rehberlik_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_bilgi_toplama_service.dart';
import 'package:elpi_okul_yonetim/services/bilgi_toplama_ogretmen_gorus_service.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_bilgi_toplama_screen.dart';
import 'package:elpi_okul_yonetim/services/mesajlasma_service.dart';
import 'package:elpi_okul_yonetim/services/ogretmen_gorus_google_service.dart';
import 'package:elpi_okul_yonetim/services/ogretmen_gorus_fotograf.dart';
import 'package:elpi_okul_yonetim/screens/ogretmen_gorus_form_screen.dart';
import 'package:elpi_okul_yonetim/screens/mesajlasma_screen.dart';
import 'support/windows_memory_database.dart';

const _erisilen = ['ogretmen@example.test'];

Map<String, dynamic> _erisilebilir(Object? istek) => {
  'protocol': 'okul-ogretmen-gorus/v1',
  'requestId': istek,
  'formId': 'form_1',
  'alicilar': _erisilen,
};

http.Response _scriptSonucu(Map<String, dynamic> sonuc) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'done': true,
      'response': {'result': sonuc},
    }),
  ),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late BireyselRehberlikService s;
  late BireyselRehberlikBaglami b;
  late MesajlasmaService ms;
  late int toplanti;
  CalismaModu? mod;
  final acilan = <String>[];
  setUp(() async {
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    db = await LocalDatabase.instance.database;
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    mod = CalismaModu.bireyselOgretmen;
    s = BireyselRehberlikService(
      databaseGetir: () async => db,
      modGetir: () async => mod,
    );
    acilan.clear();
    ms = MesajlasmaService(
      databaseGetir: () async => db,
      modGetir: () async => mod,
      whatsappAc: (tel, metin) async => acilan.add('$tel|$metin'),
    );
    await db.insert('OkulProfil', {
      'Id': 1,
      'OkulId': 'okul',
      'OkulAdi': 'Okul',
      'OkulKisaAdi': 'O',
      'EgitimYili': '2026-2027',
      'Donem': 1,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('OgretmenProfil', {
      'AdSoyad': 'Öğretmen',
      'OkulAdi': 'Okul',
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('Ders', {
      'DersAdi': 'Matematik',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'SiraNo': 1});
    for (var i = 1; i <= 2; i++) {
      await db.insert('SinifSube', {
        'SinifKodu': '9-$i',
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('DersProgrami', {
        'SinifSubeId': i,
        'DersId': 1,
        'DersSaatiId': 1,
        'Gun': i == 1 ? 'Pazartesi' : 'Salı',
        'OgretmenProfilId': 1,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('Ogrenci', {
        'OkulNo': '$i',
        'Ad': 'Öğrenci$i',
        'Soyad': 'Test',
        'AnneAdi': 'ÖZEL VELİ',
        'AnneTelefon': '05321112233',
        'VeliTuru': 'Anne',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': i,
        'SinifSubeId': i,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('RehberlikAtama', {
        'OkulId': 'okul',
        'OgretmenProfilId': 1,
        'SinifSubeId': i,
        'EgitimOgretimYili': '2026-2027',
        'BaslangicTarihi': '2000-01-01',
        'OlusturmaTarihi': 'test',
      });
    }
    b = await s.hazirla();
    toplanti = await s.kayitKaydet(
      b,
      1,
      tur: 'Toplanti',
      baslik: 'Sınıf toplantısı',
      icerik: {},
    );
    final mb = await ms.hazirla();
    for (var i = 1; i <= 2; i++) {
      await ms.ogretmenIletisimKaydet(
        mb,
        ad: 'Ders öğretmeni $i',
        telefon: '0532111223$i',
        sinifIdleri: {i},
        sinifIliskileriniDogruladim: true,
      );
    }
  });
  tearDown(() async => LocalDatabase.instance.close());

  test('Rapor imzası yetkili atama ve okul ayarından, tahmin etmeden okunur', () async {
    expect(await s.ogretmenGorusRaporImzalari(b, 1),
        (rehber: 'Öğretmen', mudur: ''));
    await db.insert('UygulamaAyarlari', {
      'Anahtar': 'okul_bilgileri:okul:1',
      'Deger': jsonEncode({'mudurAdi': ' Örnek Müdür '}),
      'GuncellemeTarihi': 'test',
    });
    await db.update('SinifSube', {'RehberOgretmen': 'İçe aktarılan başka isim'},
        where: 'SinifSubeId = 1');
    expect(await s.ogretmenGorusRaporImzalari(b, 1),
        (rehber: 'Öğretmen', mudur: 'Örnek Müdür'));
    await expectLater(s.ogretmenGorusRaporImzalari(b, 99), throwsStateError);
    final eskiSinif = await db.insert('SinifSube', {
      'SinifKodu': '9-1',
      'EgitimOgretimYili': '2025-2026',
      'OlusturmaTarihi': 'test',
    });
    final eskiAtama = await db.insert('RehberlikAtama', {
      'OkulId': 'okul',
      'OgretmenProfilId': 1,
      'SinifSubeId': eskiSinif,
      'EgitimOgretimYili': '2025-2026',
      'BaslangicTarihi': '2025-09-01',
      'BitisTarihi': '2026-06-30',
      'OlusturmaTarihi': 'test',
    });
    expect(await s.ogretmenGorusRaporImzalari(b, eskiAtama),
        (rehber: 'Öğretmen', mudur: ''));
  });

  Map<String, dynamic> istek() => {
    'requestId': 'a' * 32,
    'kapsam': s.ogretmenGorusKapsamAnahtari(b, 1, toplanti),
    'baslik': 'Sınıf görüşü',
    'sinif': '9-1',
    'yil': b.egitimOgretimYili,
    'ogrenciler': [
      {'id': 1, 'no': '1', 'ad': 'Öğrenci1 Test', 'foto': null},
    ],
  };
  Map<String, dynamic> sonuc(String requestId, {bool yayin = false}) => {
    'protocol': 'okul-ogretmen-gorus/v1',
    'requestId': requestId,
    'formId': 'form_1',
    'ready': true,
    'published': yayin,
    'acceptingResponses': yayin,
    'editUrl': 'https://docs.google.com/forms/d/form_1/edit',
    'responderUrl': 'https://docs.google.com/forms/d/e/form_1/viewform',
  };
  BireyselBilgiToplamaService ortakFormlar() => BireyselBilgiToplamaService(
    databaseGetir: () async => db,
    modGetir: () async => mod,
  );
  Future<void> kaydet() async {
    await s.ogretmenGorusIstegiKaydet(
      b,
      1,
      toplanti,
      hesap: 'test@okul.com',
      istek: istek(),
    );
    await s.ogretmenGorusSonucKaydet(
      b,
      1,
      toplanti,
      requestId: 'a' * 32,
      hesap: 'test@okul.com',
      sonuc: sonuc('a' * 32),
    );
  }

  Future<void> gorusKaydet(String metin, {bool kapat = true}) async {
    await kaydet();
    await s.ogretmenGorusYonet(
      b,
      1,
      toplanti,
      requestId: 'a' * 32,
      formId: 'form_1',
      yanitlar: [
        {
          'responseId': 'ayni-yanit',
          'ogretmen': 'Ali',
          'ders': 'Matematik',
          'sinifGorusu': 'Genel $metin',
          'ogrenciler': {'1': 'Öğrenci $metin'},
        },
      ],
      islem: kapat ? 'Kapat' : null,
    );
  }

  test(
    'kapanan toplantı raporu yeni serviste ve yeniden açılınca kalır',
    () async {
      await gorusKaydet('bir', kapat: false);
      expect(await s.ogretmenGorusRaporToplantilari(b, 1), isEmpty);
      await s.ogretmenGorusYonet(
        b,
        1,
        toplanti,
        requestId: 'a' * 32,
        formId: 'form_1',
        islem: 'Kapat',
      );
      final ilk = (await s.ogretmenGorusRaporToplantilari(b, 1)).single;
      expect(ilk.yanitlar.single['sinifGorusu'], 'Genel bir');
      expect(ilk.ogrenciler.single.keys, unorderedEquals(['id', 'no', 'ad']));
      await s.ogretmenGorusYonet(
        b,
        1,
        toplanti,
        requestId: 'a' * 32,
        formId: 'form_1',
        islem: 'Aç',
      );
      final yeni = BireyselRehberlikService(
        databaseGetir: () async => db,
        modGetir: () async => mod,
      );
      expect(
        (await yeni.ogretmenGorusRaporToplantilari(b, 1)).single.id,
        toplanti,
      );
      expect(await yeni.ogretmenGorusRaporToplantilari(b, 2), isEmpty);
      await db.update(
        'RehberlikKayit',
        {'Hassas': 1},
        where: 'Id=?',
        whereArgs: [toplanti],
      );
      expect(await yeni.ogretmenGorusRaporToplantilari(b, 1), isEmpty);
      expect(
        await yeni.ogretmenGorusRaporToplantilari(b, 1, hassasOnay: true),
        hasLength(1),
      );
    },
  );

  test('eski kapalı toplantı rapor işareti olmadan da bulunur', () async {
    await gorusKaydet('eski');
    final key = s.ogretmenGorusKapsamAnahtari(b, 1, toplanti);
    final row = (await db.query(
      'UygulamaAyarlari',
      where: 'Anahtar=?',
      whereArgs: [key],
    )).single;
    final veri = jsonDecode(row['Deger'] as String) as Map;
    (veri['yonetim'] as Map).remove('raporHazir');
    await db.update(
      'UygulamaAyarlari',
      {'Deger': jsonEncode(veri)},
      where: 'Anahtar=?',
      whereArgs: [key],
    );
    expect(
      (await s.ogretmenGorusRaporToplantilari(
        b,
        1,
      )).single.yanitlar.single['sinifGorusu'],
      'Genel eski',
    );
    await s.ogretmenGorusYonet(
      b,
      1,
      toplanti,
      requestId: 'a' * 32,
      formId: 'form_1',
      islem: 'Aç',
    );
    expect(await s.ogretmenGorusRaporToplantilari(b, 1), hasLength(1));
  });

  for (final width in [320.0, 420.0]) {
    testWidgets(
      'toplantı seçimi sınıf öğrenci ve raporu birlikte filtreler $width',
      (t) async {
        late int ilk, ikinci;
        await t.runAsync(() async {
          await gorusKaydet('bir');
          ilk = toplanti;
          toplanti = await s.kayitKaydet(
            b,
            1,
            tur: 'Toplanti',
            baslik: 'İkinci toplantı',
            icerik: {},
          );
          await gorusKaydet('iki');
          ikinci = toplanti;
        });
        await t.binding.setSurfaceSize(Size(width, 900));
        addTearDown(() => t.binding.setSurfaceSize(null));
        const channel = MethodChannel('net.nfet.printing');
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (c) async => c.method == 'printingInfo'
              ? {'canRaster': false, 'canPrint': false}
              : null,
        );
        addTearDown(
          () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        final atama = (await s.atamalariGetir(
          b,
        )).firstWhere((a) => a['RehberlikAtamaId'] == 1);
        await t.pumpWidget(
          MaterialApp(
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: TextScaler.linear(width == 420 ? 1.5 : 1)),
              child: w!,
            ),
            home: BireyselRehberlikDosyasiScreen(
              service: s,
              baglam: b,
              atama: atama,
            ),
          ),
        );
        await t.pumpAndSettle();
        Finder kart(String title) => find.byWidgetPredicate(
          (w) => w is AnaMenuKart && w.baslik == title,
        );
        await t.ensureVisible(kart('Öğretmen Görüşleri'));
        await t.tap(kart('Öğretmen Görüşleri'));
        await t.pumpAndSettle();
        Future<void> kartAc(String title) async {
          await t.ensureVisible(kart(title));
          await t.tap(kart(title));
          await t.pumpAndSettle();
        }

        await t.tap(find.byKey(const ValueKey('gorus-toplanti-secimi')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(ValueKey('gorus-toplanti-$ikinci')));
        await t.tap(find.text('Uygula'));
        await t.pumpAndSettle();
        await kartAc('Sınıf Bazlı Görüşler');
        expect(find.text('Genel bir'), findsOneWidget);
        expect(find.text('Genel iki'), findsNothing);
        await t.pageBack();
        await t.pumpAndSettle();
        await kartAc('Öğrenci Bazlı Görüşler');
        await t.tap(find.byType(DropdownButton<int>));
        await t.pumpAndSettle();
        await t.tap(find.text('1 • Öğrenci1 Test').last);
        await t.pumpAndSettle();
        expect(find.text('Öğrenci bir'), findsOneWidget);
        expect(find.text('Öğrenci iki'), findsNothing);
        await t.pageBack();
        await t.pumpAndSettle();
        await kartAc('Öğretmen Görüşleri Raporu');
        final tek = t.widget<OgretmenGorusRaporScreen>(
          find.byType(OgretmenGorusRaporScreen),
        );
        expect(tek.rapor.yanitlar.single['sinifGorusu'], 'Genel bir');
        expect(
          tek.rapor.yanitlar.single['toplanti'],
          contains('Sınıf toplantısı'),
        );
        await t.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await t.pageBack();
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('gorus-toplanti-secimi')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(ValueKey('gorus-toplanti-$ilk')));
        await t.tap(find.text('İptal'));
        await t.pumpAndSettle();
        expect(
          find.widgetWithText(OutlinedButton, 'Sınıf toplantısı'),
          findsOneWidget,
        );
        await t.tap(find.byKey(const ValueKey('gorus-toplanti-secimi')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(ValueKey('gorus-toplanti-$ilk')));
        await t.tap(find.text('Uygula'));
        await t.pumpAndSettle();
        expect(
          t
              .widget<AnaMenuKart>(
                find.byKey(const ValueKey('kayitli-gorus-raporu')),
              )
              .onTap,
          isNull,
        );
        await t.tap(find.byKey(const ValueKey('gorus-toplanti-secimi')));
        await t.pumpAndSettle();
        await t.tap(find.text('Tüm toplantılar'));
        await t.tap(find.text('Uygula'));
        await t.pumpAndSettle();
        await kartAc('Sınıf Bazlı Görüşler');
        expect(find.text('Genel bir'), findsOneWidget);
        expect(find.text('Genel iki'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        await kartAc('Öğretmen Görüşleri Raporu');
        final cok = t.widget<OgretmenGorusRaporScreen>(
          find.byType(OgretmenGorusRaporScreen),
        );
        expect(cok.rapor.yanitlar, hasLength(2));
        expect(
          cok.rapor.yanitlar.map((y) => y['responseId']).toSet(),
          hasLength(2),
        );
        expect(cok.rapor.ogrenciler, hasLength(1));
        await cok.yetkiKontrol();
        await t.runAsync(
          () => s.ogretmenGorusYonet(
            b,
            1,
            ilk,
            requestId: 'a' * 32,
            formId: 'form_1',
            yanitlar: [
              {
                'responseId': 'yeni',
                'sinifGorusu': 'Son değişiklik',
                'ogrenciler': {},
              },
            ],
          ),
        );
        await expectLater(cok.yetkiKontrol(), throwsStateError);
        await t.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await t.pump();
        expect(t.takeException(), isNull);
      },
    );
  }

  test(
    'aynı toplantı isteği korunur; başka toplantı ve hesap karışmaz',
    () async {
      await kaydet();
      final yeniden = await s.ogretmenGorusIstegiKaydet(
        b,
        1,
        toplanti,
        hesap: 'test@okul.com',
        istek: {...istek(), 'requestId': 'b' * 32},
      );
      expect((yeniden['istek'] as Map)['requestId'], 'a' * 32);
      await expectLater(
        s.ogretmenGorusIstegiKaydet(
          b,
          1,
          toplanti,
          hesap: 'baska@okul.com',
          istek: istek(),
        ),
        throwsStateError,
      );
      final diger = await s.kayitKaydet(
        b,
        1,
        tur: 'Toplanti',
        baslik: 'Başka',
        icerik: {},
      );
      expect((await s.ogretmenGorusDurumu(b, 1, diger))['form'], isNull);
      await expectLater(
        s.ogretmenGorusSonucKaydet(
          b,
          1,
          toplanti,
          requestId: 'a' * 32,
          hesap: 'test@okul.com',
          sonuc: {...sonuc('a' * 32), 'formId': 'baska'},
        ),
        throwsStateError,
      );
    },
  );
  test(
    'başka sınıf öğrencisi, yanlış atama ve değişen yıl reddedilir',
    () async {
      final g = istek();
      (g['ogrenciler'] as List).add({
        'id': 2,
        'no': '2',
        'ad': 'Başka',
        'foto': null,
      });
      await expectLater(
        s.ogretmenGorusIstegiKaydet(
          b,
          1,
          toplanti,
          hesap: 'test@okul.com',
          istek: g,
        ),
        throwsStateError,
      );
      await expectLater(
        s.ogretmenGorusDurumu(b, 2, toplanti),
        throwsStateError,
      );
      await db.update('OkulProfil', {'EgitimYili': '2027-2028'});
      await expectLater(
        s.ogretmenGorusDurumu(b, 1, toplanti),
        throwsStateError,
      );
    },
  );
  test('bitmiş atama okunur ama form hazırlama/gönderim engellenir', () async {
    await kaydet();
    await db.update('RehberlikAtama', {
      'BitisTarihi': '2001-01-01',
    }, where: 'RehberlikAtamaId=1');
    expect((await s.ogretmenGorusDurumu(b, 1, toplanti))['form'], isNotNull);
    await expectLater(
      s.ogretmenGorusDurumu(b, 1, toplanti, yazma: true),
      throwsStateError,
    );
  });
  test(
    'öğrenci geçmişi sınıf değişiminde korunur, hassasiyet ve silme uygulanır',
    () async {
      await kaydet();
      final y = <String, dynamic>{
        'responseId': 'r1',
        'ders': 'Matematik',
        'ogretmen': 'Ali',
        'sinifGorusu': 'Genel',
        'ogrenciler': {'1': 'İlk'},
      };
      await s.ogretmenGorusYonet(
        b,
        1,
        toplanti,
        requestId: 'a' * 32,
        formId: 'form_1',
        yanitlar: [
          y,
          {
            ...y,
            'ogrenciler': {'1': 'Son'},
          },
          {
            ...y,
            'responseId': 'r2',
            'ogrenciler': {'1': '  '},
          },
        ],
      );
      await expectLater(s.ogrenciGorusGecmisi(b, 1, 2), throwsStateError);
      expect(await s.ogrenciGorusGecmisi(b, 2, 2), isEmpty);
      await db.update('OgrenciSinifKayit', {'Aktif': 0}, where: 'OgrenciId=1');
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': 1,
        'SinifSubeId': 2,
        'EgitimOgretimYili': b.egitimOgretimYili,
        'OlusturmaTarihi': 'test',
      });
      final g = (await s.ogrenciGorusGecmisi(b, 2, 1)).single;
      expect(g.gorus, 'Son');
      expect(g.sinif, '9-1');
      expect(g.baslik, 'Sınıf toplantısı');
      await db.update(
        'RehberlikKayit',
        {'Hassas': 1},
        where: 'Id=?',
        whereArgs: [toplanti],
      );
      expect(await s.ogrenciGorusGecmisi(b, 2, 1), isEmpty);
      expect(await s.ogrenciGorusGecmisi(b, 2, 1, hassasOnay: true), [g]);
      await s.ogretmenGorusYonet(
        b,
        1,
        toplanti,
        requestId: 'a' * 32,
        formId: 'form_1',
        silinenId: 'r1',
        hassasOnay: true,
      );
      expect(await s.ogrenciGorusGecmisi(b, 2, 1, hassasOnay: true), isEmpty);
    },
  );

  test(
    'sınıf geçmişi yalnız yetkili toplantıların genel görüşlerini içerir',
    () async {
      final ilk = toplanti;
      for (var i = 1; i <= 2; i++) {
        if (i == 2) {
          toplanti = await s.kayitKaydet(
            b,
            1,
            tur: 'Toplanti',
            baslik: 'İkinci kurul',
            icerik: {},
          );
        }
        final rid = '$i' * 32;
        await s.ogretmenGorusIstegiKaydet(
          b,
          1,
          toplanti,
          hesap: 'test@okul.com',
          istek: {...istek(), 'requestId': rid},
        );
        await s.ogretmenGorusSonucKaydet(
          b,
          1,
          toplanti,
          hesap: 'test@okul.com',
          requestId: rid,
          sonuc: {...sonuc(rid), 'formId': 'form_$i'},
        );
        await s.ogretmenGorusYonet(
          b,
          1,
          toplanti,
          requestId: rid,
          formId: 'form_$i',
          yanitlar: [
            {
              'responseId': 'a',
              'ogretmen': 'Ali',
              'ders': 'Matematik',
              'sinifGorusu': 'Genel $i',
              'ogrenciler': {'1': 'Özel'},
            },
            {
              'responseId': 'b',
              'sinifGorusu': '  ',
              'ogrenciler': {'1': 'Bireysel'},
            },
          ],
        );
      }
      expect((await s.sinifGorusGecmisi(b, 1)).map((g) => g.gorus), [
        'Genel 2',
        'Genel 1',
      ]);
      expect(await s.sinifGorusGecmisi(b, 2), isEmpty);
      await db.update(
        'RehberlikKayit',
        {'Hassas': 1},
        where: 'Id=?',
        whereArgs: [ilk],
      );
      expect((await s.sinifGorusGecmisi(b, 1)).single.gorus, 'Genel 2');
      expect(await s.sinifGorusGecmisi(b, 1, hassasOnay: true), hasLength(2));
      await expectLater(s.sinifGorusGecmisi(b, 999), throwsStateError);
    },
  );

  testWidgets('dar ekranda sınıf geçmişi öğrenci seçmeden açılır', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: OgrenciGorusGecmisiScreen.sinif(
          okul: 'Okul',
          sinif: '9-A • 2026-2027',
          hassasOnay: false,
          sinifGetir: () async => [
            (
              toplantiId: 1,
              baslik: 'Kurul',
              tarih: '',
              yil: '2026-2027',
              sinif: '9-A',
              ogretmen: 'Ali',
              ders: 'Matematik',
              gorus: 'Sınıf katılımı iyi',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButton<int>), findsNothing);
    expect(find.text('Sınıf katılımı iyi'), findsOneWidget);
    expect(find.text('Sınıf Bazlı Görüşler'), findsOneWidget);
    expect(find.text('Kurul'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('öğrenci değişince önceki görüş ekrandan kalkar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OgrenciGorusGecmisiScreen(
          okul: 'Okul',
          ogrenciler: [
            for (final i in [1, 2])
              {'OgrenciId': i, 'Ad': 'Ad$i', 'Soyad': 'Test', 'OkulNo': i},
          ],
          ogrenciId: 1,
          hassasOnay: false,
          getir: (id) async => [
            if (id == 1)
              (
                toplantiId: 1,
                baslik: 'Kurul',
                tarih: '',
                yil: '2026-2027',
                sinif: '9-A',
                ogretmen: 'Ali',
                ders: 'Matematik',
                gorus: 'Katılım iyi',
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Katılım iyi'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 • Ad2 Test').last);
    await tester.pumpAndSettle();
    expect(find.text('Katılım iyi'), findsNothing);
    expect(find.text('Kayıtlı öğrenci görüşü bulunamadı.'), findsOneWidget);
  });

  test(
    '100 tekrar, eşzamanlı yenileme, eski yanıt ve işlem geri alma',
    () async {
      await kaydet();
      Future<void> yaz(List<Map<String, dynamic>> liste) =>
          s.ogretmenGorusYonet(
            b,
            1,
            toplanti,
            requestId: 'a' * 32,
            formId: 'form_1',
            yanitlar: liste,
          );
      final y = <String, dynamic>{
        'responseId': 'a',
        'tarih': '2026-02-01T10:00:00Z',
        'ogrenciler': {'1': 'İlk'},
      };
      Future<Object?> damga() async => (await db.query(
        'UygulamaAyarlari',
        where: 'Anahtar=?',
        whereArgs: [s.ogretmenGorusKapsamAnahtari(b, 1, toplanti)],
      )).single['GuncellemeTarihi'];
      await yaz([y]);
      final ilk = await damga();
      await Future.wait(List.generate(100, (_) => yaz([y])));
      expect(await damga(), ilk);
      expect(await s.ogrenciGorusGecmisi(b, 1, 1), hasLength(1));
      final yeni = {
        ...y,
        'tarih': '2026-02-02T10:00:00Z',
        'ogrenciler': {'1': 'Yeni'},
      };
      await yaz([yeni]);
      await yaz([y]);
      await yaz([]);
      await expectLater(
        yaz([
          {...yeni, 'ogrenciler': {}},
          {
            ...y,
            'responseId': 'b',
            'ogrenciler': {'2': 'Hata'},
          },
        ]),
        throwsFormatException,
      );
      expect((await s.ogrenciGorusGecmisi(b, 1, 1)).single.gorus, 'Yeni');
      await yaz([
        {...yeni, 'responseId': 'b'},
      ]);
      expect(await s.ogrenciGorusGecmisi(b, 1, 1), hasLength(2));
      await yaz([
        {...yeni, 'tarih': '2026-02-03T10:00:00Z', 'ogrenciler': {}},
      ]);
      expect(await s.ogrenciGorusGecmisi(b, 1, 1), hasLength(1));
      for (final islem in ['Kapat', 'Tamamla', 'Arşivle']) {
        await s.ogretmenGorusYonet(
          b,
          1,
          toplanti,
          requestId: 'a' * 32,
          formId: 'form_1',
          islem: islem,
        );
      }
      expect(await s.ogrenciGorusGecmisi(b, 1, 1), hasLength(1));
    },
  );

  test(
    '10 toplantı, 15 öğretmen, 30 öğrenci ve fotoğrafsız geçmiş sorgusu',
    () async {
      for (var i = 3; i <= 31; i++) {
        await db.insert('Ogrenci', {
          'OkulNo': '$i',
          'Ad': 'Aynı',
          'Soyad': 'Ad',
          'OlusturmaTarihi': 'test',
        });
        await db.insert('OgrenciSinifKayit', {
          'OgrenciId': i,
          'SinifSubeId': 1,
          'EgitimOgretimYili': b.egitimOgretimYili,
          'OlusturmaTarihi': 'test',
        });
      }
      final ids = [1, for (var i = 3; i <= 31; i++) i];
      for (var i = 0; i < 10; i++) {
        toplanti = await s.kayitKaydet(
          b,
          1,
          tur: 'Toplanti',
          baslik: 'Toplantı $i',
          icerik: {},
        );
        final r = i.toString().padLeft(32, 'a');
        await s.ogretmenGorusIstegiKaydet(
          b,
          1,
          toplanti,
          hesap: 'test@okul.com',
          istek: {
            ...istek(),
            'requestId': r,
            'ogrenciler': [
              for (final id in ids)
                {'id': id, 'no': '$id', 'ad': 'Aynı Ad', 'foto': null},
            ],
          },
        );
        await s.ogretmenGorusSonucKaydet(
          b,
          1,
          toplanti,
          requestId: r,
          hesap: 'test@okul.com',
          sonuc: {...sonuc(r), 'formId': 'form_$i'},
        );
        final liste = [
          for (var j = 0; j < 15; j++)
            <String, dynamic>{
              'responseId': 'r$j',
              'ogretmen': 'Ad',
              'ders': 'Ders',
              'ogrenciler': {for (final id in ids) '$id': 'Görüş $id'},
            },
        ];
        await s.ogretmenGorusYonet(
          b,
          1,
          toplanti,
          requestId: r,
          formId: 'form_$i',
          yanitlar: [...liste, ...liste],
        );
      }
      for (final id in ids) {
        final liste = await s.ogrenciGorusGecmisi(b, 1, id);
        expect(liste, hasLength(150));
        expect(liste.every((g) => g.gorus == 'Görüş $id'), isTrue);
      }
    },
  );

  test(
    'kesik sayfa, bağlantı hatası ve silinmiş Google formu yereli değiştirmez',
    () async {
      await kaydet();
      var kod = 200;
      final google = OgretmenGorusGoogleService(
        client: MockClient((r) async {
          if (kod == 0) throw const SocketException('offline');
          return http.Response(
            jsonEncode({
              'done': true,
              'response': {
                'result': {
                  'protocol': 'okul-ogretmen-gorus/v1',
                  'requestId': 'a' * 32,
                  'formId': 'form_1',
                  'toplam': 2,
                  'nextOffset': null,
                  'yanitlar': [
                    {
                      'responseId': 'r1',
                      'tarih': '2026-12-01T10:00:00Z',
                      'ogretmen': 'Ad',
                      'ders': 'Ders',
                      'sinifGorusu': '',
                      'ogrenciler': {},
                    },
                  ],
                },
              },
            }),
            kod,
          );
        }),
      );
      final f = BilgiToplamaOgretmenGorusService(
        formlar: ortakFormlar(),
        kaynak: s,
        baglam: b,
        atamaId: 1,
        toplantiId: toplanti,
        google: google,
      );
      await s.ogretmenGorusYonet(
        b,
        1,
        toplanti,
        requestId: 'a' * 32,
        formId: 'form_1',
        yanitlar: [
          {
            'responseId': 'r1',
            'ogrenciler': {'1': 'Korunmalı'},
          },
        ],
      );
      final once = await s.ogretmenGorusDurumu(b, 1, toplanti);
      for (final status in [200, 404, 503, 0]) {
        kod = status;
        await expectLater(
          f.yanitlar('test', 'a' * 32, 'form_1'),
          throwsA(anything),
        );
        expect(await s.ogretmenGorusDurumu(b, 1, toplanti), once);
      }
    },
  );

  test('hassas kayıt ve kurumsal mod erişimi denetlenir', () async {
    await db.update(
      'RehberlikKayit',
      {'Hassas': 1},
      where: 'Id=?',
      whereArgs: [toplanti],
    );
    await expectLater(s.ogretmenGorusDurumu(b, 1, toplanti), throwsStateError);
    expect(
      await s.ogretmenGorusDurumu(b, 1, toplanti, hassasOnay: true),
      isNotEmpty,
    );
    mod = null;
    await expectLater(
      s.ogretmenGorusDurumu(b, 1, toplanti, hassasOnay: true),
      throwsStateError,
    );
  });
  testWidgets('fotoğraf küçültülür; URL kaynağı alınmaz', (tester) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const Color(0xff0055aa), ui.BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(500, 700);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      final r = await ogretmenGorusFotografi({
        'FotoVerisi': png!.buffer.asUint8List(),
      });
      expect(r!['mime'], 'image/png');
      expect(base64Decode(r['base64']!).length, lessThanOrEqualTo(102400));
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        base64Decode(r['base64']!),
      );
      final d = await ui.ImageDescriptor.encoded(buffer);
      expect(d.height, 240);
      expect(d.width, lessThan(240));
      d.dispose();
      buffer.dispose();
      await expectLater(
        ogretmenGorusFotografi({'DosyaYolu': 'https://example.com/a.png'}),
        throwsFormatException,
      );
    });
  });

  Future<void> bekle(WidgetTester t) async {
    for (var i = 0; i < 3; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  test(
    'ortak katalog eski toplantı formunu tek kayıtla gösterir ve kapsamı korur',
    () async {
      final f = ortakFormlar();
      final fb = await f.hazirla();
      expect(await f.ogretmenGorusFormlari(fb), isEmpty);
      expect(
        await f.ogretmenGorusFormlari(fb, yalnizKayitli: false),
        hasLength(1),
      );
      await kaydet();
      await kaydet();
      final liste = await f.ogretmenGorusFormlari(fb);
      expect(liste, hasLength(1));
      expect(liste.single['ToplantiId'], toplanti);
      expect(liste.single['Hazir'], true);
      expect(liste.single['SaltOkunur'], false);
      // Hassas toplantının başlığı ortak listede kilit açılmadan gösterilmez.
      await db.update(
        'RehberlikKayit',
        {'Hassas': 1},
        where: 'Id=?',
        whereArgs: [toplanti],
      );
      expect(await f.ogretmenGorusFormlari(fb), isEmpty);
      await db.update(
        'RehberlikKayit',
        {'Hassas': 0},
        where: 'Id=?',
        whereArgs: [toplanti],
      );
      await db.update('RehberlikAtama', {
        'BitisTarihi': '2000-01-02',
      }, where: 'RehberlikAtamaId=1');
      expect((await f.ogretmenGorusFormlari(fb)).single['SaltOkunur'], true);
      await db.update('OkulProfil', {'EgitimYili': '2027-2028'}, where: 'Id=1');
      await expectLater(f.ogretmenGorusFormlari(fb), throwsStateError);
    },
  );

  test(
    'görüş yanıtı kısmi silmede doğrulanır başarısız kayıt korunur',
    () async {
      await kaydet();
      final eski = [
        for (final id in ['r1', 'r2', 'r3', 'r4'])
          <String, dynamic>{
            'responseId': id,
            'ogretmen': 'Ders öğretmeni 1',
            'ders': 'Matematik',
            'tarih': '2026-01-01T10:00:00.000Z',
            'sinifGorusu': '',
            'ogrenciler': <String, String>{'1': 'Görüş'},
          },
      ];
      await s.ogretmenGorusYonet(
        b,
        1,
        toplanti,
        requestId: 'a' * 32,
        formId: 'form_1',
        yanitlar: eski,
      );
      final silinen = <String>{};
      final google = OgretmenGorusGoogleService(
        dagitim: 'test-deployment',
        client: MockClient((r) async {
          expect(r.url.host, 'script.googleapis.com');
          final args = jsonDecode(r.body) as Map;
          final function = args['function'];
          final params = args['parameters'] as List;
          Map<String, dynamic> yanit(Map<String, dynamic> y) => {
            'source': 'apps-script/v2',
            'formId': 'form_1',
            'responseId': y['responseId'],
            'submittedTime': y['tarih'],
            'answers': <Object?>[],
          };
          http.Response cevap(Map<String, dynamic> veri) => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'done': true,
                'response': {'result': veri},
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
          final kalan = eski.where((y) => !silinen.contains(y['responseId']));
          if (function == 'okulYanitlariOku') {
            expect(params, ['form_1']);
            final liste = kalan
                .where((y) => y['responseId'] != 'r4')
                .map(yanit)
                .toList();
            return cevap({
              'protocol': 'okul-yanitlar/v2',
              'implementation': 'native-response-2026-11-20',
              'formId': 'form_1',
              'complete': true,
              'count': liste.length,
              'responses': liste,
            });
          }
          if (function == 'okulOgretmenGorusYanitlari') {
            expect(params, ['a' * 32, 'form_1', 0]);
            return cevap({
              'protocol': 'okul-ogretmen-gorus/v1',
              'requestId': 'a' * 32,
              'formId': 'form_1',
              'toplam': kalan.length,
              'nextOffset': null,
              'yanitlar': [
                for (final y in kalan)
                  if (y['responseId'] == 'r3')
                    {...y, 'sinifGorusu': 'Düzenlendi'}
                  else
                    y,
              ],
            });
          }
          expect(function, 'okulYanitSil');
          final rid = params[1];
          expect(rid, anyOf('r1', 'r2'));
          expect(
            params[2],
            yanit(eski.singleWhere((y) => y['responseId'] == rid)),
          );
          if (rid == 'r2') return http.Response('{}', 403);
          silinen.add(rid as String);
          return cevap({
            'protocol': 'okul-yanit-sil/v2',
            'implementation': 'native-response-2026-11-20',
            'formId': 'form_1',
            'responseId': rid,
            'absent': true,
            'deleted': true,
          });
        }),
      );
      final f = BilgiToplamaOgretmenGorusService(
        formlar: ortakFormlar(),
        kaynak: s,
        baglam: b,
        atamaId: 1,
        toplantiId: toplanti,
        google: google,
      );
      final hatalar = await f.yanitlariSil('test', 'a' * 32, 'form_1', {
        'r1',
        'r2',
        'r3',
        'r4',
      });
      expect(hatalar, hasLength(3));
      expect(silinen, {'r1'});
      final v = (await s.ogretmenGorusDurumu(b, 1, toplanti))['form'] as Map;
      expect((v['yanitlar'] as List).map((y) => y['responseId']), [
        'r2',
        'r3',
        'r4',
      ]);
      await s.ogretmenGorusYonet(
        b,
        1,
        toplanti,
        requestId: 'a' * 32,
        formId: 'form_1',
        yanitlar: eski,
      );
      final tekrar =
          (await s.ogretmenGorusDurumu(b, 1, toplanti))['form'] as Map;
      expect((tekrar['yanitlar'] as List).map((y) => y['responseId']), [
        'r2',
        'r3',
        'r4',
      ]);
      expect(
        (await db.query('Ogrenci', where: 'OgrenciId=1')).single['AnneAdi'],
        'ÖZEL VELİ',
      );
      await expectLater(
        f.yanitlariSil('test', 'a' * 32, 'baska', {'r2'}),
        throwsStateError,
      );
    },
  );

  testWidgets(
    'ortak form listesinden mevcut öğretmen görüşü aynı şablonla açılır',
    (tester) async {
      await tester.runAsync(kaydet);
      await tester.pumpWidget(
        MaterialApp(home: BireyselBilgiToplamaScreen(service: ortakFormlar())),
      );
      await bekle(tester);
      expect(find.textContaining('Öğretmen görüşü • Taslak'), findsOneWidget);
      await tester.runAsync(
        () => tester.tap(find.text('9-1 • Sınıf toplantısı')),
      );
      await bekle(tester);
      expect(find.byType(OgretmenGorusFormScreen), findsOneWidget);
      expect(find.text('Mesaj at'), findsOneWidget);
      expect(find.textContaining('Fotoğraflı forma'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('yeni form öğretmen görüşü şablonu toplantıyı seçerek açılır', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: BireyselBilgiToplamaScreen(service: ortakFormlar())),
    );
    await bekle(tester);
    await tester.tap(find.text('Yeni Form'));
    await tester.pumpAndSettle();
    expect(find.text('Öğrenci ve veli bilgileri'), findsOneWidget);
    await tester.runAsync(
      () => tester.tap(find.text('Fotoğraflı öğretmen görüşü')),
    );
    await bekle(tester);
    expect(find.text('Toplantıyı seç'), findsOneWidget);
    await tester.runAsync(
      () => tester.tap(find.text('9-1 • Sınıf toplantısı')),
    );
    await bekle(tester);
    expect(find.byType(OgretmenGorusFormScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('yayımlama başarısızsa kayıt korunur ve mesajlaşma açılmaz', (
    tester,
  ) async {
    await tester.runAsync(kaydet);
    var yayinCagri = 0;
    final google = OgretmenGorusGoogleService(
      client: MockClient((r) async {
        if (jsonDecode(r.body)['function'] == 'okulOgretmenGorusYanitlari') {
          return http.Response('Çevrimdışı', 503);
        }
        yayinCagri++;
        expect(
          (jsonDecode(r.body) as Map)['function'],
          'okulOgretmenGorusErisimi',
        );
        return http.Response(
          jsonEncode({
            'done': true,
            'error': {'message': 'hata'},
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OgretmenGorusFormScreen(
          service: s,
          formService: ortakFormlar(),
          baglam: b,
          atamaId: 1,
          toplantiId: toplanti,
          mesajService: ms,
          google: google,
          hesapBagla: () async => (token: 'token', hesap: 'test@okul.com'),
        ),
      ),
    );
    await bekle(tester);
    await tester.runAsync(() => tester.tap(find.text('Mesaj at')));
    await bekle(tester);
    expect(yayinCagri, 1);
    expect(find.byType(MesajlasmaScreen), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, 1600));
    await bekle(tester);
    expect(find.textContaining('İşlem tamamlanamadı'), findsOneWidget);
    expect(
      (await tester.runAsync(
        () => s.ogretmenGorusDurumu(b, 1, toplanti),
      ))!['form'],
      isNotNull,
    );
    expect(acilan, isEmpty);
  });

  testWidgets(
    'fotoğraflı form hazırlanır, yalnız ders öğretmeniyle mesaj ön izlemesine geçilir',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var olustur = 0, yayinla = 0;
      final google = OgretmenGorusGoogleService(
        client: MockClient((r) async {
          final body = jsonDecode(r.body) as Map;
          final islev = body['function'];
          Map<String, dynamic> result;
          if (islev == 'okulOgretmenGorusKurulumKontrol') {
            result = {
              'protocol': 'okul-ogretmen-gorus/v1',
              'ready': true,
              'version': 1,
            };
          } else if (islev == 'okulOgretmenGorusFormOlustur') {
            olustur++;
            final g = (body['parameters'] as List).single as Map;
            expect((g['ogrenciler'] as List).length, 1);
            expect((g['ogrenciler'] as List).single['foto'], isNull);
            expect(jsonEncode(g), isNot(contains('ÖZEL VELİ')));
            result = sonuc('${g['requestId']}');
          } else if (islev == 'okulOgretmenGorusErisimi') {
            return _scriptSonucu(
              _erisilebilir((body['parameters'] as List).first),
            );
          } else {
            expect(islev, 'okulOgretmenGorusYayinla');
            yayinla++;
            expect((body['parameters'] as List).last, _erisilen);
            result = {
              ...sonuc('${(body['parameters'] as List).first}', yayin: true),
              'dogrulananAlicilar': _erisilen,
            };
          }
          return http.Response(
            jsonEncode({
              'done': true,
              'response': {'result': result},
            }),
            200,
          );
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: OgretmenGorusFormScreen(
            service: s,
            baglam: b,
            atamaId: 1,
            toplantiId: toplanti,
            mesajService: ms,
            google: google,
            hesapBagla: () async => (token: 'token', hesap: 'test@okul.com'),
          ),
        ),
      );
      await bekle(tester);
      expect(find.text('1 öğretmen seçili'), findsOneWidget);
      expect(find.textContaining('Ders öğretmeni 2'), findsNothing);
      final metin = find.byKey(const ValueKey('ogretmen-gorus-mesaj'));
      await tester.scrollUntilVisible(
        metin,
        180,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axis == Axis.vertical,
            )
            .first,
      );
      await tester.enterText(metin, 'Özel öğretmen mesajı\n{FormBaglantisi}');
      await tester.runAsync(() => tester.tap(find.text('Mesaj at')));
      await bekle(tester);
      await bekle(tester);
      expect(olustur, 1);
      expect(find.text('Öğretmenlere gönder'), findsNothing);
      expect(find.text('Google Form erişimi'), findsOneWidget);
      await tester.runAsync(() => tester.tap(find.text('Onayla')));
      await bekle(tester);
      expect(yayinla, 1);
      expect(find.byType(MesajlasmaScreen), findsOneWidget);
      final akis = tester.widget<MesajlasmaScreen>(
        find.byType(MesajlasmaScreen),
      );
      expect(akis.gonderimOnizlemesiniAc, true);
      expect(akis.yalnizGonderimOnayi, true);
      expect(akis.takipPenceresi, true);
      expect(find.text('Yeni Mesaj'), findsNothing);
      expect(find.text('Gönderim Geçmişi'), findsNothing);
      expect(find.text('Ön İzle ve Onayla'), findsNothing);
      expect(find.text('Mesajı gönder'), findsOneWidget);
      expect(akis.baslangicMetni, startsWith('Özel öğretmen mesajı'));
      expect(akis.baslangicMetni, isNot(contains('{FormBaglantisi}')));
      expect(
        find.textContaining(
          'https://docs.google.com/forms/d/e/form_1/viewform',
        ),
        findsWidgets,
      );
      expect(find.textContaining('Ders öğretmeni 2'), findsNothing);
      expect(acilan, isEmpty); // Ön izleme gönderim yapmaz.
      await tester.tap(find.text('WhatsApp ile gönder'));
      await bekle(tester);
      expect(acilan, hasLength(1));
      expect(acilan.single, startsWith('905321112231|'));
      expect(
        acilan.single,
        contains('https://docs.google.com/forms/d/e/form_1/viewform'),
      );
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'telefon ön izlemesi eksikleri ayırır ve tekrar numarayı birleştirir',
    () {
      MesajKisi kisi(String id, String tel) => MesajKisi(
        tur: MesajKisiTuru.ogretmen,
        kisiId: id,
        sinifId: 1,
        ad: id,
        telefon: tel,
        aciklama: '9-1',
      );
      final p = MesajKisiOnIzleme([
        kisi('1', '05321112233'),
        kisi('2', '+90 532 111 22 33'),
        kisi('3', ''),
        kisi('4', 'yanlış'),
      ]);
      expect(p.telefonGruplari.length, 1);
      expect(p.gecersizler.length, 2);
      expect(MesajKisiOnIzleme([kisi('1', '')]).telefonGruplari, isEmpty);
    },
  );
  testWidgets('tümünü kaldır uyarır; Google hatası mesajlaşmayı engeller', (
    tester,
  ) async {
    var googleCagri = 0;
    final google = OgretmenGorusGoogleService(
      client: MockClient((r) async {
        googleCagri++;
        return http.Response(
          jsonEncode({
            'done': true,
            'error': {'message': 'hata'},
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OgretmenGorusFormScreen(
          service: s,
          baglam: b,
          atamaId: 1,
          toplantiId: toplanti,
          mesajService: ms,
          google: google,
          hesapBagla: () async => (token: 'token', hesap: 'test@okul.com'),
        ),
      ),
    );
    await bekle(tester);
    await tester.ensureVisible(find.text('Alıcı öğretmenler'));
    await tester.tap(find.text('Alıcı öğretmenler'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Öğretmen listesi (1/1 seçili)'));
    await tester.tap(find.text('Öğretmen listesi (1/1 seçili)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Seçimi kaldır'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seçimi kaldır'));
    await tester.pump();
    await tester.tap(find.text('Mesaj at'));
    await bekle(tester);
    expect(find.text('Lütfen en az bir öğretmen seçin.'), findsOneWidget);
    expect(googleCagri, 0);
    expect(find.byType(MesajlasmaScreen), findsNothing);
    await tester.ensureVisible(find.text('Görünenleri seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Görünenleri seç'));
    await tester.pump();
    await tester.runAsync(() => tester.tap(find.text('Mesaj at')));
    await bekle(tester);
    expect(find.byType(MesajlasmaScreen), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, 1600));
    await bekle(tester);
    expect(find.textContaining('İşlem tamamlanamadı'), findsOneWidget);
    expect(googleCagri, greaterThan(0));
    expect(acilan, isEmpty);
  });
  testWidgets(
    'üç sekmenin işlemleri ve ön izleme dar ekranda sabit alt çubuktadır',
    (tester) async {
      await tester.runAsync(kaydet);
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: w!,
          ),
          home: OgretmenGorusFormScreen(
            service: s,
            baglam: b,
            atamaId: 1,
            toplantiId: toplanti,
            mesajService: ms,
          ),
        ),
      );
      await bekle(tester);
      final bar = find.byKey(const ValueKey('gorus-alt-islemler'));
      final preview = find.byKey(const ValueKey('gorus-form-onizleme'));
      final rect = tester.getRect(bar);
      expect(find.descendant(of: bar, matching: preview), findsOneWidget);
      expect(
        find.descendant(of: bar, matching: find.text('Mesaj at')),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.byType(ListView).first).bottom,
        lessThanOrEqualTo(rect.top),
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.getRect(bar), rect);
      await tester.drag(find.byType(ListView).first, const Offset(0, 1600));
      await tester.pumpAndSettle();
      for (final tab in ['Yanıtlar', 'Değerlendirme']) {
        await tester.ensureVisible(find.widgetWithText(Tab, tab));
        await tester.tap(find.widgetWithText(Tab, tab));
        await tester.pumpAndSettle();
        expect(find.descendant(of: bar, matching: preview), findsOneWidget);
        expect(tester.getRect(bar), rect);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byTooltip('Form işlemleri'));
      await tester.pumpAndSettle();
      expect(find.text('Yanıt alımını kapat'), findsOneWidget);
      expect(find.text('Tamamlandı olarak işaretle'), findsOneWidget);
      expect(acilan, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('geçmiş formda gönderme yok; büyük yazıda taşma yok', (
    tester,
  ) async {
    await tester.runAsync(kaydet);
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: w!,
        ),
        home: OgretmenGorusFormScreen(
          service: s,
          baglam: b,
          atamaId: 1,
          toplantiId: toplanti,
          saltOkunur: true,
        ),
      ),
    );
    await bekle(tester);
    expect(find.text('Öğretmenlere gönder'), findsNothing);
    expect(find.byTooltip('Form işlemleri'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'hatırlatma ad eşleştirmesi Türkçe harf, boşluk ve tekrar yanıtları korur',
    () {
      MesajKisi ogretmen(String id, String ad) => MesajKisi(
        tur: MesajKisiTuru.ogretmen,
        kisiId: id,
        sinifId: 1,
        ad: ad,
        telefon: '05321112231',
        aciklama: '9-1 • Matematik',
      );
      final ids = BilgiToplamaOgretmenGorusService.yanitlayanOgretmenIdleri(
        [
          ogretmen('1', 'IŞIK İPEK'),
          ogretmen('2', 'Ayşe Demir'),
          ogretmen('3', 'Ali Kaya'),
        ],
        [
          {'ogretmen': '  ışık   ipek '},
          {'ogretmen': 'Ayşe Demir'},
          {'ogretmen': 'Ayşe Demir'},
          {'ogretmen': ''},
          {'ogretmen': 'Bilinmeyen kişi'},
        ],
      );
      expect(ids, {'1', '2'});
      final eslesme = BilgiToplamaOgretmenGorusService.hatirlatmaEslesmesi(
        [
          ogretmen('1', 'IŞIK İPEK'),
          ogretmen('4', 'ışık ipek'),
          ogretmen('2', 'Ayşe Demir'),
          ogretmen('3', 'Ali Kaya'),
        ],
        [
          {'ogretmen': '  ışık  ipek '},
          {'ogretmen': 'Ayşe Demir'},
        ],
      );
      expect(eslesme.tekil, {'2'});
      expect(eslesme.belirsiz, {'1', '4'});
    },
  );

  for (final genislik in [390.0, 320.0]) {
    testWidgets('yeni görünüm seçim modu ve rapor geçişi $genislik', (
      tester,
    ) async {
      await tester.runAsync(kaydet);
      await tester.runAsync(
        () => s.ogretmenGorusYonet(
          b,
          1,
          toplanti,
          requestId: 'a' * 32,
          formId: 'form_1',
          yanitlar: [
            {
              'responseId': 'r1',
              'ogretmen': 'Ayşe Yılmaz',
              'ders': 'Matematik',
              'sinifGorusu':
                  'Sınıfın derse katılımı iyi. Problem çözme çalışmaları desteklenmeli.',
              'ogrenciler': {
                '1':
                    'Ödevlerini düzenli yapıyor; işlem hataları üzerinde çalışmalı.',
              },
            },
            {
              'responseId': 'r2',
              'ogretmen': 'Mehmet Kaya',
              'ders': 'Türk Dili ve Edebiyatı',
              'sinifGorusu': 'Okuma etkinliklerine ilgi yüksek.',
              'ogrenciler': {'1': 'Sözlü anlatımı güçlü.'},
            },
          ],
        ),
      );
      await tester.binding.setSurfaceSize(Size(genislik, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      if (const bool.fromEnvironment('GORUS_GORSEL')) {
        await tester.runAsync(() async {
          for (final family in ['NotoSans', 'Roboto']) {
            await (FontLoader(family)..addFont(
                  rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
                ))
                .load();
          }
          await (FontLoader('MaterialIcons')..addFont(
                File(
                  'C:/src/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
                ).readAsBytes().then((v) => ByteData.sublistView(v)),
              ))
              .load();
        });
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorSchemeSeed: const Color(0xff1565c0)),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: TextScaler.linear(genislik == 320 ? 1.8 : 1),
            ),
            child: w!,
          ),
          home: RepaintBoundary(
            key: const ValueKey('gorus-foto'),
            child: OgretmenGorusFormScreen(
              service: s,
              baglam: b,
              atamaId: 1,
              toplantiId: toplanti,
              mesajService: ms,
            ),
          ),
        ),
      );
      await bekle(tester);
      Future<void> foto(String ad) async {
        if (!const bool.fromEnvironment('GORUS_GORSEL')) return;
        await tester.pumpAndSettle();
        final render = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('gorus-foto')),
        );
        await tester.runAsync(() async {
          final img = await render.toImage(pixelRatio: 2);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          await Directory('build/gorus-tasarim').create(recursive: true);
          await File(
            'build/gorus-tasarim/$ad-$genislik.png',
          ).writeAsBytes(data!.buffer.asUint8List());
          img.dispose();
        });
      }

      await foto('ozet');
      await tester.tap(find.widgetWithText(Tab, 'Yanıtlar'));
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Rapor'), findsOneWidget);
      await foto('yanitlar');
      await tester.tap(find.text('Seç'));
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNWidgets(2));
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(find.text('Sil (1)'), findsOneWidget);
      await tester.tap(find.text('Seçimi bitir'));
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      await tester.ensureVisible(find.widgetWithText(Tab, 'Değerlendirme'));
      await tester.tap(find.widgetWithText(Tab, 'Değerlendirme'));
      await tester.pumpAndSettle();
      await foto('degerlendirme');
      expect(find.text('1 • Öğrenci1 Test'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final kayit =
          (await tester.runAsync(
                () => s.ogretmenGorusDurumu(b, 1, toplanti),
              ))!['form']
              as Map;
      expect((kayit['yanitlar'] as List).length, 2);
    });
  }

  for (final senaryo in ['tum-yanit', 'okuma-hatasi', 'bir-yanit']) {
    testWidgets('Hatırlat yalnız güncel yanıtsızlara gider: $senaryo', (
      t,
    ) async {
      final mb = await t.runAsync(ms.hazirla);
      await t.runAsync(
        () => ms.ogretmenIletisimKaydet(
          mb!,
          ad: 'Diğer öğretmen',
          telefon: '05321112239',
          sinifIdleri: {1},
          sinifIliskileriniDogruladim: true,
        ),
      );
      await t.runAsync(kaydet);
      var okumalar = 0;
      final google = OgretmenGorusGoogleService(
        client: MockClient((req) async {
          final body = jsonDecode(req.body) as Map;
          final fonksiyon = body['function'];
          Map<String, dynamic> result;
          if (fonksiyon == 'okulOgretmenGorusErisimi') {
            return _scriptSonucu(_erisilebilir('a' * 32));
          } else if (fonksiyon == 'okulOgretmenGorusYayinla') {
            result = {
              ...sonuc('a' * 32, yayin: true),
              'dogrulananAlicilar': _erisilen,
            };
          } else {
            expect(fonksiyon, 'okulOgretmenGorusYanitlari');
            okumalar++;
            if (senaryo == 'okuma-hatasi') {
              return http.Response('Erisim yok', 503);
            }
            result = {
              'protocol': 'okul-ogretmen-gorus/v1',
              'requestId': 'a' * 32,
              'formId': 'form_1',
              'nextOffset': null,
              'toplam': senaryo == 'tum-yanit' ? 2 : 1,
              'yanitlar': [
                {
                  'responseId': 'r1',
                  'tarih': '2026-10-31T12:00:00',
                  'ogretmen': 'Ders öğretmeni 1',
                  'ders': 'Matematik',
                  'sinifGorusu': 'Sınıf görüşü',
                  'ogrenciler': <String, dynamic>{},
                },
                if (senaryo == 'tum-yanit')
                  {
                    'responseId': 'r2',
                    'tarih': '2026-10-31T12:01:00',
                    'ogretmen': 'Diğer öğretmen',
                    'ders': 'Matematik',
                    'sinifGorusu': 'Diğer görüş',
                    'ogrenciler': <String, dynamic>{},
                  },
              ],
            };
          }
          return http.Response(
            jsonEncode({
              'done': true,
              'response': {'result': result},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      await t.pumpWidget(
        MaterialApp(
          home: OgretmenGorusFormScreen(
            service: s,
            baglam: b,
            atamaId: 1,
            toplantiId: toplanti,
            mesajService: ms,
            formService: ortakFormlar(),
            google: google,
            hesapBagla: () async => (token: 'token', hesap: 'test@okul.com'),
          ),
        ),
      );
      await bekle(t);
      await t.runAsync(() => t.tap(find.text('Hatırlat')));
      await bekle(t);
      await bekle(t);
      expect(find.text('Google Form erişimi'), findsOneWidget);
      await t.runAsync(() => t.tap(find.text('Onayla')));
      await bekle(t);
      expect(okumalar, greaterThan(0));
      expect(acilan, isEmpty);
      if (senaryo == 'tum-yanit') {
        expect(find.byType(MesajlasmaScreen), findsNothing);
        expect(
          find.textContaining('Hatırlatma gönderilecek öğretmen yok'),
          findsOneWidget,
        );
      } else if (senaryo == 'okuma-hatasi') {
        expect(find.byType(MesajlasmaScreen), findsNothing);
        expect(
          find.textContaining('Google bağlantısı başarısız'),
          findsOneWidget,
        );
      } else {
        expect(
          find.byType(MesajlasmaScreen),
          findsOneWidget,
          reason: t
              .widgetList<Text>(find.byType(Text))
              .map((w) => w.data)
              .join(' | '),
        );
        final akis = t.widget<MesajlasmaScreen>(find.byType(MesajlasmaScreen));
        final adaylar = await t.runAsync(
          () => ms.aliciAdaylari(mb!, tur: MesajKisiTuru.ogretmen, sinifId: 1),
        );
        final yanitsiz = adaylar!.singleWhere((k) => k.ad == 'Diğer öğretmen');
        expect(akis.baslangicOgretmenIdleri, {yanitsiz.kisiId});
        expect(akis.baslangicMetni, startsWith('Hatırlatma: '));
        await t.runAsync(() => t.tap(find.text('WhatsApp ile gönder')));
        await bekle(t);
        await bekle(t);
        expect(acilan, hasLength(1));
        expect(acilan.single, startsWith('905321112239|Hatırlatma: '));
      }
      final scherm = find.byType(MesajlasmaScreen);
      if (scherm.evaluate().isNotEmpty) {
        await t.runAsync(() async {
          Navigator.of(t.element(scherm)).pop();
        });
        await bekle(t);
        await bekle(t);
      }
      await t.pumpWidget(const SizedBox.shrink());
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
