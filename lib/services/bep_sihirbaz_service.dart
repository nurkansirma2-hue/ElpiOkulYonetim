import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import '../database/local_database.dart';
import '../database/ders_programi_surumu.dart';
import 'bep_planlari_service.dart';
import 'bireysel_okul_bilgi_service.dart';
import 'bireysel_yillik_plan_service.dart';

const bepAlanlar = {
  'performans': 'Mevcut performans',
  'guclu': 'Güçlü yönleri',
  'beceri': 'Geliştirilmesi gereken becerileri',
  'ortam': 'Eğitim ortamı düzenlemeleri',
  'not': 'Öğretmen açıklamaları',
};

enum BepDestek {
  bilinmiyor('Henüz değerlendirilmedi'),
  yogun('Yoğun destekle yapabiliyor'),
  kismi('Kısmi destekle yapabiliyor'),
  bagimsiz('Bağımsız yapabiliyor');

  const BepDestek(this.etiket);
  final String etiket;
}

typedef BepKaynakKazanim = ({
  String kimlik,
  String imza,
  String metin,
  String hafta,
});
List<BepKaynakKazanim> bepKaynakKazanimlari(
  int planId,
  Map<String, Object?> satir,
) {
  final asil = (satir['Kazanim'] ?? '').toString().trim();
  final metinler = const LineSplitter()
      .convert(asil.isEmpty ? (satir['OgrenmeCiktisi'] ?? '').toString() : asil)
      .map((k) => k.trim())
      .where((k) => k.isNotEmpty)
      .toList();
  final hafta = satir['HaftaNo']?.toString() ?? '';
  final bas = satir['BaslangicTarihi']?.toString() ?? '';
  final son = satir['BitisTarihi']?.toString() ?? '';
  final tarih = bas.isNotEmpty && son.isNotEmpty
      ? '$bas – $son'
      : satir['TarihAraligi']?.toString().trim() ?? '';
  return [
    for (var no = 0; no < metinler.length; no++)
      (
        kimlik: '$planId:${satir['YillikPlanDetayId']}:$no',
        imza: sha256
            .convert(
              utf8.encode(
                jsonEncode([
                  planId,
                  satir['YillikPlanDetayId'],
                  no,
                  hafta,
                  bas,
                  son,
                  satir['TarihAraligi'],
                  satir['Konu'],
                  satir['IcerikCercevesi'],
                  satir['GuncellemeTarihi'],
                  metinler[no],
                ]),
              ),
            )
            .toString(),
        metin: metinler[no],
        hafta: [
          if (hafta.isNotEmpty) 'Hafta $hafta',
          if (tarih.isNotEmpty) tarih,
        ].join(' • '),
      ),
  ];
}

typedef BepKaynak = ({
  int id,
  String ad,
  int konu,
  List<BepKaynakKazanim> kazanim,
  String tarih,
});

class BepGirdi {
  BepGirdi(this.ders);
  final BepDers ders;
  List<BepKaynak> kaynaklar = [];
  int? planId;
  int surum = 0;
  final alanlar = <String, String>{};
  // Eski metin-temelli gözlemler saklanır fakat yeni kaynağa aktarılmaz.
  final eskiDestek = <String, String>{};
  final kaynakliDestek = <String, BepDestek>{};
  BepDestek destekGetir(BepKaynakKazanim k) =>
      kaynakliDestek[k.imza] ?? BepDestek.bilinmiyor;
  void destekSec(BepKaynakKazanim k, BepDestek deger) {
    if (plan?.kazanim.any((r) => r.imza == k.imza) ?? false) {
      kaynakliDestek[k.imza] = deger;
    }
  }

  bool get eskiGozlemVar =>
      eskiDestek.isNotEmpty ||
      kaynakliDestek.entries.any(
        (e) =>
            e.value != BepDestek.bilinmiyor &&
            !(plan?.kazanim.any((r) => r.imza == e.key) ?? false),
      );
  BepKaynak? get plan => kaynaklar.where((p) => p.id == planId).singleOrNull;
}

class BepSihirbazService {
  BepSihirbazService(this.liste, this.ogrenci);
  final BepListe liste;
  final BepOgrenci ogrenci;
  String mudur = '';
  int? seviye;
  final girdiler = <int, BepGirdi>{};

