import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:elpi_okul_yonetim/screens/ogretmen_gorus_rapor_screen.dart';
import 'package:elpi_okul_yonetim/services/dbf_pdf_okuyucu.dart';
import 'package:elpi_okul_yonetim/services/ogretmen_gorus_rapor_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
// Eklentinin dosya sistemi testte kullanıcı belgelerinden ayrılır.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Yollar extends PathProviderPlatform {
  _Yollar(this.yol);
  final String yol;
  @override
  Future<String?> getApplicationDocumentsPath() async => yol;
}

class _Kaydet extends FilePicker {
  _Kaydet(this.yol);
  final String yol;
  String? ad;
  List<String>? uzantilar;
  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    ad = fileName;
    uzantilar = allowedExtensions;
    return yol;
  }
}

XmlDocument belge(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  expect(zip.findFile('[Content_Types].xml'), isNotNull);
  expect(zip.findFile('_rels/.rels'), isNotNull);
  for (final f in zip.files) {
    XmlDocument.parse(utf8.decode(f.content as List<int>));
  }
  final doc = XmlDocument.parse(
    utf8.decode(zip.findFile('word/document.xml')!.content as List<int>),
  );
  for (final table in doc.findAllElements('w:tbl')) {
    expect(
      table.findElements('w:tblGrid').single.findElements('w:gridCol').length,
      table.findElements('w:tr').first.findElements('w:tc').length,
    );
  }
  return doc;
}

String metin(Uint8List bytes) =>
    belge(bytes).findAllElements('w:t').map((e) => e.innerText).join('\n');

