import 'dart:convert';
import 'package:elpi_okul_yonetim/services/bep_sihirbaz_service.dart';
import 'package:elpi_okul_yonetim/models/bep_otomatik_plan.dart';
import 'package:elpi_okul_yonetim/services/bep_otomatik_plan_service.dart';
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
import 'package:elpi_okul_yonetim/screens/bep_sihirbaz_screen.dart';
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
  const ana = BepPlanlariService();
  Future<BepListe> hazirla() async {
    await ana.kaydet(await ana.listele(), {1});
    final db = await LocalDatabase.instance.database;
    for (final (ders, yil) in [(1, '2026-2027'), (2, '2025-2026')]) {
      final p = await db.insert('YillikPlan', {
        'DersId': ders,
        'SinifSeviyesi': 10,
        'OgretmenProfilId': 1,
        'EgitimOgretimYili': yil,
        'Aciklama': 'Plan $ders',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('YillikPlanDetay', {
        'YillikPlanId': p,
        'OlusturmaTarihi': 'test',
        'Konu': 'Sınıflar',
        'Kazanim': 'Nesne oluşturur',
        'BaslangicTarihi': '2026-09-01',
        'BitisTarihi': '2027-06-10',
      });
    }
    return ana.listele();
  }

  test(
    'Çevrimdışı çoklu taslak, eski sürüm, değişen yetki ve yeniden açma',
    () async {
      final l = await hazirla();
      BepSihirbazService yeni() => BepSihirbazService(l, l.ogrenciler.first);
      final a = yeni(), b = yeni();
      await a.yukle();
      await b.yukle();
      expect(a.girdiler.keys, [1, 2]);
      final g = a.girdiler[1]!;
      expect(g.plan!.konu, 1);
      expect(a.girdiler[2]!.kaynaklar, isEmpty);
      g.alanlar['not'] = 'Gözlem';
      g.destekSec(g.plan!.kazanim.single, BepDestek.kismi);
      await a.kaydet({1, 2});
      await expectLater(b.kaydet({1}), throwsA(anything));
      final c = yeni();
      await c.yukle();
      expect(c.girdiler[1]!.alanlar['not'], 'Gözlem');
      final cg = c.girdiler[1]!;
      expect(cg.destekGetir(cg.plan!.kazanim.single), BepDestek.kismi);
      await c.kaydet({1});
      await expectLater(a.kaydet({2, 1}), throwsStateError);
      expect(
        (await ana.listele()).satirlar.every((r) => r.durum == BepDurum.taslak),
        isTrue,
      );
      await ana.kaydet(l, {});
      await expectLater(c.kaydet({1}), throwsStateError);
      expect((await ana.listele()).satirlar, isEmpty);
      final db = await LocalDatabase.instance.database;
      expect(await db.query('BepPlanTaslak'), hasLength(2));
      expect(
        (await db.query('BepPlanTaslak', where: 'DersId=2')).single['Surum'],
        1,
      );
      await ana.kaydet(await ana.listele(), {1});
      expect((await ana.listele()).satirlar.first.durum, BepDurum.taslak);
      SharedPreferences.setMockInitialValues({});
      await expectLater(c.kaydet({1}), throwsStateError);
    },
  );
  test('Aynı metin farklı plan ve haftalara sessizce taşınmaz', () async {
    final l = await hazirla();
    final db = await LocalDatabase.instance.database;
    final yeniPlan = await db.insert('YillikPlan', {
      'DersId': 1,
      'SinifSeviyesi': 10,
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': '2026-2027',
      'Aciklama': 'İkinci plan',
      'OlusturmaTarihi': 'test',
    });
    final ikinciSatir = await db.insert('YillikPlanDetay', {
      'YillikPlanId': yeniPlan,
      'HaftaNo': 4,
      'OlusturmaTarihi': 'test',
      'Kazanim': 'Nesne oluşturur',
    });
    await db.insert('YillikPlanDetay', {
      'YillikPlanId': yeniPlan,
      'HaftaNo': 5,
      'OlusturmaTarihi': 'test',
      'Kazanim': 'Nesne oluşturur',
    });
    BepSihirbazService ac() => BepSihirbazService(l, l.ogrenciler.first);
    final s = ac();
    await s.yukle();
    final g = s.girdiler[1]!;
    final ilk = g.kaynaklar.first.id;
    g.planId = ilk;
    g.alanlar['not'] = 'Öğretmen gözlemi';
    g.destekSec(g.plan!.kazanim.single, BepDestek.kismi);
    await s.kaydet({1});

    g.planId = yeniPlan;
    expect(g.plan!.kazanim, hasLength(2));
    expect(g.destekGetir(g.plan!.kazanim.first), BepDestek.bilinmiyor);
    g.destekSec(g.plan!.kazanim.first, BepDestek.yogun);
    expect(g.destekGetir(g.plan!.kazanim.last), BepDestek.bilinmiyor);
    await s.kaydet({1});
    final acilan = ac();
    await acilan.yukle();
    final ag = acilan.girdiler[1]!;
    expect(ag.destekGetir(ag.plan!.kazanim.first), BepDestek.yogun);

    await db.update(
      'YillikPlanDetay',
      {'HaftaNo': 6},
      where: 'YillikPlanDetayId=?',
      whereArgs: [ikinciSatir],
    );
    await expectLater(acilan.kaydet({1}), throwsStateError);
    final duzeltilen = ac();
    await duzeltilen.yukle();
    final dg = duzeltilen.girdiler[1]!;
    expect(
      dg.plan!.kazanim.every((k) => dg.destekGetir(k) == BepDestek.bilinmiyor),
      isTrue,
    );
    expect(dg.alanlar['not'], 'Öğretmen gözlemi');
    dg.planId = ilk;
    expect(dg.destekGetir(dg.plan!.kazanim.single), BepDestek.kismi);
  });

  test('Kaynağı belirsiz eski destek otomatik plana aktarılmaz', () async {
    final l = await hazirla();
    final db = await LocalDatabase.instance.database;
    final s = BepSihirbazService(l, l.ogrenciler.first);
    await s.yukle();
    final g = s.girdiler[1]!;
    await db.insert('BepPlanTaslak', {
      'OgretmenProfilId': 1,
      'OgrenciSinifKayitId': l.ogrenciler.first.kayitId,
      'DersId': 1,
      'YillikPlanId': g.planId,
      'Surum': 1,
      'IcerikJson': jsonEncode({
        'alanlar': {'not': 'Saklanacak not'},
        'destek': {'Nesne oluşturur': 'bagimsiz'},
      }),
    });
    final acilan = BepSihirbazService(l, l.ogrenciler.first);
    await acilan.yukle();
    final ag = acilan.girdiler[1]!;
    final k = ag.plan!.kazanim.single;
    expect(ag.eskiGozlemVar, isTrue);
    expect(ag.destekGetir(k), BepDestek.bilinmiyor);
    final otomatik = BepOtomatikPlanService(l);
    Future<String> esik() async {
      final plan = (await otomatik.hazirla([
        BepPlanIstegi.sihirbaz(acilan, 1),
      ])).single;
      return (plan.icerik['kazanimlar'] as List).single['destek'] as String;
    }

    expect(await esik(), 'bilinmiyor');
    ag.destekSec(k, BepDestek.kismi);
    await acilan.kaydet({1});
    expect(await esik(), 'kismi');
    ag.destekSec(k, BepDestek.bilinmiyor);
    expect(await esik(), 'bilinmiyor');
    final veri =
        jsonDecode(
              (await db.query('BepPlanTaslak')).single['IcerikJson'] as String,
            )
            as Map;
    expect(veri['destek'], {'Nesne oluşturur': 'bagimsiz'});
    expect(ag.alanlar['not'], 'Saklanacak not');
  });

  testWidgets(
    'Kaynaksız ders gözlem taslağına izin verir, otomatik planı durdurur',
    (t) async {
      final l = await hazirla();
      final o = l.ogrenciler.first;
      await t.binding.setSurfaceSize(const Size(450, 1050));
      addTearDown(() => t.binding.setSurfaceSize(null));
      Future<void> ac(BepListe liste) async {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => BepSihirbazScreen(
                        liste: liste,
                        secimler: {(o.id, o.sinifId, 1), (o.id, o.sinifId, 2)},
                      ),
                    ),
                  ),
                  child: const Text('Sihirbazı aç'),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Sihirbazı aç'));
        await t.pumpAndSettle();
      }

      Future<void> bas(String yazi) async {
        final f = find.text(yazi).last;
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await ac(l);
      await bas('İleri');
      await bas('İleri');
      expect(
        find.textContaining('Uygun yıllık plan bulunamadı'),
        findsOneWidget,
      );
      await bas('İleri');
      final kaynaksizDers = find.text('Programlama Temelleri');
      await t.scrollUntilVisible(
        kaynaksizDers,
        260,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      final kart = find
          .ancestor(of: kaynaksizDers, matching: find.byType(Card))
          .first;
      final alan = find
          .descendant(of: kart, matching: find.byType(TextFormField))
          .first;
      await t.ensureVisible(alan);
      await t.enterText(alan, 'Kaynak beklenirken gözlem');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await bas('İleri');
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Otomatik plan oluştur'),
            )
            .onPressed,
        isNull,
      );
      await bas('Taslak Kaydet');
      final db = await LocalDatabase.instance.database;
      final taslak = (await db.query(
        'BepPlanTaslak',
        where: 'DersId=2',
      )).single;
      expect(taslak['YillikPlanId'], isNull);
      expect(
        jsonDecode(taslak['IcerikJson'] as String)['alanlar']['performans'],
        'Kaynak beklenirken gözlem',
      );
      await ac(await ana.listele());
      await bas('İleri');
      await bas('İleri');
      await bas('İleri');
      await bas('İleri');
      await t.scrollUntilVisible(
        find.text('Kaynak beklenirken gözlem'),
        230,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Kaynak beklenirken gözlem'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Tek ana plan düğmesi ve ders düğmesi, taslak ve düzenleme', (
    t,
  ) async {
    await hazirla();
    await t.binding.setSurfaceSize(const Size(390, 880));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: AnaSayfaTemasi.mavi.olustur(Brightness.light),
        home: const BepPlanlariScreen(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> bas(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    final ileri = find.text('İleri');
    expect(find.text('Plan Oluştur'), findsOneWidget);
    await bas(find.text('Plan Oluştur'));
    expect(find.textContaining('Adım 1/5'), findsOneWidget);
    await t.enterText(find.byType(TextField), '101');
    await t.pumpAndSettle();
    await bas(find.text('Örnek Öğrenci 1'));
    await bas(ileri);
    await bas(find.text('Programlama Temelleri'));
    await bas(ileri);
    expect(find.text('Yıllık plan yükle'), findsOneWidget);
    await bas(find.text('İptal'));
    await bas(find.byType(Checkbox).first);
    await bas(find.text('Plan Oluştur'));
    await bas(ileri);
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value,
      true,
    );
    await bas(find.text('İptal'));
    await bas(find.byTooltip('Plan oluştur').first);
    await bas(ileri);
    await bas(ileri);
    expect(find.text('Plan 1'), findsOneWidget);
    await bas(ileri);
    await t.enterText(find.byType(TextField).first, 'Deneme gözlemi');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    await bas(find.text('Geri'));
    await bas(ileri);
    expect(find.text('Deneme gözlemi'), findsOneWidget);
    await bas(ileri);
    expect(find.text('Deneme gözlemi'), findsOneWidget);
    await bas(find.text('Taslak Kaydet'));
    expect(find.text('Taslak'), findsOneWidget);
    await bas(find.byTooltip('Planı düzenle').first);
    await bas(ileri);
    await bas(ileri);
    await bas(ileri);
    expect(find.text('Deneme gözlemi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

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
    testWidgets('$w tek atama düğmesi, iptal, kaydet ve kaldır', (t) async {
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
      expect(find.text('Öğrenci Ata'), findsOneWidget);
      await bas('Öğrenci Ata');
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
      expect(find.text('Öğrenci Ata'), findsOneWidget);
      await bas('Öğrenci Ata');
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
  Future<void> fontlar(WidgetTester t) async {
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
  }

  testWidgets('Dar ekranda çoklu yıllık plan seçimi ve kazanım düzeyi', (
    t,
  ) async {
    await hazirla();
    final db = await LocalDatabase.instance.database;
    final id = await db.insert('YillikPlan', {
      'DersId': 1,
      'SinifSubeId': 1,
      'OgretmenProfilId': 1,
      'EgitimOgretimYili': '2026-2027',
      'Aciklama': 'Şube planı',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('YillikPlanDetay', {
      'YillikPlanId': id,
      'OlusturmaTarihi': 'test',
      'Kazanim': 'Örnek çıktı',
    });
    await fontlar(t);
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const key = ValueKey('sihirbaz');
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AnaSayfaTemasi.mavi.olustur(Brightness.dark),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(
              ctx,
            ).copyWith(textScaler: const TextScaler.linear(1.25)),
            child: child!,
          ),
          home: const BepPlanlariScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> bas(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    final ileri = find.text('İleri');
    await bas(find.byTooltip('Plan oluştur').first);
    await bas(ileri);
    await bas(ileri);
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'İleri'))
          .onPressed,
      isNull,
    );
    if (cikti.isNotEmpty) {
      final r = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await t.runAsync(() async {
        final img = await r.toImage(pixelRatio: 2);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$cikti/bep-sihirbaz.png',
        ).writeAsBytes(data!.buffer.asUint8List());
        img.dispose();
      });
    }
    await bas(find.text('Şube planı'));
    await bas(ileri);
    await t.scrollUntilVisible(
      find.text('Henüz değerlendirilmedi'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await bas(find.text('Henüz değerlendirilmedi'));
    await bas(find.text('Bağımsız yapabiliyor'));
    await bas(ileri);
    await bas(find.text('Taslak Kaydet'));
    final l = await ana.listele();
    final service = BepSihirbazService(l, l.ogrenciler.first);
    await service.yukle();
    expect(service.girdiler[1]!.planId, id);
    final g = service.girdiler[1]!;
    expect(g.destekGetir(g.plan!.kazanim.single), BepDestek.bagimsiz);
    expect(t.takeException(), isNull);
  });
  for (final w in [680, 390, 320]) {
    testWidgets('$w genişlikte BEP listesi ve arama', (t) async {
      await servis.kaydet(await servis.listele(), {1, 2, 3});
      await fontlar(t);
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
