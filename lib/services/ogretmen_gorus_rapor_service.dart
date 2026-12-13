import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Formu ve ham yanıtları değiştirmeyen, toplantı kapsamlı çıktı anlık görüntüsü.
class OgretmenGorusRaporu {
  OgretmenGorusRaporu({
    required this.okul,
    required this.sinif,
    required this.yil,
    required this.toplanti,
    required List<Map<String, dynamic>> yanitlar,
    required List<Map> ogrenciler,
  }) : yanitlar = List.unmodifiable(
         yanitlar.map(
           (y) => Map<String, dynamic>.unmodifiable({
             ...y,
             'ogrenciler': Map<String, dynamic>.unmodifiable(
               Map<String, dynamic>.from(y['ogrenciler'] as Map? ?? {}),
             ),
           }),
         ),
       ),
       ogrenciler = List.unmodifiable(
         ogrenciler.map(
           (o) => Map<String, dynamic>.unmodifiable({
             'id': o['id'],
             'no': o['no'],
             'ad': o['ad'],
           }),
         ),
       );
  final String okul, sinif, yil, toplanti;
  final List<Map<String, dynamic>> yanitlar, ogrenciler;
  static String metin(Object? v) => v?.toString().trim() ?? '';
  static Map gorusler(Map y) => y['ogrenciler'] as Map? ?? {};
  static String ogretmenDers(Map y) => [
    metin(y['ogretmen']),
    metin(y['ders']),
  ].where((s) => s.isNotEmpty).join(' • ');

  static String _turkce(String s) =>
      s.trim().replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();
  static int _karsilastir(String a, String b) {
    const alfabe = 'abcçdefgğhıijklmnoöprsştuüvyz';
    final x = _turkce(a).runes.toList(), y = _turkce(b).runes.toList();
    for (var i = 0; i < x.length && i < y.length; i++) {
      int sira(int rune) {
        final index = alfabe.indexOf(String.fromCharCode(rune));
        return index < 0 ? rune + alfabe.length : index;
      }

      final c = sira(x[i]).compareTo(sira(y[i]));
      if (c != 0) return c;
    }
    return x.length.compareTo(y.length);
  }

  List<Map<String, dynamic>> siraliYanitlar(Set<int> secilenler) {
    final ids = secilenler.where((i) => i >= 0 && i < yanitlar.length).toList();
    ids.sort((a, b) {
      final ad = _karsilastir(
        metin(yanitlar[a]['ogretmen']),
        metin(yanitlar[b]['ogretmen']),
      );
      if (ad != 0) return ad;
      final ders = _karsilastir(
        metin(yanitlar[a]['ders']),
        metin(yanitlar[b]['ders']),
      );
      return ders != 0 ? ders : a.compareTo(b);
    });
    return ids.map((i) => yanitlar[i]).toList();
  }

  List<Map<String, dynamic>> gorusluOgrenciler(Set<int> secilenler) {
    final rows = siraliYanitlar(secilenler);
    final result = ogrenciler
        .where(
          (o) => rows.any((y) => metin(gorusler(y)['${o['id']}']).isNotEmpty),
        )
        .toList();
    result.sort((a, b) {
      final no = (int.tryParse(metin(a['no'])) ?? 999999999).compareTo(
        int.tryParse(metin(b['no'])) ?? 999999999,
      );
      return no != 0 ? no : _karsilastir(metin(a['ad']), metin(b['ad']));
    });
    return result;
  }

