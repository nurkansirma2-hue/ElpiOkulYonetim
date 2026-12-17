import 'dart:convert';
import 'dart:io';

import 'package:elpi_okul_yonetim/screens/ogrenci_gorus_gecmisi_screen.dart';
import 'package:elpi_okul_yonetim/services/bireysel_rehberlik_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// Mevcut path_provider eklentisinin dosya sistemi sınırı testte yalıtılır.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _GeciciYol extends PathProviderPlatform {
  _GeciciYol(this.yol);
  final String yol;

  @override
  Future<String?> getTemporaryPath() async => yol;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const kanal = MethodChannel('open_file');
  const tooltip = 'Filtrelenen görüşleri PDF aç';
  final pdfDugmesi = find.byWidgetPredicate(
    (w) => w is IconButton && w.tooltip == tooltip,
  );
  const OgrenciGorusu gorus = (
    toplantiId: 1,
    baslik: 'Kurul',
    tarih: '2026-12-17',
    yil: '2026-2027',
    sinif: '9-A',
    ogretmen: 'Örnek Öğretmen',
    ders: 'Matematik',
    gorus: 'Katılımı iyi.',
  );
  late Directory alan;
  late PathProviderPlatform eskiYollar;
  late List<MethodCall> acmalar;
  var sonuc = 0;

  setUp(() {
    alan = Directory.systemTemp.createTempSync('gorus-pdf-acma-test-');
    eskiYollar = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _GeciciYol(alan.path);
    acmalar = [];
    sonuc = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(kanal, (call) async {
          acmalar.add(call);
          final dosya = File(call.arguments['file_path'] as String);
          // Görüntüleyici çağrıldığında dosyanın tamamı diskte olmalı.
          expect(dosya.parent.path, alan.path);
          expect(dosya.path, endsWith('.pdf'));
          expect(
            ascii.decode(dosya.readAsBytesSync().take(5).toList()),
            '%PDF-',
          );
          return jsonEncode({'type': sonuc, 'message': 'test'});
        });
  });

  tearDown(() {
    PathProviderPlatform.instance = eskiYollar;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(kanal, null);
    alan.deleteSync(recursive: true);
  });

  Future<void> bekle(WidgetTester t) async {
    for (var i = 0; i < 150; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
      if (t.widget<IconButton>(pdfDugmesi).onPressed != null) {
        return;
      }
    }
    fail('PDF işlemi tamamlanmadı.');
  }

  for (final sinif in [true, false]) {
    testWidgets(
      '${sinif ? 'sınıf' : 'öğrenci'} PDF dosyası varsayılan uygulamaya gönderilir',
      (t) async {
        final ekran = sinif
            ? OgrenciGorusGecmisiScreen.sinif(
                okul: 'Örnek Okul',
                sinif: '9-A',
                sinifGetir: () async => [gorus],
                hassasOnay: false,
              )
            : OgrenciGorusGecmisiScreen(
                okul: 'Örnek Okul',
                ogrenciler: const [
                  {
                    'OgrenciId': 1,
                    'Ad': 'Örnek',
                    'Soyad': 'Öğrenci',
                    'OkulNo': 1,
                  },
                ],
                ogrenciId: 1,
                getir: (_) async => [gorus],
                hassasOnay: false,
              );
        await t.pumpWidget(MaterialApp(home: ekran));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip(tooltip));
        await bekle(t);
        expect(acmalar, hasLength(1));
        expect(acmalar.single.method, 'open_file');
        expect(acmalar.single.arguments['type'], 'application/pdf');
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('PDF görüntüleyici yoksa anlaşılır hata gösterilir', (t) async {
    sonuc = -1;
    await t.pumpWidget(
      MaterialApp(
        home: OgrenciGorusGecmisiScreen.sinif(
          okul: 'Örnek Okul',
          sinif: '9-A',
          sinifGetir: () async => [gorus],
          hassasOnay: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip(tooltip));
    await bekle(t);
    expect(
      find.text('PDF açmak için cihazınıza bir PDF görüntüleyici yükleyin.'),
      findsOneWidget,
    );
    expect(t.widget<IconButton>(pdfDugmesi).onPressed, isNotNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('görüşler değişmişse eski PDF dış uygulamada açılmaz', (t) async {
    var sorgu = 0;
    await t.pumpWidget(
      MaterialApp(
        home: OgrenciGorusGecmisiScreen.sinif(
          okul: 'Örnek Okul',
          sinif: '9-A',
          sinifGetir: () async => [if (++sorgu == 1) gorus],
          hassasOnay: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip(tooltip));
    for (var i = 0; i < 150 && sorgu < 3; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    expect(sorgu, 3);
    await t.pumpAndSettle();
    expect(acmalar, isEmpty);
    expect(alan.listSync(), isEmpty);
    expect(find.text('Kayıtlı sınıf görüşü bulunamadı.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
