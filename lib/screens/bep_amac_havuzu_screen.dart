import 'package:flutter/material.dart';
import '../models/bep_amac.dart';
import '../models/ortak_import.dart';
import '../services/bep_amac_service.dart';
import '../services/bep_planlari_service.dart';
import '../services/belge_disari_aktar_service.dart';
import '../widgets/modul_ust_bar.dart';
import '../widgets/ortak_ui.dart';
import 'ortak_import_screen.dart';

class BepAmacHavuzuScreen extends StatefulWidget {
  const BepAmacHavuzuScreen({super.key, required this.liste});
  final BepListe liste;
  @override
  State<BepAmacHavuzuScreen> createState() => _Havuz();
}

class _Havuz extends State<BepAmacHavuzuScreen> {
  late final servis = BepAmacService(widget.liste);
  final arama = TextEditingController();
  List<BepAmac> kayitlar = [];
  int? ders, seviye;
  BepAmacDestek? destek;
  bool pasif = false, mesgul = false;
  String? hata;

  @override
  void initState() {
    super.initState();
    yukle();
  }

  @override
  void dispose() {
    arama.dispose();
    super.dispose();
  }

  Map<int, String> get dersler => {
    for (final d in widget.liste.dersler) d.dersId: d.ders,
  };
  List<BepAmac> get gorunen => kayitlar
      .where(
        (a) =>
            (pasif || a.aktif) &&
            (ders == null || a.dersId == ders) &&
            (seviye == null || a.seviye == seviye) &&
            (destek == null || a.kisalar.any((k) => k.destek == destek)) &&
            importNormalize(
              '${a.uzunAmac} ${a.kazanim} ${a.konu} ${a.alan} ${a.kisalar.map((k) => k.metin).join(' ')}',
            ).contains(importNormalize(arama.text)),
      )
      .toList();

