import 'dart:io';

import 'package:sqflite/sqflite.dart';

/// Sadece uygulamanın SQLite yükseltmesinden önce kullanılır.
class SqliteGecisYedegi {
  static const _ek = 'elpi_gecis_yedegi';

  static Future<void> olustur(
    Database kaynak,
    String hedef, {
    Future<Database> Function(String)? yedegiAc,
  }) async {
    final sonuc = File(hedef);
    if (await sonuc.exists()) {
      throw StateError('Geçiş yedeği zaten var.');
    }
    final gecici = await sonuc.parent.createTemp('.gecis-yedegi-');
    final dosya = '${gecici.path}/kopya.db';
    var ayrildi = true;
    try {
      final surum =
          (await kaynak.rawQuery(
                'SELECT sqlite_version()',
              )).single.values.single
              as String;
      final bilesenler = surum.split('.').map(int.parse).toList();
      if (bilesenler[0] > 3 || (bilesenler[0] == 3 && bilesenler[1] >= 27)) {
        await kaynak.execute('VACUUM INTO ?', [dosya]);
      } else {
        // Aynı SQLite bağlantısında tutarlı kopya; aktif DB/WAL dosyası okunmaz.
        await kaynak.execute('ATTACH DATABASE ? AS $_ek', [dosya]);
        ayrildi = false;
        try {
          await kaynak.transaction(_eskiMotorKopyasi, exclusive: true);
        } finally {
          await kaynak.execute('DETACH DATABASE $_ek');
          ayrildi = true;
        }
      }
      final yedek =
          await (yedegiAc?.call(dosya) ??
              openDatabase(dosya, readOnly: true, singleInstance: false));
      try {
        if ((await yedek.rawQuery(
                  'PRAGMA integrity_check',
                )).single.values.single !=
                'ok' ||
            (await yedek.rawQuery('PRAGMA foreign_key_check')).isNotEmpty ||
            await _deger(kaynak, 'PRAGMA user_version') !=
                await _deger(yedek, 'PRAGMA user_version') ||
            await _deger(kaynak, 'PRAGMA application_id') !=
                await _deger(yedek, 'PRAGMA application_id')) {
          throw StateError('SQLite geçiş yedeği doğrulanamadı.');
        }
        final kaynakSemasi = await _sema(kaynak, 'main');
        final yedekSemasi = await _sema(yedek, 'main');
        if (kaynakSemasi.length != yedekSemasi.length) {
          throw StateError('Geçiş yedeğinin şema envanteri eşleşmiyor.');
        }
        for (var i = 0; i < kaynakSemasi.length; i++) {
          final nesne = kaynakSemasi[i];
          if (nesne['name'] != yedekSemasi[i]['name'] ||
              nesne['type'] != yedekSemasi[i]['type']) {
            throw StateError('Geçiş yedeğinin şema envanteri eşleşmiyor.');
          }
          if (nesne['type'] == 'table') {
            final ad = _ad(nesne['name'] as String);
            final sql = 'SELECT COUNT(*) FROM main.$ad';
            if (await _deger(kaynak, sql) != await _deger(yedek, sql)) {
              throw StateError('Geçiş yedeğinin kayıt sayıları eşleşmiyor.');
            }
          }
        }
      } finally {
        await yedek.close();
      }
      if (await sonuc.exists()) {
        throw StateError('Geçiş yedeği zaten var.');
      }
      await File(dosya).rename(sonuc.path);
    } finally {
      // Bağlı SQLite dosyasını silmek güvenli değildir. DETACH başarısızsa
      // açılış durur; bağlantıyı çağıran kod kapatır ve sonuç DB yayımlanmaz.
      if (ayrildi) await gecici.delete(recursive: true);
    }
  }

