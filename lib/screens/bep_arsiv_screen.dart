import 'package:flutter/material.dart';

import '../services/bep_otomatik_plan_service.dart';
import '../services/bep_planlari_service.dart';
import '../widgets/modul_ust_bar.dart';
import '../widgets/ortak_ui.dart';
import 'bep_otomatik_plan_screen.dart';

class BepArsivScreen extends StatefulWidget {
  const BepArsivScreen({super.key, required this.liste, required this.service});

  final BepListe liste;
  final BepPlanlariService service;

  @override
  State<BepArsivScreen> createState() => _BepArsivState();
}

class _BepArsivState extends State<BepArsivScreen> with WidgetsBindingObserver {
  int _istek = 0;
  bool _gizli = false, _hata = false;
  late String _yil = widget.liste.yil;
  late List<String> _yillar = widget.liste.yillar;
  BepListe? _liste;
  List<BepArsivKaydi>? _kayitlar;
  final _arama = TextEditingController();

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
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _istek++;
      setState(() {
        _gizli = true;
        _kayitlar = null;
        _liste = null;
        _arama.clear();
      });
    } else if (state == AppLifecycleState.resumed && _gizli) {
      _gizli = false;
      _yukle();
    }
  }

  Future<void> _yukle([String? yil]) async {
    if (_gizli) return;
    final istek = ++_istek;
    setState(() {
      _yil = yil ?? _yil;
      _kayitlar = null;
      _liste = null;
      _hata = false;
    });
    try {
      final liste = await widget.service.listele(_yil);
      final kayitlar = await BepOtomatikPlanService(liste).arsivListele();
      if (!mounted || istek != _istek || _gizli) return;
      setState(() {
        _liste = liste;
        _kayitlar = kayitlar;
        _yillar = liste.yillar;
      });
    } catch (_) {
      if (mounted && istek == _istek && !_gizli) {
        setState(() => _hata = true);
      }
    }
  }

  Future<void> _ac(BepArsivKaydi k) async {
    final l = _liste;
    if (l == null || _gizli) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BepKayitOnizlemeScreen(liste: l, ogrenci: k.ogrenci, kayit: k.plan),
      ),
    );
    if (mounted && !_gizli) await _yukle();
  }

  String _ara(String s) =>
      s.trim().replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  String _tarihYaz(DateTime tarih) =>
      '${tarih.day.toString().padLeft(2, '0')}.${tarih.month.toString().padLeft(2, '0')}.${tarih.year}';

  @override
  Widget build(BuildContext context) {
    final sorgu = _ara(_arama.text);
    final kayitlar = _kayitlar
        ?.where(
          (k) => _ara(
            '${k.ogrenci.ad} ${k.ogrenci.no} ${k.ogrenci.sinif} ${k.ders}',
          ).contains(sorgu),
        )
        .toList();
    return OrtakSayfa(
      appBar: const ModulUstBar(
        title: Text('BEP Arşivi'),
        darBaslikMetni: 'BEP Arşivi',
        baslikOncelikli: true,
      ),
      ustIslemler: _gizli
          ? null
          : [
              PopupMenuButton<String>(
                tooltip: 'İşlemler',
                icon: const Icon(Icons.tune),
                onSelected: (_) => _yukle(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'yenile', child: Text('Yenile')),
                ],
              ),
            ],
      body: _gizli
          ? const SizedBox.shrink()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        key: ValueKey(_yil),
                        initialValue: _yil,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Eğitim yılı',
                        ),
                        items: [
                          for (final yil in _yillar)
                            DropdownMenuItem(value: yil, child: Text(yil)),
                        ],
                        onChanged: (y) {
                          if (y != null && y != _yil) _yukle(y);
                        },
                      ),
                      const SizedBox(height: 8),
                      if (kayitlar != null)
                        TextField(
                          controller: _arama,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Öğrenci, sınıf veya ders ara',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _hata
                      ? Center(
                          child: TextButton(
                            onPressed: _yukle,
                            child: const Text('Arşiv açılamadı. Yeniden dene.'),
                          ),
                        )
                      : kayitlar == null
                      ? const Center(child: CircularProgressIndicator())
                      : kayitlar.isEmpty
                      ? Center(
                          child: Text(
                            sorgu.isEmpty
                                ? 'Bu yıl erişebildiğiniz arşiv kaydı yok.'
                                : 'Aramanıza uyan arşiv kaydı yok.',
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                          itemCount: kayitlar.length,
                          itemBuilder: (ctx, index) {
                            final k = kayitlar[index], p = k.plan;
                            final tarih = p.guncellemeZamani?.toLocal();
                            final onceki = p.arsivOncesiDurum?.ad;
                            return Card(
                              child: ListTile(
                                key: ValueKey('bep-arsiv-${p.id}'),
                                title: Text(
                                  k.ogrenci.ad,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  [
                                    '${k.ogrenci.sinif} • ${k.ders}',
                                    'Revizyon ${p.revizyon}',
                                    if (onceki != null) 'Önceki durum: $onceki',
                                    if (tarih != null)
                                      'Arşiv: ${_tarihYaz(tarih)}',
                                  ].join('\n'),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _ac(k),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
