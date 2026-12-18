import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

enum GorusImzaYeri { yorumAlti, sonSayfa }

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
  // Yalnız rapor başlığını biçimlendir; saklanan metni değiştirme.
  static String _baslikMetni(String value) {
    final kelimeler = value.trim().split(RegExp(r'\s+'));
    return kelimeler
        .asMap()
        .entries
        .map((entry) {
          final kelime = entry.value;
          // 9-C, 9C ve yıl gibi kod ve sayıları olduğu gibi koru.
          if (kelime.isEmpty || RegExp(r'\d').hasMatch(kelime)) return kelime;
          final kucuk = _turkce(kelime);
          if (entry.key > 0 &&
              const {'ve', 'ile', 'veya', 'ya', 'da', 'de'}.contains(kucuk)) {
            return kucuk;
          }
          final ilk = kucuk[0] == 'i' ? 'İ' : kucuk[0].toUpperCase();
          return '$ilk${kucuk.substring(1)}';
        })
        .join(' ');
  }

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
    GorusImzaYeri? imzaYeri,
    String? ogrenciId,
    bool ogrencilerAyriSayfada = true,
    bool gecmis = false,
  }) async {
    final rows = gecmis
        ? [for (final i in secilenler.toList()..sort()) yanitlar[i]]
        : siraliYanitlar(secilenler);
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
    const siyah = PdfColors.black;
    final raporBaslikStili = pw.TextStyle(
      fontSize: 11,
      color: siyah,
      fontWeight: pw.FontWeight.bold,
    );
    pw.Widget raporBaslik() => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        for (final satir in [_baslikMetni(okul), _baslikMetni(toplanti)])
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Text(
              satir,
              textAlign: pw.TextAlign.center,
              style: raporBaslikStili,
            ),
          ),
        pw.Divider(color: siyah),
      ],
    );
    pw.Widget baslik(String s) => pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 12, bottom: 8),
      padding: const pw.EdgeInsets.all(7),
      child: pw.Text(
        s,
        style: pw.TextStyle(color: siyah, fontWeight: pw.FontWeight.bold),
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
      border: pw.TableBorder.all(color: siyah, width: .5),
      columnWidths: {
        0: const pw.FlexColumnWidth(1),
        1: const pw.FlexColumnWidth(2.3),
      },
      children: [
        pw.TableRow(
          repeat: true,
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
    // Sadece raporda gerçekten görüşü görünen öğretmen ve dersleri al.
    final imzacilar = <({String ad, String dersler})>[];
    if (imzaYeri == GorusImzaYeri.sonSayfa) {
      for (final grup in gruplar.values) {
        final dahil = grup
            .where(
              (y) =>
                  (ogretmenDuzeni &&
                      sinifGorusleri &&
                      metin(y['sinifGorusu']).isNotEmpty) ||
                  ((!ogretmenDuzeni || ogrenciGorusleri) &&
                      ogrenciListesi.any(
                        (o) => metin(gorusler(y)['${o['id']}']).isNotEmpty,
                      )),
            )
            .toList();
        if (dahil.isEmpty) continue;
        final dersler = <String, String>{};
        for (final y in dahil) {
          final ders = metin(y['ders']);
          if (ders.isNotEmpty) dersler.putIfAbsent(_turkce(ders), () => ders);
        }
        imzacilar.add((
          ad: metin(dahil.first['ogretmen']),
          dersler: dersler.values.join(', '),
        ));
      }
    }
    belge.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        maxPages: 500,
        theme: pw.ThemeData.withFont(base: normal, bold: kalin),
        // Başlık içerikte bir kez yer alır; sonraki sayfalarda tekrarlanmaz.
        build: (_) => [
          raporBaslik(),
          if (gecmis && ogretmenDuzeni && sinifGorusleri && !ogrenciGorusleri)
            for (final y in rows) ...[
              if (metin(y['toplanti']).isNotEmpty) baslik(metin(y['toplanti'])),
              pw.Text(
                ogretmenDers(y),
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              ...paragraflar(metin(y['sinifGorusu'])),
              pw.SizedBox(height: 8),
            ]
          else if (ogretmenDuzeni)
            for (final grup in gruplar.values) ...[
              baslik(metin(grup.first['ogretmen'])),
              for (final y in grup) ...[
                if (metin(y['toplanti']).isNotEmpty)
                  baslik(metin(y['toplanti'])),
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
                    style: const pw.TextStyle(fontSize: 9, color: siyah),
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
              if (imzaYeri == GorusImzaYeri.yorumAlti)
                imza(metin(grup.first['ogretmen'])),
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
                  if (metin(y['toplanti']).isNotEmpty)
                    baslik(metin(y['toplanti'])),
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
                  if (imzaYeri == GorusImzaYeri.yorumAlti)
                    imza(metin(y['ogretmen'])),
                  pw.SizedBox(height: 8),
                ],
            ],
        ],
      ),
    );
    if (imzacilar.isNotEmpty) {
      belge.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(36),
          maxPages: 500,
          theme: pw.ThemeData.withFont(base: normal, bold: kalin),
          header: (_) => pw.Column(
            children: [
              raporBaslik(),
              baslik('Öğretmen İmza Listesi • $sinif • $yil'),
            ],
          ),
          build: (_) => [
            pw.Table(
              border: pw.TableBorder.all(color: siyah, width: .5),
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
              columnWidths: const {
                0: pw.FixedColumnWidth(40),
                1: pw.FlexColumnWidth(3),
                2: pw.FlexColumnWidth(3),
                3: pw.FlexColumnWidth(2),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    for (final ad in [
                      'Sıra',
                      'Öğretmen adı soyadı',
                      'Ders',
                      'İmza',
                    ])
                      hucre(ad, kalin: true),
                  ],
                ),
                for (final (i, kisi) in imzacilar.indexed)
                  pw.TableRow(
                    children: [
                      hucre('${i + 1}'),
                      hucre(kisi.ad),
                      hucre(kisi.dersler),
                      pw.SizedBox(height: 36),
                    ],
                  ),
              ],
            ),
          ],
        ),
      );
    }
    return belge.save();
  }
}
