import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/database/ders_uygulama_kontrol_gecisi.dart';
import 'package:elpi_okul_yonetim/models/odev_kontrol.dart';
import 'package:elpi_okul_yonetim/models/ders_uygulama.dart';
import 'package:elpi_okul_yonetim/services/bireysel_odev_kontrol_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_liste_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_profil_service.dart';
import 'package:elpi_okul_yonetim/screens/odev_kontrol_detay_screen.dart';
import 'package:elpi_okul_yonetim/screens/odev_tanim_screen.dart';
import 'package:elpi_okul_yonetim/screens/ders_uygulama_screen.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';
import 'package:elpi_okul_yonetim/widgets/odev_islem_menusu.dart';
import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late BireyselListeOturumu o;
  late int gid, kid;
  late List<int> uygulamalar;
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
  setUp(() async {
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    db = await LocalDatabase.instance.database;
    await BireyselProfilService.kaydet(
      adSoyad: 'Öğretmen',
      brans: 'Bilişim',
      okulAdi: 'Okul',
      okulKisaAdi: 'O',
      egitimOgretimYili: '2026-2027',
      donem: 1,
      meslekPaketiAktif: false,
    );
    await db.insert('Ders', {
      'DersId': 1,
      'DersAdi': 'Programlama',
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
    for (final (id, ad, soyad) in [
      (1, 'Merve', 'Akyüz'),
      (2, 'Melike', 'Akyüz'),
      (3, 'İbrahim Alperen', 'Öztürk'),
    ]) {
      await db.insert('Ogrenci', {
        'OgrenciId': id,
        'OkulNo': '${1831 + id}',
        'Ad': ad,
        'Soyad': soyad,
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
      baslik: '10 D Ders Uygulamaları',
      baslangicTarihi: DateTime(2026, 11, 5),
      ogrenciIdleri: [1, 2, 3],
      kontrolBaslat: true,
    );
    kid = (await BireyselOdevKontrolService.kontroller(
      o,
      gid,
    )).single.odevKontrolId;
    uygulamalar = [];
    for (final ad in [
      'Değişkenler',
      'Veri Girişi',
      'If-Else',
      'Not Hesaplama',
      'Döngüler',
    ]) {
      uygulamalar.add(await DersUygulamaIslemleri.uygulamaKaydet(o, gid, ad));
    }
    await DersUygulamaIslemleri.sonuclariKaydet(o, kid, [
      for (final i in [0, 1, 2])
        UygulamaSonucGirdisi(
          1,
          uygulamalar[i],
          i == 2 ? OdevKontrolDurumu.kismen : OdevKontrolDurumu.yapti,
        ),
      for (var i = 0; i < 5; i++)
        UygulamaSonucGirdisi(
          2,
          uygulamalar[i],
          i == 1
              ? OdevKontrolDurumu.yapmadi
              : i == 4
              ? OdevKontrolDurumu.kismen
              : OdevKontrolDurumu.yapti,
        ),
    ]);
  });
  tearDown(LocalDatabase.instance.close);
  Future<void> ac(
    WidgetTester t, {
    double width = 390,
    double height = 900,
    double scale = 1,
    Brightness brightness = Brightness.light,
    Widget? home,
    bool detaylar = true,
  }) async {
    await DersUygulamaKontrolGecisi.uygula(db);
    t.view.physicalSize = Size(width, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('gorsel'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AnaSayfaTemasi.mavi.olustur(brightness),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(
              ctx,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home ?? OdevKontrolDetayScreen(oturum: o, odevId: gid),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tikla(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(
        f,
        150,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 500,
      );
    }
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> yukari(WidgetTester t) async {
    await t.drag(find.byType(CustomScrollView), const Offset(0, 4000));
    await t.pumpAndSettle();
  }

  Future<void> foto(WidgetTester t, String ad) async {
    if (!const bool.fromEnvironment('UYGULAMA_GORSEL')) return;
    await t.runAsync(() async {
      final b = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('gorsel')),
      );
      final im = await b.toImage(pixelRatio: 2);
      final bytes = await im.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/ders_uygulama_gorsel');
      await dir.create(recursive: true);
      await File(
        '${dir.path}/$ad.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      im.dispose();
    });
  }

  for (final width in [320.0, 420.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('sade uygulama menüsü $width $scale', (t) async {
        await ac(t, width: width, scale: scale, detaylar: false);
        expect(find.text('Öğrenciler (3)'), findsOneWidget);
        expect(find.text('Tümünü Aç'), findsNothing);
        expect(find.text('Tümünü Kapat'), findsNothing);
        expect(find.text('Uygulama Ekle'), findsNothing);
        final menu = find.byTooltip('Uygulama ve kontrol işlemleri');
        final secim = find.byType(DropdownButtonFormField<int>);
        expect(t.getTopLeft(menu).dx, greaterThan(t.getTopLeft(secim).dx));
        await foto(t, 'sade-sayfa-$width-$scale');
        await tikla(t, menu);
        for (final ad in ['Uygulama Ekle', 'Uygulamayı Yeniden Adlandır', 'Örnek Sayısı']) {
          expect(find.text(ad), findsOneWidget);
        }
        for (final ad in [
          'Tüm Uygulamalar',
          'Kontrol tarihi seç',
          'Değerlendirme geçmişi',
        ]) {
          expect(find.text(ad), findsNothing);
        }
        await foto(t, 'sade-menu-$width-$scale');
        await tikla(t, find.text('Örnek Sayısı'));
        expect(find.byTooltip('Adeti artır'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('uygulamaya özel kontroller ayrılır, boş kontrol eski notu taşımaz', (t) async {
    await DersUygulamaKontrolGecisi.uygula(db);
    final a = await DersUygulamaIslemleri.kontrolOlustur(o,gid,uygulamalar[0],
      kontrolTarihi:DateTime(2026,12,1),aciklama:'Değişkenler kontrolü');
    final b = await DersUygulamaIslemleri.kontrolOlustur(o,gid,uygulamalar[1],
      kontrolTarihi:DateTime(2026,12,1),aciklama:'Veri girişi kontrolü');
    await DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o,gid,uygulamalar[1],b,
      [UygulamaSonucGirdisi(1,uygulamalar[1],OdevKontrolDurumu.yapmadi)]);
    await ac(t);
    expect(find.text('Değişkenler kontrolü'),findsOneWidget);
    await tikla(t,find.byTooltip('Kontrol seç'));
    expect(find.text('Veri girişi kontrolü'),findsNothing);
    await foto(t,'uygulamaya-ozel-kontroller');
    await tikla(t,find.byKey(ValueKey('kontrol-sec-$a')));
    await tikla(t,find.byTooltip('Merve Akyüz: yapılan artır'));
    await yukari(t);
    await tikla(t,find.widgetWithText(FilledButton, 'Kaydet').last);
    expect((await DersUygulamaIslemleri.uygulamaGecmisi(o,gid,uygulamaId:uygulamalar[0],kontrolId:a)).single.yapilan,1);
    await tikla(t,find.byType(DropdownButtonFormField<int>));
    await tikla(t,find.text('2. Veri Girişi').last);
    expect(find.text('Veri girişi kontrolü'),findsOneWidget);
    await tikla(t,find.byTooltip('Kontrol seç'));
    expect(find.text('Değişkenler kontrolü'),findsNothing);
    await foto(t,'ikinci-uygulama-kontrolleri');
    await tikla(t,find.byKey(ValueKey('kontrol-sec-$b')));
    final bos = await DersUygulamaIslemleri.kontrolOlustur(o,gid,uygulamalar[1],
      kontrolTarihi:DateTime(2026,12,2),aciklama:'Boş yeni kontrol');
    await ac(t,home:DersUygulamaScreen(key:UniqueKey(),oturum:o,odevId:gid));
    await tikla(t,find.byType(DropdownButtonFormField<int>));
    await tikla(t,find.text('2. Veri Girişi').last);
    expect(find.text('Boş yeni kontrol'),findsOneWidget);
    expect(await DersUygulamaIslemleri.uygulamaGecmisi(o,gid,uygulamaId:uygulamalar[1],kontrolId:bos),isEmpty);
    expect(t.takeException(),isNull);
  });

  testWidgets('yeniden adlandırma menüleri kayıtları ve taslağı korur', (t) async {
    await ac(t,width:320,scale:2);
    await tikla(t,find.byTooltip('Uygulama ve kontrol işlemleri'));
    await tikla(t,find.text('Uygulamayı Yeniden Adlandır'));
    await t.enterText(find.byKey(const ValueKey('uygulama-adi')),'Yeni uygulama adı');
    await tikla(t,find.descendant(of:find.byType(AlertDialog),matching:find.widgetWithText(FilledButton,'Kaydet')));
    expect((await DersUygulamaIslemleri.uygulamalar(o,gid)).first.ad,'Yeni uygulama adı');
    await tikla(t,find.byTooltip('İbrahim Alperen Öztürk: yapılan artır'));
    await yukari(t);
    await tikla(t,find.byTooltip('Uygulama ve kontrol işlemleri'));
    await tikla(t,find.text('Kontrolü Yeniden Adlandır'));
    final kaydet = find.descendant(of:find.byType(AlertDialog),matching:find.widgetWithText(FilledButton,'Kaydet'));
    await tikla(t,kaydet);
    expect(find.text('Kontrol adı girin.'),findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('kontrol-yeni-adi')),'Değişkenler örnekleri');
    await tikla(t,kaydet);
    await yukari(t);
    await foto(t,'yeniden-adlandirma-kontrol');
    expect((await DersUygulamaIslemleri.kontroller(o,gid,uygulamalar.first)).single.aciklama,'Değişkenler örnekleri');
    expect(find.byTooltip('Değişkenler örnekleri'),findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton,'Kaydet').last).onPressed,isNotNull);
    expect((await DersUygulamaIslemleri.kontroller(o,gid,uygulamalar.first)).single.aciklama,'Değişkenler örnekleri');
    await foto(t,'yeniden-adlandirma');
    expect(t.takeException(),isNull);
  });

  testWidgets('basılı tutma tik kutularını açar, tümünü seç ve temizle veri değiştirmez', (t) async {
    await ac(t,width:320,scale:2);
    final once = await db.query('OdevUygulamaKontrolSonuc');
    final satir = find.byKey(const ValueKey('uygulama-satir-1'));
    await t.ensureVisible(satir); await t.pumpAndSettle();
    await t.longPress(satir); await t.pumpAndSettle();
    bool secili(int id) => t.widget<Checkbox>(find.byKey(ValueKey('uygulama-ogrenci-sec-$id'))).value!;
    expect(secili(1),isTrue);
    await yukari(t);
    final tumu = find.byKey(const ValueKey('uygulama-tumunu-sec'));
    await tikla(t,tumu);
    expect(find.text('3 öğrenci seçili'),findsOneWidget);
    await foto(t,'ogrenci-secimi');
    await tikla(t,tumu);
    expect(find.text('0 öğrenci seçili'),findsOneWidget);
    await tikla(t,find.byKey(const ValueKey('uygulama-ogrenci-sec-1')));
    expect(secili(1),isTrue);
    await yukari(t);
    await tikla(t,find.text('Seçimi temizle'));
    expect(find.text('0 öğrenci seçili'),findsOneWidget);
    await tikla(t,find.byTooltip('Seçimi kapat'));
    expect(find.byKey(const ValueKey('uygulama-tumunu-sec')),findsNothing);
    expect(await db.query('OdevUygulamaKontrolSonuc'),once);
    expect(t.takeException(),isNull);
  });

  testWidgets('aramada tümünü seç yalnız görüneni ekler, toplu kayıt yalnız seçiliye uygulanır', (t) async {
    await ac(t);
    final once = await db.query('OdevUygulamaKontrolSonuc');
    final satir = find.byTooltip('İbrahim Alperen Öztürk');
    await t.ensureVisible(satir); await t.pumpAndSettle();
    await t.longPress(satir); await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('uygulama-ogrenci-sec-3')),findsOneWidget);
    await yukari(t);
    await t.enterText(find.byKey(const ValueKey('uygulama-arama')),'Merve');
    await t.pumpAndSettle();
    await tikla(t,find.byKey(const ValueKey('uygulama-tumunu-sec')));
    expect(find.text('2 öğrenci seçili'),findsOneWidget);
    await tikla(t,find.widgetWithText(TextButton,'Toplu İşlem'));
    for (final id in [1,2,3]) {
      expect(t.widget<CheckboxListTile>(find.byKey(ValueKey('odev-ogrenci-sec-$id'))).value,id!=2);
    }
    await tikla(t,find.text('2 öğrenciye uygula'));
    expect(find.byKey(const ValueKey('uygulama-tumunu-sec')),findsNothing);
    await tikla(t,find.widgetWithText(FilledButton,'Kaydet').last);
    final sonra = await db.query('OdevUygulamaKontrolSonuc');
    expect(sonra.where((r)=>r['OgrenciId']==2).toList(),once.where((r)=>r['OgrenciId']==2).toList());
    final kayitlar = await DersUygulamaIslemleri.uygulamaGecmisi(o,gid,uygulamaId:uygulamalar.first,guncel:true);
    expect(kayitlar.singleWhere((r)=>r.ogrenciId==3).durum,OdevKontrolDurumu.yapti);
    expect(t.takeException(),isNull);
  });

  testWidgets('seçimden öğrenci çıkar iptalinde korur, onayda yalnız aktif katılımı kaldırır', (t) async {
    await ac(t,width:320,scale:2);
    final sonuclar = await db.query('OdevUygulamaKontrolSonuc');
    final eskiSonuclar = await db.query('OdevUygulamaSonuc');
    final ogrenciler = await db.query('Ogrenci');
    final satir = find.byKey(const ValueKey('uygulama-satir-1'));
    await t.ensureVisible(satir); await t.pumpAndSettle();
    await t.longPress(satir); await t.pumpAndSettle();
    await yukari(t);
    await tikla(t,find.text('Öğrenci Çıkar'));
    expect(find.text('Öğrencileri ödevden çıkar'),findsOneWidget);
    expect(find.textContaining('Merve Akyüz'),findsOneWidget);
    await tikla(t,find.text('İptal'));
    expect((await BireyselOdevKontrolService.katilimcilar(o,gid)).where((k)=>k.aktif),hasLength(3));
    await tikla(t,find.text('Öğrenci Çıkar'));
    await tikla(t,find.widgetWithText(FilledButton,'Çıkar'));
    final katilim = await BireyselOdevKontrolService.katilimcilar(o,gid);
    expect(katilim.singleWhere((k)=>k.ogrenciId==1).aktif,isFalse);
    expect(katilim.where((k)=>k.aktif).map((k)=>k.ogrenciId),unorderedEquals([2,3]));
    expect(await db.query('OdevUygulamaKontrolSonuc'),sonuclar);
    expect(await db.query('OdevUygulamaSonuc'),eskiSonuclar);
    expect(await db.query('Ogrenci'),ogrenciler);
    expect(find.text('Öğrenciler (2)'),findsOneWidget);
    expect(t.takeException(),isNull);
  });

  testWidgets('uygulama değişiminde vazgeçme seçimi ve notu korur', (t) async {
    await DersUygulamaKontrolGecisi.uygula(db);
    await DersUygulamaIslemleri.kontrolOlustur(o,gid,uygulamalar.first,
      kontrolTarihi:DateTime(2026,12,1),aciklama:'Taslak kontrol');
    await ac(t,width:320,scale:2);
    await tikla(t,find.byTooltip('Merve Akyüz: yapılan artır'));
    await yukari(t);
    await tikla(t,find.byType(DropdownButtonFormField<int>));
    await tikla(t,find.text('2. Veri Girişi').last);
    await tikla(t,find.text('Düzenlemeye devam et'));
    expect(t.widget<DropdownButtonFormField<int>>(find.byType(DropdownButtonFormField<int>)).initialValue,uygulamalar.first);
    expect(find.text('Taslak kontrol'),findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet').last).onPressed,isNotNull);
    await tikla(t,find.byType(DropdownButtonFormField<int>));
    await tikla(t,find.text('2. Veri Girişi').last);
    await tikla(t,find.text('Değişiklikleri bırak'));
    expect(t.widget<DropdownButtonFormField<int>>(find.byType(DropdownButtonFormField<int>)).initialValue,uygulamalar[1]);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet').last).onPressed,isNull);
    expect(t.takeException(),isNull);
  });

  testWidgets('seçili kontrolü silme iptali ve onayı kapsamı korur', (t) async {
    await DersUygulamaKontrolGecisi.uygula(db);
    final ilk = (await DersUygulamaIslemleri.kontroller(o,gid,uygulamalar.first)).single.odevKontrolId;
    final tarih = DateTime(2026, 11, 12);
    final silinecek = await DersUygulamaIslemleri.kontrolOlustur(
      o,
      gid,
      uygulamalar.first,
      kontrolTarihi: tarih,
    );
    await DersUygulamaIslemleri.uygulamaSonuclariniKaydet(o, gid, uygulamalar.first, silinecek, [
      UygulamaSonucGirdisi(1, uygulamalar.first, OdevKontrolDurumu.yapmadi),
    ]);
    final once = await db.query('OdevUygulamaKontrolSonuc');
    final uygulamaTanimlari = await db.query('OdevUygulama');
    await ac(t, width: 320, scale: 2);

    Future<void> onayiAc() async {
      await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
      await tikla(t, find.text('Seçili kontrolü sil'));
      expect(find.textContaining('12.11.2026 tarihli'), findsOneWidget);
    }

    await onayiAc();
    await tikla(t, find.widgetWithText(TextButton, 'Vazgeç'));
    expect(
      (await DersUygulamaIslemleri.kontroller(o, gid, uygulamalar.first))
          .map((k) => k.odevKontrolId),
      unorderedEquals([ilk, silinecek]),
    );
    expect(await db.query('OdevUygulamaKontrolSonuc'), once);

    await onayiAc();
    await tikla(t, find.widgetWithText(FilledButton, 'Kontrolü sil'));
    expect(
      (await DersUygulamaIslemleri.kontroller(o, gid, uygulamalar.first)).single.odevKontrolId,
      ilk,
    );
    expect(
      await db.query('OdevUygulamaKontrolSonuc'),
      once.where((r) => r['UygulamaKontrolId'] != silinecek).toList(),
    );
    expect(await db.query('OdevUygulama'), uygulamaTanimlari);
    expect(t.takeException(), isNull);
  });

  for (final kaydet in [false, true]) {
    testWidgets('ilk açılışta uygulama ekleme, kayıt=$kaydet', (t) async {
      final yeni = await BireyselOdevKontrolService.gorevOlustur(
        o, sinifSubeId: 1, dersId: 1,
        gorevTuru: OdevGorevTuru.rutinKontrol,
        dersUygulamalari: true, baslik: 'Yeni uygulama ödevi',
        baslangicTarihi: DateTime(2026, 11, 5), ogrenciIdleri: [1, 2, 3],
      );
      await ac(t, detaylar: false,
        home: DersUygulamaScreen(oturum: o, odevId: yeni));
      expect(find.widgetWithText(AlertDialog, 'Uygulama Ekle'), findsOneWidget);
      expect(find.text('Yeni Kontrol'), findsNothing);
      expect(find.text('Bir daha gösterme'), findsNothing);
      if (kaydet) {
        await t.enterText(find.byKey(const ValueKey('uygulama-adi')), 'İlk uygulama');
        await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
      } else {
        await tikla(t, find.text('Vazgeç'));
      }
      expect(await DersUygulamaIslemleri.uygulamalar(o, yeni), hasLength(kaydet ? 1 : 0));
      expect(await BireyselOdevKontrolService.kontroller(o, yeni), isEmpty);
      expect(await DersUygulamaIslemleri.gecmis(o, gid), hasLength(8));
      expect(find.widgetWithText(AlertDialog, 'Uygulama Ekle'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('yeni kontrol tarih ve açıklama kaydı, iptal geçmişi korur', (t) async {
    final once = await db.query('OdevUygulamaSonuc');
    await ac(t, detaylar: false);
    await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
    await tikla(t, find.text('Yeni kontrol'));
    expect(find.byKey(const ValueKey('yeni-kontrol-tarihi')), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('yeni-kontrol-aciklamasi')), 'İptal edilecek');
    await tikla(t, find.text('Vazgeç'));
    expect(await BireyselOdevKontrolService.kontroller(o, gid), hasLength(1));
    await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
    await tikla(t, find.text('Yeni kontrol'));
    await tikla(t, find.byKey(const ValueKey('yeni-kontrol-tarihi')));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tikla(t, find.text('OK'));
    final bugun = DateUtils.dateOnly(DateTime.now());
    await t.enterText(find.byKey(const ValueKey('yeni-kontrol-aciklamasi')), ' Taslak değerlendirmesi ');
    await tikla(t, find.text('Kontrolü oluştur'));
    final kontroller = await BireyselOdevKontrolService.kontroller(o, gid);
    expect(kontroller, hasLength(2));
    expect(kontroller.last.aciklama, 'Taslak değerlendirmesi');
    expect(kontroller.last.kontrolTarihi, bugun);
    expect(await db.query('OdevUygulamaSonuc'), once);
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 420.0]) {
    testWidgets('üst işlemler simgesi sabit kalır ve toplu işlem menüden açılır $width', (t) async {
      await ac(t, width: width, detaylar: false);
      final dugme = find.byTooltip('İşlemler');
      expect(find.ancestor(of: dugme, matching: find.byType(AppBar)), findsOneWidget);
      expect(find.text('Toplu İşlem'), findsNothing);
      final yer = t.getRect(dugme);
      await t.drag(find.byKey(const ValueKey('uygulama-icerik')), const Offset(0, -500));
      await t.pumpAndSettle();
      expect(t.getRect(dugme), yer);
      await yukari(t);
      await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
      await tikla(t, find.text('Toplu İşlem'));
      expect(find.byType(DropdownButton<OdevKontrolDurumu>), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final width in [320.0, 420.0]) {
    testWidgets('öğrenci işlemleri menüde, altta yalnız kaydet $width', (t) async {
      await ac(t, width: width, detaylar: false);
      expect(find.text('Öğrenci Ekle'), findsNothing);
      expect(find.text('Öğrenci Çıkar'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Kaydet'), findsOneWidget);
      await tikla(t, find.byType(OdevIslemMenusu));
      await tikla(t, find.text('Öğrenci İşlemleri'));
      expect(find.text('Öğrenci Ekle'), findsOneWidget);
      expect(find.text('Öğrenci Çıkar'), findsOneWidget);
      await tikla(t, find.text('Öğrenci Çıkar'));
      expect(find.widgetWithText(AlertDialog, 'Öğrenci Çıkar'), findsOneWidget);
      await tikla(t, find.text('Vazgeç'));
      expect(await BireyselOdevKontrolService.katilimcilar(o, gid), hasLength(3));
      expect(await DersUygulamaIslemleri.gecmis(o, gid), hasLength(8));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('yarım adet ekranda ve sayaç kaydında korunur', (t) async {
    await DersUygulamaIslemleri.adetKaydet(o, gid, uygulamalar.first, 5);
    await DersUygulamaIslemleri.sonuclariKaydet(o, kid, [
      UygulamaSonucGirdisi(1, uygulamalar.first, OdevKontrolDurumu.manuel,
          notDegeri: 5, yapilan: 2.5, adet: 5),
    ]);
    await ac(t, detaylar: false);
    expect(find.text('2,5 / 5'), findsOneWidget);
    await tikla(t, find.byTooltip('Merve Akyüz: yapılan artır'));
    expect(find.text('3,5 / 5'), findsOneWidget);
    await tikla(t, find.widgetWithText(OutlinedButton, 'Kaydet'));
    final kayit = (await DersUygulamaIslemleri.gecmis(o, gid, guncel: true,
        ogrenciId: 1)).firstWhere((s) => s.uygulamaId == uygulamalar.first);
    expect(kayit.yapilan, 3.5);
    expect(kayit.puan, 7);
    expect(t.takeException(), isNull);
  });
  testWidgets('referans görünüm ve telefon yerleşimi', (t) async {
    expect((await BireyselOdevKontrolService.listeOzeti(o))[gid], {
      'toplam': 15,
      'girilen': 8,
    });
    await ac(t, width: 1000, detaylar: false);
    expect(find.byType(DersUygulamaScreen), findsOneWidget);
    expect(find.text('Uygulama Listesi'), findsOneWidget);
    await foto(t, 'genis');
    await ac(
      t,
      home: DersUygulamaScreen(key: UniqueKey(), oturum: o, odevId: gid),
      detaylar: false,
    );
    await foto(t, 'telefon');
    expect(t.takeException(), isNull);
  });
  testWidgets('uygulama ayarları ana sayfa başlığıyla daralır ve seçimi korur', (t) async {
    await ac(t);
    final panel=find.byKey(const ValueKey('uygulama-ayarlari'));
    await tikla(t,find.byType(DropdownButtonFormField<int>));
    await tikla(t,find.text('2. Veri Girişi').last);
    await tikla(t,find.descendant(of:panel,matching:find.byTooltip('Daralt')));
    expect(find.text('Uygulama Ekle'),findsNothing);
    expect(find.text('Örnek Sayısı'),findsNothing);
    expect(find.text('Öğrenciler (3)'),findsOneWidget);
    await foto(t,'daraltilmis-ayarlar');
    await tikla(t,find.descendant(of:panel,matching:find.byTooltip('Genişlet')));
    await foto(t,'genisletilmis-ayarlar');
    expect(find.text('Uygulama Ekle'),findsOneWidget);
    expect(t.widget<DropdownButtonFormField<int>>(find.byType(DropdownButtonFormField<int>)).initialValue,uygulamalar[1]);
    expect(t.takeException(),isNull);
  });
  testWidgets('beş satırlı referans, yedi adet ve sabit kayıt alanı', (
    t,
  ) async {
    for (final id in [4, 5]) {
      await db.insert('Ogrenci', {
        'OgrenciId': id,
        'OkulNo': '${1831 + id}',
        'Ad': id == 4 ? 'Kerem' : 'Elif',
        'Soyad': id == 4 ? 'Demir' : 'Yılmaz',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': id,
        'SinifSubeId': 1,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
    }
    await BireyselOdevKontrolService.gorevGuncelle(
      o,
      gid,
      gorevTuru: OdevGorevTuru.rutinKontrol,
      baslik: 'Ders Uygulamaları',
      baslangicTarihi: DateTime(2026, 11, 5),
      ogrenciIdleri: [1, 2, 3, 4, 5],
    );
    await DersUygulamaIslemleri.adetKaydet(o, gid, uygulamalar[2], 7);
    await DersUygulamaIslemleri.sonuclariKaydet(o, kid, [
      for (final (id, sayi, durum) in [
        (1, 6, OdevKontrolDurumu.yapti),
        (2, 5, OdevKontrolDurumu.yapti),
        (3, 4, OdevKontrolDurumu.kismen),
        (4, 2, OdevKontrolDurumu.yapmadi),
        (5, 0, OdevKontrolDurumu.gelmedi),
      ])
        UygulamaSonucGirdisi(id, uygulamalar[2], durum, yapilan: sayi, adet: 7),
    ]);
    await ac(t, width: 472, height: 833, detaylar: false);
    await tikla(t, find.byType(DropdownButtonFormField<int>));
    await tikla(t, find.text('3. If-Else').last);
    for (final ad in [
      'Merve Akyüz',
      'Melike Akyüz',
      'İbrahim Alperen Öztürk',
      'Kerem Demir',
    ]) {
      await tikla(t, find.byTooltip('$ad: yapılan artır'));
    }
    await yukari(t);
    await tikla(t,find.descendant(of:find.byKey(const ValueKey('uygulama-ayarlari')),matching:find.byTooltip('Daralt')));
    expect(find.text('Değişiklik var (4)'), findsOneWidget);
    expect(find.text('85,7'), findsOneWidget);
    expect(find.text('42,9'), findsOneWidget);
    expect(
      t.getRect(find.byKey(const ValueKey('uygulama-satir-5'))).bottom,
      lessThanOrEqualTo(
        t.getRect(find.byKey(const ValueKey('uygulama-icerik'))).bottom,
      ),
    );
    await foto(t, 'referans-472');
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'sayaç puanı, sonuç değişimi ve yeniden açmada altı bölü yedi korunur',
    (t) async {
      await DersUygulamaIslemleri.adetKaydet(o, gid, uygulamalar.first, 7);
      await ac(t, detaylar: false);
      await tikla(t, find.byTooltip('Merve Akyüz: yapılan azalt'));
      expect(find.text('6 / 7'), findsOneWidget);
      expect(find.text('85,7'), findsOneWidget);
      final satir = find.byKey(const ValueKey('uygulama-satir-1'));
      await tikla(
        t,
        find.descendant(of: satir, matching: find.byType(OutlinedButton)),
      );
      await tikla(t, find.text('Yarı'));
      expect(find.text('6 / 7'), findsOneWidget);
      expect(find.text('85,7'), findsOneWidget);
      await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
      final sonuc = (await DersUygulamaIslemleri.gecmis(
        o,
        gid,
        guncel: true,
        ogrenciId: 1,
      )).firstWhere((s) => s.uygulamaId == uygulamalar.first);
      expect(sonuc.yapilan, 6);
      expect(sonuc.adet, 7);
      expect(sonuc.durum, OdevKontrolDurumu.kismen);
      await ac(
        t,
        detaylar: false,
        home: DersUygulamaScreen(key: UniqueKey(), oturum: o, odevId: gid),
      );
      expect(find.text('6 / 7'), findsOneWidget);
      expect(find.text('85,7'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  for (final boyut in [
    const Size(360, 800),
    const Size(420, 900),
    const Size(900, 450),
  ]) {
    testWidgets('sıkı düzen ve klavye $boyut boyutunda erişilebilir', (
      t,
    ) async {
      await ac(
        t,
        width: boyut.width,
        height: boyut.height,
        detaylar: false,
        home: DersUygulamaScreen(key: UniqueKey(), oturum: o, odevId: gid),
      );
      expect(t.takeException(), isNull);
      await tikla(t, find.text('Ara'));
      t.view.viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('programdan kaldırılmış dersin ödev düzenleme kartı açılır', (
    t,
  ) async {
    final g = await BireyselOdevKontrolService.gorevGetir(o, gid);
    await db.insert('Ders', {
      'DersId': 2,
      'DersAdi': 'Başka ders',
      'OlusturmaTarihi': 'test',
    });
    await db.update('DersProgrami', {'DersId': 2});
    await ac(
      t,
      home: OdevTanimScreen(oturum: o, gorev: g),
    );
    expect(find.widgetWithText(TextFormField, 'Başlık'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final scale in [1.0, 2.0]) {
    testWidgets('yeni ödev kartları 320 px $scale yazıda ve klavyede taşmaz', (
      t,
    ) async {
      await db.update('Ders', {'DersAdi': 'BİLGİSAYARLI TASARIM UYGULAMALARI'});
      await ac(
        t,
        width: 320,
        scale: scale,
        brightness: Brightness.dark,
        home: OdevTanimScreen(oturum: o),
      );
      expect(find.byKey(const ValueKey('odev-gorev-turu')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ogrenci-1')).hitTestable(),
        findsNothing,
      );
      await tikla(t, find.byKey(const ValueKey('odev-gorev-turu')));
      await tikla(t, find.text('Ders Uygulamaları').last);
      await tikla(t, find.widgetWithText(TextFormField, 'Başlık'));
      await t.enterText(
        find.widgetWithText(TextFormField, 'Başlık'),
        'Ders Uygulamaları',
      );
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('odev-kaydet')).hitTestable(),
        findsOneWidget,
      );
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await tikla(t, find.byKey(const ValueKey('odev-ogrenci-secimi')));
      await tikla(t, find.byKey(const ValueKey('ogrenci-1')));
      expect(find.text('2/3 seçili'), findsOneWidget);
      await tikla(t, find.byKey(const ValueKey('odev-donem')));
      await tikla(t, find.text('1. dönem').last);
      await foto(t, 'yeni-odev-dar-$scale');
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('yeni ödev görünümü ve normal tür kaydı', (t) async {
    await db.update('Ders', {'DersAdi': 'BİLGİSAYARLI TASARIM UYGULAMALARI'});
    await ac(
      t,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              ctx,
              MaterialPageRoute(builder: (_) => OdevTanimScreen(oturum: o)),
            ),
            child: const Text('Yeni Form'),
          ),
        ),
      ),
    );
    await tikla(t, find.text('Yeni Form'));
    await foto(t, 'yeni-odev-ust');
    await tikla(t, find.widgetWithText(TextFormField, 'Başlık'));
    await t.enterText(
      find.widgetWithText(TextFormField, 'Başlık'),
      'Kart düzeninde normal ödev',
    );
    await tikla(t, find.byKey(const ValueKey('odev-donem')));
    await tikla(t, find.text('1. dönem').last);
    await foto(t, 'yeni-odev-alt');
    await tikla(t, find.byKey(const ValueKey('odev-kaydet')));
    final kayit = (await db.query(
      'OdevTanim',
      where: 'Baslik=?',
      whereArgs: ['Kart düzeninde normal ödev'],
    )).single;
    expect(kayit['GorevTuru'], 'NormalOdev');
    expect(kayit['Donem'], 1);
    expect(kayit['DersUygulamalari'], 0);
    expect(
      await BireyselOdevKontrolService.katilimcilar(o, kayit['OdevId'] as int),
      hasLength(3),
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('özel puan sınırı ve son öğrenci sabit çubuğun altında kalmaz', (
    t,
  ) async {
    for (var id = 4; id <= 40; id++) {
      await db.insert('Ogrenci', {
        'OgrenciId': id,
        'OkulNo': '${2000 + id}',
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
    await BireyselOdevKontrolService.gorevGuncelle(
      o,
      gid,
      gorevTuru: OdevGorevTuru.rutinKontrol,
      baslik: '10 D Ders Uygulamaları',
      baslangicTarihi: DateTime(2026, 11, 5),
      ogrenciIdleri: List.generate(40, (i) => i + 1),
    );
    await ac(t);
    await tikla(
      t,
      find.byKey(ValueKey('uygulama-sonuc-1-${uygulamalar.first}')),
    );
    await tikla(t, find.text('Manuel puan'));
    await t.enterText(find.byKey(const ValueKey('uygulama-ozel-puan')), '11');
    await tikla(t, find.text('Uygula'));
    expect(find.text('0–10 arasında tam sayı girin.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('uygulama-ozel-puan')), '8');
    await tikla(t, find.text('Uygula'));
    await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
    expect(
      (await DersUygulamaIslemleri.gecmis(
        o,
        gid,
        ogrenciId: 1,
        guncel: true,
      )).first.notDegeri,
      8,
    );
    final son = find.byKey(const ValueKey('uygulama-ogrenci-40'));
    await tikla(t, son);
    expect(
      t.getRect(son).bottom,
      lessThanOrEqualTo(
        t.getRect(find.widgetWithText(FilledButton, 'Kaydet').last).top,
      ),
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('sonuç değişimi kaydedilir; yeniden açma, arama ve aç/kapat', (
    t,
  ) async {
    await ac(t);
    final sonuc = find.byKey(ValueKey('uygulama-sonuc-1-${uygulamalar.first}'));
    await tikla(t, sonuc);
    await tikla(t, find.text('Eksik'));
    expect(find.widgetWithText(FilledButton, 'Kaydet').last, findsOneWidget);
    await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
    expect(
      (await DersUygulamaIslemleri.gecmis(
        o,
        gid,
        guncel: true,
        ogrenciId: 1,
      )).first.durum,
      OdevKontrolDurumu.yapmadi,
    );
    await ac(
      t,
      home: DersUygulamaScreen(key: UniqueKey(), oturum: o, odevId: gid),
    );
    await tikla(t, find.text('Ara'));
    await tikla(t, find.byKey(const ValueKey('uygulama-arama')));
    await t.enterText(find.byKey(const ValueKey('uygulama-arama')), '1833');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('uygulama-ogrenci-1')), findsNothing);
    expect(find.byKey(const ValueKey('uygulama-ogrenci-2')), findsOneWidget);
    await tikla(t, find.text('Ara'));
    await yukari(t);
    await tikla(t, find.text('Tümünü Kapat'));
    expect(sonuc, findsNothing);
    await tikla(t, find.text('Tümünü Aç'));
    await tikla(t, sonuc);
    expect(t.takeException(), isNull);
  });
  testWidgets('uygulama ekle ve ad düzenle, tekrar adı engelle', (t) async {
    await ac(t);
    await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
    await tikla(t, find.text('Uygulama Ekle'));
    await t.enterText(
      find.byKey(const ValueKey('uygulama-adi')),
      'Fonksiyonlar',
    );
    await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
    expect(await DersUygulamaIslemleri.uygulamalar(o, gid), hasLength(6));
    await yukari(t);
    await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
    await tikla(t, find.text('Uygulamayı Yeniden Adlandır'));
    await t.enterText(
      find.byKey(const ValueKey('uygulama-adi')),
      'Veri Girişi',
    );
    await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
    expect(find.byKey(const ValueKey('uygulama-adi')), findsOneWidget);
    await t.enterText(
      find.byKey(const ValueKey('uygulama-adi')),
      'Yeni Değişkenler',
    );
    await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
    expect(
      (await DersUygulamaIslemleri.uygulamalar(o, gid)).first.ad,
      'Yeni Değişkenler',
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('yeni ödevden Ders Uygulamaları türü oluşturulur', (t) async {
    await ac(
      t,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              ctx,
              MaterialPageRoute(builder: (_) => OdevTanimScreen(oturum: o)),
            ),
            child: const Text('Yeni'),
          ),
        ),
      ),
    );
    await tikla(t, find.text('Yeni'));
    await t.enterText(
      find.widgetWithText(TextFormField, 'Başlık'),
      'Yeni Ders Uygulamaları',
    );
    await tikla(t, find.text('Diğer ayarlar'));
    await tikla(t, find.byKey(const ValueKey('odev-gorev-turu')));
    await tikla(t, find.text('Ders Uygulamaları').last);
    await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
    final rows = await db.query(
      'OdevTanim',
      where: 'Baslik=?',
      whereArgs: ['Ders Uygulamaları'],
    );
    expect(rows.single['DersUygulamalari'], 1);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'toplu işlem yalnız seçilen öğrenciye uygulanır, rapor ve bilgiler açılır',
    (t) async {
      await ac(t);
      await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
      await tikla(t, find.text('Toplu İşlem'));
      final sonucSecici=find.byType(DropdownButton<OdevKontrolDurumu>);
      final secenekler=t.widget<DropdownButton<OdevKontrolDurumu>>(sonucSecici).items!.map((e)=>e.value!.kayitDegeri).toList();
      for (final ad in ['Geldi','Muaf','Katilmadi']) { expect(secenekler, isNot(contains(ad))); }
      expect(secenekler,containsAll(['Gelmedi','Mazeretli','KontrolEdilmedi']));
      await tikla(
        t,
        find.widgetWithText(CheckboxListTile, 'İbrahim Alperen Öztürk'),
      );
      await tikla(t, find.text('1 öğrenciye uygula'));
      await tikla(t, find.widgetWithText(FilledButton, 'Kaydet').last);
      final rows = await DersUygulamaIslemleri.gecmis(o, gid, guncel: true);
      expect(
        rows.where((s) => s.ogrenciId == 3).single.durum,
        OdevKontrolDurumu.yapti,
      );
      expect(rows.where((s) => s.ogrenciId == 1), hasLength(3));
      await tikla(t, find.byType(OdevIslemMenusu));
      await tikla(t, find.text('Rapor'));
      expect(find.text('Uygulama raporu'), findsOneWidget);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      await tikla(t, find.byType(OdevIslemMenusu));
      await tikla(t, find.text('Bilgiler'));
      expect(find.text('Ödev bilgileri'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'geçmiş tarih seçimi, bekleyen değişiklik onayı ve menüde kayıtların korunması',
    (t) async {
      final k2 = await BireyselOdevKontrolService.kontrolOlustur(
        o,
        gid,
        kontrolTarihi: DateTime(2026, 11, 6),
      );
      await ac(t);
      await tikla(t, find.descendant(
        of: find.byKey(const ValueKey('uygulama-ayarlari')),
        matching: find.byTooltip('Genişlet'),
      ));
      await tikla(
        t,
        find.byKey(ValueKey('uygulama-sonuc-1-${uygulamalar.first}')),
      );
      await tikla(t, find.text('Eksik'));
      await yukari(t);
      await tikla(t, find.text('Puanlama'));
      await tikla(t, find.byKey(const ValueKey('uygulama-kontrol-sec')));
      await tikla(t, find.text('2026-11-05'));
      expect(find.text('Değişiklikler kaydedilmedi'), findsOneWidget);
      await tikla(t, find.text('Düzenlemeye devam et'));
      await tikla(t, find.text('Puanlama'));
      expect(find.text('2026-11-06'), findsOneWidget);
      await tikla(t, find.byKey(const ValueKey('uygulama-kontrol-sec')));
      await tikla(t, find.text('2026-11-05'));
      await tikla(t, find.text('Değişiklikleri bırak'));
      await tikla(t, find.text('Puanlama'));
      expect(find.text('2026-11-05'), findsOneWidget);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      await tikla(t, find.byType(OdevIslemMenusu));
      expect(find.text('Seçili kontrolü sil'), findsNothing);
      expect(
        t.widget<OdevIslemMenusu>(find.byType(OdevIslemMenusu))
            .islemler.map((item) => item.deger),
        ['bilgiler', 'rapor', 'toplu', 'yeni', 'gecmis', 'yonetim', 'duzenle', 'ogrenciler'],
      );
      expect(
        (await BireyselOdevKontrolService.kontroller(
          o,
          gid,
        )).map((k) => k.odevKontrolId),
        [kid, k2],
      );
      expect(await DersUygulamaIslemleri.gecmis(o, gid), hasLength(8));
      expect(await DersUygulamaIslemleri.uygulamalar(o, gid), hasLength(5));
      expect(t.takeException(), isNull);
    },
  );
  Future<void> yonetimiAc(WidgetTester t) async {
    await tikla(t, find.byType(OdevIslemMenusu));
    await tikla(t, find.text('Kontrol Yönetimi'));
  }

  testWidgets('yönetim dışında uygulama silme ve durum değiştirme yok', (t) async {
    await ac(t);
    void yonetimButonuYok() {
      expect(find.text('Sil'), findsNothing);
      expect(find.text('Pasifleştir'), findsNothing);
      expect(find.text('Aktifleştir'), findsNothing);
    }
    yonetimButonuYok();
    await tikla(t, find.byTooltip('Uygulama ve kontrol işlemleri'));
    yonetimButonuYok();
    await tikla(t, find.text('Uygulama Yönetimi'));
    expect(find.text('Pasifleştir'), findsWidgets);
    expect(find.text('Sil'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('silme iptali korur, onay kayıtsız uygulamayı siler', (t) async {
    final id = await DersUygulamaIslemleri.uygulamaKaydet(o, gid, 'Kayıtsız');
    await ac(t);
    final sil = find.byKey(ValueKey('uygulama-sil-$id'));
    await yonetimiAc(t);
    await tikla(t, sil);
    expect(find.text('Uygulamayı sil'), findsOneWidget);
    await tikla(t, find.text('Vazgeç'));
    expect(await DersUygulamaIslemleri.uygulamalar(o, gid), hasLength(6));
    await yonetimiAc(t);
    await tikla(t, sil);
    await tikla(t, find.widgetWithText(FilledButton, 'Sil'));
    expect(await DersUygulamaIslemleri.uygulamalar(o, gid), hasLength(5));
    expect(await DersUygulamaIslemleri.gecmis(o, gid), hasLength(8));
    expect(t.takeException(), isNull);
  });

  testWidgets('puanlı uygulamada onaydan sonra bile silme engellenir', (t) async {
    final once = await db.query('OdevUygulamaSonuc');
    await ac(t);
    await yonetimiAc(t);
    await tikla(t, find.byKey(ValueKey('uygulama-sil-${uygulamalar.first}')));
    await tikla(t, find.widgetWithText(FilledButton, 'Sil'));
    expect(find.textContaining('Kayıtları korumak'), findsOneWidget);
    expect(await db.query('OdevUygulamaSonuc'), once);
    expect(await DersUygulamaIslemleri.uygulamalar(o, gid), hasLength(5));
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 360.0, 390.0, 400.0, 420.0, 900.0]) {
    testWidgets('yönetim $width px büyük yazıda iki işlem de erişilebilir', (t) async {
      await ac(t, width: width, scale: 2, brightness: Brightness.dark);
      await yonetimiAc(t);
      final satir = find.byKey(ValueKey('uygulama-yonetim-${uygulamalar.first}'));
      expect(find.descendant(of: satir, matching: find.text('Pasifleştir')), findsOneWidget);
      expect(find.descendant(of: satir, matching: find.text('Sil')), findsOneWidget);
      await tikla(t, find.byKey(ValueKey('uygulama-sil-${uygulamalar.first}')));
      expect(find.text('Uygulamayı sil'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('pasifleştirme ve etkinleştirme geçmişi korur', (t) async {
    await ac(t);
    await tikla(t, find.byType(OdevIslemMenusu));
    await tikla(t, find.text('Kontrol Yönetimi'));
    await tikla(t, find.text('Pasifleştir').first);
    await tikla(t, find.text('Onayla'));
    expect(
      (await DersUygulamaIslemleri.uygulamalar(o, gid)).first.aktif,
      isFalse,
    );
    expect(await DersUygulamaIslemleri.gecmis(o, gid), hasLength(8));
    await tikla(t, find.byType(OdevIslemMenusu));
    await tikla(t, find.text('Kontrol Yönetimi'));
    await tikla(t, find.text('Aktifleştir'));
    await tikla(t, find.text('Onayla'));
    expect(
      (await DersUygulamaIslemleri.uygulamalar(o, gid)).first.aktif,
      isTrue,
    );
    expect(t.takeException(), isNull);
  });
  for (final scale in [1.0, 2.0]) {
    testWidgets('320 px $scale yazı ve 30 uygulama taşmaz', (t) async {
      for (var i = 6; i <= 30; i++) {
        await DersUygulamaIslemleri.uygulamaKaydet(
          o,
          gid,
          '$i. Uzun uygulama değerlendirmesi',
        );
      }
      await ac(t, width: 320, scale: scale, brightness: Brightness.dark);
      await tikla(
        t,
        find.byKey(ValueKey('uygulama-sonuc-1-${uygulamalar.first}')),
      );
      await tikla(t, find.text('Tam'));
      await foto(t, 'dar-$scale');
      expect(t.takeException(), isNull);
    });
  }
}
