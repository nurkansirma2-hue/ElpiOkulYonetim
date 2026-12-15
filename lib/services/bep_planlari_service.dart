import '../database/local_database.dart';
import 'bireysel_rehberlik_service.dart';

enum BepDurum { hazir, taslak, hazirlanmadi }

typedef BepDers = ({int sinifId, String sinif, int dersId, String ders});
typedef BepSatir = ({
  int ogrenciId,
  String ad,
  String no,
  BepDers ders,
  BepDurum durum,
});

class BepListe {
  const BepListe(this.yil, this.yillar, this.dersler, this.satirlar);
  final String yil;
  final List<String> yillar;
  final List<BepDers> dersler;
  final List<BepSatir> satirlar;
}

/// Atama kaynağı yalnız kimlik ve durum sağlar. Öğrenci bilgileri ve
/// okutulan dersler her okumada yetkili program ile kesiştirilir.
typedef BepAtamalariOku =
    Future<Map<int, Map<int, BepDurum>>> Function(
      BireyselRehberlikBaglami baglam,
      String yil,
    );

class BepPlanlariService {
  const BepPlanlariService({this.atamalariOku});
  final BepAtamalariOku? atamalariOku;

  Future<BepListe> listele([String? yil]) async {
    final rehberlik = BireyselRehberlikService.instance;
    final b = await rehberlik.hazirla();
    final db = await LocalDatabase.instance.database;
    final program = await db.rawQuery(
      '''
      SELECT DISTINCT dp.EgitimOgretimYili yil, s.SinifSubeId, s.SinifKodu,
        d.DersId, d.DersAdi
      FROM GecerliDersProgrami dp
      JOIN SinifSube s ON s.SinifSubeId=dp.SinifSubeId
        AND s.EgitimOgretimYili=dp.EgitimOgretimYili AND s.Aktif=1
      JOIN Ders d ON d.DersId=dp.DersId AND d.Aktif=1
      WHERE dp.OgretmenProfilId=? AND dp.Aktif=1
      ORDER BY yil DESC, s.SinifKodu, d.DersAdi
    ''',
      [b.ogretmenProfilId],
    );
    final yillar = {
      b.egitimOgretimYili,
      for (final r in program) r['yil'] as String,
    };
    final secim = yil ?? b.egitimOgretimYili;
    if (!yillar.contains(secim)) throw StateError('Eğitim yılına erişim yok.');
    final dersler = <BepDers>[
      for (final r in program)
        if (r['yil'] == secim)
          (
            sinifId: r['SinifSubeId'] as int,
            sinif: r['SinifKodu'] as String,
            dersId: r['DersId'] as int,
            ders: r['DersAdi'] as String,
          ),
    ];
    // Resmî atama kaynağı bağlanmadan hiçbir öğrenci BEP öğrencisi sayılmaz.
    final atamalar = await atamalariOku?.call(b, secim);
    final satirlar = <BepSatir>[];
    if (atamalar != null && atamalar.isNotEmpty && dersler.isNotEmpty) {
      final ids = atamalar.keys.toList();
      for (var i = 0; i < ids.length; i += 400) {
        final grup = ids.skip(i).take(400).toList();
        final ogrenciler = await db.rawQuery(
          '''
          SELECT DISTINCT o.OgrenciId, o.Ad, o.Soyad, o.OkulNo, k.SinifSubeId
          FROM Ogrenci o JOIN OgrenciSinifKayit k ON k.OgrenciId=o.OgrenciId
          JOIN GecerliDersProgrami dp ON dp.SinifSubeId=k.SinifSubeId
            AND dp.EgitimOgretimYili=k.EgitimOgretimYili
          WHERE dp.OgretmenProfilId=? AND k.EgitimOgretimYili=?
            AND k.Aktif=1 AND o.Aktif=1 AND dp.Aktif=1
            AND o.OgrenciId IN (${List.filled(grup.length, '?').join(',')})
          ORDER BY o.Ad,o.Soyad,o.OkulNo
        ''',
          [b.ogretmenProfilId, secim, ...grup],
        );
        for (final o in ogrenciler) {
          final id = o['OgrenciId'] as int;
          for (final d in dersler.where((d) => d.sinifId == o['SinifSubeId'])) {
            satirlar.add((
              ogrenciId: id,
              ad: "${o['Ad']} ${o['Soyad']}",
              no: o['OkulNo'] as String,
              ders: d,
              durum: atamalar[id]![d.dersId] ?? BepDurum.hazirlanmadi,
            ));
          }
        }
      }
    }
    final son = await rehberlik.hazirla();
    if (son.okulId != b.okulId ||
        son.ogretmenProfilId != b.ogretmenProfilId ||
        son.egitimOgretimYili != b.egitimOgretimYili) {
      throw StateError('Etkin okul veya öğretmen değişti.');
    }
    return BepListe(secim, yillar.toList(), dersler, satirlar);
  }
}
