import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_yillik_planlarim_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final factory = WindowsMemoryFactory();
  late Database db;
  const hamYil = '2026/2027';

  setUpAll(() async {
    databaseFactory = factory;
    db = await LocalDatabase.instance.database;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    for (final tablo in [
      'YillikPlanDetay',
      'YillikPlan',
      'DersProgrami',
      'SinifSube',
      'Ders',
      'DersSaati',
      'OgretmenProfil',
    ]) {
      await db.delete(tablo);
    }
    await db.insert('OgretmenProfil', {
      'OgretmenProfilId': 1,
      'AdSoyad': 'Öğretmen',
      'EgitimOgretimYili': hamYil,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('Ders', {
      'DersId': 1,
      'DersAdi': 'Matematik',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('SinifSube', {
      'SinifSubeId': 1,
      'SinifKodu': '9-A',
      'SinifSeviyesi': 9,
      'EgitimOgretimYili': hamYil,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'DersSaatiId': 1, 'SiraNo': 1});
    await db.insert('DersProgrami', {
      'DersId': 1,
      'SinifSubeId': 1,
      'DersSaatiId': 1,
      'Gun': 'Salı',
      'Baslangic': '08:00',
      'Bitis': '08:40',
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': hamYil,
      'OlusturmaTarihi': 'test',
    });
  });

  tearDownAll(() async {
    await factory.db?.close();
  });

  Future<int> planEkle(
    List<Map<String, Object?>> satirlar, {
    int ders = 1,
    int seviye = 9,
  }) async {
    final id = await db.insert('YillikPlan', {
      'DersId': ders,
      'SinifSeviyesi': seviye,
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    for (final satir in satirlar) {
      await db.insert('YillikPlanDetay', {
        'YillikPlanId': id,
        'OlusturmaTarihi': 'test',
        ...satir,
      });
    }
    return id;
  }

  Map<String, Object?> satir(
    String konu, {
    String bas = '2026-10-12',
    String bit = '2026-10-16',
    String? kazanim,
    int? hafta = 6,
  }) => {
    'HaftaNo': hafta,
    'BaslangicTarihi': bas,
    'BitisTarihi': bit,
    'Konu': konu,
    if (kazanim != null) 'Kazanim': kazanim,
  };

  Future<void> ekraniAc(
    WidgetTester tester, {
    bool listeden = false,
    double textScale = 1,
    bool koyu = false,
    String? takvimUyarisi,
  }) async {
    final tema = ThemeData(
      colorSchemeSeed: Colors.green,
      brightness: koyu ? Brightness.dark : Brightness.light,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorSchemeSeed: Colors.indigo),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Theme(
          data: tema,
          child: listeden
              ? const BireyselYillikPlanlarimScreen()
              : Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => bireyselHaftalikKazanimAc(
                        context,
                        ogretmenProfilId: 1,
                        egitimOgretimYili: hamYil,
                        dersId: 1,
                        dersAdi: 'Matematik',
                        sinifSeviyesi: 9,
                        tarih: DateTime(2026, 10, 13),
                        sinif: '9-A',
                        takvimUyarisi: takvimUyarisi,
                      ),
                      child: const Text('Kartı aç'),
                    ),
                  ),
                ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (!listeden) {
      await tester.tap(find.text('Kartı aç'));
      await tester.pumpAndSettle();
    }
  }

  Future<void> gorVeTikla(WidgetTester tester, Finder hedef) async {
    if (hedef.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        hedef,
        180,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(hedef);
    await tester.pumpAndSettle();
    await tester.tap(hedef);
    await tester.pumpAndSettle();
  }

  testWidgets('Listeden giriş normalize plan yılını bulur ve kartı açar', (
    tester,
  ) async {
    await planEkle([
      satir('Listeden açılan konu', bas: '2026-01-01', bit: '2027-12-31'),
    ]);
    await ekraniAc(tester, listeden: true);
    await tester.tap(find.text('Ders Listesi'));
    await tester.pumpAndSettle();
    expect(find.text('Yüklendi'), findsOneWidget);
    await gorVeTikla(tester, find.text('Matematik'));
    expect(find.text('Haftalık kazanım'), findsOneWidget);
    expect(find.text('Listeden açılan konu'), findsOneWidget);
    expect(find.byType(Table), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ay geçişi, birden çok kazanım ve tarihsiz satır', (t) async {
    await planEkle([
      satir('İlk konu'),
      satir('İkinci konu'),
      satir('Sonraki ay', bas: '2026-11-03', bit: '2026-11-05'),
      satir('Tarihsiz', bas: '', bit: ''),
    ]);
    await ekraniAc(t, listeden: true);
    await t.tap(find.byTooltip('Ay seç'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ekim 2026').last);
    await t.pumpAndSettle();
    expect(find.text('+1 daha'), findsOneWidget);
    await t.tap(find.byTooltip('Sonraki ay'));
    await t.pumpAndSettle();
    expect(find.text('Sonraki ay'), findsOneWidget);
    await t.tap(find.byTooltip('Önceki ay'));
    await t.pumpAndSettle();
    await gorVeTikla(t, find.text('İlk konu'));
    await gorVeTikla(t, find.text('İkinci konu'));
    expect(find.text('Haftalık kazanım'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await gorVeTikla(t, find.text('Tüm yıl tablosunda görüntüle'));
    expect(find.text('Tarihsiz'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('Takvim yalnız seçili yılın ve sınıfın etkin planını gösterir', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await db.update('OgretmenProfil', {
      'EgitimOgretimYili': '2026-2027',
    }, where: 'OgretmenProfilId=1');
    final aktif = await planEkle([satir('Etkin konu')]);
    await db.update(
      'YillikPlan',
      {'EgitimOgretimYili': hamYil},
      where: 'YillikPlanId=?',
      whereArgs: [aktif],
    );
    final eski = await planEkle([satir('Eski yıl')]);
    await db.update(
      'YillikPlan',
      {'EgitimOgretimYili': '2025-2026'},
      where: 'YillikPlanId=?',
      whereArgs: [eski],
    );
    await planEkle([satir('Başka sınıf')], seviye: 10);
    await ekraniAc(t, listeden: true, koyu: true, textScale: 1.5);
    expect(find.text('Etkin konu'), findsOneWidget);
    expect(find.text('Eski yıl'), findsNothing);
    expect(find.text('Başka sınıf'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Dar koyu ekranda yüklenmeyen ders ve alt işlemler', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await ekraniAc(t, listeden: true, koyu: true, textScale: 1.5);
    expect(find.text('0/1 plan yüklendi'), findsOneWidget);
    await t.tap(find.text('Ders Listesi'));
    await t.pumpAndSettle();
    expect(find.text('Yüklenmedi'), findsOneWidget);
    await t.tap(find.text('Ders bilgi formu'));
    await t.pumpAndSettle();
    expect(find.text('Matematik'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('Beş dersin planları takvimde ve sınıf listesinde görünür', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const cikti = String.fromEnvironment('PLAN_GORSEL');
    if (cikti.isNotEmpty) {
      await t.runAsync(() async {
        for (final family in ['Roboto', 'NotoSans']) {
          await (FontLoader(family)
                ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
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
    const adlar = [
      'Bilgisayarlı Tasarım Uygulamaları',
      'Programlama Temelleri',
      'Web Tasarımı',
      'Grafik ve Canlandırma',
      'Robotik Kodlama',
    ];
    const konular = [
      [
        'Çizim araçları',
        'Renk ve dolgu',
        'Katmanlar',
        'Vektörel çizim',
        'Logo tasarımı',
      ],
      ['Veri tipleri', 'Koşul yapıları', 'Döngüler', 'Diziler', 'Fonksiyonlar'],
      ['HTML etiketleri', 'Listeler', 'Tablolar', 'Formlar', 'CSS seçicileri'],
      ['Çizim', 'Renk', 'Katman', 'Grafik', 'Çerçeve'],
      ['Motorlar', 'Sensörler', 'Kablolar', 'Devreler', 'Robotlar'],
    ];
    for (var i = 0; i < 5; i++) {
      final seviye = [9, 10, 11, 12, 12][i];
      if (i == 0) {
        await db.update('Ders', {'DersAdi': adlar[i]}, where: 'DersId=1');
      } else {
        await db.insert('Ders', {
          'DersId': i + 1,
          'DersAdi': adlar[i],
          'OlusturmaTarihi': 'test',
        });
        await db.insert('SinifSube', {
          'SinifSubeId': i + 1,
          'SinifKodu': '$seviye-$i',
          'SinifSeviyesi': seviye,
          'EgitimOgretimYili': hamYil,
          'OlusturmaTarihi': 'test',
        });
        await db.insert('DersProgrami', {
          'DersId': i + 1,
          'SinifSubeId': i + 1,
          'DersSaatiId': 1,
          'Gun': ['', 'Pazartesi', 'Çarşamba', 'Perşembe', 'Cuma'][i],
          'OgretmenProfilId': 1,
          'EgitimOgretimYili': hamYil,
          'OlusturmaTarihi': 'test',
        });
      }
      String gun(int n) =>
          DateTime.utc(2026, 12, n).toIso8601String().substring(0, 10);
      await planEkle(
        [
          for (var j = 0; j < 5; j++)
            satir(
              konular[i][j],
              bas: gun(j * 7),
              bit: gun(j * 7 + 4),
              hafta: j + 13,
            ),
        ],
        ders: i + 1,
        seviye: seviye,
      );
    }
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          fontFamily: 'NotoSans',
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff1565c0),
            primary: const Color(0xff126aa2),
          ),
        ),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                ctx,
                MaterialPageRoute(
                  builder: (_) => const RepaintBoundary(
                    key: ValueKey('goruntu'),
                    child: BireyselYillikPlanlarimScreen(),
                  ),
                ),
              ),
              child: const Text('Aç'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Aç'));
    await t.pumpAndSettle();
    Future<void> resim(String ad) async {
      if (cikti.isEmpty) return;
      final r = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('goruntu')),
      );
      await t.runAsync(() async {
        final img = await r.toImage();
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('$cikti/$ad.png').writeAsBytes(data!.buffer.asUint8List());
        img.dispose();
      });
    }

    await t.tap(find.byTooltip('Ay seç'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aralık 2026').last);
    await t.pumpAndSettle();
    await resim('takvim');
    expect(find.text('5/5 plan yüklendi'), findsOneWidget);
    expect(find.text('Döngüler'), findsOneWidget);
    await t.fling(find.text('Katmanlar'), const Offset(-220, 0), 800);
    await t.pumpAndSettle();
    expect(find.text('Motorlar'), findsOneWidget);
    await t.tap(find.text('Ders Listesi'));
    await t.pumpAndSettle();
    await resim('liste');
    expect(find.text(adlar.first), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Aynı tarihin tüm satırları ve özgün alan başlıkları korunur', (
    tester,
  ) async {
    await planEkle([
      {
        ...satir('Denklemler', kazanim: 'Denklem çözer.'),
        'Unite': 'Cebir',
        'OgrenmeCiktisi': 'Çözümünü açıklar.',
        'YontemTeknik': 'Soru cevap',
      },
      {
        ...satir('', hafta: null),
        'IcerikCercevesi': 'Kesirler',
        'OgrenmeCiktisi': 'Kesirleri karşılaştırır.',
      },
      satir('Sonraki hafta', bas: '2026-10-19', bit: '2026-10-23'),
    ]);
    final once = await db.query('YillikPlanDetay');
    await ekraniAc(tester);
    expect(find.text('6. hafta'), findsOneWidget);
    expect(find.text('Kazanım'), findsOneWidget);
    expect(find.text('Denklem çözer.'), findsOneWidget);
    expect(find.text('Sonraki hafta'), findsNothing);
    await gorVeTikla(tester, find.text('Diğer plan bilgileri').first);
    expect(find.text('Soru cevap'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Kesirleri karşılaştırır.'),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('haftalik-kazanim-listesi')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('İçerik çerçevesi'), findsOneWidget);
    expect(find.text('Hafta numarası belirtilmemiş'), findsOneWidget);
    expect(await db.query('YillikPlanDetay'), once);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Tarih seçimi ile satırlar değişir, tablo dönüşünde tarih korunur',
    (tester) async {
      await planEkle([
        satir('İlk hafta'),
        satir('İkinci hafta', bas: '2026-10-19', bit: '2026-10-23', hafta: 7),
      ]);
      await ekraniAc(tester);
      await tester.tap(find.byKey(const ValueKey('haftalik-kazanim-tarih')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20').last);
      await tester.tap(find.text('Seç'));
      await tester.pumpAndSettle();
      expect(find.text('20.10.2026'), findsOneWidget);
      expect(find.text('İkinci hafta'), findsOneWidget);
      expect(find.text('İlk hafta'), findsNothing);
      await gorVeTikla(tester, find.text('Tüm yıl tablosu'));
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('İlk hafta'), findsOneWidget);
      await tester.tap(find.text('Haftalık karta dön'));
      await tester.pumpAndSettle();
      expect(find.text('20.10.2026'), findsOneWidget);
      expect(find.text('İkinci hafta'), findsOneWidget);
      expect(find.byType(Table), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Plan yok ve ayrıntı yok durumları ayrı gösterilir', (
    tester,
  ) async {
    await ekraniAc(tester);
    expect(find.textContaining('yıllık plan bulunamadı'), findsOneWidget);
    expect(find.text('Tüm yıl tablosu'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await planEkle([]);
    await ekraniAc(tester);
    expect(
      find.text('Yıllık plan var; kayıtlı ayrıntı bulunamadı.'),
      findsOneWidget,
    );
    expect(find.textContaining('yıllık plan bulunamadı'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tarihsiz ve geçersiz tarih satırları haftaya atanmaz', (
    tester,
  ) async {
    await planEkle([
      {'HaftaNo': 6, 'TarihAraligi': 'Belirsiz tarih', 'Konu': 'Tarihsiz'},
      satir('Hatalı tarih', bas: '2026-02-30', bit: '2026-03-05'),
    ]);
    await ekraniAc(tester);
    expect(
      find.textContaining('tarih aralığı eksik veya geçersiz'),
      findsOneWidget,
    );
    expect(
      find.text('Seçili tarih için plan bilgisi bulunamadı.'),
      findsOneWidget,
    );
    expect(find.text('6. hafta'), findsNothing);
    await gorVeTikla(tester, find.text('Tüm yıl tablosu'));
    expect(find.text('Tarihsiz'), findsOneWidget);
    expect(find.text('Hatalı tarih'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320px büyük yazıda uzun kazanım okunur, koyu tema korunur', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final uzunKazanim = List.filled(
      30,
      'Öğrenci çözümünü örneklerle açıklar.',
    ).join(' ');
    await planEkle([satir('Denklemler', kazanim: uzunKazanim)]);
    await ekraniAc(
      tester,
      textScale: 1.6,
      koyu: true,
      takvimUyarisi: 'Çalışma takvimi yüklenmemiş',
    );
    expect(find.textContaining('Çalışma takvimi yüklenmemiş'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(uzunKazanim),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    final metin = tester.widget<Text>(find.text(uzunKazanim));
    expect(metin.maxLines, isNull);
    expect(metin.overflow, isNull);
    expect(
      Theme.of(tester.element(find.text(uzunKazanim))).brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);
  });
}
