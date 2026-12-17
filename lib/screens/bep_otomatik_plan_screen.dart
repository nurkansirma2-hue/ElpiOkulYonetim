import 'package:flutter/material.dart';

import '../models/bep_amac.dart';
import '../models/bep_plan_duzenleme.dart';
import 'bep_plan_duzenleyici.dart';
import '../models/bep_otomatik_plan.dart';
import '../services/bep_otomatik_plan_service.dart';
import '../services/bep_belge_aktar_service.dart';
import '../services/bep_planlari_service.dart';
import '../services/bep_sihirbaz_service.dart';
import '../widgets/modul_ust_bar.dart';
import '../widgets/ortak_ui.dart';

class BepOtomatikPlanScreen extends StatefulWidget {
  const BepOtomatikPlanScreen({
    super.key,
    required this.liste,
    required this.istekler,
  });
  final BepListe liste;
  final List<BepPlanIstegi> istekler;
  @override
  State<BepOtomatikPlanScreen> createState() => _PlanState();
}

class _PlanState extends State<BepOtomatikPlanScreen>
    with WidgetsBindingObserver {
  late final servis = BepOtomatikPlanService(widget.liste);
  late List<BepPlanIstegi> istekler = [...widget.istekler];
  List<BepOtomatikTaslak>? taslaklar;
  final hedefler = <String, int?>{};
  bool bekle = false;
  bool gizli = false;
  String? hata;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(() => gizli = true);
    }
    if (state == AppLifecycleState.resumed && gizli) {
      islem(() async {
        for (final i in istekler) {
          await servis.kayitlar(i.ogrenci, i.dersId);
        }
        if (mounted) setState(() => gizli = false);
      });
    }
  }

  Future<void> islem(Future<void> Function() fn) async {
    if (bekle) return;
    setState(() => bekle = true);
    try {
      await fn();
      if (mounted) setState(() => hata = null);
    } catch (e) {
      if (mounted) {
        setState(
          () => hata = e is StateError
              ? e.message.toString()
              : 'İşlem tamamlanamadı. Listeyi yenileyin.',
        );
      }
    } finally {
      if (mounted) setState(() => bekle = false);
    }
  }

  Future<void> uret() => islem(() async {
    final t = await servis.hazirla(istekler);
    if (mounted) setState(() => taslaklar = t);
  });
  Future<void> duzelt(int index, BepPlanIstegi i) async {
    istekler[index] = i;
    await uret();
  }

  Future<String?> metin(String title, String initial) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 5,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Uygula'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> satirDuzelt(
    int index,
    Map r, {
    BepDestek? destek,
    int? amacId,
    BepAmac? manuel,
    bool? onay,
    String? baslangic,
    String? bitis,
  }) async {
    final i = istekler[index],
        key = r['kimlik'] as String,
        eski = i.secimler[key];
    await duzelt(
      index,
      i.duzelt(
        secimler: {
          ...i.secimler,
          key: BepSatirSecimi(
            destek: destek ?? eski?.destek,
            amacId: amacId ?? eski?.amacId,
            manuel: amacId != null ? null : manuel ?? eski?.manuel,
            onay: onay ?? eski?.onay ?? false,
            baslangic: baslangic ?? eski?.baslangic,
            bitis: bitis ?? eski?.bitis,
            kaynakKazanim: r['kazanim'] as String,
          ),
        },
      ),
    );
  }

  Future<void> manuel(int index, Map r) async {
    final destek = BepAmacDestek.values
        .where((e) => e.name == r['destek'])
        .singleOrNull;
    if (destek == null) {
      setState(() => hata = 'Önce bu kazanımın destek düzeyini değerlendirin.');
      return;
    }
    final keys = [
      'Uzun dönemli amaç',
      'Kısa dönemli amaç',
      'Başarı ölçütü',
      'Öğretim yöntemi',
      'Materyal',
      'Değerlendirme yöntemi',
    ];
    final controllers = [for (final _ in keys) TextEditingController()];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bu plana manuel amaç ekle'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(r['kazanim'] as String),
                for (var n = 0; n < keys.length; n++)
                  TextField(
                    controller: controllers[n],
                    decoration: InputDecoration(labelText: keys[n]),
                    minLines: 1,
                    maxLines: 3,
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Amaç seçimini onayla'),
          ),
        ],
      ),
    );
    final values = controllers.map((c) => c.text.trim()).toList();
    for (final c in controllers) {
      c.dispose();
    }
    if (ok != true || !mounted) return;
    final t = taslaklar![index];
    final kaynak = t.icerik['yillikPlan'] as Map?;
    final seviye =
        kaynak?['SinifSeviyesi'] as int? ??
        int.tryParse(RegExp(r'^\d+').stringMatch(t.istek.ogrenci.sinif) ?? '');
    if (seviye == null) {
      setState(() => hata = 'Sınıf seviyesi eksik.');
      return;
    }
    await satirDuzelt(
      index,
      r,
      manuel: BepAmac(
        dersId: t.istek.dersId,
        seviye: seviye,
        kazanim: r['kazanim'] as String,
        kaynakBilgisi: 'Bu plan için öğretmen girişi',
        uzunAmac: values[0],
        kisalar: [
          BepKisaAmac(
            metin: values[1],
            destek: destek,
            olcut: values[2],
            yontem: values[3],
            materyal: values[4],
            degerlendirme: values[5],
          ),
        ],
      ),
      onay: true,
    );
  }

  Future<void> goruntule(BepOgrenci o, BepPlanKaydi k) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BepKayitOnizlemeScreen(liste: widget.liste, ogrenci: o, kayit: k),
      ),
    );
    if (mounted && taslaklar != null) await uret();
  }

  Widget kart(int index) {
    final t = taslaklar![index], p = t.icerik;
    final rows = (p['kazanimlar'] as List).cast<Map>();
    final eslesen = rows.where((r) => r['amac'] != null).length;
    final kisalar = rows.fold<int>(
      0,
      (n, r) =>
          n + (((r['amac'] as Map?)?['KisaAmaclar'] as List?)?.length ?? 0),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${p['ogrenci']} • ${p['sinif']} • ${p['ders']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${t.durum.ad} • ${rows.length} kazanım • $eslesen hazırlanan uzun amaç • $kisalar kısa amaç',
            ),
            Text(
              '${rows.length - eslesen} eşleşmeyen • ${rows.where((r) => r['destek'] == 'bilinmiyor').length} değerlendirilmemiş • ${t.eksikler.length} eksik',
            ),
            Text('${p['okul']} • ${p['ogretmen']} • ${p['yil']}'),
            if (rows.any((r) => r['otomatikOneri'] == true))
              const Text(
                'Amaçlar yıllık kazanımlardan otomatik önerildi. Destek düzeyi bilinmeyen kazanımlarda üç alternatif hazırlanır; gözlemden sonra uygun düzey seçilir.',
              ),
            if ((p['yillikPlanAdaylari'] as List).isNotEmpty)
              DropdownButtonFormField<int>(
                key: ValueKey('yillik:$index:${p['yillikPlanId']}'),
                isExpanded: true,
                initialValue: p['yillikPlanId'] as int?,
                decoration: const InputDecoration(
                  labelText: 'Kaynak yıllık plan',
                ),
                items: [
                  for (final a in p['yillikPlanAdaylari'] as List)
                    DropdownMenuItem(
                      value: a['YillikPlanId'] as int,
                      child: Text(
                        (a['Aciklama'] ?? 'Yıllık plan #${a['YillikPlanId']}')
                            .toString(),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) {
                  if (id != null) {
                    duzelt(
                      index,
                      t.istek.duzelt(yillikPlanId: id, secimler: {}),
                    );
                  }
                },
              ),
            TextButton(
              onPressed: () =>
                  metin('Okul müdürü', p['mudur'] as String).then((v) {
                    if (v != null && mounted) {
                      duzelt(index, t.istek.duzelt(mudur: v));
                    }
                  }),
              child: Text(
                'Okul müdürü: ${p['mudur'] == '' ? 'Eksik bilgiyi tamamla' : p['mudur']}',
              ),
            ),
            TextButton(
              onPressed: () =>
                  metin(
                    'Bu dersteki mevcut performans',
                    (p['alanlar'] as Map)['performans']?.toString() ?? '',
                  ).then((v) {
                    if (v != null && mounted) {
                      duzelt(
                        index,
                        t.istek.duzelt(
                          alanlar: {...t.istek.alanlar, 'performans': v},
                        ),
                      );
                    }
                  }),
              child: const Text('Performansı tamamla / düzenle'),
            ),
            if (t.mevcut.isNotEmpty) ...[
              const Text(
                'Bu öğrenci, ders ve yıl için kayıtlı plan var. İşlem seçilmeden kayıt yapılmaz.',
              ),
              for (final k in t.mevcut)
                TextButton(
                  onPressed: () => goruntule(t.istek.ogrenci, k),
                  child: Text(
                    'Revizyon ${k.revizyon} • ${k.durum.ad} • Kaydı aç',
                  ),
                ),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: hedefler.containsKey(t.istek.anahtar)
                    ? hedefler[t.istek.anahtar] ?? -1
                    : null,
                decoration: const InputDecoration(labelText: 'Kayıt işlemi'),
                items: [
                  const DropdownMenuItem(
                    value: -1,
                    child: Text('Yeni revizyon oluştur'),
                  ),
                  for (final k in t.mevcut.where((k) => k.durum.duzenlenebilir))
                    DropdownMenuItem(
                      value: k.id,
                      child: Text('Revizyon ${k.revizyon} taslağını düzenle'),
                    ),
                ],
                onChanged: (v) => setState(
                  () => hedefler[t.istek.anahtar] = v == -1 ? null : v,
                ),
              ),
            ],
            for (final r in rows)
              ExpansionTile(
                title: Text(r['kazanim'] as String),
                subtitle: Text(
                  '${r['destek']} • ${r['amac'] == null ? 'Amaç eksik' : (r['amac'] as Map)['UzunAmac']}',
                ),
                children: [
                  DropdownButtonFormField<BepDestek>(
                    isExpanded: true,
                    initialValue: BepDestek.values.byName(
                      r['destek'] as String,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Öğretmen değerlendirmesi',
                    ),
                    items: [
                      for (final d in BepDestek.values)
                        DropdownMenuItem(value: d, child: Text(d.etiket)),
                    ],
                    onChanged: (d) {
                      if (d != null) satirDuzelt(index, r, destek: d);
                    },
                  ),
                  for (final e
                      in t.adaylar[r['kimlik']] ?? <BepAmacEslesmesi>[])
                    ListTile(
                      title: Text(e.amac.uzunAmac),
                      subtitle: Text(e.neden),
                      trailing: TextButton(
                        onPressed: () => satirDuzelt(
                          index,
                          r,
                          amacId: e.amac.id,
                          onay: true,
                        ),
                        child: const Text('Seç ve onayla'),
                      ),
                    ),
                  if (r['amac'] != null) ...[
                    for (final k in (r['amac'] as Map)['KisaAmaclar'] as List)
                      ListTile(
                        title: Text(k['Metin'] as String),
                        subtitle: Text(
                          'Ölçüt: ${k['Olcut']}\nYöntem: ${k['Yontem']}\nMateryal: ${k['Materyal']}\nDeğerlendirme: ${k['Degerlendirme']}',
                        ),
                      ),
                  ],
                  TextButton(
                    onPressed: () => manuel(index, r),
                    child: const Text('Manuel amaç oluştur'),
                  ),
                  if (r['otomatikOneri'] == true)
                    TextButton(
                      onPressed:
                          r['destek'] == 'bilinmiyor' || r['secimOnayi'] == true
                          ? null
                          : () => satirDuzelt(index, r, onay: true),
                      child: Text(
                        r['secimOnayi'] == true
                            ? 'Öneri uygun bulundu'
                            : 'Öneriyi uygun buldum',
                      ),
                    ),
                  for (final key in ['baslangic', 'bitis'])
                    TextButton(
                      onPressed: () async {
                        final v = await metin(
                          '${key == 'baslangic' ? 'Başlangıç' : 'Bitiş'} tarihi (YYYY-MM-DD)',
                          r[key] as String,
                        );
                        if (v == null || !mounted) return;
                        if (bepPlanTarihi(v) == null) {
                          setState(
                            () => hata = 'Tarihi YYYY-MM-DD biçiminde girin.',
                          );
                          return;
                        }
                        await satirDuzelt(
                          index,
                          r,
                          baslangic: key == 'baslangic' ? v : null,
                          bitis: key == 'bitis' ? v : null,
                        );
                      },
                      child: Text(
                        '${key == 'baslangic' ? 'Başlangıç' : 'Bitiş'}: ${r[key] == '' ? 'Eksik' : r[key]}',
                      ),
                    ),
                ],
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: t.istek.materyallerDogrulandi,
              title: const Text(
                'Materyallerin okulda kullanılabilirliğini doğruladım',
              ),
              onChanged: (v) =>
                  duzelt(index, t.istek.duzelt(materyallerDogrulandi: v)),
            ),
            if (t.eksikler.isNotEmpty)
              ExpansionTile(
                title: Text('Eksik bilgileri tamamla (${t.eksikler.length})'),
                children: [
                  for (final e in t.eksikler) ListTile(title: Text(e)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OrtakSayfa(
    appBar: const ModulUstBar(
      baslikOncelikli: true,
      title: Text('Otomatik BEP Planı'),
    ),
    body: gizli
        ? Center(child: Text(hata ?? 'Kapsam doğrulanıyor.'))
        : Column(
            children: [
              if (bekle) const LinearProgressIndicator(),
              if (hata != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    hata!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              Expanded(
                child: AbsorbPointer(
                  absorbing: bekle,
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Text(
                        '${istekler.length} öğrenci/ders planı',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Text(
                        'Üretim kayıt yapmaz. Eksik plan taslak olarak saklanabilir; öğretmen onayı ayrı bir işlemdir.',
                      ),
                      if (taslaklar == null) ...[
                        for (final i in istekler)
                          ListTile(
                            title: Text(i.ogrenci.ad),
                            subtitle: Text(
                              '${i.ogrenci.sinif} • ${widget.liste.dersler.firstWhere((d) => d.sinifId == i.ogrenci.sinifId && d.dersId == i.dersId).ders}',
                            ),
                          ),
                      ] else ...[
                        for (var n = 0; n < taslaklar!.length; n++) kart(n),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
    bottomNavigationBar: gizli
        ? null
        : SafeArea(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: bekle ? null : () => Navigator.pop(context, false),
                  child: const Text('İptal'),
                ),
                OutlinedButton(
                  onPressed: bekle ? null : uret,
                  child: Text(
                    taslaklar == null ? 'Planları oluştur' : 'Yeniden üret',
                  ),
                ),
                if (taslaklar != null)
                  FilledButton(
                    onPressed: bekle
                        ? null
                        : () => islem(() async {
                            final kayitlar = await servis.kaydet(
                              taslaklar!,
                              hedefler: hedefler,
                            );
                            if (!mounted) return;
                            await showDialog<void>(
                              context: this.context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Planlar kaydedildi'),
                                content: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (var n = 0; n < kayitlar.length; n++)
                                        TextButton(
                                          onPressed: () => goruntule(
                                            taslaklar![n].istek.ogrenci,
                                            kayitlar[n],
                                          ),
                                          child: Text(
                                            '${taslaklar![n].istek.ogrenci.ad} • ${kayitlar[n].durum.ad}',
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Tamam'),
                                  ),
                                ],
                              ),
                            );
                            if (mounted) Navigator.pop(this.context, true);
                          }),
                    child: const Text('Taslakları kaydet'),
                  ),
              ],
            ),
          ),
  );
}

/// Görüntüleme yalnız kaydedilmiş anlık kopyayı okur; havuzdan yeniden üretmez.
class BepKayitOnizlemeScreen extends StatefulWidget {
  const BepKayitOnizlemeScreen({
    super.key,
    required this.liste,
    required this.ogrenci,
    required this.kayit,
    this.duzenle = false,
  });
  final bool duzenle;
  final BepListe liste;
  final BepOgrenci ogrenci;
  final BepPlanKaydi kayit;
  @override
  State<BepKayitOnizlemeScreen> createState() => _KayitState();
}

class _KayitState extends State<BepKayitOnizlemeScreen>
    with WidgetsBindingObserver {
  BepPlanDuzenleme? taslak;
  Map<String, dynamic>? onizleme;
  bool degisti = false, yeniRevizyon = false, ilk = true;
  int kontrolNo = 0;
  late BepPlanKaydi k = widget.kayit;
  bool bekle = false;
  bool onaySoruluyor = false;
  bool gizli = true;
  String? hata;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    kontrol();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      kontrolNo++;
      setState(() => gizli = true);
    }
    if (state == AppLifecycleState.resumed && gizli) {
      kontrol();
    }
  }

  Future<void> kontrol() async {
    final no = ++kontrolNo;
    try {
      final yeni = (await BepOtomatikPlanService(widget.liste).kayitlar(
        widget.ogrenci,
        k.dersId,
        arsivDahil: true,
      )).firstWhere((r) => r.id == k.id);
      if (mounted && no == kontrolNo) {
        if (taslak != null && taslak!.kayit.surum != yeni.surum) {
          setState(() => hata = 'Plan değişti. Lütfen kaydı yeniden açın.');
          return;
        }
        setState(() {
          k = yeni;
          if (ilk && widget.duzenle) {
            baslat();
          }
          ilk = false;
          hata = null;
          gizli = false;
        });
      }
    } catch (_) {
      if (mounted && no == kontrolNo) {
        setState(() => hata = 'Kapsam değişti. BEP listesini yeniden açın.');
      }
    }
  }

  Future<void> durum(BepPlanDurumu d) async {
    if (bekle || gizli || onaySoruluyor) return;
    final hedef = k;
    onaySoruluyor = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(d.ad),
        content: const Text(
          'Bu işlem öğretmen değerlendirmesini kaydeder. Resmî BEP geliştirme birimi onayı veya imzası yerine geçmez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Onayla'),
          ),
        ],
      ),
    );
    onaySoruluyor = false;
    if (!mounted || ok != true || gizli || hedef.surum != k.surum) return;
    setState(() => bekle = true);
    try {
      final s = BepOtomatikPlanService(widget.liste);
      await s.durumDegistir(widget.ogrenci, hedef, d);
      final yeni = (await s.kayitlar(
        widget.ogrenci,
        k.dersId,
      )).firstWhere((r) => r.id == k.id);
      if (mounted) setState(() => k = yeni);
    } catch (e) {
      if (mounted) {
        setState(
          () => hata = e is StateError
              ? e.message.toString()
              : 'İşlem tamamlanamadı.',
        );
      }
    } finally {
      if (mounted) setState(() => bekle = false);
    }
  }

  void baslat() {
    taslak = BepPlanDuzenleme(k);
    yeniRevizyon = !k.durum.duzenlenebilir;
    degisti = false;
    hata = null;
    onizleme = null;
  }

  Future<void> vazgec() async {
    if (bekle || onaySoruluyor) return;
    if (onizleme != null) {
      setState(() => onizleme = null);
      return;
    }
    if (degisti) {
      onaySoruluyor = true;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Değişiklikler kaydedilmedi'),
          content: const Text(
            'Yaptığınız değişikliklerden vazgeçmek istiyor musunuz?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Düzenlemeye dön'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Vazgeç'),
            ),
          ],
        ),
      );
      onaySoruluyor = false;
      if (!mounted || ok != true) return;
    }
    setState(() {
      taslak = null;
      hata = null;
    });
  }

  void goster() {
    try {
      final p = taslak!.onizle();
      setState(() {
        onizleme = p;
        hata = null;
      });
    } on StateError catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> kaydet() async {
    if (bekle || gizli || onaySoruluyor) return;
    final t = taslak!;
    setState(() => bekle = true);
    try {
      final yeni = await BepOtomatikPlanService(
        widget.liste,
      ).duzenlemeyiKaydet(widget.ogrenci, t, yeniRevizyon: yeniRevizyon);
      if (!mounted) return;
      setState(() {
        k = yeni;
        taslak = null;
        onizleme = null;
        hata = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Revizyon ${yeni.revizyon} kaydedildi.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? e.message
                  : 'Plan kaydedilemedi. Değişiklikleriniz ekranda korunuyor.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => bekle = false);
      }
    }
  }

  Future<void> arsivDegistir() async {
    if (gizli || bekle || taslak != null || onaySoruluyor) return;
    final hedef = k;
    final arsivle = hedef.durum != BepPlanDurumu.arsivlendi;
    final ad = arsivle ? 'Arşive kaldır' : 'Arşivden çıkar';
    onaySoruluyor = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ad),
        content: Text(
          arsivle
              ? 'Yalnızca ${hedef.revizyon}. revizyon arşive taşınır. Plan silinmez.'
              : 'Yalnızca ${hedef.revizyon}. revizyon etkin listeye döner. Diğer planlar değişmez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ad),
          ),
        ],
      ),
    );
    onaySoruluyor = false;
    if (!mounted || ok != true || gizli || hedef.surum != k.surum) return;

    setState(() => bekle = true);
    try {
      final yeni = await BepOtomatikPlanService(
        widget.liste,
      ).arsivDurumuDegistir(widget.ogrenci, hedef, arsivle: arsivle);
      if (mounted) {
        setState(() {
          k = yeni;
          hata = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              arsivle ? 'Plan arşive kaldırıldı.' : 'Plan etkin listeye döndü.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => hata = e is StateError
              ? e.message
              : 'Arşiv işlemi tamamlanamadı.',
        );
      }
    } finally {
      if (mounted) setState(() => bekle = false);
    }
  }

  Future<void> belgeAktar(BepBelgeTuru tur) async {
    if (gizli || bekle || taslak != null) return;
    final kayit = k;
    setState(() => bekle = true);
    try {
      final kaydedildi = await BepBelgeAktarService(widget.liste).kaydet(tur, [
        (ogrenci: widget.ogrenci, plan: kayit),
      ], etkin: () => mounted && taslak == null && k.id == kayit.id);
      if (mounted && kaydedildi) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tur.ad} belgesi kaydedildi.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              hata = e is StateError ? e.message : 'BEP belgesi kaydedilemedi.',
        );
      }
    } finally {
      if (mounted) setState(() => bekle = false);
    }
  }

  Widget islemler(bool tam) {
    final t = taslak;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      children: [
        if (t == null) ...[
          OutlinedButton(
            onPressed: bekle ? null : arsivDegistir,
            child: Text(
              k.durum == BepPlanDurumu.arsivlendi
                  ? 'Arşivden çıkar'
                  : 'Arşive kaldır',
            ),
          ),
          if (k.durum != BepPlanDurumu.arsivlendi)
            for (final tur in BepBelgeTuru.values)
              OutlinedButton(
                onPressed: bekle ? null : () => belgeAktar(tur),
                child: Text(tur.ad),
              ),
          OutlinedButton(
            onPressed: bekle ? null : () => setState(baslat),
            child: Text(
              k.durum.duzenlenebilir
                  ? 'Planı düzenle'
                  : 'Yeni revizyon oluştur',
            ),
          ),
          if (k.durum.duzenlenebilir && tam) ...[
            if (k.durum != BepPlanDurumu.onayBekliyor)
              TextButton(
                onPressed: bekle
                    ? null
                    : () => durum(BepPlanDurumu.onayBekliyor),
                child: const Text('Onaya gönder'),
              ),
            FilledButton(
              onPressed: bekle ? null : () => durum(BepPlanDurumu.onaylandi),
              child: const Text('Öğretmen olarak onayla'),
            ),
          ],
        ] else ...[
          TextButton(
            onPressed: bekle ? null : vazgec,
            child: Text(onizleme == null ? 'İptal' : 'Düzenlemeye dön'),
          ),
          if (onizleme == null)
            OutlinedButton(
              onPressed: bekle ? null : goster,
              child: const Text('Önizle'),
            ),
          FilledButton(
            onPressed: bekle || (!degisti && !yeniRevizyon) ? null : kaydet,
            child: Text(
              yeniRevizyon ? 'Yeni revizyon kaydet' : 'Taslağı kaydet',
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = taslak != null && onizleme == null;
    final p = onizleme ?? k.icerik;
    final eksik = bepPlanEksikleri(p);
    return PopScope<void>(
      canPop: !bekle && (taslak == null || gizli),
      onPopInvokedWithResult: (pop, _) {
        if (!pop && taslak != null) {
          vazgec();
        }
      },
      child: OrtakSayfa(
        appBar: ModulUstBar(
          baslikOncelikli: true,
          title: Text(form ? 'BEP Plan Düzenleyici' : 'BEP Planı Önizleme'),
        ),
        body: gizli
            ? Center(child: Text(hata ?? 'Kapsam doğrulanıyor.'))
            : form
            ? AbsorbPointer(
                absorbing: bekle,
                child: BepPlanDuzenleyici(
                  plan: taslak!,
                  degisti: () {
                    if (!degisti) {
                      setState(() => degisti = true);
                    }
                  },
                ),
              )
            : ListView(
                key: ValueKey((k.id, onizleme != null)),
                padding: const EdgeInsets.all(12),
                children: [
                  if (hata != null) Text(hata!),
                  Text(
                    onizleme == null
                        ? 'Revizyon ${k.revizyon} • ${k.durum.ad}'
                        : 'Kaydedilmemiş önizleme • ${eksik.length} eksik',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (k.durum == BepPlanDurumu.arsivlendi &&
                      k.arsivOncesiDurum != null)
                    Text('Arşiv öncesi: ${k.arsivOncesiDurum!.ad}'),
                  if (onizleme != null && eksik.isNotEmpty)
                    const Text(
                      'Eksik plan kaydedilebilir. Onay için tüm eksikleri tamamlayın.',
                    ),
                  for (final e in const {
                    'okul': 'Okul',
                    'mudur': 'Okul müdürü',
                    'ogretmen': 'Öğretmen',
                    'yil': 'Eğitim yılı',
                    'ogrenci': 'Öğrenci',
                    'no': 'Okul numarası',
                    'sinif': 'Sınıf / Şube',
                    'ders': 'Ders',
                  }.entries)
                    Text('${e.value}: ${p[e.key]}'),
                  for (final e in (p['alanlar'] as Map).entries)
                    Text('${bepAlanlar[e.key] ?? e.key}: ${e.value}'),
                  for (final r in p['kazanimlar'] as List)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(r['kazanim'] as String),
                            Text(
                              '${r['baslangic']} – ${r['bitis']} • ${BepDestek.values.byName(r['destek']).etiket}',
                            ),
                            Text(
                              (r['amac'] as Map?)?['UzunAmac']?.toString() ??
                                  'Amaç eksik',
                            ),
                            for (final a
                                in ((r['amac'] as Map?)?['KisaAmaclar']
                                        as List? ??
                                    []))
                              Text(
                                '${a['Metin']}\nÖlçüt: ${a['Olcut']}\nYöntem: ${a['Yontem']}\nMateryal: ${a['Materyal']}\nDeğerlendirme: ${a['Degerlendirme']}',
                              ),
                          ],
                        ),
                      ),
                    ),
                  for (final e in eksik) Text(e),
                ],
              ),
        bottomNavigationBar: gizli
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (bekle) const LinearProgressIndicator(),
                  if (taslak != null && k.durum.duzenlenebilir)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Yeni revizyon olarak kaydet'),
                      value: yeniRevizyon,
                      onChanged: bekle
                          ? null
                          : (v) => setState(() => yeniRevizyon = v == true),
                    ),
                  islemler(eksik.isEmpty),
                ],
              ),
      ),
    );
  }
}
