import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:elpi_okul_yonetim/screens/mesajlasma_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/services/bireysel_odev_kontrol_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_liste_service.dart';
import 'package:elpi_okul_yonetim/services/bireysel_profil_service.dart';
import 'support/windows_memory_database.dart';
import 'package:elpi_okul_yonetim/screens/odev_tanim_screen.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late BireyselListeOturumu oturum;
  Future<void> ogrenciEkle(int id) async {
    await db.insert('Ogrenci', {
      'OgrenciId': id,
      'OkulNo': '${1000 + id}',
      'Ad': 'Örnek',
      'Soyad': 'Öğrenci $id',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('OgrenciSinifKayit', {
      'OgrenciId': id,
      'SinifSubeId': 1,
      'EgitimOgretimYili': '2026-2027',
      'OlusturmaTarihi': 'test',
    });
  }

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
      'DersAdi': 'Nesne Tabanlı Programlama ve Uygulamalar',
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
    await ogrenciEkle(3);
    oturum = await BireyselOdevKontrolService.hazirla();
  });
  tearDown(LocalDatabase.instance.close);

  final kaydet = find.byKey(const ValueKey('odev-kaydet'));
  final ogrenciler = find.byKey(const ValueKey('odev-ogrenci-secimi'));
  final ekler = find.byKey(const ValueKey('odev-aciklama-ve-dosya'));
  final ayarlar = find.byKey(const ValueKey('odev-diger-ayarlar'));
  final baslik = find.widgetWithText(TextFormField, 'Başlık *');
  Future<void> ac(
    WidgetTester t, {
    double width = 390,
    double height = 860,
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    t.view.physicalSize = Size(width, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: AnaSayfaTemasi.mavi.olustur(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: OdevTanimScreen(oturum: oturum),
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

  testWidgets(
    'zorunlu alanlar üstte; öğrenci seçimi açılıp kapanınca korunur',
    (t) async {
      await ac(t);
      expect(find.text('Ödev Bilgileri'), findsNothing);
      expect(find.text('2 / 2 seçili'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ogrenci-1')).hitTestable(),
        findsNothing,
      );
      expect(t.getBottomLeft(baslik).dy, lessThan(t.getTopLeft(ogrenciler).dy));
      expect(t.getTopLeft(ogrenciler).dy, lessThan(t.getTopLeft(ekler).dy));
      final konum = t.getCenter(kaydet);
      await tikla(t, find.text('Öğrenci listesi'));
      await tikla(t, find.byKey(const ValueKey('ogrenci-3')));
      await tikla(t, find.text('Öğrenci listesi'));
      expect(find.text('1 / 2 seçili'), findsOneWidget);
      await tikla(t, find.text('Öğrenci listesi'));
      expect(
        t
            .widget<CheckboxListTile>(find.byKey(const ValueKey('ogrenci-3')))
            .value,
        false,
      );
      expect(t.getCenter(kaydet), konum);
      await tikla(t, kaydet);
      final gorev = (await db.query('OdevTanim')).single;
      final id = gorev['OdevId'] as int;
      final secilenler = await BireyselOdevKontrolService.katilimcilar(
        oturum,
        id,
      );
      expect(secilenler.where((o) => o.aktif).map((o) => o.ogrenciId), [1]);
      expect(find.byType(MesajlasmaScreen), findsNothing);
    },
  );

  testWidgets('seçili öğrenci yokken yeni kayıt veya bildirim oluşmaz', (
    t,
  ) async {
    await ac(t);
    await tikla(t, find.text('Öğrenci listesi'));
    await tikla(t, find.text('Tümünü seç'));
    expect(find.text('0 / 2 seçili'), findsOneWidget);
    await tikla(t, kaydet);
    expect(
      find.text('Sınıf, ders ve en az bir öğrenci seçin.'),
      findsOneWidget,
    );
    expect(await db.query('OdevTanim'), isEmpty);
    expect(find.byType(MesajlasmaScreen), findsNothing);
  });

  testWidgets(
    'sınıf değişimi ders ve öğrenci seçimini mevcut kapsama yeniler',
    (t) async {
      await ac(t);
      await tikla(t, find.byKey(const ValueKey('sinif-1')));
      await tikla(t, find.text('9-D').last);
      expect(find.text('1 / 1 seçili'), findsOneWidget);
      await tikla(t, find.text('Öğrenci listesi'));
      expect(find.byKey(const ValueKey('ogrenci-1')), findsNothing);
      expect(find.byKey(const ValueKey('ogrenci-2')), findsOneWidget);
      await tikla(t, kaydet);
      expect((await db.query('OdevTanim')).single['SinifSubeId'], 2);
    },
  );

  testWidgets('ek, açıklama ve dönem bölümler kapanınca kaybolmaz', (t) async {
    FilePicker.platform = _OdevEkSecici();
    await ac(t);
    expect(find.text('Dosya Seç').hitTestable(), findsNothing);
    expect(find.text('Dönem').hitTestable(), findsNothing);
    await tikla(t, find.text('Açıklama ve dosya'));
    final aciklama = find.widgetWithText(TextFormField, 'Açıklama');
    await t.ensureVisible(aciklama);
    await t.pumpAndSettle();
    await t.enterText(aciklama, 'Kurgusal ödev açıklaması');
    t.testTextInput.hide();
    await tikla(t, find.text('Dosya Seç'));
    await tikla(t, find.text('Açıklama ve dosya'));
    expect(find.text('ornek.txt'), findsOneWidget);
    await tikla(t, find.text('Diğer ayarlar'));
    await tikla(t, find.byKey(const ValueKey('odev-donem')));
    await tikla(t, find.text('2. dönem').last);
    await tikla(t, find.text('Diğer ayarlar'));
    expect(ayarlar, findsOneWidget);
    await tikla(t, kaydet);
    final gorev = (await db.query('OdevTanim')).single;
    expect(gorev['Aciklama'], 'Kurgusal ödev açıklaması');
    expect(gorev['Donem'], 2);
    final ek = (await db.query('OdevEk')).single;
    expect(ek['DosyaAdi'], 'ornek.txt');
    expect(ek['Veri'], orderedEquals([79, 75]));
  });

  testWidgets(
    'bildirim açılırsa yalnız seçili öğrenci ortak onay akışına taşınır',
    (t) async {
      await ac(t);
      await tikla(t, find.text('Öğrenci listesi'));
      await tikla(t, find.byKey(const ValueKey('ogrenci-3')));
      await tikla(t, find.text('Öğrenci listesi'));
      expect(
        t.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        false,
      );
      await tikla(t, find.text('Öğrencilere Bildir'));
      await tikla(t, kaydet);
      final ekran = t.widget<MesajlasmaScreen>(find.byType(MesajlasmaScreen));
      expect(ekran.kaynakModul, 'OdevBildirim');
      expect(ekran.baslangicOgrenciIdleri, {1});
      expect(ekran.izinliOgrenciIdleri, {1});
      expect(ekran.gonderimOnizlemesiniAc, false);
    },
  );

  testWidgets('320 px koyu tema, büyük yazı ve klavyede form kullanılabilir', (
    t,
  ) async {
    for (final id in List.generate(20, (i) => i + 4)) {
      await ogrenciEkle(id);
    }
    await ac(
      t,
      width: 320,
      height: 650,
      scale: 1.6,
      brightness: Brightness.dark,
    );
    await t.ensureVisible(baslik);
    await t.enterText(baslik, '');
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(kaydet, findsNothing);
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    t.testTextInput.hide();
    await t.pumpAndSettle();
    await tikla(t, find.text('Öğrenci listesi'));
    await t.ensureVisible(find.byKey(const ValueKey('ogrenci-23')));
    await t.pumpAndSettle();
    expect(kaydet.hitTestable(), findsOneWidget);
    await tikla(t, kaydet);
    expect(find.text('Başlık girin.').hitTestable(), findsOneWidget);
    expect(await db.query('OdevTanim'), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('teslim tarihi seçilebilir ve kaldırılabilir', (t) async {
    await ac(t, width: 800);
    await tikla(t, find.text('Teslim tarihi'));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tikla(t, find.text('Seç'));
    expect(find.byTooltip('Teslim tarihini kaldır'), findsOneWidget);
    await tikla(t, find.byTooltip('Teslim tarihini kaldır'));
    expect(find.text('İsteğe bağlı'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

class _OdevEkSecici extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(withData, true);
    return FilePickerResult([
      PlatformFile(
        name: 'ornek.txt',
        size: 2,
        bytes: Uint8List.fromList([79, 75]),
      ),
    ]);
  }
}
