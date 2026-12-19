import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:elpi_okul_yonetim/core/calisma_modu.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_bilgi_toplama_screen.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_ogrenci_islemleri_screen.dart';
import 'package:elpi_okul_yonetim/services/bireysel_bilgi_toplama_service.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';
import 'package:elpi_okul_yonetim/widgets/modul_ust_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'support/windows_memory_database.dart';

const _yil = '2026-2027';
const _goruntu = bool.fromEnvironment('FORM_LISTESI_GORSEL');
const _oncekiSurum = bool.fromEnvironment('FORM_LISTESI_ONCESI');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late BireyselBilgiToplamaService service;
  late BilgiToplamaOturumu baglam;

  setUpAll(() async {
    for (final aile in ['NotoSans', 'Roboto', 'Ahem']) {
      await (FontLoader(aile)
            ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf')))
          .load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'calisma_modu': CalismaModu.bireyselOgretmen.kayitDegeri,
    });
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    db = await LocalDatabase.instance.database;
    await db.insert('OkulProfil', {
      'Id': 1,
      'OkulId': 'ornek-okul',
      'OkulAdi': 'Örnek Okul',
      'OkulKisaAdi': 'ÖO',
      'EgitimYili': _yil,
      'Donem': 1,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('OgretmenProfil', {
      'AdSoyad': 'Örnek Öğretmen',
      'OkulAdi': 'Örnek Okul',
      'EgitimOgretimYili': _yil,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('SinifSube', {
      'SinifKodu': '9/C',
      'SinifSeviyesi': 9,
      'EgitimOgretimYili': _yil,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('Ogrenci', {
      'OkulNo': '101',
      'Ad': 'Örnek',
      'Soyad': 'Öğrenci',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('OgrenciSinifKayit', {
      'OgrenciId': 1,
      'SinifSubeId': 1,
      'EgitimOgretimYili': _yil,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('Ders', {
      'DersAdi': 'Örnek Ders',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'SiraNo': 1});
    await db.insert('DersProgrami', {
      'SinifSubeId': 1,
      'DersId': 1,
      'DersSaatiId': 1,
      'Gun': 'Pazartesi',
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': _yil,
      'OlusturmaTarihi': 'test',
    });
    service = BireyselBilgiToplamaService(
      databaseGetir: () async => db,
      modGetir: () async => CalismaModu.bireyselOgretmen,
    );
    baglam = await service.hazirla();
    final atama = await db.insert('RehberlikAtama', {
      'OkulId': baglam.okulId,
      'OgretmenProfilId': baglam.profilId,
      'SinifSubeId': 1,
      'EgitimOgretimYili': _yil,
      'BaslangicTarihi': '2026-09-01',
      'OlusturmaTarihi': 'test',
    });
    final toplanti = await db.insert('RehberlikKayit', {
      'AtamaId': atama,
      'Tur': 'Toplanti',
      'Baslik': 'Öğretmen Görüşü',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('UygulamaAyarlari', {
      'Anahtar':
          'ogretmen_gorus_v1:${jsonEncode([baglam.okulId, baglam.profilId, _yil, atama, toplanti])}',
      'Deger': jsonEncode({'yanitlar': <dynamic>[]}),
      'GuncellemeTarihi': 'test',
    });
    ModulUstBarBaglantisi.aktif = ModulUstBarBaglantisi(
      sahip: Object(),
      ayarlar: () async {},
      profil: () async {},
      bildirimler: () async {},
    );
  });

  tearDown(() async {
    ModulUstBarBaglantisi.aktif = null;
    await LocalDatabase.instance.close();
  });

  Future<void> ornekler() async {
    final a = await service.formOlustur(
      baglam,
      baslik: 'Öğrenci Tanıma Formu',
      sorular: [
        BilgiToplamaSorusu(
          anahtar: 'notlar',
          baslik: 'Örnek not',
          veriTuru: 'Metin',
        ),
      ],
    );
    final b = await service.formOlustur(
      baglam,
      baslik: 'Veli Bilgi Formu',
      sorular: [
        BilgiToplamaSorusu(
          anahtar: 'notlar',
          baslik: 'Örnek not',
          veriTuru: 'Metin',
        ),
      ],
    );
    await db.update(
      'BilgiToplamaForm',
      {'Durum': 'Aktif'},
      where: 'Id = ?',
      whereArgs: [a],
    );
    await db.update(
      'BilgiToplamaForm',
      {'Durum': 'Kapali'},
      where: 'Id = ?',
      whereArgs: [b],
    );
    for (final e in {
      a: {'yayinlandi': true},
      b: {'tamam': true, 'yayinAcik': false},
    }.entries) {
      await db.insert('UygulamaAyarlari', {
        'Anahtar': 'bilgi_form_yonetim:${e.key}',
        'Deger': jsonEncode(e.value),
        'GuncellemeTarihi': 'test',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> ac(
    WidgetTester t, {
    double w = 320,
    double scale = 1,
    bool koyu = false,
    bool bagimsiz = false,
    GlobalKey? key,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(w, 700);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AnaSayfaTemasi.mavi.olustur(
            koyu ? Brightness.dark : Brightness.light,
          ),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(c).push(
                  MaterialPageRoute<void>(
                    builder: (_) => bagimsiz
                        ? BireyselBilgiToplamaScreen(service: service)
                        : const BireyselOgrenciIslemleriScreen(
                            ogrenciler: Center(
                              child: Text('Öğrenci listesi yerinde'),
                            ),
                          ),
                  ),
                ),
                child: const Text('Modülü aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Modülü aç'));
    await t.pumpAndSettle();
    if (!bagimsiz) {
      await t.tap(find.byKey(const ValueKey('ogrenci-sekmesi-1')));
      await t.pumpAndSettle();
    }
  }

  Future<void> resim(WidgetTester t, GlobalKey key, String ad) async {
    if (!_goruntu) return;
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 1);
      final veri = await img.toByteData(format: ui.ImageByteFormat.png);
      final f = File('build/form-listesi/$ad.png');
      await f.parent.create(recursive: true);
      await f.writeAsBytes(veri!.buffer.asUint8List());
      img.dispose();
    });
  }

  if (_oncekiSurum) {
    testWidgets('eski form listesi görüntüsü', (t) async {
      await ornekler();
      final key = GlobalKey();
      await ac(t, key: key);
      await resim(t, key, 'once-320');
    });
    return;
  }

  final islemler = find.byTooltip('İşlemler');
  Future<void> menu(WidgetTester t, String ad) async {
    await t.tap(islemler);
    await t.pumpAndSettle();
    await t.tap(find.text(ad).hitTestable());
    await t.pumpAndSettle();
  }

  for (final (w, olcek, koyu) in [
    (320.0, 1.0, false),
    (320.0, 1.6, true),
    (360.0, 1.6, false),
    (390.0, 1.0, true),
    (420.0, 1.6, true),
    (800.0, 1.0, false),
  ]) {
    testWidgets('$w / $olcek: form listesi ve seçim alanı taşmaz', (t) async {
      await ornekler();
      final key = GlobalKey();
      await ac(t, w: w, koyu: koyu, scale: olcek, key: key);
      expect(find.text('3 form ·'), findsOneWidget);
      expect(find.text('1 bekleyen ·'), findsOneWidget);
      expect(find.text('1 tamamlanan'), findsOneWidget);
      expect(find.text('Durum: Tümü'), findsOneWidget);
      expect(find.text('Yeni Form').hitTestable(), findsOneWidget);
      expect(islemler.hitTestable(), findsOneWidget);
      expect(find.byKey(const ValueKey('ogrenci-baslik-toggle')), findsNothing);
      expect(t.takeException(), isNull);
      if (w == 320 && !koyu) await resim(t, key, 'liste-320');
      await menu(t, 'Form seç');
      expect(find.text('0 form seçildi'), findsOneWidget);
      expect(find.text('Yeni Form'), findsNothing);
      await menu(t, 'Tümünü seç');
      expect(find.text('2 form seçildi'), findsOneWidget);
      expect(find.text('9/C • Öğretmen Görüşü'), findsNothing);
      final bilgiNotu = find.text(
        'Öğretmen görüşü formları bu toplu seçime dahil değildir.',
      );
      expect(find.text('Arşive Gönder').hitTestable(), findsOneWidget);
      expect(find.text('Sil').hitTestable(), findsOneWidget);
      expect(find.text('Vazgeç').hitTestable(), findsOneWidget);
      if (w == 320) await resim(t, key, koyu ? 'secim-320-koyu' : 'secim-320');
      if (bilgiNotu.evaluate().isEmpty) {
        await t.scrollUntilVisible(
          bilgiNotu,
          145,
          scrollable: find
              .descendant(
                of: find.byType(BireyselBilgiToplamaScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.pumpAndSettle();
      }
      expect(bilgiNotu, findsOneWidget);
      expect(find.text('9/C • Öğretmen Görüşü'), findsNothing);
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(find.text('Yeni Form').hitTestable(), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('ogrenci-sekmesi-0')));
      await t.pumpAndSettle();
      expect(find.text('Öğrenci listesi yerinde'), findsOneWidget);
      expect(islemler, findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('durum filtresi, yenileme ve Yeni Form girişi', (t) async {
    await ornekler();
    await ac(t, scale: 1.6, koyu: true);
    await menu(t, 'Durum filtresi');
    await t.tap(find.text('Tamamlandı').hitTestable());
    await t.pumpAndSettle();
    expect(find.text('Durum: Tamamlandı'), findsOneWidget);
    expect(find.text('Veli Bilgi Formu'), findsOneWidget);
    expect(find.text('Öğrenci Tanıma Formu'), findsNothing);
    await menu(t, 'Yenile');
    expect(find.text('Durum: Tamamlandı'), findsOneWidget);
    await t.tap(find.text('Yeni Form'));
    await t.pumpAndSettle();
    expect(find.text('Form şablonu'), findsOneWidget);
    expect(find.text('Fotoğraflı öğretmen görüşü'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('silme ve arşiv onaylarını iptal etmek kayıtları korur', (
    t,
  ) async {
    await ornekler();
    await ac(t, scale: 1.6);
    await t.longPress(find.text('Veli Bilgi Formu').hitTestable());
    await t.pumpAndSettle();
    expect(find.text('1 form seçildi'), findsOneWidget);
    await t.tap(find.text('Sil'));
    await t.pumpAndSettle();
    expect(find.text('Seçilen formları sil'), findsOneWidget);
    await t.tap(find.text('İptal'));
    await t.pumpAndSettle();
    await t.tap(find.text('Arşive Gönder'));
    await t.pumpAndSettle();
    expect(find.text('Seçili formları arşivle'), findsOneWidget);
    await t.tap(find.text('İptal'));
    await t.pumpAndSettle();
    expect(find.text('1 form seçildi'), findsOneWidget);
    await t.tap(find.text('Seçimi temizle'));
    await t.pumpAndSettle();
    expect(find.text('Durum: Tümü'), findsOneWidget);
    expect(await service.formlar(baglam), hasLength(2));
    expect(await service.ogretmenGorusFormlari(baglam), hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('bağımsız form ekranının düzeni değişmez', (t) async {
    await ornekler();
    await ac(t, bagimsiz: true, w: 420);
    expect(find.text('Toplam form'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(5));
    expect(find.text('Durum: Tümü'), findsNothing);
    expect(find.byKey(const ValueKey('form-liste-islemleri')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
