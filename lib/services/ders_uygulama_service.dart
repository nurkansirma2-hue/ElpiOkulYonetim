part of 'bireysel_odev_kontrol_service.dart';

/// Aynı mod/öğretmen/yıl ve transaction kurallarıyla ortak uygulama işlemleri.
extension DersUygulamaIslemleri on BireyselOdevKontrolService {
  static Future<List<OdevKontrol>> eslesmeyenKontroller(BireyselListeOturumu o,
      int odevId) => BireyselOdevKontrolService._islem('Eski kontroller okunamadı.', o, (db) async {
    await _gorev(db, o, odevId);
    return (await db.rawQuery('''SELECT k.* FROM OdevKontrol k WHERE k.OdevId=?
      AND NOT EXISTS(SELECT 1 FROM OdevUygulamaSonuc s WHERE s.OdevKontrolId=k.OdevKontrolId)
      ORDER BY k.KontrolTarihi DESC,k.SiraNo DESC''', [odevId])).map(OdevKontrol.fromMap).toList();
  });
  static Future<Map<String, Object?>> _uygulama(DatabaseExecutor db,
      BireyselListeOturumu o, int odevId, int uid, {bool yazma = false}) async {
    await _gorev(db, o, odevId, yazma: yazma);
    final rows = await db.query('OdevUygulama',
      where: 'OdevId=? AND UygulamaId=?', whereArgs: [odevId, uid]);
    if (rows.length != 1 || yazma && rows.single['Aktif'] != 1) {
      throw StateError('Uygulama bu ödeve ait değil veya pasif.');
    }
    return rows.single;
  }

  static Future<OdevKontrol> _uygulamaKontrol(DatabaseExecutor db,
      BireyselListeOturumu o, int odevId, int uid, int kid,
      {bool yazma = false}) async {
    await _uygulama(db, o, odevId, uid, yazma: yazma);
    final rows = await db.rawQuery('''SELECT *, UygulamaKontrolId AS OdevKontrolId
      FROM OdevUygulamaKontrol WHERE OdevId=? AND UygulamaId=? AND UygulamaKontrolId=?''',
      [odevId, uid, kid]);
    if (rows.length != 1 || yazma && rows.single['Aktif'] != 1) {
      throw StateError('Kontrol seçili uygulamaya ait değil veya pasif.');
    }
    return OdevKontrol.fromMap(rows.single);
  }

  static Future<List<OdevKontrol>> kontroller(BireyselListeOturumu o,
      int odevId, int uid) => BireyselOdevKontrolService._islem(
      'Uygulama kontrolleri okunamadı.', o, (db) async {
    await _uygulama(db, o, odevId, uid);
    return (await db.rawQuery('''SELECT *, UygulamaKontrolId AS OdevKontrolId
      FROM OdevUygulamaKontrol WHERE OdevId=? AND UygulamaId=?
      ORDER BY KontrolTarihi DESC,SiraNo DESC,UygulamaKontrolId DESC''', [odevId, uid]))
      .map(OdevKontrol.fromMap).toList();
  });

  static Future<int> kontrolOlustur(BireyselListeOturumu o,
      int odevId, int uid, {required DateTime kontrolTarihi, String? aciklama}) =>
      BireyselOdevKontrolService._islem('Uygulama kontrolü oluşturulamadı.', o, (db) async {
    await _uygulama(db, o, odevId, uid, yazma: true);
    final g = await _gorev(db, o, odevId);
    final tarih = odevTarihYaz(kontrolTarihi);
    if (tarih.compareTo(odevTarihYaz(g.baslangicTarihi)) < 0) {
      throw ArgumentError('Kontrol tarihi görev başlangıcından önce olamaz.');
    }
    if ((await db.query('OdevOgrenci', where: 'OdevId=? AND Aktif=1',
        whereArgs: [odevId])).isEmpty) {
      throw StateError('Aktif öğrenci yok.');
    }
    final sira = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT COALESCE(MAX(SiraNo),0)+1 FROM OdevUygulamaKontrol WHERE UygulamaId=?', [uid]))!;
    return db.insert('OdevUygulamaKontrol', {
      'OdevId': odevId, 'UygulamaId': uid, 'SiraNo': sira,
      'KontrolTarihi': tarih, 'Aciklama': BireyselOdevKontrolService._metin(aciklama),
      'OlusturmaTarihi': DateTime.now().toIso8601String(), 'Aktif': 1,
    });
  });

