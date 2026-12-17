import 'package:flutter/material.dart';
import '../widgets/ortak_ui.dart';
import '../widgets/modul_ust_bar.dart';
import '../services/bep_planlari_service.dart';
import '../services/bep_sihirbaz_service.dart';
import 'bireysel_yillik_plan_import_screen.dart';
import '../models/bep_otomatik_plan.dart';
import 'bep_otomatik_plan_screen.dart';

class BepSihirbazScreen extends StatefulWidget {
  const BepSihirbazScreen({
    super.key,
    required this.liste,
    required this.secimler,
    this.sinif,
    this.ders,
  });
  final BepListe liste;
  final Set<(int, int, int)> secimler;
  final int? sinif, ders;
  @override
  State<BepSihirbazScreen> createState() => _Sihirbaz();
}

class _Sihirbaz extends State<BepSihirbazScreen> with WidgetsBindingObserver {
  static const basliklar = [
    'Öğrenci seçimi',
    'Ders seçimi',
    'Yıllık plan seçimi',
    'Eğitsel performans',
    'Plan bilgileri ve önizleme',
  ];
  BepListe get l => widget.liste;
  late int? sinif = widget.sinif;
  BepOgrenci? o;
  final oturumlar = <int, BepSihirbazService>{};
  final secimler = <int, Set<int>>{};
  BepSihirbazService get servis => oturumlar[o!.kayitId]!;
  Set<int> get dersler => secimler[o!.kayitId]!;
  Iterable<BepGirdi> get girdiler => dersler.map((id) => servis.girdiler[id]!);
  int adim = 0;
  String arama = '';
  bool bekle = false, gizli = false;
  String? hata;
  Iterable<BepOgrenci> get uygun => l.ogrenciler.where((e) => e.bep);
  @override
  void initState() {
    super.initState();
    if (!uygun.any((e) => e.sinifId == sinif)) sinif = null;
    WidgetsBinding.instance.addObserver(this);
    for (final e in uygun) {
      final ids = widget.secimler
          .where((v) => v.$1 == e.id && v.$2 == e.sinifId)
          .map((v) => v.$3)
          .toSet();
      if (ids.isNotEmpty) {
        secimler[e.kayitId] = ids;
        o = e;
      }
    }
    if (secimler.length != 1) {
      o = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      setState(() => gizli = true);
    }
    if (state == AppLifecycleState.resumed && gizli) {
      _kontrol();
    }
  }

  Future<void> _kontrol() async {
    try {
      final g = await const BepPlanlariService().listele(l.yil);
      if (g.baglam.okulId != l.baglam.okulId ||
          g.baglam.ogretmenProfilId != l.baglam.ogretmenProfilId ||
          !g.ogrenciler.toSet().containsAll(uygun) ||
          !g.dersler.toSet().containsAll(l.dersler)) {
        throw StateError('Kapsam değişti.');
      }
      if (mounted) {
        setState(() => gizli = false);
      }
    } catch (_) {
      if (mounted) {
        Navigator.pop(context, false);
      }
    }
  }