  static Future<void> _eskiMotorKopyasi(Transaction tx) async {
    await tx.execute('PRAGMA defer_foreign_keys = ON');
    final nesneler = await _sema(tx, 'main');
    final kaynakSurumu = await _deger(tx, 'PRAGMA main.user_version');
    final uygulamaId = await _deger(tx, 'PRAGMA main.application_id');
    await tx.execute('PRAGMA $_ek.user_version = $kaynakSurumu');
    await tx.execute('PRAGMA $_ek.application_id = $uygulamaId');

    for (final nesne in nesneler) {
      if (nesne['type'] == 'table' && nesne['name'] == 'sqlite_sequence') {
        continue;
      }
      if (nesne['type'] == 'table' || nesne['type'] == 'index') {
        await tx.execute(_sql(nesne));
      }
    }
    for (final nesne in nesneler.where((n) => n['type'] == 'table')) {
      final ad = _ad(nesne['name'] as String);
      if (nesne['name'] == 'sqlite_sequence') {
        await tx.execute('DELETE FROM $_ek.$ad');
      }
      final bilgiler = await tx.rawQuery('PRAGMA main.table_info($ad)');
      final alanlar = bilgiler.map((r) => r['name'] as String).toList();
      final pk = await tx.rawQuery('PRAGMA main.index_list($ad)');
      final rowidVar = !RegExp(
        r'\bWITHOUT\s+ROWID\s*$',
        caseSensitive: false,
      ).hasMatch((nesne['sql'] as String).trim());
      final idTakmaAdi =
          !pk.any((r) => r['origin'] == 'pk') &&
          bilgiler.any((r) => r['pk'] == 1 && r['type'] == 'INTEGER');
      if (rowidVar && !idTakmaAdi) {
        final adlar = alanlar.map((s) => s.toLowerCase()).toSet();
        final rowid = [
          'rowid',
          '_rowid_',
          'oid',
        ].where((s) => !adlar.contains(s)).firstOrNull;
        if (rowid == null) {
          throw StateError('Satır kimliği güvenle kopyalanamadı.');
        }
        alanlar.insert(0, rowid);
      }
      final liste = alanlar.map(_ad).join(', ');
      await tx.execute(
        'INSERT INTO $_ek.$ad ($liste) SELECT $liste FROM main.$ad',
      );
    }
    for (final nesne in nesneler) {
      if (nesne['type'] == 'view' || nesne['type'] == 'trigger') {
        await tx.execute(_sql(nesne));
      }
    }
    if ((await tx.rawQuery('PRAGMA $_ek.foreign_key_check')).isNotEmpty) {
      throw StateError('Geçiş yedeğinde kopuk veri ilişkisi var.');
    }
  }

  static Future<int> _deger(DatabaseExecutor db, String sql) async =>
      (await db.rawQuery(sql)).single.values.single as int;

  static Future<List<Map<String, Object?>>> _sema(
    DatabaseExecutor db,
    String sema,
  ) => db.rawQuery('''
    SELECT type, name, sql FROM $sema.sqlite_master
    WHERE sql IS NOT NULL
    ORDER BY CASE type WHEN 'table' THEN 0 WHEN 'index' THEN 1
                       WHEN 'view' THEN 2 ELSE 3 END,
             name
  ''');

  static String _ad(String ad) => '"${ad.replaceAll('"', '""')}"';

  static String _sql(Map<String, Object?> nesne) {
    final ad = nesne['name'] as String, sql = nesne['sql'] as String;
    final eslesme = RegExp(
      r'''^(CREATE\s+(?:UNIQUE\s+)?(?:TABLE|INDEX|VIEW|TRIGGER)\s+)(?:"(?:""|[^"])*"|`[^`]+`|\[[^\]]+\]|'[^']+'|[^\s(]+)(?=\s|\()''',
      caseSensitive: false,
    ).firstMatch(sql);
    if (eslesme == null || ad.startsWith('sqlite_')) {
      throw StateError('Geçiş yedeğinde tanınmayan SQLite şema öğesi: $ad');
    }
    return '${eslesme[1]}$_ek.${_ad(ad)}${sql.substring(eslesme.end)}';
  }
}
