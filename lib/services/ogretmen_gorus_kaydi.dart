part of 'bireysel_rehberlik_service.dart';

typedef OgrenciGorusu = ({
  int toplantiId,
  String baslik,
  String tarih,
  String yil,
  String sinif,
  String ogretmen,
  String ders,
  String gorus,
});

typedef KayitliGorusToplantisi = ({
  int id,
  String baslik,
  String tarih,
  String yil,
  String sinif,
  List<Map<String, dynamic>> ogrenciler,
  List<Map<String, dynamic>> yanitlar,
});

/// Ayrı tablo gerektirmeyen, toplantı/okul/profil/yıl kapsamlı form kaydı.
extension OgretmenGorusKaydi on BireyselRehberlikService {
  String _gorusAnahtari(
    BireyselRehberlikBaglami b,
    int atama,
    int toplanti, {
    String? yil,
  }) =>
      'ogretmen_gorus_v1:${jsonEncode([b.okulId, b.ogretmenProfilId, yil ?? b.egitimOgretimYili, atama, toplanti])}';

  Future<Map<String, Object?>> _gorusKapsami(
    DatabaseExecutor tx,
    BireyselRehberlikBaglami b,
    int atama,
    int toplanti, {
    required bool yazma,
    required bool hassasOnay,
  }) async {
    final a = await _atama(tx, b, atama, yazma: yazma);
    final k = await tx.query(
      'RehberlikKayit',
      where: 'Id=? AND AtamaId=? AND Tur=?',
      whereArgs: [toplanti, atama, 'Toplanti'],
    );
    if (k.length != 1 || (k.single['Hassas'] == 1 && !hassasOnay)) {
      throw StateError('Toplantıya erişim yok veya hassas kayıt kilitli.');
    }
    final s = await tx.query(
      'SinifSube',
      where: 'SinifSubeId=? AND EgitimOgretimYili=?',
      whereArgs: [a['SinifSubeId'], a['EgitimOgretimYili']],
    );
    if (s.length != 1) throw StateError('Toplantının sınıfı bulunamadı.');
    return {
      ...a,
      'SinifKodu': s.single['SinifKodu'],
      'Baslik': k.single['Baslik'],
    };
  }

  // Desteklenen SQLite sürümlerinde fotoğrafları Dart'a taşımadan oku.
  // JSON işlevleri olmayan eski cihazlarda aynı anahtarları tek tek oku.
  Future<Map<String, Map>> _gecmisFormlari(
    DatabaseExecutor tx,
    List<String> keys,
    int? ogrenciId,
  ) async {
    final formlar = <String, Map>{};
    if (keys.isEmpty) return formlar;
    try {
      for (var i = 0; i < keys.length; i += 200) {
        final grup = keys.sublist(i, min(i + 200, keys.length));
        final rows = await tx.rawQuery(
          '''
          SELECT Anahtar, json_extract(Deger, '\$.yanitlar') AS Yanitlar,
            json_extract(Deger, '\$.yonetim') AS Yonetim,
            (SELECT json_group_array(json_object(
              'id',json_extract(o.value,'\$.id'),
              'no',json_extract(o.value,'\$.no'),
              'ad',json_extract(o.value,'\$.ad')))
             FROM json_each(Deger,'\$.istek.ogrenciler') o) AS Ogrenciler
          FROM UygulamaAyarlari WHERE Anahtar IN (${List.filled(grup.length, '?').join(',')})
            AND json_extract(Deger, '\$.istek.kapsam')=Anahtar
            AND (? IS NULL OR EXISTS (SELECT 1 FROM json_each(Deger,'\$.istek.ogrenciler') o
              WHERE json_extract(o.value,'\$.id')=?))
        ''',
          [...grup, ogrenciId, ogrenciId],
        );
        for (final row in rows) {
          formlar[row['Anahtar'] as String] = {
            'yanitlar': jsonDecode(row['Yanitlar'] as String? ?? '[]'),
            'yonetim': jsonDecode(row['Yonetim'] as String? ?? '{}'),
            'ogrenciler': jsonDecode(row['Ogrenciler'] as String? ?? '[]'),
          };
        }
      }
    } on DatabaseException catch (e) {
      if (!RegExp(
        r'no such (function|table): json_',
        caseSensitive: false,
      ).hasMatch(e.toString())) {
        rethrow;
      }
      for (final key in keys) {
        final rows = await tx.query(
          'UygulamaAyarlari',
          columns: ['Deger'],
          where: 'Anahtar=?',
          whereArgs: [key],
        );
        if (rows.isEmpty) continue;
        final form = jsonDecode(rows.single['Deger'] as String) as Map;
        final istek = form['istek'] as Map;
        if (istek['kapsam'] == key &&
            (ogrenciId == null ||
                (istek['ogrenciler'] as List).any(
                  (o) => o['id'] == ogrenciId,
                ))) {
          formlar[key] = {
            'yanitlar': form['yanitlar'],
            'yonetim': form['yonetim'] ?? {},
            'ogrenciler': [
              for (final o in istek['ogrenciler'] as List)
                {'id': o['id'], 'no': o['no'], 'ad': o['ad']},
            ],
          };
        }
      }
    }
    return formlar;
  }

