import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/odev_kontrol.dart';
import '../models/ders_uygulama.dart';
import '../services/bireysel_liste_service.dart';
import '../services/bireysel_odev_kontrol_service.dart';
import '../widgets/ortak_ui.dart';
import '../widgets/odev_ortak_alt_islemler.dart';
import '../widgets/odev_islem_menusu.dart';
import '../widgets/odev_gorunum.dart';
import '../widgets/odev_kontrol_islemleri.dart';
import '../widgets/odev_puan_dialog.dart';
import '../widgets/ogrenci_foto_widget.dart';
import 'odev_tanim_screen.dart';
import 'odev_ekler_screen.dart';

class DersUygulamaScreen extends StatefulWidget {
  const DersUygulamaScreen({
    super.key,
    required this.oturum,
    required this.odevId,
  });
  final BireyselListeOturumu oturum;
  final int odevId;
  @override
  State<DersUygulamaScreen> createState() => _DersUygulamaScreenState();
}

class _DersUygulamaScreenState extends State<DersUygulamaScreen> {
  OdevTanim? _g;
  List<OdevOgrenci> _ogrenciler = [];
  List<DersUygulamasi> _uygulamalar = [];
  List<OdevKontrol> _kontroller = [];
  Map<(int, int), UygulamaSonucu> _son = {};
  final _taslak = <(int, int), UygulamaSonucGirdisi>{};
  int? _kid;
  bool _bekle = true, _islem = false;
  bool _ilkUygulamaSoruldu = false;
  bool _kontrolPenceresiAcik = false;
  String? _hata;
  String _arama = '';
  int? _seciliId;
  bool _ogrenciSecimModu = false;
  final _secilenOgrenciler = <int>{};
  int _secimSurumu = 0;
  List<OdevKontrol> _eskiKontroller = [];
  DersUygulamasi? get _secili =>
      _aktif.where((u) => u.id == _seciliId).firstOrNull ?? _aktif.firstOrNull;
  final _aramaGirdisi = TextEditingController();
  final _aramaOdak = FocusNode();
  final _aramaAlani = GlobalKey();
  final _kaydirma = ScrollController();
  List<DersUygulamasi> get _aktif =>
      _uygulamalar.where((u) => u.aktif).toList();
  bool get _yaz =>
      _hata == null &&
      !_bekle &&
      !_islem &&
      _g?.aktif == true &&
      _kontroller.any((k) => k.odevKontrolId == _kid && k.aktif);
  @override
  void initState() {
    super.initState();
    _yukle();
  }

  @override
  void dispose() {
    _aramaGirdisi.dispose();
    _aramaOdak.dispose();
    _kaydirma.dispose();
    super.dispose();
  }

