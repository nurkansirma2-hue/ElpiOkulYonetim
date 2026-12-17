import 'package:elpi_okul_yonetim/models/odev_kontrol.dart';
import 'package:elpi_okul_yonetim/screens/performans_not_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

OdevTanim gorev(OdevGorevTuru tur, {bool uygulama = false}) => OdevTanim(
  odevId: 1,
  ogretmenProfilId: 1,
  egitimOgretimYili: '2026-2027',
  dersId: 1,
  sinifSubeId: 1,
  gorevTuru: tur,
  baslik: 'Örnek görev',
  baslangicTarihi: DateTime(2026, 12, 17),
  aktif: true,
  olusturmaTarihi: 'test',
  dersUygulamalari: uygulama,
);

void main() {
  testWidgets('Ders Uygulamaları P1/P2 listesinde seçilmez', (t) async {
    var degisti = false;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PerformansOdevSecimSatiri(
            odev: gorev(OdevGorevTuru.rutinKontrol, uygulama: true),
            secili: true,
            onChanged: (_) => degisti = true,
          ),
        ),
      ),
    );
    final kutu = find.byType(CheckboxListTile);
    expect(t.widget<CheckboxListTile>(kutu).onChanged, isNull);
    expect(t.widget<CheckboxListTile>(kutu).value, false);
    expect(find.textContaining('P1/P2 için seçilemez'), findsOneWidget);
    await t.tap(kutu);
    expect(degisti, isFalse);
  });

  testWidgets('Projenin mevcut puan kaynağı ve rubrik istisnası görünür', (
    t,
  ) async {
    var degisti = false;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PerformansOdevSecimSatiri(
            odev: gorev(OdevGorevTuru.proje),
            secili: false,
            onChanged: (v) => degisti = v == true,
          ),
        ),
      ),
    );
    expect(find.textContaining('ödev kontrol puanları'), findsOneWidget);
    expect(
      find.textContaining('Rubrik puanı P1/P2’ye dahil değil'),
      findsOneWidget,
    );
    await t.tap(find.byType(CheckboxListTile));
    expect(degisti, isTrue);
  });
}
