/// Elle ekleme ve Excel aktarımı aynı öğrenci numarası kimliğini kullanır.
abstract final class OgrenciOkulNo {
  static const gecersizMesaji = 'Okul numarası pozitif tam sayı olmalıdır.';

  static int? sayi(String? girdi) {
    final metin = girdi?.trim() ?? '';
    if (metin.length > 30 || !RegExp(r'^\d+$').hasMatch(metin)) return null;
    final no = int.tryParse(metin);
    return no != null && no > 0 ? no : null;
  }

  // CAST, sınırı aşan SQLite tamsayılarını aynı değere doyurabilir.
  // Burada yalnız basamaklı değerler, baştaki sıfırlar atılarak karşılaştırılır.
  static const eslesmeSql =
      "TRIM(OkulNo) NOT GLOB '*[^0-9]*' AND LTRIM(TRIM(OkulNo), '0') = ?";
}
