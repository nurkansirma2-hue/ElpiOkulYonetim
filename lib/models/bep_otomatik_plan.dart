import 'dart:convert';
import '../services/bep_planlari_service.dart';
import '../services/bep_sihirbaz_service.dart';
import 'bep_amac.dart';

enum BepPlanDurumu {
  taslak('Taslak'),
  eksik('Eksik bilgili'),
  onayBekliyor('Onay bekliyor'),
  onaylandi('Onaylandı'),
  arsivlendi('Arşivlendi');

  const BepPlanDurumu(this.ad);
  final String ad;
  bool get duzenlenebilir =>
      this == taslak || this == eksik || this == onayBekliyor;
}

class BepSatirSecimi {
  const BepSatirSecimi({
    this.destek,
    this.amacId,
    this.manuel,
    this.onay = false,
    this.baslangic,
    this.bitis,
    this.kaynakKazanim,
  });
  final BepDestek? destek;
  final int? amacId;
  final BepAmac? manuel;
  final bool onay;
  final String? baslangic, bitis;
  final String? kaynakKazanim;
}

class BepPlanIstegi {
  factory BepPlanIstegi.kayittan(BepOgrenci ogrenci, BepPlanKaydi k) {
    final p = k.icerik;
    return BepPlanIstegi(
      ogrenci: ogrenci,
      dersId: k.dersId,
      yillikPlanId: p['yillikPlanId'] as int?,
      alanlar: Map<String, String>.from(p['alanlar'] as Map),
      destek: Map<String, String>.from(
        p['destek'] as Map,
      ).map((a, b) => MapEntry(a, BepDestek.values.byName(b))),
      mudur: p['mudur'] as String,
      materyallerDogrulandi: p['materyallerDogrulandi'] == true,
      secimler: {
        for (final r in p['kazanimlar'] as List)
          r['kimlik'] as String: BepSatirSecimi(
            destek: BepDestek.values.byName(r['destek'] as String),
            manuel: r['amac'] == null
                ? null
                : BepAmac.fromMap(
                    {
                      ...Map<String, Object?>.from(r['amac'] as Map),
                      'AmacId': (r['amac'] as Map)['AmacId'] ?? 0,
                    },
                    [
                      for (final a in (r['amac'] as Map)['KisaAmaclar'] as List)
                        BepKisaAmac.fromMap(
                          Map<String, Object?>.from(a as Map),
                        ),
                    ],
                  ),
            onay: r['secimOnayi'] == true,
            baslangic: r['baslangic'] as String,
            bitis: r['bitis'] as String,
            kaynakKazanim: r['kazanim'] as String,
          ),
      },
    );
  }
  BepPlanIstegi({
    required this.ogrenci,
    required this.dersId,
    this.yillikPlanId,
    Map<String, String> alanlar = const {},
    Map<String, BepDestek> destek = const {},
    Map<String, BepDestek> kaynakliDestek = const {},
    Map<String, BepSatirSecimi> secimler = const {},
    this.mudur,
    this.materyallerDogrulandi = false,
  }) : alanlar = Map.unmodifiable(alanlar),
       destek = Map.unmodifiable(destek),
       kaynakliDestek = Map.unmodifiable(kaynakliDestek),
       secimler = Map.unmodifiable(secimler);
  factory BepPlanIstegi.sihirbaz(BepSihirbazService s, int dersId) {
    final g = s.girdiler[dersId]!;
    return BepPlanIstegi(
      ogrenci: s.ogrenci,
      dersId: dersId,
      yillikPlanId: g.planId,
      alanlar: g.alanlar,
      kaynakliDestek: g.kaynakliDestek,
    );
  }
  final BepOgrenci ogrenci;
  final int dersId;
  final int? yillikPlanId;
  final Map<String, String> alanlar;
  final Map<String, BepDestek> destek, kaynakliDestek;
  final Map<String, BepSatirSecimi> secimler;
  final String? mudur;
  final bool materyallerDogrulandi;
  String get anahtar => '${ogrenci.kayitId}:$dersId';
  BepPlanIstegi duzelt({
    int? yillikPlanId,
    Map<String, BepSatirSecimi>? secimler,
    Map<String, String>? alanlar,
    String? mudur,
    bool? materyallerDogrulandi,
  }) => BepPlanIstegi(
    ogrenci: ogrenci,
    dersId: dersId,
    yillikPlanId: yillikPlanId ?? this.yillikPlanId,
    alanlar: alanlar ?? this.alanlar,
    destek:
        this.yillikPlanId == null ||
            yillikPlanId == null ||
            yillikPlanId == this.yillikPlanId
        ? destek
        : const {},
    kaynakliDestek: kaynakliDestek,
    secimler: secimler ?? this.secimler,
    mudur: mudur ?? this.mudur,
    materyallerDogrulandi: materyallerDogrulandi ?? this.materyallerDogrulandi,
  );
}