  /// Raporun rehber öğretmenini yetkili atamadan, müdürü okul ayarından okur.
  Future<({String rehber, String mudur})> ogretmenGorusRaporImzalari(
    BireyselRehberlikBaglami b,
    int atamaId,
  ) async {
    final db = await _db();
    return db.transaction((tx) async {
      final atama = await _atama(tx, b, atamaId);
      var mudur = '';
      // Yönetici için geçmiş yıl kaydı yok; güncel adı geçmişe taşımayın.
      if (atama['EgitimOgretimYili'] == b.egitimOgretimYili) {
        final kayit = await BireyselOkulBilgiService.raporMuduruGetir(
          tx, b.ogretmenProfilId, b.okulAdi,
        );
        if (kayit.okulId != b.okulId) {
          throw StateError('Okul kimliği değişti. Raporu yeniden açın.');
        }
        mudur = kayit.mudur.trim();
      }
      await _kontrol(tx, b);
      return (rehber: b.ogretmenAdi.trim(), mudur: mudur);
    });
  }

  /// Kapanmış toplantılar yeniden açılsa da rapor geçmişinde kalır.
  /// Yalnız yerel kayıtlar okunur; fotoğraflar rapor listesine taşınmaz.
  Future<List<KayitliGorusToplantisi>> ogretmenGorusRaporToplantilari(
    BireyselRehberlikBaglami b,
    int atama, {
    bool hassasOnay = false,
  }) async {
    final db = await _db();
    return db.transaction((tx) async {
      final a = await _atama(tx, b, atama);
      final toplantilar = await tx.rawQuery(
        '''
        SELECT k.Id,k.AtamaId,k.Baslik,k.Tarih,a.EgitimOgretimYili,s.SinifKodu
        FROM RehberlikKayit k
        JOIN RehberlikAtama a ON a.RehberlikAtamaId=k.AtamaId
        JOIN SinifSube s ON s.SinifSubeId=a.SinifSubeId
          AND s.EgitimOgretimYili=a.EgitimOgretimYili
        WHERE k.Tur='Toplanti' AND a.OkulId=? AND a.OgretmenProfilId=?
          AND a.SinifSubeId=? AND a.EgitimOgretimYili=?
          AND (k.Hassas=0 OR ?=1)
        ORDER BY k.Tarih DESC,k.Id DESC
      ''',
        [
          b.okulId,
          b.ogretmenProfilId,
          a['SinifSubeId'],
          a['EgitimOgretimYili'],
          hassasOnay ? 1 : 0,
        ],
      );
      final keys = {
        for (final k in toplantilar)
          k['Id']: _gorusAnahtari(
            b,
            k['AtamaId'] as int,
            k['Id'] as int,
            yil: k['EgitimOgretimYili'] as String,
          ),
      };
      final formlar = await _gecmisFormlari(tx, keys.values.toList(), null);
      final sonuc = <KayitliGorusToplantisi>[];
      for (final k in toplantilar) {
        final form = formlar[keys[k['Id']]];
        if (form == null) continue;
        final yonetim = form['yonetim'] as Map;
        if (yonetim['acik'] != false && yonetim['raporHazir'] != true) continue;
        sonuc.add((
          id: k['Id'] as int,
          baslik: k['Baslik'] as String,
          tarih: k['Tarih'] as String? ?? '',
          yil: k['EgitimOgretimYili'] as String,
          sinif: k['SinifKodu'] as String,
          ogrenciler: List.unmodifiable(
            (form['ogrenciler'] as List).map(
              (o) => Map<String, dynamic>.unmodifiable(
                Map<String, dynamic>.from(o as Map),
              ),
            ),
          ),
          yanitlar: List.unmodifiable(
            (form['yanitlar'] as List? ?? []).map(
              (y) => Map<String, dynamic>.from(y as Map),
            ),
          ),
        ));
      }
      await _kontrol(tx, b);
      return sonuc;
    });
  }

