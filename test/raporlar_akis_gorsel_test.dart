import 'dart:io';
import 'dart:ui' as ui;

import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/screens/rapor_olustur_screen.dart';
import 'package:elpi_okul_yonetim/widgets/ana_sayfa_gorunumu.dart';
import 'package:elpi_okul_yonetim/widgets/modul_ust_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
// Platform baskı ve paylaşım çağrıları test dışında tetiklenmez.
// ignore: implementation_imports
import 'package:printing/src/interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'support/windows_memory_database.dart';

const _goruntu = bool.fromEnvironment('RAPORLAR_GORSEL');
const _once = bool.fromEnvironment('RAPORLAR_ONCESI');
const _yil = '2026/2027';

class _Png extends PdfRaster {
  _Png(int w, int h, this.bayt) : super(w, h, Uint8List(0));
  final Uint8List bayt;
  @override
  Future<Uint8List> toPng() async => bayt;
}

class _Yazici extends PrintingPlatform {
  Uint8List? paylasilan, basilan;
  PdfPageFormat? kagit;

  @override
  Future<PrintingInfo> info() async =>
      const PrintingInfo(canPrint: true, canShare: true, canRaster: _goruntu);

  @override
  Stream<PdfRaster> raster(
    Uint8List document,
    List<int>? pages,
    double dpi,
  ) async* {
    if (!_goruntu) return;
    // Yalnız görsel kanıtta test PDF'sini yerel Poppler ile resme çevir.
    final alan = Directory.systemTemp.createTempSync('rapor-test-');
    try {
      final pdf = File('${alan.path}/girdi.pdf')..writeAsBytesSync(document);
      final cikti = '${alan.path}/sayfa';
      final r = Process.runSync('pdftoppm', [
        '-png',
        '-singlefile',
        '-f',
        '1',
        '-scale-to',
        '870',
        pdf.path,
        cikti,
      ]);
      if (r.exitCode != 0) throw StateError(r.stderr.toString());
      final bytes = File('$cikti.png').readAsBytesSync();
      final data = ByteData.sublistView(bytes);
      yield _Png(data.getUint32(16), data.getUint32(20), bytes);
    } finally {
      alan.deleteSync(recursive: true);
    }
  }

  @override
  Future<bool> sharePdf(
    Uint8List bytes,
    String filename,
    Rect bounds,
    String? subject,
    String? body,
    List<String>? emails,
  ) async {
    expect(filename, 'sinif_listesi.pdf');
    paylasilan = bytes;
    return true;
  }