  static Future<void> kontrolSil(BireyselListeOturumu o, int odevId,
      int uid, int kid) => BireyselOdevKontrolService._islem(
      'Uygulama kontrolü silinemedi.', o, (db) async {
    await _uygulamaKontrol(db, o, odevId, uid, kid, yazma: true);
    await db.delete('OdevUygulamaKontrolSonuc', where: 'UygulamaKontrolId=? AND OdevId=?',
      whereArgs: [kid, odevId]);
    await db.delete('OdevUygulamaKontrol', where: 'UygulamaKontrolId=? AND UygulamaId=? AND OdevId=?',
      whereArgs: [kid, uid, odevId]);
  });

  static Future<OdevKontrol> kontrolYenidenAdlandir(BireyselListeOturumu o,
      int odevId, int uid, int kid, String ad) =>
      BireyselOdevKontrolService._islem('Kontrol yeniden adlandırılamadı.', o, (db) async {
    await _uygulamaKontrol(db, o, odevId, uid, kid, yazma: true);
    final metin = ad.trim();
    if (metin.isEmpty || metin.length > 1000) {
      throw ArgumentError('Kontrol adı 1–1000 karakter olmalıdır.');
    }
    await db.update('OdevUygulamaKontrol', {
      'Aciklama': metin, 'GuncellemeTarihi': DateTime.now().toIso8601String(),
    }, where: 'OdevId=? AND UygulamaId=? AND UygulamaKontrolId=?',
      whereArgs: [odevId, uid, kid]);
    return _uygulamaKontrol(db, o, odevId, uid, kid);
  });

  static Future<List<UygulamaSonucu>> uygulamaGecmisi(BireyselListeOturumu o,
      int odevId, {int? uygulamaId, int? ogrenciId, int? kontrolId, bool guncel = false}) =>
      BireyselOdevKontrolService._islem('Uygulama geçmişi okunamadı.', o, (db) async {
    await _gorev(db, o, odevId);
    if (uygulamaId != null) await _uygulama(db, o, odevId, uygulamaId);
    if (kontrolId != null) {
      if (uygulamaId == null) {
        throw ArgumentError('Kontrol için uygulama seçilmelidir.');
      }
      await _uygulamaKontrol(db, o, odevId, uygulamaId, kontrolId);
    }
    final rows = await db.rawQuery('''SELECT s.*,k.UygulamaId,
      k.UygulamaKontrolId AS OdevKontrolId,k.KontrolTarihi FROM OdevUygulamaKontrolSonuc s
      JOIN OdevUygulamaKontrol k ON k.UygulamaKontrolId=s.UygulamaKontrolId AND k.OdevId=s.OdevId
      WHERE s.OdevId=? ${uygulamaId == null ? '' : 'AND k.UygulamaId=?'}
      ${ogrenciId == null ? '' : 'AND s.OgrenciId=?'}
      ${kontrolId == null ? '' : 'AND k.UygulamaKontrolId=?'}
      ${guncel ? 'AND k.Aktif=1' : ''}
      ${guncel && kontrolId == null ? '''AND k.UygulamaKontrolId=(
        SELECT son.UygulamaKontrolId FROM OdevUygulamaKontrol son
        WHERE son.UygulamaId=k.UygulamaId AND son.OdevId=k.OdevId AND son.Aktif=1
        ORDER BY son.KontrolTarihi DESC,son.SiraNo DESC,son.UygulamaKontrolId DESC LIMIT 1)''' : ''}
      ORDER BY k.KontrolTarihi,k.SiraNo,k.UygulamaKontrolId''',
      [odevId, if (uygulamaId != null) uygulamaId,
        if (ogrenciId != null) ogrenciId, if (kontrolId != null) kontrolId]);
    final tum = rows.map(UygulamaSonucu.fromMap).toList();
    return guncel ? {for (final s in tum) (s.ogrenciId,s.uygulamaId):s}.values.toList() : tum;
  });

