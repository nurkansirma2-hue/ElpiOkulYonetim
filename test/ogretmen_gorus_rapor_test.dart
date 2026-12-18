import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:elpi_okul_yonetim/screens/ogretmen_gorus_rapor_screen.dart';
import 'package:elpi_okul_yonetim/services/ogretmen_gorus_rapor_service.dart';

class _KaydetSecici extends FilePicker {
  _KaydetSecici(this.path);
  final String path;
  String? kayitAdi;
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
    kayitAdi = fileName;
    return path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FilePicker.platform = _KaydetSecici(''));
  test('sınıf geçmişi PDF öğrenci listesine ihtiyaç duymaz', () async {
    final rapor = OgretmenGorusRaporu(
      okul: 'Okul',
      sinif: '9-A',
      yil: '2026-2027',
      toplanti: 'Sınıf görüş geçmişi',
      ogrenciler: [],
      yanitlar: [
        for (final i in [2, 1])
          {
            'toplanti': 'Kurul $i',
            'ogretmen': 'Ali',
            'ders': 'Matematik',
            'sinifGorusu': 'Genel $i',
          },
      ],
    );
    final bytes = await rapor.pdf(
      secilenler: {0, 1},
      sinifGorusleri: true,
      ogrenciGorusleri: false,
      gecmis: true,
    );
    expect(ascii.decode(bytes.take(4).toList()), '%PDF');
  });
  test('geçmiş PDF yalnız seçilen öğrenci ve toplantılarla üretilir', () async {
    final r = OgretmenGorusRaporu(
      okul: 'Okul',
      sinif: '9-A',
      yil: '2026-2027',
      toplanti: 'Öğrenci görüş geçmişi',
      ogrenciler: [
        {'id': 1, 'no': 1, 'ad': 'Deniz'},
        {'id': 2, 'no': 2, 'ad': 'Deniz'},
      ],
      yanitlar: [
        for (var i = 0; i < 3; i++)
          {
            'toplanti': 'Kurul $i',
            'ogretmen': 'Ad',
            'ders': 'Matematik',
            'ogrenciler': {if (i != 1) '1': 'Öğrenci $i', '2': 'Diğer'},
          },
      ],
    );
    Future<Uint8List> pdf(Set<int> secim) => r.pdf(
      secilenler: secim,
      sinifGorusleri: false,
      ogrenciGorusleri: true,
      ogrenciId: '1',
      gecmis: true,
    );
    expect(ascii.decode((await pdf({0, 2})).take(4).toList()), '%PDF');
    await expectLater(pdf({1}), throwsStateError);
  });
  test(
    'rapor anlık görüntüsü özgün yanıtı korur, öğrenci fotoğrafını taşımaz',
    () {
      final kaynak = <String, dynamic>{
        'responseId': 'r1',
        'ogretmen': 'Ayşe',
        'ders': 'Matematik',
        'ogrenciler': <String, dynamic>{'1': 'Görüş'},
      };
      final r = OgretmenGorusRaporu(
        okul: 'Okul',
        sinif: '9-C',
        yil: '2026–2027',
        toplanti: '1. dönem 1. toplantı',
        yanitlar: [kaynak],
        ogrenciler: [
          {'id': 1, 'no': '101', 'ad': 'Deniz', 'foto': 'özel fotoğraf'},
        ],
      );
      (kaynak['ogrenciler'] as Map)['1'] = 'Sonraki değişiklik';
      expect((r.yanitlar.single['ogrenciler'] as Map)['1'], 'Görüş');
      expect(r.ogrenciler.single.containsKey('foto'), isFalse);
      expect(
        () => r.yanitlar.single['ogretmen'] = 'Değişiklik',
        throwsUnsupportedError,
      );
    },
  );
  test(
    'uzun Türkçe görüş çok sayfalı A4 rapora dönüşür; seçim kaynağı değiştirmez',
    () async {
      final kaynak = <Map<String, dynamic>>[
        {
          'responseId': 'r1',
          'ogretmen': 'Ayşe Yılmaz',
          'ders': 'Matematik',
          'sinifGorusu': 'Sınıfın katılımı iyi.',
          'ogrenciler': {
            '1': List.filled(
              400,
              'Öğrencinin gelişimi düzenli olarak izlenmelidir. ',
            ).join(),
          },
        },
        {
          'responseId': 'r2',
          'ogretmen': 'Elif',
          'ders': 'Tarih',
          'sinifGorusu': 'Diğer yanıt',
        },
      ];
      final once = jsonEncode(kaynak);
      final r = OgretmenGorusRaporu(
        okul: 'Örnek Okul',
        sinif: '9-C',
        yil: '2026–2027',
        toplanti: '1. dönem 1. toplantı',
        yanitlar: kaynak,
        ogrenciler: [
          {'id': 1, 'no': '101', 'ad': 'Deniz Aydın'},
        ],
      );
      final bytes = await r.pdf(
        secilenler: {0},
        sinifGorusleri: true,
        ogrenciGorusleri: true,
      );
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(bytes)).length,
        greaterThan(1),
      );
      expect(jsonEncode(kaynak), once);
      if (const bool.fromEnvironment('GORUS_GORSEL')) {
        await Directory('build/gorus-tasarim').create(recursive: true);
        await File('build/gorus-tasarim/uzun-rapor.pdf').writeAsBytes(bytes);
      }
      await expectLater(
        r.pdf(secilenler: {}, sinifGorusleri: true, ogrenciGorusleri: true),
        throwsStateError,
      );
      await expectLater(
        r.pdf(secilenler: {0}, sinifGorusleri: false, ogrenciGorusleri: false),
        throwsStateError,
      );
    },
  );
  for (final width in [320.0, 390.0]) {
    testWidgets('rapor kapsamı ve boş seçim kontrolü $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      const channel = MethodChannel('net.nfet.printing');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (c) async => c.method == 'printingInfo'
            ? {'canRaster': false, 'canPrint': false}
            : null,
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      var checks = 0;
      final r = OgretmenGorusRaporu(
        okul: 'Okul',
        sinif: '9-C',
        yil: '2026–2027',
        toplanti: '1. dönem 1. toplantı',
        yanitlar: [
          {
            'responseId': 'r1',
            'ogretmen': 'Ayşe',
            'ders': 'Matematik',
            'sinifGorusu': 'Görüş',
          },
        ],
        ogrenciler: [],
      );
      await t.pumpWidget(
        MaterialApp(
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.8 : 1)),
            child: w!,
          ),
          home: OgretmenGorusRaporScreen(
            rapor: r,
            yetkiKontrol: () async {
              checks++;
            },
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await t.pump(const Duration(milliseconds: 150));
      }
      expect(checks, greaterThan(0));
      if (width == 390) {
        final eskiSecici = FilePicker.platform;
        final temp = Directory.systemTemp.createTempSync('gorus-pdf-');
        final dosya = File('${temp.path}/rapor.pdf');
        FilePicker.platform = _KaydetSecici(dosya.path);
        addTearDown(() => FilePicker.platform = eskiSecici);
        await t.runAsync(() => t.tap(find.text('PDF Kaydet')));
        for (var i = 0; i < 4; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(dosya.existsSync(), isTrue);
        expect(ascii.decode(dosya.readAsBytesSync().take(5).toList()), '%PDF-');
      }
      await t.tap(find.byType(DropdownButtonFormField<bool>));
      await t.pumpAndSettle();
      await t.tap(find.text('Rapora yanıt seç').last);
      await t.pumpAndSettle();
      expect(find.text('Ayşe • Matematik'), findsOneWidget);
      expect(find.textContaining('en az bir yanıt'), findsWidgets);
      expect(r.yanitlar.length, 1);
      expect(t.takeException(), isNull);
    });
  }
  for (final width in [320.0, 390.0]) {
    testWidgets(
      'öğrenci seçimi ve imza seçeneği gerçek PDF kaydına yansır $width',
      (t) async {
        await t.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => t.binding.setSurfaceSize(null));
        const channel = MethodChannel('net.nfet.printing');
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (c) async => c.method == 'printingInfo'
              ? {'canRaster': false, 'canPrint': false}
              : null,
        );
        addTearDown(
          () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        final temp = Directory.systemTemp.createTempSync('gorus-tek-ogrenci-');
        final picker = _KaydetSecici('${temp.path}/tek-ogrenci.pdf');
        FilePicker.platform = picker;
        final r = OgretmenGorusRaporu(
          okul: 'Okul',
          sinif: '9-C',
          yil: '2026–2027',
          toplanti: '1. dönem 1. toplantı',
          yanitlar: [
            {
              'responseId': 'r1',
              'ogretmen': 'Ayşe',
              'ders': 'Matematik',
              'sinifGorusu': 'Sınıf görüşü',
              'ogrenciler': {'1': 'Deniz görüşü', '2': 'Ece görüşü'},
            },
          ],
          ogrenciler: [
            {'id': 1, 'no': '101', 'ad': 'Deniz Aydın'},
            {'id': 2, 'no': '108', 'ad': 'Ece Demir'},
          ],
        );
        await t.pumpWidget(
          MaterialApp(
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.8 : 1)),
              child: w!,
            ),
            home: OgretmenGorusRaporScreen(rapor: r, yetkiKontrol: () async {}),
          ),
        );
        Future<void> bekle() async {
          for (var i = 0; i < 4; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 60)),
            );
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        await bekle();
        await t.tap(find.byKey(const ValueKey('gorus-rapor-duzeni')));
        await t.pumpAndSettle();
        await t.tap(find.text('Öğrenciye göre').last);
        await t.pumpAndSettle();
        expect(find.text('Her öğrenci ayrı sayfada'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('gorus-rapor-ogrenci-null')));
        await t.pumpAndSettle();
        await t.tap(find.text('101 • Deniz Aydın').last);
        await t.pumpAndSettle();
        expect(find.text('Her öğrenci ayrı sayfada'), findsNothing);
        expect(find.text('Sınıfın genel görüşleri'), findsNothing);
        final imza = find.byKey(const ValueKey('gorus-rapor-imza'));
        await t.ensureVisible(imza);
        await t.tap(imza);
        await bekle();
        expect(t.widget<CheckboxListTile>(imza).value, isTrue);
        final grup = find.byType(RadioGroup<GorusImzaYeri>);
        expect(
          t.widget<RadioGroup<GorusImzaYeri>>(grup).groupValue,
          GorusImzaYeri.yorumAlti,
        );
        final tablo = find.text('Son sayfada imza tablosu');
        await t.ensureVisible(tablo);
        await t.tap(tablo);
        await bekle();
        expect(
          t.widget<RadioGroup<GorusImzaYeri>>(grup).groupValue,
          GorusImzaYeri.sonSayfa,
        );
        await t.runAsync(() => t.tap(find.text('PDF Kaydet')));
        await bekle();
        expect(picker.kayitAdi, 'Ogretmen_Gorusleri_Ogrenci_1.pdf');
        expect(File(picker.path).existsSync(), isTrue);
        expect(_sayfaSayisi(File(picker.path).readAsBytesSync()), 2);
        final yorum = find.text('Yorum altında imza');
        await t.ensureVisible(yorum);
        await t.pump();
        await t.tap(yorum);
        await bekle();
        expect(
          t.widget<RadioGroup<GorusImzaYeri>>(grup).groupValue,
          GorusImzaYeri.yorumAlti,
        );
        if (const bool.fromEnvironment('GORUS_GORSEL')) {
          File(
            picker.path,
          ).copySync('build/gorus-tasarim/ekrandan-ogrenci-$width.pdf');
        }
        expect(t.takeException(), isNull);
      },
    );
  }
  test(
    'öğretmenler Türkçe sıralanır; bireysel ve imzalı raporlar kapsamı korur',
    () async {
      final kaynak = <Map<String, dynamic>>[
        {
          'responseId': 'z',
          'ogretmen': 'Zeynep',
          'ders': 'Tarih',
          'sinifGorusu': 'Zeynep sınıf görüşü',
          'ogrenciler': {'1': 'Deniz tarih görüşü', '2': 'Ece tarih görüşü'},
        },
        {
          'responseId': 'i',
          'ogretmen': 'İpek',
          'ders': 'Fizik',
          'sinifGorusu': 'İpek sınıf görüşü',
          'ogrenciler': {'2': 'Ece fizik görüşü'},
        },
        {
          'responseId': 'a',
          'ogretmen': 'Ayşe',
          'ders': 'Matematik',
          'sinifGorusu': 'Ayşe sınıf görüşü',
          'ogrenciler': {'1': 'Deniz matematik görüşü'},
        },
        {
          'responseId': 'is',
          'ogretmen': 'Işık',
          'ders': 'Türkçe',
          'sinifGorusu': 'Işık sınıf görüşü',
          'ogrenciler': {'2': 'Ece Türkçe görüşü'},
        },
        {
          'responseId': 'a2',
          'ogretmen': 'AYŞE',
          'ders': 'Geometri',
          'sinifGorusu': 'Ayşe geometri sınıf görüşü',
          'ogrenciler': {'1': 'Deniz geometri görüşü'},
        },
      ];
      final once = jsonEncode(kaynak);
      final r = OgretmenGorusRaporu(
        okul: 'Örnek Okul',
        sinif: '9-C',
        yil: '2026–2027',
        toplanti: '1. dönem 1. toplantı',
        yanitlar: kaynak,
        ogrenciler: [
          {'id': 2, 'no': '108', 'ad': 'Ece Demir'},
          {'id': 1, 'no': '101', 'ad': 'Deniz Aydın'},
        ],
      );
      final secim = {0, 1, 2, 3, 4};
      expect(r.siraliYanitlar(secim).map((y) => y['responseId']), [
        'a2',
        'a',
        'is',
        'i',
        'z',
      ]);
      expect(r.gorusluOgrenciler(secim).map((o) => o['id']), [1, 2]);
      final imzali = await r.pdf(
        secilenler: secim,
        sinifGorusleri: true,
        ogrenciGorusleri: true,
        imzaYeri: GorusImzaYeri.yorumAlti,
      );
      final tablolu = await r.pdf(
        secilenler: secim,
        sinifGorusleri: true,
        ogrenciGorusleri: true,
        imzaYeri: GorusImzaYeri.sonSayfa,
      );
      final tekTablo = await r.pdf(
        secilenler: secim,
        sinifGorusleri: false,
        ogrenciGorusleri: true,
        ogrenciId: '1',
        imzaYeri: GorusImzaYeri.sonSayfa,
      );
      expect(_sayfaSayisi(tekTablo), 2);
      expect(_sayfaSayisi(tablolu), greaterThan(1));
      final bireysel = await r.pdf(
        secilenler: secim,
        sinifGorusleri: true,
        ogrenciGorusleri: true,
        ogretmeneGore: false,
        ogrenciId: '1',
      );
      final ayri = await r.pdf(
        secilenler: secim,
        sinifGorusleri: false,
        ogrenciGorusleri: true,
        ogretmeneGore: false,
      );
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(ayri)).length,
        2,
      );
      expect(jsonEncode(kaynak), once);
      await expectLater(
        r.pdf(
          secilenler: secim,
          sinifGorusleri: false,
          ogrenciGorusleri: true,
          ogrenciId: '999',
        ),
        throwsStateError,
      );
      if (const bool.fromEnvironment('GORUS_GORSEL')) {
        await Directory('build/gorus-tasarim').create(recursive: true);
        await File(
          'build/gorus-tasarim/ogretmen-imzali.pdf',
        ).writeAsBytes(imzali);
        await File(
          'build/gorus-tasarim/imza-tablosu.pdf',
        ).writeAsBytes(tablolu);
        await File('build/gorus-tasarim/tek-tablo.pdf').writeAsBytes(tekTablo);
        await File('build/gorus-tasarim/ogrenci-1.pdf').writeAsBytes(bireysel);
        await File(
          'build/gorus-tasarim/ogrenciler-ayri.pdf',
        ).writeAsBytes(ayri);
      }
    },
  );

  test('Kalabalık imza tablosu sonraki sayfaya taşar', () async {
    final r = OgretmenGorusRaporu(
      okul: 'Okul',
      sinif: '9-C',
      yil: '2026–2027',
      toplanti: 'Kurul',
      ogrenciler: [],
      yanitlar: [
        for (var i = 0; i < 45; i++)
          {
            'ogretmenId': i,
            'ogretmen': 'Öğretmen $i',
            'ders': 'Matematik',
            'sinifGorusu': 'Katılım sağlandı.',
          },
      ],
    );
    Future<Uint8List> belge(GorusImzaYeri? yer) => r.pdf(
      secilenler: {for (var i = 0; i < 45; i++) i},
      sinifGorusleri: true,
      ogrenciGorusleri: false,
      imzaYeri: yer,
    );
    final normal = await belge(null);
    final tablo = await belge(GorusImzaYeri.sonSayfa);
    expect(_sayfaSayisi(tablo), greaterThan(_sayfaSayisi(normal) + 1));
    if (const bool.fromEnvironment('GORUS_GORSEL')) {
      await Directory('build/gorus-tasarim').create(recursive: true);
      await File('build/gorus-tasarim/kalabalik.pdf').writeAsBytes(tablo);
    }
  });
}

int _sayfaSayisi(Uint8List bytes) =>
    RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(bytes)).length;
