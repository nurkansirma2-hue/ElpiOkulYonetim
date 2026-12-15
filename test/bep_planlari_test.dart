import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/services/bireysel_liste_service.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';
import 'package:elpi_okul_yonetim/screens/bep_planlari_screen.dart';
import 'package:elpi_okul_yonetim/services/bep_planlari_service.dart';

import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final servis = BepPlanlariService(
    planDurumlariniOku: (b, yil) async => {
      1: {1: BepDurum.hazir, 2: BepDurum.taslak},
      2: {},
      3: {3: BepDurum.hazir},
      4: {},
    },
  );
  setUp(() async {
    await LocalDatabase.instance.close();
    databaseFactory = WindowsMemoryFactory();
    final db = await LocalDatabase.instance.database;
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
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
    const tarih = {'OlusturmaTarihi': 'test'};
    const yil = {...tarih, 'EgitimOgretimYili': '2026-2027'};
    for (final ad in [
      'Nesne Tabanlı Programlama',
      'Programlama Temelleri',
      'Mobil Uygulamalar',
    ]) {
      await db.insert('Ders', {...tarih, 'DersAdi': ad});
    }
    await db.insert('DersSaati', {'SiraNo': 1});
    for (final (i, kod) in ['10/C', '10/D', '11/C', '12/A'].indexed) {
      await db.insert('SinifSube', {...yil, 'SinifKodu': kod});
      await db.insert('Ogrenci', {
        ...tarih,
        'OkulNo': '${101 + i}',
        'Ad': 'Örnek Öğrenci',
        'Soyad': '${i + 1}',
      });
      await db.insert('OgrenciSinifKayit', {
        ...yil,
        'OgrenciId': i + 1,
        'SinifSubeId': i + 1,
      });
    }
    for (final (i, (s, d)) in [
      (1, 1),
      (1, 2),
      (2, 1),
      (3, 3),
      (1, 1),
    ].indexed) {
      await db.insert('DersProgrami', {
        ...yil,
        'SinifSubeId': s,
        'DersId': d,
        'DersSaatiId': 1,
        'Gun': ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma'][i],
        'OgretmenProfilId': 1,
      });
    }
  });
  tearDown(() => LocalDatabase.instance.close());
  test('Kapsam dışı, pasif ve değişen kayıtlar toplu kaydı engeller', () async {
    const s = BepPlanlariService();
    final l = await s.listele();
    expect(l.ogrenciler.map((e) => e.kayitId), [1, 2, 3]);
    await expectLater(s.kaydet(l, {1, 4}), throwsStateError);
    final db = await LocalDatabase.instance.database;
    await db.update('Ogrenci', {'Aktif': 0}, where: 'OgrenciId=2');
    await expectLater(s.kaydet(l, {1, 2}), throwsStateError);
    expect((await s.listele()).satirlar, isEmpty);
    await db.update('OkulProfil', {'OkulId': 'başka'});
    await expectLater(s.kaydet(l, {1}), throwsStateError);
  });

  test('BEP işareti Öğrenci İşlemleri ile ortaktır', () async {
    const s = BepPlanlariService();
    final oturum = await BireyselListeService.hazirla();
    await s.kaydet(await s.listele(), {1, 2});
    expect(
      (await BireyselListeService.ogrenciBilgileri(oturum, 1))['BepMi'],
      1,
    );
    await s.kaydet(await s.listele(), {2});
    expect(
      (await BireyselListeService.ogrenciBilgileri(oturum, 1))['BepMi'],
      0,
    );
    expect((await s.listele()).satirlar.single.ogrenciId, 2);
  });

  testWidgets('Dar ekranda uzun liste, tekli seçim ve adla arama', (t) async {
    final db = await LocalDatabase.instance.database;
    for (var i = 1; i <= 40; i++) {
      final id = await db.insert('Ogrenci', {
        'Ad': 'İpek',
        'Soyad': 'Uzunsoyadıdenemesi $i',
        'OkulNo': '${200 + i}',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': id,
        'SinifSubeId': 1,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
    }
    await t.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: const BepPlanlariScreen(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Öğrenci Ata'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'ipek');
    await t.pumpAndSettle();
    final son = find.textContaining('No: 240');
    await t.scrollUntilVisible(
      son,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(son);
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    final liste = await const BepPlanlariService().listele();
    expect(liste.satirlar.map((r) => r.no), ['240', '240']);
    expect(t.takeException(), isNull);
  });

  for (final w in [320, 390, 680]) {
    testWidgets('$w iki atama düğmesi, iptal, kaydet ve kaldır', (t) async {
      await t.binding.setSurfaceSize(Size(w.toDouble(), 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          theme: AnaSayfaTemasi.mavi.olustur(
            w == 320 ? Brightness.dark : Brightness.light,
          ),
          home: const BepPlanlariScreen(),
        ),
      );
      await t.pumpAndSettle();
      Future<void> bas(String ad) async {
        final f = find.text(ad).last;
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      expect(find.textContaining('0 BEP öğrencisi'), findsOneWidget);
      await bas('BEP Öğrenci Ata');
      await bas('Tümünü seç');
      expect(find.textContaining('3 öğrenci seçili'), findsOneWidget);
      await bas('İptal');
      expect(find.textContaining('0 BEP öğrencisi'), findsOneWidget);
      await bas('Öğrenci Ata');
      await t.tap(find.byType(DropdownButtonFormField<int>));
      await t.pumpAndSettle();
      await bas('10/C');
      await bas('Tümünü seç');
      expect(find.textContaining('1 öğrenci seçili'), findsOneWidget);
      await bas('Kaydet');
      expect(
        find.textContaining('1 BEP öğrencisi  •  2 ders planı'),
        findsOneWidget,
      );
      expect(find.textContaining('No: 101'), findsOneWidget);
      await bas('BEP Öğrenci Ata');
      expect(
        t.widget<CheckboxListTile>(find.byKey(const ValueKey(1))).value,
        isTrue,
      );
      await t.enterText(find.byType(TextField), '102');
      await t.pumpAndSettle();
      await bas('Tümünü seç');
      await bas('Kaydet');
      expect(
        find.textContaining('2 BEP öğrencisi  •  3 ders planı'),
        findsOneWidget,
      );
      await bas('Öğrenci Ata');
      await bas('Tümünü seç');
      await bas('Tümünü seç');
      await bas('Kaydet');
      expect(find.text('BEP öğrencisi bulunmuyor'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  test('Atama zorunlu, dersler tekil, kapsam dışı sınıf gizli', () async {
    expect((await const BepPlanlariService().listele()).satirlar, isEmpty);
    final bos = await servis.listele();
    expect(bos.satirlar, isEmpty);
    await servis.kaydet(bos, {1, 2, 3});
    final l = await servis.listele();
    expect(l.satirlar.map((r) => r.ogrenciId), [1, 1, 2, 3]);
    expect(l.satirlar[2].durum, BepDurum.hazirlanmadi);
    await servis.kaydet(l, {2, 3});
    final kalan = await servis.listele();
    expect(kalan.satirlar.map((r) => r.ogrenciId), [2, 3]);
    await servis.kaydet(kalan, {1, 2, 3});
    expect((await servis.listele()).satirlar, l.satirlar);
    await expectLater(servis.listele('2000-2001'), throwsStateError);
  });
  const cikti = String.fromEnvironment('BEP_GORSEL');
  for (final w in [680, 390, 320]) {
    testWidgets('$w genişlikte BEP listesi ve arama', (t) async {
      await servis.kaydet(await servis.listele(), {1, 2, 3});
      if (cikti.isNotEmpty) {
        await t.runAsync(() async {
          for (final family in ['Roboto', 'NotoSans']) {
            await (FontLoader(family)
                  ..addFont(
                    rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
                  )
                  ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf')))
                .load();
          }
          await (FontLoader('MaterialIcons')..addFont(
                File(
                  '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
                ).readAsBytes().then((v) => ByteData.sublistView(v)),
              ))
              .load();
        });
      }
      await t.binding.setSurfaceSize(Size(w.toDouble(), w == 680 ? 1020 : 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      const key = ValueKey('bep');
      await t.pumpWidget(
        MaterialApp(
          theme: AnaSayfaTemasi.mavi.olustur(
            w == 320 ? Brightness.dark : Brightness.light,
          ),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(w == 320 ? 1.5 : 1)),
            child: child!,
          ),
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => RepaintBoundary(
                    key: key,
                    child: BepPlanlariScreen(service: servis),
                  ),
                ),
              ),
              child: const Text('Aç'),
            ),
          ),
        ),
      );
      await t.tap(find.text('Aç'));
      await t.pumpAndSettle();
      expect(find.textContaining('3 BEP öğrencisi'), findsOneWidget);
      if (w == 680) {
        await t.tap(find.byType(Checkbox).first);
        await t.pumpAndSettle();
      }
      if (cikti.isNotEmpty) {
        final r = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
        await t.runAsync(() async {
          final img = await r.toImage();
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '$cikti/bep-$w.png',
          ).writeAsBytes(data!.buffer.asUint8List());
          img.dispose();
        });
      }
      if (w == 680) {
        await t.tap(find.byType(DropdownButtonFormField<int>).first);
        await t.pumpAndSettle();
        await t.tap(find.text('10/D').last);
        await t.pumpAndSettle();
        expect(find.textContaining('1 BEP öğrencisi'), findsOneWidget);
        expect(find.textContaining('seçim • Temizle'), findsNothing);
      }
      await t.enterText(find.byType(TextField), '102');
      await t.pumpAndSettle();
      expect(find.textContaining('1 BEP öğrencisi'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Hazırlanmadı'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(t.takeException(), isNull);
    });
  }
}