  static Future<OdevTanim> _gorev(
    DatabaseExecutor db,
    BireyselListeOturumu o,
    int id, {
    bool yazma = false,
  }) async {
    final g = await BireyselOdevKontrolService._gorev(db, o, id, yazma: yazma);
    if (!g.dersUygulamalari) {
      throw StateError('Bu görev Ders Uygulamaları türünde değil.');
    }
    for (final table in ['OdevUygulama', 'OdevUygulamaSonuc']) {
      final columns = await db.rawQuery('PRAGMA table_info($table)');
      if (!columns.any((c) => c['name'] == 'Adet')) {
        await db.execute(
          "ALTER TABLE $table ADD COLUMN Adet INTEGER ${table == 'OdevUygulama' ? 'NOT NULL DEFAULT 1' : ''} CHECK(Adet > 0)",
        );
      }
      if (table == 'OdevUygulamaSonuc' &&
          !columns.any((c) => c['name'] == 'Yapilan')) {
        await db.execute(
          'ALTER TABLE $table ADD COLUMN Yapilan INTEGER CHECK(Yapilan >= 0 AND Yapilan <= Adet)',
        );
      }
    }
    return g;
  }

  static String _ad(String ad) {
    final s = ad.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (s.isEmpty || s.length > 150) {
      throw ArgumentError('Uygulama adı 1–150 karakter olmalıdır.');
    }
    return s;
  }

