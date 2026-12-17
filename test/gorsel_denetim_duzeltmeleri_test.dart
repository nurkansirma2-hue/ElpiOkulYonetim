import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:elpi_okul_yonetim/screens/bireysel_seflik_aylik_form_screen.dart';
import 'package:elpi_okul_yonetim/screens/ogrenci_gorus_gecmisi_screen.dart';
import 'package:elpi_okul_yonetim/widgets/modul_ust_bar.dart';
import 'package:elpi_okul_yonetim/widgets/ortak_ui.dart';

void main() {
  tearDown(() => ModulUstBarBaglantisi.aktif = null);

  void ekran(WidgetTester t, double w) {
    t.view.physicalSize = Size(w, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Widget uygulama(Widget home, double olcek) => MaterialApp(
    builder: (ctx, child) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(olcek)),
      child: child!,
    ),
    home: home,
  );

  testWidgets('Dar başlık kesilmez; bildirim ve ana sayfa menüden erişilir', (
    t,
  ) async {
    ekran(t, 320);
    var bildirim = 0;
    ModulUstBarBaglantisi.aktif = ModulUstBarBaglantisi(
      sahip: Object(),
      ayarlar: () async {},
      profil: () async {},
      bildirimler: () async {
        bildirim++;
      },
    );
    await t.pumpWidget(
      uygulama(
        Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              child: const Text('Aç'),
              onPressed: () => Navigator.push<void>(
                ctx,
                MaterialPageRoute(
                  builder: (_) => OrtakSayfa(
                    appBar: const ModulUstBar(
                      title: Text('BEP Arşivi'),
                      baslikOncelikli: true,
                      darBaslikMetni: 'BEP Arşivi',
                    ),
                    ustIslemler: [
                      IconButton(
                        tooltip: 'İşlemler',
                        icon: const Icon(Icons.tune),
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        1.7,
      ),
    );
    await t.tap(find.text('Aç'));
    await t.pumpAndSettle();
    expect(
      t
          .renderObject<RenderParagraph>(find.text('BEP Arşivi'))
          .didExceedMaxLines,
      isFalse,
    );
    expect(find.byTooltip('İşlemler'), findsOneWidget);
    expect(find.byTooltip('Ana Sayfa'), findsNothing);
    await t.tap(find.byTooltip('Diğer işlemler'));
    await t.pumpAndSettle();
    expect(find.text('Ana Sayfa'), findsOneWidget);
    await t.tap(find.text('Bildirimler'));
    await t.pumpAndSettle();
    expect(bildirim, 1);
    await t.tap(find.byTooltip('Diğer işlemler'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ana Sayfa'));
    await t.pumpAndSettle();
    expect(find.text('Aç'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Aylık şeflik ortak sayfada; dar ekranda dört çıktı eylemi korunur',
    (t) async {
      ekran(t, 320);
      await t.pumpWidget(
        uygulama(
          BireyselSeflikAylikFormScreen(
            egitimOgretimYili: '2026-2027',
            faaliyetler: const [],
            ogretmenAdi: 'Örnek Öğretmen',
            okulAdi: 'Örnek Okul',
            ilkAy: DateTime(2026, 12),
            taslak: true,
          ),
          1.5,
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(OrtakSayfa), findsOneWidget);
      for (final ad in [
        'PDF indir',
        'Excel indir',
        'PDF kaydet',
        'Excel kaydet',
      ]) {
        expect(find.text(ad), findsOneWidget);
        expect(
          t.renderObject<RenderParagraph>(find.text(ad)).didExceedMaxLines,
          isFalse,
        );
      }
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Öğrenci Görüş Geçmişi ortak sayfada ve izinsiz hassas toplantı bilgisi gizli',
    (t) async {
      ekran(t, 320);
      await t.pumpWidget(
        uygulama(
          OgrenciGorusGecmisiScreen(
            ogrenciler: const [],
            okul: 'Örnek Okul',
            getir: (_) async => [],
            hassasOnay: false,
          ),
          1.5,
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(OrtakSayfa), findsOneWidget);
      expect(find.text('Hassas toplantılar gizli.'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
