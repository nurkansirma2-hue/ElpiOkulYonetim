import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:elpi_okul_yonetim/database/ders_programi_surumu.dart';
import 'support/windows_memory_database.dart';

class ProgramDb implements DatabaseExecutor {
  final versions = <Map<String, Object?>>[];
  final calendar = <Map<String, Object?>>[];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async => calendar;
  @override
  Future<List<Map<String, Object?>>> query(String table, {bool? distinct, List<String>? columns,
    String? where, List<Object?>? whereArgs, String? groupBy, String? having,
    String? orderBy, int? limit, int? offset}) async => versions.where((v) =>
      v['OgretmenProfilId'] == whereArgs![0] && v['EgitimOgretimYili'] == whereArgs[1] && v['Aktif'] == 1).toList();
  @override
  Future<int> update(String table, Map<String, Object?> values, {String? where,
    List<Object?>? whereArgs, ConflictAlgorithm? conflictAlgorithm}) async {
    versions.singleWhere((v) => v['ProgramSurumId'] == whereArgs!.single).addAll(values);
    return 1;
  }
  @override
  Future<int> insert(String table, Map<String, Object?> values, {String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm}) async {
    final id = versions.length + 1;
    versions.add({...values, 'ProgramSurumId': id});
    return id;
  }
}

void main() {
  test('Pazartesi başlangıcı önceki cuma günü kapatır; tatil varsa geri gider', () async {
    final db = ProgramDb();
    expect(await DersProgramiSurumu.oncekiDersGunu(db, 1, '2026/2027', DateTime(2026,10,5)), DateTime(2026,10,2));
    db.calendar.add({'BaslangicTarihi':'2026-10-02', 'BitisTarihi':'2026-10-02', 'CalismaVarMi':0});
    expect(await DersProgramiSurumu.oncekiDersGunu(db, 1, '2026/2027', DateTime(2026,10,5)), DateTime(2026,10,1));
  });
  test('Yeni sürüm eskiyi kapatır, aynı tarih tekrarında çoğaltmaz, geçmiş yükleme reddedilir', () async {
    final db = ProgramDb();
    await DersProgramiSurumu.yeniSurum(db, 1, '2026/2027', DateTime(2026,9,14), 'now');
    await DersProgramiSurumu.yeniSurum(db, 1, '2026/2027', DateTime(2026,10,5), 'now');
    expect(db.versions.first['BitisTarihi'], '2026-10-02');
    expect(db.versions.last['BitisTarihi'], isNull);
    await DersProgramiSurumu.yeniSurum(db, 1, '2026/2027', DateTime(2026,10,5), 'now');
    expect(db.versions[1]['Aktif'], 0);
    expect(db.versions.last['Aktif'], 1);
    expect(() => DersProgramiSurumu.yeniSurum(db, 1, '2026/2027', DateTime(2026,9,21), 'now'), throwsStateError);
  });
  test('Başlangıcı bilinmeyen eski program korunur; başka yıl ve profil etkilenmez', () async {
    final db = ProgramDb();
    await db.insert('DersProgramiSurum', {'OgretmenProfilId':1, 'EgitimOgretimYili':'2026/2027', 'BaslangicTarihi':null, 'BitisTarihi':null, 'Aktif':1});
    await db.insert('DersProgramiSurum', {'OgretmenProfilId':2, 'EgitimOgretimYili':'2026/2027', 'BitisTarihi':null, 'Aktif':1});
    await DersProgramiSurumu.yeniSurum(db, 1, '2026/2027', DateTime(2026,10,5), 'now');
    expect(db.versions.first['BaslangicTarihi'], isNull);
    expect(db.versions.first['BitisTarihi'], '2026-10-02');
    expect(db.versions[1]['BitisTarihi'], isNull);
  });
  test('Kapsam hafta sonu ve geçmiş yılda korunur; günün dersleri değişmez', () async {
    final db = WindowsMemoryDatabase();
    addTearDown(db.close);
    await db.execute('CREATE TABLE OgretmenProfil (OgretmenProfilId INTEGER PRIMARY KEY, EgitimOgretimYili TEXT, Aktif INTEGER)');
    await db.execute("INSERT INTO OgretmenProfil VALUES (1, '2026-2027', 1)");
    await db.execute('CREATE TABLE DersProgramiSurum (ProgramSurumId INTEGER PRIMARY KEY, OgretmenProfilId INTEGER, EgitimOgretimYili TEXT, BaslangicTarihi TEXT, BitisTarihi TEXT, Aktif INTEGER)');
    await db.execute('CREATE TABLE DersProgrami (Id INTEGER PRIMARY KEY, ProgramSurumId INTEGER, OgretmenProfilId INTEGER, EgitimOgretimYili TEXT, Aktif INTEGER)');
    for (final veri in [
      [1, 1, '2026-2027', '2026-09-10', '2026-10-01', 1],
      [2, 1, '2026-2027', '2026-10-05', null, 1],
      [3, 1, '2025-2026', '2025-09-08', '2026-06-19', 1],
      [4, 2, '2026-2027', '2026-10-02', null, 1],
      [5, 1, '2026-2027', '2026-10-04', null, 0],
      [6, 1, '2027-2028', '2027-09-06', null, 1],
    ]) {
      await db.execute('INSERT INTO DersProgramiSurum VALUES (?,?,?,?,?,?)', veri);
      await db.execute('INSERT INTO DersProgrami VALUES (?,?,?,?,1)', [veri[0], veri[0], veri[1], veri[2]]);
    }

    Future<List<int>> kapsam(DateTime t, [String yil = '2026-2027']) async =>
        (await db.rawQuery('SELECT Id FROM ${DersProgramiSurumu.kapsamSql(t)} dp '
            'WHERE dp.OgretmenProfilId=? AND dp.EgitimOgretimYili=?', [1, yil]))
          .map((r) => r['Id'] as int).toList();

    for (final gun in [1, 2, 3, 4]) {
      expect(await kapsam(DateTime(2026, 10, gun)), [1]);
    }
    expect(await kapsam(DateTime(2026, 10, 5)), [2]);
    expect(await kapsam(DateTime(2026, 10, 3), '2025-2026'), [3]);
    expect(await kapsam(DateTime(2026, 10, 3), '2027-2028'), isEmpty);
    final takvimBos = await db.rawQuery(
      'SELECT dp.Id FROM DersProgrami dp JOIN DersProgramiSurum ps '
      'ON ps.ProgramSurumId=dp.ProgramSurumId WHERE dp.OgretmenProfilId=1 '
      'AND dp.EgitimOgretimYili=? AND ps.Aktif=1 AND ps.BaslangicTarihi<=? '
      'AND (ps.BitisTarihi IS NULL OR ps.BitisTarihi>=?)',
      ['2026-2027', '2026-10-03', '2026-10-03'],
    );
    expect(takvimBos, isEmpty);
  });

}