class BepPlanKaydi {
  BepPlanKaydi(Map<String, Object?> row)
    : id = row['PlanId'] as int,
      surum = row['Surum'] as int,
      revizyon = row['Revizyon'] as int,
      dersId = row['DersId'] as int,
      kayitId = row['OgrenciSinifKayitId'] as int,
      durum = BepPlanDurumu.values.byName(row['Durum'] as String),
      guncellemeZamani = DateTime.tryParse(
        (row['GuncellemeTarihi'] ?? '').toString(),
      ),
      _json = row['IcerikJson'] as String;
  static const arsivMetaAnahtari = '_bepArsivV1';
  final int id, surum, revizyon, dersId, kayitId;
  final BepPlanDurumu durum;
  final DateTime? guncellemeZamani;
  final String _json;
  Map<String, dynamic> get _hamIcerik =>
      Map<String, dynamic>.from(jsonDecode(_json) as Map);
  Map<String, dynamic> get icerik => _hamIcerik..remove(arsivMetaAnahtari);

  BepPlanDurumu? get arsivOncesiDurum {
    if (durum != BepPlanDurumu.arsivlendi) return null;
    final deger = _hamIcerik[arsivMetaAnahtari];
    return BepPlanDurumu.values
        .where((d) => d != BepPlanDurumu.arsivlendi && d.name == deger)
        .firstOrNull;
  }
}

class BepOtomatikTaslak {
  BepOtomatikTaslak({
    required this.istek,
    required Map<String, Object?> icerik,
    required this.girdiOzeti,
    required List<BepPlanKaydi> mevcut,
    required Map<String, List<BepAmacEslesmesi>> adaylar,
  }) : _json = jsonEncode(icerik),
       mevcut = List.unmodifiable(mevcut),
       adaylar = Map.unmodifiable(
         adaylar.map(
           (k, v) => MapEntry(k, List<BepAmacEslesmesi>.unmodifiable(v)),
         ),
       );
  final BepPlanIstegi istek;
  final String _json, girdiOzeti;
  final List<BepPlanKaydi> mevcut;
  final Map<String, List<BepAmacEslesmesi>> adaylar;
  Map<String, dynamic> get icerik =>
      Map<String, dynamic>.from(jsonDecode(_json) as Map);
  List<String> get eksikler => bepPlanEksikleri(icerik);
  BepPlanDurumu get durum =>
      eksikler.isEmpty ? BepPlanDurumu.taslak : BepPlanDurumu.eksik;
}

