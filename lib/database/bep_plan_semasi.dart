import 'package:sqflite/sqflite.dart';

class BepPlanSemasi {
  static const tablo = 'BepOlusturulanPlan';
  static Future<void> hazirla(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS $tablo (
      PlanId INTEGER PRIMARY KEY AUTOINCREMENT,
      OkulId TEXT NOT NULL,
      OgretmenProfilId INTEGER NOT NULL REFERENCES OgretmenProfil(OgretmenProfilId) ON DELETE RESTRICT,
      OgrenciSinifKayitId INTEGER NOT NULL REFERENCES OgrenciSinifKayit(OgrenciSinifKayitId) ON DELETE RESTRICT,
      DersId INTEGER NOT NULL REFERENCES Ders(DersId) ON DELETE RESTRICT,
      EgitimOgretimYili TEXT NOT NULL,
      Revizyon INTEGER NOT NULL CHECK(Revizyon>0),
      Durum TEXT NOT NULL CHECK(Durum IN ('taslak','eksik','onayBekliyor','onaylandi','arsivlendi')),
      IcerikJson TEXT NOT NULL,
      Surum INTEGER NOT NULL CHECK(Surum>0),
      OlusturmaTarihi TEXT NOT NULL,
      GuncellemeTarihi TEXT NOT NULL,
      UNIQUE(OgretmenProfilId,OgrenciSinifKayitId,DersId,Revizyon)
    )''');
  }
}
