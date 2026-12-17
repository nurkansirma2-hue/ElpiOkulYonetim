import 'package:sqflite/sqflite.dart';

import '../core/calisma_modu.dart';
import '../database/local_database.dart';
import '../database/ders_programi_surumu.dart';
import 'bireysel_rehberlik_service.dart';
import 'calisma_modu_service.dart';

enum BepDurum { hazir, taslak, hazirlanmadi }

typedef BepDers = ({int sinifId, String sinif, int dersId, String ders});
typedef BepSatir = ({
  int ogrenciId,
  String ad,
  String no,
  BepDers ders,
  BepDurum durum,
});

typedef BepOgrenci = ({
  int kayitId,
  int id,
  int sinifId,
  String sinif,
  String ad,
  String no,
  bool bep,
});

class BepListe {
  const BepListe(
    this.yil,
    this.yillar,
    this.dersler,
    this.satirlar,
    this.ogrenciler,
    this.baglam,
  );
  final List<BepOgrenci> ogrenciler;
  final BireyselRehberlikBaglami baglam;
  final String yil;
  final List<String> yillar;
  final List<BepDers> dersler;
  final List<BepSatir> satirlar;
}

/// Geçmiş plan durumları öğrenciye kendiliğinden BEP ataması yapmaz.
typedef BepPlanDurumlariniOku =
    Future<Map<int, Map<int, BepDurum>>> Function(
      BireyselRehberlikBaglami baglam,
      String yil,
    );

class BepPlanlariService {
  const BepPlanlariService({this.planDurumlariniOku});
  final BepPlanDurumlariniOku? planDurumlariniOku;

