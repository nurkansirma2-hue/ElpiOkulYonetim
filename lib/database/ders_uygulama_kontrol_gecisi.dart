import 'package:sqflite/sqflite.dart';

/// Eski kayıtları değiştirmeden uygulamaya özel kontrol tablolarını hazırlar.
/// Normal veritabanı açılışında çağrılmaz.
class DersUygulamaKontrolGecisi {
  static Future<({int kontroller, int sonuclar, int eslesmeyenKontroller})>
  uygula(Database db) => db.transaction((txn) async {
    if (Sqflite.firstIntValue(await txn.rawQuery('PRAGMA foreign_keys')) != 1) {
      throw StateError('Yabancı anahtar denetimi açık olmalıdır.');
    }

    await txn.execute('''
      CREATE TABLE IF NOT EXISTS OdevUygulamaKontrol (
        UygulamaKontrolId INTEGER PRIMARY KEY AUTOINCREMENT,
        UygulamaId INTEGER NOT NULL,
        OdevId INTEGER NOT NULL,
        EskiOdevKontrolId INTEGER,
        KontrolTarihi TEXT NOT NULL,
        SiraNo INTEGER NOT NULL CHECK(SiraNo > 0),
        Aciklama TEXT,
        Aktif INTEGER NOT NULL DEFAULT 1 CHECK(Aktif IN (0,1)),
        OlusturmaTarihi TEXT NOT NULL,
        GuncellemeTarihi TEXT,
        UNIQUE(UygulamaId,EskiOdevKontrolId),
        UNIQUE(UygulamaId,SiraNo),
        UNIQUE(UygulamaKontrolId,OdevId),
        FOREIGN KEY(UygulamaId,OdevId)
          REFERENCES OdevUygulama(UygulamaId,OdevId) ON DELETE RESTRICT
      )
    ''');
    await txn.execute('''
      CREATE TABLE IF NOT EXISTS OdevUygulamaKontrolSonuc (
        UygulamaKontrolId INTEGER NOT NULL,
        OdevId INTEGER NOT NULL,
        OgrenciId INTEGER NOT NULL,
        Durum TEXT NOT NULL CHECK(Durum IN ('Yapti','Kismen','Yapmadi',
          'Gelmedi','Mazeretli','KontrolEdilmedi','Manuel')),
        NotDegeri INTEGER CHECK(NotDegeri IS NULL OR
          (typeof(NotDegeri)='integer' AND NotDegeri BETWEEN 0 AND 10)),
        Aciklama TEXT,
        GuncellemeTarihi TEXT NOT NULL,
        Adet INTEGER CHECK(Adet > 0),
        Yapilan REAL CHECK(Yapilan >= 0 AND Yapilan <= Adet),
        PRIMARY KEY(UygulamaKontrolId,OgrenciId),
        FOREIGN KEY(UygulamaKontrolId,OdevId)
          REFERENCES OdevUygulamaKontrol(UygulamaKontrolId,OdevId) ON DELETE RESTRICT,
        FOREIGN KEY(OdevId,OgrenciId)
          REFERENCES OdevOgrenci(OdevId,OgrenciId) ON DELETE RESTRICT
      )
    ''');

    // Sonucu bulunmayan eski kontrolden uygulama kimliği çıkarılamaz.
    // Bu kontroller eski tabloda kalır.
    const kaynakKontroller = '''
      SELECT DISTINCT s.UygulamaId,k.OdevId,k.OdevKontrolId,k.KontrolTarihi,
        k.SiraNo,k.Aciklama,k.Aktif,k.OlusturmaTarihi,k.GuncellemeTarihi
      FROM OdevUygulamaSonuc s
      JOIN OdevKontrol k ON k.OdevKontrolId=s.OdevKontrolId AND k.OdevId=s.OdevId
    ''';
    await txn.execute('''
      INSERT INTO OdevUygulamaKontrol (
        UygulamaId,OdevId,EskiOdevKontrolId,KontrolTarihi,SiraNo,Aciklama,
        Aktif,OlusturmaTarihi,GuncellemeTarihi
      )
      SELECT kaynak.* FROM ($kaynakKontroller) kaynak
      WHERE NOT EXISTS (
        SELECT 1 FROM OdevUygulamaKontrol yeni
        WHERE yeni.UygulamaId=kaynak.UygulamaId
          AND yeni.EskiOdevKontrolId=kaynak.OdevKontrolId
      )
      ORDER BY kaynak.OdevKontrolId,kaynak.UygulamaId
    ''');

    await txn.execute('''
      INSERT INTO OdevUygulamaKontrolSonuc (
        UygulamaKontrolId,OdevId,OgrenciId,Durum,NotDegeri,Aciklama,
        GuncellemeTarihi,Adet,Yapilan
      )
      SELECT k.UygulamaKontrolId,s.OdevId,s.OgrenciId,s.Durum,s.NotDegeri,
        s.Aciklama,s.GuncellemeTarihi,s.Adet,s.Yapilan
      FROM OdevUygulamaSonuc s
      JOIN OdevUygulamaKontrol k ON k.EskiOdevKontrolId=s.OdevKontrolId
        AND k.UygulamaId=s.UygulamaId AND k.OdevId=s.OdevId
      WHERE NOT EXISTS (
        SELECT 1 FROM OdevUygulamaKontrolSonuc yeni
        WHERE yeni.UygulamaKontrolId=k.UygulamaKontrolId
          AND yeni.OgrenciId=s.OgrenciId
      )
    ''');

    // EXCEPT, NULL puan ve sayısal değerler dahil kaynak alanlarını karşılaştırır.
    // İkinci çalıştırmada farklılaşmış bir kopyanın üzerine yazılmaz.
    final kontrolFarki = await txn.rawQuery('''
      $kaynakKontroller
      EXCEPT SELECT UygulamaId,OdevId,EskiOdevKontrolId,KontrolTarihi,SiraNo,
        Aciklama,Aktif,OlusturmaTarihi,GuncellemeTarihi FROM OdevUygulamaKontrol
      LIMIT 1
    ''');
    final sonucFarki = await txn.rawQuery('''
      SELECT OdevKontrolId,UygulamaId,OdevId,OgrenciId,Durum,NotDegeri,
        Aciklama,GuncellemeTarihi,Adet,Yapilan FROM OdevUygulamaSonuc
      EXCEPT SELECT k.EskiOdevKontrolId,k.UygulamaId,s.OdevId,s.OgrenciId,
        s.Durum,s.NotDegeri,s.Aciklama,s.GuncellemeTarihi,s.Adet,s.Yapilan
      FROM OdevUygulamaKontrolSonuc s
      JOIN OdevUygulamaKontrol k ON k.UygulamaKontrolId=s.UygulamaKontrolId
      LIMIT 1
    ''');
    if (kontrolFarki.isNotEmpty ||
        sonucFarki.isNotEmpty ||
        (await txn.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
      throw StateError('Uygulama kontrolü geçişi doğrulanamadı.');
    }

    final sayilar = (await txn.rawQuery('''
      SELECT (SELECT COUNT(*) FROM ($kaynakKontroller)) AS kontroller,
        (SELECT COUNT(*) FROM OdevUygulamaSonuc) AS sonuclar,
        (SELECT COUNT(*) FROM OdevUygulamaKontrol
          WHERE EskiOdevKontrolId IS NOT NULL) AS aktarilanKontroller,
        (SELECT COUNT(*) FROM OdevUygulamaKontrolSonuc s
          JOIN OdevUygulamaKontrol k ON k.UygulamaKontrolId=s.UygulamaKontrolId
          WHERE k.EskiOdevKontrolId IS NOT NULL) AS aktarilanSonuclar,
        (SELECT COUNT(*) FROM OdevKontrol k
          JOIN OdevTanim g ON g.OdevId=k.OdevId
          WHERE g.DersUygulamalari=1 AND NOT EXISTS (
            SELECT 1 FROM OdevUygulamaSonuc s
            WHERE s.OdevKontrolId=k.OdevKontrolId
          )
        ) AS eslesmeyen
    ''')).single;
    if (sayilar['kontroller'] != sayilar['aktarilanKontroller'] ||
        sayilar['sonuclar'] != sayilar['aktarilanSonuclar']) {
      throw StateError('Aktarılan kontrol ve sonuç sayıları eşleşmiyor.');
    }
    return (
      kontroller: sayilar['kontroller'] as int,
      sonuclar: sayilar['sonuclar'] as int,
      eslesmeyenKontroller: sayilar['eslesmeyen'] as int,
    );
  }, exclusive: true);
}