  Future<List<OgrenciGorusu>> ogrenciGorusGecmisi(
    BireyselRehberlikBaglami b,
    int atama,
    int ogrenciId, {
    bool hassasOnay = false,
  }) => _gorusGecmisi(b, atama, ogrenciId, hassasOnay);

  Future<List<OgrenciGorusu>> sinifGorusGecmisi(
    BireyselRehberlikBaglami b,
    int atama, {
    bool hassasOnay = false,
  }) => _gorusGecmisi(b, atama, null, hassasOnay);

  Future<List<OgrenciGorusu>> _gorusGecmisi(
    BireyselRehberlikBaglami b,
    int atama,
    int? ogrenciId,
    bool hassasOnay,
  ) async {
    final db = await _db();
    return db.transaction((tx) async {
      final a = await _atama(tx, b, atama);
      if (ogrenciId != null) await _ogrenciKontrol(tx, a, ogrenciId);
      // Aynı adlı başka bir şubenin veya başka bir yılın görüşlerini karıştırma.
      final kapsam = ogrenciId == null
          ? 'a.SinifSubeId=? AND a.EgitimOgretimYili=?'
          : '''EXISTS (SELECT 1 FROM OgrenciSinifKayit o
            WHERE o.OgrenciId=? AND o.SinifSubeId=a.SinifSubeId
              AND o.EgitimOgretimYili=a.EgitimOgretimYili)''';
      final toplantilar = await tx.rawQuery(
        '''
        SELECT k.Id,k.AtamaId,k.Baslik,k.Tarih,a.EgitimOgretimYili,s.SinifKodu
        FROM RehberlikKayit k
        JOIN RehberlikAtama a ON a.RehberlikAtamaId=k.AtamaId
        JOIN SinifSube s ON s.SinifSubeId=a.SinifSubeId
          AND s.EgitimOgretimYili=a.EgitimOgretimYili
        WHERE k.Tur='Toplanti' AND a.OkulId=? AND a.OgretmenProfilId=?
          AND (k.Hassas=0 OR ?=1)
          AND $kapsam
        ORDER BY a.EgitimOgretimYili DESC,k.Tarih DESC,k.Id DESC
      ''',
        [
          b.okulId,
          b.ogretmenProfilId,
          hassasOnay ? 1 : 0,
          if (ogrenciId == null) ...[
            a['SinifSubeId'],
            a['EgitimOgretimYili'],
          ] else
            ogrenciId,
        ],
      );
      final sonuc = <OgrenciGorusu>[];
      final keys = {
        for (final k in toplantilar)
          k['Id']: _gorusAnahtari(
            b,
            k['AtamaId'] as int,
            k['Id'] as int,
            yil: k['EgitimOgretimYili'] as String,
          ),
      };
      final formlar = await _gecmisFormlari(
        tx,
        keys.values.toList(),
        ogrenciId,
      );
      for (final k in toplantilar) {
        final id = k['Id'] as int;
        final yil = k['EgitimOgretimYili'] as String;
        final form = formlar[keys[id]];
        if (form == null) continue;
        final yanitlar = <String, Map>{
          for (final y in (form['yanitlar'] as List? ?? []).whereType<Map>())
            if (y['responseId'] is String) y['responseId'] as String: y,
        };
        for (final y in yanitlar.values) {
          final metin = ogrenciId == null
              ? y['sinifGorusu']
              : (y['ogrenciler'] as Map?)?['$ogrenciId'];
          if (metin is! String || metin.trim().isEmpty) continue;
          sonuc.add((
            toplantiId: id,
            baslik: k['Baslik'] as String,
            tarih: k['Tarih'] as String? ?? '',
            yil: yil,
            sinif: k['SinifKodu'] as String,
            ogretmen: y['ogretmen'] as String? ?? '',
            ders: y['ders'] as String? ?? '',
            gorus: metin.trim(),
          ));
        }
      }
      await _kontrol(tx, b);
      return sonuc;
    });
  }

