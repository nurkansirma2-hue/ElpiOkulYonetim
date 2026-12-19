import 'dart:io';
import 'dart:ui' as ui;

import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_ders_programi_import_screen.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_ders_programim_screen.dart';
import 'package:elpi_okul_yonetim/services/bireysel_profil_service.dart';
import 'package:elpi_okul_yonetim/widgets/modul_ust_bar.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// Dosya konumları yalnız bu testin geçici dizinine yönlendirilir.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'support/windows_memory_database.dart';

class _TestYollari extends PathProviderPlatform {
  _TestYollari(this.klasor);
  final String klasor;

  @override
  Future<String?> getApplicationSupportPath() async => klasor;

  @override
  Future<String?> getApplicationDocumentsPath() async => klasor;
}

const _goruntu = bool.fromEnvironment('DERS_PROGRAMI_GORSEL');
const _sinir = ValueKey('ders-programim-goruntu');
const _yil = '2026-2027';
const _dersAdi = 'Mesleki ve Teknik Eğitim Uygulamaları';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory alan;
  late PathProviderPlatform eskiYollar;
  late Database db;

  setUpAll(() async {
    // Taşmayı gerçek uygulama yazı tipi ölçüleriyle denetle.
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
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    eskiYollar = PathProviderPlatform.instance;
    alan = await Directory.systemTemp.createTemp('ders_programim_gorunum_');
    PathProviderPlatform.instance = _TestYollari(alan.path);
    db = await LocalDatabase.instance.database;
    await BireyselProfilService.kaydet(
      adSoyad: 'Örnek Öğretmen',
      brans: 'Bilişim',
      okulAdi: 'Örnek Okul',
      okulKisaAdi: 'ÖO',
      egitimOgretimYili: _yil,
      donem: 1,
      meslekPaketiAktif: false,
    );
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
    PathProviderPlatform.instance = eskiYollar;
    await alan.delete(recursive: true);
  });

  Future<void> programEkle() async {
    await db.insert('Ders', {
      'DersId': 1,
      'DersAdi': _dersAdi,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('SinifSube', {
      'SinifSubeId': 1,
      'SinifKodu': '12-A',
      'SinifSeviyesi': 12,
      'EgitimOgretimYili': _yil,
      'OlusturmaTarihi': 'test',
    });
    const gunler = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma'];
    for (var sira = 1; sira <= 8; sira++) {
      final saat = (sira + 7).toString().padLeft(2, '0');
      await db.insert('DersSaati', {
        'DersSaatiId': sira,
        'SiraNo': sira,
        'Baslangic': '$saat:00',
        'Bitis': '$saat:40',
      });
      for (var i = 0; i < 3; i++) {
        await db.insert('DersProgrami', {
          'DersId': 1,
          'SinifSubeId': 1,
          'DersSaatiId': sira,
          'OgretmenProfilId': 1,
          'EgitimOgretimYili': _yil,
          'Gun': gunler[(sira - 1 + i) % gunler.length],
          'Baslangic': '$saat:00',
          'Bitis': '$saat:40',
          'Derslik': 'Bilişim Teknolojileri Atölyesi',
          'OlusturmaTarihi': 'test',
        });
      }
    }
  }

  Future<void> ac(
    WidgetTester t, {
    double genislik = 390,
    double yukseklik = 680,
    double olcek = 1,
    bool koyu = false,
    bool seflik = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(genislik, yukseklik);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      RepaintBoundary(
        key: _sinir,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AnaSayfaTemasi.mavi.olustur(
            koyu ? Brightness.dark : Brightness.light,
          ),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(olcek)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        BireyselDersProgramimScreen(seflikRehberi: seflik),
                  ),
                ),
                child: const Text('Programı aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Programı aç'));
    await t.pumpAndSettle();
  }

  Future<void> resim(WidgetTester t, String ad) async {
    if (!_goruntu) return;
    await t.runAsync(() async {
      final b = t.renderObject<RenderRepaintBoundary>(find.byKey(_sinir));
      final resim = await b.toImage();
      final veri = await resim.toByteData(format: ui.ImageByteFormat.png);
      final dosya = File('build/ders-programim-gorunum/$ad.png');
      await dosya.parent.create(recursive: true);
      await dosya.writeAsBytes(veri!.buffer.asUint8List());
      resim.dispose();
    });
  }

  for (final (genislik, olcek, koyu) in [
    (320.0, 1.0, false),
    (320.0, 1.5, true),
    (360.0, 1.5, false),
    (390.0, 1.0, true),
    (420.0, 1.5, true),
    (800.0, 1.0, false),
  ]) {
    testWidgets('$genislik / $olcek: özet, başlık ve üst işlemler', (t) async {
      await programEkle();
      await ac(t, genislik: genislik, olcek: olcek, koyu: koyu);
      final baslik = find.text('Ders Programım');
      final islemler = find.byTooltip('İşlemler');
      expect(baslik, findsOneWidget);
      expect(t.getSize(baslik).width, greaterThan(90));
      expect(t.getSize(islemler).width, greaterThanOrEqualTo(48));
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.text('$_yil •'), findsOneWidget);
      expect(find.text('24 ders/görev'), findsOneWidget);
      expect(find.text('8 okul ders saati'), findsOneWidget);
      final saat = find.byWidgetPredicate(
        (w) => w is Text && w.semanticsLabel == '08:00 – 08:40',
      );
      expect(saat, findsOneWidget);
      for (final alan in [saat, baslik]) {
        final yazi = find.descendant(of: alan, matching: find.byType(RichText));
        expect(
          t.renderObject<RenderParagraph>(yazi).didExceedMaxLines,
          isFalse,
        );
      }
      expect(find.text('Haftalık Ders Programı'), findsNothing);
      expect(find.text('Ders saati ekle'), findsNothing);
      expect(t.takeException(), isNull);

      if (genislik == 320) {
        await resim(t, koyu ? 'sonrasi-320-koyu-buyuk' : 'sonrasi-320-acik');
      }
      await t.tap(islemler);
      await t.pumpAndSettle();
      for (final etiket in [
        'Program Yapısını Yönet',
        'Ders saati ekle',
        'Programı yükle',
      ]) {
        expect(find.text(etiket).hitTestable(), findsOneWidget);
      }
      expect(t.takeException(), isNull);
      if (genislik == 320 && koyu) await resim(t, 'menu-320-koyu-buyuk');
    });
  }

  testWidgets('menü: yapı penceresi, saat kaydı, içe aktarma ve geri', (
    t,
  ) async {
    await programEkle();
    await ac(t, genislik: 320, yukseklik: 560, olcek: 1.5);
    Future<void> sec(String etiket) async {
      await t.tap(find.byTooltip('İşlemler'));
      await t.pumpAndSettle();
      await t.tap(find.text(etiket));
      await t.pumpAndSettle();
    }

    await sec('Program Yapısını Yönet');
    expect(find.text('Ders Saatlerini Düzenle'), findsOneWidget);
    await t.ensureVisible(find.text('Vazgeç'));
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    await sec('Ders saati ekle');
    expect(find.text('9. ders saatini ekle'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, '16:00');
    await t.enterText(find.byType(TextFormField).last, '16:40');
    await t.tap(find.text('Ders saatini ekle').hitTestable());
    await t.pumpAndSettle();
    expect(find.text('9 okul ders saati'), findsOneWidget);
    expect(find.text('24 ders/görev'), findsOneWidget);
    t.view.physicalSize = const Size(420, 680);
    await t.pumpAndSettle();
    await sec('Programı yükle');
    expect(find.byType(BireyselDersProgramiImportScreen), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(BireyselDersProgramimScreen), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Programı aç'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('boş programda doğrudan yükleme korunur', (t) async {
    await ac(t, genislik: 320, olcek: 1.5, koyu: true);
    expect(find.byTooltip('İşlemler'), findsNothing);
    expect(find.text('Henüz ders programı yüklenmedi'), findsOneWidget);
    await resim(t, 'bos-320-koyu');
    t.view.physicalSize = const Size(420, 680);
    await t.pumpAndSettle();
    await t.tap(find.text('Ders Programı Yükle'));
    await t.pumpAndSettle();
    expect(find.byType(BireyselDersProgramiImportScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('şeflik rehberi ve tablonun iki kaydırma ekseni korunur', (
    t,
  ) async {
    await programEkle();
    await ac(t, genislik: 320, olcek: 1.5, koyu: true, seflik: true);
    final kapat = find.byTooltip('Açıklamayı kapat');
    expect(kapat, findsOneWidget);
    await t.tap(kapat);
    await t.pumpAndSettle();
    final tablo = find.byType(Scrollbar);
    await t.drag(tablo, const Offset(-720, 0));
    await t.pumpAndSettle();
    expect(find.text('CUMA').hitTestable(), findsOneWidget);
    await t.drag(tablo, const Offset(0, -550));
    await t.pumpAndSettle();
    await t.drag(tablo, const Offset(720, 0));
    await t.pumpAndSettle();
    expect(find.text('1. Ders').hitTestable(), findsNothing);
    expect(t.takeException(), isNull);
  });
}
