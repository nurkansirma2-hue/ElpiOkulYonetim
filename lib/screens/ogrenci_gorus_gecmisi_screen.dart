import 'package:flutter/material.dart';
import '../services/bireysel_rehberlik_service.dart';
import '../widgets/modul_ust_bar.dart';

class OgrenciGorusGecmisiScreen extends StatefulWidget {
  const OgrenciGorusGecmisiScreen({
    super.key,
    required this.ogrenciler,
    required this.getir,
    required this.hassasOnay,
    this.ogrenciId,
    this.toplantiId,
  });

  final List<Map<String, Object?>> ogrenciler;
  final Future<List<OgrenciGorusu>> Function(int) getir;
  final bool hassasOnay;
  final int? ogrenciId, toplantiId;

  @override
  State<OgrenciGorusGecmisiScreen> createState() => _GecmisState();
}

class _GecmisState extends State<OgrenciGorusGecmisiScreen>
    with WidgetsBindingObserver {
  int? _id;
  Future<List<OgrenciGorusu>>? _sonuc;
  bool _kilitli = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _id = widget.ogrenciId;
    if (_id != null) _sonuc = widget.getir(_id!);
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
    if (id == null) return;
    setState(() {
      _id = id;
      _sonuc = widget.getir(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_kilitli) return const SizedBox.shrink();
    final ogrenciler = {
      for (final o in widget.ogrenciler)
        o['OgrenciId'] as int: "${o['OkulNo']} • ${o['Ad']} ${o['Soyad']}",
    };
    return Scaffold(
      appBar: const ModulUstBar(
        kompakt: true,
        title: Text('Öğrenci görüş geçmişi'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                onChanged: _sec,
              ),
              if (!widget.hassasOnay)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Hassas toplantılar gizli.'),
                ),
              Expanded(
                child: _id == null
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
                          final liste = snapshot.requireData;
                          if (liste.isEmpty) {
                            return const Center(
                              child: Text('Kayıtlı öğrenci görüşü bulunamadı.'),
                            );
                          }
                          return ListView.builder(
                            key: ValueKey(_id),
                            itemCount: liste.length,
                            itemBuilder: (context, i) {
                              final g = liste[i];
                              final tema = Theme.of(context);
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (i == 0 ||
                                      liste[i - 1].toplantiId !=
                                          g.toplantiId) ...[
                                    const SizedBox(height: 20),
                                    Text(
                                      g.baslik,
                                      style: tema.textTheme.titleMedium,
                                    ),
                                    Text(
                                      [
                                        if (g.toplantiId == widget.toplantiId)
                                          'Bu toplantı',
                                        g.yil,
                                        g.sinif,
                                        if (g.tarih.isNotEmpty) g.tarih,
                                      ].join(' • '),
                                      style: tema.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            [g.ders, g.ogretmen]
                                                .where((v) => v.isNotEmpty)
                                                .join(' • '),
                                            style: tema.textTheme.titleSmall
                                                ?.copyWith(
                                                  color:
                                                      tema.colorScheme.primary,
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