  Future<Map<String, Object?>> ogretmenGorusDurumu(
    BireyselRehberlikBaglami b,
    int atama,
    int toplanti, {
    bool yazma = false,
    bool hassasOnay = false,
  }) async {
    final db = await _db();
    return db.transaction((tx) async {
      final kapsam = await _gorusKapsami(
        tx,
        b,
        atama,
        toplanti,
        yazma: yazma,
        hassasOnay: hassasOnay,
      );
      final rows = await tx.query(
        'UygulamaAyarlari',
        where: 'Anahtar=?',
        whereArgs: [
          _gorusAnahtari(
            b,
            atama,
            toplanti,
            yil: kapsam['EgitimOgretimYili'] as String,
          ),
        ],
      );
      await _kontrol(tx, b);
      return {
        ...kapsam,
        'form': rows.isEmpty
            ? null
            : Map<String, dynamic>.from(
                jsonDecode(rows.single['Deger'] as String) as Map,
              ),
      };
    });
  }

  /// İlk istek Google çağrısından önce kaydedilir. Sonraki deneme aynı fotoğraflı
  /// anlık görüntüyü kullanır; token saklanmaz, öğrenci ana kaydı değiştirilmez.
  Future<Map<String, dynamic>> ogretmenGorusIstegiKaydet(
    BireyselRehberlikBaglami b,
    int atama,
    int toplanti, {
    required String hesap,
    required Map<String, dynamic> istek,
    bool hassasOnay = false,
  }) async {
    if (hesap.trim().isEmpty ||
        !RegExp(r'^[a-zA-Z0-9_-]{32,64}$').hasMatch('${istek['requestId']}')) {
      throw const FormatException(
        'Google hesabı veya form istek kimliği geçersiz.',
      );
    }
    final db = await _db();
    return _sirali(
      () => db.transaction((tx) async {
        final a = await _gorusKapsami(
          tx,
          b,
          atama,
          toplanti,
          yazma: true,
          hassasOnay: hassasOnay,
        );
        final key = _gorusAnahtari(b, atama, toplanti);
        final eski = await tx.query(
          'UygulamaAyarlari',
          where: 'Anahtar=?',
          whereArgs: [key],
        );
        if (eski.isNotEmpty) {
          final v = Map<String, dynamic>.from(
            jsonDecode(eski.single['Deger'] as String) as Map,
          );
          if (v['hesap'] != hesap) {
            throw StateError('Formu hazırlayan Google hesabını seçin.');
          }
          return v;
        }
        final ids = ((istek['ogrenciler'] as List?) ?? [])
            .map((o) => (o as Map)['id'])
            .toList();
        final aktif = await tx.rawQuery(
          '''SELECT DISTINCT o.OgrenciId FROM Ogrenci o
        JOIN OgrenciSinifKayit k ON k.OgrenciId=o.OgrenciId
        WHERE o.Aktif=1 AND k.Aktif=1 AND k.SinifSubeId=? AND k.EgitimOgretimYili=?''',
          [a['SinifSubeId'], b.egitimOgretimYili],
        );
        final izinli = aktif.map((o) => o['OgrenciId']).toSet();
        if (ids.isEmpty ||
            ids.length > 100 ||
            ids.toSet().length != ids.length ||
            ids.length != izinli.length ||
            !ids.every(izinli.contains) ||
            istek['kapsam'] != key ||
            istek['sinif'] != a['SinifKodu'] ||
            istek['yil'] != b.egitimOgretimYili) {
          throw StateError(
            'Öğrenci listesi veya toplantı kapsamı değişti. Ön izlemeyi yeniden açın.',
          );
        }
        final v = <String, dynamic>{'hesap': hesap, 'istek': istek};
        final json = jsonEncode(v);
        if (utf8.encode(json).length > 12 * 1024 * 1024) {
          throw StateError('Form fotoğrafları çok büyük.');
        }
        await tx.insert('UygulamaAyarlari', {
          'Anahtar': key,
          'Deger': json,
          'GuncellemeTarihi': DateTime.now().toIso8601String(),
        });
        await _kontrol(tx, b);
        return v;
      }),
    );
  }

