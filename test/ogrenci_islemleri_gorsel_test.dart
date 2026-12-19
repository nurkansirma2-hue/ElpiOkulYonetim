import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_ogrenci_islemleri_screen.dart';
import 'package:elpi_okul_yonetim/screens/veli_bilgileri_screen.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';
import 'package:elpi_okul_yonetim/widgets/modul_ust_bar.dart';

import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  var bildirim = 0;
  setUpAll(() async {
    final normal = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await normal.load();
    await (FontLoader(
      'Ahem',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    db = await LocalDatabase.instance.database;
    await db.insert('OkulProfil', {
      'Id': 1,
      'OkulId': 'gorsel-test-okulu',
      'OkulAdi': 'Test Okulu',
      'OkulKisaAdi': 'Test',
      'EgitimYili': '2026-2027',
      'Donem': 1,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('OgretmenProfil', {
      'AdSoyad': 'Test Öğretmeni',
      'OkulAdi': 'Test Okulu',
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('SinifSube', {
      'SinifSubeId': 1,
      'SinifKodu': '9-C',
      'SinifSeviyesi': 9,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('Ders', {
      'DersAdi': 'Test Dersi',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'SiraNo': 1});
    await db.insert('DersProgrami', {
      'SinifSubeId': 1,
      'DersId': 1,
      'DersSaatiId': 1,
      'Gun': 'Pazartesi',
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('SinifSube', {
      'SinifSubeId': 2,
      'SinifKodu': '9-D',
      'SinifSeviyesi': 9,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersProgrami', {
      'SinifSubeId': 2,
      'DersId': 1,
      'DersSaatiId': 1,
      'Gun': 'Salı',
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    // Yalnız :memory: test verisi; uygulama verisi veya üretim örneği değildir.
    for (var i = 1; i <= 148; i++) {
      await db.insert('Ogrenci', {
        'OgrenciId': i,
        'OkulNo': '${3000 + i}',
        'Ad': i == 1
            ? 'ABDULLAH YİĞİT'
            : 'ÖĞRENCİ ${i.toString().padLeft(3, '0')}',
        'Soyad': i == 1 ? 'UZUNSOYADI' : 'TEST',
        'VeliTuru': 'Anne',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': i,
        'SinifSubeId': i <= 146 ? 1 : 2,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
    }
    bildirim = 0;
    ModulUstBarBaglantisi.aktif = ModulUstBarBaglantisi(
      sahip: Object(),
      ayarlar: () async {},
      profil: () async {},
      bildirimler: () async {
        bildirim++;
      },
    );
  });
  tearDown(() async {
    ModulUstBarBaglantisi.aktif = null;
    await LocalDatabase.instance.close();
  });

  Future<void> ac(
    WidgetTester t,
    double width,
    double scale, {
    bool dark = false,
    GlobalKey? capture,
  }) async {
    t.view.physicalSize = Size(width, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: AnaSayfaTemasi.mavi.olustur(
          dark ? Brightness.dark : Brightness.light,
        ),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                c,
                MaterialPageRoute<void>(
                  builder: (_) => RepaintBoundary(
                    key: capture,
                    child: const BireyselOgrenciIslemleriScreen(
                      formlar: Center(child: Text('Mevcut Form İşlemleri')),
                    ),
                  ),
                ),
              ),
              child: const Text('Modülü aç'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Modülü aç'));
    await t.pumpAndSettle();
  }

  final islemler = find.byTooltip('İşlemler');
  final baslik = find.text('Öğrenci İşlemleri');
  final formlar = find.byKey(const ValueKey('ogrenci-sekmesi-1'));
  final ogrenciler = find.byKey(const ValueKey('ogrenci-sekmesi-0'));

  Future<void> goruntu(WidgetTester t, GlobalKey key, String ad) async {
    if (!const bool.fromEnvironment('OGRENCI_LISTESI_GORSEL')) return;
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final f = File('build/ogrenci-listesi-gorsel/$ad.png');
      await f.parent.create(recursive: true);
      await f.writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [320.0, 360.0, 390.0, 400.0, 420.0, 900.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets(
        '$width / $scale: başlık, filtreler, sekmeler, liste ve kart',
        (t) async {
          final key = GlobalKey();
          await ac(t, width, scale, dark: scale > 1, capture: key);
          expect(t.takeException(), isNull);
          expect(baslik, findsOneWidget);
          final metin = find.descendant(
            of: baslik,
            matching: find.byType(RichText),
          );
          expect(
            t.renderObject<RenderParagraph>(metin).didExceedMaxLines,
            isFalse,
          );
          expect(find.text('148 aktif öğrenci'), findsOneWidget);
          expect(t.getSize(islemler).width, greaterThanOrEqualTo(48));
          expect(find.text('Durum'), findsNothing);
          final sinif = find.byKey(const ValueKey('liste-seviye:0'));
          final sube = find.byKey(const ValueKey('liste-sube:null'));
          expect(t.getSize(sinif).width, greaterThan(130));
          expect(t.getSize(sube).width, greaterThan(130));
          expect(formlar.hitTestable(), findsOneWidget);
          expect(find.text('Liste Tasarla / Yazdır'), findsNothing);
          if (width == 320) {
            final alan = t.widget<TextField>(find.byType(TextField));
            expect(
              alan.decoration?.hintText,
              scale > 1 ? 'Ad, soyad, okul no' : 'Ad, soyad veya okul no ara',
            );
            await goruntu(t, key, scale > 1 ? 'sonra-320-koyu' : 'sonra-320');
          }

          await t.tap(formlar);
          await t.pumpAndSettle();
          expect(find.text('Mevcut Form İşlemleri'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('ogrenci-baslik-toggle')),
            findsOneWidget,
          );
          expect(islemler, findsNothing);
          await t.tap(ogrenciler);
          await t.pumpAndSettle();
          expect(find.text('148 aktif öğrenci'), findsOneWidget);
          await t.tap(find.byKey(const ValueKey('ogrenci-gorunum-1')));
          await t.pumpAndSettle();
          expect(find.text('No: 3001'), findsOneWidget);
          await t.tap(find.byKey(const ValueKey('ogrenci-gorunum-0')));
          await t.pumpAndSettle();
          expect(find.text('No: 3001'), findsNothing);
          expect(t.takeException(), isNull);
        },
      );
    }
  }

  Future<void> menuSec(WidgetTester t, String etiket) async {
    await t.tap(islemler);
    await t.pumpAndSettle();
    final hedef = find.text(etiket);
    if (hedef.hitTestable().evaluate().isEmpty) await t.ensureVisible(hedef);
    await t.tap(hedef.hitTestable());
    await t.pumpAndSettle();
  }

  testWidgets('üst işlemlerden sayısal sıra ve veli girişi korunur', (t) async {
    await ac(t, 400, 1);
    await menuSec(t, 'Okul No Sıralamasını Değiştir');
    expect(find.byTooltip('ÖĞRENCİ 148 TEST').hitTestable(), findsOneWidget);
    await menuSec(t, 'Veli Bilgileri');
    expect(find.byType(VeliBilgileriScreen), findsOneWidget);
    expect(find.text('Sınıf Bazlı Veli Bilgisi Girişi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('üst menü rapor tasarımına gider ve Liste ile geri dönülür', (
    t,
  ) async {
    await ac(t, 420, 1);
    await menuSec(t, 'Raporlar / Tasarım');
    expect(find.text('Hazır veya kayıtlı şablon seç'), findsOneWidget);
    expect(find.byKey(const ValueKey('ogrenci-baslik-toggle')), findsOneWidget);
    expect(find.text('Durum'), findsOneWidget);
    await t.tap(find.text('Liste').hitTestable());
    await t.pumpAndSettle();
    expect(find.text('148 aktif öğrenci'), findsOneWidget);
    expect(islemler, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'şube ve arama birlikte çalışır; boş sonuçta gerçek kayıt korunur',
    (t) async {
      await ac(t, 320, 1.6);
      await t.tap(find.byKey(const ValueKey('liste-sube:null')));
      await t.pumpAndSettle();
      await t.tap(find.text('9-D').hitTestable().last);
      await t.pumpAndSettle();
      expect(find.text('2 aktif öğrenci'), findsOneWidget);
      final arama = find.byType(TextField);
      await t.enterText(arama, '3148');
      await t.pumpAndSettle();
      expect(find.text('1 aktif öğrenci'), findsOneWidget);
      expect(find.byTooltip('ÖĞRENCİ 148 TEST'), findsOneWidget);
      await t.enterText(arama, 'eşleşmeyen kayıt');
      await t.pumpAndSettle();
      expect(find.text('Arama sonucu yok.'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('dar görünümde klavye, bildirim ve ana sayfaya dönüş', (t) async {
    await ac(t, 320, 1.6);
    final arama = find.byType(TextField);
    await t.tap(arama);
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(t.view.resetViewInsets);
    await t.enterText(arama, '3148');
    await t.pumpAndSettle();
    expect(find.text('1 aktif öğrenci'), findsOneWidget);
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Diğer işlemler'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bildirimler'));
    await t.pumpAndSettle();
    expect(bildirim, 1);
    final anaSayfa = find.byTooltip('Ana Sayfa');
    if (anaSayfa.evaluate().isNotEmpty) {
      await t.tap(anaSayfa);
    } else {
      await t.tap(find.byTooltip('Diğer işlemler'));
      await t.pumpAndSettle();
      await t.tap(find.text('Ana Sayfa'));
    }
    await t.pumpAndSettle();
    expect(find.text('Modülü aç'), findsOneWidget);
  });
}