  Future<void> _yukle({int? kontrol}) async {
    setState(() {
      _bekle = true;
      _hata = null;
    });
    try {
      final g = await BireyselOdevKontrolService.gorevGetir(
        widget.oturum,
        widget.odevId,
      );
      if (!g.dersUygulamalari) throw StateError('Görev türü değişti.');
      final ogr = await BireyselOdevKontrolService.katilimcilar(
        widget.oturum,
        widget.odevId,
      );
      final uygulamalar = await DersUygulamaIslemleri.uygulamalar(
        widget.oturum,
        widget.odevId,
      );
      final uid = uygulamalar.where((u) => u.aktif && u.id == _seciliId).firstOrNull?.id ??
          uygulamalar.where((u) => u.aktif).firstOrNull?.id;
      final kontroller = uid == null ? <OdevKontrol>[] : await DersUygulamaIslemleri.kontroller(
        widget.oturum,
        widget.odevId,
        uid,
      );
      kontroller.sort(odevKontrolTarihSirasi);
      final aday = kontrol ?? _kid;
      final kid = kontroller.any((k) => k.odevKontrolId == aday)
          ? aday
          : kontroller.firstOrNull?.odevKontrolId;
      final tumSon = await DersUygulamaIslemleri.uygulamaGecmisi(
        widget.oturum, widget.odevId, guncel: true);
      final eskiKontroller = await DersUygulamaIslemleri.eslesmeyenKontroller(
        widget.oturum, widget.odevId);
      final son = kid == null
          ? <UygulamaSonucu>[]
          : await DersUygulamaIslemleri.uygulamaGecmisi(
              widget.oturum,
              widget.odevId,
              kontrolId: kid,
              uygulamaId: uid,
              guncel: true,
            );
      if (!mounted) return;
      setState(() {
        _g = g;
        _ogrenciler = ogr.where((o) => o.aktif).toList();
        _uygulamalar = uygulamalar;
        _seciliId = uid;
        _kontroller = kontroller;
        _kid = kid;
        _eskiKontroller = eskiKontroller;
        _son = {
          for (final s in tumSon)
            if (s.uygulamaId != uid) (s.ogrenciId, s.uygulamaId): s,
          for (final s in son) (s.ogrenciId, s.uygulamaId): s,
        };
        _taslak.clear();
        _ogrenciSeciminiKapat();
      });
    } catch (e) {
      if (mounted) setState(() => _hata = 'Bilgiler yüklenemedi. $e');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
    if (mounted && _hata == null && _g?.aktif == true &&
        _uygulamalar.isEmpty && !_ilkUygulamaSoruldu) {
      _ilkUygulamaSoruldu = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_bekle && !_islem && _uygulamalar.isEmpty) {
          _uygulamaDuzenle();
        }
      });
    }
  }

  void _mesaj(String metin) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(metin)));
    }
  }

  Future<bool> _vazgec() async =>
      _taslak.isEmpty || (await odevKontrolTaslagiBirakmaOnayi(context) && mounted);

  Future<void> _kaydet() async {
    if (!_yaz || _taslak.isEmpty || _kid == null) return;
    setState(() => _islem = true);
    try {
      await DersUygulamaIslemleri.uygulamaSonuclariniKaydet(
        widget.oturum,
        widget.odevId,
        _secili!.id,
        _kid!,
        _taslak.values.toList(),
      );
      if (mounted) {
        await _yukle();
        _mesaj('Değerlendirmeler kaydedildi.');
      }
    } catch (e) {
      _mesaj('Kaydedilemedi. $e');
    } finally {
      if (mounted) setState(() => _islem = false);
    }
  }

  Future<void> _cik() async {
    if (_ogrenciSecimModu && !_islem) {
      setState(_ogrenciSeciminiKapat);
      return;
    }
    if (_islem || !await _vazgec() || !mounted) return;
    setState(_taslak.clear);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.pop(context);
  }

  String _tarih(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  Future<void> _kontrolDegistir(int id) async {
    if (_islem || _bekle || id == _kid ||
        !_kontroller.any((k) => k.odevKontrolId == id)) {
      return;
    }
    if (await _vazgec() && mounted) await _yukle(kontrol: id);
  }

  Future<void> _uygulamaDegistir(int? id) async {
    if (_islem || _bekle || id == null || id == _seciliId) return;
    if (!await _vazgec() || !mounted) {
      if (mounted) setState(() => _secimSurumu++);
      return;
    }
    _seciliId = id;
    _kid = null;
    await _yukle();
  }

  Future<void> _yeniKontrol() async {
    if (_bekle || _islem || _kontrolPenceresiAcik || _g?.aktif != true || _secili == null) return;
    _kontrolPenceresiAcik = true;
    try {
      if (!await _vazgec() || !mounted) return;
      final bilgi = await odevYeniKontrolDialog(context, _g!.baslangicTarihi);
      if (bilgi == null || !mounted) return;
      setState(() => _islem = true);
      final id = await DersUygulamaIslemleri.kontrolOlustur(
        widget.oturum,
        widget.odevId,
        _secili!.id,
        kontrolTarihi: bilgi.$1,
        aciklama: bilgi.$2,
      );
      if (mounted) await _yukle(kontrol: id);
    } catch (e) {
      _mesaj('Kontrol oluşturulamadı. $e');
    } finally {
      _kontrolPenceresiAcik = false;
      if (mounted) setState(() => _islem = false);
    }
  }

  Future<void> _kontrolSil() async {
    if (!_yaz || !await _vazgec() || !mounted) return;
    final kontrol = _kontroller
        .where((k) => k.odevKontrolId == _kid && k.aktif)
        .firstOrNull;
    if (kontrol == null) return;
    final onay = await odevKontrolSilmeOnayi(context, kontrol);
    if (onay != true || !mounted) return;
    setState(() => _islem = true);
    try {
      await DersUygulamaIslemleri.kontrolSil(
        widget.oturum,
        widget.odevId,
        _secili!.id,
        kontrol.odevKontrolId,
      );
      if (mounted) {
        _kid = null;
        await _yukle();
      }
    } catch (e) {
      _mesaj('Kontrol silinemedi. $e');
    } finally {
      if (mounted) setState(() => _islem = false);
    }
  }

  Future<void> _kontrolYenidenAdlandir() async {
    final uid = _secili?.id, kid = _kid;
    if (!_yaz || uid == null || kid == null) return;
    final kontrol = _kontroller.firstWhere((k) => k.odevKontrolId == kid);
    final ad = TextEditingController(text: kontrol.aciklama ?? '');
    String? hata;
    var kaydediliyor = false;
    try {
      await odevDialog<void>(context: context, builder: (ctx) => StatefulBuilder(
        builder: (ctx, yenile) => AlertDialog(
          scrollable: true,
          title: const Text('Kontrolü Yeniden Adlandır'),
          content: TextField(
            key: const ValueKey('kontrol-yeni-adi'), controller: ad,
            autofocus: true, enabled: !kaydediliyor, maxLength: 1000,
            minLines: 1, maxLines: 4,
            decoration: InputDecoration(labelText: 'Kontrol adı', errorText: hata),
          ),
          actions: [
            TextButton(onPressed: kaydediliyor ? null : () => Navigator.pop(ctx),
              child: const Text('Vazgeç')),
            FilledButton(onPressed: kaydediliyor ? null : () async {
              if (ad.text.trim().isEmpty) {
                yenile(() => hata = 'Kontrol adı girin.');
                return;
              }
              yenile(() { kaydediliyor = true; hata = null; });
              setState(() => _islem = true);
              try {
                final yeni = await DersUygulamaIslemleri.kontrolYenidenAdlandir(
                  widget.oturum, widget.odevId, uid, kid, ad.text);
                if (mounted) {
                  setState(() => _kontroller = [
                    for (final k in _kontroller) k.odevKontrolId == kid ? yeni : k,
                  ]);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) yenile(() { kaydediliyor = false; hata = '$e'; });
              } finally {
                if (mounted) setState(() => _islem = false);
              }
            }, child: const Text('Kaydet')),
          ],
        ),
      ));
    } finally { ad.dispose(); }
  }

  Future<void> _uygulamaDuzenle([DersUygulamasi? u]) async {
    if (!await _vazgec() || !mounted) return;
    final ad = TextEditingController(text: u?.ad ?? '');
    final adet = TextEditingController(text: '1');
    String? adHatasi, adetHatasi;
    var kaydediliyor = false;
    try {
      await odevDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, yenile) => AlertDialog(
            scrollable: true,
            title: Text(u == null ? 'Uygulama Ekle' : 'Uygulamayı Yeniden Adlandır'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('uygulama-adi'),
                  controller: ad,
                  autofocus: true,
                  enabled: !kaydediliyor,
                  maxLength: 150,
                  decoration: InputDecoration(
                    labelText: 'Uygulama adı',
                    errorText: adHatasi,
                  ),
                ),
                if (u == null) ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('uygulama-ornek-sayisi'),
                    controller: adet,
                    enabled: !kaydediliyor,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Örnek Sayısı',
                      errorText: adetHatasi,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: kaydediliyor ? null : () => Navigator.pop(ctx),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: kaydediliyor
                    ? null
                    : () async {
                        final ornekSayisi = u == null
                            ? int.tryParse(adet.text)
                            : 1;
                        if (ornekSayisi == null ||
                            ornekSayisi < 1 ||
                            ornekSayisi > 10000) {
                          yenile(() {
                            adetHatasi = '1–10000 arasında sayı girin.';
                          });
                          return;
                        }
                        yenile(() {
                          kaydediliyor = true;
                          adHatasi = null;
                          adetHatasi = null;
                        });
                        try {
                          await DersUygulamaIslemleri.uygulamaKaydet(
                            widget.oturum,
                            widget.odevId,
                            ad.text,
                            uygulamaId: u?.id,
                            adet: ornekSayisi,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) await _yukle();
                        } catch (e) {
                          if (ctx.mounted) {
                            yenile(() {
                              kaydediliyor = false;
                              adHatasi = '$e';
                            });
                          }
                        }
                      },
                child: const Text('Kaydet'),
              ),
            ],
          ),
        ),
      );
    } finally {
      ad.dispose();
      adet.dispose();
    }
  }

  Future<void> _aktifligiDegistir(DersUygulamasi u) async {
    if (_islem || _g?.aktif != true || !await _vazgec() || !mounted) return;
    final onay = await odevDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          u.aktif ? 'Uygulamayı pasifleştir' : 'Uygulamayı aktifleştir',
        ),
        content: Text(
          '${u.ad}: Geçmiş değerlendirmeler korunur. Yalnız aktif uygulamalar ortalamaya katılır.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Onayla'),
          ),
        ],
      ),
    );
    if (onay != true || !mounted) return;
    setState(() => _islem = true);
    try {
      await DersUygulamaIslemleri.uygulamaAktifligi(
        widget.oturum,
        widget.odevId,
        u.id,
        !u.aktif,
      );
      if (mounted) await _yukle();
    } catch (e) {
      _mesaj('$e');
    } finally {
      if (mounted) setState(() => _islem = false);
    }
  }

  Future<void> _uygulamaSil(DersUygulamasi u) async {
    if (_islem || _g?.aktif != true || !await _vazgec() || !mounted) return;
    final onay = await odevDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Uygulamayı sil'),
        content: Text(
          '${u.ad} uygulaması kalıcı olarak silinsin mi? '
          'Bu işlem geri alınamaz. Öğrenci puanı veya değerlendirme kaydı '
          'bulunan uygulamalar silinemez; bunun yerine pasifleştirilebilir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (onay != true || !mounted) return;
    setState(() => _islem = true);
    try {
      await DersUygulamaIslemleri.uygulamaSil(
        widget.oturum,
        widget.odevId,
        u.id,
      );
      if (mounted) {
        await _yukle();
        _mesaj('Uygulama silindi.');
      }
    } catch (e) {
      _mesaj('$e');
    } finally {
      if (mounted) setState(() => _islem = false);
    }
  }

  Future<void> _uygulamaYonetimi() => _panel('Uygulama Yönetimi', [
    if (_uygulamalar.isEmpty) const Text('Henüz uygulama yok.'),
    for (final u in _uygulamalar)
      Padding(
        key: ValueKey('uygulama-yonetim-${u.id}'),
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Tooltip(
                message: u.ad,
                child: Text(u.ad, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              subtitle: Text(u.aktif ? 'Aktif' : 'Pasif'),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  key: ValueKey('uygulama-aktiflik-${u.id}'),
                  onPressed: _islem || _g?.aktif != true
                      ? null
                      : () {
                          Navigator.pop(context);
                          _aktifligiDegistir(u);
                        },
                  child: Text(u.aktif ? 'Pasifleştir' : 'Aktifleştir'),
                ),
                TextButton(
                  key: ValueKey('uygulama-sil-${u.id}'),
                  onPressed: _islem || _g?.aktif != true
                      ? null
                      : () {
                          Navigator.pop(context);
                          _uygulamaSil(u);
                        },
                  child: const Text('Sil'),
                ),
              ],
            ),
          ],
        ),
      ),
  ]);

  UygulamaSonucu? _deger(int oid, int uid) {
    final t = _taslak[(oid, uid)];
    return t == null
        ? _son[(oid, uid)]
        : UygulamaSonucu.fromMap({
            'UygulamaId': uid,
            'OgrenciId': oid,
            'OdevKontrolId': _kid!,
            'KontrolTarihi': odevTarihYaz(
              _kontroller
                  .firstWhere((k) => k.odevKontrolId == _kid)
                  .kontrolTarihi,
            ),
            'Durum': t.durum.kayitDegeri,
            'NotDegeri': t.notDegeri,
            'Aciklama': t.aciklama,
            'Yapilan': t.yapilan,
            'Adet': t.adet,
          });
  }

  UygulamaIlerleme _ozet(int oid) => UygulamaIlerleme(
    _aktif,
    _aktif.map((u) => _deger(oid, u.id)).whereType<UygulamaSonucu>(),
  );
  void _ata(int oid, int uid, OdevKontrolDurumu d, {int? puan}) {
    if (!_yaz || uid != _secili?.id) return;
    final n = puan ?? OdevKontrolSonuc.hizliNot(d), eski = _son[(oid, uid)];
    final guncel = _deger(oid, uid);
    final sayilariKoru = d.puanlanabilir && d != OdevKontrolDurumu.manuel;
    final yapilan = sayilariKoru ? guncel?.yapilan : null;
    final adet = sayilariKoru ? guncel?.adet : null;
    final aciklama = eski?.aciklama;
    if ((eski?.durum ?? OdevKontrolDurumu.kontrolEdilmedi) == d &&
        eski?.notDegeri == n &&
        eski?.yapilan == yapilan &&
        eski?.adet == adet) {
      _taslak.remove((oid, uid));
    } else {
      _taslak[(oid, uid)] = UygulamaSonucGirdisi(
        oid,
        uid,
        d,
        notDegeri: n,
        aciklama: aciklama,
        yapilan: yapilan,
        adet: adet,
      );
    }
  }

  Future<void> _sonucSec(OdevOgrenci o, DersUygulamasi u) async {
    final d = await showModalBottomSheet<OdevKontrolDurumu>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .75,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(title: Text(o.adSoyad), subtitle: Text(u.ad)),
              for (final d in OdevKontrolDurumu.secilebilir)
                ListTile(
                  leading: Text(d.sembol),
                  title: Text(odevDurumAdi(d)),
                  selected:
                      (_deger(o.ogrenciId, u.id)?.durum ??
                          OdevKontrolDurumu.kontrolEdilmedi) ==
                      d,
                  onTap: () => Navigator.pop(ctx, d),
                ),
            ],
          ),
        ),
      ),
    );
    if (d == null || !mounted) return;
    int? n;
    if (d == OdevKontrolDurumu.manuel) {
      final c = TextEditingController();
      String? hata;
      n = await odevDialog<int>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, yenile) => AlertDialog(
            title: const Text('Özel puan'),
            content: TextField(
              key: const ValueKey('uygulama-ozel-puan'),
              controller: c,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Puan (0–10)',
                errorText: hata,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () {
                  final p = int.tryParse(c.text);
                  if (p == null || p < 0 || p > 10) {
                    yenile(() => hata = '0–10 arasında tam sayı girin.');
                    return;
                  }
                  Navigator.pop(ctx, p);
                },
                child: const Text('Uygula'),
              ),
            ],
          ),
        ),
      );
      c.dispose();
      if (n == null || !mounted) return;
    }
    setState(() => _ata(o.ogrenciId, u.id, d, puan: n));
  }

  Future<void> _toplu() async {
    final id = _kid;
    final uygulama = _secili;
    if (!_yaz || uygulama == null || _ogrenciler.isEmpty) return;
    final sonuc = await odevTopluIslemPaneli(
      context,
      ogrenciler: {for (final o in _ogrenciler) o.ogrenciId: o.adSoyad},
      uygulamalar: [uygulama],
      uygulamaId: uygulama.id,
      baslangicSecimi: _secilenOgrenciler,
    );
    if (!mounted || sonuc == null || id != _kid || !_yaz) return;
    final uid = sonuc.uygulamaId;
    if (uid == null) return;
    setState(() {
      for (final oid in sonuc.ogrenciler) {
        _ata(oid, uid, sonuc.durum);
      }
      _ogrenciSeciminiKapat();
    });
  }

  void _ogrenciSeciminiKapat() {
    _ogrenciSecimModu = false;
    _secilenOgrenciler.clear();
  }

  void _ogrenciSec(int id) {
    if (_bekle || _islem) return;
    setState(() {
      _ogrenciSecimModu = true;
      if (!_secilenOgrenciler.add(id)) _secilenOgrenciler.remove(id);
    });
  }

  Widget _ogrenciSecimCubugu(List<OdevOgrenci> gorunenler) {
    final ids = gorunenler.map((o) => o.ogrenciId).toSet();
    final sayi = ids.intersection(_secilenOgrenciler).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: CheckboxListTile(
          key: const ValueKey('uygulama-tumunu-sec'),
          contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
          title: Text('Tümünü seç ($sayi/${ids.length})', style: Theme.of(context).textTheme.bodySmall),
          value: ids.isNotEmpty && sayi == ids.length,
          onChanged: _islem || ids.isEmpty ? null : (v) => setState(() {
            if (v == true) { _secilenOgrenciler.addAll(ids); }
            else { _secilenOgrenciler.removeAll(ids); }
          }),
        )),
        IconButton(tooltip: 'Seçimi kapat', icon: const Icon(Icons.close),
          onPressed: _islem ? null : () => setState(_ogrenciSeciminiKapat)),
      ]),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
        Text('${_secilenOgrenciler.length} öğrenci seçili'),
        TextButton(onPressed: _islem || _secilenOgrenciler.isEmpty ? null :
          () => setState(_secilenOgrenciler.clear), child: const Text('Seçimi temizle')),
        TextButton.icon(onPressed: _yaz && _secilenOgrenciler.isNotEmpty ? _toplu : null,
          icon: const Icon(Icons.checklist), label: const Text('Toplu İşlem')),
        TextButton.icon(
          onPressed: !_islem && !_bekle && _g?.aktif == true && _secilenOgrenciler.isNotEmpty
              ? () => _katilimDuzenle(ekle: false, secim: Set<int>.of(_secilenOgrenciler)) : null,
          icon: const Icon(Icons.person_remove_outlined), label: const Text('Öğrenci Çıkar')),
      ]),
    ]);
  }

  Future<void> _panel(String baslik, List<Widget> children) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * .85,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                Text(baslik, style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      );
  Future<void> _bilgiler() => _panel('Ödev bilgileri', [
    Text(_g!.baslik),
    const Text('Ders Uygulamaları'),
    Text('Başlangıç: ${_tarih(_g!.baslangicTarihi)}'),
    if (_g!.aciklama?.isNotEmpty == true) Text(_g!.aciklama!),
    Text('${_ogrenciler.length} öğrenci • ${_aktif.length} aktif uygulama'),
    const Text(
      'Ortalama 10 üzerinden eşit ağırlıkla hesaplanır. Boş ve G/M hesap dışı sonuçları ortalamaya katılmaz.',
    ),
    TextButton.icon(
      onPressed: () {
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                OdevEklerScreen(oturum: widget.oturum, odevId: widget.odevId),
          ),
        );
      },
      icon: const Icon(Icons.attach_file),
      label: const Text('Ek Dosyalar'),
    ),
  ]);
  Future<void> _rapor() => _panel('Uygulama raporu', [
    if (_taslak.isNotEmpty) const Text('Kaydedilmemiş değişiklikleri içerir.'),
    for (final o in _ogrenciler)
      ListTile(
        title: Text(o.adSoyad),
        subtitle: Text(
          '${_ozet(o.ogrenciId).degerlendirilen}/${_aktif.length} değerlendirildi • ${_ozet(o.ogrenciId).bekleyen} bekleyen • ${_ozet(o.ogrenciId).hesapDisi} hesap dışı',
        ),
        trailing: Text(_ortalama(_ozet(o.ogrenciId).ortalama)),
      ),
  ]);
  Future<void> _gecmis(OdevOgrenci o) async {
    try {
      final rows = await DersUygulamaIslemleri.uygulamaGecmisi(
        widget.oturum,
        widget.odevId,
        ogrenciId: o.ogrenciId,
      );
      if (!mounted) return;
      await _panel(o.adSoyad, [
        if (rows.isEmpty) const Text('Kaydedilmiş değerlendirme yok.'),
        for (final s in rows.reversed)
          ListTile(
            title: Text(
              '${_uygulamalar.where((u) => u.id == s.uygulamaId).firstOrNull?.ad ?? 'Uygulama'} • ${odevDurumAdi(s.durum)}',
            ),
            subtitle: Text(
              '${_tarih(s.tarih)} • ${_ogrenciler.where((o) => o.ogrenciId == s.ogrenciId).firstOrNull?.adSoyad ?? 'Öğrenci'}',
            ),
            trailing: Text(
              s.durum == OdevKontrolDurumu.manuel
                  ? '${s.notDegeri}'
                  : s.durum.sembol,
            ),
          ),
      ]);
    } catch (e) {
      _mesaj('$e');
    }
  }

  String _ortalama(double? n) => n == null
      ? '— / 10'
      : '${n.ceil()} / 10';
  Widget _foto(OdevOgrenci o, {double radius = 22}) => CircleAvatar(
    radius: radius,
    backgroundImage: o.fotoVerisi == null ? null : MemoryImage(o.fotoVerisi!),
    child: o.fotoVerisi != null
        ? null
        : Text(o.ad.characters.firstOrNull?.toUpperCase() ?? 'Ö'),
  );

  Future<void> _ogrenciDetay(OdevOgrenci o) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, yenile) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * .78,
            child: Column(
              children: [
                ListTile(
                  leading: _foto(o, radius: 27),
                  title: Text(o.adSoyad),
                  subtitle: Text(
                    'No: ${o.okulNo} • ${_ozet(o.ogrenciId).degerlendirilen}/${_aktif.length} uygulama',
                  ),
                ),
                const Divider(),
                Expanded(
                  child: ListView(
                    children: [
                      for (final u in _aktif)
                        ListTile(
                          title: Text('${u.sira}. ${u.ad}'),
                          subtitle: Text(
                            _deger(o.ogrenciId, u.id)?.durum == null
                                ? 'Değerlendirilmedi'
                                : odevDurumAdi(
                                    _deger(o.ogrenciId, u.id)!.durum,
                                  ),
                          ),
                          trailing: OutlinedButton.icon(
                            onPressed: !_yaz || u.id != _secili?.id
                                ? null
                                : () async {
                                    await _sonucSec(o, u);
                                    if (ctx.mounted) yenile(() {});
                                  },
                            icon: const Icon(Icons.arrow_drop_down),
                            label: Text(
                              _deger(o.ogrenciId, u.id)?.durum.sembol ?? 'Seç',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _gecmis(o);
                  },
                  icon: const Icon(Icons.history),
                  label: const Text('Değerlendirme geçmişi'),
                ),
                if (_taslak.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: FilledButton.icon(
                      onPressed: !_yaz
                          ? null
                          : () async {
                              Navigator.pop(ctx);
                              await _kaydet();
                            },
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Değişiklikleri kaydet'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  ColorScheme get _renkler => Theme.of(context).colorScheme;
  bool get _koyu => Theme.of(context).brightness == Brightness.dark;
  Color get _cizgi => _renkler.primary.withValues(alpha: _koyu ? .4 : .25);
  Color get _yazi => _koyu ? _renkler.onSurface : const Color(0xff101334);
  Color get _solukMavi => _koyu
      ? _renkler.surfaceContainer
      : Color.lerp(_renkler.surface, _renkler.primaryContainer, .28)!;

  Widget _kart(
    List<Widget> children, {
    bool vurgulu = false,
    EdgeInsetsGeometry padding = const EdgeInsets.all(10),
  }) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          _renkler.surfaceContainerLowest,
          vurgulu
              ? _solukMavi
              : Color.lerp(_renkler.surfaceContainerLowest, _solukMavi, .25)!,
        ],
      ),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _cizgi, width: .7),
      boxShadow: [
        BoxShadow(
          color: _renkler.primary.withValues(alpha: .09),
          blurRadius: 3,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Future<void> _adet(int fark) async {
    final u = _secili;
    if (u == null || !_yaz || !await _vazgec() || !mounted) return;
    setState(() => _islem = true);
    try {
      await DersUygulamaIslemleri.adetKaydet(
        widget.oturum,
        widget.odevId,
        u.id,
        u.adet + fark,
      );
      await _yukle();
    } catch (e) {
      _mesaj('$e');
    } finally {
      if (mounted) setState(() => _islem = false);
    }
  }

  num _sayi(OdevOgrenci o, DersUygulamasi u) {
    final s = _deger(o.ogrenciId, u.id);
    return s?.yapilan ?? ((s?.puan ?? 0) / 10 * (s?.adet ?? u.adet));
  }

  void _sayac(OdevOgrenci o, DersUygulamasi u, int fark) {
    final eski = _deger(o.ogrenciId, u.id), adet = eski?.adet ?? u.adet;
    final sayi = (_sayi(o, u) + fark).clamp(0, adet);
    if (sayi == _sayi(o, u)) return;
    final durum = eski?.durum.puanlanabilir == true
        ? eski!.durum
        : OdevKontrolDurumu.manuel;
    final notDegeri = durum == OdevKontrolDurumu.manuel
        ? (sayi / adet * 10).round()
        : OdevKontrolSonuc.hizliNot(durum);
    setState(() {
      final kayitli = _son[(o.ogrenciId, u.id)];
      if (kayitli?.yapilan == sayi &&
          kayitli?.adet == adet &&
          kayitli?.durum == durum) {
        _taslak.remove((o.ogrenciId, u.id));
      } else {
        _taslak[(o.ogrenciId, u.id)] = UygulamaSonucGirdisi(
          o.ogrenciId,
          u.id,
          durum,
          notDegeri: notDegeri,
          yapilan: sayi,
          adet: adet,
          aciklama: eski?.aciklama,
        );
      }
    });
  }


  (String, String, Color, Color) _durumGorunumu(UygulamaSonucu? s) {
    final d = s?.durum ?? OdevKontrolDurumu.kontrolEdilmedi;
    final (simge, ad, renk) = switch (d) {
      OdevKontrolDurumu.yapti => ('+', 'Tamam', const Color(0xff16a62a)),
      OdevKontrolDurumu.kismen => ('±', 'Kısmen', const Color(0xffd58c00)),
      OdevKontrolDurumu.yapmadi => ('−', 'Yapmadı', const Color(0xffd63142)),
      OdevKontrolDurumu.gelmedi => ('G', 'Gelmedi', const Color(0xff7842ce)),
      OdevKontrolDurumu.mazeretli => (
        'M',
        'Mazeretli',
        const Color(0xff7842ce),
      ),
      OdevKontrolDurumu.manuel when s?.yapilan != null =>
        s!.yapilan == s.adet
            ? ('+', 'Tamam', const Color(0xff16a62a))
            : s.yapilan == 0
            ? ('−', 'Yapmadı', const Color(0xffd63142))
            : ('±', 'Kısmen', const Color(0xffd58c00)),
      OdevKontrolDurumu.manuel => ('P', 'Manuel', _renkler.primary),
      _ => ('·', 'Bekliyor', _renkler.outline),
    };
    return (
      simge,
      ad,
      renk,
      Color.lerp(_renkler.surfaceContainerLowest, renk, _koyu ? .25 : .16)!,
    );
  }

  Widget _miniDugme(
    String etiket,
    IconData ikon,
    VoidCallback? action, {
    double width = 28,
    bool cerceve = true,
  }) => SizedBox(
    width: width,
    height: 32,
    child: IconButton(
      tooltip: etiket,
      onPressed: action,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        side: cerceve ? BorderSide(color: _cizgi, width: .7) : BorderSide.none,
        backgroundColor: cerceve
            ? _renkler.surfaceContainerLowest
            : Colors.transparent,
        foregroundColor: _renkler.primary,
      ),
      icon: Icon(ikon, size: 18),
    ),
  );

  Widget _colonlar(List<Widget> children) => Row(
    children: [
      Expanded(flex: 36, child: children[0]),
      const SizedBox(width: 4),
      Expanded(flex: 25, child: children[1]),
      const SizedBox(width: 4),
      Expanded(flex: 16, child: children[2]),
      const SizedBox(width: 4),
      Expanded(flex: 27, child: children[3]),
      const SizedBox(width: 14),
    ],
  );

  Widget _tabloBasligi() => Container(
    key: const ValueKey('uygulama-tablo-basligi'),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    decoration: BoxDecoration(
      color: _solukMavi,
      border: Border.all(color: _cizgi, width: .7),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
    ),
    child: LayoutBuilder(
      builder: (ctx, c) {
        final texts = [
          'Öğrenci',
          'Yapılan / Adet (${_secili?.adet ?? 1})',
          'Puan (100)',
          'Sonuç',
        ];
        if (c.maxWidth < 330 || MediaQuery.textScalerOf(ctx).scale(1) > 1.3) {
          return Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final t in texts)
                Text(
                  t,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _yazi,
                  ),
                ),
            ],
          );
        }
        Widget etiket(String text) => Tooltip(
          message: text,
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: _yazi,
            ),
          ),
        );
        return _colonlar([
          etiket(texts[0]),
          Row(
            children: [
              Expanded(child: etiket(texts[1])),
              const SizedBox(width: 2),
              Tooltip(
                message: 'Yapılan ve adet bilgisi',
                child: InkWell(
                  onTap: () => _panel('Yapılan / Adet', [
                    const Text(
                      'Sayaçlar yapılan parça sayısını değiştirir. Puan = (Yapılan ÷ Adet) × 100. Her kayıt değerlendirildiği andaki adedini korur.',
                    ),
                  ]),
                  child: Icon(
                    Icons.info_outline,
                    size: 13,
                    color: _renkler.primary,
                  ),
                ),
              ),
            ],
          ),
          etiket(texts[2]),
          etiket(texts[3]),
        ]);
      },
    ),
  );

  Widget _satir(OdevOgrenci o, {bool son = false}) {
    final u = _secili;
    final satirYaz = _yaz && !_ogrenciSecimModu;
    final sonuc = u == null ? null : _deger(o.ogrenciId, u.id);
    final (simge, ad, renk, zemin) = _durumGorunumu(sonuc);
    final adet = sonuc?.adet ?? u?.adet ?? 1;
    final kimlik = InkWell(
      onTap: _islem ? null : () => _ogrenciSecimModu ? _ogrenciSec(o.ogrenciId) : _ogrenciDetay(o),
      onLongPress: _islem || _bekle ? null : () => _ogrenciSec(o.ogrenciId),
      child: Row(
        children: [
          if (_ogrenciSecimModu)
            SizedBox(width: 24, height: 28, child: Checkbox(
              key: ValueKey('uygulama-ogrenci-sec-${o.ogrenciId}'),
              value: _secilenOgrenciler.contains(o.ogrenciId),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              onChanged: _islem ? null : (_) => _ogrenciSec(o.ogrenciId),
            ))
          else OgrenciFotoWidget(
            fotoYolu: o.fotoYolu,
            fotoVerisi: o.fotoVerisi,
            yerel: true,
            width: 24,
            height: 24,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: o.adSoyad,
                  triggerMode: TooltipTriggerMode.manual,
                  child: Text(
                    o.adSoyad.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _yazi,
                    ),
                  ),
                ),
                Text(
                  'No: ${o.okulNo}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: _yazi),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final sayac = Row(
      children: [
        _miniDugme(
          '${o.adSoyad}: yapılan azalt',
          Icons.remove,
          satirYaz && u != null && _sayi(o, u) > 0 ? () => _sayac(o, u, -1) : null,
          width: 20,
        ),
        Expanded(
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              color: _solukMavi,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: _cizgi, width: .7),
            ),
            child: Text(
              '${u == null ? '0' : _sayi(o, u).toStringAsFixed(_sayi(o, u) % 1 == 0 ? 0 : 1).replaceAll('.', ',')} / $adet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _yazi,
              ),
            ),
          ),
        ),
        _miniDugme(
          '${o.adSoyad}: yapılan artır',
          Icons.add,
          satirYaz && u != null && _sayi(o, u) < adet
              ? () => _sayac(o, u, 1)
              : null,
          width: 20,
        ),
      ],
    );
    final puan = Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: sonuc?.puan == null
              ? _renkler.surfaceContainerHighest
              : Color.lerp(
                  _renkler.surfaceContainerLowest,
                  Colors.green,
                  _koyu ? .3 : .16,
                ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.green.withValues(alpha: .22),
            width: .7,
          ),
        ),
        child: Text(
          sonuc?.puan == null
              ? (sonuc?.durum.degerlendirmeDisi == true ? '0' : '—')
              : (sonuc!.puan! * 10).ceil().toString(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: _yazi,
          ),
        ),
      ),
    );
    final durum = Tooltip(
      message: sonuc?.durum.degerlendirmeDisi == true ? '$ad • Ortalamaya katılmaz' : ad,
      child: OutlinedButton(
        onPressed: satirYaz && u != null ? () => _sonucSec(o, u) : null,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 30),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: BorderSide(color: renk.withValues(alpha: .45), width: .7),
          backgroundColor: zemin,
          foregroundColor: _yazi,
          disabledForegroundColor: _yazi,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Row(
          children: [
            Text(
              simge,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: renk,
              ),
            ),
            const SizedBox(width: 3),
            Expanded(
              child: Text(
                ad,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10),
              ),
            ),
            const Icon(Icons.expand_more, size: 14),
          ],
        ),
      ),
    );
    final satir = OdevTabloSatiri(
      key: ValueKey('uygulama-satir-${o.ogrenciId}'),
      secili: _secilenOgrenciler.contains(o.ogrenciId),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
            child: LayoutBuilder(
              builder: (ctx, c) {
                final ok = InkWell(
                  onTap: _islem ? null : () => _ogrenciSecimModu ? _ogrenciSec(o.ogrenciId) : _ogrenciDetay(o),
                  child: Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: _yazi,
                  ),
                );
                if (c.maxWidth < 330 ||
                    MediaQuery.textScalerOf(ctx).scale(1) > 1.3) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: kimlik),
                          ok,
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(width: 140, child: sayac),
                          puan,
                          SizedBox(width: 130, child: durum),
                        ],
                      ),
                    ],
                  );
                }
                return Stack(
                  alignment: Alignment.centerRight,
                  children: [
                    _colonlar([kimlik, sayac, puan, durum]),
                    SizedBox(width: 14, child: ok),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
    return Semantics(selected: _secilenOgrenciler.contains(o.ogrenciId),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: _islem || _bekle ? null : () => _ogrenciSec(o.ogrenciId),
        onTap: _ogrenciSecimModu && !_islem ? () => _ogrenciSec(o.ogrenciId) : null,
        child: satir,
      ),
    );
  }

  Widget _uygulamaPanel() => _kart(
    [
      LayoutBuilder(
        builder: (ctx, c) {
          final secim = DropdownButtonFormField<int>(
            key: ValueKey('uygulama-secim-${_secili?.id}-$_secimSurumu'),
            initialValue: _secili?.id,
            isExpanded: true,
            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _yazi,
            ),
            decoration: InputDecoration(
              hintText: 'Seçili uygulama',
              constraints: const BoxConstraints(minHeight: 32),
              prefixIcon: Icon(Icons.code, size: 18, color: _renkler.primary),
              prefixIconConstraints: const BoxConstraints(minWidth: 28),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 6,
              ),
              filled: true,
              fillColor: _renkler.surfaceContainerLowest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: BorderSide(color: _cizgi),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: BorderSide(color: _cizgi),
              ),
            ),
            items: [
              for (final u in _aktif)
                DropdownMenuItem(
                  value: u.id,
                  child: Text(
                    '${u.sira}. ${u.ad}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _islem || _bekle ? null : _uygulamaDegistir,
          );
          return Row(children: [
            Expanded(child: secim),
            const SizedBox(width: 8),
            _uygulamaMenusu(),
          ]);
        },
      ),
      const SizedBox(height: 6),
      OdevKontrolBilgisi(
        kontroller: _kontroller,
        kontrol: _kontroller.where((k) => k.odevKontrolId == _kid).firstOrNull,
        azamiPuan: 100,
        onKontrolSecildi: _islem || _bekle ? null : _kontrolDegistir,
      ),
      if (_eskiKontroller.isNotEmpty)
        TextButton(
          onPressed: () => _panel('Eşleşmeyen eski kontroller', [
            const Text('Bu kayıtların uygulaması belirlenemedi. Eski kayıtlar korunmuştur.'),
            for (final k in _eskiKontroller)
              ListTile(title: Text(odevKontrolAciklamaEtiketi(k)),
                subtitle: Text(_tarih(k.kontrolTarihi))),
          ]),
          child: Text('Eşleşmeyen eski kontroller (${_eskiKontroller.length})'),
        ),
    ],
    vurgulu: true,
    padding: const EdgeInsets.all(8),
  );

  Widget _adetPanel({Future<void> Function(int)? onChange}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
    child: LayoutBuilder(
      builder: (ctx, c) {
        final baslik = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.layers_outlined, color: _renkler.tertiary, size: 28),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'Örnek Sayısı',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _yazi,
                ),
              ),
            ),
          ],
        );
        final sayac = Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: _renkler.surfaceContainerLowest,
                    border: Border.all(color: _cizgi, width: .7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _miniDugme(
                        'Adeti azalt',
                        Icons.remove,
                        _yaz && (_secili?.adet ?? 1) > 1
                            ? () => (onChange ?? _adet)(-1)
                            : null,
                        width: 36,
                        cerceve: false,
                      ),
                      SizedBox(
                        width: 42,
                        child: Text(
                          '${_secili?.adet ?? 1}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _yazi,
                          ),
                        ),
                      ),
                      _miniDugme(
                        'Adeti artır',
                        Icons.add,
                        _yaz && _secili != null && _secili!.adet < 10000
                            ? () => (onChange ?? _adet)(1)
                            : null,
                        width: 36,
                        cerceve: false,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _miniDugme(
                  'Adet bilgisi',
                  Icons.info_outline,
                  () => _panel('Örnek Sayısı', [
                    const Text(
                      'Puan = (Yapılan ÷ Adet) × 100. Kayıtlı sonuçlar kendi adedini korur. Adet değişikliği hemen kaydedilir.',
                    ),
                  ]),
                  width: 28,
                  cerceve: false,
                ),
              ],
            ),
            Text(
              '1 = tek uygulama (varsayılan)',
              style: TextStyle(fontSize: 10, color: _yazi),
            ),
          ],
        );
        if (c.maxWidth < 340 || MediaQuery.textScalerOf(ctx).scale(1) > 1.3) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [baslik, const SizedBox(height: 6), sayac],
          );
        }
        return Row(
          children: [
            Expanded(child: baslik),
            sayac,
          ],
        );
      },
    ),
  );

  Future<void> _ornekSayisi() => _panel('Örnek Sayısı', [
    StatefulBuilder(builder: (ctx, yenile) => _adetPanel(onChange: (fark) async {
      await _adet(fark);
      if (ctx.mounted) yenile(() {});
    })),
    const Text(
      'Puan = (Yapılan ÷ Adet) × 100. Hesap dışı sonuçlar ortalamaya katılmaz.',
    ),
  ]);

  Widget _uygulamaMenusu() {
    final aktif = _g?.aktif == true;
    return OdevKartIslemMenusu(
      key: const ValueKey('uygulama-islemleri'),
      tooltip: 'Uygulama ve kontrol işlemleri',
      enabled: !_bekle && !_islem,
      gruplar: [
        ('Uygulama İşlemleri', [
          OdevMenuIslemi('ekle', 'Uygulama Ekle', Icons.add, enabled: aktif),
          OdevMenuIslemi('duzenle', 'Uygulamayı Yeniden Adlandır', Icons.edit_outlined,
              enabled: aktif && _secili != null),
          OdevMenuIslemi('puan', 'Örnek Sayısı', Icons.layers_outlined,
              enabled: _secili != null),
          if (aktif)
            const OdevMenuIslemi('yonetim', 'Uygulama Yönetimi', Icons.settings_outlined),
        ]),
        ('Kontrol İşlemleri', [
          if (aktif)
            const OdevMenuIslemi('yeni', 'Yeni kontrol', Icons.event_available_outlined),
          OdevMenuIslemi('kontrolAd', 'Kontrolü Yeniden Adlandır', Icons.edit_outlined,
              enabled: _yaz),
          OdevMenuIslemi('toplu', 'Toplu İşlem', Icons.checklist,
              enabled: _yaz && _aktif.isNotEmpty && _ogrenciler.isNotEmpty),
          if (_yaz)
            const OdevMenuIslemi(
              'sil',
              'Seçili kontrolü sil',
              Icons.delete_outline,
            ),
        ]),
      ],
      onSelected: (v) async {
        switch (v) {
          case 'ekle':
            await _uygulamaDuzenle();
          case 'duzenle':
            await _uygulamaDuzenle(_secili);
          case 'puan':
            await _ornekSayisi();
          case 'yonetim':
            await _uygulamaYonetimi();
          case 'yeni':
            await _yeniKontrol();
          case 'kontrolAd':
            await _kontrolYenidenAdlandir();
          case 'toplu':
            if (_yaz && _aktif.isNotEmpty) await _toplu();
          case 'sil':
            await _kontrolSil();
        }
      },
    );
  }

  Widget _ogrenciPanel() =>
    TextField(
      key: const ValueKey('uygulama-arama'),
      controller: _aramaGirdisi,
      focusNode: _aramaOdak,
      onChanged: (v) => setState(() => _arama = v.toLowerCase()),
      style: TextStyle(fontSize: 12, color: _yazi),
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 26,
        ),
        hintText: 'Öğrenci ara...',
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        filled: true,
        fillColor: _renkler.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: _cizgi),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: _cizgi),
        ),
      ),
    );

  Widget _kayitAlani() {
    final degisen = _taslak.keys.map((k) => k.$1).toSet().length;
    final bilgi = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.info_outline, size: 21, color: _renkler.primary),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'Puan = (Yapılan ÷ Adet) × 100',
            style: TextStyle(fontSize: 10, color: _yazi),
          ),
        ),
      ],
    );
    final durum = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          degisen > 0 ? Icons.check_circle_outline : Icons.check_circle_outline,
          size: 21,
          color: Colors.green,
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            degisen > 0 ? 'Değişiklik var ($degisen)' : 'Değişiklik yok',
            style: TextStyle(fontSize: 11, color: _yazi),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _kart([
            LayoutBuilder(
              builder: (ctx, c) {
                if (c.maxWidth < 330 ||
                    MediaQuery.textScalerOf(ctx).scale(1) > 1.3) {
                  return Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [bilgi, durum],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 6, child: bilgi),
                    Container(height: 20, width: .7, color: _cizgi),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: durum),
                  ],
                );
              },
            ),
          ], padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('uygulama-kaydet'),
            onPressed: _yaz && _taslak.isNotEmpty ? _kaydet : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(vertical: 6),
              disabledBackgroundColor: _renkler.primary.withValues(alpha: .65),
              disabledForegroundColor: Colors.white70,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.save_outlined, size: 20),
            label: Text(
              _islem ? 'Kaydediliyor...' : 'Kaydet',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _aramayaGit() async {
    if (_aramaGirdisi.text.isNotEmpty) {
      setState(() {
        _arama = '';
        _aramaGirdisi.clear();
      });
    }
    if (_kaydirma.hasClients) {
      await _kaydirma.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
    if (!mounted) return;
    final alan = _aramaAlani.currentContext;
    if (alan != null && alan.mounted) {
      await Scrollable.ensureVisible(
        alan,
        duration: const Duration(milliseconds: 200),
        alignment: .1,
      );
    }
    if (mounted) _aramaOdak.requestFocus();
  }

  Widget _altDugme(String text, IconData icon, VoidCallback? action) =>
      Expanded(
        child: TextButton(
          onPressed: action,
          style: TextButton.styleFrom(
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontSize: 14, color: _yazi),
                ),
              ),
            ],
          ),
        ),
      );
  Future<void> _diger(String v) async {
    switch (v) {
      case 'bilgiler':
        await _bilgiler();
      case 'rapor':
        await _rapor();
      case 'ogrenciEkle':
        await _katilimDuzenle(ekle: true);
      case 'ogrenciCikar':
        await _katilimDuzenle(ekle: false);
      case 'duzenle':
        if (await _vazgec() && mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OdevTanimScreen(oturum: widget.oturum, gorev: _g),
            ),
          );
          if (mounted) await _yukle();
        }
    }
  }


  Future<void> _katilimDuzenle({required bool ekle, Set<int>? secim}) async {
    if (_g?.aktif != true || _islem || !await _vazgec() || !mounted) return;
    try {
      final g = _g!;
      final tum = await BireyselOdevKontrolService.katilimcilar(
          widget.oturum, widget.odevId);
      final aktif = tum.where((o) => o.aktif).map((o) => o.ogrenciId).toSet();
      final adaylar = ekle
          ? (await BireyselOdevKontrolService.ogrenciSecenekleri(
                  widget.oturum, g.sinifSubeId))
              .where((o) => !aktif.contains(o['OgrenciId'] as int))
              .map((o) => (id: o['OgrenciId'] as int,
                  ad: '${o['Ad'] ?? ''} ${o['Soyad'] ?? ''}'.trim(),
                  no: '${o['OkulNo'] ?? ''}'))
              .toList()
          : tum.where((o) => o.aktif)
              .map((o) => (id: o.ogrenciId, ad: o.adSoyad, no: o.okulNo))
              .toList();
      if (!mounted) return;
      if (adaylar.isEmpty) {
        _mesaj(ekle ? 'Eklenebilecek öğrenci yok.' : 'Çıkarılabilecek öğrenci yok.');
        return;
      }
      final secilen = secim == null ? <int>{} : secim.intersection(aktif);
      if (secim != null && secilen.isEmpty) return;
      final onay = secim != null ? true : await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, yenile) => AlertDialog(
            title: Text(ekle ? 'Öğrenci Ekle' : 'Öğrenci Çıkar'),
            content: SizedBox(width: double.maxFinite,
              child: ListView(shrinkWrap: true, children: [
                for (final o in adaylar)
                  CheckboxListTile(
                    value: secilen.contains(o.id),
                    title: Text(o.ad),
                    subtitle: Text('No: ${o.no}'),
                    onChanged: (v) => yenile(() {
                      if (v == true) { secilen.add(o.id); }
                      else { secilen.remove(o.id); }
                    }),
                  ),
              ])),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç')),
              FilledButton(onPressed: secilen.isEmpty ? null :
                () => Navigator.pop(ctx, true),
                child: Text(ekle ? 'Ekle' : 'Devam')),
            ],
          ),
        ),
      );
      if (onay != true || !mounted) return;
      if (!ekle) {
        final kesin = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: const Text('Öğrencileri ödevden çıkar'),
            content: Text('${secilen.length} öğrenci:\n'
                '${tum.where((o) => secilen.contains(o.ogrenciId)).map((o) => o.adSoyad).join('\n')}\n\n'
                'Yalnızca aktif ödev katılımı kaldırılacak. '
                'Önceki kontroller ve değerlendirmeler korunacak.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('İptal')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Çıkar')),
            ],
          ),
        );
        if (kesin != true || !mounted) return;
      }
      setState(() => _islem = true);
      if (ekle) {
        await BireyselOdevKontrolService.gorevGuncelle(
          widget.oturum, widget.odevId,
          gorevTuru: g.gorevTuru,
          baslik: g.baslik,
          baslangicTarihi: g.baslangicTarihi,
          teslimTarihi: g.teslimTarihi,
          aciklama: g.aciklama,
          donem: g.donem,
          ogrenciIdleri: {...aktif, ...secilen}.toList(),
        );
      } else {
        await BireyselOdevKontrolService.katilimcilariCikar(
            widget.oturum, widget.odevId, secilen);
      }
      if (mounted) await _yukle();
    } catch (e) {
      _mesaj('Öğrenci işlemi başarısız. Orijinal hata: $e');
    } finally {
      if (mounted) setState(() => _islem = false);
    }
  }

  Widget _digerMenu() => OdevIslemMenusu(
              ustBarda: true,
              enabled: !_bekle && !_islem && _g != null,
              onSelected: _diger,
              islemler: [
                const OdevMenuIslemi('bilgiler', 'Bilgiler', Icons.info_outline),
                const OdevMenuIslemi('rapor', 'Rapor', Icons.file_download_outlined),
                if (_g?.aktif == true) ...[
                  const OdevMenuIslemi('duzenle', 'Ödevi düzenle', Icons.edit_outlined),
                  OdevMenuIslemi('ogrenciler', 'Öğrenci İşlemleri', Icons.groups_outlined,
                    ayrac: true, altIslemler: [
                      const OdevMenuIslemi('ogrenciEkle', 'Öğrenci Ekle', Icons.person_add_alt_1_outlined),
                      OdevMenuIslemi('ogrenciCikar', 'Öğrenci Çıkar', Icons.person_remove_outlined,
                        enabled: _ogrenciler.isNotEmpty),
                    ]),
                ],
              ],
            );

  @override
  Widget build(BuildContext context) {
    final rows = _ogrenciler
        .where((o) => '${o.okulNo} ${o.adSoyad}'.toLowerCase().contains(_arama))
        .toList();
    final sinif = widget.oturum.siniflar
        .where((s) => s.sinifSubeId == _g?.sinifSubeId)
        .firstOrNull
        ?.sinif;
    return OdevTema(
      child: PopScope<void>(
        canPop: !_islem && !_ogrenciSecimModu && _taslak.isEmpty,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _cik();
        },
        child: OrtakSayfa(
          ustIslemler: [_digerMenu()],
          appBar: OdevBaslik(
            title: Row(
              children: [
                const Icon(Icons.assignment_turned_in_outlined, size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ödev Kontrolü',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Ders Uygulamaları${sinif == null ? '' : ' – $sinif'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          backgroundColor: _koyu
              ? _renkler.surface
              : Color.lerp(_renkler.surface, Colors.white, .6),
          body: _bekle
              ? const Center(child: CircularProgressIndicator())
              : _hata != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_hata!),
                      TextButton(
                        onPressed: _islem ? null : _yukle,
                        child: const Text('Yeniden dene'),
                      ),
                    ],
                  ),
                )
              : CustomScrollView(
                  key: const ValueKey('uygulama-icerik'),
                  controller: _kaydirma,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                      sliver: SliverList.list(
                        children: [
                          _uygulamaPanel(),
                          const SizedBox(height: 8),
                          Text('Öğrenciler (${_ogrenciler.length})',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          KeyedSubtree(
                            key: _aramaAlani,
                            child: _ogrenciPanel(),
                          ),
                          if (_ogrenciSecimModu) _ogrenciSecimCubugu(rows),
                          const SizedBox(height: 4),
                          if (_kid == null && _g!.aktif) ...[
                            OutlinedButton(
                              onPressed: _islem ? null : _yeniKontrol,
                              child: const Text('Not girişini başlat'),
                            ),
                            const SizedBox(height: 8),
                          ],
                          _tabloBasligi(),
                          if (rows.isEmpty)
                            _kart([
                              Text(
                                _ogrenciler.isEmpty
                                    ? 'Henüz öğrenci yok.'
                                    : 'Öğrenci bulunamadı.',
                              ),
                            ]),
                        ],
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      sliver: SliverList.builder(
                        itemCount: rows.length,
                        itemBuilder: (ctx, i) =>
                            _satir(rows[i], son: i == rows.length - 1),
                      ),
                    ),
                  ],
                ),
          bottomNavigationBar: OdevOrtakAltIslemler(
            sadeceKaydet: true,
            kompakt: true,
            tamGenislik: true,
            kaydet: _yaz && _taslak.isNotEmpty ? _kaydet : null,
          ),
        ),
      ),
    );
  }
}