  String ogretmenGorusKapsamAnahtari(
    BireyselRehberlikBaglami b,
    int atama,
    int toplanti,
  ) => _gorusAnahtari(b, atama, toplanti);

  Future<void> ogretmenGorusSonucKaydet(
    BireyselRehberlikBaglami b,
    int atama,
    int toplanti, {
    required String requestId,
    required String hesap,
    required Map<String, dynamic> sonuc,
    bool hassasOnay = false,
  }) async {
    final db = await _db();
    await _sirali(
      () => db.transaction((tx) async {
        await _gorusKapsami(
          tx,
          b,
          atama,
          toplanti,
          yazma: true,
          hassasOnay: hassasOnay,
        );
        final key = _gorusAnahtari(b, atama, toplanti);
        final rows = await tx.query(
          'UygulamaAyarlari',
          where: 'Anahtar=?',
          whereArgs: [key],
        );
        if (rows.length != 1) {
          throw StateError('Kaydedilmiş form isteği bulunamadı.');
        }
        final v = Map<String, dynamic>.from(
          jsonDecode(rows.single['Deger'] as String) as Map,
        );
        if ((v['istek'] as Map)['requestId'] != requestId ||
            v['hesap'] != hesap ||
            sonuc['requestId'] != requestId ||
            sonuc['ready'] != true ||
            !RegExp(r'^[a-zA-Z0-9_-]{1,300}$').hasMatch('${sonuc['formId']}') ||
            (v['sonuc'] != null &&
                (v['sonuc'] as Map)['formId'] != sonuc['formId'])) {
          throw StateError('Google formu ile yerel toplantı kaydı uyuşmuyor.');
        }
        v['sonuc'] = sonuc;
        await tx.update(
          'UygulamaAyarlari',
          {
            'Deger': jsonEncode(v),
            'GuncellemeTarihi': DateTime.now().toIso8601String(),
          },
          where: 'Anahtar=?',
          whereArgs: [key],
        );
        await _kontrol(tx, b);
      }),
    );
  }

