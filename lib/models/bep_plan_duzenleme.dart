import 'dart:convert';

import '../services/bep_sihirbaz_service.dart';
import 'bep_amac.dart';
import 'bep_otomatik_plan.dart';

/// Sadece öğretmenin değiştirebildiği alanlar. Kimlikler ve kaynaklar
/// her önizlemede aynı kayıtlı revizyondan alınır.
class BepPlanDuzenleme {
  BepPlanDuzenleme(this.kayit) {
    final p = kayit.icerik;
    mudur = p['mudur'] as String;
    alanlar = Map<String, String>.from(p['alanlar'] as Map);
    materyallerDogrulandi = p['materyallerDogrulandi'] == true;
    satirlar = List.unmodifiable([
      for (final r in p['kazanimlar'] as List) BepKazanimDuzenleme(r),
    ]);
  }
  final BepPlanKaydi kayit;
  late String mudur;
  late final Map<String, String> alanlar;
  late bool materyallerDogrulandi;
  late final List<BepKazanimDuzenleme> satirlar;

  Map<String, dynamic> onizle() {
    final p = kayit.icerik;
    p['mudur'] = mudur.trim();
    for (final key in bepAlanlar.keys) {
      if (alanlar.containsKey(key)) {
        (p['alanlar'] as Map)[key] = alanlar[key]!.trim();
      }
    }
    p['materyallerDogrulandi'] = materyallerDogrulandi;
    for (final (i, s) in satirlar.indexed) {
      final r = (p['kazanimlar'] as List)[i] as Map;
      r['baslangic'] = s.baslangic.trim();
      r['bitis'] = s.bitis.trim();
      if (r['destek'] != s.destek.name) {
        r['destek'] = s.destek.name;
        (p['destek'] as Map)[r['kazanim']] = s.destek.name;
      }
      r['secimOnayi'] = s.onay && s.amacVar;
      if (!s.amacVar) {
        r['amac'] = null;
        continue;
      }
      final eski = r['amac'] as Map?;
      if (s.destek == BepDestek.bilinmiyor) {
        // Otomatik önerinin üç destek seçeneği, gözlem yapılmadan da
        // taslakta korunabilir. Öğrenci desteği veya amaç onayı varsayılmaz.
        if (eski != null &&
            !s.onay &&
            eski['UzunAmac'] == s.uzun &&
            jsonEncode([
                  for (final a in eski['KisaAmaclar'] as List)
                    {
                      for (final key in BepKisaDuzenleme.etiketler.keys)
                        key: a[key],
                    },
                ]) ==
                jsonEncode(s.kisalar.map((k) => k.alanlar).toList())) {
          continue;
        }
        throw StateError('Amaç eklemeden önce destek düzeyini seçin.');
      }
      final alternatifSecimi =
          r['otomatikOneri'] == true &&
          ((kayit.icerik['kazanimlar'] as List)[i] as Map)['destek'] ==
              'bilinmiyor';
      final kisalar = [
        for (final k in s.kisalar)
          if (!alternatifSecimi ||
              k.kaynakDestek == null ||
              k.kaynakDestek == s.destek.name)
            k.amac(s.destek),
      ];
      if (eski != null &&
          eski['UzunAmac'] == s.uzun &&
          jsonEncode(eski['KisaAmaclar']) ==
              jsonEncode(kisalar.map((k) => k.toMap()).toList())) {
        continue;
      }

      // Kişiselleştirilmiş amaç, havuzdaki onaylı kaydın kimliğini taşımaz.
      final seviye =
          eski?['SinifSeviyesi'] as int? ??
          (p['yillikPlan'] as Map?)?['SinifSeviyesi'] as int? ??
          int.tryParse(RegExp(r'^\d+').stringMatch(p['sinif'] as String) ?? '');
      if (seviye == null) throw StateError('Sınıf seviyesi belirlenemedi.');
      final amac = BepAmac(
        dersId: kayit.dersId,
        seviye: seviye,
        kazanim: s.kazanim,
        konu: r['konu'] as String,
        kaynakKimligi: r['kimlik'] as String,
        alan: eski?['Alan'] as String? ?? '',
        ortam: eski?['Ortam'] as String? ?? '',
        kaynakBilgisi: 'Plan düzenleyici • Revizyon ${kayit.revizyon}',
        uzunAmac: s.uzun,
        kisalar: kisalar,
      ).anlikKopya();
      r['amac'] = amac;
      if (eski != null) r['ilkAmac'] ??= eski;
    }
    return p;
  }
}

class BepKazanimDuzenleme {
  BepKazanimDuzenleme(Map r)
    : kazanim = r['kazanim'] as String,
      hafta = r['hafta'],
      baslangic = r['baslangic'] as String,
      bitis = r['bitis'] as String,
      destek = BepDestek.values.byName(r['destek'] as String),
      onay = r['secimOnayi'] == true {
    final a = r['amac'] as Map?;
    uzun = a?['UzunAmac'] as String? ?? '';
    for (final k in a?['KisaAmaclar'] as List? ?? []) {
      kisalar.add(BepKisaDuzenleme(k));
    }
  }
  final String kazanim;
  final int? hafta;
  String baslangic, bitis;
  late String uzun;
  BepDestek destek;
  bool onay;
  final kisalar = <BepKisaDuzenleme>[];
  bool get amacVar => uzun.trim().isNotEmpty || kisalar.isNotEmpty;
}

class BepKisaDuzenleme {
  BepKisaDuzenleme([Map? veri])
    : kaynakDestek = veri?['Destek'] as String?,
      alanlar = {for (final k in etiketler.keys) k: veri?[k] as String? ?? ''};
  final String? kaynakDestek;
  static const etiketler = {
    'Metin': 'Kısa dönemli amaç',
    'Olcut': 'Başarı ölçütü',
    'Yontem': 'Öğretim yöntemi',
    'Materyal': 'Materyal',
    'Degerlendirme': 'Değerlendirme yöntemi',
  };
  final Map<String, String> alanlar;
  BepKisaAmac amac(BepDestek destek) =>
      BepKisaAmac.fromMap({...alanlar, 'Destek': destek.name});
}
