import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../database/local_database.dart';
import '../database/bep_plan_semasi.dart';
import '../database/ders_programi_surumu.dart';
import '../models/bep_amac.dart';
import '../models/bep_otomatik_plan.dart';
import '../models/bep_plan_duzenleme.dart';
import 'bep_amac_service.dart';
import 'bep_planlari_service.dart';
import 'bep_sihirbaz_service.dart';
import 'bireysel_okul_bilgi_service.dart';
import 'bireysel_yillik_plan_service.dart';

typedef BepArsivKaydi = ({BepPlanKaydi plan, BepOgrenci ogrenci, String ders});

/// Üretim salt okunurdur. Bir toplu kayıt tek transaction içinde gerçekleşir.
class BepOtomatikPlanService {
  BepOtomatikPlanService(this.liste);
  final BepListe liste;
  static const _tablo = BepPlanSemasi.tablo;
  Future<List<BepOtomatikTaslak>> hazirla(List<BepPlanIstegi> istekler) async {
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) => _hazirla(tx, istekler));
  }

  Future<List<BepOtomatikTaslak>> _hazirla(
    DatabaseExecutor tx,
    List<BepPlanIstegi> istekler,
  ) async {
    if (istekler.isEmpty ||
        istekler.map((i) => i.anahtar).toSet().length != istekler.length) {
      throw StateError('Geçerli ve tekrarsız öğrenci/ders seçin.');
    }
    final havuz = await BepAmacService(liste).getirTx(tx);
    final sonuc = <BepOtomatikTaslak>[];
    for (final i in istekler) {
      final s = BepSihirbazService(liste, i.ogrenci);
      await s.dogrula(tx);
      final d = liste.dersler
          .where((d) => d.sinifId == i.ogrenci.sinifId && d.dersId == i.dersId)
          .singleOrNull;
      if (d == null) throw StateError('Öğrencinin bu dersine erişim yok.');
      final o = (await tx.rawQuery(
        '''SELECT o.Ad,o.Soyad,o.OkulNo,s.SinifKodu FROM Ogrenci o
        JOIN OgrenciSinifKayit k ON k.OgrenciId=o.OgrenciId JOIN SinifSube s ON s.SinifSubeId=k.SinifSubeId
        WHERE k.OgrenciSinifKayitId=?''',
        [i.ogrenci.kayitId],
      )).single;
      final girdiler = await tx.query(
        'BepPlanTaslak',
        where: 'OgretmenProfilId=? AND OgrenciSinifKayitId=? AND DersId=?',
        whereArgs: [liste.baglam.ogretmenProfilId, i.ogrenci.kayitId, i.dersId],
      );
      final g = girdiler.singleOrNull;
      final veri = g == null
          ? <String, dynamic>{}
          : jsonDecode(g['IcerikJson'] as String) as Map;
      final alanlar = <String, String>{
        ...Map<String, String>.from(veri['alanlar'] as Map? ?? {}),
        ...i.alanlar,
      };
      final destek = <String, String>{
        ...i.destek.map((k, v) => MapEntry(k, v.name)),
      };
      final kaynakliDestek = <String, String>{
        ...Map<String, String>.from(veri['kaynakliDestek'] as Map? ?? {}),
        ...i.kaynakliDestek.map((k, v) => MapEntry(k, v.name)),
      };
      final planlar =
          (await tx.query(
                'YillikPlan',
                where: 'Aktif=1 AND OgretmenProfilId=? AND DersId=?',
                whereArgs: [liste.baglam.ogretmenProfilId, i.dersId],
                orderBy: 'YillikPlanId',
              ))
              .where(
                (p) =>
                    BireyselYillikPlanService.egitimOgretimYiliniNormalizeEt(
                          p['EgitimOgretimYili'] as String,
                        ) ==
                        BireyselYillikPlanService.egitimOgretimYiliniNormalizeEt(
                          liste.yil,
                        ) &&
                    (p['SinifSubeId'] == null ||
                        p['SinifSubeId'] == i.ogrenci.sinifId) &&
                    (p['SinifSeviyesi'] == s.seviye ||
                        p['SinifSeviyesi'] == null &&
                            p['SinifSubeId'] == i.ogrenci.sinifId),
              )
              .toList();
      final planId =
          i.yillikPlanId ??
          g?['YillikPlanId'] as int? ??
          (planlar.length == 1 ? planlar.single['YillikPlanId'] as int : null);
      final p = planlar.where((p) => p['YillikPlanId'] == planId).singleOrNull;
      if (planId != null && p == null) {
        throw StateError('Yıllık plan değişti veya erişim dışında.');
      }
      final detaylar = p == null
          ? <Map<String, Object?>>[]
          : await tx.query(
              'YillikPlanDetay',
              where: 'YillikPlanId=? AND Aktif=1',
              whereArgs: [planId],
              orderBy: 'HaftaNo,YillikPlanDetayId',
            );
      final mudur = (await BireyselOkulBilgiService.raporMuduruGetir(
        tx,
        liste.baglam.ogretmenProfilId,
        liste.baglam.okulAdi,
      )).mudur;
      final adaylar = <String, List<BepAmacEslesmesi>>{};
      final satirlar = <Map<String, Object?>>[];
      for (final t in detaylar) {
        for (final kaynak in bepKaynakKazanimlari(planId!, t)) {
          final k = kaynak.metin, kimlik = kaynak.kimlik;
          final oncekiSecim = i.secimler[kimlik];
          final secim =
              oncekiSecim?.kaynakKazanim != null &&
                  oncekiSecim!.kaynakKazanim != k
              ? null
              : oncekiSecim;
          final destekAdi =
              secim?.destek?.name ??
              kaynakliDestek[kaynak.imza] ??
              destek[k] ??
              BepDestek.bilinmiyor.name;
          final duzey = BepAmacDestek.values
              .where((v) => v.name == destekAdi)
              .singleOrNull;
          final konu = (t['Konu'] ?? t['IcerikCercevesi'] ?? '').toString();
          final eslesmeler = BepAmacService.eslestir(
            havuz,
            dersId: i.dersId,
            seviye: s.seviye ?? 0,
            kazanim: k,
            konu: konu,
            kaynakKimligi: kimlik,
            destek: duzey,
          );
          adaylar[kimlik] = eslesmeler;
          final kimlikle = eslesmeler
              .where((e) => e.kesin && e.neden == 'Kaynak kimliği')
              .toList();
          final kesin = kimlikle.isNotEmpty
              ? kimlikle
              : eslesmeler.where((e) => e.kesin).toList();
          final secilen = secim?.amacId == null
              ? (kesin.length == 1 ? kesin.single : null)
              : eslesmeler
                    .where((e) => e.amac.id == secim!.amacId)
                    .singleOrNull;
          final otomatik = secim?.manuel == null && secilen == null;
          final amac =
              secim?.manuel ??
              secilen?.amac ??
              _amacOner(
                dersId: i.dersId,
                ders: d.ders,
                seviye: s.seviye ?? 0,
                kazanim: k,
                konu: konu,
                kimlik: kimlik,
                detay: t,
              );
          if (amac.dersId != i.dersId ||
              amac.seviye != s.seviye ||
              !amac.aktif ||
              amac.onay == BepAmacOnay.ornek) {
            throw StateError('Amaç ders ve sınıf düzeyine uygun değil.');
          }
          final kopya = amac.anlikKopya();
          kopya['KisaAmaclar'] = amac.kisalar
              .where((a) => duzey == null || a.destek == duzey)
              .map((a) => a.toMap())
              .toList();
          String tarih(String key, String? duzeltme) {
            final v = duzeltme ?? (t[key] ?? '').toString();
            return bepPlanTarihi(v) != null ? v : '';
          }

          satirlar.add({
            'kimlik': kimlik,
            'hafta': t['HaftaNo'],
            'konu': konu,
            'kazanim': k,
            'destek': destekAdi,
            'baslangic': tarih('BaslangicTarihi', secim?.baslangic),
            'bitis': tarih('BitisTarihi', secim?.bitis),
            'amac': kopya,
            'otomatikOneri': otomatik,
            'secimOnayi':
                secim?.manuel == null && secilen?.kesin == true ||
                secim?.onay == true,
          });
        }
      }
      final mevcut = await _kayitlar(tx, i.ogrenci.kayitId, i.dersId);
      // Tam kaynak içeriği karşılaştırılır; özet için kayıplı hash kullanılmaz.
      final ozet = jsonEncode([
        o,
        g,
        planlar,
        detaylar,
        mudur,
        havuz.map((a) => a.anlikKopya()).toList(),
        mevcut.map((a) => [a.id, a.surum]).toList(),
      ]);
      sonuc.add(
        BepOtomatikTaslak(
          istek: i,
          girdiOzeti: ozet,
          mevcut: mevcut,
          adaylar: adaylar,
          icerik: {
            'okul': liste.baglam.okulAdi,
            'ogretmen': liste.baglam.ogretmenAdi,
            'yil': liste.yil,
            'ogrenci': '${o['Ad']} ${o['Soyad']}',
            'no': o['OkulNo'],
            'sinif': o['SinifKodu'],
            'ders': d.ders,
            'mudur': i.mudur ?? mudur,
            'yillikPlanId': p?['YillikPlanId'],
            'yillikPlan': p,
            'yillikPlanAdaylari': planlar,
            'kaynakDetaylari': detaylar,
            'alanlar': alanlar,
            'destek': destek,
            'kazanimlar': satirlar,
            'materyallerDogrulandi': i.materyallerDogrulandi,
          },
        ),
      );
    }
    return sonuc;
  }

  /// Kaynak kazanımdan taslak önerir; öğrencinin başarısını veya desteğini tahmin etmez.
  BepAmac _amacOner({
    required int dersId,
    required String ders,
    required int seviye,
    required String kazanim,
    required String konu,
    required String kimlik,
    required Map<String, Object?> detay,
  }) {
    String alan(String key, String yedek) {
      final v = detay[key]?.toString().trim() ?? '';
      return v.isEmpty ? yedek : v;
    }

    final kaynak = BepAmacService.yillikOnerisi((
      dersId: dersId,
      ders: ders,
      seviye: seviye,
      konu: konu,
      kazanim: kazanim,
      kimlik: kimlik,
      bilgi:
          'Yıllık kazanımdan otomatik öneri; öğretmen değerlendirmesi bekliyor.',
      yontem: alan(
        'YontemTeknik',
        'Model olma; basamaklandırma; rehberli uygulama',
      ),
      materyal: alan(
        'AracGerec',
        'Kazanıma ilişkin örnek görev ve işlem basamakları kontrol listesi',
      ),
      degerlendirme: alan(
        'Degerlendirme',
        'İşlem basamakları kontrol listesi ve uygulama ürünü inceleme',
      ),
    ));
    return BepAmac(
      dersId: dersId,
      seviye: seviye,
      konu: konu,
      kazanim: kazanim,
      kaynakTuru: 'yillik',
      kaynakKimligi: kimlik,
      kaynakBilgisi: kaynak.kaynakBilgisi,
      uzunAmac: kaynak.uzunAmac,
      kisalar: [
        for (final k in kaynak.kisalar)
          BepKisaAmac(
            metin: k.metin,
            destek: k.destek,
            olcut:
                'Öneri: İki ardışık uygulamada görev basamaklarını ${k.destek.ad.toLowerCase()} doğru tamamlar; verilen ipuçları ayrıca kaydedilir.',
            yontem: k.yontem,
            materyal: k.materyal,
            degerlendirme: k.degerlendirme,
          ),
      ],
    );
  }

  Future<List<BepPlanKaydi>> _kayitlar(
    DatabaseExecutor tx,
    int ogrenci,
    int ders,
  ) async => (await tx.query(
    _tablo,
    where:
        'OkulId=? AND OgretmenProfilId=? AND OgrenciSinifKayitId=? AND DersId=? AND EgitimOgretimYili=?',
    whereArgs: [
      liste.baglam.okulId,
      liste.baglam.ogretmenProfilId,
      ogrenci,
      ders,
      liste.yil,
    ],
    orderBy: 'Revizyon DESC',
  )).map(BepPlanKaydi.new).toList();

  Future<List<BepPlanKaydi>> kayitlar(
    BepOgrenci o,
    int ders, {
    bool arsivDahil = false,
  }) async {
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) async {
      await BepSihirbazService(liste, o).dogrula(tx);
      if (!liste.dersler.any(
        (d) => d.sinifId == o.sinifId && d.dersId == ders,
      )) {
        throw StateError('Ders erişimi yok.');
      }
      final kayitlar = await _kayitlar(tx, o.kayitId, ders);
      return arsivDahil
          ? kayitlar
          : kayitlar.where((k) => k.durum != BepPlanDurumu.arsivlendi).toList();
    });
  }

  Future<List<BepArsivKaydi>> arsivListele() async {
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) async {
      await const BepPlanlariService().kapsamDogrula(tx, liste);
      final rows = await tx.rawQuery(
        '''
        SELECT p.*, d.DersAdi, k.SinifSubeId
        FROM $_tablo p
        JOIN OgrenciSinifKayit k ON k.OgrenciSinifKayitId=p.OgrenciSinifKayitId
          AND k.EgitimOgretimYili=p.EgitimOgretimYili AND k.Aktif=1 AND k.BepMi=1
        JOIN Ogrenci o ON o.OgrenciId=k.OgrenciId AND o.Aktif=1
        JOIN SinifSube s ON s.SinifSubeId=k.SinifSubeId AND s.Aktif=1
          AND s.EgitimOgretimYili=k.EgitimOgretimYili
        JOIN Ders d ON d.DersId=p.DersId AND d.Aktif=1
        WHERE p.OkulId=? AND p.OgretmenProfilId=? AND p.EgitimOgretimYili=?
          AND p.Durum=?
          AND EXISTS (
            SELECT 1 FROM ${DersProgramiSurumu.kapsamSql()} dp
            WHERE dp.OgretmenProfilId=p.OgretmenProfilId
              AND dp.EgitimOgretimYili=p.EgitimOgretimYili
              AND dp.SinifSubeId=k.SinifSubeId AND dp.DersId=p.DersId
          )
        ORDER BY p.GuncellemeTarihi DESC, p.PlanId DESC
        ''',
        [
          liste.baglam.okulId,
          liste.baglam.ogretmenProfilId,
          liste.yil,
          BepPlanDurumu.arsivlendi.name,
        ],
      );
      final ogrenciler = {
        for (final o in liste.ogrenciler.where((o) => o.bep)) o.kayitId: o,
      };
      final dersler = {for (final d in liste.dersler) (d.sinifId, d.dersId)};
      return [
        for (final r in rows)
          if (ogrenciler[r['OgrenciSinifKayitId']] case final BepOgrenci o)
            if (o.sinifId == r['SinifSubeId'] &&
                dersler.contains((o.sinifId, r['DersId'])))
              (plan: BepPlanKaydi(r), ogrenci: o, ders: r['DersAdi'] as String),
      ];
    });
  }

  /// Yalnız hedef revizyonun arşiv durumunu değiştirir; kayıt silinmez.
  Future<BepPlanKaydi> arsivDurumuDegistir(
    BepOgrenci ogrenci,
    BepPlanKaydi hedef, {
    required bool arsivle,
  }) async {
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) async {
      await BepSihirbazService(liste, ogrenci).dogrula(tx);
      if (hedef.kayitId != ogrenci.kayitId ||
          !liste.dersler.any(
            (d) => d.sinifId == ogrenci.sinifId && d.dersId == hedef.dersId,
          )) {
        throw StateError('Öğrenci veya ders kapsamı değişti.');
      }
      final mevcut = (await _kayitlar(
        tx,
        ogrenci.kayitId,
        hedef.dersId,
      )).where((r) => r.id == hedef.id).singleOrNull;
      if (mevcut == null ||
          mevcut.surum != hedef.surum ||
          mevcut.durum != hedef.durum ||
          mevcut.revizyon != hedef.revizyon) {
        throw StateError('Plan değişti. Yeniden açın.');
      }
      if (arsivle == (mevcut.durum == BepPlanDurumu.arsivlendi)) {
        throw StateError('Plan zaten bu durumda.');
      }
      final icerik = mevcut.icerik;
      final onceki = mevcut.arsivOncesiDurum;
      final BepPlanDurumu durum;
      if (arsivle) {
        icerik[BepPlanKaydi.arsivMetaAnahtari] = mevcut.durum.name;
        durum = BepPlanDurumu.arsivlendi;
      } else {
        // Eski sürümlerde ilk durum kaydedilmemişse asla onay varsayılmaz.
        final eksik = bepPlanEksikleri(icerik).isNotEmpty;
        if (onceki == null ||
            (eksik &&
                (onceki == BepPlanDurumu.onaylandi ||
                    onceki == BepPlanDurumu.onayBekliyor))) {
          durum = eksik ? BepPlanDurumu.eksik : BepPlanDurumu.taslak;
        } else {
          durum = onceki;
        }
      }
      final adet = await tx.update(
        _tablo,
        {
          'IcerikJson': jsonEncode(icerik),
          'Durum': durum.name,
          'Surum': mevcut.surum + 1,
          'GuncellemeTarihi': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'PlanId=? AND Surum=? AND Durum=?',
        whereArgs: [mevcut.id, mevcut.surum, mevcut.durum.name],
      );
      if (adet != 1) throw StateError('Plan başka bir ekranda değişti.');
      return BepPlanKaydi(
        (await tx.query(
          _tablo,
          where: 'PlanId=?',
          whereArgs: [mevcut.id],
        )).single,
      );
    });
  }

  /// Yalnız seçilen kayıtlı revizyonları, güncel yetki ve sürümle okur.
  Future<List<BepPlanKaydi>> aktarimIcinDogrula(
    List<({BepOgrenci ogrenci, BepPlanKaydi plan})> secimler,
  ) async {
    if (secimler.isEmpty ||
        secimler.length > 40 ||
        secimler.map((e) => e.plan.id).toSet().length != secimler.length) {
      throw StateError('Dışa aktarmak için 1–40 farklı kayıtlı plan seçin.');
    }
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) async {
      final sonuc = <BepPlanKaydi>[];
      for (final s in secimler) {
        final p = s.plan, o = s.ogrenci;
        await BepSihirbazService(liste, o).dogrula(tx);
        if (p.kayitId != o.kayitId ||
            !liste.dersler.any(
              (d) => d.sinifId == o.sinifId && d.dersId == p.dersId,
            )) {
          throw StateError('Bu plana erişim yok.');
        }
        final guncel = (await _kayitlar(
          tx,
          o.kayitId,
          p.dersId,
        )).where((k) => k.id == p.id).singleOrNull;
        if (guncel == null ||
            guncel.surum != p.surum ||
            guncel.durum != p.durum ||
            guncel.revizyon != p.revizyon) {
          throw StateError('Seçili plan değişti. Yeniden açıp dışa aktarın.');
        }
        sonuc.add(guncel);
      }
      return sonuc;
    });
  }

  /// Hedef null ise yeni revizyon, kimlik verilirse yalnız o düzenlenebilir taslak.
  Future<List<BepPlanKaydi>> kaydet(
    List<BepOtomatikTaslak> taslaklar, {
    Map<String, int?> hedefler = const {},
  }) async {
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) async {
      final yeni = await _hazirla(tx, taslaklar.map((t) => t.istek).toList());
      final sonuc = <BepPlanKaydi>[];
      for (var n = 0; n < yeni.length; n++) {
        final t = yeni[n], eski = taslaklar[n], key = t.istek.anahtar;
        if (t.girdiOzeti != eski.girdiOzeti) {
          throw StateError(
            'Kaynak veya plan değişti. Önizlemeyi yeniden oluşturun.',
          );
        }
        if (t.mevcut.isNotEmpty && !hedefler.containsKey(key)) {
          throw StateError(
            'Mevcut plan için düzenleme veya yeni revizyon seçin.',
          );
        }
        final hedef = hedefler[key];
        final kayit = t.mevcut.where((k) => k.id == hedef).singleOrNull;
        if (hedef != null && (kayit == null || !kayit.durum.duzenlenebilir)) {
          throw StateError('Onaylı/arşiv plan değiştirilemez.');
        }
        sonuc.add(
          await _yaz(
            tx,
            t.istek.ogrenci,
            t.istek.dersId,
            t.icerik,
            t.mevcut,
            kayit,
          ),
        );
      }
      return sonuc;
    });
  }

  /// Yıllık planı veya havuzu yeniden okumadan kayıtlı kopyayı düzenler.
  Future<BepPlanKaydi> duzenlemeyiKaydet(
    BepOgrenci ogrenci,
    BepPlanDuzenleme degisiklik, {
    required bool yeniRevizyon,
  }) async {
    final kaynak = degisiklik.kayit;
    final icerik = degisiklik.onizle();
    final db = await LocalDatabase.instance.database;
    return db.transaction((tx) async {
      await BepSihirbazService(liste, ogrenci).dogrula(tx);
      if (kaynak.kayitId != ogrenci.kayitId ||
          !liste.dersler.any(
            (d) => d.sinifId == ogrenci.sinifId && d.dersId == kaynak.dersId,
          )) {
        throw StateError('Öğrenci veya ders değişti.');
      }
      final mevcut = await _kayitlar(tx, ogrenci.kayitId, kaynak.dersId);
      final k = mevcut.where((r) => r.id == kaynak.id).singleOrNull;
      if (k == null ||
          k.surum != kaynak.surum ||
          k.durum != kaynak.durum ||
          k.revizyon != kaynak.revizyon ||
          jsonEncode(k.icerik) != jsonEncode(kaynak.icerik)) {
        throw StateError('Plan değişti. Kaydı yeniden açın.');
      }
      if (!yeniRevizyon && !k.durum.duzenlenebilir) {
        throw StateError('Bu plan yalnız yeni revizyon olarak kaydedilebilir.');
      }
      return _yaz(
        tx,
        ogrenci,
        k.dersId,
        icerik,
        mevcut,
        yeniRevizyon ? null : k,
      );
    });
  }

  Future<BepPlanKaydi> _yaz(
    DatabaseExecutor tx,
    BepOgrenci ogrenci,
    int dersId,
    Map<String, dynamic> icerik,
    List<BepPlanKaydi> mevcut,
    BepPlanKaydi? kayit,
  ) async {
    final zaman = DateTime.now().toIso8601String();
    final veri = <String, Object?>{
      'IcerikJson': jsonEncode(icerik),
      'Durum':
          (bepPlanEksikleri(icerik).isEmpty
                  ? BepPlanDurumu.taslak
                  : BepPlanDurumu.eksik)
              .name,
      'Surum': (kayit?.surum ?? 0) + 1,
      'GuncellemeTarihi': zaman,
    };
    int id;
    if (kayit != null) {
      final adet = await tx.update(
        _tablo,
        veri,
        where: 'PlanId=? AND Surum=?',
        whereArgs: [kayit.id, kayit.surum],
      );
      if (adet != 1) throw StateError('Plan başka ekranda değişti.');
      id = kayit.id;
    } else {
      id = await tx.insert(_tablo, {
        ...veri,
        'OkulId': liste.baglam.okulId,
        'OgretmenProfilId': liste.baglam.ogretmenProfilId,
        'OgrenciSinifKayitId': ogrenci.kayitId,
        'DersId': dersId,
        'EgitimOgretimYili': liste.yil,
        'Revizyon': (mevcut.firstOrNull?.revizyon ?? 0) + 1,
        'OlusturmaTarihi': zaman,
      });
    }
    return BepPlanKaydi(
      (await tx.query(_tablo, where: 'PlanId=?', whereArgs: [id])).single,
    );
  }

  Future<void> durumDegistir(
    BepOgrenci o,
    BepPlanKaydi kayit,
    BepPlanDurumu durum,
  ) async {
    final db = await LocalDatabase.instance.database;
    await db.transaction((tx) async {
      await BepSihirbazService(liste, o).dogrula(tx);
      if (!liste.dersler.any(
        (d) => d.sinifId == o.sinifId && d.dersId == kayit.dersId,
      )) {
        throw StateError('Ders erişimi yok.');
      }
      final mevcut = (await _kayitlar(
        tx,
        o.kayitId,
        kayit.dersId,
      )).where((k) => k.id == kayit.id).singleOrNull;
      if (mevcut == null || mevcut.surum != kayit.surum) {
        throw StateError('Plan değişti.');
      }
      if (!mevcut.durum.duzenlenebilir ||
          ![
            BepPlanDurumu.onayBekliyor,
            BepPlanDurumu.onaylandi,
          ].contains(durum)) {
        throw StateError('Bu durum geçişi uygulanamaz.');
      }
      if (bepPlanEksikleri(mevcut.icerik).isNotEmpty) {
        throw StateError('Eksik plan onaya gönderilemez veya onaylanamaz.');
      }
      await tx.update(
        _tablo,
        {
          'Durum': durum.name,
          'Surum': kayit.surum + 1,
          'GuncellemeTarihi': DateTime.now().toIso8601String(),
        },
        where: 'PlanId=? AND Surum=?',
        whereArgs: [kayit.id, kayit.surum],
      );
    });
  }
}