OgretmenGorusRaporu rapor({
  ({String rehber, String mudur})? kurumImzalari,
}) => OgretmenGorusRaporu(
  kurumImzalari: kurumImzalari,
  okul: 'Örnek Okul',
  sinif: '9-C',
  yil: '2026-2027',
  toplanti: 'Dönem Raporu',
  ogrenciler: [
    {'id': 1, 'no': '101', 'ad': 'Deniz'},
    {'id': 2, 'no': '102', 'ad': 'Ece'},
  ],
  yanitlar: [
    {
      'ogretmen': 'Ali',
      'ders': 'Matematik',
      'toplanti': 'TOPLANTI_BIR',
      'sinifGorusu': 'Sınıf iyi <gelişim> & katılım\nİkinci satır',
      'ogrenciler': {'1': 'Deniz bir'},
    },
    {
      'ogretmen': 'Zeynep',
      'ders': 'Tarih',
      'toplanti': 'TOPLANTI_BIR',
      'sinifGorusu': 'Zeynep sınıf görüşü',
      'ogrenciler': {'2': 'Ece görüşü'},
    },
    {
      'ogretmen': 'Ali',
      'ders': 'Matematik',
      'toplanti': 'TOPLANTI_IKI',
      'sinifGorusu': 'İkinci toplantı görüşü',
      'ogrenciler': {'1': 'Deniz iki'},
    },
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FilePicker.platform = _Kaydet('');

  test('Word ve PDF kurum imzalarını birlikte ve doğru sırada gösterir', () async {
    final r = rapor(kurumImzalari: (rehber: 'Örnek Rehber', mudur: 'Örnek Müdür'));
    final doc = belge(r.word(
      secilenler: {0, 1}, sinifGorusleri: true, ogrenciGorusleri: true,
      imzaYeri: GorusImzaYeri.sonSayfa,
    ));
    final tablolar = doc.findAllElements('w:tbl').toList();
    expect(tablolar[tablolar.length - 2].innerText, contains('Öğretmen adı soyadı'));
    final hucreler = tablolar.last.findAllElements('w:tc').toList();
    expect(hucreler.first.innerText, contains('Örnek RehberSınıf Rehber Öğretmeni'));
    expect(hucreler.last.innerText, contains('Örnek MüdürOkul Müdürü'));
    expect(hucreler.first.findAllElements('w:jc').first.getAttribute('w:val'), 'left');
    expect(hucreler.last.findAllElements('w:jc').first.getAttribute('w:val'), 'right');
    final pdf = DbfPdfOkuyucu.oku(await r.pdf(
      secilenler: {0, 1}, sinifGorusleri: true, ogrenciGorusleri: true,
      imzaYeri: GorusImzaYeri.sonSayfa,
    )).join(' ');
    for (final ifade in ['Örnek Rehber', 'Sınıf Rehber Öğretmeni', 'Örnek Müdür', 'Okul Müdürü']) {
      expect(pdf, contains(ifade));
    }
  });

  test('Eksik müdür adı yerine kayıt eksikliği gösterilir', () {
    final r = rapor(kurumImzalari: (rehber: 'Örnek Rehber', mudur: ' '));
    final word = metin(r.word(
      secilenler: {0}, sinifGorusleri: true, ogrenciGorusleri: false,
    ));
    expect(word, contains('Örnek Rehber'));
    expect(word, contains('Ad bilgisi kayıtlı değil'));
    expect(word, contains('Okul Müdürü'));
    expect(word, isNot(contains('Öğretmen İmza Listesi')));
  });

  test(
    'PDF ve Word tek toplantı başlığını öğretmen altında tekrarlamaz',
    () async {
      final r = rapor();
      final word = metin(
        r.word(
          secilenler: {0, 1},
          sinifGorusleri: true,
          ogrenciGorusleri: true,
        ),
      );
      final pdf = DbfPdfOkuyucu.oku(
        await r.pdf(
          secilenler: {0, 1},
          sinifGorusleri: true,
          ogrenciGorusleri: true,
        ),
      ).join('\n');
      for (final text in [word, pdf]) {
        expect(text, isNot(contains('TOPLANTI_BIR')));
        expect(text, contains('Ali'));
        expect(text, contains('Zeynep'));
        expect(text, contains('Deniz bir'));
        expect(text, isNot(contains('Deniz iki')));
      }
      expect(word, contains('Sınıf iyi <gelişim> & katılım\nİkinci satır'));
    },
  );

  test('çoklu toplantı başlıkları öğretmenlerden önce bir kez gelir', () async {
    final r = rapor();
    final word = metin(
      r.word(
        secilenler: {0, 1, 2},
        sinifGorusleri: true,
        ogrenciGorusleri: false,
      ),
    );
    final pdf = DbfPdfOkuyucu.oku(
      await r.pdf(
        secilenler: {0, 1, 2},
        sinifGorusleri: true,
        ogrenciGorusleri: false,
      ),
    ).join('\n');
    for (final text in [word, pdf]) {
      for (final caption in ['TOPLANTI_BIR', 'TOPLANTI_IKI']) {
        expect(caption.allMatches(text), hasLength(1));
      }
      expect(text.indexOf('TOPLANTI_BIR'), lessThan(text.indexOf('Ali')));
      expect(text, isNot(contains('Deniz bir')));
    }
  });

  test(
    'Word öğrenci ve imza seçimini korur, yanlış ve boş kapsamı reddeder',
    () {
      final r = rapor();
      final once = jsonEncode(r.yanitlar);
      final bytes = r.word(
        secilenler: {0, 1, 2},
        sinifGorusleri: false,
        ogrenciGorusleri: true,
        ogrenciId: '1',
        imzaYeri: GorusImzaYeri.sonSayfa,
      );
      final text = metin(bytes);
      expect(text, contains('Deniz bir'));
      expect(text, contains('Deniz iki'));
      expect(text, contains('Öğretmen İmza Listesi'));
      expect(text, isNot(contains('Zeynep')));
      expect(text, isNot(contains('Ece')));
      expect(text, isNot(contains('Sınıf iyi')));
      expect(
        belge(bytes)
            .findAllElements('w:br')
            .where((e) => e.getAttribute('w:type') == 'page'),
        isNotEmpty,
      );
      expect(jsonEncode(r.yanitlar), once);
      expect(
        () => r.word(
          secilenler: {},
          sinifGorusleri: true,
          ogrenciGorusleri: true,
        ),
        throwsStateError,
      );
      expect(
        () => r.word(
          secilenler: {0},
          sinifGorusleri: false,
          ogrenciGorusleri: false,
        ),
        throwsStateError,
      );
      expect(
        () => r.word(
          secilenler: {0},
          sinifGorusleri: true,
          ogrenciGorusleri: true,
          ogrenciId: '999',
        ),
        throwsStateError,
      );
    },
  );

  late Directory alan;
  late PathProviderPlatform eskiYollar;
  late FilePicker eskiSecici;
  late _Kaydet secici;
  late List<String> acilanlar;
  var openResult = 0;
  const kanal = MethodChannel('open_file');
  const printing = MethodChannel('net.nfet.printing');
  setUp(() {
    alan = Directory.systemTemp.createTempSync('gorus-word-test-');
    eskiYollar = PathProviderPlatform.instance;
    eskiSecici = FilePicker.platform;
    PathProviderPlatform.instance = _Yollar(alan.path);
    secici = _Kaydet('${alan.path}/kayit.docx');
    FilePicker.platform = secici;
    acilanlar = [];
    openResult = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      printing,
      (c) async => c.method == 'printingInfo'
          ? {'canRaster': false, 'canPrint': false}
          : null,
    );
    messenger.setMockMethodCallHandler(kanal, (c) async {
      expect(c.method, 'open_file');
      expect(
        c.arguments['type'],
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
      final path = c.arguments['file_path'] as String;
      expect(path, endsWith('.docx'));
      expect(metin(File(path).readAsBytesSync()), contains('Deniz bir'));
      acilanlar.add(path);
      return jsonEncode({'type': openResult, 'message': 'test'});
    });
  });
  tearDown(() {
    PathProviderPlatform.instance = eskiYollar;
    FilePicker.platform = eskiSecici;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(kanal, null);
    messenger.setMockMethodCallHandler(printing, null);
    alan.deleteSync(recursive: true);
  });
  Future<void> bekle(WidgetTester t) async {
    for (var i = 0; i < 100; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
      if (t
              .widget<FilledButton>(
                find.byKey(const ValueKey('gorus-word-duzenle')),
              )
              .onPressed !=
          null) {
        return;
      }
    }
    fail('Word işlemi bitmedi.');
  }

  Future<void> ekran(WidgetTester t, {Future<void> Function()? kontrol}) async {
    await t.pumpWidget(
      MaterialApp(
        home: OgretmenGorusRaporScreen(
          rapor: rapor(),
          yetkiKontrol: kontrol ?? () async {},
        ),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pump();
  }

  testWidgets('Düzenle DOCX açar; önceki düzenleme yeni çağrıda ezilmez', (
    t,
  ) async {
    await ekran(t);
    await t.tap(find.byKey(const ValueKey('gorus-word-duzenle')));
    await bekle(t);
    expect(acilanlar, hasLength(1));
    File(acilanlar.first).writeAsStringSync('KULLANICI_DUZENLEMESI');
    await t.tap(find.byKey(const ValueKey('gorus-word-duzenle')));
    await bekle(t);
    expect(acilanlar.toSet(), hasLength(2));
    expect(File(acilanlar.first).readAsStringSync(), 'KULLANICI_DUZENLEMESI');
    expect(t.takeException(), isNull);
  });
  for (final width in [320.0, 420.0]) {
    testWidgets('Word Kaydet gerçek DOCX kaydeder ve dar alana sığar $width', (
      t,
    ) async {
      await t.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: w!,
          ),
          home: OgretmenGorusRaporScreen(
            rapor: rapor(),
            yetkiKontrol: () async {},
          ),
        ),
      );
      await t.tap(find.byKey(const ValueKey('gorus-word-kaydet')));
      await bekle(t);
      expect(secici.ad, 'Ogretmen_Gorusleri.docx');
      expect(secici.uzantilar, ['docx']);
      expect(metin(File(secici.yol).readAsBytesSync()), contains('Deniz iki'));
      expect(acilanlar, isEmpty);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Word uygulaması yoksa açıklanır; yetki kaybında açılmaz', (
    t,
  ) async {
    var yetki = true;
    await ekran(
      t,
      kontrol: () async {
        if (!yetki) throw StateError('Kapsam değişti');
      },
    );
    openResult = -1;
    await t.tap(find.byKey(const ValueKey('gorus-word-duzenle')));
    await bekle(t);
    expect(
      find.textContaining('Word belgesini açacak uygulama bulunamadı'),
      findsOneWidget,
    );
    expect(acilanlar, hasLength(1));
    yetki = false;
    await t.tap(find.byKey(const ValueKey('gorus-word-duzenle')));
    await bekle(t);
    expect(acilanlar, hasLength(1));
    expect(t.takeException(), isNull);
  });
}
