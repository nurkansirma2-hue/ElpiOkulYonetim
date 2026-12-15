import 'package:flutter/material.dart';

import '../services/bep_planlari_service.dart';
import '../widgets/ana_sayfa_gorunumu.dart';
import '../widgets/modul_ust_bar.dart';
import '../widgets/ortak_ui.dart';

class BepOgrenciAtaScreen extends StatefulWidget {
  const BepOgrenciAtaScreen({
    super.key,
    required this.liste,
    required this.service,
    this.sinif,
  });
  final BepListe liste;
  final BepPlanlariService service;
  final int? sinif;

  @override
  State<BepOgrenciAtaScreen> createState() => _AtamaState();
}

class _AtamaState extends State<BepOgrenciAtaScreen>
    with WidgetsBindingObserver {
  late int? _sinif = widget.sinif;
  final _arama = TextEditingController();
  late final _secim = {
    for (final o in widget.liste.ogrenciler)
      if (o.bep) o.kayitId,
  };
  bool _mesgul = false;
  bool _gizli = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      setState(() => _gizli = true);
    } else if (state == AppLifecycleState.resumed && _gizli && !_mesgul) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _arama.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (_mesgul) return;
    setState(() => _mesgul = true);
    try {
      await widget.service.kaydet(widget.liste, _secim);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _mesgul = false);
      if (_gizli) {
        Navigator.pop(context);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Atamalar kaydedilemedi. Listeyi yenileyip tekrar deneyin.',
          ),
        ),
      );
    }
  }

  void _sec(Iterable<BepOgrenci> grup, bool sec) {
    final ids = grup.map((o) => o.kayitId);
    setState(() {
      if (sec) {
        _secim.addAll(ids);
      } else {
        _secim.removeAll(ids);
      }
    });
  }

  String _ara(String s) =>
      s.trim().replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  @override
  Widget build(BuildContext context) {
    if (_gizli) return const SizedBox.shrink();
    final liste = widget.liste;
    final siniflar = {for (final d in liste.dersler) d.sinifId: d.sinif};
    final aranan = _ara(_arama.text);
    final gorunen = liste.ogrenciler
        .where(
          (o) =>
              (_sinif == null || o.sinifId == _sinif) &&
              _ara('${o.ad} ${o.no}').contains(aranan),
        )
        .toList();
    final tumu =
        gorunen.isNotEmpty && gorunen.every((o) => _secim.contains(o.kayitId));
    final kompakt = OrtakGorunumTercihi.instance.kompakt;
    return PopScope<bool>(
      canPop: !_mesgul,
      child: AbsorbPointer(
        absorbing: _mesgul,
        child: OrtakSayfa(
          appBar: const ModulUstBar(
            baslikOncelikli: true,
            title: Text('BEP Öğrenci Ata'),
          ),
          bottomNavigationBar: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('İptal'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _mesgul || liste.ogrenciler.isEmpty
                      ? null
                      : _kaydet,
                  child: _mesgul
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(),
                        )
                      : const Text('Kaydet'),
                ),
              ),
            ],
          ),
          body: ListView.builder(
            padding: EdgeInsets.all(kompakt ? 9 : 14),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: gorunen.isEmpty ? 2 : gorunen.length + 1,
            itemBuilder: (ctx, i) {
              if (i == 0) {
                return Card(
                  child: Padding(
                    padding: EdgeInsets.all(kompakt ? 12 : 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${liste.yil} • ${_secim.length} öğrenci seçili',
                          style: Theme.of(ctx).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          isExpanded: true,
                          initialValue: _sinif,
                          decoration: const InputDecoration(
                            labelText: 'Sınıf / Şube',
                          ),
                          hint: const Text('Tüm sınıflar'),
                          items: [
                            const DropdownMenuItem<int>(
                              child: Text('Tüm sınıflar'),
                            ),
                            for (final e in siniflar.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(
                                  e.value,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _sinif = v),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _arama,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Ad, soyad veya okul no',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _arama.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Aramayı temizle',
                                    icon: const Icon(Icons.clear),
                                    onPressed: () => setState(_arama.clear),
                                  ),
                          ),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: tumu,
                          onChanged: gorunen.isEmpty
                              ? null
                              : (v) => _sec(gorunen, v == true),
                          title: const Text('Tümünü seç'),
                        ),
                        const Text(
                          'Atamayı kaldırmak için işareti kaldırıp kaydedin. Geçmiş planlar korunur.',
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (gorunen.isEmpty) {
                return Center(
                  child: Text(
                    liste.ogrenciler.isEmpty
                        ? 'Bu yıl ders verdiğiniz sınıflarda aktif öğrenci bulunamadı.'
                        : 'Eşleşen öğrenci bulunamadı.',
                  ),
                );
              }
              final o = gorunen[i - 1];
              return Card(
                child: CheckboxListTile(
                  key: ValueKey(o.kayitId),
                  dense: kompakt,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: OrtakBaslik(
                    o.ad,
                    maxLines: 4,
                    style: Theme.of(ctx).textTheme.titleSmall,
                  ),
                  subtitle: Text('${o.sinif} • No: ${o.no}'),
                  value: _secim.contains(o.kayitId),
                  onChanged: (v) => _sec([o], v == true),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
