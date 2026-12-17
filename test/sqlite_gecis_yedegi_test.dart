import 'dart:io';
import 'dart:typed_data';

import 'package:elpi_okul_yonetim/database/local_database.dart';
import 'package:elpi_okul_yonetim/database/sqlite_gecis_yedegi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'support/windows_memory_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final kip in ['DELETE', 'WAL']) {
    test('$kip günlük kipinde geri dönüş kopyası doğrulanır', () async {
      final alan = await Directory.systemTemp.createTemp('gecis_yedegi_');
      addTearDown(() => alan.delete(recursive: true));
      final kaynak = WindowsMemoryDatabase(dosyaYolu: '${alan.path}/kaynak.db');
      addTearDown(kaynak.close);
      await kaynak.rawQuery('PRAGMA journal_mode = $kip');
      await kaynak.execute('PRAGMA user_version = 31');
      await kaynak.execute('PRAGMA application_id = 101');
      await kaynak.execute('PRAGMA foreign_keys = ON');
      await kaynak.execute(
        'CREATE TABLE Ana (Id INTEGER PRIMARY KEY AUTOINCREMENT, Veri BLOB)',
      );
      await kaynak.execute(
        'CREATE TABLE "Alt Tablo" (AnaId INTEGER REFERENCES Ana(Id), Ad TEXT)',
      );
      await kaynak.execute('CREATE UNIQUE INDEX Alt_Ad ON "Alt Tablo"(Ad)');
      await kaynak.execute('CREATE VIEW Ozet AS SELECT Ad FROM "Alt Tablo"');
      await kaynak.execute('''
        CREATE TRIGGER Alt_Kural BEFORE INSERT ON "Alt Tablo"
        WHEN NEW.Ad = 'yasak'
        BEGIN SELECT RAISE(ABORT, 'Geçersiz ad'); END
      ''');
      await kaynak.execute(
        'CREATE TABLE Sabit (K TEXT PRIMARY KEY) WITHOUT ROWID',
      );
      final veri = Uint8List.fromList([0, 1, 127, 255]);
      await kaynak.execute('INSERT INTO Ana (Id, Veri) VALUES (4, ?)', [veri]);
      await kaynak.execute('INSERT INTO Ana (Id) VALUES (91)');
      await kaynak.execute('DELETE FROM Ana WHERE Id = 91');
      await kaynak.execute(
        'INSERT INTO "Alt Tablo" (rowid, AnaId, Ad) VALUES (17, 4, ?)',
        ['deneme'],
      );
      await kaynak.execute("INSERT INTO Sabit VALUES ('kayıt')");

      final yol = '${alan.path}/geri-donus.db';
      await SqliteGecisYedegi.olustur(
        kaynak,
        yol,
        yedegiAc: (p) async => WindowsMemoryDatabase(dosyaYolu: p),
      );
      final sonuc = WindowsMemoryDatabase(dosyaYolu: yol);
      try {
        expect(await sonuc.getVersion(), 31);
        expect(
          (await sonuc.rawQuery('PRAGMA application_id')).single.values.single,
          101,
        );
        expect(
          (await sonuc.rawQuery('SELECT Veri FROM Ana')).single['Veri'],
          veri,
        );
        expect(
          (await sonuc.rawQuery('SELECT Ad FROM Ozet')).single['Ad'],
          'deneme',
        );
        expect(
          (await sonuc.rawQuery('SELECT K FROM Sabit')).single['K'],
          'kayıt',
        );
        expect(await sonuc.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        final motorSurumu = (await kaynak.rawQuery(
          'SELECT sqlite_version()',
        )).single.values.single.toString();
        const beklenenMotor = String.fromEnvironment('ELPI_TEST_SQLITE');
        if (beklenenMotor.isNotEmpty) expect(motorSurumu, beklenenMotor);
        final surum = motorSurumu.split('.').map(int.parse).toList();
        if (surum[0] == 3 && surum[1] < 27) {
          expect(
            (await sonuc.rawQuery(
              'SELECT rowid FROM "Alt Tablo"',
            )).single.values.single,
            17,
          );
        }
        await expectLater(
          sonuc.execute("INSERT INTO \"Alt Tablo\" VALUES (4,'yasak')"),
          throwsA(anything),
        );
        await sonuc.execute('INSERT INTO Ana (Veri) VALUES (NULL)');
        expect(
          (await sonuc.rawQuery(
            'SELECT MAX(Id) FROM Ana',
          )).single.values.single,
          92,
        );
      } finally {
        await sonuc.close();
      }
      expect(await kaynak.getVersion(), 31);
      expect(await kaynak.rawQuery('SELECT Id FROM Ana'), [
        {'Id': 4},
      ]);
      expect(
        await alan
            .list()
            .where((f) => f.path.contains('.gecis-yedegi-'))
            .isEmpty,
        isTrue,
      );

      final onceki = await File(yol).readAsBytes();
      await expectLater(
        SqliteGecisYedegi.olustur(kaynak, yol),
        throwsStateError,
      );
      expect(await File(yol).readAsBytes(), onceki);
    });
  }

  test('uygulama şeması ve sentetik öğrenci kaydı kopyalanır', () async {
    final alan = await Directory.systemTemp.createTemp('gecis_yedegi_sema_');
    addTearDown(() => alan.delete(recursive: true));
    databaseFactory = WindowsMemoryFactory();
    final kaynak = await LocalDatabase.instance.database;
    addTearDown(LocalDatabase.instance.close);
    await kaynak.insert('Ogrenci', {
      'OkulNo': '123',
      'Ad': 'Sentetik',
      'Soyad': 'Test',
      'OlusturmaTarihi': 'test',
    });
    final yol = '${alan.path}/geri-donus.db';
    await SqliteGecisYedegi.olustur(
      kaynak,
      yol,
      yedegiAc: (p) async => WindowsMemoryDatabase(dosyaYolu: p),
    );
    final sonuc = WindowsMemoryDatabase(dosyaYolu: yol);
    try {
      expect(
        await sonuc.rawQuery('PRAGMA user_version'),
        await kaynak.rawQuery('PRAGMA user_version'),
      );
      expect(await sonuc.query('Ogrenci'), await kaynak.query('Ogrenci'));
      expect(await sonuc.query('GecerliDersProgrami'), isEmpty);
      expect(await sonuc.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      await sonuc.close();
    }
  });

  test('doğrulanamayan kopya yayımlanmaz ve kaynak korunur', () async {
    final alan = await Directory.systemTemp.createTemp('gecis_yedegi_hata_');
    addTearDown(() => alan.delete(recursive: true));
    final kaynak = WindowsMemoryDatabase(dosyaYolu: '${alan.path}/kaynak.db');
    addTearDown(kaynak.close);
    await kaynak.execute('PRAGMA user_version = 28');
    await kaynak.execute('CREATE TABLE Ana (Id INTEGER PRIMARY KEY)');
    await kaynak.execute('CREATE TABLE Alt (Id INTEGER REFERENCES Ana(Id))');
    await kaynak.execute('INSERT INTO Alt VALUES (9)');
    final yol = '${alan.path}/geri-donus.db';
    await expectLater(
      SqliteGecisYedegi.olustur(
        kaynak,
        yol,
        yedegiAc: (p) async => WindowsMemoryDatabase(dosyaYolu: p),
      ),
      throwsA(anything),
    );
    expect(await File(yol).exists(), isFalse);
    expect(await kaynak.getVersion(), 28);
    expect(await kaynak.rawQuery('SELECT Id FROM Alt'), [
      {'Id': 9},
    ]);
    expect(
      await alan.list().where((f) => f.path.contains('.gecis-yedegi-')).isEmpty,
      isTrue,
    );
  });
}
