import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../database/local_database.dart';
import '../database/ders_programi_surumu.dart';
import '../models/bep_amac.dart';
import '../models/ortak_import.dart';
import 'bep_planlari_service.dart';
import 'bireysel_yillik_plan_service.dart';

class BepAmacService {
  BepAmacService(this.liste);
  final BepListe liste;

  Future<T> _islem<T>(Future<T> Function(Transaction) f) async {
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) async {
      await const BepPlanlariService().kapsamDogrula(tx, liste);
      final sonuc = await f(tx);
      await const BepPlanlariService().kapsamDogrula(tx, liste);
      return sonuc;
    });
  }

  List<Object?> get _sahip => [
    liste.baglam.ogretmenProfilId,
    liste.baglam.okulId,
  ];
  static const _kosul = 'OgretmenProfilId=? AND OkulId=?';

  Future<List<BepAmac>> _oku(DatabaseExecutor tx) async {
    final rows = await tx.query(
      'BepAmac',
      where: _kosul,
      whereArgs: _sahip,
      orderBy: 'AmacId',
    );
    final result = <BepAmac>[];
    for (final r in rows) {
      final kisalar = await tx.query(
        'BepKisaAmac',
        where: 'AmacId=?',
        whereArgs: [r['AmacId']],
        orderBy: 'Sira',
      );
      result.add(BepAmac.fromMap(r, kisalar.map(BepKisaAmac.fromMap).toList()));
    }
    return result;
  }

  Future<List<BepAmac>> getir() => _islem(_oku);

  Future<List<BepAmac>> getirTx(DatabaseExecutor tx) async {
    await const BepPlanlariService().kapsamDogrula(tx, liste);
    return _oku(tx);
  }

  static List<String> hatalar(BepAmac a) => [
    if (a.dersId <= 0) 'Ders seçin.',
    if (a.seviye < 1 || a.seviye > 12) 'Sınıf seviyesi 1–12 arasında olmalı.',
    if (a.kazanim.trim().isEmpty)
      'Kaynak kazanımı belirtin; konu başlığı yeterli değildir.',
    if (a.uzunAmac.trim().isEmpty) 'Uzun dönemli amacı yazın.',
    if (a.kaynakBilgisi.trim().isEmpty) 'Kaynak bilgisini yazın.',
    if (!const {
      'manuel',
      'yillik',
      'bep',
      'import',
      'sablon',
    }.contains(a.kaynakTuru))
      'Kaynak türü geçersiz.',
    if (a.kisalar.isEmpty) 'En az bir kısa dönemli amaç ekleyin.',
    for (var i = 0; i < a.kisalar.length; i++) ...[
      if (a.kisalar[i].metin.trim().isEmpty) '${i + 1}. kısa amacı yazın.',
      if (a.onay == BepAmacOnay.onayli &&
          [
            a.kisalar[i].olcut,
            a.kisalar[i].yontem,
            a.kisalar[i].materyal,
            a.kisalar[i].degerlendirme,
          ].any((s) => s.trim().isEmpty))
        '${i + 1}. kısa amaç için ölçüt, yöntem, materyal ve değerlendirmeyi tamamlayın.',
    ],
    if (a.kisalar
            .map((k) => '${k.destek.name}:${importNormalize(k.metin)}')
            .toSet()
            .length !=
        a.kisalar.length)
      'Aynı destek düzeyinde tekrarlanan kısa amaç var.',
    if (jsonEncode(a.anlikKopya()).length > 100000) 'Amaç içeriği çok uzun.',
  ];

  Future<void> _dersDogrula(DatabaseExecutor tx, int id) async {
    final rows = await tx.rawQuery(
      '''SELECT d.DersId FROM Ders d
      JOIN ${DersProgramiSurumu.kapsamSql()} p ON p.DersId=d.DersId
      JOIN SinifSube s ON s.SinifSubeId=p.SinifSubeId AND s.Aktif=1
      AND s.EgitimOgretimYili=p.EgitimOgretimYili
      WHERE d.DersId=? AND d.Aktif=1 AND p.Aktif=1 AND p.OgretmenProfilId=? AND p.EgitimOgretimYili=?''',
      [id, liste.baglam.ogretmenProfilId, liste.yil],
    );
    if (rows.isEmpty) {
      throw StateError('Bu derse erişiminiz yok veya ders programı değişti.');
    }
  }

  Future<int> kaydet(BepAmac amac) => _islem((tx) => _kaydet(tx, amac));

  Future<int> _kaydet(DatabaseExecutor tx, BepAmac a) async {
    final errors = hatalar(a);
    if (errors.isNotEmpty) throw StateError(errors.join('\n'));
    await _dersDogrula(tx, a.dersId);
    if (a.kaynakTuru == 'yillik') {
      final source = (await _kaynaklar(
        tx,
      )).where((s) => s.kimlik == a.kaynakKimligi).singleOrNull;
      if (source == null ||
          source.dersId != a.dersId ||
          source.seviye != a.seviye ||
          source.kazanim != a.kazanim) {
        throw StateError(
          'Yıllık plan kaynağı değişmiş veya erişim dışı. Kaynağı yeniden seçin.',
        );
      }
    }
    final duplicate = await tx.query(
      'BepAmac',
      where: '$_kosul AND Anahtar=?',
      whereArgs: [..._sahip, a.anahtar],
    );
    if (duplicate.any((r) => r['AmacId'] != a.id)) {
      throw StateError(
        'Bu ders, sınıf, kazanım ve uzun amaç zaten kayıtlı (pasif kayıtları da kontrol edin).',
      );
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final data = {...a.toMap(), 'Surum': a.surum + 1, 'GuncellemeTarihi': now};
    late int id;
    if (a.id == null) {
      if (a.surum != 0) throw StateError('Yeni amaç sürümü geçersiz.');
      id = await tx.insert('BepAmac', {
        ...data,
        'OgretmenProfilId': _sahip[0],
        'OkulId': _sahip[1],
        'OlusturmaTarihi': now,
      });
    } else {
      id = a.id!;
      if (await tx.update(
            'BepAmac',
            data,
            where: '$_kosul AND AmacId=? AND Surum=?',
            whereArgs: [..._sahip, id, a.surum],
          ) !=
          1) {
        throw StateError('Amaç başka ekranda değişmiş; listeyi yenileyin.');
      }
      // Yalnız düzenlenen havuz kaydının çocukları yenilenir; BEP taslaklarına dokunulmaz.
      await tx.delete('BepKisaAmac', where: 'AmacId=?', whereArgs: [id]);
    }
    for (var i = 0; i < a.kisalar.length; i++) {
      await tx.insert('BepKisaAmac', {
        ...a.kisalar[i].toMap(),
        'AmacId': id,
        'Sira': i + 1,
      });
    }
    return id;
  }

  Future<void> pasifeAl(BepAmac a) => _islem((tx) async {
    if (await tx.update(
          'BepAmac',
          {
            'Aktif': 0,
            'Surum': a.surum + 1,
            'GuncellemeTarihi': DateTime.now().toUtc().toIso8601String(),
          },
          where: '$_kosul AND AmacId=? AND Surum=?',
          whereArgs: [..._sahip, a.id, a.surum],
        ) !=
        1) {
      throw StateError('Amaç değişmiş; listeyi yenileyin.');
    }
  });

  Future<List<BepKazanimKaynagi>> kaynaklar() => _islem(_kaynaklar);

  /// Genel havuz önerisi; öğrenci performansı tahmin etmez veya resmî amaç üretmez.
  static BepAmac yillikOnerisi(BepKazanimKaynagi kaynak) {
    final metin = kaynak.kazanim.trim();
    final ilkSozcuk = metin.split(RegExp(r'\s+')).first;
    final govde = ilkSozcuk.length > 1 && ilkSozcuk == ilkSozcuk.toUpperCase()
        ? metin
        : metin.isEmpty
        ? ''
        : '${metin[0].replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase()}${metin.substring(1)}';
    return BepAmac(
      dersId: kaynak.dersId,
      seviye: kaynak.seviye,
      konu: kaynak.konu,
      kazanim: metin,
      uzunAmac: metin,
      kaynakTuru: 'yillik',
      kaynakKimligi: kaynak.kimlik,
      kaynakBilgisi: kaynak.bilgi,
      kisalar: [
        for (final (destek, giris) in const [
          (BepAmacDestek.yogun, 'Öğretmen rehberliğinde'),
          (BepAmacDestek.kismi, 'Verilen örnek ve kısmi destekle'),
          (BepAmacDestek.bagimsiz, 'Bağımsız olarak'),
        ])
          BepKisaAmac(
            metin: '$giris $govde',
            destek: destek,
            yontem: kaynak.yontem,
            materyal: kaynak.materyal,
            degerlendirme: kaynak.degerlendirme,
          ),
      ],
    );
  }

  Future<List<BepKazanimKaynagi>> _kaynaklar(DatabaseExecutor tx) async {
    final rows = await tx.rawQuery(
      '''SELECT p.YillikPlanId,p.EgitimOgretimYili,p.Aciklama,p.DersId,d.DersAdi,
      COALESCE(p.SinifSeviyesi,s.SinifSeviyesi) seviye,t.* FROM YillikPlan p
      JOIN Ders d ON d.DersId=p.DersId AND d.Aktif=1
      JOIN YillikPlanDetay t ON t.YillikPlanId=p.YillikPlanId AND t.Aktif=1
      LEFT JOIN SinifSube s ON s.SinifSubeId=p.SinifSubeId
      WHERE p.OgretmenProfilId=? AND p.Aktif=1 ORDER BY p.YillikPlanId,t.HaftaNo,t.YillikPlanDetayId''',
      [liste.baglam.ogretmenProfilId],
    );
    final result = <BepKazanimKaynagi>[];
    for (final r in rows) {
      if (!liste.dersler.any((d) => d.dersId == r['DersId']) ||
          BireyselYillikPlanService.egitimOgretimYiliniNormalizeEt(
                r['EgitimOgretimYili'] as String,
              ) !=
              BireyselYillikPlanService.egitimOgretimYiliniNormalizeEt(
                liste.yil,
              )) {
        continue;
      }
      final level = r['seviye'] as int?;
      if (level == null || level < 1 || level > 12) continue;
      String value(String name, [String? backup]) {
        final v = r[name]?.toString().trim() ?? '';
        return v.isNotEmpty ? v : r[backup]?.toString().trim() ?? '';
      }

      final lines = const LineSplitter().convert(
        value('Kazanim', 'OgrenmeCiktisi'),
      );
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].trim().isEmpty) continue;
        result.add((
          dersId: r['DersId'] as int,
          ders: r['DersAdi'] as String,
          seviye: level,
          konu: value('Konu', 'IcerikCercevesi'),
          kazanim: lines[i].trim(),
          kimlik: '${r['YillikPlanId']}:${r['YillikPlanDetayId']}:$i',
          bilgi:
              'Yıllık plan #${r['YillikPlanId']} / satır #${r['YillikPlanDetayId']} / ${liste.yil} / ${value('Aciklama')}',
          yontem: value('YontemTeknik'),
          materyal: value('AracGerec'),
          degerlendirme: value('Degerlendirme'),
        ));
      }
    }
    return result;
  }

  /// Kesin eşleşme yalnız öğretmen onaylı kayıtta; öneri asla otomatik seçim değildir.
  static List<BepAmacEslesmesi> eslestir(
    List<BepAmac> havuz, {
    required int dersId,
    required int seviye,
    required String kazanim,
    required String konu,
    required BepAmacDestek? destek,
    String kaynakKimligi = '',
  }) {
    if (destek == null || importNormalize(kazanim).isEmpty) return [];
    final result = <BepAmacEslesmesi>[];
    for (final a in havuz) {
      if (!a.aktif ||
          a.dersId != dersId ||
          a.seviye != seviye ||
          a.onay == BepAmacOnay.ornek) {
        continue;
      }
      final shorts = a.kisalar.where((k) => k.destek == destek).toList();
      if (shorts.isEmpty) continue;
      final text = importNormalize(a.kazanim) == importNormalize(kazanim);
      // Aynı satırın kazanımı değiştiyse eski uyarlama kesin eşleşme sayılmaz.
      final id =
          kaynakKimligi.isNotEmpty &&
          a.kaynakTuru == 'yillik' &&
          a.kaynakKimligi == kaynakKimligi &&
          text;
      final topic =
          importNormalize(konu).isNotEmpty &&
          importNormalize(a.konu) == importNormalize(konu);
      if (!id && !text && !topic) continue;
      result.add(
        BepAmacEslesmesi(
          a,
          shorts,
          (id || text) && a.onay == BepAmacOnay.onayli,
          id
              ? 'Kaynak kimliği'
              : text
              ? 'Ders, sınıf ve kazanım'
              : 'Konu önerisi; öğretmen onayı gerekir',
        ),
      );
    }
    result.sort((a, b) {
      int rank(BepAmacEslesmesi x) => x.neden == 'Kaynak kimliği'
          ? 0
          : x.neden == 'Ders, sınıf ve kazanım'
          ? 1
          : 2;
      final n = rank(a).compareTo(rank(b));
      if (n != 0) return n;
      if (a.kesin != b.kesin) return a.kesin ? -1 : 1;
      return (a.amac.id ?? 0).compareTo(b.amac.id ?? 0);
    });
    return result;
  }

  static const alanlar = [
    ImportAlan('ders', 'Ders', zorunlu: true),
    ImportAlan('seviye', 'Sınıf seviyesi', zorunlu: true),
    ImportAlan('alan', 'Branş veya alan'),
    ImportAlan('konu', 'Konu'),
    ImportAlan('kazanim', 'Kaynak kazanım', zorunlu: true),
    ImportAlan('uzun', 'Uzun dönemli amaç', zorunlu: true),
    ImportAlan('kisa', 'Kısa dönemli amaç', zorunlu: true),
    ImportAlan('destek', 'Destek düzeyi', zorunlu: true),
    ImportAlan('olcut', 'Başarı ölçütü'),
    ImportAlan('yontem', 'Öğretim yöntem ve teknikleri'),
    ImportAlan('materyal', 'Kullanılacak materyaller'),
    ImportAlan('degerlendirme', 'Değerlendirme yöntemleri'),
    ImportAlan('ortam', 'Eğitim ortamı düzenlemeleri'),
    ImportAlan('kaynak', 'Kaynak bilgisi', zorunlu: true),
    ImportAlan('onay', 'Onay durumu'),
  ];
  ImportTanimi get importTanimi => ImportTanimi(
    id: 'bep_amac_havuzu',
    ad: 'BEP Amaç ve Kazanım Havuzu',
    alanlar: alanlar,
    aciklama:
        'Her satır bir kısa amaçtır. Aynı uzun amaca bağlı satırlar birlikte kaydedilir. İçe aktarılan onaylı kayıtlar yeniden öğretmen onayına sunulur.',
    hazirla: onIzle,
    aktar: aktar,
  );

  BepAmac _satirdan(Map<String, String> v) {
    String get(String key) => v[key]?.trim() ?? '';
    final ders = liste.dersler
        .where((d) => importNormalize(d.ders) == importNormalize(get('ders')))
        .map((d) => d.dersId)
        .toSet();
    if (ders.length != 1) {
      throw StateError('Ders kendi programınızda tekil olarak bulunamadı.');
    }
    final level = int.tryParse(get('seviye')) ?? 0;
    final support = BepAmacDestek.values
        .where((s) => importNormalize(s.ad) == importNormalize(get('destek')))
        .singleOrNull;
    if (support == null) {
      throw StateError(
        'Destek düzeyi: Yoğun destekli, Kısmi destekli veya Bağımsız olmalı.',
      );
    }
    final approval = get('onay');
    if (approval.isNotEmpty &&
        !BepAmacOnay.values.any(
          (x) => importNormalize(x.ad) == importNormalize(approval),
        )) {
      throw StateError('Onay durumu tanınmadı.');
    }
    return BepAmac(
      dersId: ders.single,
      seviye: level,
      alan: get('alan'),
      konu: get('konu'),
      kazanim: get('kazanim'),
      uzunAmac: get('uzun'),
      kaynakTuru: 'import',
      kaynakBilgisi: get('kaynak'),
      ortam: get('ortam'),
      onay: importNormalize(approval) == importNormalize(BepAmacOnay.ornek.ad)
          ? BepAmacOnay.ornek
          : BepAmacOnay.oneri,
      kisalar: [
        BepKisaAmac(
          metin: get('kisa'),
          destek: support,
          olcut: get('olcut'),
          yontem: get('yontem'),
          materyal: get('materyal'),
          degerlendirme: get('degerlendirme'),
        ),
      ],
    );
  }

  Future<ImportOnIzleme> onIzle(List<ImportKaynakSatiri> rows) => _islem((
    tx,
  ) async {
    final existing = (await _oku(tx)).map((a) => a.anahtar).toSet();
    final seen = <String>{};
    final groupValues = <String, String>{};
    final records = <ImportKaydi>[];
    for (final row in rows) {
      final messages = <String>[];
      try {
        final a = _satirdan(row.degerler);
        messages.addAll(hatalar(a));
        if (existing.contains(a.anahtar)) {
          messages.add('Bu uzun amaç zaten kayıtlı; mevcut kaydı düzenleyin.');
        }
        final key =
            '${a.anahtar}:${a.kisalar.single.destek.name}:${importNormalize(a.kisalar.single.metin)}';
        if (!seen.add(key)) messages.add('Dosyada mükerrer kısa amaç.');
        final group = jsonEncode([
          a.alan,
          a.konu,
          a.kaynakBilgisi,
          a.ortam,
          a.onay.name,
        ]);
        if (groupValues.containsKey(a.anahtar) &&
            groupValues[a.anahtar] != group) {
          messages.add('Aynı uzun amaç için ortak alanlar çelişiyor.');
        }
        groupValues[a.anahtar] = group;
      } catch (e) {
        messages.add(e.toString());
      }
      records.add(
        ImportKaydi(
          row.id,
          row.konum,
          row.degerler,
          durum: messages.isEmpty ? ImportDurumu.uygun : ImportDurumu.hatali,
          mesajlar: messages,
        ),
      );
    }
    return ImportOnIzleme(
      records,
      bilgiler: [
        'Mevcut kayıtların üzerine yazılmaz. Onaylı kaynaklar öneri olarak alınır; örnek kayıtlar örnek olarak kalır.',
      ],
    );
  });

  Future<ImportOzet> aktar(
    ImportOnIzleme preview,
    Set<String> selected,
  ) => _islem((tx) async {
    if (preview.engeller.isNotEmpty ||
        selected.isEmpty ||
        selected.any(
          (id) => !preview.kayitlar.any((r) => r.id == id && r.aktarilabilir),
        )) {
      throw StateError('Geçerli ön izleme ve kayıt seçimi gereklidir.');
    }
    final groups = <String, BepAmac>{};
    for (final row in preview.kayitlar.where((r) => selected.contains(r.id))) {
      final a = _satirdan(row.degerler),
          old = groups[_satirdan(row.degerler).anahtar];
      if (old != null &&
          jsonEncode([
                old.alan,
                old.konu,
                old.kaynakBilgisi,
                old.ortam,
                old.onay.name,
              ]) !=
              jsonEncode([
                a.alan,
                a.konu,
                a.kaynakBilgisi,
                a.ortam,
                a.onay.name,
              ])) {
        throw StateError('Aynı uzun amaç için ortak alanlar çelişiyor.');
      }
      groups[a.anahtar] = BepAmac(
        dersId: a.dersId,
        seviye: a.seviye,
        alan: a.alan,
        konu: a.konu,
        kazanim: a.kazanim,
        uzunAmac: a.uzunAmac,
        kaynakTuru: 'import',
        kaynakBilgisi: a.kaynakBilgisi,
        ortam: a.ortam,
        onay: a.onay,
        kisalar: [...?old?.kisalar, ...a.kisalar],
      );
    }
    for (final a in groups.values) {
      await _kaydet(tx, a);
    }
    return ImportOzet(
      eklenen: groups.length,
      guncellenen: 0,
      atlanan: preview.kayitlar.length - selected.length,
      hatali: 0,
      mesaj:
          '${groups.length} uzun amaç ve ${selected.length} kısa amaç kaydedildi.',
    );
  });

  List<ImportKaydi> disariKayitlari(List<BepAmac> rows) => [
    for (final a in rows)
      for (var i = 0; i < a.kisalar.length; i++)
        ImportKaydi('${a.id}:$i', 'Havuz', {
          'ders':
              liste.dersler
                  .where((d) => d.dersId == a.dersId)
                  .firstOrNull
                  ?.ders ??
              'Ders #${a.dersId}',
          'seviye': '${a.seviye}',
          'alan': a.alan,
          'konu': a.konu,
          'kazanim': a.kazanim,
          'uzun': a.uzunAmac,
          'kisa': a.kisalar[i].metin,
          'destek': a.kisalar[i].destek.ad,
          'olcut': a.kisalar[i].olcut,
          'yontem': a.kisalar[i].yontem,
          'materyal': a.kisalar[i].materyal,
          'degerlendirme': a.kisalar[i].degerlendirme,
          'ortam': a.ortam,
          'kaynak': a.kaynakBilgisi,
          'onay': a.onay.ad,
        }),
  ];
}
