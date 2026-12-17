import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import '../models/bep_otomatik_plan.dart';
import 'bep_belge_bicimi.dart';
import 'bep_otomatik_plan_service.dart';
import 'bep_planlari_service.dart';
import 'bep_sihirbaz_service.dart';

enum BepBelgeTuru {
  word('docx', 'Word'),
  pdf('pdf', 'PDF');

  const BepBelgeTuru(this.uzanti, this.ad);
  final String uzanti, ad;
}

typedef BepBelgeSecimi = ({BepOgrenci ogrenci, BepPlanKaydi plan});

class BepBelgeAktarService {
  BepBelgeAktarService(BepListe liste)
    : _planlar = BepOtomatikPlanService(liste);
  final BepOtomatikPlanService _planlar;
  static const _kanal = MethodChannel('elpi_okul_yonetim/dosya_secici');

  Future<bool> kaydet(
    BepBelgeTuru tur,
    List<BepBelgeSecimi> secimler, {
    required bool Function() etkin,
  }) async {
    Future<List<BepPlanKaydi>> dogrula() async {
      final sonuc = await _planlar.aktarimIcinDogrula(secimler);
      if (!etkin()) throw StateError('BEP ekranı artık açık değil.');
      return sonuc;
    }

    final planlar = await dogrula();
    final bolumler = planlar.map(bolum).toList();
    final taslak = planlar.any(
      (p) =>
          p.durum != BepPlanDurumu.onaylandi ||
          bepPlanEksikleri(p.icerik).isNotEmpty,
    );
    final ad = 'BEP_Planlar${taslak ? '_TASLAK' : ''}.${tur.uzanti}';
    final bytes = tur == BepBelgeTuru.word
        ? BepBelgeBicimi.word(bolumler)
        : await BepBelgeBicimi.pdf(
            bolumler,
            await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
            await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
          );
    await dogrula();
    if (Platform.isAndroid) {
      final hedef = await _kanal.invokeMethod<bool>('bepBelgeHedefSec', {
        'ad': ad,
      });
      if (hedef != true) return false;
      try {
        await dogrula();
        await _kanal.invokeMethod<void>('bepBelgeYaz', {'bytes': bytes});
        return true;
      } finally {
        await _kanal.invokeMethod<void>('bepBelgeHedefBirak');
      }
    }
    if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
      throw StateError('Bu cihazda güvenli BEP dosya kaydı desteklenmiyor.');
    }
    final hedef = await FilePicker.platform.saveFile(
      dialogTitle: 'BEP belgesini kaydet',
      fileName: ad,
      type: FileType.custom,
      allowedExtensions: [tur.uzanti],
    );
    if (hedef == null) return false;
    await dogrula();
    await File(hedef).writeAsBytes(bytes, flush: true);
    return true;
  }

  static BepBelgeBolumu bolum(BepPlanKaydi kayit) {
    final p = kayit.icerik;
    final eksikler = bepPlanEksikleri(p);
    final onayli = kayit.durum == BepPlanDurumu.onaylandi && eksikler.isEmpty;
    String metin(Object? deger) {
      final str = deger?.toString().trim() ?? '';
      return str.isEmpty ? 'Belirtilmedi' : str;
    }

    final alanlar = p['alanlar'] as Map? ?? const {};
    final satirlar = [
      '${onayli ? 'ÖĞRETMEN ONAYLI' : 'TASLAK / ÖĞRETMEN ONAYI YOK'} • Revizyon ${kayit.revizyon} • ${kayit.durum.ad}',
      if (onayli) 'Öğretmen onayı, resmî kurul veya kurum onayı değildir.',
      for (final e in const {
        'okul': 'Okul',
        'mudur': 'Okul müdürü',
        'ogretmen': 'Öğretmen',
        'yil': 'Eğitim yılı',
        'ogrenci': 'Öğrenci',
        'no': 'Okul no',
        'sinif': 'Sınıf / Şube',
        'ders': 'Ders',
      }.entries)
        '${e.value}: ${metin(p[e.key])}',
      '',
      for (final e in bepAlanlar.entries)
        '${e.value}: ${metin(alanlar[e.key])}',
      if (eksikler.isNotEmpty) ...['', 'Planın eksikleri', ...eksikler],
    ];
    for (final (i, r) in (p['kazanimlar'] as List).indexed) {
      final a = r['amac'] as Map?;
      final destek = BepDestek.values
          .where((x) => x.name == r['destek'])
          .firstOrNull;
      satirlar.addAll([
        '',
        '${i + 1}. Kazanım: ${metin(r['kazanim'])}',
        'Hafta: ${metin(r['hafta'])} | Konu: ${metin(r['konu'])}',
        'Destek: ${destek?.etiket ?? 'Henüz değerlendirilmedi'}',
        'Başlangıç: ${metin(r['baslangic'])} | Bitiş: ${metin(r['bitis'])}',
        'Uzun dönemli amaç: ${metin(a?['UzunAmac'])}',
        if (r['otomatikOneri'] == true && r['secimOnayi'] != true)
          'Otomatik amaç ve ölçüt önerisi — öğrenciye uygunluğu henüz doğrulanmadı.',
        for (final (j, k)
            in (a?['KisaAmaclar'] as List? ?? const []).indexed) ...[
          '${j + 1}. Kısa dönemli amaç: ${metin(k['Metin'])}',
          for (final e in const {
            'Olcut': 'Başarı ölçütü',
            'Yontem': 'Öğretim yöntemi',
            'Materyal': 'Materyal',
            'Degerlendirme': 'Değerlendirme',
          }.entries)
            '${e.value}: ${metin(k[e.key])}',
        ],
      ]);
    }
    return (
      baslik: 'Bireyselleştirilmiş Eğitim Programı (BEP)',
      satirlar: satirlar,
    );
  }
}