  Future<void> yukle() async {
    final db = await LocalDatabase.instance.database;
    await db.transaction((tx) async {
      await dogrula(tx);
      final b = liste.baglam;
      mudur = (await BireyselOkulBilgiService.raporMuduruGetir(
        tx,
        b.ogretmenProfilId,
        b.okulAdi,
      )).mudur;
      for (final d in liste.dersler.where(
        (d) => d.sinifId == ogrenci.sinifId,
      )) {
        final g = girdiler.putIfAbsent(d.dersId, () => BepGirdi(d));
        if (!basladi) {
          final row = (await tx.query(
            'BepPlanTaslak',
            where: _kosul,
            whereArgs: _anahtar(g),
          )).singleOrNull;
          if (row != null) {
            g.surum = row['Surum'] as int;
            g.planId = row['YillikPlanId'] as int?;
            final veri = jsonDecode(row['IcerikJson'] as String) as Map;
            g.alanlar.addAll(Map<String, String>.from(veri['alanlar']));
            g.eskiDestek.addAll(
              Map<String, String>.from(veri['destek'] as Map? ?? {}),
            );
            for (final item in (veri['kaynakliDestek'] as Map? ?? {}).entries) {
              g.kaynakliDestek[item.key as String] = BepDestek.values.byName(
                item.value as String,
              );
            }
          }
        }
        g.kaynaklar = await _planlar(tx, d);
        if (g.planId != null && g.plan == null) g.planId = null;
        if (g.planId == null && g.kaynaklar.length == 1) {
          g.planId = g.kaynaklar.single.id;
        }
      }
    });
    basladi = true;
  }

  bool basladi = false;
  static const _kosul =
      'OgretmenProfilId=? AND OgrenciSinifKayitId=? AND DersId=?';
  List<int> _anahtar(BepGirdi g) => [
    liste.baglam.ogretmenProfilId,
    ogrenci.kayitId,
    g.ders.dersId,
  ];
  Future<void> kaydet(Set<int> secim) async {
    if (!basladi || secim.isEmpty) {
      throw StateError('Ders seçin.');
    }
    final db = await LocalDatabase.instance.database;
    await db.transaction((tx) async {
      await dogrula(tx);
      for (final id in secim) {
        final g = girdiler[id]!;
        if (liste.satirlar.any(
          (r) =>
              r.ogrenciId == ogrenci.id &&
              r.ders.dersId == id &&
              r.durum == BepDurum.hazir,
        )) {
          throw StateError('Plan hazır.');
        }
        if (g.planId != null) {
          final yeni = (await _planlar(
            tx,
            g.ders,
          )).where((p) => p.id == g.planId).singleOrNull;
          if (yeni == null ||
              g.plan == null ||
              jsonEncode(yeni.kazanim.map((k) => k.imza).toList()) !=
                  jsonEncode(g.plan!.kazanim.map((k) => k.imza).toList()) ||
              yeni.tarih != g.plan!.tarih) {
            throw StateError('Yıllık plan değişti.');
          }
        }
        final veri = {
          'YillikPlanId': g.planId,
          'Surum': g.surum + 1,
          'IcerikJson': jsonEncode({
            'alanlar': g.alanlar,
            'destek': g.eskiDestek,
            'kaynakliDestek': g.kaynakliDestek.map(
              (k, v) => MapEntry(k, v.name),
            ),
          }),
        };
        if (g.surum == 0) {
          await tx.insert('BepPlanTaslak', {
            'OgretmenProfilId': liste.baglam.ogretmenProfilId,
            'OgrenciSinifKayitId': ogrenci.kayitId,
            'DersId': id,
            ...veri,
          });
        } else if (await tx.update(
              'BepPlanTaslak',
              veri,
              where: '$_kosul AND Surum=?',
              whereArgs: [..._anahtar(g), g.surum],
            ) !=
            1) {
          throw StateError('Taslak başka ekranda değişti.');
        }
      }
    });
    for (final id in secim) {
      girdiler[id]!.surum++;
    }
  }

