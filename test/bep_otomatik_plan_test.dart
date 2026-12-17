import 'dart:io';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/core/calisma_modu.dart';
import 'package:elpi_okul_yonetim/models/bep_amac.dart';
import 'package:elpi_okul_yonetim/models/bep_plan_duzenleme.dart';
import 'package:elpi_okul_yonetim/screens/bep_planlari_screen.dart';
import 'package:elpi_okul_yonetim/models/bep_otomatik_plan.dart';
import 'package:elpi_okul_yonetim/screens/bep_otomatik_plan_screen.dart';
import 'package:elpi_okul_yonetim/services/bep_amac_service.dart';
import 'package:elpi_okul_yonetim/services/bep_belge_aktar_service.dart';
import 'package:elpi_okul_yonetim/services/bep_belge_bicimi.dart';
import 'package:elpi_okul_yonetim/services/bep_otomatik_plan_service.dart';
import 'package:elpi_okul_yonetim/services/bep_planlari_service.dart';
import 'package:elpi_okul_yonetim/services/bep_sihirbaz_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_bakim_service.dart';

import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late BepListe l;
  late BepOtomatikPlanService s;
  const gain = 'Şiirin temasını belirler.';
  setUp(() async {
    await LocalDatabase.instance.close();
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    databaseFactory = WindowsMemoryFactory();
    db = await LocalDatabase.instance.database;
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
    await db.insert('SinifSube', {
      'SinifKodu': '10/A',
      'SinifSeviyesi': 10,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'SiraNo': 1});
    for (final d in [1, 2]) {
      await db.insert('Ders', {
        'DersAdi': d == 1 ? 'Türk Dili' : 'Programlama',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('DersProgrami', {
        'DersId': d,
        'SinifSubeId': 1,
        'DersSaatiId': 1,
        'Gun': d == 1 ? 'Pazartesi' : 'Salı',
        'OgretmenProfilId': 1,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
    }
    for (final id in [1, 2]) {
      await db.insert('Ogrenci', {
        'OkulNo': '$id',
        'Ad': 'Örnek',
        'Soyad': '$id',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': id,
        'SinifSubeId': 1,
        'BepMi': 1,
        'EgitimOgretimYili': '2026-2027',
        'OlusturmaTarihi': 'test',
      });
    }
    await db.insert('YillikPlan', {
      'DersId': 1,
      'OgretmenProfilId': 1,
      'SinifSeviyesi': 10,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('YillikPlanDetay', {
      'YillikPlanId': 1,
      'HaftaNo': 1,
      'Konu': 'Şiir',
      'Kazanim': gain,
      'BaslangicTarihi': '2026-09-14',
      'BitisTarihi': '2026-09-18',
      'OlusturmaTarihi': 'test',
    });
    l = await const BepPlanlariService().listele();
    s = BepOtomatikPlanService(l);
    await BepAmacService(l).kaydet(amac());
  });
  tearDown(() => LocalDatabase.instance.close());
  BepPlanIstegi istek({int ogrenci = 1, int ders = 1, bool destek = true}) =>
      BepPlanIstegi(
        ogrenci: l.ogrenciler.firstWhere((o) => o.id == ogrenci),
        dersId: ders,
        mudur: 'Müdür',
        alanlar: {'performans': 'Öğrenci soruyla temayı söylüyor.'},
        destek: destek ? {gain: BepDestek.kismi} : {},
        materyallerDogrulandi: true,
      );

  Future<BepPlanKaydi> ornekPlan() async =>
      (await s.kaydet(await s.hazirla([istek()]))).single;

  test(
    'Arşiv seçili revizyonu saklar ve önceki öğretmen onayını geri getirir',
    () async {
      final k = await ornekPlan(), o = istek().ogrenci;
      await s.durumDegistir(o, k, BepPlanDurumu.onaylandi);
      final onayli = (await s.kayitlar(o, 1)).single;
      final arsiv = await s.arsivDurumuDegistir(o, onayli, arsivle: true);
      expect(arsiv.icerik, onayli.icerik);
      expect(arsiv.arsivOncesiDurum, BepPlanDurumu.onaylandi);
      expect(arsiv.surum, onayli.surum + 1);
      expect(await s.kayitlar(o, 1), isEmpty);
      expect((await s.arsivListele()).single.plan.id, arsiv.id);
      final sonraki = await s.duzenlemeyiKaydet(
        o,
        BepPlanDuzenleme(arsiv),
        yeniRevizyon: true,
      );
      expect(sonraki.revizyon, 2);
      expect(sonraki.durum, BepPlanDurumu.taslak);
      final geri = await s.arsivDurumuDegistir(o, arsiv, arsivle: false);
      expect(geri.id, onayli.id);
      expect(geri.durum, BepPlanDurumu.onaylandi);
      expect(geri.icerik, onayli.icerik);
      expect((await s.kayitlar(o, 1)).map((e) => e.id), [sonraki.id, geri.id]);
      expect(await s.arsivListele(), isEmpty);
    },
  );

  test(
    'Arşiv, eski sürüm ve kaldırılan ders kapsamıyla değiştirilemez',
    () async {
      final k = await ornekPlan(), o = istek().ogrenci;
      final arsiv = await s.arsivDurumuDegistir(o, k, arsivle: true);
      await expectLater(
        s.arsivDurumuDegistir(o, k, arsivle: false),
        throwsStateError,
      );
      await expectLater(
        s.arsivDurumuDegistir(istek(ogrenci: 2).ogrenci, arsiv, arsivle: false),
        throwsStateError,
      );
      await db.update('DersProgrami', {'Aktif': 0}, where: 'DersId=1');
      expect(await s.arsivListele(), isEmpty);
      await expectLater(
        s.arsivDurumuDegistir(o, arsiv, arsivle: false),
        throwsStateError,
      );
      expect(
        (await db.query('BepOlusturulanPlan')).single['Durum'],
        'arsivlendi',
      );
    },
  );

  test(
    'Önceki durumu bilinmeyen eski arşiv kaydı kendiliğinden onaylanmaz',
    () async {
      final k = await ornekPlan(), o = istek().ogrenci;
      await db.update(
        'BepOlusturulanPlan',
        {'Durum': 'arsivlendi'},
        where: 'PlanId=?',
        whereArgs: [k.id],
      );
      final eski = (await s.arsivListele()).single.plan;
      expect(eski.arsivOncesiDurum, isNull);
      final geri = await s.arsivDurumuDegistir(o, eski, arsivle: false);
      expect(geri.durum, BepPlanDurumu.taslak);
    },
  );

  testWidgets('Dar ekranda BEP Arşiv açılır ve kayıt etkin listeye döner', (
    t,
  ) async {
    final k = await ornekPlan(), o = istek().ogrenci;
    final arsiv = await s.arsivDurumuDegistir(o, k, arsivle: true);
    t.view.physicalSize = const Size(320, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const MaterialApp(home: BepPlanlariScreen()));
    await t.pumpAndSettle();
    final menu = find.text('Arşiv');
    await t.ensureVisible(menu);
    await t.tap(menu);
    await t.pumpAndSettle();
    expect(find.text('BEP Arşivi'), findsOneWidget);
    await t.tap(find.byKey(ValueKey('bep-arsiv-${arsiv.id}')));
    await t.pumpAndSettle();
    expect(find.text('Arşiv öncesi: Taslak'), findsOneWidget);
    await t.tap(find.text('Arşivden çıkar'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Arşivden çıkar'));
    await t.pumpAndSettle();
    expect((await s.kayitlar(o, 1)).single.id, k.id);
    expect(find.text('Arşive kaldır'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(
      find.text('Bu yıl erişebildiğiniz arşiv kaydı yok.'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  test(
    'BEP belge aktarımında güncel revizyon ve öğrenci kapsamı korunur',
    () async {
      final plan = await ornekPlan();
      final ogrenci = istek().ogrenci;
      final secim = (ogrenci: ogrenci, plan: plan);
      final ilk = await s.aktarimIcinDogrula([secim]);
      expect(ilk.single.id, plan.id);
      await expectLater(s.aktarimIcinDogrula([secim, secim]), throwsStateError);
      await db.update(
        'BepOlusturulanPlan',
        {'Surum': plan.surum + 1},
        where: 'PlanId=?',
        whereArgs: [plan.id],
      );
      await expectLater(s.aktarimIcinDogrula([secim]), throwsStateError);

      final guncel = (await s.kayitlar(ogrenci, plan.dersId)).single;
      await db.update(
        'OgrenciSinifKayit',
        {'BepMi': 0},
        where: 'OgrenciSinifKayitId=?',
        whereArgs: [ogrenci.kayitId],
      );
      await expectLater(
        s.aktarimIcinDogrula([(ogrenci: ogrenci, plan: guncel)]),
        throwsStateError,
      );
    },
  );

  test('BEP Word taslağı aynı kayıt metnini ve plan sınırını korur', () async {
    final kayit = await ornekPlan();
    final bolum = BepBelgeAktarService.bolum(kayit);
    final zip = ZipDecoder().decodeBytes(BepBelgeBicimi.word([bolum, bolum]));
    final xml = utf8.decode(
      zip.findFile('word/document.xml')!.content as List<int>,
    );
    expect(xml, contains('Revizyon ${kayit.revizyon}'));
    expect(xml, contains('Öğrenci soruyla temayı söylüyor.'));
    expect(xml, contains('<w:pageBreakBefore/>'));
    expect(xml, contains('Başlangıç'));
  });

  test('BEP PDF yerel Türkçe fontla iki kayıtlı plan üretir', () async {
    final bolum = BepBelgeAktarService.bolum(await ornekPlan());
    final a = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final b = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    final cikti = await BepBelgeBicimi.pdf([bolum, bolum], a, b);
    expect(ascii.decode(cikti.take(5).toList()), '%PDF-');
    expect(cikti.length, greaterThan(1024));
  });

  test(
    'Düzenleme kayıtlı kaynağı korur, havuzu veya sihirbazı değiştirmez',
    () async {
      final k = await ornekPlan();
      final once = k.icerik;
      await db.update('YillikPlanDetay', {'Kazanim': 'Yeni kaynak'});
      await db.update('BepAmac', {'UzunAmac': 'Havuzda yeni amaç'});
      final d = BepPlanDuzenleme(k);
      expect(d.onizle(), once);
      d.alanlar['performans'] = 'İki denemede başardı.';
      d.alanlar['not'] = 'Tekrar gözlem yapılacak.';
      final r = d.satirlar.single;
      r.uzun = 'Şiirdeki temayı ayırt eder.';
      r.baslangic = '2026-09-15';
      r.bitis = '2026-09-30';
      r.kisalar.first.alanlar['Olcut'] = 'Dört denemenin üçünde';
      r.kisalar.add(
        BepKisaDuzenleme({
          'Metin': 'Temayı örneklendirir.',
          'Olcut': 'İki örnek',
          'Yontem': 'Model olma',
          'Materyal': 'Kart',
          'Degerlendirme': 'Gözlem',
        }),
      );
      final onizleme = d.onizle();
      expect((await s.kayitlar(istek().ogrenci, 1)).single.icerik, once);
      final kayit = await s.duzenlemeyiKaydet(
        istek().ogrenci,
        d,
        yeniRevizyon: false,
      );
      expect(kayit.icerik, onizleme);
      expect(kayit.icerik['kaynakDetaylari'], once['kaynakDetaylari']);
      expect(kayit.icerik['kazanimlar'][0]['kazanim'], gain);
      expect(
        kayit.icerik['kazanimlar'][0]['amac']['KisaAmaclar'],
        hasLength(2),
      );
      expect(kayit.icerik['kazanimlar'][0]['amac']['AmacId'], isNull);
      expect(kayit.surum, k.surum + 1);
      expect(kayit.id, k.id);
      expect(
        (await db.query('BepAmac')).single['UzunAmac'],
        'Havuzda yeni amaç',
      );
      expect(await db.query('BepPlanTaslak'), isEmpty);
      expect(
        BepPlanIstegi.kayittan(
          istek().ogrenci,
          kayit,
        ).secimler.values.single.manuel!.kisalar,
        hasLength(2),
      );
      await expectLater(
        s.duzenlemeyiKaydet(istek().ogrenci, d, yeniRevizyon: false),
        throwsStateError,
      );
    },
  );

  test('Onaylı planın içeriği yalnız yeni revizyona yazılır', () async {
    final k = await ornekPlan(), o = istek().ogrenci;
    await s.durumDegistir(o, k, BepPlanDurumu.onaylandi);
    final onayli = (await s.kayitlar(o, 1)).single;
    final d = BepPlanDuzenleme(onayli);
    d.alanlar['performans'] = 'Yeni gözlem';
    await expectLater(
      s.duzenlemeyiKaydet(o, d, yeniRevizyon: false),
      throwsStateError,
    );
    final yeni = await s.duzenlemeyiKaydet(o, d, yeniRevizyon: true);
    expect(yeni.revizyon, 2);
    expect(yeni.durum, BepPlanDurumu.taslak);
    final liste = await s.kayitlar(o, 1);
    expect(liste.last.icerik, k.icerik);
    expect(liste.last.durum, BepPlanDurumu.onaylandi);
    expect(liste.first.icerik['alanlar']['performans'], 'Yeni gözlem');
  });

  test('Geçersiz tarih ve eksik kısa amaç onaya engeldir', () async {
    final k = await ornekPlan(), o = istek().ogrenci;
    final d = BepPlanDuzenleme(k);
    d.satirlar.single.bitis = '2026-09-01';
    d.satirlar.single.kisalar.clear();
    final yeni = await s.duzenlemeyiKaydet(o, d, yeniRevizyon: false);
    expect(yeni.durum, BepPlanDurumu.eksik);
    expect(bepPlanEksikleri(yeni.icerik), hasLength(2));
    await expectLater(
      s.durumDegistir(o, yeni, BepPlanDurumu.onaylandi),
      throwsStateError,
    );
  });

  test('Farklı öğrenciye veya kaldırılan atamaya düzenleme yazılmaz', () async {
    final k = await ornekPlan();
    final d = BepPlanDuzenleme(k);
    await expectLater(
      s.duzenlemeyiKaydet(istek(ogrenci: 2).ogrenci, d, yeniRevizyon: true),
      throwsStateError,
    );
    await db.update('OgrenciSinifKayit', {'BepMi': 0});
    await expectLater(
      s.duzenlemeyiKaydet(istek().ogrenci, d, yeniRevizyon: false),
      throwsStateError,
    );
    expect((await db.query('BepOlusturulanPlan')).single['Surum'], 1);
  });

  testWidgets('Ders satırından düzenleme, önizleme, kayıt ve vazgeçme', (
    t,
  ) async {
    await ornekPlan();
    await t.binding.setSurfaceSize(const Size(390, 840));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const MaterialApp(home: BepPlanlariScreen()));
    await t.pumpAndSettle();
    Future<void> bas(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await bas(find.byTooltip('Planı düzenle').first);
    expect(find.text('BEP Plan Düzenleyici'), findsOneWidget);
    await bas(find.text('Performans ve plan bilgileri'));
    await t.enterText(find.byType(TextFormField).first, 'Yeni performans');
    await t.pumpAndSettle();
    await bas(find.text('Önizle'));
    expect(find.textContaining('Yeni performans'), findsOneWidget);
    expect(find.text('Öğretmen olarak onayla'), findsNothing);
    await bas(find.text('Düzenlemeye dön'));
    await bas(find.text('Taslağı kaydet'));
    expect(
      (await s.kayitlar(
        istek().ogrenci,
        1,
      )).single.icerik['alanlar']['performans'],
      'Yeni performans',
    );
    await bas(find.text('Planı düzenle'));
    if (find.byType(TextFormField).evaluate().isEmpty) {
      await bas(find.text('Performans ve plan bilgileri'));
    }
    await t.enterText(find.byType(TextFormField).first, 'Kaydedilmemeli');
    await t.pumpAndSettle();
    await bas(find.text('İptal'));
    await bas(find.text('Vazgeç'));
    expect(find.textContaining('Yeni performans'), findsOneWidget);
    expect(find.textContaining('Kaydedilmemeli'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Dar koyu ekranda amaç ve materyal düzenleme onayları yeniler', (
    t,
  ) async {
    final k = await ornekPlan();
    await t.binding.setSurfaceSize(const Size(320, 760));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: BepKayitOnizlemeScreen(
          liste: l,
          ogrenci: istek().ogrenci,
          kayit: k,
          duzenle: true,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(ExpansionTile).last);
    await t.pumpAndSettle();
    final materyal = find.widgetWithText(TextFormField, 'Materyal').first;
    await t.ensureVisible(materyal);
    await t.enterText(materyal, 'Yeni materyal');
    await t.pumpAndSettle();
    await t.tap(find.text('Taslağı kaydet'));
    await t.pumpAndSettle();
    final yeni = (await s.kayitlar(istek().ogrenci, 1)).single;
    expect(yeni.icerik['materyallerDogrulandi'], false);
    expect(yeni.icerik['kazanimlar'][0]['secimOnayi'], false);
    expect(yeni.durum, BepPlanDurumu.eksik);
    expect(t.takeException(), isNull);
  });
  test('Eksik kazanıma manuel amaç eklenir ve tekrar kaldırılabilir', () async {
    final k = (await s.kaydet(await s.hazirla([istek(destek: false)]))).single;
    final d = BepPlanDuzenleme(k);
    final r = d.satirlar.single;
    expect(r.amacVar, isTrue);
    r.kisalar.clear();
    r.destek = BepDestek.kismi;
    r.uzun = 'Metni yorumlar.';
    r.kisalar.add(BepKisaDuzenleme(amac().kisalar.first.toMap()));
    r.onay = true;
    final o = istek().ogrenci;
    final tamam = await s.duzenlemeyiKaydet(o, d, yeniRevizyon: false);
    expect(tamam.durum, BepPlanDurumu.taslak);
    final tekrar = BepPlanDuzenleme(tamam);
    tekrar.satirlar.single.uzun = '';
    tekrar.satirlar.single.kisalar.clear();
    final eksik = await s.duzenlemeyiKaydet(o, tekrar, yeniRevizyon: true);
    expect(eksik.icerik['kazanimlar'][0]['amac'], isNull);
    expect(eksik.durum, BepPlanDurumu.eksik);
    expect((await s.kayitlar(o, 1)).last.icerik, tamam.icerik);
  });

  test('Onay bekleyen plan düzenlenince yeniden taslak olur', () async {
    final k = await ornekPlan(), o = istek().ogrenci;
    await s.durumDegistir(o, k, BepPlanDurumu.onayBekliyor);
    final bekleyen = (await s.kayitlar(o, 1)).single;
    final d = BepPlanDuzenleme(bekleyen);
    d.alanlar['not'] = 'Yeni açıklama';
    final yeni = await s.duzenlemeyiKaydet(o, d, yeniRevizyon: false);
    expect(yeni.durum, BepPlanDurumu.taslak);
    await expectLater(
      s.durumDegistir(o, bekleyen, BepPlanDurumu.onaylandi),
      throwsStateError,
    );
  });

  testWidgets(
    'Onaylı plan yeni revizyonla düzenlenir ve eski kayıt açılabilir',
    (t) async {
      final k = await ornekPlan(), o = istek().ogrenci;
      await s.durumDegistir(o, k, BepPlanDurumu.onaylandi);
      await t.binding.setSurfaceSize(const Size(420, 960));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(const MaterialApp(home: BepPlanlariScreen()));
      await t.pumpAndSettle();
      Future<void> bas(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await bas(find.byTooltip('Planı önizle').first);
      await bas(find.text('Yeni revizyon oluştur'));
      expect(find.text('Taslağı kaydet'), findsNothing);
      await bas(find.text('Yeni revizyon kaydet'));
      expect(find.textContaining('Revizyon 2 • Taslak'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await bas(find.byTooltip('Planı önizle').first);
      await bas(find.text('Revizyon 1 • Onaylandı'));
      expect(find.text('Yeni revizyon oluştur'), findsOneWidget);
      expect((await s.kayitlar(o, 1)).last.icerik, k.icerik);
      expect(t.takeException(), isNull);
    },
  );

  test(
    'Kesin eşleşme, destek filtresi, tarihler ve deterministik üretim',
    () async {
      final a = (await s.hazirla([istek()])).single,
          b = (await s.hazirla([istek()])).single;
      expect(a.icerik, b.icerik);
      expect(a.eksikler, isEmpty);
      final row = (a.icerik['kazanimlar'] as List).single as Map;
      expect((row['amac'] as Map)['KisaAmaclar'], hasLength(1));
      expect(row['baslangic'], '2026-09-14');
      expect(await db.query('BepOlusturulanPlan'), isEmpty);
    },
  );
  test(
    'Bilinmeyen destek ve eşleşmeyen kazanım atlanmaz, onaylanamaz',
    () async {
      await db.update('YillikPlanDetay', {'Kazanim': '$gain\nYeni kazanım'});
      final t = (await s.hazirla([istek(destek: false)])).single;
      expect(t.icerik['kazanimlar'], hasLength(2));
      expect(t.eksikler.any((e) => e.contains('değerlendirilmedi')), isTrue);
      final k = (await s.kaydet([t])).single;
      expect(k.durum, BepPlanDurumu.eksik);
      await expectLater(
        s.durumDegistir(istek().ogrenci, k, BepPlanDurumu.onaylandi),
        throwsStateError,
      );
    },
  );
  test(
    'Yıllık plansız ders eksik taslak olur, başka dersin kaynağı alınmaz',
    () async {
      final t = (await s.hazirla([istek(ders: 2)])).single;
      expect(t.icerik['yillikPlanId'], isNull);
      expect(t.icerik['kazanimlar'], isEmpty);
      expect(t.eksikler, isNotEmpty);
    },
  );
  test(
    'Boş havuzda 12 kazanım için amaçlar kendiliğinden üretilir; gözlem uydurulmaz',
    () async {
      await db.delete('BepKisaAmac');
      await db.delete('BepAmac');
      final gains = [
        for (var n = 1; n <= 12; n++) 'Tasarımda $n. işlemi uygular.',
      ];
      await db.update('YillikPlanDetay', {
        'Kazanim': gains.join('\n'),
        'YontemTeknik': 'Gösterip yaptırma',
        'AracGerec': 'Örnek tasarım',
      });
      final i = BepPlanIstegi(ogrenci: istek().ogrenci, dersId: 1);
      final t = (await s.hazirla([i])).single;
      final rows = (t.icerik['kazanimlar'] as List).cast<Map>();
      expect(rows, hasLength(12));
      for (final (n, r) in rows.indexed) {
        expect(r['destek'], 'bilinmiyor');
        expect(r['secimOnayi'], false);
        expect(r['otomatikOneri'], true);
        final a = r['amac'] as Map;
        expect(a['UzunAmac'], gains[n]);
        expect(a['AmacId'], isNull);
        expect(a['Onay'], 'oneri');
        final shorts = (a['KisaAmaclar'] as List).cast<Map>();
        expect(shorts, hasLength(3));
        expect(shorts.map((k) => k['Destek']).toSet(), {
          'yogun',
          'kismi',
          'bagimsiz',
        });
        for (final k in shorts) {
          expect(k['Olcut'], startsWith('Öneri:'));
          expect(k['Yontem'], 'Gösterip yaptırma');
          expect(k['Materyal'], 'Örnek tasarım');
        }
      }
      expect(t.icerik['alanlar'], isEmpty);
      expect(t.eksikler.any((e) => e.contains('amaç eşleşmesi')), false);
      expect(
        t.eksikler.where((e) => e.contains('henüz değerlendirilmedi')),
        hasLength(1),
      );
      expect((await s.hazirla([i])).single.icerik, t.icerik);
      final k = (await s.kaydet([t])).single;
      expect(k.durum, BepPlanDurumu.eksik);
      await expectLater(
        s.durumDegistir(i.ogrenci, k, BepPlanDurumu.onaylandi),
        throwsStateError,
      );
      final d = BepPlanDuzenleme(k);
      d.alanlar['not'] = 'Gözlem yapılacak.';
      final yeni = await s.duzenlemeyiKaydet(i.ogrenci, d, yeniRevizyon: false);
      expect(yeni.icerik['kazanimlar'], k.icerik['kazanimlar']);
      final bolum = BepBelgeAktarService.bolum(yeni).satirlar.join('\n');
      expect(bolum, contains('Uzun dönemli amaç: ${gains.first}'));
      expect(bolum, contains('Otomatik amaç ve ölçüt önerisi'));
      expect(await db.query('BepAmac'), isEmpty);
      final secim = BepPlanDuzenleme(yeni);
      secim.satirlar.first.destek = BepDestek.kismi;
      secim.satirlar.first.onay = true;
      expect(
        secim.onizle()['kazanimlar'][0]['amac']['KisaAmaclar'],
        hasLength(1),
      );
    },
  );

  test(
    'Değerlendirilmiş kazanımda yalnız uygun destek önerisi oluşturulur',
    () async {
      await db.delete('BepKisaAmac');
      await db.delete('BepAmac');
      final t = (await s.hazirla([istek()])).single;
      final r = (t.icerik['kazanimlar'] as List).single as Map;
      expect((r['amac'] as Map)['KisaAmaclar'], hasLength(1));
      expect(
        ((r['amac'] as Map)['KisaAmaclar'] as List).single['Destek'],
        'kismi',
      );
      expect(r['secimOnayi'], false);
    },
  );

  test('Birden fazla kesin amaçta sessiz seçim yapılmaz', () async {
    await BepAmacService(l).kaydet(amac(uzun: 'İkinci amaç'));
    final t = (await s.hazirla([istek()])).single;
    expect(
      (((t.icerik['kazanimlar'] as List).single as Map)['amac']
          as Map)['AmacId'],
      isNull,
    );
    expect(
      ((t.icerik['kazanimlar'] as List).single as Map)['otomatikOneri'],
      true,
    );
    expect(t.adaylar.values.single, hasLength(2));
  });
  testWidgets(
    'Havuz doldurmadan otomatik amaç önizlenir ve yazı yazmadan uygun bulunur',
    (t) async {
      await db.delete('BepKisaAmac');
      await db.delete('BepAmac');
      await t.pumpWidget(
        MaterialApp(
          home: BepOtomatikPlanScreen(liste: l, istekler: [istek()]),
        ),
      );
      await t.tap(find.text('Planları oluştur'));
      await t.pumpAndSettle();
      expect(find.textContaining('1 hazırlanan uzun amaç'), findsOneWidget);
      await t.tap(find.text(gain));
      await t.pumpAndSettle();
      final onay = find.text('Öneriyi uygun buldum');
      await t.ensureVisible(onay);
      await t.pumpAndSettle();
      await t.tap(onay);
      await t.pumpAndSettle();
      expect(find.text('Öneri uygun bulundu'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  test('Önizlemeden sonra değişen kaynak kaydı durdurur', () async {
    final t = await s.hazirla([istek()]);
    await db.update('YillikPlanDetay', {'Kazanim': 'Değişti'});
    await expectLater(s.kaydet(t), throwsStateError);
    expect(await db.query('BepOlusturulanPlan'), isEmpty);
  });
  test('Mükerrer plan kararı ve toplu hata tüm kayıtları geri alır', () async {
    await s.kaydet(await s.hazirla([istek(ogrenci: 2)]));
    final t = await s.hazirla([istek(), istek(ogrenci: 2)]);
    await expectLater(s.kaydet(t), throwsStateError);
    expect(await db.query('BepOlusturulanPlan'), hasLength(1));
  });
  test(
    'Öğrencilerin performansları karışmaz ve kaynak kopyası korunur',
    () async {
      for (final id in [1, 2]) {
        await db.insert('BepPlanTaslak', {
          'OgretmenProfilId': 1,
          'OgrenciSinifKayitId': id,
          'DersId': 1,
          'Surum': 1,
          'IcerikJson':
              '{"alanlar":{"performans":"Öğrenci $id"},"destek":{"$gain":"kismi"}}',
        });
      }
      final t = await s.hazirla([
        for (final o in l.ogrenciler) BepPlanIstegi(ogrenci: o, dersId: 1),
      ]);
      expect((t[0].icerik['alanlar'] as Map)['performans'], 'Öğrenci 1');
      expect((t[1].icerik['alanlar'] as Map)['performans'], 'Öğrenci 2');
      final k = await s.kaydet(t);
      await db.update('BepAmac', {'UzunAmac': 'Sonradan değişti'});
      final yeniden = (await s.kayitlar(l.ogrenciler.first, 1)).single;
      expect(yeniden.icerik, k.first.icerik);
    },
  );
  test(
    'Onay açık işlemdir, onaylı kayıt korunur, yeni revizyon ayrı saklanır',
    () async {
      final k = (await s.kaydet(await s.hazirla([istek()]))).single;
      expect(k.durum, BepPlanDurumu.taslak);
      await s.durumDegistir(istek().ogrenci, k, BepPlanDurumu.onayBekliyor);
      final bekleyen = (await s.kayitlar(istek().ogrenci, 1)).single;
      await s.durumDegistir(istek().ogrenci, bekleyen, BepPlanDurumu.onaylandi);
      final t = await s.hazirla([istek()]);
      await expectLater(
        s.kaydet(t, hedefler: {istek().anahtar: k.id}),
        throwsStateError,
      );
      final ikinci = (await s.kaydet(
        t,
        hedefler: {istek().anahtar: null},
      )).single;
      expect(ikinci.revizyon, 2);
      expect(await db.query('BepOlusturulanPlan'), hasLength(2));
      expect(
        (await const BepPlanlariService().listele()).satirlar
            .firstWhere((r) => r.ogrenciId == 1 && r.ders.dersId == 1)
            .durum,
        BepDurum.taslak,
      );
    },
  );
  test(
    'Taslak düzenlemesi sürümü artırır, eski önizleme tekrar yazılamaz',
    () async {
      final k = (await s.kaydet(await s.hazirla([istek()]))).single;
      final t = await s.hazirla([istek()]);
      final yeni = (await s.kaydet(
        t,
        hedefler: {istek().anahtar: k.id},
      )).single;
      expect(yeni.id, k.id);
      expect(yeni.surum, 2);
      await expectLater(
        s.kaydet(t, hedefler: {istek().anahtar: k.id}),
        throwsStateError,
      );
      final acilan = BepPlanIstegi.kayittan(istek().ogrenci, yeni);
      expect((await s.hazirla([acilan])).single.icerik, yeni.icerik);
    },
  );
  test('Kapsam değişimi ve tekrarlı öğrenci/ders engellenir', () async {
    await expectLater(s.hazirla([istek(), istek()]), throwsStateError);
    await db.update('OgrenciSinifKayit', {
      'BepMi': 0,
    }, where: 'OgrenciSinifKayitId=1');
    await expectLater(s.hazirla([istek()]), throwsStateError);
  });
  test(
    'Eksik/geçersiz tarihler uydurulmaz, ölçüt veya materyal eksikse onay durur',
    () async {
      await db.update('YillikPlanDetay', {
        'BaslangicTarihi': '2026-02-30',
        'BitisTarihi': null,
      });
      final t = (await s.hazirla([istek()])).single;
      expect(((t.icerik['kazanimlar'] as List).single as Map)['baslangic'], '');
      final p = t.icerik;
      (((p['kazanimlar'] as List).single['amac'] as Map)['KisaAmaclar'] as List)
              .single['Olcut'] =
          '';
      p['materyallerDogrulandi'] = false;
      expect(
        bepPlanEksikleri(p).any((e) => e.contains('Başarı ölçütü')),
        isTrue,
      );
      expect(
        bepPlanEksikleri(p).any((e) => e.contains('Materyallerin')),
        isTrue,
      );
    },
  );
  test('V36 plan ve revizyonlar yedek geri yüklemesinde korunur', () async {
    await s.kaydet(await s.hazirla([istek()]));
    final original = await db.query('BepOlusturulanPlan');
    final dir = await Directory.systemTemp.createTemp('bep05_backup_');
    addTearDown(() => dir.delete(recursive: true));
    final b = BireyselBakimService(
      databaseGetir: () => LocalDatabase.instance.database,
      alanGetir: () async => dir,
      modGetir: () async => CalismaModu.bireyselOgretmen,
    );
    final y = await b.yedekle();
    expect(y.sayilar['BepOlusturulanPlan'], 1);
    await db.delete('BepOlusturulanPlan');
    await b.geriYukle(await b.incele(y.dosya), onayMetni: 'GY');
    expect(await db.query('BepOlusturulanPlan'), original);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
  testWidgets('320 genişlikte açık ve koyu tema, toplu liste ve önizleme', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (final b in [Brightness.light, Brightness.dark]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: b),
          home: BepOtomatikPlanScreen(
            key: ValueKey(b),
            liste: l,
            istekler: [istek()],
          ),
        ),
      );
      expect(find.text('1 öğrenci/ders planı'), findsOneWidget);
      await t.tap(find.text('Planları oluştur'));
      await t.pumpAndSettle();
      expect(find.textContaining('1 kazanım'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  test(
    'Kaynak kimliği metin eşleşmesinden önce gelir; konu önerisi açık seçim ister',
    () async {
      await BepAmacService(l).kaydet(
        BepAmac(
          dersId: 1,
          seviye: 10,
          konu: 'Şiir',
          kazanim: gain,
          kaynakKimligi: '1:1:0',
          kaynakTuru: 'yillik',
          kaynakBilgisi: 'Yıllık kaynak',
          uzunAmac: 'Kaynağa bağlı amaç',
          onay: BepAmacOnay.onayli,
          kisalar: amac().kisalar,
        ),
      );
      final t = (await s.hazirla([istek()])).single;
      expect(
        (((t.icerik['kazanimlar'] as List).single as Map)['amac']
            as Map)['UzunAmac'],
        'Kaynağa bağlı amaç',
      );
      await db.update('YillikPlanDetay', {'Kazanim': 'Farklı kazanım'});
      final i = istek().duzelt(
        secimler: {'1:1:0': const BepSatirSecimi(destek: BepDestek.kismi)},
      );
      final oneri = (await s.hazirla([i])).single;
      expect(
        (((oneri.icerik['kazanimlar'] as List).single as Map)['amac']
            as Map)['KaynakKazanim'],
        'Farklı kazanım',
      );
      final secilen = (await s.hazirla([
        i.duzelt(
          secimler: {
            '1:1:0': const BepSatirSecimi(
              destek: BepDestek.kismi,
              amacId: 1,
              onay: true,
            ),
          },
        ),
      ])).single;
      expect(secilen.eksikler, isEmpty);
    },
  );
  test(
    'Kaydedilmiş seçimin kaynağı değişirse eski amaç sessizce taşınmaz',
    () async {
      final k = (await s.kaydet(await s.hazirla([istek()]))).single;
      final i = BepPlanIstegi.kayittan(istek().ogrenci, k);
      await db.update('YillikPlanDetay', {'Kazanim': 'Farklı kazanım'});
      final t = (await s.hazirla([i])).single;
      expect(
        (((t.icerik['kazanimlar'] as List).single as Map)['amac']
            as Map)['AmacId'],
        isNull,
      );
      expect(
        ((t.icerik['kazanimlar'] as List).single as Map)['otomatikOneri'],
        true,
      );
    },
  );
  test('Birden çok yıllık planda öğretmen seçimi gereklidir', () async {
    await db.insert('YillikPlan', {
      'DersId': 1,
      'OgretmenProfilId': 1,
      'SinifSeviyesi': 10,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    final t = (await s.hazirla([istek()])).single;
    expect(t.icerik['yillikPlanId'], isNull);
    expect(
      (await s.hazirla([istek().duzelt(yillikPlanId: 1)])).single.eksikler,
      isEmpty,
    );
  });
  test(
    'Gerçek v35 dosyası v36 geçişinde havuzu, verileri ve geri dönüş yedeğini korur',
    () async {
      final once = await db.query('BepAmac');
      await db.execute('DROP TABLE BepOlusturulanPlan');
      await db.execute('PRAGMA user_version=35');
      final dir = await Directory.systemTemp.createTemp('bep05_migration_');
      addTearDown(() async {
        await LocalDatabase.instance.close();
        await dir.delete(recursive: true);
      });
      await db.execute('VACUUM INTO ?', [
        '${dir.path}/okul_yonetim_bireysel.db',
      ]);
      await LocalDatabase.instance.close();
      databaseFactory = _DosyaFactory(dir.path);
      db = await LocalDatabase.instance.database;
      expect(
        Sqflite.firstIntValue(await db.rawQuery('PRAGMA user_version')),
        36,
      );
      expect(await db.query('BepAmac'), once);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      final yedek = dir.listSync().whereType<File>().singleWhere(
        (f) => f.path.contains('v36-oncesi'),
      );
      final eski = WindowsMemoryDatabase(dosyaYolu: yedek.path);
      try {
        expect(await eski.getVersion(), 35);
        expect(await eski.query('BepAmac'), once);
        expect(
          (await eski.rawQuery('PRAGMA integrity_check')).single.values.single,
          'ok',
        );
      } finally {
        await eski.close();
      }
      final k = (await s.kaydet(await s.hazirla([istek()]))).single;
      await LocalDatabase.instance.close();
      db = await LocalDatabase.instance.database;
      expect((await s.kayitlar(istek().ogrenci, 1)).single.icerik, k.icerik);
    },
  );
  test('V35 ZIP yedeği özgün dosya değişmeden v36 içinde açılır', () async {
    final dir = await Directory.systemTemp.createTemp('bep05_legacy_');
    addTearDown(() => dir.delete(recursive: true));
    final b = BireyselBakimService(
      databaseGetir: () => LocalDatabase.instance.database,
      alanGetir: () async => dir,
      modGetir: () async => CalismaModu.bireyselOgretmen,
    );
    final y = await b.yedekle();
    final a = ZipDecoder().decodeBytes(await y.dosya.readAsBytes());
    final m =
        jsonDecode(utf8.decode(a.findFile('yedek.json')!.content as List<int>))
            as Map;
    m['sema'] = 35;
    (m['tablolar'] as Map).remove('BepOlusturulanPlan');
    (m['kolonlar'] as Map).remove('BepOlusturulanPlan');
    final data = utf8.encode(jsonEncode(m));
    final legacy = await File('${dir.path}/v35.zip').writeAsBytes(
      ZipEncoder().encode(
        Archive()..addFile(ArchiveFile('yedek.json', data.length, data)),
      )!,
    );
    final bytes = await legacy.readAsBytes();
    await b.geriYukle(await b.incele(legacy), onayMetni: 'GY');
    expect(await db.query('BepAmac'), hasLength(1));
    expect(await db.query('BepOlusturulanPlan'), isEmpty);
    expect(await legacy.readAsBytes(), bytes);
  });

  test(
    'İki öğrenci ve iki ders dört ayrı plan üretir; manuel çoklu kısa amaç desteklenir',
    () async {
      final t = await s.hazirla([
        for (final o in [1, 2])
          for (final d in [1, 2]) istek(ogrenci: o, ders: d),
      ]);
      expect(await s.kaydet(t), hasLength(4));
      final i = istek().duzelt(
        secimler: {
          '1:1:0': BepSatirSecimi(
            destek: BepDestek.kismi,
            onay: true,
            manuel: BepAmac(
              dersId: 1,
              seviye: 10,
              kazanim: gain,
              kaynakBilgisi: 'Öğretmen girişi',
              uzunAmac: 'Manuel uzun amaç',
              kisalar: [
                ...amac().kisalar.where((k) => k.destek == BepAmacDestek.kismi),
                const BepKisaAmac(
                  metin: 'Temaya kanıt gösterir.',
                  destek: BepAmacDestek.kismi,
                  olcut: 'İki metinde',
                  yontem: 'Soru cevap',
                  materyal: 'Metin',
                  degerlendirme: 'Gözlem',
                ),
              ],
            ),
          ),
        },
      );
      final m = (await s.hazirla([i])).single;
      expect(m.eksikler, isEmpty);
      expect(
        (((m.icerik['kazanimlar'] as List).single as Map)['amac']
            as Map)['KisaAmaclar'],
        hasLength(2),
      );
    },
  );
  testWidgets(
    'Kayıtlı anlık kopya görüntülenir, açık öğretmen onayı saklanır',
    (t) async {
      final k = (await s.kaydet(await s.hazirla([istek()]))).single;
      await t.pumpWidget(
        MaterialApp(
          home: BepKayitOnizlemeScreen(
            liste: l,
            ogrenci: istek().ogrenci,
            kayit: k,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Şiiri yorumlar.'), findsOneWidget);
      await t.tap(find.text('Öğretmen olarak onayla'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Resmî BEP geliştirme birimi'),
        findsOneWidget,
      );
      await t.tap(find.text('Onayla'));
      await t.pumpAndSettle();
      expect(
        (await s.kayitlar(istek().ogrenci, 1)).single.durum,
        BepPlanDurumu.onaylandi,
      );
      expect(find.textContaining('Onaylandı'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}

class _DosyaFactory extends WindowsMemoryFactory {
  _DosyaFactory(this.klasor);
  final String klasor;
  @override
  Future<String> getDatabasesPath() async => klasor;
  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    final d = WindowsMemoryDatabase(dosyaYolu: path);
    try {
      await options?.onConfigure?.call(d);
      final old = await d.getVersion(), next = options?.version;
      if (next != null && old < next) {
        await d.transaction((tx) async {
          if (old == 0) {
            await options?.onCreate?.call(d, next);
          } else {
            await options?.onUpgrade?.call(d, old, next);
          }
          await d.execute('PRAGMA user_version=$next');
        });
      }
      await options?.onOpen?.call(d);
      return d;
    } catch (_) {
      await d.close();
      rethrow;
    }
  }
}

BepAmac amac({String uzun = 'Şiiri yorumlar.'}) => BepAmac(
  dersId: 1,
  seviye: 10,
  konu: 'Şiir',
  kazanim: 'Şiirin temasını belirler.',
  kaynakBilgisi: 'Öğretmen',
  uzunAmac: uzun,
  onay: BepAmacOnay.onayli,
  kisalar: [
    const BepKisaAmac(
      metin: 'Temayı söyler.',
      destek: BepAmacDestek.kismi,
      olcut: '3 gözlemin 2’sinde',
      yontem: 'Soru cevap',
      materyal: 'Şiir metni',
      degerlendirme: 'Gözlem',
    ),
    const BepKisaAmac(
      metin: 'Temayı bağımsız açıklar.',
      destek: BepAmacDestek.bagimsiz,
      olcut: 'İki örnekte',
      yontem: 'Bireysel',
      materyal: 'Metin',
      degerlendirme: 'Gözlem',
    ),
  ],
);
