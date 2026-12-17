import 'bep_sihirbaz_screen.dart';

import 'package:flutter/material.dart';

import '../services/bep_planlari_service.dart';
import '../services/bep_belge_aktar_service.dart';
import '../widgets/ana_sayfa_gorunumu.dart';
import '../widgets/modul_ust_bar.dart';
import '../widgets/ortak_ui.dart';
import 'bep_ogrenci_ata_screen.dart';
import 'bep_arsiv_screen.dart';
import 'bep_amac_havuzu_screen.dart';
import '../models/bep_otomatik_plan.dart';
import '../services/bep_otomatik_plan_service.dart';
import 'bep_otomatik_plan_screen.dart';

class BepPlanlariScreen extends StatefulWidget {
  const BepPlanlariScreen({
    super.key,
    this.service = const BepPlanlariService(),
  });
  final BepPlanlariService service;
  @override
  State<BepPlanlariScreen> createState() => _BepPlanlariState();
}

class _BepPlanlariState extends State<BepPlanlariScreen>
    with WidgetsBindingObserver {
  final _arama = TextEditingController();
  final _secim = <(int, int, int)>{};
  BepListe? _liste;
  int? _sinif, _ders;
  bool _hata = false, _gizli = false;
  int _istek = 0;
  bool _aktariliyor = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _yukle();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _arama.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _gizli) {
      _gizli = false;
      _yukle();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _istek++;
      setState(() {
        _gizli = true;
        _liste = null;
        _temizle();
      });
    }
  }

  void _temizle() {
    _sinif = null;
    _ders = null;
    _arama.clear();
    _secim.clear();
  }

  Future<void> _yukle([String? yil]) async {
    final istek = ++_istek;
    setState(() {
      _liste = null;
      _hata = false;
      _temizle();
    });
    try {
      final liste = await widget.service.listele(yil);
      if (mounted && istek == _istek) setState(() => _liste = liste);
    } catch (_) {
      if (mounted && istek == _istek) setState(() => _hata = true);
    }
  }

  String _ara(String s) =>
      s.trim().replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  Future<void> _plan([BepSatir? satir]) async {
    final liste = _liste;
    if (liste == null || _gizli) return;
    final secimler = satir == null
        ? _secim
        : {(satir.ogrenciId, satir.ders.sinifId, satir.ders.dersId)};
    final sonuc = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BepSihirbazScreen(
          liste: liste,
          secimler: {...secimler},
          sinif: _sinif,
          ders: _ders,
        ),
      ),
    );
    if (mounted && sonuc == true) {
      await _yukle(liste.yil);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('BEP taslağı kaydedildi.')),
        );
      }
    }
  }

  Future<void> _ata() async {
    final liste = _liste;
    if (liste == null) return;
    final kaydedildi = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BepOgrenciAtaScreen(
          liste: liste,
          service: widget.service,
          sinif: _sinif,
        ),
      ),
    );
    if (mounted && !_gizli && kaydedildi == true) await _yukle(liste.yil);
  }

  Future<void> _arsivAc() async {
    final liste = _liste;
    if (liste == null || _gizli) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => BepArsivScreen(liste: liste, service: widget.service),
      ),
    );
    if (mounted && !_gizli) await _yukle(liste.yil);
  }

  Future<void> _otomatik() async {
    final l = _liste;
    if (l == null || _gizli) return;
    final secimler = {..._secim};
    if (secimler.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Öğrenci ve ders satırlarını seçin.')),
      );
      return;
    }
    final istekler = <BepPlanIstegi>[];
    final servis = BepOtomatikPlanService(l);
    try {
      for (final secim in secimler) {
        final o = l.ogrenciler.firstWhere(
          (o) => o.id == secim.$1 && o.sinifId == secim.$2 && o.bep,
        );
        final kayitlar = await servis.kayitlar(o, secim.$3);
        istekler.add(
          kayitlar.isEmpty
              ? BepPlanIstegi(ogrenci: o, dersId: secim.$3)
              : BepPlanIstegi.kayittan(o, kayitlar.first),
        );
      }
      if (!mounted) return;
      final sonuc = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => BepOtomatikPlanScreen(liste: l, istekler: istekler),
        ),
      );
      if (mounted && sonuc == true) await _yukle(l.yil);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Plan açılamadı. Listeyi yenileyin.')),
        );
      }
    }
  }

  Future<void> _onizle(BepSatir r, {bool duzenle = false}) async {
    final l = _liste;
    if (l == null) return;
    try {
      final o = l.ogrenciler.firstWhere(
        (o) => o.id == r.ogrenciId && o.sinifId == r.ders.sinifId,
      );
      final kayitlar = await BepOtomatikPlanService(
        l,
      ).kayitlar(o, r.ders.dersId);
      if (!mounted) return;
      if (kayitlar.isEmpty) {
        await _plan(r);
        return;
      }
      final secim = kayitlar.length == 1
          ? kayitlar.single
          : await showDialog<BepPlanKaydi>(
              context: context,
              builder: (ctx) => SimpleDialog(
                title: const Text('Plan revizyonları'),
                children: [
                  for (final p in kayitlar)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, p),
                      child: Text('Revizyon ${p.revizyon} • ${p.durum.ad}'),
                    ),
                ],
              ),
            );
      if (secim == null || !mounted || _gizli || l != _liste) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => BepKayitOnizlemeScreen(
            liste: l,
            ogrenci: o,
            kayit: secim,
            duzenle: duzenle,
          ),
        ),
      );
      if (mounted) await _yukle(l.yil);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Plan açılamadı. Listeyi yenileyin.')),
        );
      }
    }
  }

  Future<void> _belgeAktar(BepBelgeTuru tur) async {
    final liste = _liste;
    if (liste == null || _gizli || _aktariliyor || _secim.isEmpty) return;
    final secimler = _secim.toList();
    setState(() => _aktariliyor = true);
    void bildir(String metin) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(metin)));
      }
    }

    try {
      if (secimler.length > 40) {
        throw StateError('Bir dosyada en çok 40 plan aktarılabilir.');
      }
      final planServisi = BepOtomatikPlanService(liste);
      final cikti = <BepBelgeSecimi>[];
      for (final secim in secimler) {
        final o = liste.ogrenciler.firstWhere(
          (o) => o.id == secim.$1 && o.sinifId == secim.$2 && o.bep,
        );
        final kayitlar = await planServisi.kayitlar(o, secim.$3);
        if (!mounted || _gizli || _liste != liste) return;
        if (kayitlar.isEmpty) {
          throw StateError(
            'Seçili satırlardan birinin kayıtlı BEP planı yok. Önce planı kaydedin.',
          );
        }
        final plan = kayitlar.length == 1
            ? kayitlar.single
            : await showDialog<BepPlanKaydi>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: Text('${o.ad}: plan revizyonu'),
                  children: [
                    for (final p in kayitlar)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, p),
                        child: Text('Revizyon ${p.revizyon} • ${p.durum.ad}'),
                      ),
                  ],
                ),
              );
        if (plan == null || !mounted || _gizli || _liste != liste) return;
        cikti.add((ogrenci: o, plan: plan));
      }
      if (await BepBelgeAktarService(
        liste,
      ).kaydet(tur, cikti, etkin: () => mounted)) {
        bildir('${tur.ad} belgesi kaydedildi.');
      }
    } catch (e) {
      bildir(e is StateError ? e.message : 'BEP belgesi kaydedilemedi.');
    } finally {
      if (mounted) setState(() => _aktariliyor = false);
    }
  }

  void _bilgi() => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('BEP Hakkında'),
      content: const SingleChildScrollView(
        child: Text(
          'Bireyselleştirilmiş Eğitim Programı (BEP), öğrencinin eğitim ihtiyaçlarına göre hazırlanır. '
          'Öğrenci ataması mevcut resmî kararı kaydeder. Uygulama tanı koymaz veya yerleştirme kararı vermez.\n\n'
          'Yalnızca kendi derslerinizi görebilirsiniz. Amaç havuzu ve yıllık planlardan otomatik plan taslağı oluşturabilirsiniz. Eksik bilgiler öğretmen tarafından tamamlanır. Kayıtlı planlar Word ve PDF olarak dışa aktarılabilir.',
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

  @override
  Widget build(BuildContext context) => OrtakSayfa(
    appBar: const ModulUstBar(
      baslikOncelikli: true,
      title: Text('BEP Planları'),
    ),
    ustIslemler: [
      PopupMenuButton<String>(
        tooltip: 'İşlemler',
        icon: const Icon(Icons.tune),
        enabled: !_gizli && _liste != null,
        onSelected: (v) {
          if (v == 'otomatik') {
            _otomatik();
          } else if (v == 'havuz') {
            final liste = _liste;
            if (liste != null) {
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => BepAmacHavuzuScreen(liste: liste),
                ),
              );
            }
          } else if (v == 'yenile') {
            _yukle(_liste?.yil);
          } else {
            setState(_temizle);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'otomatik',
            child: Text('Seçilenler için otomatik plan oluştur'),
          ),
          PopupMenuItem(value: 'havuz', child: Text('Amaç ve Kazanım Havuzu')),
          PopupMenuItem(value: 'yenile', child: Text('Yenile')),
          PopupMenuItem(
            value: 'temizle',
            child: Text('Filtreleri ve seçimi temizle'),
          ),
        ],
      ),
    ],
    bottomNavigationBar:
        _liste == null || MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : _BepIslemler(
            _ata,
            _plan,
            word: _secim.isEmpty || _aktariliyor
                ? null
                : () => _belgeAktar(BepBelgeTuru.word),
            pdf: _secim.isEmpty || _aktariliyor
                ? null
                : () => _belgeAktar(BepBelgeTuru.pdf),
          ),
    body: Builder(
      builder: (ctx) {
        if (_gizli) return const SizedBox.shrink();
        if (_hata) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, size: 42),
                  const SizedBox(height: 12),
                  const Text(
                    'BEP Planları açılamadı. Bireysel öğretmen modunu, etkin okul ve öğretmen profilini kontrol edin.',
                    textAlign: TextAlign.center,
                  ),
                  TextButton.icon(
                    onPressed: () => _yukle(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Tekrar dene'),
                  ),
                ],
              ),
            ),
          );
        }
        final liste = _liste;
        if (liste == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListenableBuilder(
          listenable: OrtakGorunumTercihi.instance,
          builder: (ctx, _) => _icerik(ctx, liste),
        );
      },
    ),
  );

  Widget _icerik(BuildContext ctx, BepListe liste) {
    final tema = Theme.of(ctx);
    final renk = tema.colorScheme;
    final kompakt = OrtakGorunumTercihi.instance.kompakt;
    final aranan = _ara(_arama.text);
    final gruplar = <(int, int), List<BepSatir>>{};
    var plan = 0;
    for (final r in liste.satirlar) {
      if (_sinif != null && r.ders.sinifId != _sinif) continue;
      if (_ders != null && r.ders.dersId != _ders) continue;
      if (!_ara('${r.ad} ${r.no}').contains(aranan)) continue;
      gruplar.putIfAbsent((r.ogrenciId, r.ders.sinifId), () => []).add(r);
      plan++;
    }
    final sayi = gruplar.keys.map((k) => k.$1).toSet().length;
    final ogrenciler = gruplar.values.toList();
    final bos = liste.satirlar.isEmpty;
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.all(kompakt ? 9 : 14),
      itemCount: 4 + (ogrenciler.isEmpty ? 1 : ogrenciler.length),
      itemBuilder: (ctx, i) {
        if (i == 0) return _BepSekmeler(_ata, _plan, _arsivAc);
        if (i == 1) return _filtreler(ctx, liste, kompakt);
        if (i == 2) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            margin: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: renk.primaryContainer.withValues(alpha: .65),
              borderRadius: BorderRadius.circular(OrtakUi.radius),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.people, color: renk.primary, size: 21),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        '$sayi BEP öğrencisi  •  $plan ders planı',
                        style: tema.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: _bilgi,
                  icon: const Icon(Icons.info_outline, size: 18),
                  label: const Text('BEP Hakkında'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                  ),
                ),
              ],
            ),
          );
        }
        if (i == 3) {
          return _secim.isEmpty
              ? const SizedBox.shrink()
              : Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(_secim.clear),
                    icon: const Icon(Icons.close),
                    label: Text('${_secim.length} seçim • Temizle'),
                  ),
                );
        }
        if (ogrenciler.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Icon(
                    bos ? Icons.person_outline : Icons.search_off,
                    size: 42,
                    color: renk.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    bos
                        ? 'BEP öğrencisi bulunmuyor'
                        : 'Eşleşen öğrenci bulunamadı',
                    textAlign: TextAlign.center,
                    style: tema.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  if (bos)
                    Text(
                      liste.dersler.isEmpty
                          ? 'Bu eğitim yılında ders programınıza bağlı sınıf bulunamadı.'
                          : 'BEP ataması yapılan öğrenciler ve dersleri burada görünecek.',
                      textAlign: TextAlign.center,
                    )
                  else
                    TextButton(
                      onPressed: () => setState(_temizle),
                      child: const Text('Filtreleri temizle'),
                    ),
                ],
              ),
            ),
          );
        }
        final grup = ogrenciler[i - 4];
        final o = grup.first;
        return Card(
          key: ValueKey((liste.yil, o.ogrenciId, o.ders.sinifId)),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            initiallyExpanded: true,
            dense: kompakt,
            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
            childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            shape: const Border(),
            collapsedShape: const Border(),
            leading: CircleAvatar(
              backgroundColor: renk.primaryContainer,
              child: Icon(Icons.person, color: renk.primary),
            ),
            title: OrtakBaslik(
              o.ad,
              maxLines: 6,
              style: tema.textTheme.titleMedium,
            ),
            subtitle: Text('${o.ders.sinif}  •  No: ${o.no}'),
            children: [for (final r in grup) _satir(ctx, r, kompakt)],
          ),
        );
      },
    );
  }

  Widget _filtreler(BuildContext ctx, BepListe liste, bool kompakt) {
    final siniflar = {for (final d in liste.dersler) d.sinifId: d.sinif};
    final dersler = {
      for (final d in liste.dersler)
        if (_sinif == null || d.sinifId == _sinif) d.dersId: d.ders,
    };
    Widget sec<T extends Object>(
      String ad,
      T? deger,
      Map<T, String> degerler,
      ValueChanged<T?> degis, {
      String? tumu,
    }) => DropdownButtonFormField<T>(
      key: ValueKey((ad, deger)),
      initialValue: deger,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: ad,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 12,
        ),
      ),
      hint: tumu == null ? null : Text(tumu, overflow: TextOverflow.ellipsis),
      items: [
        if (tumu != null) DropdownMenuItem<T>(child: Text(tumu)),
        for (final e in degerler.entries)
          DropdownMenuItem<T>(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: degis,
    );
    final sinif = sec<int>(
      'Sınıf',
      _sinif,
      siniflar,
      (v) => setState(() {
        _sinif = v;
        _ders = null;
        _secim.clear();
      }),
      tumu: 'Tüm sınıflar',
    );
    final ders = sec<int>(
      'Ders',
      _ders,
      dersler,
      (v) => setState(() {
        _ders = v;
        _secim.clear();
      }),
      tumu: 'Tüm dersler',
    );
    final bosluk = SizedBox(height: kompakt ? 12 : 16);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(kompakt ? 12 : 16),
        child: Column(
          children: [
            sec<String>(
              'Eğitim Öğretim Yılı',
              liste.yil,
              {for (final yil in liste.yillar) yil: yil},
              (v) {
                if (v != null && v != liste.yil) _yukle(v);
              },
            ),
            bosluk,
            LayoutBuilder(
              builder: (context, c) =>
                  c.maxWidth < 290 * MediaQuery.textScalerOf(context).scale(1)
                  ? Column(children: [sinif, bosluk, ders])
                  : Row(
                      children: [
                        Expanded(child: sinif),
                        const SizedBox(width: 10),
                        Expanded(child: ders),
                      ],
                    ),
            ),
            bosluk,
            TextField(
              controller: _arama,
              onChanged: (_) => setState(_secim.clear),
              decoration: InputDecoration(
                hintText: 'Öğrenci ara...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _arama.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Aramayı temizle',
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() {
                          _arama.clear();
                          _secim.clear();
                        }),
                      ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _satir(BuildContext ctx, BepSatir r, bool kompakt) {
    final id = (r.ogrenciId, r.ders.sinifId, r.ders.dersId);
    final secili = _secim.contains(id);
    final tema = Theme.of(ctx);
    final renk = tema.colorScheme;
    final (ad, ikon, ton) = switch (r.durum) {
      BepDurum.hazir => ('Hazır', Icons.check, Colors.green),
      BepDurum.taslak => ('Taslak', Icons.description_outlined, Colors.blue),
      BepDurum.hazirlanmadi => (
        'Hazırlanmadı',
        Icons.hourglass_empty,
        Colors.orange,
      ),
    };
    final yazi = tema.brightness == Brightness.dark
        ? ton.shade100
        : ton.shade900;
    final rozet = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: ton.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 16, color: yazi),
          const SizedBox(width: 3),
          Text(
            ad,
            style: tema.textTheme.labelMedium?.copyWith(
              color: yazi,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
    final adSatiri = Row(
      children: [
        Checkbox(
          value: secili,
          semanticLabel: '${r.ad} • ${r.ders.ders}',
          onChanged: (v) => setState(() {
            if (v == true) {
              _secim.add(id);
            } else {
              _secim.remove(id);
            }
          }),
        ),
        Expanded(
          child: OrtakBaslik(
            r.ders.ders,
            maxLines: 12,
            style: tema.textTheme.titleSmall,
          ),
        ),
      ],
    );
    final islemler = Wrap(
      children: [
        if (r.durum == BepDurum.hazirlanmadi)
          IconButton(
            tooltip: 'Plan oluştur',
            onPressed: () => _plan(r),
            icon: const Icon(Icons.add),
          )
        else ...[
          IconButton(
            tooltip: 'Planı düzenle',
            onPressed: () => _onizle(r, duzenle: true),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Planı önizle',
            onPressed: () => _onizle(r),
            icon: const Icon(Icons.article_outlined),
          ),
        ],
      ],
    );
    return Container(
      margin: const EdgeInsets.only(top: 3),
      padding: EdgeInsets.symmetric(vertical: kompakt ? 0 : 4),
      decoration: BoxDecoration(
        color: renk.primary.withValues(alpha: secili ? .13 : .045),
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final genis =
              c.maxWidth >= 490 * MediaQuery.textScalerOf(context).scale(1);
          if (genis) {
            return Row(
              children: [
                Expanded(child: adSatiri),
                const SizedBox(width: 6),
                rozet,
                const SizedBox(width: 12),
                islemler,
              ],
            );
          }
          return Column(
            children: [
              adSatiri,
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [rozet, islemler],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BepSekmeler extends StatelessWidget {
  const _BepSekmeler(this.ata, this.plan, this.arsiv);
  final VoidCallback ata, plan, arsiv;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: LayoutBuilder(
        builder: (context, limits) {
          final dar =
              limits.maxWidth < 330 * MediaQuery.textScalerOf(context).scale(1);
          return Wrap(
            runSpacing: 4,
            children: [
              for (final (ad, ikon) in const [
                ('BEP Planları', Icons.description_outlined),
                ('BEP Öğrenci Ata', Icons.people_outline),
                ('Plan Oluştur', Icons.note_add_outlined),
                ('Arşiv', Icons.inventory_2_outlined),
              ])
                SizedBox(
                  width: limits.maxWidth / (dar ? 2 : 4),
                  child: Semantics(
                    selected: ad == 'BEP Planları',
                    child: InkWell(
                      onTap: ad == 'BEP Öğrenci Ata'
                          ? ata
                          : ad == 'Plan Oluştur'
                          ? plan
                          : ad == 'Arşiv'
                          ? arsiv
                          : null,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        padding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 2,
                        ),
                        decoration: BoxDecoration(
                          color: ad == 'BEP Planları'
                              ? c.primary
                              : c.primaryContainer.withValues(alpha: .45),
                          borderRadius: BorderRadius.circular(OrtakUi.radius),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              ikon,
                              color: ad == 'BEP Planları'
                                  ? c.onPrimary
                                  : c.onSurfaceVariant,
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ad,
                                style: t.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: ad == 'BEP Planları'
                                      ? c.onPrimary
                                      : c.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _BepIslemler extends StatelessWidget {
  const _BepIslemler(this.ata, this.plan, {this.word, this.pdf});
  final VoidCallback ata, plan;
  final VoidCallback? word, pdf;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, limits) {
        final dar =
            limits.maxWidth < 330 * MediaQuery.textScalerOf(context).scale(1);
        return Wrap(
          runSpacing: 4,
          children: [
            for (final (ad, ikon, ana) in const [
              ('Öğrenci Ata', Icons.people_outline, true),
              ('Plan Oluştur', Icons.add, true),
              ('Word', Icons.description_outlined, false),
              ('PDF', Icons.picture_as_pdf_outlined, false),
            ])
              SizedBox(
                width:
                    limits.maxWidth *
                    (dar
                        ? .5
                        : ana
                        ? .29
                        : .21),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Tooltip(
                    message: ana ? ad : '$ad için kayıtlı plan satırı seçin',
                    child: FilledButton(
                      onPressed: ad == 'Öğrenci Ata'
                          ? ata
                          : ad == 'Plan Oluştur'
                          ? plan
                          : ad == 'Word'
                          ? word
                          : pdf,
                      style: FilledButton.styleFrom(
                        disabledBackgroundColor: ana
                            ? c.primaryContainer
                            : c.surfaceContainerHigh,
                        disabledForegroundColor: c.onSurfaceVariant,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 7,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Flex(
                          direction: limits.maxWidth < 560 && !dar
                              ? Axis.vertical
                              : Axis.horizontal,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(ikon, size: 20),
                            const SizedBox(width: 4, height: 3),
                            Text(ad),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
