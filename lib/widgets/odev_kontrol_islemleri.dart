import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/odev_kontrol.dart';
import '../models/ders_uygulama.dart';
import 'odev_gorunum.dart';
import 'odev_puan_dialog.dart';

Future<bool> odevKontrolTaslagiBirakmaOnayi(BuildContext context) async {
  final sonuc = await odevDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Değişiklikler kaydedilmedi'),
      content: const Text(
        'Devam ederseniz kaydedilmemiş değerlendirmeler bırakılacak.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Düzenlemeye devam et'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Değişiklikleri bırak'),
        ),
      ],
    ),
  );
  return sonuc == true;
}

String _kontrolTarihi(DateTime tarih) =>
    '${tarih.day.toString().padLeft(2, '0')}.${tarih.month.toString().padLeft(2, '0')}.${tarih.year}';

Future<(DateTime, String)?> odevYeniKontrolDialog(
  BuildContext context,
  DateTime baslangicTarihi, {
  bool asamaGerekli = false,
}) {
  final baslangic = DateUtils.dateOnly(baslangicTarihi);
  final bugun = DateUtils.dateOnly(DateTime.now());
  var tarih = bugun.isBefore(baslangic) ? baslangic : bugun;
  var aciklama = '';
  var aciklamaHatasi = false;
  return odevDialog<(DateTime, String)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, yenile) => AlertDialog(
        title: const Text('Yeni Kontrol'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('yeni-kontrol-tarihi'),
                  onPressed: () async {
                    final secilen = await showDatePicker(
                      context: ctx,
                      initialDate: tarih,
                      firstDate: baslangic,
                      lastDate: DateTime(9999, 12, 31),
                      helpText: 'Kontrol tarihi',
                    );
                    if (secilen != null && ctx.mounted) {
                      yenile(() => tarih = secilen);
                    }
                  },
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text('Kontrol tarihi: ${_kontrolTarihi(tarih)}'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('yeni-kontrol-aciklamasi'),
                  maxLength: 1000,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: asamaGerekli
                        ? 'Aşama açıklaması'
                        : 'Kontrol açıklaması',
                    errorText: aciklamaHatasi
                        ? 'Aşama açıklaması girin.'
                        : null,
                    hintText: 'Bu kontrolde ne değerlendirilecek?',
                  ),
                  onChanged: (v) {
                    aciklama = v;
                    if (aciklamaHatasi) yenile(() => aciklamaHatasi = false);
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () {
              if (asamaGerekli && aciklama.trim().isEmpty) {
                yenile(() => aciklamaHatasi = true);
                return;
              }
              Navigator.pop(ctx, (tarih, aciklama.trim()));
            },
            child: const Text('Kontrolü oluştur'),
          ),
        ],
      ),
    ),
  );
}

Future<bool?> odevKontrolSilmeOnayi(BuildContext context, OdevKontrol kontrol) {
  return odevDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Kontrolü sil'),
      content: Text(
        '${_kontrolTarihi(kontrol.kontrolTarihi)} tarihli ${kontrol.siraNo}. kontrol '
        've bu kontrole ait değerlendirmeler silinecek. '
        'Diğer kontroller ve ödev kayıtları korunacak. Bu işlem geri alınamaz.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Kontrolü sil'),
        ),
      ],
    ),
  );
}

Future<
  ({Set<int> ogrenciler, OdevKontrolDurumu durum, int? puan, int? uygulamaId})?
>
odevTopluIslemPaneli(
  BuildContext context, {
  required Map<int, String> ogrenciler,
  List<DersUygulamasi> uygulamalar = const [],
  int? uygulamaId,
  bool ozelPuan = false,
  Set<int> baslangicSecimi = const {},
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  final secili = baslangicSecimi.where(ogrenciler.containsKey).toSet();
  var seciliUygulama = uygulamaId;
  OdevKontrolDurumu? durum = OdevKontrolDurumu.yapti;
  int? puan;
  var arama = '';
  return showModalBottomSheet<
    ({Set<int> ogrenciler, OdevKontrolDurumu durum, int? puan, int? uygulamaId})
  >(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, yenile) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * .8,
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(left: 12),
                        child: Text('Toplu İşlem'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      if (uygulamalar.isNotEmpty)
                        DropdownButtonFormField<int>(
                          initialValue: seciliUygulama,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Uygulama',
                          ),
                          items: [
                            for (final uygulama in uygulamalar)
                              DropdownMenuItem(
                                value: uygulama.id,
                                child: Text(
                                  uygulama.ad,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (id) => yenile(() => seciliUygulama = id),
                        ),
                      DropdownButtonFormField<OdevKontrolDurumu>(
                        key: const ValueKey('toplu-durum'),
                        initialValue: durum,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Sonuç'),
                        items: [
                          for (final secenek in OdevKontrolDurumu.secilebilir)
                            if (secenek != OdevKontrolDurumu.manuel || ozelPuan)
                              DropdownMenuItem(
                                value: secenek,
                                child: Text(
                                  secenek == OdevKontrolDurumu.manuel
                                      ? 'Özel puan (0–10)'
                                      : '${secenek.sembol} ${odevDurumAdi(secenek)}',
                                ),
                              ),
                        ],
                        onChanged: (deger) => yenile(() => durum = deger),
                      ),
                      if (durum == OdevKontrolDurumu.manuel)
                        TextFormField(
                          key: const ValueKey('toplu-puan'),
                          initialValue: puan?.toString(),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: InputDecoration(
                            labelText: 'Puan (0–10)',
                            errorText: puan != null && puan! > 10
                                ? '0–10 arasında tam sayı girin.'
                                : null,
                          ),
                          onChanged: (metin) =>
                              yenile(() => puan = int.tryParse(metin)),
                        ),
                      TextButton(
                        onPressed: () => yenile(() {
                          if (secili.length == ogrenciler.length) {
                            secili.clear();
                          } else {
                            secili.addAll(ogrenciler.keys);
                          }
                        }),
                        child: const Text('Tümünü seç / temizle'),
                      ),
                      TextField(
                        key: const ValueKey('toplu-ogrenci-ara'),
                        decoration: const InputDecoration(
                          labelText: 'Öğrenci ara',
                        ),
                        onChanged: (metin) =>
                            yenile(() => arama = metin.trim().toLowerCase()),
                      ),
                      for (final ogrenci in ogrenciler.entries.where(
                        (o) => o.value.toLowerCase().contains(arama),
                      ))
                        CheckboxListTile(
                          key: ValueKey('odev-ogrenci-sec-${ogrenci.key}'),
                          title: Text(ogrenci.value),
                          value: secili.contains(ogrenci.key),
                          onChanged: (deger) => yenile(() {
                            if (deger == true) {
                              secili.add(ogrenci.key);
                            } else {
                              secili.remove(ogrenci.key);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed:
                      secili.isEmpty ||
                          durum == null ||
                          (durum == OdevKontrolDurumu.manuel &&
                              (puan == null || puan! > 10))
                      ? null
                      : () => Navigator.pop(ctx, (
                          ogrenciler: secili,
                          durum: durum!,
                          puan: durum == OdevKontrolDurumu.manuel ? puan : null,
                          uygulamaId: seciliUygulama,
                        )),
                  child: Text('${secili.length} öğrenciye uygula'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