  static String _anahtar(String ad) =>
      _ad(ad).replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  static Future<int> uygulamaKaydet(
    BireyselListeOturumu o,
    int odevId,
    String ad, {
    int? uygulamaId,
    int adet = 1,
  }) => BireyselOdevKontrolService._islem('Uygulama kaydedilemedi.', o, (
    db,
  ) async {
    await _gorev(db, o, odevId, yazma: true);
    final adMetni = _ad(ad), anahtar = _anahtar(ad);
    final tekrar = await db.query(
      'OdevUygulama',
      where: 'OdevId=? AND AdAnahtari=?',
      whereArgs: [odevId, anahtar],
    );
    if (tekrar.any((r) => r['UygulamaId'] != uygulamaId)) {
      throw StateError('Bu uygulama zaten var; pasifse yeniden etkinleştirin.');
    }
    if (uygulamaId != null) {
      if (await db.update(
            'OdevUygulama',
            {'Ad': adMetni, 'AdAnahtari': anahtar},
            where: 'OdevId=? AND UygulamaId=?',
            whereArgs: [odevId, uygulamaId],
          ) !=
          1) {
        throw StateError('Uygulama bu ödeve ait değil.');
      }
      return uygulamaId;
    }
    _adetDogrula(adet);
    final sira = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COALESCE(MAX(Sira),0)+1 FROM OdevUygulama WHERE OdevId=?',
        [odevId],
      ),
    )!;
    return db.insert('OdevUygulama', {
      'OdevId': odevId,
      'Ad': adMetni,
      'AdAnahtari': anahtar,
      'Sira': sira,
      'Adet': adet,
    });
  });

  static void _adetDogrula(int adet) {
    if (adet < 1 || adet > 10000) {
      throw ArgumentError('Örnek sayısı 1–10000 arasında olmalıdır.');
    }
  }

  static Future<void> adetKaydet(
    BireyselListeOturumu o,
    int odevId,
    int id,
    int adet,
  ) => BireyselOdevKontrolService._islem('Adet kaydedilemedi.', o, (db) async {
    await _gorev(db, o, odevId, yazma: true);
    _adetDogrula(adet);
    if (await db.update(
          'OdevUygulama',
          {'Adet': adet},
          where: 'OdevId=? AND UygulamaId=? AND Aktif=1',
          whereArgs: [odevId, id],
        ) !=
        1) {
      throw StateError('Aktif uygulama bulunamadı.');
    }
  });

  /// Geçmiş sonuçlar silinmez. UI, pasifleştirme öncesinde kullanıcıyı bilgilendirir.
  static Future<void> uygulamaAktifligi(
    BireyselListeOturumu o,
    int odevId,
    int uygulamaId,
    bool aktif,
  ) => BireyselOdevKontrolService._islem(
    'Uygulama durumu değiştirilemedi.',
    o,
    (db) async {
      await _gorev(db, o, odevId, yazma: true);
      if (await db.update(
            'OdevUygulama',
            {'Aktif': aktif ? 1 : 0},
            where: 'OdevId=? AND UygulamaId=?',
            whereArgs: [odevId, uygulamaId],
          ) !=
          1) {
        throw StateError('Uygulama bulunamadı.');
      }
    },
  );

  /// Puanı boş olsa da öğrenciye ait hiçbir değerlendirme kaydı silinmez.
  static Future<void> uygulamaSil(
    BireyselListeOturumu o,
    int odevId,
    int uygulamaId,
  ) => BireyselOdevKontrolService._islem('Uygulama silinemedi.', o, (
    db,
  ) async {
    await _gorev(db, o, odevId, yazma: true);
    final sonuclar = await db.query(
      'OdevUygulamaSonuc',
      columns: ['UygulamaId'],
      where: 'OdevId=? AND UygulamaId=?',
      whereArgs: [odevId, uygulamaId],
      limit: 1,
    );
    if (sonuclar.isNotEmpty) {
      throw StateError(
        'Öğrenci puanı veya değerlendirme kaydı bulunan uygulama silinemez. '
        'Kayıtları korumak için uygulamayı pasifleştirin.',
      );
    }
    if ((await db.query('OdevUygulamaKontrol', where: 'OdevId=? AND UygulamaId=?',
        whereArgs: [odevId, uygulamaId], limit: 1)).isNotEmpty) {
      throw StateError('Kontrolü bulunan uygulama silinemez; pasifleştirin.');
    }
    if (await db.delete(
          'OdevUygulama',
          where: 'OdevId=? AND UygulamaId=?',
          whereArgs: [odevId, uygulamaId],
        ) !=
        1) {
      throw StateError('Uygulama bu ödeve ait değil veya bulunamadı.');
    }
  });

  static Future<List<DersUygulamasi>> uygulamalar(
    BireyselListeOturumu o,
    int odevId,
  ) => BireyselOdevKontrolService._islem('Uygulamalar okunamadı.', o, (
    db,
  ) async {
    await _gorev(db, o, odevId);
    return (await db.query(
      'OdevUygulama',
      where: 'OdevId=?',
      whereArgs: [odevId],
      orderBy: 'Sira',
    )).map(DersUygulamasi.fromMap).toList();
  });

  static Future<void> uygulamaSonuclariniKaydet(
    BireyselListeOturumu o,
    int odevId,
    int uygulamaId,
    int kontrolId,
    List<UygulamaSonucGirdisi> girdiler,
  ) {
    final kayitlar = List<UygulamaSonucGirdisi>.of(girdiler);
    return BireyselOdevKontrolService._islem(
      'Uygulama sonuçları kaydedilemedi.',
      o,
      (db) async {
        final k = await _uygulamaKontrol(db, o, odevId, uygulamaId, kontrolId, yazma: true);
        final tekil = <String>{};
        for (final s in kayitlar) {
          if (!tekil.add('${s.ogrenciId}/${s.uygulamaId}')) {
            throw ArgumentError('Aynı öğrenci ve uygulama tekrarlanamaz.');
          }
          final u = await db.query(
            'OdevUygulama',
            where: 'UygulamaId=? AND OdevId=? AND Aktif=1',
            whereArgs: [s.uygulamaId, k.odevId],
          );
          final katilim = await db.query(
            'OdevOgrenci',
            where: 'OdevId=? AND OgrenciId=? AND Aktif=1',
            whereArgs: [k.odevId, s.ogrenciId],
          );
          if (s.uygulamaId != uygulamaId || u.isEmpty || katilim.isEmpty) {
            throw StateError('Sonuç seçili uygulama ve kontrole ait değil.');
          }
          final n = s.notDegeri ?? OdevKontrolSonuc.hizliNot(s.durum);
          if (s.durum == OdevKontrolDurumu.manuel &&
                  (n == null || n < 0 || n > 10) ||
              s.durum.bekliyor && n != null ||
              n != null && (n < 0 || n > 10)) {
            throw ArgumentError('Geçersiz uygulama puanı.');
          }
          // Eski Gelmedi/Mazeretli durumları null puanla aynen korunur.
          if (n != null &&
              s.durum != OdevKontrolDurumu.manuel &&
              n != OdevKontrolSonuc.hizliNot(s.durum)) {
            throw ArgumentError('Puan ve durum çelişiyor.');
          }
          if ((s.yapilan == null) != (s.adet == null) ||
              s.adet != null &&
                  (s.adet! < 1 || !s.yapilan!.isFinite ||
                      s.yapilan! < 0 || s.yapilan! > s.adet!)) {
            throw ArgumentError(
              'Yapılan sayısı 0 ile adet arasında olmalıdır.',
            );
          }
          final veri = <String, Object?>{
            'Yapilan': s.yapilan,
            'Adet': s.adet,
            'OdevId': k.odevId,
            'UygulamaKontrolId': kontrolId,
            'OgrenciId': s.ogrenciId,
            'Durum': s.durum.kayitDegeri,
            'NotDegeri': n,
            'Aciklama': BireyselOdevKontrolService._metin(s.aciklama),
            'GuncellemeTarihi': DateTime.now().toIso8601String(),
          };
          final adet = await db.update(
            'OdevUygulamaKontrolSonuc',
            veri,
            where: 'UygulamaKontrolId=? AND OgrenciId=?',
            whereArgs: [kontrolId, s.ogrenciId],
          );
          if (adet == 0) await db.insert('OdevUygulamaKontrolSonuc', veri);
        }
      },
    );
  }

  static Future<void> sonuclariKaydet(
    BireyselListeOturumu o,
    int kontrolId,
    List<UygulamaSonucGirdisi> girdiler,
  ) {
    final kayitlar = List<UygulamaSonucGirdisi>.of(girdiler);
    return BireyselOdevKontrolService._islem(
      'Uygulama sonuçları kaydedilemedi.',
      o,
      (db) async {
        final k = await BireyselOdevKontrolService._kontrol(
          db,
          o,
          kontrolId,
          yazma: true,
        );
        await _gorev(db, o, k.odevId, yazma: true);
        final tekil = <String>{};
        for (final s in kayitlar) {
          if (!tekil.add('${s.ogrenciId}/${s.uygulamaId}')) {
            throw ArgumentError('Aynı öğrenci ve uygulama tekrarlanamaz.');
          }
          final u = await db.query(
            'OdevUygulama',
            where: 'UygulamaId=? AND OdevId=? AND Aktif=1',
            whereArgs: [s.uygulamaId, k.odevId],
          );
          final katilim = await db.query(
            'OdevOgrenci',
            where: 'OdevId=? AND OgrenciId=? AND Aktif=1',
            whereArgs: [k.odevId, s.ogrenciId],
          );
          final kontrolKatilimi = await db.query(
            'OdevKontrolSonuc',
            where: 'OdevKontrolId=? AND OgrenciId=?',
            whereArgs: [kontrolId, s.ogrenciId],
          );
          if (u.isEmpty || katilim.isEmpty || kontrolKatilimi.isEmpty) {
            throw StateError(
              'Uygulama veya öğrenci bu aktif kontrole ait değil.',
            );
          }
          final n = s.notDegeri ?? OdevKontrolSonuc.hizliNot(s.durum);
          if (s.durum == OdevKontrolDurumu.manuel &&
                  (n == null || n < 0 || n > 10) ||
              s.durum.bekliyor && n != null ||
              n != null && (n < 0 || n > 10)) {
            throw ArgumentError('Geçersiz uygulama puanı.');
          }
          // Eski Gelmedi/Mazeretli durumları null puanla aynen korunur.
          if (n != null &&
              s.durum != OdevKontrolDurumu.manuel &&
              n != OdevKontrolSonuc.hizliNot(s.durum)) {
            throw ArgumentError('Puan ve durum çelişiyor.');
          }
          if ((s.yapilan == null) != (s.adet == null) ||
              s.adet != null &&
                  (s.adet! < 1 || !s.yapilan!.isFinite ||
                      s.yapilan! < 0 || s.yapilan! > s.adet!)) {
            throw ArgumentError(
              'Yapılan sayısı 0 ile adet arasında olmalıdır.',
            );
          }
          final veri = <String, Object?>{
            'Yapilan': s.yapilan,
            'Adet': s.adet,
            'OdevId': k.odevId,
            'UygulamaId': s.uygulamaId,
            'OdevKontrolId': kontrolId,
            'OgrenciId': s.ogrenciId,
            'Durum': s.durum.kayitDegeri,
            'NotDegeri': n,
            'Aciklama': BireyselOdevKontrolService._metin(s.aciklama),
            'GuncellemeTarihi': DateTime.now().toIso8601String(),
          };
          final adet = await db.update(
            'OdevUygulamaSonuc',
            veri,
            where: 'OdevKontrolId=? AND OgrenciId=? AND UygulamaId=?',
            whereArgs: [kontrolId, s.ogrenciId, s.uygulamaId],
          );
          if (adet == 0) await db.insert('OdevUygulamaSonuc', veri);
        }
      },
    );
  }

  static Future<List<UygulamaSonucu>> gecmis(
    BireyselListeOturumu o,
    int odevId, {
    int? ogrenciId,
    int? kontrolId,
    bool guncel = false,
  }) => BireyselOdevKontrolService._islem('Uygulama geçmişi okunamadı.', o, (
    db,
  ) async {
    await _gorev(db, o, odevId);
    OdevKontrol? sinir;
    if (kontrolId != null) {
      sinir = await BireyselOdevKontrolService._kontrol(db, o, kontrolId);
      if (sinir.odevId != odevId) {
        throw StateError('Kontrol bu ödeve ait değil.');
      }
    }
    final rows = await db.rawQuery(
      '''SELECT s.*,k.KontrolTarihi,k.SiraNo FROM OdevUygulamaSonuc s
        JOIN OdevKontrol k ON k.OdevKontrolId=s.OdevKontrolId AND k.OdevId=s.OdevId
        WHERE s.OdevId=? ${ogrenciId == null ? '' : 'AND s.OgrenciId=?'}
        ${guncel ? 'AND k.Aktif=1' : ''}
        ORDER BY k.KontrolTarihi,k.SiraNo,k.OdevKontrolId''',
      [odevId, if (ogrenciId != null) ogrenciId],
    );
    final son = <String, UygulamaSonucu>{}, tum = <UygulamaSonucu>[];
    for (final r in rows) {
      if (sinir != null) {
        final fark = (r['KontrolTarihi'] as String).compareTo(
          odevTarihYaz(sinir.kontrolTarihi),
        );
        if (fark > 0 || fark == 0 && (r['SiraNo'] as int) > sinir.siraNo) {
          continue;
        }
      }
      final s = UygulamaSonucu.fromMap(r);
      tum.add(s);
      son['${s.ogrenciId}/${s.uygulamaId}'] = s;
    }
    return guncel ? son.values.toList() : tum;
  });
}