  Future<void> ogretmenGorusYonet(
    BireyselRehberlikBaglami b,
    int atama,
    int toplanti, {
    required String requestId,
    required String formId,
    bool hassasOnay = false,
    List<Map<String, dynamic>>? yanitlar,
    List<String>? aliciIdleri,
    String? silinenId,
    String? islem,
  }) async {
    await _sirali(() async {
      final db = await _db();
      await db.transaction((tx) async {
        await _gorusKapsami(
          tx,
          b,
          atama,
          toplanti,
          yazma: silinenId != null || islem != null || aliciIdleri != null,
          hassasOnay: hassasOnay,
        );
        final key = _gorusAnahtari(b, atama, toplanti);
        final rows = await tx.query(
          'UygulamaAyarlari',
          where: 'Anahtar=?',
          whereArgs: [key],
        );
        if (rows.length != 1) throw StateError('Form kaydı bulunamadı.');
        final v = Map<String, dynamic>.from(
          jsonDecode(rows.single['Deger'] as String) as Map,
        );
        if ((v['istek'] as Map)['requestId'] != requestId ||
            (v['sonuc'] as Map?)?['formId'] != formId) {
          throw StateError('Form kimliği değişti.');
        }
        if (aliciIdleri != null) {
          final kapsam = await _gorusKapsami(
            tx,
            b,
            atama,
            toplanti,
            yazma: true,
            hassasOnay: hassasOnay,
          );
          for (final id in aliciIdleri.toSet()) {
            final aday = await tx.rawQuery(
              'SELECT k.KisiId FROM MesajOgretmenKisi k JOIN MesajOgretmenSinif i ON k.KisiId=i.KisiId WHERE k.KisiId=? AND k.OkulId=? AND k.SahipProfilId=? AND k.Aktif=1 AND i.SinifSubeId=? AND i.EgitimOgretimYili=?',
              [
                id,
                b.okulId,
                b.ogretmenProfilId,
                kapsam['SinifSubeId'],
                b.egitimOgretimYili,
              ],
            );
            if (aday.isEmpty) {
              throw StateError('Öğretmen alıcı kapsamı değişti.');
            }
          }
          v['aliciIdleri'] = aliciIdleri.toSet().toList();
        }
        final silinen = (v['silinenYanitlar'] as List? ?? [])
            .cast<String>()
            .toSet();
        if (silinenId != null) silinen.add(silinenId);
        if (yanitlar != null || silinenId != null) {
          final birlesik = gorusleriBirlestir(
            onceki: (v['yanitlar'] as List? ?? []).cast<Map>(),
            gelen: yanitlar ?? const [],
            silinen: silinen,
            ogrenciler: {
              for (final o in v['istek']['ogrenciler'] as List) '${o['id']}',
            },
          );
          if (jsonEncode(birlesik).length > 8000000) {
            throw StateError('Yanıt verisi çok büyük.');
          }
          v['yanitlar'] = birlesik;
          if (silinenId != null) v['silinenYanitlar'] = silinen.toList();
        }
        final simdi = DateTime.now().toIso8601String();
        final ayni =
            yanitlar != null &&
            islem == null &&
            jsonEncode(v) == rows.single['Deger'];
        if (yanitlar != null) {
          v['sonEsitleme'] = simdi;
        }
        final m = Map<String, dynamic>.from(v['yonetim'] as Map? ?? {});
        if (islem != null) {
          // Önceki sürümde kapatılmış toplantı da yeniden açılınca kaybolmaz.
          if (m['acik'] == false) m['raporHazir'] = true;
          switch (islem) {
            case 'Kapat':
              m['acik'] = false;
              m['raporHazir'] = true;
              m['kapanisTarihi'] = simdi;
              break;
            case 'Aç':
              m['acik'] = true;
              m.remove('arsiv');
              m.remove('tamam');
              break;
            case 'Tamamla':
            case 'Arşivle':
              if (m['acik'] != false) {
                throw StateError('Önce yanıt alımını kapatın.');
              }
              m[islem == 'Tamamla' ? 'tamam' : 'arsiv'] = true;
              break;
            case 'Arşivden çıkar':
              m.remove('arsiv');
              break;
            default:
              throw ArgumentError('Durum işlemi geçersiz.');
          }
        }
        if (islem != null) v['yonetim'] = m;
        await tx.update(
          'UygulamaAyarlari',
          {'Deger': jsonEncode(v), if (!ayni) 'GuncellemeTarihi': simdi},
          where: 'Anahtar=?',
          whereArgs: [key],
        );
        await _kontrol(tx, b);
      });
    });
  }
}
