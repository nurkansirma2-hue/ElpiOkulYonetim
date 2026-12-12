import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/database/ders_uygulama_kontrol_gecisi.dart';
import 'package:elpi_okul_yonetim/models/odev_kontrol.dart';
import 'package:elpi_okul_yonetim/models/ders_uygulama.dart';
import 'package:elpi_okul_yonetim/screens/ders_uygulama_screen.dart';
import 'package:elpi_okul_yonetim/services/bireysel_odev_kontrol_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_liste_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_profil_service.dart';
import 'package:elpi_okul_yonetim/screens/odev_kontrol_detay_screen.dart';
import 'package:elpi_okul_yonetim/widgets/ogrenci_foto_widget.dart';
import 'package:elpi_okul_yonetim/widgets/odev_gorunum.dart';
import 'package:elpi_okul_yonetim/widgets/odev_islem_menusu.dart';
import 'support/windows_memory_database.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in ['NotoSans', 'Roboto', 'Ahem']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  late Database db;
  late BireyselListeOturumu oturum;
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
    for (final id in [1, 2]) {
      await db.insert('SinifSube', {
        'SinifSubeId': id,
        'SinifKodu': '9-${id == 1 ? 'C' : 'D'}',
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('DersProgrami', {
        'SinifSubeId': id,
        'DersId': 1,
        'DersSaatiId': 1,
        'Gun': id == 1 ? 'Pazartesi' : 'Salı',
        'OgretmenProfilId': 1,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('Ogrenci', {
        'OgrenciId': id,
        'OkulNo': '$id',
        'Ad': 'Öğrenci',
        'Soyad': '$id',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': id,
        'SinifSubeId': id,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
    }
    oturum = await BireyselOdevKontrolService.hazirla();
  });
  tearDown(LocalDatabase.instance.close);

  Future<int> gorev(OdevGorevTuru tur) =>
      BireyselOdevKontrolService.gorevOlustur(
        oturum,
        sinifSubeId: 1,
        dersId: 1,
        gorevTuru: tur,
        baslik: 'Değerlendirme çalışması',
        baslangicTarihi: DateTime(2026, 9, 1),
        ogrenciIdleri: [1],
        kontrolBaslat: true,
      );

  Future<void> ac(
    WidgetTester t,
    int id, {
    double width = 390,
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('tablo-gorsel'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AnaSayfaTemasi.mavi.olustur(brightness),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: OdevKontrolDetayScreen(
            key: UniqueKey(),
            oturum: oturum,
            odevId: id,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tikla(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> sonucSec(WidgetTester t, OdevKontrolDurumu d) async {
    await tikla(t, find.byKey(const ValueKey('sonuc-sec-1')));
    await tikla(t, find.byKey(ValueKey('durum-1-${d.name}')));
  }

  Future<void> kaydet(WidgetTester t) =>
      tikla(t, find.widgetWithText(FilledButton, 'Kaydet'));

  Future<void> foto(WidgetTester t, String ad) async {
    if (!const bool.fromEnvironment('ODEV_TABLO_GORSEL')) return;
    await t.runAsync(() async {
      final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('tablo-gorsel')),
      );
      final img = await boundary.toImage(pixelRatio: 2);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      await Directory('build/odev_tablo_gorsel').create(recursive: true);
      await File(
        'build/odev_tablo_gorsel/$ad.png',
      ).writeAsBytes(data!.buffer.asUint8List());
      img.dispose();
    });
  }

  for (final tur in OdevGorevTuru.values) {
    testWidgets('${tur.name}: ortak yeni kontrol penceresi', (t) async {
      final id = await gorev(tur);
      await ac(t, id);
      Future<void> acYeniKontrol() async {
        await tikla(t, find.byTooltip('Ödev ve kontrol işlemleri'));
        await tikla(t, find.text('Yeni kontrol'));
        expect(find.byKey(const ValueKey('yeni-kontrol-tarihi')), findsOneWidget);
      }

      await acYeniKontrol();
      await tikla(t, find.text('Vazgeç'));
      expect(await BireyselOdevKontrolService.kontroller(oturum, id), hasLength(1));

      await acYeniKontrol();
      final asamali = tur == OdevGorevTuru.proje || tur == OdevGorevTuru.performans;
      if (asamali) {
        await tikla(t, find.text('Kontrolü oluştur'));
        expect(find.text('Aşama açıklaması girin.'), findsOneWidget);
      }
      await t.enterText(
        find.byKey(const ValueKey('yeni-kontrol-aciklamasi')),
        'Yeni değerlendirme',
      );
      await tikla(t, find.text('Kontrolü oluştur'));
      final kontroller = await BireyselOdevKontrolService.kontroller(oturum, id);
      expect(kontroller, hasLength(2));
      expect(kontroller.any((k) => k.aciklama == 'Yeni değerlendirme'), isTrue);
    });

    testWidgets('${tur.name}: sonuç, puan, boş ve sıfır kayıtları korunur', (
      t,
    ) async {
      final id = await gorev(tur);
      await ac(t, id);
      expect(find.byType(OgrenciFotoWidget), findsOneWidget);
      expect(find.byType(OdevKontrolBilgisi), findsOneWidget);
      expect(find.text('No: 1'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      final k = (await BireyselOdevKontrolService.kontroller(
        oturum,
        id,
      )).single;
      final f = find.byKey(const ValueKey('satir-puan-1'));
      await t.enterText(f, '11');
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
            .onPressed,
        isNull,
      );
      await t.enterText(f, '8');
      await t.pumpAndSettle();
      await kaydet(t);
      expect(
        (await BireyselOdevKontrolService.sonuclar(
          oturum,
          k.odevKontrolId,
        )).single.notDegeri,
        8,
      );
      await t.enterText(f, '');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await kaydet(t);
      expect(
        (await BireyselOdevKontrolService.sonuclar(
          oturum,
          k.odevKontrolId,
        )).single.durum,
        OdevKontrolDurumu.kontrolEdilmedi,
      );
      await t.enterText(f, '0');
      await t.pumpAndSettle();
      await kaydet(t);
      expect(
        (await BireyselOdevKontrolService.sonuclar(
          oturum,
          k.odevKontrolId,
        )).single.puan,
        0,
      );
      for (final d in OdevKontrolDurumu.hizli) {
        await sonucSec(t, d);
        await kaydet(t);
        final s = (await BireyselOdevKontrolService.sonuclar(
          oturum,
          k.odevKontrolId,
        )).single;
        expect(s.durum, d);
        expect(
          s.puan,
          d.degerlendirmeDisi ? null : OdevKontrolSonuc.hizliNot(d),
        );
      }
      await ac(t, id);
      expect(find.text('M Mazeretli'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('${tur.name}: tarihe göre seçim, açıklama ve geçmiş korunur', (
      t,
    ) async {
      final id = await gorev(tur);
      final enYeni = await BireyselOdevKontrolService.kontrolOlustur(
        oturum,
        id,
        kontrolTarihi: DateTime(2026, 12, 1),
        aciklama: 'Son değerlendirme',
      );
      final dahaEski = await BireyselOdevKontrolService.kontrolOlustur(
        oturum,
        id,
        kontrolTarihi: DateTime(2026, 10, 1),
        aciklama: 'Ara değerlendirme',
      );
      await ac(t, id);
      expect(find.text('Son değerlendirme'), findsOneWidget);
      expect(find.text('Kontrol tarihi: 01.12.2026'), findsOneWidget);
      final menu = t.widget<OdevKartIslemMenusu>(
        find.byType(OdevKartIslemMenusu),
      );
      expect(
        menu.gruplar.expand((grup) => grup.$2).map((islem) => islem.deger),
        isNot(contains('kontrolSec')),
      );
      await t.enterText(find.byKey(const ValueKey('satir-puan-1')), '7');
      await t.pumpAndSettle();
      await tikla(t, find.byKey(const ValueKey('odev-kontrol-secici')));
      final tiles = t
          .widgetList<PopupMenuItem<int>>(find.byType(PopupMenuItem<int>))
          .where((w) => w.key.toString().contains('kontrol-sec-'))
          .toList();
      expect(tiles.first.key, ValueKey('kontrol-sec-$enYeni'));
      expect(find.textContaining('2026-12-01'), findsNothing);
      expect(find.textContaining('. kontrol •'), findsNothing);
      await tikla(t, find.byKey(ValueKey('kontrol-sec-$dahaEski')));
      await tikla(t, find.text('Devam et'));
      expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('satir-puan-1')))
            .controller!
            .text,
        '7',
      );
      await kaydet(t);
      await tikla(t, find.byKey(const ValueKey('odev-kontrol-secici')));
      await tikla(t, find.byKey(ValueKey('kontrol-sec-$dahaEski')));
      expect(find.text('Kontrol tarihi: 01.10.2026'), findsOneWidget);
      expect(
        (await BireyselOdevKontrolService.sonuclar(oturum, enYeni)).single.puan,
        7,
      );
      expect(
        (await BireyselOdevKontrolService.sonuclar(
          oturum,
          dahaEski,
        )).single.puan,
        isNull,
      );
      await foto(t, tur.name);
      expect(t.takeException(), isNull);
    });
  }

  for (final tur in [OdevGorevTuru.proje, OdevGorevTuru.performans]) {
    testWidgets('${tur.name}: öğrenciye özgü ölçüt puanı kaydedilir', (
      t,
    ) async {
      final id = await gorev(tur);
      final k = (await BireyselOdevKontrolService.kontroller(
        oturum,
        id,
      )).single.odevKontrolId;
      await BireyselOdevKontrolService.degerlendirmeOlcutleriniKaydet(
        oturum,
        k,
        [
          {'Baslik': 'Planlama', 'AzamiPuan': 40},
        ],
      );
      await ac(t, id);
      await tikla(t, find.byKey(const ValueKey('asama-puan-1')));
      await t.enterText(find.byType(TextField).last, '30');
      await tikla(t, find.text('Puanları kaydet'));
      expect(
        (await BireyselOdevKontrolService.degerlendirmePuanlari(
          oturum,
          k,
        )).single['Puan'],
        30,
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('ders uygulamaları da tarihe göre açılır, adet puanı korunur', (
    t,
  ) async {
    final id = await BireyselOdevKontrolService.gorevOlustur(
      oturum,
      sinifSubeId: 1,
      dersId: 1,
      gorevTuru: OdevGorevTuru.rutinKontrol,
      dersUygulamalari: true,
      baslik: 'Ders Uygulamaları',
      baslangicTarihi: DateTime(2026, 9, 1),
      ogrenciIdleri: [1],
      kontrolBaslat: true,
    );
    final uid = await DersUygulamaIslemleri.uygulamaKaydet(oturum, id, 'Örnek');
    final yeni = await BireyselOdevKontrolService.kontrolOlustur(
      oturum,
      id,
      kontrolTarihi: DateTime(2026, 12, 1),
      aciklama: 'Güncel çalışma',
    );
    await BireyselOdevKontrolService.kontrolOlustur(
      oturum,
      id,
      kontrolTarihi: DateTime(2026, 10, 1),
      aciklama: 'Önceki çalışma',
    );
    await DersUygulamaIslemleri.adetKaydet(oturum, id, uid, 7);
    await DersUygulamaIslemleri.sonuclariKaydet(oturum, yeni, [
      UygulamaSonucGirdisi(
        1,
        uid,
        OdevKontrolDurumu.manuel,
        notDegeri: 9,
        yapilan: 6,
        adet: 7,
      ),
    ]);
    await ac(t, id);
    expect(find.byType(DersUygulamaScreen), findsOneWidget);
    expect(find.text('Güncel çalışma'), findsOneWidget);
    expect(find.text('Kontrol tarihi: 01.12.2026'), findsOneWidget);
    await tikla(t, find.byTooltip('Kontrol seç'));
    await tikla(t, find.text('Önceki çalışma'));
    expect(find.text('Kontrol tarihi: 01.10.2026'), findsOneWidget);
    final sonuc = (await DersUygulamaIslemleri.gecmis(
      oturum,
      id,
      kontrolId: yeni,
    )).single;
    expect(sonuc.adet, 7);
    expect(sonuc.puan! * 10, closeTo(85.7142857, .0001));
    expect(t.takeException(), isNull);
    await foto(t, 'ders-uygulamalari');
  });

  testWidgets('40 öğrenci, arama ve yalnız seçiliye toplu kayıt', (t) async {
    for (var i = 3; i <= 41; i++) {
      await db.insert('Ogrenci', {
        'OgrenciId': i,
        'OkulNo': '$i',
        'Ad': 'Öğrenci',
        'Soyad': '$i',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': i,
        'SinifSubeId': 1,
        'EgitimOgretimYili': oturum.yil,
        'OlusturmaTarihi': 'test',
      });
    }
    final id = await BireyselOdevKontrolService.gorevOlustur(
      oturum,
      sinifSubeId: 1,
      dersId: 1,
      gorevTuru: OdevGorevTuru.normalOdev,
      baslik: 'Kalabalık sınıf',
      baslangicTarihi: DateTime(2026, 9, 1),
      ogrenciIdleri: [1, ...List.generate(39, (i) => i + 3)],
      kontrolBaslat: true,
    );
    await ac(t, id, width: 320);
    await t.enterText(find.byType(TextField).first, 'Öğrenci 41');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('satir-puan-41')), findsOneWidget);
    expect(find.byKey(const ValueKey('satir-puan-1')), findsNothing);
    await tikla(t, find.byTooltip('Ödev ve kontrol işlemleri'));
    await tikla(t, find.text('Toplu İşlem'));
    await t.enterText(find.byKey(const ValueKey('toplu-ogrenci-ara')), 'Öğrenci 41');
    await t.pumpAndSettle();
    await tikla(t, find.byKey(const ValueKey('odev-ogrenci-sec-41')));
    await tikla(t, find.text('1 öğrenciye uygula'));
    await kaydet(t);
    final k = (await BireyselOdevKontrolService.kontroller(oturum, id)).single;
    final rows = await BireyselOdevKontrolService.sonuclar(
      oturum,
      k.odevKontrolId,
    );
    expect(rows, hasLength(40));
    expect(rows.singleWhere((s) => s.ogrenciId == 41).puan, 10);
    expect(
      rows.where((s) => s.ogrenciId != 41).every((s) => s.puan == null),
      isTrue,
    );
    expect(t.takeException(), isNull);
  });


  for (final uygulama in [false, true]) {
    testWidgets('referans: 12 öğrenci kompakt tablo, menü ve tam genişlik Kaydet $uygulama', (t) async {
      for (var i = 3; i <= 13; i++) {
        await db.insert('Ogrenci', {'OgrenciId': i, 'OkulNo': '${3000+i}',
          'Ad': 'Öğrenci', 'Soyad': 'Soyadı $i', 'OlusturmaTarihi': 'test'});
        await db.insert('OgrenciSinifKayit', {'OgrenciId': i, 'SinifSubeId': 1,
          'EgitimOgretimYili': oturum.yil, 'OlusturmaTarihi': 'test'});
      }
      final id = await BireyselOdevKontrolService.gorevOlustur(oturum,
        sinifSubeId: 1, dersId: 1,
        gorevTuru: uygulama ? OdevGorevTuru.rutinKontrol : OdevGorevTuru.normalOdev,
        dersUygulamalari: uygulama, baslik: 'Döngüler Uygulama Ödevi',
        baslangicTarihi: DateTime(2026, 11, 27),
        ogrenciIdleri: [1, ...List.generate(11, (i) => i + 3)], kontrolBaslat: true);
      final k = (await BireyselOdevKontrolService.kontroller(oturum, id)).single;
      if (uygulama) {
        final u = await DersUygulamaIslemleri.uygulamaKaydet(oturum, id, 'Döngüler Uygulama Ödevi');
        await DersUygulamaIslemleri.adetKaydet(oturum, id, u, 2);
        await DersUygulamaIslemleri.sonuclariKaydet(oturum, k.odevKontrolId,
          [UygulamaSonucGirdisi(1, u, OdevKontrolDurumu.yapti)]);
        await DersUygulamaKontrolGecisi.uygula(db);
      } else {
        await db.update('OdevKontrol', {'Aciklama': 'While Döngüsü • 1–5 Örnek', 'KontrolTarihi': '2026-11-28'},
          where: 'OdevKontrolId = ?', whereArgs: [k.odevKontrolId]);
        for (final aciklama in ['For Döngüsü • 1–3 Örnek', 'If–Else • Koşul Örnekleri']) {
          await BireyselOdevKontrolService.kontrolOlustur(oturum, id,
            kontrolTarihi: DateTime(2026, 11, 27), aciklama: aciklama);
        }
        await BireyselOdevKontrolService.sonuclariKaydet(oturum, k.odevKontrolId,
          [const OdevSonucGirdisi(ogrenciId: 1, durum: OdevKontrolDurumu.yapti, notDegeri: 10)]);
      }
      await ac(t, id);
      final first = find.byKey(ValueKey(uygulama ? 'uygulama-satir-1' : 'basit-${k.odevKontrolId}-1'));
      expect(t.getSize(first).height, lessThanOrEqualTo(42));
      final save = find.widgetWithText(FilledButton, 'Kaydet');
      expect(t.getSize(save).width, greaterThan(340));
      expect(find.text('Öğrenciler (12)'), findsOneWidget);
      await foto(t, uygulama ? 'referans-uygulama-12' : 'referans-normal-12');
      if (uygulama) {
        await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
        await tikla(t, find.text('Örnek Sayısı'));
        expect(find.byTooltip('Adeti artır'), findsOneWidget);
        await tikla(t, find.byTooltip('Adeti artır'));
        expect((await DersUygulamaIslemleri.uygulamalar(oturum, id)).single.adet, 3);
        expect(find.text('3'), findsOneWidget);
        await t.tapAt(const Offset(5, 5)); await t.pumpAndSettle();
      } else {
        await tikla(t, find.byKey(const ValueKey('odev-kontrol-secici')));
        await foto(t, 'kontroller-acik');
        expect(find.text('While Döngüsü • 1–5 Örnek'), findsNWidgets(2));
        await tikla(t, find.byKey(ValueKey('kontrol-sec-${k.odevKontrolId}')));
        await tikla(t, find.byTooltip('Ödev ve kontrol işlemleri'));
        for (final label in ['Ödev Ekle', 'Yeni kontrol', 'Tüm Ödevler', 'Kontrol açıklaması']) {
          expect(find.text(label), findsOneWidget);
        }
        await foto(t, 'referans-normal-menu');
        await tikla(t, find.text('Ödev Ekle'));
        expect(find.byKey(const ValueKey('odev-gorev-turu')), findsOneWidget);
        await t.pageBack(); await t.pumpAndSettle();
        expect(await db.query('OdevTanim'), hasLength(1));
      }
      expect(t.takeException(), isNull);
    });
  }

  for (final width in [320.0, 360.0, 390.0, 420.0, 800.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('tablo $width px $scale yazı ve uzun ad taşmaz', (t) async {
        final id = await gorev(OdevGorevTuru.performans);
        await db.update('Ogrenci', {
          'Ad': 'Çokuzunteksözcüklüöğrenciadı',
          'Soyad': 'Uzun Soyadı',
        });
        await ac(
          t,
          id,
          width: width,
          scale: scale,
          brightness: scale == 2 ? Brightness.dark : Brightness.light,
        );
        await tikla(t, find.byTooltip('Ödev ve kontrol işlemleri'));
        await tikla(t, find.text('Toplu İşlem'));
        await tikla(t, find.byKey(const ValueKey('odev-ogrenci-sec-1')));
        await tikla(t, find.text('1 öğrenciye uygula'));
        await kaydet(t);
        expect(t.takeException(), isNull);
        await foto(t, 'tablo-$width-$scale');
      });
    }
  }
}
