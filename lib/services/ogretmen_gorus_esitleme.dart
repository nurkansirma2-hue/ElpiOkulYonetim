import 'package:flutter/foundation.dart' show mapEquals;

/// Bir Google yanıtı sınıf görüşünü ve öğrenci kimliğine göre görüşleri taşır.
/// Eksik yanıt silme değildir. Boşaltılmış tek görüş ise güncel yanıta yansır.
List<Map<String, dynamic>> gorusleriBirlestir({
  required Iterable<Map> onceki,
  required Iterable<Map> gelen,
  required Set<String> silinen,
  required Set<String> ogrenciler,
}) {
  final kayitlar = <String, Map<String, dynamic>>{};
  DateTime? tarih(Map y) => DateTime.tryParse('${y['tarih']}')?.toUtc();
  for (final y in onceki.followedBy(gelen)) {
    final id = y['responseId'];
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Geçersiz yanıt kimliği.');
    }
    if (silinen.contains(id)) continue;
    final detay = y['ogrenciler'];
    if (detay is! Map ||
        detay.entries.any(
          (e) => !ogrenciler.contains(e.key) || e.value is! String,
        )) {
      throw const FormatException('Öğrenci görüşü form kapsamı dışında.');
    }
    final eski = kayitlar[id];
    if (eski != null) {
      final zaman = tarih(eski), yeni = tarih(y);
      if (zaman != null && (yeni == null || yeni.isBefore(zaman))) continue;
      if (mapEquals(eski['ogrenciler'] as Map, detay) &&
          mapEquals(
            {...eski}..remove('ogrenciler'),
            {...y}..remove('ogrenciler'),
          )) {
        continue;
      }
    }
    kayitlar[id] = {
      ...Map<String, dynamic>.from(y),
      'ogrenciler': {
        for (final e in detay.entries)
          if ((e.value as String).trim().isNotEmpty) e.key as String: e.value,
      },
    };
  }
  return kayitlar.values.toList();
}

typedef GorusSayilari = ({int yeni, int degisen, int ayni, int ogrenci});

GorusSayilari gorusSayilari(Iterable<Map> eski, Iterable<Map> guncel) {
  final ogrenciler = <String>{};
  Map<(String, String), String> metinler(Iterable<Map> liste) {
    final sonuc = <(String, String), String>{};
    for (final y in liste) {
      final id = y['responseId'] as String;
      final genel = y['sinifGorusu'];
      if (genel is String && genel.trim().isNotEmpty) sonuc[(id, '')] = genel;
      for (final e in (y['ogrenciler'] as Map).entries) {
        if ((e.value as String).trim().isEmpty) continue;
        sonuc[(id, e.key as String)] = e.value as String;
      }
    }
    return sonuc;
  }

  final once = metinler(eski), sonra = metinler(guncel);
  var yeni = 0, ayni = 0;
  for (final e in sonra.entries) {
    if (e.key.$2.isNotEmpty) ogrenciler.add(e.key.$2);
    if (!once.containsKey(e.key)) yeni++;
    if (once[e.key] == e.value) ayni++;
  }
  return (
    yeni: yeni,
    degisen: once.length - ayni,
    ayni: ayni,
    ogrenci: ogrenciler.length,
  );
}