  Future<void> dogrula(DatabaseExecutor tx) async {
    await const BepPlanlariService().kapsamDogrula(tx, liste);
    final satirlar = await tx.rawQuery(
      '''
SELECT DISTINCT s.SinifSeviyesi, dp.DersId FROM OgrenciSinifKayit k
JOIN SinifSube s ON s.SinifSubeId=k.SinifSubeId AND s.Aktif=1 AND s.EgitimOgretimYili=k.EgitimOgretimYili
JOIN Ogrenci o ON o.OgrenciId=k.OgrenciId AND o.Aktif=1
JOIN ${DersProgramiSurumu.kapsamSql()} dp ON dp.SinifSubeId=s.SinifSubeId AND dp.Aktif=1 AND dp.EgitimOgretimYili=k.EgitimOgretimYili
JOIN Ders d ON d.DersId=dp.DersId AND d.Aktif=1
WHERE k.OgrenciSinifKayitId=? AND k.OgrenciId=? AND k.SinifSubeId=? AND k.Aktif=1 AND k.BepMi=1
AND dp.OgretmenProfilId=? AND k.EgitimOgretimYili=?''',
      [
        ogrenci.kayitId,
        ogrenci.id,
        ogrenci.sinifId,
        liste.baglam.ogretmenProfilId,
        liste.yil,
      ],
    );
    if (satirlar.isEmpty ||
        !satirlar
            .map((s) => s['DersId'])
            .toSet()
            .containsAll(
              liste.dersler
                  .where((d) => d.sinifId == ogrenci.sinifId)
                  .map((d) => d.dersId),
            )) {
      throw StateError('Atama değişti.');
    }
    seviye =
        satirlar.first['SinifSeviyesi'] as int? ??
        int.tryParse(RegExp(r'^\d+').stringMatch(ogrenci.sinif) ?? '');
  }

  Future<List<BepKaynak>> _planlar(DatabaseExecutor tx, BepDers d) async {
    final rows = await tx.rawQuery(
      '''
SELECT p.YillikPlanId,p.Aciklama,p.EgitimOgretimYili,t.YillikPlanDetayId,t.HaftaNo,t.GuncellemeTarihi,t.Konu,t.IcerikCercevesi,t.Kazanim,t.OgrenmeCiktisi,t.BaslangicTarihi,t.BitisTarihi,t.TarihAraligi
FROM YillikPlan p JOIN YillikPlanDetay t ON t.YillikPlanId=p.YillikPlanId AND t.Aktif=1
WHERE p.Aktif=1 AND p.DersId=? AND p.OgretmenProfilId=? AND (p.SinifSubeId IS NULL OR p.SinifSubeId=?)
AND (p.SinifSeviyesi=? OR (p.SinifSeviyesi IS NULL AND p.SinifSubeId=?))
ORDER BY p.YillikPlanId,t.HaftaNo,t.YillikPlanDetayId''',
      [d.dersId, liste.baglam.ogretmenProfilId, d.sinifId, seviye, d.sinifId],
    );
    const yil = BireyselYillikPlanService.egitimOgretimYiliniNormalizeEt;
    final grup = <int, List<Map<String, Object?>>>{};
    for (final r in rows) {
      if (yil(r['EgitimOgretimYili'] as String) == yil(liste.yil)) {
        (grup[r['YillikPlanId'] as int] ??= []).add(r);
      }
    }
    return grup.entries.map((e) {
      List<String> deger(String alan, [String? yedek]) => e.value
          .map((r) {
            final s = r[alan]?.toString().trim() ?? '';
            return s.isEmpty ? r[yedek]?.toString().trim() ?? '' : s;
          })
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList();
      final ilk = deger('BaslangicTarihi')..sort(),
          son = deger('BitisTarihi')..sort(),
          aralik = deger('TarihAraligi');
      final ad = deger(
        'Aciklama',
      ).firstOrNull?.replaceFirst('Import dosyası: ', '');
      return (
        id: e.key,
        ad: ad ?? 'Yıllık plan #${e.key}',
        konu: deger('Konu', 'IcerikCercevesi').length,
        kazanim: [
          for (final satir in e.value) ...bepKaynakKazanimlari(e.key, satir),
        ],
        tarih: ilk.isNotEmpty && son.isNotEmpty
            ? '${ilk.first} – ${son.last}'
            : aralik.isEmpty
            ? 'Tarih belirtilmemiş'
            : {aralik.first, aralik.last}.join(' – '),
      );
    }).toList();
  }
}
