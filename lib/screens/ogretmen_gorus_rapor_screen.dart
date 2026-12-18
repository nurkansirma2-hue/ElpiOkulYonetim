import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import '../services/ogretmen_gorus_rapor_service.dart';
import '../widgets/ortak_ui.dart';
import '../widgets/modul_ust_bar.dart';

class OgretmenGorusRaporScreen extends StatefulWidget {
  const OgretmenGorusRaporScreen({
    super.key,
    required this.rapor,
    required this.yetkiKontrol,
  });
  final OgretmenGorusRaporu rapor;
  final Future<void> Function() yetkiKontrol;
  @override
  State<OgretmenGorusRaporScreen> createState() => _RaporState();
}

class _RaporState extends State<OgretmenGorusRaporScreen>
    with WidgetsBindingObserver {
  late Set<int> _secilen = {
    for (var i = 0; i < widget.rapor.yanitlar.length; i++) i,
  };
  bool _tum = true,
      _sinif = true,
      _ogrenci = true,
      _busy = false,
      _gizli = false;
  bool _ogretmeneGore = true, _imza = false, _ayriSayfa = true;
  GorusImzaYeri _imzaYeri = GorusImzaYeri.yorumAlti;
  String? _ogrenciId;
  bool get _gecerli =>
      _secilen.isNotEmpty &&
      (_ogretmeneGore
          ? (_sinif || _ogrenci)
          : widget.rapor
                .gorusluOgrenciler(_secilen)
                .any((o) => _ogrenciId == null || '${o['id']}' == _ogrenciId));
  String get _dosyaAdi => _ogrenciId == null
      ? 'Ogretmen_Gorusleri.pdf'
      : 'Ogretmen_Gorusleri_Ogrenci_${_ogrenciId!.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}.pdf';
  String get _wordDosyaAdi =>
      _dosyaAdi.replaceFirst(RegExp(r'\.pdf$'), '.docx');
  late Future<Uint8List> _pdf;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _yenile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && mounted) {
      setState(() => _gizli = true);
    }
    if (state == AppLifecycleState.resumed) _dogrula();
  }

  Future<void> _dogrula() async {
    try {
      await widget.yetkiKontrol();
      if (mounted) setState(() => _gizli = false);
    } catch (_) {
      if (mounted) Navigator.maybePop(context);
    }
  }

  void _yenile() {
    final secim = Set<int>.of(_secilen);
    final sinif = _sinif, ogrenci = _ogrenci;
    final ogretmeneGore = _ogretmeneGore,
        imza = _imza ? _imzaYeri : null,
        ayriSayfa = _ayriSayfa;
    final ogrenciId = _ogrenciId;
    _pdf = () async {
      await widget.yetkiKontrol();
      final result = await widget.rapor.pdf(
        secilenler: secim,
        sinifGorusleri: ogretmeneGore && sinif,
        ogrenciGorusleri: !ogretmeneGore || ogrenci,
        ogretmeneGore: ogretmeneGore,
        imzaYeri: imza,
        ogrenciId: ogrenciId,
        ogrencilerAyriSayfada: ayriSayfa,
      );
      await widget.yetkiKontrol();
      return result;
    }();
    // Ön izleme kaydırma dışında henüz kurulmamış olsa da hatayı yakala.
    _pdf.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  }

  Future<void> _aktar(bool yazdir) async {
    if (_busy || _gizli) return;
    setState(() => _busy = true);
    try {
      final bytes = await _pdf;
      await widget.yetkiKontrol();
      if (!mounted || _gizli) return;
      if (yazdir) {
        await Printing.layoutPdf(
          onLayout: (_) async {
            await widget.yetkiKontrol();
            return bytes;
          },
          name: _dosyaAdi,
        );
      } else {
        final path = await FilePicker.platform.saveFile(
          dialogTitle: 'Görüş raporunu kaydet',
          fileName: _dosyaAdi,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
          bytes: bytes,
        );
        if (path != null &&
            (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
          await widget.yetkiKontrol();
          await File(path).writeAsBytes(bytes, flush: true);
        }
        if (path != null && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('PDF kaydedildi.')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Rapor oluşturulamadı: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _wordAktar({required bool duzenle}) async {
    if (_busy || _gizli || !_gecerli) return;
    setState(() => _busy = true);
    try {
      await widget.yetkiKontrol();
      if (!mounted || _gizli) return;
      final bytes = widget.rapor.word(
        secilenler: Set<int>.of(_secilen),
        sinifGorusleri: _ogretmeneGore && _sinif,
        ogrenciGorusleri: !_ogretmeneGore || _ogrenci,
        ogretmeneGore: _ogretmeneGore,
        imzaYeri: _imza ? _imzaYeri : null,
        ogrenciId: _ogrenciId,
        ogrencilerAyriSayfada: _ayriSayfa,
      );
      await widget.yetkiKontrol();
      if (!mounted || _gizli) return;
      if (duzenle) {
        final dizin = await getApplicationDocumentsDirectory();
        final alan = Directory('${dizin.path}/Gorus_Raporlari');
        await alan.create(recursive: true);
        await widget.yetkiKontrol();
        if (!mounted || _gizli) return;
        // Yeni kopya; Word'de daha önce düzenlenen dosya ezilmez.
        final dosya = File(
          '${alan.path}/${DateTime.now().microsecondsSinceEpoch}_$_wordDosyaAdi',
        );
        await dosya.writeAsBytes(bytes, flush: true);
        await widget.yetkiKontrol();
        if (!mounted || _gizli) return;
        final sonuc = await OpenFile.open(
          dosya.path,
          type:
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        );
        if (mounted && !_gizli && sonuc.type != ResultType.done) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                sonuc.type == ResultType.noAppToOpen
                    ? 'Word belgesini açacak uygulama bulunamadı. Word veya uyumlu bir uygulama yükleyin.'
                    : 'Word belgesi açılamadı. Word Kaydet ile dosyayı kaydedebilirsiniz.',
              ),
            ),
          );
        }
      } else {
        final path = await FilePicker.platform.saveFile(
          dialogTitle: 'Word raporunu kaydet',
          fileName: _wordDosyaAdi,
          type: FileType.custom,
          allowedExtensions: ['docx'],
          bytes: bytes,
        );
        if (path == null) return;
        if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
          await widget.yetkiKontrol();
          if (!mounted || _gizli) return;
          await File(path).writeAsBytes(bytes, flush: true);
        }
        if (mounted && !_gizli) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Word belgesi kaydedildi.')),
          );
        }
      }
    } catch (_) {
      if (mounted && !_gizli) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Word belgesi oluşturulamadı veya açılamadı. Raporu kontrol edip yeniden deneyin.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OrtakSayfa(
    appBar: const ModulUstBar(
      kompakt: true,
      title: Text('Öğretmen görüşleri raporu'),
    ),
    bottomNavigationBar: _gizli
        ? null
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy || !_gecerli
                          ? null
                          : () => _aktar(false),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('PDF Kaydet'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy || !_gecerli ? null : () => _aktar(true),
                      icon: const Icon(Icons.print_outlined),
                      label: const Text('Yazdır'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('gorus-word-kaydet'),
                      onPressed: _busy || !_gecerli
                          ? null
                          : () => _wordAktar(duzenle: false),
                      icon: const Icon(Icons.description_outlined),
                      label: const Text('Word Kaydet'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('gorus-word-duzenle'),
                      onPressed: _busy || !_gecerli
                          ? null
                          : () => _wordAktar(duzenle: true),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Düzenle'),
                    ),
                  ),
                ],
              ),
            ],
          ),
    body: _gizli
        ? const Center(child: Text('Görüşler gizlendi.'))
        : ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Text(
                '${widget.rapor.sinif} • ${widget.rapor.toplanti}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        key: const ValueKey('gorus-rapor-duzeni'),
                        initialValue: _ogretmeneGore ? 'ogretmen' : 'ogrenci',
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Rapor düzeni',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'ogretmen',
                            child: Text(
                              'Öğretmene göre (A–Z)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'ogrenci',
                            child: Text(
                              'Öğrenciye göre',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                _ogretmeneGore = v == 'ogretmen';
                                _ogrenciId = null;
                                _yenile();
                              }),
                      ),
                      const SizedBox(height: 12),
                      if (!_ogretmeneGore) ...[
                        DropdownButtonFormField<String>(
                          key: ValueKey('gorus-rapor-ogrenci-$_ogrenciId'),
                          initialValue: _ogrenciId ?? '',
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Öğrenci',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Tüm öğrenciler'),
                            ),
                            for (final o in widget.rapor.ogrenciler)
                              DropdownMenuItem(
                                value: '${o['id']}',
                                child: Text(
                                  '${o['no']} • ${o['ad']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => setState(() {
                                  _ogrenciId = v == null || v.isEmpty
                                      ? null
                                      : v;
                                  _yenile();
                                }),
                        ),
                        if (_ogrenciId == null)
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Her öğrenci ayrı sayfada'),
                            value: _ayriSayfa,
                            onChanged: _busy
                                ? null
                                : (v) => setState(() {
                                    _ayriSayfa = v ?? true;
                                    _yenile();
                                  }),
                          ),
                        const SizedBox(height: 12),
                      ],
                      DropdownButtonFormField<bool>(
                        initialValue: _tum,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Rapor kapsamı',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: true,
                            child: Text('Tüm yanıtlar'),
                          ),
                          DropdownMenuItem(
                            value: false,
                            child: Text('Rapora yanıt seç'),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                _tum = v ?? true;
                                _secilen = _tum
                                    ? {
                                        for (
                                          var i = 0;
                                          i < widget.rapor.yanitlar.length;
                                          i++
                                        )
                                          i,
                                      }
                                    : {};
                                _yenile();
                              }),
                      ),
                      if (!_tum)
                        for (var i = 0; i < widget.rapor.yanitlar.length; i++)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: _secilen.contains(i),
                            title: Text(
                              OgretmenGorusRaporu.ogretmenDers(
                                widget.rapor.yanitlar[i],
                              ),
                            ),
                            onChanged: _busy
                                ? null
                                : (v) => setState(() {
                                    v == true
                                        ? _secilen.add(i)
                                        : _secilen.remove(i);
                                    _yenile();
                                  }),
                          ),
                      if (_ogretmeneGore)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Sınıfın genel görüşleri'),
                          value: _sinif,
                          onChanged: _busy
                              ? null
                              : (v) => setState(() {
                                  _sinif = v ?? false;
                                  _yenile();
                                }),
                        ),
                      if (_ogretmeneGore)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Öğrenciye özel görüşler'),
                          value: _ogrenci,
                          onChanged: _busy
                              ? null
                              : (v) => setState(() {
                                  _ogrenci = v ?? false;
                                  _yenile();
                                }),
                        ),
                      CheckboxListTile(
                        key: const ValueKey('gorus-rapor-imza'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Öğretmen imzası ekle'),
                        value: _imza,
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                _imza = v ?? false;
                                _yenile();
                              }),
                      ),
                      if (_imza)
                        RadioGroup<GorusImzaYeri>(
                          groupValue: _imzaYeri,
                          onChanged: (v) {
                            if (_busy || v == null || v == _imzaYeri) return;
                            setState(() {
                              _imzaYeri = v;
                              _yenile();
                            });
                          },
                          child: Column(
                            children: [
                              for (final yer in GorusImzaYeri.values)
                                RadioListTile<GorusImzaYeri>(
                                  value: yer,
                                  enabled: !_busy,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    yer == GorusImzaYeri.yorumAlti
                                        ? 'Yorum altında imza'
                                        : 'Son sayfada imza tablosu',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const Text(
                        'Yalnız yanıtlayan öğretmenler eklenir. Rapor seçimi silme seçiminden bağımsızdır.',
                      ),
                      if (!_gecerli)
                        const Text(
                          'Rapor için en az bir yanıt ve bir içerik bölümü seçin. Öğrenci raporunda seçilen öğrenciye ait görüş bulunmalıdır.',
                        ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Rapor ön izlemesi'),
              ),
              FutureBuilder<Uint8List>(
                future: _pdf,
                builder: (context, s) {
                  if (s.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('${s.error}'),
                    );
                  }
                  if (!s.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return SizedBox(
                    height: MediaQuery.sizeOf(context).height * .65,
                    child: PdfPreview(
                      key: ValueKey(s.data),
                      build: (_) async => s.data!,
                      initialPageFormat: PdfPageFormat.a4,
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                      allowPrinting: false,
                      allowSharing: false,
                      useActions: false,
                    ),
                  );
                },
              ),
            ],
          ),
  );
}