  Future<void> calistir(Future<void> Function() f) async {
    if (mesgul) return;
    setState(() {
      mesgul = true;
      hata = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) {
        setState(() => hata = e.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => mesgul = false);
    }
  }

  Future<void> yukle() => calistir(() async {
    final rows = await servis.getir();
    if (mounted) setState(() => kayitlar = rows);
  });

  Future<void> duzenle({
    BepAmac? amac,
    bool kopya = false,
    BepKazanimKaynagi? kaynak,
  }) async {
    if (mesgul) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _AmacDuzenle(
          servis: servis,
          amac:
              amac ??
              (kaynak == null ? null : BepAmacService.yillikOnerisi(kaynak)),
          kopya: kopya,
          kaynak: kaynak,
          dersler: dersler,
        ),
      ),
    );
    if (saved == true && mounted) await yukle();
  }

  Future<BepKazanimKaynagi?> kaynakSec() async {
    final kaynaklar = await servis.kaynaklar();
    if (!mounted) return null;
    if (kaynaklar.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bu eğitim yılı için kazanım/öğrenme çıktısı ve sınıf seviyesi bulunan yıllık plan yok. Konu başlıkları kazanım kabul edilmez.',
          ),
        ),
      );
      return null;
    }
    return showModalBottomSheet<BepKazanimKaynagi>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .8,
        builder: (ctx, scroll) {
          var ara = '';
          return StatefulBuilder(
            builder: (ctx, degistir) {
              final filtered = kaynaklar
                  .where(
                    (k) => importNormalize(
                      '${k.ders} ${k.konu} ${k.kazanim}',
                    ).contains(importNormalize(ara)),
                  )
                  .toList();
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Yıllık plan kazanımı ara',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => degistir(() => ara = v),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scroll,
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final k = filtered[i];
                        return ListTile(
                          title: Text(k.kazanim),
                          subtitle: Text(
                            '${k.ders} • ${k.seviye}. sınıf\n${k.konu}\n${k.bilgi}',
                          ),
                          onTap: () => Navigator.pop(ctx, k),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> yilliktan() async {
    BepKazanimKaynagi? kaynak;
    await calistir(() async {
      kaynak = await kaynakSec();
    });
    if (mounted && kaynak != null) await duzenle(kaynak: kaynak);
  }

  Future<void> eslestir() => calistir(() async {
    final kaynak = await kaynakSec();
    if (kaynak == null || !mounted) return;
    final support = await showDialog<BepAmacDestek>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Kazanımdaki destek düzeyini seçin'),
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Henüz değerlendirilmediyse seçim yapmadan kapatın. Sistem düzey atamaz.',
            ),
          ),
          for (final s in BepAmacDestek.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, s),
              child: Text(s.ad),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Henüz değerlendirilmedi / İptal'),
          ),
        ],
      ),
    );
    if (support == null || !mounted) return;
    final results = BepAmacService.eslestir(
      await servis.getir(),
      dersId: kaynak.dersId,
      seviye: kaynak.seviye,
      kazanim: kaynak.kazanim,
      konu: kaynak.konu,
      destek: support,
      kaynakKimligi: kaynak.kimlik,
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kazanım eşleştirme'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kaynak.kazanim),
                Text(support.ad),
                const SizedBox(height: 12),
                if (results.isEmpty)
                  const Text(
                    'Eşleşme bulunamadı. Kaynak kazanımdan yeni amaç oluşturabilirsiniz. Kazanım atlanmadı.',
                  ),
                for (final r in results)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.kesin
                                ? 'Kesin eşleşme • ${r.neden}'
                                : 'Öğretmen onayı gereken öneri • ${r.neden}',
                          ),
                          Text(
                            r.amac.uzunAmac,
                            style: Theme.of(ctx).textTheme.titleSmall,
                          ),
                          for (final k in r.kisalar)
                            Text(
                              '${k.metin}\nÖlçüt: ${k.olcut}\nDeğerlendirme: ${k.degerlendirme}',
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  });

  Future<void> pasife(BepAmac a) => calistir(() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Amacı pasife al'),
        content: const Text(
          'Amaç eşleştirmelerde kullanılmayacak. Kayıt ve eski BEP planları korunur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Pasife al'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await servis.pasifeAl(a);
    final rows = await servis.getir();
    if (mounted) setState(() => kayitlar = rows);
  });

  Future<void> aktar() async {
    if (mesgul) return;
    await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => OrtakImportScreen(
          tanim: servis.importTanimi,
          birlesikKaynakSecimi: true,
        ),
      ),
    );
    if (mounted) await yukle();
  }

  Future<void> disari() => calistir(() async {
    // Dışa aktarmadan hemen önce yetki ve güncel kayıtları doğrula.
    final fresh = await servis.getir();
    final ids = gorunen.where((a) => a.aktif).map((a) => a.id).toSet();
    final rows = fresh.where((a) => a.aktif && ids.contains(a.id)).toList();
    if (rows.isEmpty) throw StateError('Dışa aktarılacak aktif amaç yok.');
    final bytes = await BelgeDisariAktarService.excelOlustur(
      servis.importTanimi,
      servis.disariKayitlari(rows),
    );
    final path = await BelgeDisariAktarService.kaydet(
      'BEP_Amac_Havuzu.xlsx',
      bytes,
    );
    if (mounted && path != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Görünen aktif amaçlar dışa aktarıldı.')),
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final rows = gorunen;
    return OrtakSayfa(
      appBar: const ModulUstBar(
        title: Text('Amaç ve Kazanım Havuzu'),
        baslikOncelikli: true,
      ),
      ustIslemler: [
        PopupMenuButton<String>(
          tooltip: 'İşlemler',
          icon: const Icon(Icons.tune),
          enabled: !mesgul,
          onSelected: (v) {
            switch (v) {
              case 'kaynak':
                yilliktan();
              case 'esle':
                eslestir();
              case 'import':
                aktar();
              case 'export':
                disari();
              case 'yenile':
                yukle();
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'kaynak',
              child: Text('Yıllık plan kazanımından ekle'),
            ),
            PopupMenuItem(value: 'esle', child: Text('Kazanım eşleştir')),
            PopupMenuItem(value: 'import', child: Text('Amaçları içe aktar')),
            PopupMenuItem(
              value: 'export',
              child: Text('Görünen aktif amaçları dışa aktar'),
            ),
            PopupMenuItem(value: 'yenile', child: Text('Yenile')),
          ],
        ),
      ],
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton.icon(
            onPressed: mesgul ? null : () => duzenle(),
            icon: const Icon(Icons.add),
            label: const Text('Amaç ekle'),
          ),
        ),
      ),
      body: Column(
        children: [
          if (mesgul && (ModalRoute.of(context)?.isCurrent ?? true))
            const LinearProgressIndicator(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  'Genel amaç havuzu öğrenci bilgisi içermez. Öğretmen onayı resmî BEP birimi onayı değildir.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (hata != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(hata!),
                    ),
                  ),
                TextField(
                  controller: arama,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Amaç veya kazanım ara',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'Aramayı temizle',
                      onPressed: () {
                        arama.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.clear),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _sec<int>(
                  'Ders',
                  ders,
                  dersler,
                  (v) => setState(() => ders = v),
                ),
                const SizedBox(height: 12),
                _sec<int>('Sınıf seviyesi', seviye, {
                  for (var i = 1; i <= 12; i++) i: '$i. sınıf',
                }, (v) => setState(() => seviye = v)),
                const SizedBox(height: 12),
                _sec<BepAmacDestek>('Destek düzeyi', destek, {
                  for (final s in BepAmacDestek.values) s: s.ad,
                }, (v) => setState(() => destek = v)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pasif kayıtları da göster'),
                  value: pasif,
                  onChanged: (v) => setState(() => pasif = v),
                ),
                Text(
                  '${rows.length} uzun amaç • ${rows.fold<int>(0, (n, a) => n + a.kisalar.length)} kısa amaç',
                ),
                if (!mesgul && rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Amaç bulunamadı. Manuel ekleyin, yıllık plan kazanımından başlayın veya ortak içe aktarmayı kullanın. Kaynaksız hazır kazanım üretilmez.',
                    ),
                  ),
                for (final a in rows)
                  Card(
                    child: ExpansionTile(
                      title: Text(a.uzunAmac),
                      subtitle: Text(
                        '${dersler[a.dersId] ?? 'Ders #${a.dersId}'} • ${a.seviye}. sınıf\n${a.onay.ad}${a.aktif ? '' : ' • Pasif'}',
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Kaynak kazanım: ${a.kazanim}'),
                              Text('Konu: ${a.konu}'),
                              Text('Kaynak: ${a.kaynakBilgisi}'),
                              Text('Ortam: ${a.ortam}'),
                              for (final k in a.kisalar)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    '${k.destek.ad}: ${k.metin}\nÖlçüt: ${k.olcut}\nYöntem: ${k.yontem}\nMateryal: ${k.materyal}\nDeğerlendirme: ${k.degerlendirme}',
                                  ),
                                ),
                              Wrap(
                                children: [
                                  TextButton(
                                    onPressed: mesgul
                                        ? null
                                        : () => duzenle(amac: a),
                                    child: const Text('Düzenle'),
                                  ),
                                  TextButton(
                                    onPressed: mesgul
                                        ? null
                                        : () => duzenle(amac: a, kopya: true),
                                    child: const Text('Kopyala'),
                                  ),
                                  if (a.aktif)
                                    TextButton(
                                      onPressed: mesgul
                                          ? null
                                          : () => pasife(a),
                                      child: const Text('Pasife al'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _sec<T>(
  String ad,
  T? value,
  Map<T, String> items,
  ValueChanged<T?> change, {
  bool tumu = true,
}) => DropdownButtonFormField<T>(
  key: ValueKey((ad, value)),
  initialValue: value,
  isExpanded: true,
  decoration: InputDecoration(labelText: ad),
  items: [
    if (tumu) DropdownMenuItem<T>(child: const Text('Tümü')),
    for (final e in items.entries)
      DropdownMenuItem(
        value: e.key,
        child: Text(e.value, overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: change,
);

class _KisaAlanlar {
  _KisaAlanlar([BepKisaAmac? k])
    : metin = TextEditingController(text: k?.metin),
      olcut = TextEditingController(text: k?.olcut),
      yontem = TextEditingController(text: k?.yontem),
      materyal = TextEditingController(text: k?.materyal),
      degerlendirme = TextEditingController(text: k?.degerlendirme),
      destek = k?.destek;
  final TextEditingController metin, olcut, yontem, materyal, degerlendirme;
  BepAmacDestek? destek;
  void dispose() {
    for (final c in [metin, olcut, yontem, materyal, degerlendirme]) {
      c.dispose();
    }
  }

  BepKisaAmac oku() => BepKisaAmac(
    metin: metin.text,
    destek: destek!,
    olcut: olcut.text,
    yontem: yontem.text,
    materyal: materyal.text,
    degerlendirme: degerlendirme.text,
  );
}

class _AmacDuzenle extends StatefulWidget {
  const _AmacDuzenle({
    required this.servis,
    required this.dersler,
    this.amac,
    this.kopya = false,
    this.kaynak,
  });
  final BepAmacService servis;
  final Map<int, String> dersler;
  final BepAmac? amac;
  final bool kopya;
  final BepKazanimKaynagi? kaynak;
  @override
  State<_AmacDuzenle> createState() => _Duzenle();
}

class _Duzenle extends State<_AmacDuzenle> {
  final form = GlobalKey<FormState>();
  late final alan = TextEditingController(text: widget.amac?.alan);
  late final konu = TextEditingController(
    text: widget.kaynak?.konu ?? widget.amac?.konu,
  );
  late final kazanim = TextEditingController(
    text: widget.kaynak?.kazanim ?? widget.amac?.kazanim,
  );
  late final uzun = TextEditingController(
    text: widget.amac == null
        ? ''
        : '${widget.amac!.uzunAmac}${widget.kopya ? ' (kopya)' : ''}',
  );
  late final bilgi = TextEditingController(
    text:
        widget.kaynak?.bilgi ??
        widget.amac?.kaynakBilgisi ??
        'Öğretmen tarafından manuel oluşturuldu',
  );
  late final ortam = TextEditingController(text: widget.amac?.ortam);
  late int? ders = widget.kaynak?.dersId ?? widget.amac?.dersId;
  late int? seviye = widget.kaynak?.seviye ?? widget.amac?.seviye;
  late String tur = widget.kaynak != null
      ? 'yillik'
      : widget.amac?.kaynakTuru ?? 'manuel';
  late BepAmacOnay onay = widget.kopya
      ? BepAmacOnay.oneri
      : widget.amac?.onay ?? BepAmacOnay.oneri;
  late bool aktif = widget.kopya ? true : widget.amac?.aktif ?? true;
  late final kisalar =
      widget.amac?.kisalar.map(_KisaAlanlar.new).toList() ?? [_KisaAlanlar()];
  bool mesgul = false;
  String? hata;
  @override
  void initState() {
    super.initState();
    if (widget.kaynak case final k?) {
      kisalar.first.yontem.text = k.yontem;
      kisalar.first.materyal.text = k.materyal;
      kisalar.first.degerlendirme.text = k.degerlendirme;
    }
  }

  @override
  void dispose() {
    for (final c in [alan, konu, kazanim, uzun, bilgi, ortam]) {
      c.dispose();
    }
    for (final k in kisalar) {
      k.dispose();
    }
    super.dispose();
  }

  Future<void> kaydet() async {
    if (mesgul || !form.currentState!.validate()) return;
    if (ders == null ||
        seviye == null ||
        kisalar.any((k) => k.destek == null)) {
      setState(
        () => hata =
            'Ders, sınıf seviyesi ve her kısa amacın destek düzeyini seçin.',
      );
      return;
    }
    final a = BepAmac(
      id: widget.kopya ? null : widget.amac?.id,
      surum: widget.kopya ? 0 : widget.amac?.surum ?? 0,
      dersId: ders!,
      seviye: seviye!,
      alan: alan.text,
      konu: konu.text,
      kazanim: kazanim.text,
      uzunAmac: uzun.text,
      kaynakKimligi: tur == 'yillik'
          ? (widget.kaynak?.kimlik ?? widget.amac?.kaynakKimligi ?? '')
          : '',
      kaynakTuru: tur,
      kaynakBilgisi: bilgi.text,
      ortam: ortam.text,
      onay: onay,
      aktif: aktif,
      kisalar: kisalar.map((k) => k.oku()).toList(),
    );
    setState(() {
      mesgul = true;
      hata = null;
    });
    try {
      await widget.servis.kaydet(a);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => hata = e.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => mesgul = false);
    }
  }

  Widget field(
    String label,
    TextEditingController c, {
    bool gerekli = false,
    bool readOnly = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: c,
      readOnly: readOnly,
      enabled: !mesgul,
      minLines: 1,
      maxLines: 4,
      decoration: InputDecoration(labelText: label),
      validator: (v) =>
          gerekli && (v ?? '').trim().isEmpty ? 'Bu alanı tamamlayın.' : null,
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !mesgul,
    child: OrtakSayfa(
      appBar: ModulUstBar(
        title: Text(
          widget.kopya
              ? 'Amacı kopyala'
              : widget.amac?.id == null
              ? 'Amaç ekle'
              : 'Amacı düzenle',
        ),
        baslikOncelikli: true,
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton(
            onPressed: mesgul ? null : kaydet,
            child: Text(mesgul ? 'Kaydediliyor…' : 'Havuza kaydet'),
          ),
        ),
      ),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (mesgul) const LinearProgressIndicator(),
            const Text(
              'Bu ekran genel amaç şablonları içindir. Öğrenci adı, tanı veya sağlık bilgisi yazmayın. Materyalleri okulunuzdaki olanaklara göre kontrol edin.',
            ),
            if (widget.kaynak != null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Yıllık plan kazanımından üç destek düzeyinde genel öneri hazırlandı. Amaçları gözden geçirip her biri için uygun ölçütü belirleyin. Öğrenciye destek düzeyi atanmadı.',
                ),
              ),
            const SizedBox(height: 16),
            if (hata != null)
              Text(
                hata!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            _sec<int>(
              'Ders',
              ders,
              widget.dersler,
              mesgul ? (_) {} : (v) => setState(() => ders = v),
              tumu: false,
            ),
            const SizedBox(height: 14),
            _sec<int>(
              'Sınıf seviyesi',
              seviye,
              {for (var i = 1; i <= 12; i++) i: '$i. sınıf'},
              (v) => setState(() => seviye = v),
              tumu: false,
            ),
            const SizedBox(height: 14),
            field('Branş veya alan', alan),
            field('Konu', konu),
            field(
              'Kaynak kazanım',
              kazanim,
              gerekli: true,
              readOnly: tur == 'yillik',
            ),
            _sec<String>(
              'Kaynak türü',
              tur,
              {
                'manuel': 'Öğretmen tarafından oluşturulan',
                'bep': 'Mevcut BEP planından kişiselleştirilmemiş şablon',
                'sablon': 'Hazır amaç şablonu',
                'import': 'İçe aktarılan',
                if (tur == 'yillik') 'yillik': 'Yıllık plan kazanımı',
              },
              (v) {
                if (v != null) setState(() => tur = v);
              },
              tumu: false,
            ),
            const SizedBox(height: 14),
            field('Kaynak bilgisi', bilgi, gerekli: true),
            field('Uzun dönemli amaç', uzun, gerekli: true),
            field('Eğitim ortamı düzenlemeleri', ortam),
            for (var i = 0; i < kisalar.length; i++)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kısa dönemli amaç ${i + 1}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      field('Kısa amaç', kisalar[i].metin, gerekli: true),
                      _sec<BepAmacDestek>(
                        'Destek düzeyi ${i + 1}',
                        kisalar[i].destek,
                        {for (final d in BepAmacDestek.values) d: d.ad},
                        (v) => setState(() => kisalar[i].destek = v),
                        tumu: false,
                      ),
                      const SizedBox(height: 14),
                      field('Başarı ölçütü', kisalar[i].olcut),
                      field('Öğretim yöntem ve teknikleri', kisalar[i].yontem),
                      field('Kullanılacak materyaller', kisalar[i].materyal),
                      field(
                        'Değerlendirme yöntem ve teknikleri',
                        kisalar[i].degerlendirme,
                      ),
                      if (kisalar.length > 1)
                        TextButton(
                          onPressed: mesgul
                              ? null
                              : () => setState(() {
                                  kisalar.removeAt(i).dispose();
                                }),
                          child: const Text('Bu kısa amacı kaldır'),
                        ),
                    ],
                  ),
                ),
              ),
            TextButton.icon(
              onPressed: mesgul
                  ? null
                  : () => setState(() => kisalar.add(_KisaAlanlar())),
              icon: const Icon(Icons.add),
              label: const Text('Kısa amaç ekle'),
            ),
            _sec<BepAmacOnay>(
              'Onay durumu',
              onay,
              {for (final o in BepAmacOnay.values) o: o.ad},
              (v) {
                if (v != null) setState(() => onay = v);
              },
              tumu: false,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Öğretmen onayı resmî BEP geliştirme birimi onayı değildir. Örnek kayıtlar otomatik eşleştirmeye alınmaz.',
              ),
            ),
            if (widget.amac?.id != null && !widget.kopya)
              SwitchListTile(
                title: const Text('Aktif'),
                value: aktif,
                onChanged: mesgul ? null : (v) => setState(() => aktif = v),
              ),
          ],
        ),
      ),
    ),
  );
}