  @override
  Future<bool> layoutPdf(
    Printer? printer,
    LayoutCallback onLayout,
    String name,
    PdfPageFormat format,
    bool dynamicLayout,
    bool usePrinterSettings,
    OutputType outputType,
    bool forceCustomPrintPaper,
  ) async {
    expect(name, 'sinif_listesi.pdf');
    kagit = format;
    basilan = await onLayout(format);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late PrintingPlatform oncekiYazici;
  late _Yazici yazici;

  setUpAll(() async {
    for (final ad in ['NotoSans', 'Roboto', 'Ahem']) {
      await (FontLoader(ad)
            ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf')))
          .load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  setUp(() async {
    oncekiYazici = PrintingPlatform.instance;
    yazici = _Yazici();
    PrintingPlatform.instance = yazici;
    ModulUstBarBaglantisi.aktif = ModulUstBarBaglantisi(
      sahip: Object(),
      ayarlar: () async {},
      profil: () async {},
      bildirimler: () async {},
    );
    SharedPreferences.setMockInitialValues({'calisma_modu': 'bireysel'});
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
    await db.insert('Ders', {
      'DersAdi': 'Örnek Ders',
      'OlusturmaTarihi': 'test',
    });
    await db.insert('DersSaati', {'SiraNo': 1});
    for (final (id, kod) in [(1, '9/C'), (2, '10/B')]) {
      await db.insert('SinifSube', {
        'SinifSubeId': id,
        'SinifKodu': kod,
        'SinifSeviyesi': id + 8,
        'EgitimOgretimYili': _yil,
        'OlusturmaTarihi': 'test',
      });
      await db.insert('DersProgrami', {
        'SinifSubeId': id,
        'DersId': 1,
        'DersSaatiId': 1,
        'Gun': id == 1 ? 'Pazartesi' : 'Salı',
        'OgretmenProfilId': 1,
        'EgitimOgretimYili': _yil,
        'OlusturmaTarihi': 'test',
      });
    }
    for (final (id, no, ad, sinif) in [
      (1, '102', 'Ada', 1),
      (2, '107', 'Deniz', 1),
      (3, '114', 'Ece', 1),
      (4, '120', 'Emre', 1),
      (5, '127', 'Seda', 1),
      (6, '201', 'Bora', 2),
    ]) {
      await db.insert('Ogrenci', {
        'OgrenciId': id,
        'OkulNo': no,
        'Ad': ad,
        'Soyad': 'Örnek',
        'OlusturmaTarihi': 'test',
      });
      await db.insert('OgrenciSinifKayit', {
        'OgrenciId': id,
        'SinifSubeId': sinif,
        'EgitimOgretimYili': _yil,
        'OlusturmaTarihi': 'test',
      });
    }
  });

  tearDown(() async {
    await LocalDatabase.instance.close();
    ModulUstBarBaglantisi.aktif = null;
    PrintingPlatform.instance = oncekiYazici;
  });

  Future<void> ac(
    WidgetTester t, {
    double w = 320,
    double y = 760,
    double scale = 1,
    bool koyu = false,
    GlobalKey? key,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(w, y);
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
                    builder: (_) => const RaporOlusturScreen(),
                  ),
                ),
                child: const Text('Raporları aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Raporları aç'));
    await t.pumpAndSettle();
  }

  Finder sinif() =>
      find.byWidgetPredicate((w) => w is DropdownButtonFormField<int>);
  Future<void> sinifSec(WidgetTester t, String kod) async {
    await t.tap(sinif());
    await t.pumpAndSettle();
    await t.tap(find.text(kod).hitTestable().last);
    await t.pumpAndSettle();
  }

  Future<void> sekme(WidgetTester t, String ad) async {
    await t.tap(find.widgetWithText(ChoiceChip, ad));
    await t.pumpAndSettle();
  }

  Future<void> resim(WidgetTester t, GlobalKey key, String ad) async {
    if (!_goruntu) return;
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final img = await b.toImage();
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      final f = File('build/raporlar-gorunum/$ad.png');
      await f.parent.create(recursive: true);
      await f.writeAsBytes(bytes!.buffer.asUint8List());
      img.dispose();
    });
  }

  Future<void> pdfBekle(WidgetTester t) async {
    await t.runAsync(() async {
      for (var i = 0; i < 16; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 55));
        await t.pump(const Duration(milliseconds: 90));
      }
    });
  }

  if (_once) {
    testWidgets('önceki liste ve tasarım, 320 px', (t) async {
      final key = GlobalKey();
      await ac(t, key: key);
      await sinifSec(t, '9/C');
      await resim(t, key, 'once-liste');
      await sekme(t, 'Tasarım');
      await resim(t, key, 'once-tasarim');
      await sekme(t, 'Yazdır');
      await pdfBekle(t);
      await resim(t, key, 'once-yazdir');
    });
    return;
  }

  for (final (w, scale, koyu) in [
    (320.0, 1.0, false),
    (320.0, 1.6, true),
    (360.0, 1.6, false),
    (390.0, 1.0, true),
    (420.0, 1.6, true),
    (960.0, 1.0, false),
  ]) {
    testWidgets('$w / $scale: sınıf, sekmeler, sabit eylemler', (t) async {
      final key = GlobalKey();
      await ac(t, w: w, scale: scale, koyu: koyu, key: key);
      await sinifSec(t, '9/C');
      expect(find.text('5 öğrenci'), findsOneWidget);
      expect(find.text('Bora Örnek'), findsNothing);
      final giris = find.text('Liste Tasarla / Yazdır');
      expect(giris.hitTestable(), findsOneWidget);
      expect(t.getTopLeft(giris).dy, greaterThan(600));
      if (w == 320 && !koyu) await resim(t, key, 'sonra-liste');
      await t.tap(giris);
      await t.pumpAndSettle();
      expect(find.text('9/C').hitTestable(), findsOneWidget);
      expect(find.text('Şablonu Kaydet').hitTestable(), findsOneWidget);
      expect(find.text('Ön İzle / Yazdır').hitTestable(), findsOneWidget);
      expect(find.text('Başlıklar').hitTestable(), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Okul adı'), findsNothing);
      if (w == 320 && !koyu) await resim(t, key, 'sonra-tasarim');
      await t.tap(find.text('Başlıklar').hitTestable());
      await t.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Okul adı'), findsOneWidget);
      expect(find.text('Ön İzle / Yazdır').hitTestable(), findsOneWidget);
      await sekme(t, 'Liste');
      expect(find.text('5 öğrenci'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'kapsam açıkça seçilir ve paylaş/yazdır ön izlemeyle aynı PDF’yi kullanır',
    (t) async {
      final key = GlobalKey();
      await ac(t, key: key);
      await sekme(t, 'Yazdır');
      final paylas = find.widgetWithText(OutlinedButton, 'Paylaş');
      final yazdir = find.widgetWithText(FilledButton, 'Yazdır');
      expect(t.widget<OutlinedButton>(paylas).onPressed, isNull);
      expect(t.widget<FilledButton>(yazdir).onPressed, isNull);
      expect(
        find.text('Önizlemek için rapor kapsamını seçin.'),
        findsOneWidget,
      );
      final arama = find.byType(TextField);
      await t.enterText(arama, 'Bora');
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await t.tap(
          find.widgetWithText(ChoiceChip, 'Arama sonucu (1)').hitTestable(),
        );
        await t.pump();
      });
      await pdfBekle(t);
      expect(find.text('1 öğrenci · Önizleme ve PDF'), findsOneWidget);
      final preview = t.widget<PdfPreview>(find.byType(PdfPreview));
      final bytes = await preview.build(preview.initialPageFormat!);
      expect(bytes.take(4), [37, 80, 68, 70]);
      await t.tap(paylas);
      await t.pumpAndSettle();
      expect(yazici.paylasilan, orderedEquals(bytes));
      await t.tap(yazdir);
      await t.pumpAndSettle();
      expect(yazici.basilan, orderedEquals(bytes));
      expect(yazici.kagit, preview.initialPageFormat);
      await t.enterText(arama, '');
      await t.pumpAndSettle();
      expect(find.byType(PdfPreview), findsNothing);
      expect(t.widget<FilledButton>(yazdir).onPressed, isNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('dar koyu Yazdır görünümü ve klavye', (t) async {
    final key = GlobalKey();
    await ac(t, scale: 1.6, koyu: true, key: key);
    await sinifSec(t, '9/C');
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(ChoiceChip, 'Yazdır'));
      await t.pump();
    });
    await pdfBekle(t);
    expect(find.text('5 öğrenci · Önizleme ve PDF'), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Yazdır').hitTestable(),
      findsOneWidget,
    );
    await resim(t, key, 'sonra-yazdir-koyu');
    t.view.physicalSize = const Size(320, 568);
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Yazdır'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('fotoğraflı şablonda fotoğraf ekleme açık tercihtir', (t) async {
    await ac(t, w: 420);
    await sekme(t, 'Yazdır');
    final foto = find.widgetWithText(
      CheckboxListTile,
      'PDF’ye öğrenci fotoğraflarını ekle',
    );
    expect(foto, findsNothing);
    await sekme(t, 'Tasarım');
    final sablonlar = find.byType(DropdownButtonFormField<String>);
    await t.tap(sablonlar);
    await t.pumpAndSettle();
    await t.tap(find.text('Fotoğraflı Liste').hitTestable());
    await t.pumpAndSettle();
    await sekme(t, 'Yazdır');
    if (foto.hitTestable().evaluate().isEmpty) await t.ensureVisible(foto);
    expect(t.widget<CheckboxListTile>(foto).value, isFalse);
    await t.tap(foto);
    await t.pumpAndSettle();
    expect(t.widget<CheckboxListTile>(foto).value, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('açık Yazdır görseli', (t) async {
    final key = GlobalKey();
    await ac(t, key: key);
    await sinifSec(t, '9/C');
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(ChoiceChip, 'Yazdır'));
      await t.pump();
    });
    await pdfBekle(t);
    expect(find.text('5 öğrenci · Önizleme ve PDF'), findsOneWidget);
    await resim(t, key, 'sonra-yazdir');
    expect(t.takeException(), isNull);
  });
}