  Future<void> _islem(Future<void> Function() fn) async {
    if (bekle || gizli) return;
    FocusScope.of(context).unfocus();
    setState(() {
      bekle = true;
      hata = null;
    });
    try {
      await fn();
    } catch (_) {
      if (mounted) {
        setState(
          () => hata =
              'İşlem tamamlanamadı. Atama, ders veya taslak değişmiş olabilir. Listeyi yenileyin.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => bekle = false);
      }
    }
  }

  Future<void> _ileri() => _islem(() async {
    if (adim == 0) {
      final s = oturumlar.putIfAbsent(
        o!.kayitId,
        () => BepSihirbazService(l, o!),
      );
      await s.yukle();
      if (!mounted) return;
      final ids = secimler.putIfAbsent(
        o!.kayitId,
        () => {if (widget.ders != null) widget.ders!},
      );
      ids.removeWhere((id) => !s.girdiler.containsKey(id) || _hazir(id));
    }
    if (adim == 4) {
      await _kaydet();
      return;
    }
    adim++;
  });
  bool _hazir(int id) => l.satirlar.any(
    (r) =>
        r.ogrenciId == o!.id &&
        r.ders.sinifId == o!.sinifId &&
        r.ders.dersId == id &&
        r.durum == BepDurum.hazir,
  );
  Future<void> _kaydet() async {
    await servis.kaydet(dersler);
    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _ekle(BepGirdi g) => _islem(() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BireyselYillikPlanImportScreen(
          baslangicDersId: g.ders.dersId,
          baslangicSinifSeviyesi: servis.seviye,
        ),
      ),
    );
    if (mounted) {
      await servis.yukle();
    }
  });
  String _ara(String v) =>
      v.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase().trim();
  Widget _kart(List<Widget> items) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      ),
    ),
  );
  Widget _baslik(String ad) => Text(
    ad,
    style: Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
  );
  List<Widget> _ogrenci() {
    final siniflar = {for (final e in uygun) e.sinifId: e.sinif};
    final bulunan = uygun.where(
      (e) =>
          (sinif == null || e.sinifId == sinif) &&
          _ara('${e.ad} ${e.no}').contains(_ara(arama)),
    );
    return [
      _kart([
        DropdownButtonFormField<int>(
          initialValue: sinif,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Sınıf ve şube'),
          items: [
            const DropdownMenuItem(child: Text('Tüm sınıflar')),
            for (final e in siniflar.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() {
            sinif = v;
            o = null;
          }),
        ),
        const SizedBox(height: 12),
        TextFormField(
          initialValue: arama,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Ad veya okul numarası',
          ),
          onChanged: (v) => setState(() {
            arama = v;
            o = null;
          }),
        ),
      ]),
      if (secimler.length > 1)
        const Text(
          'Her öğrenci için ayrı ilerleyin. Seçtiğiniz dersler öğrenciye göre getirilecek.',
        ),
      if (bulunan.isEmpty)
        Text(
          uygun.isEmpty
              ? 'Önce BEP Öğrenci Ata ekranından öğrenci atayın.'
              : 'Eşleşen öğrenci bulunamadı.',
        ),
      for (final e in bulunan)
        Card(
          child: ListTile(
            selected: o == e,
            leading: Icon(o == e ? Icons.check_circle : Icons.person_outline),
            title: Text(e.ad),
            subtitle: Text('${e.sinif} • No ${e.no}'),
            onTap: () => setState(() => o = e),
          ),
        ),
    ];
  }

  List<Widget> _ders() => [
    const Text(
      'Her ders için ayrı bir taslak kaydedilir. Var olan taslağı seçerek devam edebilirsiniz.',
    ),
    for (final g in servis.girdiler.values)
      Card(
        child: CheckboxListTile(
          value: dersler.contains(g.ders.dersId),
          title: Text(g.ders.ders),
          subtitle: Text(
            _hazir(g.ders.dersId)
                ? 'Hazır'
                : g.surum > 0
                ? 'Taslak • Devam et'
                : 'Hazırlanmadı',
          ),
          onChanged: _hazir(g.ders.dersId)
              ? null
              : (v) => setState(() {
                  if (v == true) {
                    dersler.add(g.ders.dersId);
                  } else {
                    dersler.remove(g.ders.dersId);
                  }
                }),
        ),
      ),
  ];
  Widget _yillik(BepGirdi g) => _kart([
    _baslik(g.ders.ders),
    Text('${servis.seviye ?? o!.sinif}. sınıf • ${l.yil}'),
    if (g.kaynaklar.isEmpty) ...[
      const Text(
        'Uygun yıllık plan bulunamadı. Eksik bilgileri taslak olarak kaydedebilirsiniz.',
      ),
      if (l.yil == l.baglam.egitimOgretimYili)
        OutlinedButton.icon(
          onPressed: () => _ekle(g),
          icon: const Icon(Icons.upload_file),
          label: const Text('Yıllık plan yükle'),
        )
      else
        const Text('Yüklemek için ilgili eğitim yılını etkinleştirin.'),
    ],
    for (final p in g.kaynaklar)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          g.planId == p.id
              ? Icons.radio_button_checked
              : Icons.radio_button_off,
        ),
        title: Text(p.ad),
        subtitle: Text(
          '${p.konu} konu • ${p.kazanim.length} kazanım\n${p.tarih}',
        ),
        onTap: () => setState(() => g.planId = p.id),
      ),
  ]);
  final _kopyalar = <BepGirdi>{};
  List<Widget> _performans(BepGirdi g) => [
    _kart([
      _baslik(g.ders.ders),
      if (g != girdiler.first && !_kopyalar.contains(g))
        TextButton(
          onPressed: () => setState(() {
            for (final e in girdiler.first.alanlar.entries) {
              if ((g.alanlar[e.key] ?? '').isEmpty) {
                g.alanlar[e.key] = e.value;
              }
            }
            _kopyalar.add(g);
          }),
          child: const Text('İlk dersin gözlem notlarını kopyala'),
        ),
      for (final e in bepAlanlar.entries)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.value),
              TextFormField(
                key: ValueKey((g, e.key, _kopyalar.contains(g))),
                initialValue: g.alanlar[e.key],
                decoration: const InputDecoration(
                  hintText: 'Gözleminizi yazın',
                ),
                minLines: 2,
                maxLines: null,
                onChanged: (v) => g.alanlar[e.key] = v,
              ),
            ],
          ),
        ),
      const SizedBox(height: 12),
      _baslik('Kazanım bazında destek'),
      if (g.eskiGozlemVar)
        const Text(
          'Önceki kaynakların değerlendirmeleri saklanır; bu kaynağa otomatik aktarılmaz.',
        ),
      if (g.plan == null)
        const Text('Kaynak plan olmadan yalnız gözlem notları kaydedilir.')
      else if (g.plan!.kazanim.isEmpty)
        const Text('Bu planda kayıtlı kazanım yok.'),
    ]),
    for (final k in g.plan?.kazanim ?? const <BepKaynakKazanim>[])
      _kart([
        Text(k.metin),
        if (k.hafta.isNotEmpty) Text(k.hafta),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(g.destekGetir(k).etiket),
          trailing: const Icon(Icons.expand_more),
          onTap: () async {
            final v = await showModalBottomSheet<BepDestek>(
              context: context,
              builder: (ctx) => SafeArea(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final d in BepDestek.values)
                        ListTile(
                          selected: d == g.destekGetir(k),
                          title: Text(d.etiket),
                          onTap: () => Navigator.pop(ctx, d),
                        ),
                    ],
                  ),
                ),
              ),
            );
            if (v != null && mounted) {
              setState(() => g.destekSec(k, v));
            }
          },
        ),
      ]),
  ];
  List<Widget> _ozet() => [
    _kart([
      _baslik(l.baglam.okulAdi),
      Text(
        'Okul müdürü • ${servis.mudur.isEmpty ? 'Belirtilmemiş' : servis.mudur}',
      ),
      Text('Öğretmen • ${l.baglam.ogretmenAdi}'),
      Text('Eğitim yılı • ${l.yil}'),
    ]),
    for (final g in girdiler)
      _kart([
        _baslik(g.ders.ders),
        if (g.plan == null)
          const Text('Kaynak plan eksik • Yalnız taslak')
        else ...[
          Text(g.plan!.ad),
          Text(g.plan!.tarih),
        ],
        for (final e in bepAlanlar.entries)
          if (g.alanlar[e.key]?.trim().isNotEmpty ?? false) ...[
            const Divider(),
            _baslik(e.value),
            Text(g.alanlar[e.key]!),
          ],
        for (final k in g.plan?.kazanim ?? const <BepKaynakKazanim>[]) ...[
          const Divider(),
          Text(k.metin),
          if (k.hafta.isNotEmpty) Text(k.hafta),
          Text(
            g.destekGetir(k).etiket,
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ],
      ]),
    Text(
      _kaynakEksik
          ? 'Otomatik plan için her seçili derse kaynak plan gerekir. Gözlemleri taslak olarak kaydedebilirsiniz.'
          : 'Girdi taslağını kaydedebilir veya otomatik plan önizlemesine geçebilirsiniz.',
    ),
  ];
  bool get _kaynakEksik => secimler.entries.any(
    (e) => e.value.any((id) {
      final oturum = oturumlar[e.key];
      return oturum?.basladi == true && oturum?.girdiler[id]?.plan == null;
    }),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => _sayfa(context, bounds.maxWidth),
  );

  Widget _sayfa(BuildContext context, double genislik) {
    final ikiSatir = adim > 0 && adim < 4 && genislik < 450;
    final devam = adim == 0
        ? o != null
        : dersler.isNotEmpty &&
              (adim != 2 ||
                  girdiler.every((g) => g.plan != null || g.kaynaklar.isEmpty));
    return OrtakSayfa(
      appBar: ModulUstBar(
        baslikOncelikli: true,
        title: Text(
          genislik < 350
              ? 'BEP'
              : genislik < 450
              ? 'BEP Planı'
              : 'BEP Planı Oluştur',
        ),
      ),
      bottomNavigationBar: gizli || MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : Wrap(
              alignment: WrapAlignment.center,
              runSpacing: 4,
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: ikiSatir ? genislik * .39 : null,
                  child: TextButton(
                    onPressed: bekle
                        ? null
                        : () => Navigator.pop(context, false),
                    child: const Text('İptal'),
                  ),
                ),
                if (adim > 0)
                  SizedBox(
                    width: ikiSatir ? genislik * .39 : null,
                    child: OutlinedButton(
                      onPressed: bekle
                          ? null
                          : () => setState(() {
                              adim--;
                              hata = null;
                            }),
                      child: const Text('Geri'),
                    ),
                  ),
                if (adim > 0 && adim < 4)
                  TextButton(
                    onPressed: bekle || dersler.isEmpty
                        ? null
                        : () => _islem(_kaydet),
                    child: const Text('Taslak Kaydet'),
                  ),
                FilledButton(
                  onPressed: bekle || !devam ? null : _ileri,
                  child: Text(adim == 4 ? 'Taslak Kaydet' : 'İleri'),
                ),
                if (adim == 4)
                  FilledButton(
                    onPressed: bekle || _kaynakEksik
                        ? null
                        : () => _islem(() async {
                            final istekler = <BepPlanIstegi>[];
                            for (final e in uygun.where(
                              (e) => secimler[e.kayitId]?.isNotEmpty ?? false,
                            )) {
                              final s = oturumlar.putIfAbsent(
                                e.kayitId,
                                () => BepSihirbazService(l, e),
                              );
                              if (!s.basladi) await s.yukle();
                              for (final id in secimler[e.kayitId]!) {
                                if (s.girdiler[id]?.plan == null) {
                                  if (mounted) {
                                    setState(
                                      () => hata =
                                          'Otomatik plan için her seçili derse kaynak plan gerekir.',
                                    );
                                  }
                                  return;
                                }
                                istekler.add(BepPlanIstegi.sihirbaz(s, id));
                              }
                            }
                            if (!mounted) return;
                            final sonuc = await Navigator.push<bool>(
                              this.context,
                              MaterialPageRoute(
                                builder: (_) => BepOtomatikPlanScreen(
                                  liste: l,
                                  istekler: istekler,
                                ),
                              ),
                            );
                            if (mounted && sonuc == true) {
                              Navigator.pop(this.context, true);
                            }
                          }),
                    child: const Text('Otomatik plan oluştur'),
                  ),
              ],
            ),
      body: gizli
          ? const SizedBox.shrink()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _baslik('Adım ${adim + 1}/5 • ${basliklar[adim]}'),
                      if (adim > 0)
                        Text('${o!.ad} • ${o!.sinif} • No ${o!.no}'),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: bekle ? null : (adim + 1) / 5,
                      ),
                      if (hata != null)
                        Text(
                          hata!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: bekle,
                    child: ListView(
                      key: ValueKey(adim),
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 24),
                      children: switch (adim) {
                        0 => _ogrenci(),
                        1 => _ders(),
                        2 => [for (final g in girdiler) _yillik(g)],
                        3 => [for (final g in girdiler) ..._performans(g)],
                        _ => _ozet(),
                      },
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
