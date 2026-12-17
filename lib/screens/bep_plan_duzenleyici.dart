import 'package:flutter/material.dart';

import '../models/bep_plan_duzenleme.dart';
import '../models/bep_otomatik_plan.dart';
import '../services/bep_sihirbaz_service.dart';
import '../widgets/ana_sayfa_gorunumu.dart';
import '../widgets/ortak_ui.dart';

class BepPlanDuzenleyici extends StatefulWidget {
  const BepPlanDuzenleyici({
    super.key,
    required this.plan,
    required this.degisti,
  });
  final BepPlanDuzenleme plan;
  final VoidCallback degisti;

  @override
  State<BepPlanDuzenleyici> createState() => _DuzenleyiciState();
}

class _DuzenleyiciState extends State<BepPlanDuzenleyici> {
  final _sifirlanan = <BepKazanimDuzenleme, int>{};
  BepPlanDuzenleme get plan => widget.plan;
  late final bilgi = plan.kayit.icerik;
  void degistir(VoidCallback fn) {
    widget.degisti();
    setState(fn);
  }

  Widget alan(String etiket, String ilk, ValueChanged<String> yaz) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      key: PageStorageKey(etiket),
      initialValue: ilk,
      decoration: InputDecoration(
        labelText: etiket,
        alignLabelWithHint: true,
        border: const OutlineInputBorder(),
      ),
      minLines: 1,
      maxLines: 5,
      onChanged: (v) => degistir(() => yaz(v)),
    ),
  );

  Widget tarih(String etiket, String deger, ValueChanged<String> yaz) {
    final secilen = bepPlanTarihi(deger);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.calendar_month_outlined),
      title: Text(etiket),
      subtitle: Text(
        secilen == null ? 'Tarih seçin' : deger.split('-').reversed.join('.'),
      ),
      trailing: deger.isEmpty
          ? null
          : IconButton(
              tooltip: '$etiket alanını temizle',
              icon: const Icon(Icons.clear),
              onPressed: () => degistir(() => yaz('')),
            ),
      onTap: () async {
        final secim = await showDatePicker(
          context: context,
          initialDate: secilen,
          currentDate: DateTime.now(),
          firstDate: DateTime(1),
          lastDate: DateTime(9999, 12, 31),
          helpText: '$etiket • ${bilgi['yil']}',
          confirmText: 'Seç',
          cancelText: 'İptal',
        );
        if (secim != null && mounted) {
          degistir(() => yaz(secim.toIso8601String().substring(0, 10)));
        }
      },
    );
  }

  Future<void> kaldir(BepKazanimDuzenleme s, [BepKisaDuzenleme? k]) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          k == null
              ? 'Uzun amaç ve kısa amaçları kaldırılsın mı?'
              : 'Kısa amaç kaldırılsın mı?',
        ),
        content: const Text(
          'Yalnız bu plandaki seçim değişir. Değişiklik kaydedene kadar uygulanmaz.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kaldır'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    degistir(() {
      if (k == null) {
        s.uzun = '';
        _sifirlanan[s] = (_sifirlanan[s] ?? 0) + 1;
        s.kisalar.clear();
      } else {
        s.kisalar.remove(k);
      }
      s.onay = false;
      plan.materyallerDogrulandi = false;
    });
  }

  Widget kisa(BepKazanimDuzenleme s, int index) {
    final k = s.kisalar[index];
    return Card(
      key: PageStorageKey(k),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Kısa amaç ${index + 1}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (index > 0)
                  IconButton(
                    tooltip: 'Yukarı taşı',
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: () => degistir(() {
                      s.kisalar.removeAt(index);
                      s.kisalar.insert(index - 1, k);
                      s.onay = false;
                    }),
                  ),
                IconButton(
                  tooltip: 'Kısa amacı kaldır',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => kaldir(s, k),
                ),
              ],
            ),
            for (final e in BepKisaDuzenleme.etiketler.entries)
              alan(e.value, k.alanlar[e.key]!, (v) {
                k.alanlar[e.key] = v;
                s.onay = false;
                if (e.key == 'Materyal') {
                  plan.materyallerDogrulandi = false;
                }
              }),
          ],
        ),
      ),
    );
  }

  Widget kazanim(int i) {
    final s = plan.satirlar[i];
    final bas = bepPlanTarihi(s.baslangic.trim()),
        son = bepPlanTarihi(s.bitis.trim());
    return Card(
      child: ExpansionTile(
        key: PageStorageKey(('kazanim', plan.kayit.id, i)),
        title: OrtakBaslik('${i + 1}. ${s.kazanim}', maxLines: 4),
        subtitle: Text(
          '${s.hafta == null ? '' : '${s.hafta}. hafta • '}${s.kisalar.length} kısa amaç • ${s.onay ? 'Seçim onaylı' : 'Kontrol bekliyor'}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          Text(s.kazanim),
          const SizedBox(height: 12),
          DropdownButtonFormField<BepDestek>(
            initialValue: s.destek,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Destek düzeyi'),
            items: [
              for (final d in BepDestek.values)
                DropdownMenuItem(
                  value: d,
                  enabled: d != BepDestek.bilinmiyor || !s.amacVar,
                  child: Text(d.etiket, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (d) {
              if (d != null && d != s.destek) {
                degistir(() {
                  s.destek = d;
                  s.onay = false;
                });
              }
            },
          ),
          tarih('Başlangıç tarihi', s.baslangic, (v) => s.baslangic = v),
          tarih('Bitiş tarihi', s.bitis, (v) => s.bitis = v),
          if (bas != null && son != null && son.isBefore(bas))
            Text(
              'Bitiş tarihi başlangıçtan önce olamaz.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (s.destek == BepDestek.bilinmiyor)
            const Text('Amaçları düzenlemek için destek düzeyini seçin.')
          else ...[
            KeyedSubtree(
              key: ValueKey(_sifirlanan[s] ?? 0),
              child: alan('Uzun dönemli amaç', s.uzun, (v) {
                s.uzun = v;
                s.onay = false;
              }),
            ),
            for (var j = 0; j < s.kisalar.length; j++) kisa(s, j),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () => degistir(() {
                    s.kisalar.add(BepKisaDuzenleme());
                    s.onay = false;
                    plan.materyallerDogrulandi = false;
                  }),
                  icon: const Icon(Icons.add),
                  label: const Text('Kısa amaç ekle'),
                ),
                if (s.amacVar)
                  TextButton(
                    onPressed: () => kaldir(s),
                    child: const Text('Uzun amacı kaldır'),
                  ),
              ],
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: s.onay,
              title: const Text('Bu kazanımın amaçlarını onaylıyorum'),
              onChanged: s.uzun.trim().isEmpty || s.kisalar.isEmpty
                  ? null
                  : (v) => degistir(() => s.onay = v == true),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kompakt = OrtakGorunumTercihi.instance.kompakt;
    return ListView.builder(
      key: PageStorageKey(('duzenle', plan.kayit.id)),
      padding: EdgeInsets.all(kompakt ? 8 : 12),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: plan.satirlar.length + 3,
      itemBuilder: (ctx, i) {
        if (i == 0) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OrtakBaslik(
                    "${bilgi['ogrenci']} • ${bilgi['ders']}",
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  Text(
                    "${bilgi['sinif']} • ${bilgi['yil']} • Revizyon ${plan.kayit.revizyon}",
                  ),
                  Text(
                    '${plan.satirlar.length} kazanım • ${plan.kayit.durum.ad}',
                  ),
                  if (!plan.kayit.durum.duzenlenebilir)
                    const Text('Kaydederken yeni revizyon oluşturulacak.'),
                  if (plan.satirlar.isEmpty)
                    const Text(
                      'Kaynak kazanım yok. Yıllık planı otomatik üretim adımında seçin.',
                    ),
                ],
              ),
            ),
          );
        }
        if (i == 1) {
          return Card(
            child: ExpansionTile(
              key: PageStorageKey(('bilgi', plan.kayit.id)),
              title: const Text('Performans ve plan bilgileri'),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                for (final e in bepAlanlar.entries)
                  alan(
                    e.value,
                    plan.alanlar[e.key] ?? '',
                    (v) => plan.alanlar[e.key] = v,
                  ),
                alan('Okul müdürü', plan.mudur, (v) => plan.mudur = v),
              ],
            ),
          );
        }
        if (i == plan.satirlar.length + 2) {
          return Card(
            child: CheckboxListTile(
              title: const Text(
                'Materyallerin okulda kullanılabilirliğini doğruladım',
              ),
              value: plan.materyallerDogrulandi,
              onChanged: (v) =>
                  degistir(() => plan.materyallerDogrulandi = v == true),
            ),
          );
        }
        return kazanim(i - 2);
      },
    );
  }
}
