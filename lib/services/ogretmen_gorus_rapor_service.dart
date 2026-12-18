import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

enum GorusImzaYeri { yorumAlti, sonSayfa }

/// Formu ve ham yanıtları değiştirmeyen, toplantı kapsamlı çıktı anlık görüntüsü.
class OgretmenGorusRaporu {
  OgretmenGorusRaporu({
    required this.okul,
    required this.sinif,
    required this.yil,
    required this.toplanti,
    this.kurumImzalari,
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
  final ({String rehber, String mudur})? kurumImzalari;
  static const _rehberUnvani = 'Sınıf Rehber Öğretmeni';
  static const _mudurUnvani = 'Okul Müdürü';
  static String _imzaAdi(String ad) =>
      metin(ad).isEmpty ? 'Ad bilgisi kayıtlı değil' : metin(ad);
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

  Map<String, List<Map<String, dynamic>>> _ogretmenGruplari(
    List<Map<String, dynamic>> rows,
  ) {
    final gruplar = <String, List<Map<String, dynamic>>>{};
    for (final (i, y) in rows.indexed) {
      final ad = metin(y['ogretmen']), kimlik = metin(y['ogretmenId']);
      final key = kimlik.isNotEmpty
          ? 'id:$kimlik'
          : ad.isEmpty
          ? 'yanit:$i'
          : _turkce(ad);
      gruplar.putIfAbsent(key, () => []).add(y);
    }
    return gruplar;
  }

  // Tek toplantıda ana başlık yeterlidir. Çoklu raporda toplantı adı,
  // öğretmenlerin üzerinde bir kez gösterilir; adlarının altında tekrarlanmaz.
  Map<String, List<Map<String, dynamic>>> _toplantiBolumleri(
    List<Map<String, dynamic>> rows,
  ) {
    final gruplar = <String, List<Map<String, dynamic>>>{};
    for (final y in rows) {
      gruplar.putIfAbsent(metin(y['toplanti']), () => []).add(y);
    }
    return gruplar.length > 1 ? gruplar : {'': rows};
  }

  ({
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> ogrenciler,
    bool ogretmenDuzeni,
  })
  _kapsam({
    required Set<int> secilenler,
    required bool sinifGorusleri,
    required bool ogrenciGorusleri,
    required bool ogretmeneGore,
    String? ogrenciId,
    bool gecmis = false,
  }) {
    final rows = gecmis
        ? [for (final i in secilenler.toList()..sort()) yanitlar[i]]
        : siraliYanitlar(secilenler);
    if (ogrenciId != null &&
        !ogrenciler.any((o) => '${o['id']}' == ogrenciId)) {
      throw StateError('Öğrenci bu raporun toplantı kapsamında bulunmuyor.');
    }
    final liste = gorusluOgrenciler(
      secilenler,
    ).where((o) => ogrenciId == null || '${o['id']}' == ogrenciId).toList();
    final ogretmenDuzeni = ogretmeneGore && ogrenciId == null;
    if (rows.isEmpty ||
        (ogretmenDuzeni && !sinifGorusleri && !ogrenciGorusleri)) {
      throw StateError(
        'Rapor için en az bir yanıt ve bir içerik bölümü seçin.',
      );
    }
    if (!ogretmenDuzeni && liste.isEmpty) {
      throw StateError('Seçilen kapsamda öğrenciye özel görüş bulunmuyor.');
    }
    return (rows: rows, ogrenciler: liste, ogretmenDuzeni: ogretmenDuzeni);
  }

  /// PDF ile aynı seçimlerden makrosuz, düzenlenebilir gerçek DOCX oluşturur.
  Uint8List word({
    required Set<int> secilenler,
    required bool sinifGorusleri,
    required bool ogrenciGorusleri,
    bool ogretmeneGore = true,
    GorusImzaYeri? imzaYeri,
    String? ogrenciId,
    bool ogrencilerAyriSayfada = true,
  }) {
    final kapsam = _kapsam(
      secilenler: secilenler,
      sinifGorusleri: sinifGorusleri,
      ogrenciGorusleri: ogrenciGorusleri,
      ogretmeneGore: ogretmeneGore,
      ogrenciId: ogrenciId,
    );
    final rows = kapsam.rows, ogrenciListesi = kapsam.ogrenciler;
    final gruplar = _ogretmenGruplari(rows);
    String x(String s) => XmlText(
      s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), ''),
    ).toXmlString();
    String p(
      String text, {
      bool kalin = false,
      String hizala = 'left',
      bool baslik = false,
    }) => text
        .replaceAll('\r', '')
        .split('\n')
        .map(
          (satir) =>
              '<w:p><w:pPr>'
              '${baslik ? '<w:keepNext/><w:spacing w:before="180" w:after="100"/>' : '<w:spacing w:after="80"/>'}'
              '<w:jc w:val="$hizala"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/>'
              '${kalin ? '<w:b/>' : ''}<w:sz w:val="22"/><w:lang w:val="tr-TR"/>'
              '</w:rPr><w:t xml:space="preserve">${x(satir)}</w:t></w:r></w:p>',
        )
        .join();
    String tablo(List<List<String>> satirlar) {
      final genislikler = satirlar.first.length == 2
          ? [2600, 7866]
          : [700, 3400, 3400, 2966];
      return '<w:tbl><w:tblPr><w:tblW w:w="10466" w:type="dxa"/><w:tblBorders>'
          '${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((e) => '<w:$e w:val="single" w:sz="4" w:color="000000"/>').join()}'
          '</w:tblBorders></w:tblPr><w:tblGrid>'
          '${genislikler.map((g) => '<w:gridCol w:w="$g"/>').join()}</w:tblGrid>'
          '${satirlar.indexed.map((e) => '<w:tr><w:trPr><w:trHeight w:val="520" w:hRule="atLeast"/>'
              '${e.$1 == 0 ? '<w:tblHeader/>' : ''}</w:trPr>'
              '${e.$2.indexed.map((v) => '<w:tc><w:tcPr><w:tcW w:w="${genislikler[v.$1]}" w:type="dxa"/></w:tcPr>${p(v.$2, kalin: e.$1 == 0)}</w:tc>').join()}</w:tr>').join()}</w:tbl><w:p/>';
    }

    String imza(String ad) =>
        '${p(ad, kalin: true, hizala: 'right')}'
        '${p('İmza: ..................................', hizala: 'right')}';
    final body = StringBuffer()
      ..write(p(_baslikMetni(okul), kalin: true, hizala: 'center'))
      ..write(p(_baslikMetni(toplanti), kalin: true, hizala: 'center'));
    if (kapsam.ogretmenDuzeni) {
      for (final bolum in _toplantiBolumleri(rows).entries) {
        if (bolum.key.isNotEmpty) {
          body.write(p(bolum.key, kalin: true, baslik: true));
        }
        for (final grup in _ogretmenGruplari(bolum.value).values) {
          body.write(
            p(metin(grup.first['ogretmen']), kalin: true, baslik: true),
          );
          for (final y in grup) {
            if (metin(y['ders']).isNotEmpty) {
              body.write(p(metin(y['ders']), kalin: true));
            }
            if (sinifGorusleri && metin(y['sinifGorusu']).isNotEmpty) {
              body
                ..write(p('Sınıf görüşü'))
                ..write(p(metin(y['sinifGorusu'])));
            }
            final ogrenciSatirlari = [
              for (final o in ogrenciListesi)
                if (metin(gorusler(y)['${o['id']}']).isNotEmpty)
                  ['${o['no']} • ${o['ad']}', metin(gorusler(y)['${o['id']}'])],
            ];
            if (ogrenciGorusleri && ogrenciSatirlari.isNotEmpty) {
              body
                ..write(p('Öğrencilere ilişkin görüşler', kalin: true))
                ..write(
                  tablo([
                    ['Öğrenci', 'Görüş'],
                    ...ogrenciSatirlari,
                  ]),
                );
            }
          }
          if (imzaYeri == GorusImzaYeri.yorumAlti) {
            body.write(imza(metin(grup.first['ogretmen'])));
          }
        }
      }
    } else {
      for (final (i, o) in ogrenciListesi.indexed) {
        if (i > 0 && ogrencilerAyriSayfada) {
          body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
        }
        body.write(p('${o['no']} • ${o['ad']}', kalin: true, baslik: true));
        for (final y in rows) {
          final gorus = metin(gorusler(y)['${o['id']}']);
          if (gorus.isEmpty) continue;
          if (metin(y['toplanti']).isNotEmpty) {
            body.write(p(metin(y['toplanti']), kalin: true, baslik: true));
          }
          body
            ..write(p(ogretmenDers(y), kalin: true))
            ..write(p(gorus));
          if (imzaYeri == GorusImzaYeri.yorumAlti) {
            body.write(imza(metin(y['ogretmen'])));
          }
        }
      }
    }
    if (imzaYeri == GorusImzaYeri.sonSayfa) {
      final imzacilar = <List<String>>[];
      for (final grup in gruplar.values) {
        final dahil = grup
            .where(
              (y) =>
                  (kapsam.ogretmenDuzeni &&
                      sinifGorusleri &&
                      metin(y['sinifGorusu']).isNotEmpty) ||
                  ((!kapsam.ogretmenDuzeni || ogrenciGorusleri) &&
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
        imzacilar.add([
          '${imzacilar.length + 1}',
          metin(dahil.first['ogretmen']),
          dersler.values.join(', '),
          '',
        ]);
      }
      if (imzacilar.isNotEmpty) {
        body
          ..write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>')
          ..write(
            p(
              'Öğretmen İmza Listesi • $sinif • $yil',
              kalin: true,
              baslik: true,
            ),
          )
          ..write(
            tablo([
              ['Sıra', 'Öğretmen adı soyadı', 'Ders', 'İmza'],
              ...imzacilar,
            ]),
          );
      }
    }
    if (kurumImzalari case final imzalar?) {
      String hucre(String ad, String rol, String yon) =>
          '<w:tc><w:tcPr><w:tcW w:w="5233" w:type="dxa"/></w:tcPr>'
          '${p(_imzaAdi(ad), kalin: true, hizala: yon)}'
          '${p(rol, hizala: yon)}'
          '${p('İmza: ........................', hizala: yon)}</w:tc>';
      body
        ..write('<w:p/>')
        ..write(
          '<w:tbl><w:tblPr><w:tblW w:w="10466" w:type="dxa"/></w:tblPr>'
          '<w:tblGrid><w:gridCol w:w="5233"/><w:gridCol w:w="5233"/></w:tblGrid>'
          '<w:tr><w:trPr><w:cantSplit/></w:trPr>'
          '${hucre(imzalar.rehber, _rehberUnvani, 'left')}'
          '${hucre(imzalar.mudur, _mudurUnvani, 'right')}</w:tr></w:tbl>',
        );
    }
    body.write(
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720"/></w:sectPr>',
    );
    final files = {
      '[Content_Types].xml':
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
      '_rels/.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
      'word/document.xml':
          '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>$body</w:body></w:document>',
    };
    final archive = Archive();
    for (final e in files.entries) {
      final bytes = utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>${e.value}',
      );
      archive.addFile(ArchiveFile(e.key, bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive)!);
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
    final kapsam = _kapsam(
      secilenler: secilenler,
      sinifGorusleri: sinifGorusleri,
      ogrenciGorusleri: ogrenciGorusleri,
      ogretmeneGore: ogretmeneGore,
      ogrenciId: ogrenciId,
      gecmis: gecmis,
    );
    final rows = kapsam.rows, ogrenciListesi = kapsam.ogrenciler;
    final ogretmenDuzeni = kapsam.ogretmenDuzeni;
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
    pw.Widget kurumImzaBlogu() {
      final imzalar = kurumImzalari!;
      pw.Widget taraf(String ad, String rol, bool sag) => pw.Expanded(
        child: pw.Column(
          crossAxisAlignment:
              sag ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              _imzaAdi(ad),
              textAlign: sag ? pw.TextAlign.right : pw.TextAlign.left,
              style: raporBaslikStili,
            ),
            pw.Text(rol, style: const pw.TextStyle(fontSize: 10)),
            pw.SizedBox(height: 15),
            pw.Text('İmza: ........................',
                style: const pw.TextStyle(fontSize: 10)),
          ],
        ),
      );
      return pw.Container(
        padding: const pw.EdgeInsets.only(top: 24),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            taraf(imzalar.rehber, _rehberUnvani, false),
            pw.SizedBox(width: 20),
            taraf(imzalar.mudur, _mudurUnvani, true),
          ],
        ),
      );
    }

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
    final gruplar = _ogretmenGruplari(rows);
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
            for (final bolum in _toplantiBolumleri(rows).entries) ...[
              if (bolum.key.isNotEmpty) baslik(bolum.key),
              for (final grup in _ogretmenGruplari(bolum.value).values) ...[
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
          if (kurumImzalari != null && imzacilar.isEmpty) kurumImzaBlogu(),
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
            if (kurumImzalari != null) kurumImzaBlogu(),
          ],
        ),
      );
    }
    return belge.save();
  }
}