  Future<Uint8List> pdf({
    required Set<int> secilenler,
    required bool sinifGorusleri,
    required bool ogrenciGorusleri,
    bool ogretmeneGore = true,
    bool imzaAlani = false,
    String? ogrenciId,
    bool ogrencilerAyriSayfada = true,
  }) async {
    final rows = siraliYanitlar(secilenler);
    final tekOgrenci = ogrenciId != null;
    if (tekOgrenci && !ogrenciler.any((o) => '${o['id']}' == ogrenciId)) {
      throw StateError('Öğrenci bu raporun toplantı kapsamında bulunmuyor.');
    }
    final ogrenciListesi = gorusluOgrenciler(
      secilenler,
    ).where((o) => !tekOgrenci || '${o['id']}' == ogrenciId).toList();
    final ogretmenDuzeni = ogretmeneGore && !tekOgrenci;
    if (rows.isEmpty ||
        (ogretmenDuzeni && !sinifGorusleri && !ogrenciGorusleri)) {
      throw StateError(
        'Rapor için en az bir yanıt ve bir içerik bölümü seçin.',
      );
    }
    if (!ogretmenDuzeni && ogrenciListesi.isEmpty) {
      throw StateError('Seçilen kapsamda öğrenciye özel görüş bulunmuyor.');
    }
    final normal = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final kalin = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
    );
    final belge = pw.Document();
    const mavi = PdfColor.fromInt(0xff17477a);
    pw.Widget baslik(String s) => pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 12, bottom: 8),
      padding: const pw.EdgeInsets.all(7),
      color: const PdfColor.fromInt(0xffe5eef8),
      child: pw.Text(
        s,
        style: pw.TextStyle(color: mavi, fontWeight: pw.FontWeight.bold),
      ),
    );
    // Her paragraf bağımsız bir sayfa öğesi; uzun tek yanıt sayfayı aşamaz.
    Iterable<String> bol(String value) sync* {
      var kalan = value;
      while (kalan.isNotEmpty) {
        var son = kalan.length > 450
            ? kalan.lastIndexOf(' ', 450)
            : kalan.length;
        if (son <= 0) son = kalan.length > 450 ? 450 : kalan.length;
        if (son < kalan.length &&
            kalan.codeUnitAt(son - 1) >= 0xD800 &&
            kalan.codeUnitAt(son - 1) <= 0xDBFF) {
          son--;
        }
        yield kalan.substring(0, son);
        kalan = kalan.substring(son).trimLeft();
      }
    }

    Iterable<pw.Widget> paragraflar(String value) => bol(value).map(
      (s) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Text(
          s,
          style: const pw.TextStyle(fontSize: 10, lineSpacing: 2),
        ),
      ),
    );
    pw.Widget hucre(String s, {bool kalin = false}) => pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        s,
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: kalin ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
    pw.Widget imza(String ad) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 12, bottom: 16),
      alignment: pw.Alignment.centerRight,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            ad,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            'İmza: ..................................',
            style: const pw.TextStyle(fontSize: 10),
          ),
        ],
      ),
    );
    pw.Widget tablo(Map y) => pw.Table(
      border: pw.TableBorder.all(color: PdfColors.blueGrey200, width: .5),
      columnWidths: {
        0: const pw.FlexColumnWidth(1),
        1: const pw.FlexColumnWidth(2.3),
      },
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xffe5eef8),
          ),
          children: [
            hucre('Öğrenci', kalin: true),
            hucre('Görüş', kalin: true),
          ],
        ),
        for (final o in ogrenciListesi)
          for (final parca in bol(metin(gorusler(y)['${o['id']}'])))
            pw.TableRow(
              children: [
                hucre('${metin(o['no'])} • ${metin(o['ad'])}'),
                hucre(parca),
              ],
            ),
      ],
    );
    final gruplar = <String, List<Map<String, dynamic>>>{};
    for (var i = 0; i < rows.length; i++) {
      final y = rows[i];
      final ad = metin(y['ogretmen']);
      final kimlik = metin(y['ogretmenId']);
      final key = kimlik.isNotEmpty
          ? 'id:$kimlik'
          : ad.isEmpty
          ? 'yanit:$i'
          : _turkce(ad);
      gruplar.putIfAbsent(key, () => []).add(y);
    }
    belge.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        maxPages: 500,
        theme: pw.ThemeData.withFont(base: normal, bold: kalin),
        header: (_) => pw.Column(
          children: [
            pw.Text(
              'ÖĞRETMEN GÖRÜŞLERİ RAPORU',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 17,
                color: mavi,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              '$sinif • $yil • $toplanti',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 6),
            pw.Divider(color: mavi),
          ],
        ),
        footer: (c) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Gizli • Rehberlik amacıyla kullanım',
              style: const pw.TextStyle(fontSize: 8),
            ),
            pw.Text(
              'Sayfa ${c.pageNumber} / ${c.pagesCount}',
              style: const pw.TextStyle(fontSize: 8),
            ),
          ],
        ),
        build: (_) => [
          pw.Text(okul, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(
            ogretmenDuzeni
                ? 'Öğretmene göre • ${gruplar.length} öğretmen'
                : 'Öğrenciye göre görüş raporu',
            style: const pw.TextStyle(fontSize: 9),
          ),
          if (ogretmenDuzeni)
            for (final grup in gruplar.values) ...[
              baslik(metin(grup.first['ogretmen'])),
              for (final y in grup) ...[
                if (metin(y['ders']).isNotEmpty)
                  pw.Text(
                    metin(y['ders']),
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                if (sinifGorusleri && metin(y['sinifGorusu']).isNotEmpty) ...[
                  pw.Text(
                    'Sınıf görüşü',
                    style: const pw.TextStyle(fontSize: 9, color: mavi),
                  ),
                  ...paragraflar(metin(y['sinifGorusu'])),
                ],
                if (ogrenciGorusleri &&
                    ogrenciListesi.any(
                      (o) => metin(gorusler(y)['${o['id']}']).isNotEmpty,
                    )) ...[
                  pw.SizedBox(height: 6),
                  pw.Text(
                    'Öğrencilere ilişkin görüşler',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                  tablo(y),
                ],
                pw.SizedBox(height: 8),
              ],
              if (imzaAlani) imza(metin(grup.first['ogretmen'])),
            ],
          if (!ogretmenDuzeni)
            for (var i = 0; i < ogrenciListesi.length; i++) ...[
              if (i > 0 && ogrencilerAyriSayfada) pw.NewPage(),
              baslik(
                '${metin(ogrenciListesi[i]['no'])} • ${metin(ogrenciListesi[i]['ad'])}',
              ),
              for (final y in rows)
                if (metin(
                  gorusler(y)['${ogrenciListesi[i]['id']}'],
                ).isNotEmpty) ...[
                  pw.Text(
                    ogretmenDers(y),
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  ...paragraflar(
                    metin(gorusler(y)['${ogrenciListesi[i]['id']}']),
                  ),
                  if (imzaAlani) imza(metin(y['ogretmen'])),
                  pw.SizedBox(height: 8),
                ],
            ],
        ],
      ),
    );
    return belge.save();
  }
}
