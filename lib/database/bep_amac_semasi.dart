import 'package:sqflite/sqflite.dart';

/// Genel amaç havuzu öğrenci, tanı veya sağlık bilgisi içermez.
class BepAmacSemasi {
  static const tablolar = ['BepAmac', 'BepKisaAmac'];

  static Future<void> hazirla(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS BepAmac (
      AmacId INTEGER PRIMARY KEY AUTOINCREMENT,
      OgretmenProfilId INTEGER NOT NULL REFERENCES OgretmenProfil(OgretmenProfilId) ON DELETE RESTRICT,
      OkulId TEXT NOT NULL,
      DersId INTEGER NOT NULL REFERENCES Ders(DersId) ON DELETE RESTRICT,
      Alan TEXT NOT NULL DEFAULT '',
      SinifSeviyesi INTEGER NOT NULL CHECK(SinifSeviyesi BETWEEN 1 AND 12),
      Konu TEXT NOT NULL DEFAULT '',
      KaynakKazanim TEXT NOT NULL CHECK(length(trim(KaynakKazanim)) > 0),
      KaynakKimligi TEXT NOT NULL DEFAULT '',
      KaynakTuru TEXT NOT NULL CHECK(KaynakTuru IN ('manuel','yillik','bep','import','sablon')),
      KaynakBilgisi TEXT NOT NULL CHECK(length(trim(KaynakBilgisi)) > 0),
      UzunAmac TEXT NOT NULL CHECK(length(trim(UzunAmac)) > 0),
      Ortam TEXT NOT NULL DEFAULT '',
      Onay TEXT NOT NULL CHECK(Onay IN ('oneri','onayli','ornek')),
      Aktif INTEGER NOT NULL DEFAULT 1 CHECK(Aktif IN (0,1)),
      Surum INTEGER NOT NULL DEFAULT 1 CHECK(Surum > 0),
      Anahtar TEXT NOT NULL,
      OlusturmaTarihi TEXT NOT NULL,
      GuncellemeTarihi TEXT NOT NULL,
      UNIQUE(OgretmenProfilId,OkulId,Anahtar)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS BepKisaAmac (
      KisaAmacId INTEGER PRIMARY KEY AUTOINCREMENT,
      AmacId INTEGER NOT NULL REFERENCES BepAmac(AmacId) ON DELETE RESTRICT,
      Sira INTEGER NOT NULL CHECK(Sira > 0),
      Metin TEXT NOT NULL CHECK(length(trim(Metin)) > 0),
      Destek TEXT NOT NULL CHECK(Destek IN ('yogun','kismi','bagimsiz')),
      Olcut TEXT NOT NULL DEFAULT '',
      Yontem TEXT NOT NULL DEFAULT '',
      Materyal TEXT NOT NULL DEFAULT '',
      Degerlendirme TEXT NOT NULL DEFAULT '',
      UNIQUE(AmacId,Sira)
    )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS IX_BepAmac_Kapsam '
      'ON BepAmac(OgretmenProfilId,OkulId,DersId,SinifSeviyesi,Aktif)',
    );
  }
}
