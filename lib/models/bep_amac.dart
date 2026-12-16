import 'dart:convert';
import 'ortak_import.dart';

enum BepAmacDestek {
  yogun('Yoğun destekli'),
  kismi('Kısmi destekli'),
  bagimsiz('Bağımsız');

  const BepAmacDestek(this.ad);
  final String ad;
}

enum BepAmacOnay {
  oneri('Öneri'),
  onayli('Öğretmen onaylı'),
  ornek('Örnek');

  const BepAmacOnay(this.ad);
  final String ad;
}

class BepKisaAmac {
  const BepKisaAmac({
    required this.metin,
    required this.destek,
    this.olcut = '',
    this.yontem = '',
    this.materyal = '',
    this.degerlendirme = '',
  });
  final String metin, olcut, yontem, materyal, degerlendirme;
  final BepAmacDestek destek;
  Map<String, Object?> toMap() => {
    'Metin': metin.trim(),
    'Destek': destek.name,
    'Olcut': olcut.trim(),
    'Yontem': yontem.trim(),
    'Materyal': materyal.trim(),
    'Degerlendirme': degerlendirme.trim(),
  };
  factory BepKisaAmac.fromMap(Map<String, Object?> r) => BepKisaAmac(
    metin: r['Metin'] as String,
    destek: BepAmacDestek.values.byName(r['Destek'] as String),
    olcut: r['Olcut'] as String,
    yontem: r['Yontem'] as String,
    materyal: r['Materyal'] as String,
    degerlendirme: r['Degerlendirme'] as String,
  );
}

/// Bir plan bu anlık kopyayı saklar; havuz kaydına canlı başvuru yapmaz.
class BepAmac {
  BepAmac({
    this.id,
    this.surum = 0,
    required this.dersId,
    required this.seviye,
    this.alan = '',
    this.konu = '',
    required this.kazanim,
    this.kaynakKimligi = '',
    this.kaynakTuru = 'manuel',
    required this.kaynakBilgisi,
    required this.uzunAmac,
    this.ortam = '',
    this.onay = BepAmacOnay.oneri,
    this.aktif = true,
    required List<BepKisaAmac> kisalar,
  }) : kisalar = List.unmodifiable(kisalar);
  final int? id;
  final int surum, dersId, seviye;
  final String alan,
      konu,
      kazanim,
      kaynakKimligi,
      kaynakTuru,
      kaynakBilgisi,
      uzunAmac,
      ortam;
  final BepAmacOnay onay;
  final bool aktif;
  final List<BepKisaAmac> kisalar;
  String get anahtar => jsonEncode([
    dersId,
    seviye,
    importNormalize(kazanim),
    importNormalize(uzunAmac),
  ]);
  Map<String, Object?> toMap() => {
    'DersId': dersId,
    'SinifSeviyesi': seviye,
    'Alan': alan.trim(),
    'Konu': konu.trim(),
    'KaynakKazanim': kazanim.trim(),
    'KaynakKimligi': kaynakKimligi,
    'KaynakTuru': kaynakTuru,
    'KaynakBilgisi': kaynakBilgisi.trim(),
    'UzunAmac': uzunAmac.trim(),
    'Ortam': ortam.trim(),
    'Onay': onay.name,
    'Aktif': aktif ? 1 : 0,
    'Anahtar': anahtar,
  };
  Map<String, Object?> anlikKopya() => {
    ...toMap(),
    'AmacId': id,
    'Surum': surum,
    'KisaAmaclar': kisalar.map((k) => k.toMap()).toList(),
  };
  factory BepAmac.fromMap(Map<String, Object?> r, List<BepKisaAmac> kisalar) =>
      BepAmac(
        id: r['AmacId'] as int,
        surum: r['Surum'] as int,
        dersId: r['DersId'] as int,
        seviye: r['SinifSeviyesi'] as int,
        alan: r['Alan'] as String,
        konu: r['Konu'] as String,
        kazanim: r['KaynakKazanim'] as String,
        kaynakKimligi: r['KaynakKimligi'] as String,
        kaynakTuru: r['KaynakTuru'] as String,
        kaynakBilgisi: r['KaynakBilgisi'] as String,
        uzunAmac: r['UzunAmac'] as String,
        ortam: r['Ortam'] as String,
        onay: BepAmacOnay.values.byName(r['Onay'] as String),
        aktif: r['Aktif'] == 1,
        kisalar: kisalar,
      );
}

typedef BepKazanimKaynagi = ({
  int dersId,
  String ders,
  int seviye,
  String konu,
  String kazanim,
  String kimlik,
  String bilgi,
  String yontem,
  String materyal,
  String degerlendirme,
});

class BepAmacEslesmesi {
  BepAmacEslesmesi(this.amac, this.kisalar, this.kesin, this.neden);
  final BepAmac amac;
  final List<BepKisaAmac> kisalar;
  final bool kesin;
  final String neden;
}
