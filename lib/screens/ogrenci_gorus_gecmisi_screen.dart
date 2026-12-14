import 'package:flutter/material.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import '../services/ogretmen_gorus_rapor_service.dart';
import '../services/bireysel_rehberlik_service.dart';
import '../widgets/modul_ust_bar.dart';

class OgrenciGorusGecmisiScreen extends StatefulWidget {
  const OgrenciGorusGecmisiScreen({
    super.key,
    required this.ogrenciler,
    required this.okul,
    required Future<List<OgrenciGorusu>> Function(int) this.getir,
    required this.hassasOnay,
    this.ogrenciId,
    this.toplantiId,
  }) : sinifGetir = null,
       sinif = null;

  const OgrenciGorusGecmisiScreen.sinif({
    super.key,
    required this.okul,
    required String this.sinif,
    required Future<List<OgrenciGorusu>> Function() this.sinifGetir,
    required this.hassasOnay,
    required this.toplantiId,
  }) : ogrenciler = const [],
       ogrenciId = null,
       getir = null;

  final List<Map<String, Object?>> ogrenciler;
  final String okul;
  final Future<List<OgrenciGorusu>> Function(int)? getir;
  final Future<List<OgrenciGorusu>> Function()? sinifGetir;
  final String? sinif;
  final bool hassasOnay;
  final int? ogrenciId, toplantiId;

  @override
  State<OgrenciGorusGecmisiScreen> createState() => _GecmisState();
}