  Future<BepListe> listele([String? yil]) async {
    final rehberlik = BireyselRehberlikService.instance;
    final b = await rehberlik.hazirla();
    final db = await LocalDatabase.instance.database;
    final program = await db.rawQuery(
      '''
      SELECT DISTINCT dp.EgitimOgretimYili yil, s.SinifSubeId, s.SinifKodu,
        d.DersId, d.DersAdi
      FROM ${DersProgramiSurumu.kapsamSql()} dp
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
    final durumlar = await planDurumlariniOku?.call(b, secim);
    final taslaklar = (await db.rawQuery(
      '''
      SELECT t.OgrenciSinifKayitId,t.DersId FROM BepPlanTaslak t
      JOIN OgrenciSinifKayit k ON k.OgrenciSinifKayitId=t.OgrenciSinifKayitId
      WHERE t.OgretmenProfilId=? AND k.EgitimOgretimYili=? AND k.Aktif=1 AND k.BepMi=1
    ''',
      [b.ogretmenProfilId, secim],
    )).map((r) => (r['OgrenciSinifKayitId'], r['DersId'])).toSet();
    final ogrenciler = await _ogrenciler(db, b, secim);
    final uretilen = <(int, int), BepDurum>{};
    for (final p in await db.query(
      'BepOlusturulanPlan',
      where:
          'OkulId=? AND OgretmenProfilId=? AND EgitimOgretimYili=? AND Durum<>?',
      whereArgs: [b.okulId, b.ogretmenProfilId, secim, 'arsivlendi'],
      orderBy: 'Revizyon',
    )) {
      uretilen[(p['OgrenciSinifKayitId'] as int, p['DersId'] as int)] =
          p['Durum'] == 'onaylandi' ? BepDurum.hazir : BepDurum.taslak;
    }
    final satirlar = <BepSatir>[
      for (final o in ogrenciler)
        if (o.bep)
          for (final d in dersler)
            if (d.sinifId == o.sinifId)
              (
                ogrenciId: o.id,
                ad: o.ad,
                no: o.no,
                ders: d,
                durum:
                    durumlar?[o.id]?[d.dersId] ??
                    uretilen[(o.kayitId, d.dersId)] ??
                    (taslaklar.contains((o.kayitId, d.dersId))
                        ? BepDurum.taslak
                        : BepDurum.hazirlanmadi),
              ),
    ];
    final son = await rehberlik.hazirla();
    if (son.okulId != b.okulId ||
        son.ogretmenProfilId != b.ogretmenProfilId ||
        son.egitimOgretimYili != b.egitimOgretimYili) {
      throw StateError('Etkin okul veya öğretmen değişti.');
    }
    return BepListe(secim, yillar.toList(), dersler, satirlar, ogrenciler, b);
  }

  Future<List<BepOgrenci>> _ogrenciler(
    DatabaseExecutor db,
    BireyselRehberlikBaglami b,
    String yil,
  ) async {
    final rows = await db.rawQuery(
      '''
      SELECT k.OgrenciSinifKayitId, k.BepMi, o.OgrenciId, o.Ad, o.Soyad,
             o.OkulNo, s.SinifSubeId, s.SinifKodu
      FROM OgrenciSinifKayit k
      JOIN Ogrenci o ON o.OgrenciId=k.OgrenciId AND o.Aktif=1
      JOIN SinifSube s ON s.SinifSubeId=k.SinifSubeId AND s.Aktif=1
        AND s.EgitimOgretimYili=k.EgitimOgretimYili
      WHERE k.Aktif=1 AND k.EgitimOgretimYili=? AND EXISTS (
        SELECT 1 FROM ${DersProgramiSurumu.kapsamSql()} dp
        JOIN Ders d ON d.DersId=dp.DersId AND d.Aktif=1
        WHERE dp.SinifSubeId=k.SinifSubeId AND dp.Aktif=1
          AND dp.EgitimOgretimYili=k.EgitimOgretimYili AND dp.OgretmenProfilId=?
      )
      ORDER BY s.SinifKodu, CAST(o.OkulNo AS INTEGER), o.OkulNo
    ''',
      [yil, b.ogretmenProfilId],
    );
    return [
      for (final r in rows)
        (
          kayitId: r['OgrenciSinifKayitId'] as int,
          id: r['OgrenciId'] as int,
          sinifId: r['SinifSubeId'] as int,
          sinif: r['SinifKodu'] as String,
          ad: "${r['Ad']} ${r['Soyad']}",
          no: r['OkulNo'] as String,
          bep: r['BepMi'] == 1,
        ),
    ];
  }

  Future<void> kaydet(BepListe liste, Set<int> secilen) async {
    final onceki = liste.ogrenciler.map((o) => o.kayitId).toSet();
    if (!onceki.containsAll(secilen)) {
      throw StateError('Geçersiz öğrenci seçimi.');
    }
    final degisen = liste.ogrenciler
        .where((o) => o.bep != secilen.contains(o.kayitId))
        .toList();
    final db = await LocalDatabase.instance.database;
    await db.transaction((tx) async {
      await kapsamDogrula(tx, liste);
      final guncel = {
        for (final o in await _ogrenciler(tx, liste.baglam, liste.yil))
          o.kayitId: o,
      };
      final tarih = DateTime.now().toUtc().toIso8601String();
      for (final o in degisen) {
        if (guncel[o.kayitId] != o) throw StateError('Öğrenci kaydı değişti.');
        final adet = await tx.update(
          'OgrenciSinifKayit',
          {'BepMi': o.bep ? 0 : 1, 'GuncellemeTarihi': tarih},
          where: 'OgrenciSinifKayitId=?',
          whereArgs: [o.kayitId],
        );
        if (adet != 1) throw StateError('Atama kaydedilemedi.');
      }
    });
  }

  Future<void> kapsamDogrula(DatabaseExecutor tx, BepListe liste) async {
    final b = liste.baglam;
    final profil = await tx.rawQuery(
      '''
        SELECT p.OgretmenProfilId FROM OgretmenProfil p
        JOIN OkulProfil s ON s.Id=1 AND s.AktifMi=1 AND s.OkulId=?
          AND s.OkulAdi=p.OkulAdi AND s.EgitimYili=p.EgitimOgretimYili
        WHERE p.OgretmenProfilId=(SELECT MAX(OgretmenProfilId) FROM OgretmenProfil WHERE Aktif=1)
          AND p.EgitimOgretimYili=? AND p.AdSoyad=? AND p.OkulAdi=?
      ''',
      [b.okulId, b.egitimOgretimYili, b.ogretmenAdi, b.okulAdi],
    );
    if (profil.singleOrNull?['OgretmenProfilId'] != b.ogretmenProfilId ||
        await CalismaModuService.getir() != CalismaModu.bireyselOgretmen) {
      throw StateError('Etkin okul veya öğretmen değişti.');
    }
  }
}
