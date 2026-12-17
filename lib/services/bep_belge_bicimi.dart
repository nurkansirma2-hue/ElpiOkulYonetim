import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

typedef BepBelgeBolumu = ({String baslik, List<String> satirlar});

/// Word ve PDF aynı bölüm/metin listesini kullanır. Öğrenci bilgisi metadata
/// veya dosya adına kopyalanmaz. Her plan ayrı bir sayfada başlar.
abstract final class BepBelgeBicimi {
  static Uint8List word(List<BepBelgeBolumu> planlar) {
    _dogrula(planlar);
    const ns = 'http://schemas.openxmlformats.org';
    String temiz(String s) => XmlText(
      s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), ''),
    ).toXmlString();
    String paragraf(String s, {bool baslik = false, bool yeniSayfa = false}) {
      final runs = s
          .split(RegExp(r'\r\n?|\n'))
          .map((satir) => '<w:t xml:space="preserve">${temiz(satir)}</w:t>')
          .join('<w:br/>');
      return '<w:p>'
          '${yeniSayfa ? '<w:pPr><w:pageBreakBefore/></w:pPr>' : ''}'
          '<w:r>${baslik ? '<w:rPr><w:b/><w:sz w:val="32"/></w:rPr>' : ''}'
          '$runs</w:r></w:p>';
    }

    final govde = StringBuffer();
    for (final (i, p) in planlar.indexed) {
      govde.write(paragraf(p.baslik, baslik: true, yeniSayfa: i > 0));
      for (final s in p.satirlar) {
        govde.write(paragraf(s));
      }
    }
    final parcalar = {
      '[Content_Types].xml':
          '<Types xmlns="$ns/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '</Types>',
      '_rels/.rels':
          '<Relationships xmlns="$ns/package/2006/relationships">'
          '<Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
          '</Relationships>',
      'word/document.xml':
          '<w:document xmlns:w="$ns/wordprocessingml/2006/main">'
          '<w:body>$govde<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
          '<w:pgMar w:top="900" w:bottom="900" w:left="900" w:right="900"/>'
          '</w:sectPr></w:body></w:document>',
    };
    final paket = Archive();
    for (final e in parcalar.entries) {
      final b = utf8.encode('<?xml version="1.0" encoding="UTF-8"?>${e.value}');
      paket.addFile(ArchiveFile(e.key, b.length, b));
    }
    return Uint8List.fromList(ZipEncoder().encode(paket)!);
  }

  static Future<Uint8List> pdf(
    List<BepBelgeBolumu> planlar,
    ByteData normal,
    ByteData kalin,
  ) async {
    _dogrula(planlar);
    final belge = pw.Document(title: 'Bireyselleştirilmiş Eğitim Programı');
    final tema = pw.ThemeData.withFont(
      base: pw.Font.ttf(normal),
      bold: pw.Font.ttf(kalin),
    );
    for (final p in planlar) {
      belge.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          maxPages: 300,
          theme: tema,
          footer: (c) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              '${c.pageNumber}',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
          build: (_) => [
            pw.Text(
              p.baslik,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 16),
            ),
            for (final s in p.satirlar)
              for (final parca in _parcalar(s))
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 4),
                  child: pw.Text(
                    parca,
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ),
          ],
        ),
      );
    }
    return belge.save();
  }

  static void _dogrula(List<BepBelgeBolumu> planlar) {
    if (planlar.isEmpty || planlar.length > 40) {
      throw StateError('Bir dosya için 1–40 plan seçin.');
    }
  }

  static Iterable<String> _parcalar(String s) sync* {
    // Metni küçük paragraflara ayır; tek widget bir PDF sayfasından uzun olmaz.
    for (final line in s.split(RegExp(r'\r\n?|\n'))) {
      var kalan = line;
      while (kalan.runes.length > 420) {
        final ilk = String.fromCharCodes(kalan.runes.take(420));
        final bosluk = ilk.lastIndexOf(' ');
        final uzunluk = bosluk > 300 ? bosluk : ilk.length;
        yield kalan.substring(0, uzunluk);
        kalan = kalan.substring(uzunluk).trimLeft();
      }
      yield kalan;
    }
  }
}