class _GecmisState extends State<OgrenciGorusGecmisiScreen>
    with WidgetsBindingObserver {
  int? _id;
  bool get _sinif => widget.sinifGetir != null;
  String get _baslik =>
      _sinif ? 'Sınıf görüş geçmişi' : 'Öğrenci görüş geçmişi';
  Future<List<OgrenciGorusu>> _getir(int? id) =>
      _sinif ? widget.sinifGetir!() : widget.getir!(id!);
  Future<List<OgrenciGorusu>>? _sonuc;
  bool _kilitli = false;
  bool _aktariliyor = false;
  final _filtreler = <String, String>{};
  DateTimeRange? _aralik;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _id = widget.ogrenciId;
    if (_sinif || _id != null) _sonuc = _getir(_id);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_kilitli ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      return;
    }
    setState(() => _kilitli = true);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).popUntil((r) => r == route);
      Navigator.of(context).pop();
    }
  }

  void _sec(int? id) {
    if (!_sinif && id == null) return;
    setState(() {
      _filtreler.clear();
      _aralik = null;
      _id = id;
      _sonuc = _getir(id);
    });
  }

  String _donem(OgrenciGorusu g) {
    final m = RegExp(
      r'\b([12])\s*\.?\s*dönem',
      caseSensitive: false,
    ).firstMatch(g.baslik);
    return m == null ? 'Belirtilmemiş' : '${m[1]}. Dönem';
  }

  final _alanlar = <String, String Function(OgrenciGorusu)>{
    'Yıl': (g) => g.yil,
    'Toplantı': (g) => '#${g.toplantiId} • ${g.baslik}',
    'Ders': (g) => g.ders,
    'Öğretmen': (g) => g.ogretmen,
  };

  bool _uygun(OgrenciGorusu g) {
    for (final f in _filtreler.entries) {
      if ((f.key == 'Dönem' ? _donem(g) : _alanlar[f.key]!(g)) != f.value) {
        return false;
      }
    }
    final aralik = _aralik;
    if (aralik == null) return true;
    final tarih = DateTime.tryParse(g.tarih);
    return tarih != null &&
        !tarih.isBefore(aralik.start) &&
        !tarih.isAfter(aralik.end);
  }

  Future<void> _pdf(List<OgrenciGorusu> liste) async {
    final id = _id;
    final o = _sinif
        ? null
        : widget.ogrenciler.firstWhere((v) => v['OgrenciId'] == id);
    setState(() => _aktariliyor = true);
    try {
      final rapor = OgretmenGorusRaporu(
        okul: widget.okul,
        sinif: liste.first.sinif,
        yil: liste.first.yil,
        toplanti: liste.first.toplantiId == liste.last.toplantiId
            ? liste.first.baslik
            : _baslik,
        ogrenciler: [
          if (o != null)
            {'id': id, 'no': o['OkulNo'], 'ad': "${o['Ad']} ${o['Soyad']}"},
        ],
        yanitlar: [
          for (final (i, g) in liste.indexed)
            {
              if (i == 0 || liste[i - 1].toplantiId != g.toplantiId)
                'toplanti': [
                  g.baslik,
                  g.yil,
                  g.sinif,
                  if (g.tarih.isNotEmpty) g.tarih,
                ].join(' • '),
              'ogretmen': g.ogretmen,
              'ders': g.ders,
              if (_sinif)
                'sinifGorusu': g.gorus
              else
                'ogrenciler': {'$id': g.gorus},
            },
        ],
      );
      final bytes = await rapor.pdf(
        secilenler: liste.asMap().keys.toSet(),
        sinifGorusleri: _sinif,
        ogrenciGorusleri: !_sinif,
        ogrenciId: id?.toString(),
        gecmis: true,
      );
      final guncel = (await _getir(id)).where(_uygun).toList();
      if (!mounted || _kilitli || id != _id) return;
      if (guncel.length != liste.length ||
          liste.indexed.any((e) => e.$2 != guncel[e.$1])) {
        _sec(id);
        throw StateError('Görüşler değişti.');
      }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Görüş geçmişini kaydet',
        fileName: _sinif ? 'Sinif_Gorus_Gecmisi.pdf' : 'Gorus_Gecmisi_$id.pdf',
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        bytes: bytes,
      );
      if (path != null &&
          (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
        if (!mounted || _kilitli) return;
        await File(path).writeAsBytes(bytes, flush: true);
      }
      if (path != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('PDF kaydedildi.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'PDF kaydedilemedi. Görüşleri kontrol edip yeniden deneyin.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _aktariliyor = false);
    }
  }

  Widget _araclar(List<OgrenciGorusu> tum, List<OgrenciGorusu> liste) => Row(
    children: [
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final alan in {..._alanlar, 'Dönem': _donem}.entries)
                PopupMenuButton<String>(
                  enabled: !_aktariliyor,
                  tooltip: alan.key,
                  onSelected: (v) => setState(() {
                    if (v.isEmpty) {
                      _filtreler.remove(alan.key);
                    } else {
                      _filtreler[alan.key] = v;
                    }
                  }),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: '', child: Text('Tümü')),
                    for (final v
                        in tum
                            .map(alan.value)
                            .where((v) => v.isNotEmpty)
                            .toSet())
                      PopupMenuItem(value: v, child: Text(v)),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Chip(
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 170),
                        child: Text(
                          _filtreler[alan.key] ?? alan.key,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      avatar: const Icon(Icons.arrow_drop_down),
                    ),
                  ),
                ),
              TextButton.icon(
                icon: const Icon(Icons.date_range),
                label: Text(
                  _aralik == null
                      ? 'Tarih aralığı'
                      : '${MaterialLocalizations.of(context).formatCompactDate(_aralik!.start)} – ${MaterialLocalizations.of(context).formatCompactDate(_aralik!.end)}',
                ),
                onPressed: _aktariliyor
                    ? null
                    : () async {
                        final secim = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200),
                          initialDateRange: _aralik,
                        );
                        if (mounted && secim != null) {
                          setState(() => _aralik = secim);
                        }
                      },
              ),
            ],
          ),
        ),
      ),
      if (_filtreler.isNotEmpty || _aralik != null)
        IconButton(
          tooltip: 'Filtreleri temizle',
          onPressed: _aktariliyor
              ? null
              : () => setState(() {
                  _filtreler.clear();
                  _aralik = null;
                }),
          icon: const Icon(Icons.filter_alt_off),
        ),
      IconButton(
        tooltip: 'Filtrelenen görüşleri PDF kaydet',
        onPressed: _aktariliyor || liste.isEmpty ? null : () => _pdf(liste),
        icon: const Icon(Icons.picture_as_pdf_outlined),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (_kilitli) return const SizedBox.shrink();
    final ogrenciler = {
      for (final o in widget.ogrenciler)
        o['OgrenciId'] as int: "${o['OkulNo']} • ${o['Ad']} ${o['Soyad']}",
    };
    return Scaffold(
      appBar: ModulUstBar(kompakt: true, title: Text(_baslik)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_sinif)
                Text(
                  widget.sinif!,
                  style: Theme.of(context).textTheme.titleMedium,
                )
              else
                DropdownButtonFormField<int>(
                  initialValue: _id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Öğrenci',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final o in ogrenciler.entries)
                      DropdownMenuItem(
                        value: o.key,
                        child: Text(o.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _aktariliyor ? null : _sec,
                ),
              if (!widget.hassasOnay)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Hassas toplantılar gizli.'),
                ),
              Expanded(
                child: !_sinif && _id == null
                    ? Center(
                        child: Text(
                          ogrenciler.isEmpty
                              ? 'Sınıfta öğrenci yok.'
                              : 'Görüşleri görmek için öğrenci seçin.',
                        ),
                      )
                    : FutureBuilder<List<OgrenciGorusu>>(
                        key: ValueKey(_id),
                        future: _sonuc,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Center(
                              child: TextButton(
                                onPressed: () => _sec(_id),
                                child: const Text(
                                  'Görüşler yüklenemedi. Tekrar deneyin.',
                                ),
                              ),
                            );
                          }
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          final tum = snapshot.requireData;
                          if (tum.isEmpty) {
                            return Center(
                              child: Text(
                                _sinif
                                    ? 'Kayıtlı sınıf görüşü bulunamadı.'
                                    : 'Kayıtlı öğrenci görüşü bulunamadı.',
                              ),
                            );
                          }
                          final liste = tum.where(_uygun).toList();
                          return Column(
                            children: [
                              _araclar(tum, liste),
                              Expanded(
                                child: liste.isEmpty
                                    ? const Center(
                                        child: Text(
                                          'Filtrelere uygun görüş yok.',
                                        ),
                                      )
                                    : ListView.builder(
                                        key: ValueKey(_id),
                                        itemCount: liste.length,
                                        itemBuilder: (context, i) {
                                          final g = liste[i];
                                          final tema = Theme.of(context);
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (i == 0 ||
                                                  liste[i - 1].toplantiId !=
                                                      g.toplantiId) ...[
                                                const SizedBox(height: 20),
                                                Text(
                                                  g.baslik,
                                                  style: tema
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                                Text(
                                                  [
                                                    if (g.toplantiId ==
                                                        widget.toplantiId)
                                                      'Bu toplantı',
                                                    g.yil,
                                                    g.sinif,
                                                    if (g.tarih.isNotEmpty)
                                                      g.tarih,
                                                  ].join(' • '),
                                                  style:
                                                      tema.textTheme.bodySmall,
                                                ),
                                                const SizedBox(height: 6),
                                              ],
                                              Card(
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    14,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        [g.ders, g.ogretmen]
                                                            .where(
                                                              (v) =>
                                                                  v.isNotEmpty,
                                                            )
                                                            .join(' • '),
                                                        style: tema
                                                            .textTheme
                                                            .titleSmall
                                                            ?.copyWith(
                                                              color: tema
                                                                  .colorScheme
                                                                  .primary,
                                                            ),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Text(g.gorus),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
