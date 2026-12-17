import 'package:elpi_okul_yonetim/models/performans_notu.dart';
import 'package:elpi_okul_yonetim/services/bireysel_odev_kontrol_service.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

PerformansOgrenciSonucu ogrenci(
  int id,
  String no,
  int? puan, {
  bool guncel = true,
}) => PerformansOgrenciSonucu(
  ogrenci: {'OgrenciId': id, 'OkulNo': no, 'Ad': 'Örnek', 'Soyad': '$id'},
  odev: const OdevPuanOzeti(null, 0, 0, 0),
  kriterPuanlari: const {},
  kriterPuani: null,
  oneri: 90,
  nihai: puan,
  imza: 'sentetik',
  guncel: guncel,
);

void main() {
  test('Performans XLSX kapsamı, birleşik sayısal sıra, sıfır ve boş not', () {
    final sonuc = PerformansNotService.excelCalismaKitabi(
      ogretmen: 'Öğretmen',
      sinif: '9/A',
      ders: 'Dart / Mobil',
      yil: '2026/2027',
      donem: 2,
      p1: [ogrenci(10, '10', 0), ogrenci(11, '11', 70, guncel: false)],
      p2: [ogrenci(2, '002', 60), ogrenci(10, '10', 80), ogrenci(11, '11', 90)],
    );
    final kodlu = sonuc.kitap.encode()!;
    final satirlar = Excel.decodeBytes(kodlu)['Performans'].rows;
    final degerler = satirlar
        .map(
          (s) => s.map((h) {
            final deger = h?.value;
            return deger is num ? deger : deger?.toString();
          }).toList(),
        )
        .toList();
    expect(sonuc.ad, 'Performans_9-A_Dart_-_Mobil_2026-2027_Donem_2');
    expect(degerler[0], containsAllInOrder(['2026/2027', 'Dönem', 2]));
    expect(
      degerler[1],
      containsAllInOrder(['Sınıf', '9/A', 'Ders', 'Dart / Mobil']),
    );
    expect(
      degerler[2],
      containsAllInOrder(['Okul No', 'Ad Soyad', 'P1', 'P2', 'Durum']),
    );
    expect(degerler.skip(3).map((s) => s.first), ['002', '10', '11']);
    expect(degerler[3][2] ?? '', '');
    expect(degerler[3][3], 60);
    expect(degerler[4][2], 0);
    expect(degerler[4][4], 'Tamam');
    expect(degerler[5][4], 'Eksik / yeniden kontrol edin');
    final diger = PerformansNotService.excelCalismaKitabi(
      ogretmen: 'Öğretmen',
      sinif: '9/A',
      ders: 'Matematik',
      yil: '2026/2027',
      donem: 2,
      p1: [],
      p2: [],
    );
    expect(diger.ad, isNot(sonuc.ad));
    expect(
      Excel.decodeBytes(
        diger.kitap.encode()!,
      )['Performans'].rows[1][3]?.value.toString(),
      'Matematik',
    );
  });
}