/// Aynı doğrulama önizlemede, kayıtta ve durum değişiminde kullanılır.
List<String> bepPlanEksikleri(Map<String, dynamic> plan) {
  final errors = <String>[];
  for (final (key, label) in const [
    ('okul', 'Okul adı'),
    ('ogretmen', 'Öğretmen'),
    ('ogrenci', 'Öğrenci adı'),
    ('no', 'Okul numarası'),
    ('sinif', 'Sınıf ve şube'),
    ('ders', 'Ders'),
    ('yil', 'Eğitim yılı'),
    ('mudur', 'Okul müdürü'),
  ]) {
    if ((plan[key] ?? '').toString().trim().isEmpty) {
      errors.add('$label eksik.');
    }
  }
  if (plan['yillikPlanId'] == null) {
    errors.add('Yıllık plan bulunamadı veya seçilmedi.');
  }
  if (((plan['alanlar'] as Map?)?['performans'] ?? '')
      .toString()
      .trim()
      .isEmpty) {
    errors.add('Öğrencinin bu dersteki eğitsel performansı eksik.');
  }
  final rows = (plan['kazanimlar'] as List).cast<Map>();
  if (rows.isEmpty) errors.add('Yıllık planda kaynak kazanım bulunamadı.');
  final goals = <String>{};
  var degerlendirilmemis = 0, otomatikOnay = 0;
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i], prefix = '${i + 1}. kazanım';
    if (r['destek'] == 'bilinmiyor') {
      degerlendirilmemis++;
    }
    final a = r['amac'] as Map?;
    if (a == null) {
      errors.add('$prefix: amaç eşleşmesi veya manuel amaç seçimi yok.');
    }
    if (a != null) {
      if ((a['UzunAmac'] ?? '').toString().trim().isEmpty) {
        errors.add('$prefix: uzun dönemli amaç eksik.');
      }
      final shorts = (a['KisaAmaclar'] as List).cast<Map>();
      if (shorts.isEmpty) errors.add('$prefix: kısa dönemli amaç eksik.');
      for (final k in shorts) {
        for (final (key, label) in const [
          ('Metin', 'Kısa amaç'),
          ('Olcut', 'Başarı ölçütü'),
          ('Yontem', 'Öğretim yöntemi'),
          ('Materyal', 'Materyal'),
          ('Degerlendirme', 'Değerlendirme yöntemi'),
        ]) {
          if ((k[key] ?? '').toString().trim().isEmpty) {
            errors.add('$prefix: $label eksik.');
          }
        }
        final identity = '${a['UzunAmac']}:${k['Metin']}'
            .toLowerCase()
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (!goals.add(identity)) {
          errors.add(
            '$prefix: mükerrer amaç var; amaç seçimini gözden geçirin.',
          );
        }
      }
      if (r['secimOnayi'] != true) {
        if (r['otomatikOneri'] == true) {
          otomatikOnay++;
        } else {
          errors.add(
            '$prefix: kesin olmayan amaç önerisi öğretmen onayı bekliyor.',
          );
        }
      }
    }
    final start = bepPlanTarihi(r['baslangic'] as String?);
    final end = bepPlanTarihi(r['bitis'] as String?);
    if (start == null || end == null || end.isBefore(start)) {
      errors.add('$prefix: başlangıç/bitiş tarihi eksik veya geçersiz.');
    }
  }
  if (degerlendirilmemis > 0) {
    errors.add(
      '$degerlendirilmemis kazanımın destek düzeyi henüz değerlendirilmedi. Amaçlar öneridir; performans gözlemiyle uygun düzey seçilmeli.',
    );
  }
  if (otomatikOnay > 0) {
    errors.add(
      '$otomatikOnay amaç yıllık kazanımlardan otomatik önerildi; öğretmen uygunluk değerlendirmesi bekliyor.',
    );
  }
  if (plan['materyallerDogrulandi'] != true) {
    errors.add(
      'Materyallerin okulda kullanılabilirliği öğretmen tarafından doğrulanmalı.',
    );
  }
  return errors.toSet().toList();
}

DateTime? bepPlanTarihi(String? value) {
  if (value == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return null;
  }
  final d = DateTime.tryParse(value);
  return d != null && d.toIso8601String().startsWith(value) ? d : null;
}
