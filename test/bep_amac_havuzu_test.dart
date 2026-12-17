import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/core/calisma_modu.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/models/bep_amac.dart';
import 'package:elpi_okul_yonetim/models/ortak_import.dart';
import 'package:elpi_okul_yonetim/screens/bep_amac_havuzu_screen.dart';
import 'package:elpi_okul_yonetim/services/bep_amac_service.dart';
import 'package:elpi_okul_yonetim/services/bep_planlari_service.dart';
import 'package:elpi_okul_yonetim/services/belge_disari_aktar_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_bakim_service.dart';
import 'package:elpi_okul_yonetim/services/ortak_import_service.dart';
import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late BepListe liste;
  late BepAmacService servis;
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
    for (final ad in ['Türk Dili ve Edebiyatı', 'Nesne Tabanlı Programlama']) {
      final d = await db.insert('Ders', {
        'DersAdi': ad,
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
    await db.insert('Ogrenci', {
      'OkulNo': '1',
      'Ad': 'Test',
      'Soyad': 'Öğrenci',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('OgrenciSinifKayit', {
      'OgrenciId': 1,
      'SinifSubeId': 1,
      'BepMi': 1,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('BepPlanTaslak', {
      'OgretmenProfilId': 1,
      'OgrenciSinifKayitId': 1,
      'DersId': 1,
      'IcerikJson': '{"onayliPlanAnlikKopyasi":"koru"}',
      'Surum': 1,
    });
    final p = await db.insert('YillikPlan', {
      'DersId': 1,
      'OgretmenProfilId': 1,
      'SinifSeviyesi': 10,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('YillikPlanDetay', {
      'YillikPlanId': p,
      'Konu': 'Şiir',
      'Kazanim': 'Şiirin temasını belirler.',
      'HaftaNo': 1,
      'OlusturmaTarihi': 'test',
    });
    await db.insert('YillikPlanDetay', {
      'YillikPlanId': p,
      'Konu': 'Yalnız konu başlığı',
      'HaftaNo': 2,
      'OlusturmaTarihi': 'test',
    });
    liste = await const BepPlanlariService().listele();
    servis = BepAmacService(liste);
  });
  tearDown(() => LocalDatabase.instance.close());
  BepAmac amac({
    int? id,
    int surum = 0,
    String uzun = 'Şiirleri inceler.',
    int ders = 1,
    int seviye = 10,
    BepAmacOnay onay = BepAmacOnay.oneri,
    List<BepKisaAmac>? kisalar,
    String kimlik = '',
    String tur = 'manuel',
  }) => BepAmac(
    id: id,
    surum: surum,
    dersId: ders,
    seviye: seviye,
    konu: 'Şiir',
    kazanim: 'Şiirin temasını belirler.',
    uzunAmac: uzun,
    kaynakBilgisi: 'Öğretmen amaç şablonu',
    kaynakTuru: tur,
    kaynakKimligi: kimlik,
    onay: onay,
    kisalar:
        kisalar ??
        [
          const BepKisaAmac(
            metin: 'Örnek şiirin temasını söyler.',
            destek: BepAmacDestek.kismi,
            olcut: '3 gözlemin 2’sinde',
            yontem: 'Soru-cevap',
            materyal: 'Şiir metni',
            degerlendirme: 'Sözlü gözlem',
          ),
          const BepKisaAmac(
            metin: 'Şiirdeki duyguya örnek verir.',
            destek: BepAmacDestek.bagimsiz,
            olcut: 'İki örnekte',
            yontem: 'Bireysel çalışma',
            materyal: 'Metin',
            degerlendirme: 'Çalışma örneği',
          ),
        ],
  );

  test(
    'Çoklu kısa amaç, düzenleme, mükerrer, eski sürüm ve anlık kopya',
    () async {
      final oldPlans = await db.query('BepPlanTaslak');
      await servis.kaydet(amac());
      final a = (await servis.getir()).single;
      expect(a.kisalar, hasLength(2));
      final snapshot = jsonEncode(a.anlikKopya());
      await expectLater(servis.kaydet(amac()), throwsStateError);
      await servis.kaydet(
        amac(id: a.id, surum: a.surum, uzun: 'Şiirleri yorumlar.'),
      );
      await expectLater(
        servis.kaydet(amac(id: a.id, surum: a.surum)),
        throwsStateError,
      );
      expect(jsonEncode(a.anlikKopya()), snapshot);
      expect(await db.query('BepPlanTaslak'), oldPlans);
      await servis.kaydet(amac(uzun: 'Kopyalanan amaç'));
      expect(await servis.getir(), hasLength(2));
    },
  );

  test(
    'Yıllık plan kaynağı, konu başlığı dışlama ve kaynak değişimi',
    () async {
      final source = (await servis.kaynaklar()).single;
      expect(source.kazanim, 'Şiirin temasını belirler.');
      final oneri = BepAmacService.yillikOnerisi(source);
      expect(oneri.kisalar.map((k) => k.destek), BepAmacDestek.values);
      expect(oneri.kisalar.every((k) => k.olcut.isEmpty), isTrue);
      expect(oneri.onay, BepAmacOnay.oneri);
      expect(oneri.kaynakKimligi, source.kimlik);
      await servis.kaydet(amac(kimlik: source.kimlik, tur: 'yillik'));
      final a = (await servis.getir()).single;
      await db.update('YillikPlanDetay', {
        'Kazanim': 'Değişti',
      }, where: 'YillikPlanDetayId=1');
      expect(
        (await servis.getir()).single.kazanim,
        'Şiirin temasını belirler.',
      );
      await expectLater(
        servis.kaydet(
          amac(id: a.id, surum: a.surum, kimlik: source.kimlik, tur: 'yillik'),
        ),
        throwsStateError,
      );
    },
  );

  test(
    'Türkçe kesin eşleşme, konu önerisi, farklı ders/sınıf ve değerlendirilmemiş',
    () async {
      await servis.kaydet(amac(onay: BepAmacOnay.onayli));
      await servis.kaydet(amac(ders: 2, onay: BepAmacOnay.onayli));
      await servis.kaydet(amac(seviye: 9, onay: BepAmacOnay.onayli));
      final all = await servis.getir();
      List<BepAmacEslesmesi> find(
        String text, {
        BepAmacDestek? destek = BepAmacDestek.kismi,
      }) => BepAmacService.eslestir(
        all,
        dersId: 1,
        seviye: 10,
        kazanim: text,
        konu: 'ŞİİR',
        destek: destek,
      );
      final exact = find('  ŞİİRİN   TEMASINI BELİRLER. ');
      expect(exact, hasLength(1));
      expect(exact.single.kesin, isTrue);
      expect(exact.single.kisalar.single.destek, BepAmacDestek.kismi);
      expect(find('Farklı kazanım').single.kesin, isFalse);
      expect(find('Şiirin temasını belirler.', destek: null), isEmpty);
      expect(
        find('Şiirin temasını belirler.', destek: BepAmacDestek.yogun),
        isEmpty,
      );
      expect(
        BepAmacService.eslestir(
          all,
          dersId: 1,
          seviye: 10,
          kazanim: 'İlgisiz',
          konu: 'Farklı',
          destek: BepAmacDestek.kismi,
        ),
        isEmpty,
      );
    },
  );

  test(
    'Örnek ve öneri onaylı sayılmaz; pasif kayıt eşleşmez ve plan korunur',
    () async {
      await servis.kaydet(amac());
      var a = (await servis.getir()).single;
      List<BepAmacEslesmesi> match(List<BepAmac> all) =>
          BepAmacService.eslestir(
            all,
            dersId: 1,
            seviye: 10,
            kazanim: a.kazanim,
            konu: a.konu,
            destek: BepAmacDestek.kismi,
          );
      expect(match([a]).single.kesin, isFalse);
      await servis.pasifeAl(a);
      a = (await servis.getir()).single;
      expect(match([a]), isEmpty);
      expect(await db.query('BepPlanTaslak'), hasLength(1));
      await servis.kaydet(amac(uzun: 'Örnek', onay: BepAmacOnay.ornek));
      expect(match(await servis.getir()), isEmpty);
    },
  );

  test('Eksik ölçütle onaylanamaz, tekrarlı kısa amaç engellenir', () async {
    const short = BepKisaAmac(metin: 'Yazar.', destek: BepAmacDestek.yogun);
    await expectLater(
      servis.kaydet(amac(onay: BepAmacOnay.onayli, kisalar: [short])),
      throwsStateError,
    );
    await expectLater(
      servis.kaydet(amac(kisalar: [short, short])),
      throwsStateError,
    );
    expect(await servis.getir(), isEmpty);
  });

  Map<String, String> row({
    String kisa = 'Temayı söyler.',
    String uzun = 'Şiiri inceler.',
  }) => {
    'ders': 'TÜRK DİLİ VE EDEBİYATI',
    'seviye': '10',
    'konu': 'Şiir',
    'kazanim': 'Şiirin temasını belirler.',
    'uzun': uzun,
    'kisa': kisa,
    'destek': 'Kısmi destekli',
    'kaynak': 'Öğretmen şablonu',
    'onay': 'Öğretmen onaylı',
  };
  test(
    'Ortak import ön izleme, çoklu kısa amaç ve atomik mükerrer koruması',
    () async {
      final preview = await servis.onIzle([
        ImportKaynakSatiri('1', 'Satır 1', row()),
        ImportKaynakSatiri('2', 'Satır 2', row(kisa: 'Duyguyu söyler.')),
      ]);
      expect(await servis.getir(), isEmpty);
      expect(preview.kayitlar.every((r) => r.aktarilabilir), isTrue);
      await expectLater(servis.aktar(preview, {}), throwsStateError);
      await servis.aktar(preview, {'1', '2'});
      var all = await servis.getir();
      expect(all, hasLength(1));
      expect(all.single.kisalar, hasLength(2));
      expect(all.single.onay, BepAmacOnay.oneri);
      final next = await servis.onIzle([
        ImportKaynakSatiri('3', '3', row(uzun: 'Yeni amaç')),
        ImportKaynakSatiri('4', '4', row(uzun: 'Yarışan amaç')),
      ]);
      await servis.kaydet(amac(uzun: 'Yarışan amaç'));
      await expectLater(servis.aktar(next, {'3', '4'}), throwsStateError);
      all = await servis.getir();
      expect(all.any((a) => a.uzunAmac == 'Yeni amaç'), isFalse);
      final bad = await servis.onIzle([
        ImportKaynakSatiri('5', '5', row()),
        ImportKaynakSatiri('6', '6', row()),
        ImportKaynakSatiri('7', '7', {'ders': 'Yok'}),
      ]);
      expect(bad.kayitlar.every((r) => !r.aktarilabilir), isTrue);
    },
  );

  test('Ortak Excel export tekrar ortak okuyucu ile kayıpsız okunur', () async {
    await servis.kaydet(amac());
    final all = await servis.getir();
    final bytes = await BelgeDisariAktarService.excelOlustur(
      servis.importTanimi,
      servis.disariKayitlari(all),
    );
    final tables = OrtakImportService.tablolariOku(
      ImportDosya('havuz.xlsx', bytes),
    );
    final table = tables.first,
        header = tables.first.baslikBul(servis.importTanimi);
    expect(
      table.eslemeHatalari(
        servis.importTanimi,
        header,
        table.otomatikEsle(servis.importTanimi, header),
      ),
      isEmpty,
    );
    final rows = table.esle(
      header,
      table.otomatikEsle(servis.importTanimi, header),
    );
    expect(rows, hasLength(2));
    expect(rows.first.degerler['kisa'], all.single.kisalar.first.metin);
    expect(rows.first.degerler.keys, isNot(contains('ogrenci')));
    await expectLater(
      OrtakImportService.oku(ImportDosya('hatali.xlsx', bytes.sublist(0, 20))),
      throwsA(anything),
    );
  });

  test('Bireysel/kurumsal, değişen okul ve ders kapsamı korunur', () async {
    await servis.kaydet(amac());
    await db.update('DersProgrami', {'Aktif': 0}, where: 'DersId=1');
    await expectLater(servis.kaydet(amac(uzun: 'Yasak')), throwsStateError);
    SharedPreferences.setMockInitialValues({'calisma_modu': 'kurumsal'});
    await expectLater(servis.getir(), throwsStateError);
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
    await db.update('OkulProfil', {'OkulId': 'baska'});
    await expectLater(servis.getir(), throwsStateError);
    expect(await db.query('BepAmac'), hasLength(1));
  });

  test(
    'V36 yedek, geri yükleme, v34 uyumluluğu ve plan anlık kopyası',
    () async {
      await servis.kaydet(amac());
      final original = await db.query('BepPlanTaslak');
      final dir = await Directory.systemTemp.createTemp('bep_havuz_');
      addTearDown(() => dir.delete(recursive: true));
      final backup = BireyselBakimService(
        databaseGetir: () => LocalDatabase.instance.database,
        alanGetir: () async => dir,
        modGetir: () async => CalismaModu.bireyselOgretmen,
      );
      final saved = await backup.yedekle();
      expect(saved.sayilar['BepAmac'], 1);
      expect(saved.sayilar['BepKisaAmac'], 2);
      final a = (await servis.getir()).single;
      await servis.pasifeAl(a);
      await backup.geriYukle(await backup.incele(saved.dosya), onayMetni: 'GY');
      expect((await servis.getir()).single.aktif, isTrue);
      expect(await db.query('BepPlanTaslak'), original);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      final archive = ZipDecoder().decodeBytes(await saved.dosya.readAsBytes());
      final meta =
          jsonDecode(
                utf8.decode(
                  archive.findFile('yedek.json')!.content as List<int>,
                ),
              )
              as Map;
      meta['sema'] = 34;
      for (final t in ['BepOlusturulanPlan', 'BepKisaAmac', 'BepAmac']) {
        (meta['tablolar'] as Map).remove(t);
        (meta['kolonlar'] as Map).remove(t);
      }
      final data = utf8.encode(jsonEncode(meta));
      final legacy = await File('${dir.path}/v34.zip').writeAsBytes(
        ZipEncoder().encode(
          Archive()..addFile(ArchiveFile('yedek.json', data.length, data)),
        )!,
      );
      final before = await legacy.readAsBytes();
      await backup.geriYukle(await backup.incele(legacy), onayMetni: 'GY');
      expect(await servis.getir(), isEmpty);
      expect(await db.query('BepPlanTaslak'), original);
      expect(await legacy.readAsBytes(), before);
    },
  );

  test(
    'Gerçek v34 dosyası v36 açılışında planları ve geri dönüş yedeğini korur',
    () async {
      final original = await db.query('BepPlanTaslak');
      await db.execute('DROP TABLE BepOlusturulanPlan');
      await db.execute('DROP TABLE BepKisaAmac');
      await db.execute('DROP TABLE BepAmac');
      await db.execute('PRAGMA user_version=34');
      final dir = await Directory.systemTemp.createTemp('bep_v35_');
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
      expect(await db.query('BepPlanTaslak'), original);
      expect(await db.query('BepAmac'), isEmpty);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      final file = dir.listSync().whereType<File>().singleWhere(
        (f) => f.path.contains('v36-oncesi'),
      );
      final eski = WindowsMemoryDatabase(dosyaYolu: file.path);
      try {
        expect(await eski.getVersion(), 34);
        expect(await eski.query('BepPlanTaslak'), original);
        expect(
          (await eski.rawQuery('PRAGMA integrity_check')).single.values.single,
          'ok',
        );
      } finally {
        await eski.close();
      }
      await servis.kaydet(amac());
      await LocalDatabase.instance.close();
      db = await LocalDatabase.instance.database;
      expect((await servis.getir()).single.kisalar, hasLength(2));
    },
  );

  testWidgets('320 px büyük yazı, koyu tema, menü, form ve zorunlu alanlar', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(
            ctx,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: BepAmacHavuzuScreen(liste: liste),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.text('Amaç ekle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Havuza kaydet'));
    await t.pumpAndSettle();
    expect(
      find.text(
        'Ders, sınıf seviyesi ve her kısa amacın destek düzeyini seçin.',
      ),
      findsOneWidget,
    );
    expect(await servis.getir(), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Kaynak kazanımdan amaç ekleme ve eşleştirme menüsü çevrimdışı çalışır',
    (t) async {
      await t.pumpWidget(MaterialApp(home: BepAmacHavuzuScreen(liste: liste)));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('İşlemler'));
      await t.pumpAndSettle();
      await t.tap(find.text('Yıllık plan kazanımından ekle'));
      await t.pumpAndSettle();
      expect(find.text('Şiirin temasını belirler.'), findsOneWidget);
      expect(find.text('Yalnız konu başlığı'), findsNothing);
      await t.tap(find.text('Şiirin temasını belirler.'));
      await t.pumpAndSettle();
      expect(find.text('Havuza kaydet'), findsOneWidget);
      final uzun = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Uzun dönemli amaç',
      );
      final scrollable = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      await t.scrollUntilVisible(uzun, 250, scrollable: scrollable);
      await t.enterText(uzun, 'Şiiri yorumlar.');
      final kisa = find
          .byWidgetPredicate(
            (w) => w is TextField && w.decoration?.labelText == 'Kısa amaç',
          )
          .first;
      await t.scrollUntilVisible(kisa, 250, scrollable: scrollable);
      await t.enterText(kisa, 'Örnek şiirin temasını söyler.');
      await t.scrollUntilVisible(
        find.text('Destek düzeyi 1'),
        150,
        scrollable: scrollable,
      );
      final supportField = find
          .byType(DropdownButtonFormField<BepAmacDestek>)
          .first;
      await t.ensureVisible(supportField);
      await t.tap(supportField);
      await t.pumpAndSettle();
      await t.tap(find.text('Kısmi destekli').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Havuza kaydet'));
      await t.pumpAndSettle();
      final a = (await servis.getir()).single;
      expect(a.kaynakTuru, 'yillik');
      expect(a.onay, BepAmacOnay.oneri);
      expect(a.kisalar, hasLength(3));
      expect(a.kisalar.first.destek, BepAmacDestek.kismi);
      expect(find.text('Amaç ve Kazanım Havuzu'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip('İşlemler'));
      await t.pumpAndSettle();
      await t.tap(find.text('Kazanım eşleştir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Şiirin temasını belirler.'));
      await t.pumpAndSettle();
      await t.tap(find.text('Kısmi destekli'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Öğretmen onayı gereken öneri'),
        findsOneWidget,
      );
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
