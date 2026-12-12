import '../widgets/ortak_ui.dart';
import 'package:flutter/material.dart';

import '../models/odev_kontrol.dart';
import '../services/bireysel_liste_service.dart';
import '../services/bireysel_odev_kontrol_service.dart';
import 'bireysel_ders_programim_screen.dart';
import 'odev_kontrol_detay_screen.dart';
import 'odev_tanim_screen.dart';
import 'performans_not_screen.dart';
import '../widgets/odev_gorunum.dart';
import '../widgets/odev_islem_menusu.dart';

class OdevKontrolScreen extends StatefulWidget {
  const OdevKontrolScreen({super.key});

  @override
  State<OdevKontrolScreen> createState() => _OdevKontrolScreenState();
}

class _OdevKontrolScreenState extends State<OdevKontrolScreen> {
  BireyselListeOturumu? _oturum;
  List<OdevTanim> _gorevler = [];
  List<OdevDersSecenegi> _dersler = [];
  Map<int, String> _dersAdlari = {};
  int _sinifId = 0, _dersId = 0;
  String? _turFiltresi;
  bool _bekle = true, _pasifler = false;
  final _secili = <int>{};
  bool _topluIslem = false;
  bool get _kilitli => _excelIslem || _topluIslem;
  String? _hata;
  bool _excelIslem = false;
  int _durumFiltresi = 0;
  bool _filtreleriGoster = false;
  bool _aramaAcik = false;
  String _arama = "";
  int _siralama = 0;
  bool _kartGorunumu = false;
  Map<int, Map<String, int>> _ozet = {};
  Map<int, int> _ekSayilari = {};

  Future<void> _excelAktar() async {
    if (_kilitli || _bekle || _oturum == null) return;
    setState(() => _excelIslem = true);
    try {
      final yol = await BireyselOdevKontrolService.gorevListesiExcelAktar(
        _oturum!,
        sinifSubeId: _sinifId == 0 ? null : _sinifId,
        dersId: _dersId == 0 ? null : _dersId,
        pasifleriDahilEt: _pasifler,
      );
      if (mounted && yol != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Excel kaydedildi: $yol')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ödev listesi aktarılamadı.\nOrijinal hata: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _excelIslem = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle({bool yenidenHazirla = false}) async {
    setState(() {
      _bekle = true;
      _hata = null;
    });
    try {
      final oturum = yenidenHazirla || _oturum == null
          ? await BireyselOdevKontrolService.hazirla()
          : _oturum!;
      var sinifId = _sinifId;
      if (sinifId != 0 &&
          !oturum.siniflar.any((s) => s.sinifSubeId == sinifId)) {
        sinifId = 0;
      }
      final dersler = await BireyselOdevKontrolService.dersler(
        oturum,
        sinifId == 0 ? null : sinifId,
      );
      final dersId = dersler.any((d) => d.dersId == _dersId) ? _dersId : 0;
      final ozet = await BireyselOdevKontrolService.listeOzeti(oturum);
      final dersAdlari = await BireyselOdevKontrolService.gorevDersAdlari(oturum);
      final gorevler = await BireyselOdevKontrolService.gorevler(
        oturum,
        sinifSubeId: sinifId == 0 ? null : sinifId,
        dersId: dersId == 0 ? null : dersId,
        pasifleriDahilEt: _pasifler,
      );
      final ekSayilari = <int, int>{};
      for (final gorev in gorevler) {
        final ekler = await OdevDosyaService.liste(oturum, gorev.odevId);
        ekSayilari[gorev.odevId] = ekler
            .where((e) => e['OdevKontrolSonucId'] == null)
            .length;
      }
      if (!mounted) return;
      setState(() {
        _ekSayilari = ekSayilari;
        _oturum = oturum;
        _sinifId = sinifId;
        _dersId = dersId;
        _dersler = dersler;
        _dersAdlari = dersAdlari;
        _gorevler = gorevler;
        _ozet = ozet;
        _secili.removeWhere((id) => !gorevler.any((g) => g.odevId == id));
      });
    } catch (e) {
      if (mounted) {
        setState(() => _hata = 'Ödev listesi yüklenemedi.\nOrijinal hata: $e');
      }
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  Future<void> _detay(int id) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OdevKontrolDetayScreen(oturum: _oturum!, odevId: id),
      ),
    );
    if (mounted) await _yukle();
  }

  Future<void> _yeni() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => OdevTanimScreen(
          oturum: _oturum!,
          sinifSubeId: _sinifId == 0 ? null : _sinifId,
          dersId: _dersId == 0 ? null : _dersId,
        ),
      ),
    );
    if (!mounted) return;
    if (id != null) {
      await _detay(id);
    } else {
      await _yukle();
    }
  }

  Future<void> _secimiUygula({required bool birlestir}) async {
    if (_kilitli || _bekle || _secili.isEmpty) return;
    final idler = Set<int>.of(_secili);
    final gorevler = _gorevler.where((g) => idler.contains(g.odevId)).toList();
    var mesajlariSil = false;
    setState(() => _topluIslem = true);
    try {
      final onay = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, yenile) => AlertDialog(
            scrollable: true,
            title: Text(
              birlestir ? 'Defter ödevlerini birleştir' : 'Seçili ödevleri sil',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${gorevler.map((g) => '• ${g.baslik}').join('\n')}\n\n'
                  '${birlestir ? 'Aynı sınıf, ders, tür, dönem ve durumdaki görevler Defter Kontrol adıyla birleşir. Kontroller ve sonuçlar korunur.' : 'Bu ödevler, öğrenci katılımları, kontrolleri ve puanları kalıcı olarak silinecek. Öğrenci kayıtları korunur.'}',
                ),
                if (!birlestir) ...[
                  const SizedBox(height: 16),
                  const Text('Ödevle ilgili bildirim mesajları ne olsun?'),
                  RadioGroup<bool>(
                    groupValue: mesajlariSil,
                    onChanged: (v) => yenile(() => mesajlariSil = v ?? false),
                    child: const Column(
                      children: [
                        RadioListTile<bool>(
                          value: false,
                          contentPadding: EdgeInsets.zero,
                          title: Text('Arşive kaldır'),
                          subtitle: Text(
                            'Geçmişte sakla, bekleyen gönderimleri durdur.',
                          ),
                        ),
                        RadioListTile<bool>(
                          value: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('Mesaj kayıtlarını sil'),
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'Bu seçim uygulamadaki kayıtlar içindir. Gönderilmiş SMS ve WhatsApp mesajları geri alınmaz.',
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(birlestir ? 'Birleştir' : 'Sil'),
              ),
            ],
          ),
        ),
      );
      if (onay != true || !mounted) return;
      if (birlestir) {
        await BireyselOdevKontrolService.defterGorevleriniBirlestir(
          _oturum!,
          idler,
        );
      } else {
        await BireyselOdevKontrolService.gorevleriSil(
          _oturum!,
          idler,
          mesajlariSil: mesajlariSil,
        );
      }
      if (!mounted) return;
      _secili.clear();
      await _yukle();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              birlestir
                  ? 'Defter ödevleri birleştirildi.'
                  : 'Seçili ödevler silindi.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('İşlem tamamlanamadı. Orijinal hata: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _topluIslem = false);
    }
  }

  List<OdevTanim> get _temelListe => _gorevler
      .where(
        (g) =>
            (_turFiltresi == null || (_turFiltresi == 'DersUygulamalari'
              ? g.dersUygulamalari : !g.dersUygulamalari && g.gorevTuru.kayitDegeri == _turFiltresi)) &&
            ('${g.baslik} ${_sinifAdi(g)} ${g.dersUygulamalari ? 'Ders Uygulamaları' : g.gorevTuru.baslik}'
                .toLowerCase()
                .contains(_arama.toLowerCase().trim())),
      )
      .toList();

  String _sinifAdi(OdevTanim g) =>
      {
        for (final x in _oturum!.siniflar) x.sinifSubeId: x.sinif,
      }[g.sinifSubeId] ??
      '';

  List<OdevTanim> get _gorunenler {
    final liste = _temelListe
        .where(
          (g) => _durumFiltresi == 0 || g.tamamlandi == (_durumFiltresi == 2),
        )
        .toList();
    if (_siralama == 0) {
      final sinifDeseni = RegExp(r'^\s*(\d+)\s*[./–-]?\s*(.*)$');
      final sinifSirasi = {
        for (final sinif in _oturum!.siniflar)
          sinif.sinifSubeId: sinifDeseni.firstMatch(sinif.sinif),
      };
      liste.sort((a, b) {
        final ilk = sinifSirasi[a.sinifSubeId];
        final ikinci = sinifSirasi[b.sinifSubeId];
        final seviye = (int.tryParse(ilk?.group(1) ?? '') ?? 999).compareTo(
          int.tryParse(ikinci?.group(1) ?? '') ?? 999,
        );
        if (seviye != 0) return seviye;
        final sube = (ilk?.group(2) ?? _sinifAdi(a)).trim().toUpperCase()
            .compareTo((ikinci?.group(2) ?? _sinifAdi(b)).trim().toUpperCase());
        if (sube != 0) return sube;
        final tarih = b.baslangicTarihi.compareTo(a.baslangicTarihi);
        return tarih != 0 ? tarih : b.odevId.compareTo(a.odevId);
      });
    }
    if (_siralama == 1) {
      liste.sort(
        (a, b) => a.baslik.toLowerCase().compareTo(b.baslik.toLowerCase()),
      );
    }
    if (_siralama == 2) {
      liste.sort((a, b) {
        if (a.teslimTarihi == null) {
          return b.teslimTarihi == null ? a.odevId.compareTo(b.odevId) : 1;
        }
        if (b.teslimTarihi == null) return -1;
        final k = a.teslimTarihi!.compareTo(b.teslimTarihi!);
        return k == 0 ? a.odevId.compareTo(b.odevId) : k;
      });
    }
    return liste;
  }

  Widget _islemMenusu() {
    final hazir = !_bekle && !_kilitli && _hata == null && _oturum != null;
    return OdevIslemMenusu(
      ustBarda: true,
      enabled: !_bekle && !_kilitli,
      onSelected: (v) async {
        switch (v) {
          case 'ara':
            setState(() {
              _aramaAcik = !_aramaAcik;
              if (!_aramaAcik) _arama = '';
            });
          case 'filtre':
            setState(() => _filtreleriGoster = !_filtreleriGoster);
          case 'sira0':
            setState(() => _siralama = 0);
          case 'sira1':
            setState(() => _siralama = 1);
          case 'sira2':
            setState(() => _siralama = 2);
          case 'yeni':
            await _yeni();
          case 'excel':
            await _excelAktar();
          case 'not':
            if (_oturum != null) {
              await Navigator.push(context, MaterialPageRoute(
                builder: (_) => PerformansNotScreen(oturum: _oturum!)));
            }
          case 'yenile':
            await _yukle(yenidenHazirla: true);
          case 'temizle':
            setState(_secili.clear);
          case 'birlestir':
            await _secimiUygula(birlestir: true);
          case 'sil':
            await _secimiUygula(birlestir: false);
        }
      },
      islemler: [
        OdevMenuIslemi('yeni', 'Yeni Ödev', Icons.add_circle_outline, enabled: hazir),
        OdevMenuIslemi('ara', 'Ara', Icons.search, enabled: hazir),
        OdevMenuIslemi('filtre', 'Filtrele', Icons.filter_alt_outlined, enabled: hazir),
        OdevMenuIslemi('sira', 'Sırala', Icons.swap_vert, enabled: hazir, altIslemler: const [
          OdevMenuIslemi('sira0', 'Sınıf ve şube', Icons.sort),
          OdevMenuIslemi('sira1', 'Ödev adı (A–Z)', Icons.sort_by_alpha),
          OdevMenuIslemi('sira2', 'Son teslim tarihi', Icons.calendar_month_outlined),
        ]),
        OdevMenuIslemi('not', 'Not Hesaplama', Icons.calculate_outlined, enabled: hazir, ayrac: true),
        OdevMenuIslemi('excel', 'Excel’e aktar', Icons.file_download_outlined, enabled: hazir),
        const OdevMenuIslemi('yenile', 'Yenile', Icons.refresh),
        if (_secili.isNotEmpty) ...[
          const OdevMenuIslemi('temizle', 'Seçimi temizle', Icons.close, ayrac: true),
          if (_secili.length > 1 && _gorevler.where((g) => _secili.contains(g.odevId))
              .every((g) => g.baslik.toLowerCase().contains('defter')))
            OdevMenuIslemi('birlestir', 'Defter ödevlerini birleştir', Icons.merge, enabled: hazir),
          OdevMenuIslemi('sil', 'Seçili ödevleri sil', Icons.delete_outline, enabled: hazir),
        ],
      ],
    );
  }

  ShapeBorder get _gorevCercevesi => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: const BorderSide(color: odevCizgi),
  );

  Widget _gorevSatiri(OdevTanim g) => Builder(
    builder: (context) {
      final tema = Theme.of(context);
      return _gorevIcerigi(g, tema.colorScheme, tema.textTheme);
    },
  );

  Widget _gorevIcerigi(OdevTanim g, ColorScheme renkler, TextTheme metin) {
    final secili = _secili.contains(g.odevId);
    final sinif = _sinifAdi(g).trim();
    final sinifEtiketi = sinif.isEmpty ? '—' : sinif;
    final aciklama = g.aciklama?.trim() ?? '';
    final tur = g.dersUygulamalari ? 'Ders Uygulamaları' : g.gorevTuru.baslik;
    final girilen = _ozet[g.odevId]?['girilen'] ?? 0;
    final toplam = _ozet[g.odevId]?['toplam'] ?? 0;
    final ilerleme = toplam == 0
        ? 0.0
        : (girilen / toplam).clamp(0.0, 1.0).toDouble();
    final durum = g.tamamlandi
        ? 'Tamamlandı'
        : girilen == 0
        ? 'Taslak'
        : 'Devam Ediyor';
    final durumRenk = g.tamamlandi
        ? const Color(0xff168450)
        : girilen == 0
        ? const Color(0xff69798e)
        : const Color(0xffa76a00);
    final sonuc = '$girilen/$toplam ${g.dersUygulamalari ? 'uygulama sonucu' : 'kontrol'}';

    void secimiDegistir() => setState(() {
      if (!_secili.add(g.odevId)) _secili.remove(g.odevId);
    });

    return Semantics(
      selected: secili,
      child: Ink(
        color: secili ? renkler.primaryContainer : null,
        child: InkWell(
          onTap: _kilitli ? null : () => _detay(g.odevId),
          onLongPress: _kilitli ? null : secimiDegistir,
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, _kartGorunumu ? 12 : 6, 10, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextButton(
                  key: ValueKey('odev-sec-${g.odevId}'),
                  onPressed: _kilitli ? null : secimiDegistir,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: Tooltip(
                    message: secili ? 'Ödev seçimini kaldır' : 'Ödev seç',
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 76),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(
                        color: renkler.primaryContainer,
                        borderRadius: BorderRadius.circular(7),
                        border: secili ? Border.all(color: renkler.primary) : null,
                      ),
                      child: Text(
                        secili ? '✓ $sinifEtiketi' : sinifEtiketi,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: metin.labelMedium?.copyWith(
                          color: renkler.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.baslik,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: metin.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        OrtakBaslik(
                          _dersAdlari[g.dersId] ?? 'Ders adı bulunamadı',
                          maxLines: 2,
                          style: metin.bodySmall?.copyWith(color: renkler.onSurfaceVariant),
                        ),
                        if (!_kartGorunumu)
                          Text(sonuc, style: metin.bodySmall)
                        else ...[
                          Text(tur, style: metin.bodySmall),
                          if (aciklama.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              aciklama,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: metin.bodyMedium,
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              _bilgi(
                                Icons.calendar_month_outlined,
                                g.teslimTarihi == null
                                    ? 'Tarih yok'
                                    : odevTarihYaz(g.teslimTarihi!),
                              ),
                              _bilgi(Icons.attach_file, '${_ekSayilari[g.odevId] ?? 0} dosya'),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _bilgi(Icons.fact_check_outlined, sonuc),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: ilerleme,
                            borderRadius: BorderRadius.circular(6),
                            minHeight: 5,
                            color: renkler.primary,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: durumRenk.withValues(alpha: .10),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              durum,
                              style: metin.labelSmall?.copyWith(
                                color: renkler.brightness == Brightness.dark
                                    ? renkler.onSurface : durumRenk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: Icon(Icons.chevron_right, size: 20, color: renkler.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bilgi(IconData ikon, String metin) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(ikon, size: 13, color: const Color(0xff7389ad)),
      const SizedBox(width: 4),
      Text(
        metin,
        style: const TextStyle(fontSize: 10, color: Color(0xff65758b)),
      ),
    ],
  );

  Widget _gorunumSecici(ColorScheme renkler) => SegmentedButton<bool>(
    segments: const [
      ButtonSegment(
        value: false,
        label: Text('Liste'),
        icon: Icon(Icons.view_list_outlined),
      ),
      ButtonSegment(
        value: true,
        label: Text('Kart'),
        icon: Icon(Icons.grid_view_outlined),
      ),
    ],
    showSelectedIcon: false,
    style: ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? renkler.primary
            : renkler.surface,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? renkler.onPrimary
            : renkler.onSurface,
      ),
    ),
    selected: {_kartGorunumu},
    onSelectionChanged: _kilitli
        ? null
        : (secim) => setState(() => _kartGorunumu = secim.single),
  );

  @override
  Widget build(BuildContext context) {
    final oturum = _oturum;
    final gorunenler = _bekle || _hata != null || oturum == null
        ? const <OdevTanim>[]
        : _gorunenler;
    return OdevTema(
      child: OrtakSayfa(
        appBar: OdevBaslik(
          kompakt: true,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _secili.isEmpty ? 'Ödevlerim' : '${_secili.length} ödev seçili',
              ),
              if (oturum != null && _secili.isEmpty)
                Text(
                  oturum.yil,
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
            ],
          ),
        ),
        ustIslemler: [_islemMenusu()],
        body: SafeArea(
          child: _bekle
              ? const Center(child: CircularProgressIndicator())
              : _hata != null
              ? ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(_hata!),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => _yukle(yenidenHazirla: true),
                      child: const Text('Tekrar dene'),
                    ),
                  ],
                )
              : oturum == null
              ? const SizedBox.shrink()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 88),
                  children: [
                    if (_aramaAcik) ...[
                      TextField(
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: 'Ödev ara...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            tooltip: 'Aramayı kapat',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              _aramaAcik = false;
                              _arama = "";
                            }),
                          ),
                        ),
                        onChanged: (v) => setState(() => _arama = v),
                      ),
                      const SizedBox(height: 10),
                    ],

                    Row(
                      children: [
                        for (final (id, ad) in [
                          (0, 'Tümü'),
                          (1, 'Bekleyen'),
                          (2, 'Tamamlanan'),
                        ]) ...[
                          if (id > 0) const SizedBox(width: 6),
                          Expanded(
                            child: ChoiceChip(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '$ad (${_temelListe.where((g) => id == 0 || g.tamamlandi == (id == 2)).length})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _durumFiltresi == id
                                        ? Colors.white
                                        : const Color(0xff65758b),
                                  ),
                                ),
                              ),
                              selectedColor: odevMavi,
                              selected: _durumFiltresi == id,
                              onSelected: _kilitli
                                  ? null
                                  : (_) => setState(() => _durumFiltresi = id),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (oturum.siniflar.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              const Text(
                                'Yeni görev oluşturmak için ders programınıza sınıf ve ders ekleyin.',
                              ),
                              TextButton(
                                onPressed: _kilitli
                                    ? null
                                    : () async {
                                        await Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const BireyselDersProgramimScreen(),
                                          ),
                                        );
                                        if (mounted) {
                                          await _yukle(yenidenHazirla: true);
                                        }
                                      },
                                child: const Text('Ders Programım'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_filtreleriGoster) ...[
                      DropdownButtonFormField<int>(
                        key: ValueKey('sinif-$_sinifId'),
                        initialValue: _sinifId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Sınıf / şube',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 0,
                            child: Text('Tüm sınıflar'),
                          ),
                          ...oturum.siniflar.map(
                            (s) => DropdownMenuItem(
                              value: s.sinifSubeId,
                              child: Text(s.sinif),
                            ),
                          ),
                        ],
                        onChanged: _kilitli
                            ? null
                            : (id) {
                                if (id == null) return;
                                _secili.clear();
                                _sinifId = id;
                                _dersId = 0;
                                _yukle();
                              },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<int>(
                        key: ValueKey('ders-$_sinifId-$_dersId'),
                        initialValue: _dersId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Ders',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 0,
                            child: Text('Tüm dersler'),
                          ),
                          ..._dersler.map(
                            (d) => DropdownMenuItem(
                              value: d.dersId,
                              child: Text(d.dersAdi),
                            ),
                          ),
                        ],
                        onChanged: _dersler.isEmpty || _kilitli
                            ? null
                            : (id) {
                                if (id == null) return;
                                _secili.clear();
                                _dersId = id;
                                _yukle();
                              },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String?>(
                        initialValue: _turFiltresi,
                        decoration: const InputDecoration(
                          labelText: 'Ödev türü',
                          border: OutlineInputBorder(),
                        ),
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Tüm ödev türleri'),
                          ),
                          const DropdownMenuItem<String?>(value:'DersUygulamalari', child:Text('Ders Uygulamaları')),
                          ...OdevGorevTuru.values.map(
                            (t) => DropdownMenuItem<String?>(
                              value: t.kayitDegeri,
                              child: Text(
                                t.baslik,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: _kilitli
                            ? null
                            : (t) => setState(() {
                                _secili.clear();
                                _turFiltresi = t;
                              }),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Pasif görevleri göster'),
                        value: _pasifler,
                        onChanged: _kilitli
                            ? null
                            : (v) {
                                _secili.clear();
                                _pasifler = v;
                                _yukle();
                              },
                      ),
                    ],
                    Builder(
                      builder: (context) =>
                          _gorunumSecici(Theme.of(context).colorScheme),
                    ),
                    const SizedBox(height: 10),
                    if (gorunenler.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          'Bu seçim için görev bulunamadı.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    else if (_kartGorunumu)
                      for (final gorev in gorunenler)
                        Card(
                          clipBehavior: Clip.antiAlias,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: _gorevCercevesi,
                          child: _gorevSatiri(gorev),
                        )
                    else
                      Card(
                        clipBehavior: Clip.antiAlias,
                        margin: EdgeInsets.zero,
                        shape: _gorevCercevesi,
                        child: Column(
                          children: [
                            for (var i = 0; i < gorunenler.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _gorevSatiri(gorunenler[i]),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
