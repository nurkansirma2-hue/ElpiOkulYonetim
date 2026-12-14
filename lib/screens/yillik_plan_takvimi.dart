part of 'bireysel_yillik_planlarim_screen.dart';

Color _dersRengi(ColorScheme renk, int i) {
  final ton = [
    Colors.blue,
    Colors.teal,
    Colors.deepPurple,
    Colors.orange,
    Colors.indigo,
  ][i % 5];
  return i % 5 == 0
      ? renk.primary
      : renk.brightness == Brightness.dark
      ? ton.shade200
      : ton.shade800;
}

typedef _Satir = Map<String, Object?>;
typedef _Aralik = (DateTime, DateTime);
typedef _PlanAc =
    void Function(_YillikPlanDurumu, {DateTime? tarih, bool tumYil});

class _PlanTakvimi extends StatelessWidget {
  const _PlanTakvimi({
    required this.dersler,
    required this.ay,
    required this.ilk,
    required this.aySec,
    required this.dersSec,
    required this.ac,
  });
  final List<_YillikPlanDurumu> dersler;
  final DateTime? ay;
  final int ilk;
  final ValueChanged<DateTime> aySec;
  final ValueChanged<int> dersSec;
  final _PlanAc ac;
  static const _aylar = [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];
  String _ayAdi(DateTime d) => '${_aylar[d.month - 1]} ${d.year}';
  String _gun(DateTime d) => '${d.day} ${_aylar[d.month - 1].substring(0, 3)}';
  String _konu(_Satir r) {
    for (final k in [
      'Konu',
      'IcerikCercevesi',
      'Kazanim',
      'OgrenmeCiktisi',
      'OgrenmeBirimi',
      'Unite',
    ]) {
      final v = (r[k] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return 'Ayrıntı';
  }

  Future<void> _haftaAc(
    BuildContext context,
    _YillikPlanDurumu d,
    List<_Satir> satirlar,
    DateTime bas,
    Map<_Satir, _Aralik> tarihler,
  ) async {
    final secim = satirlar.length == 1
        ? satirlar.first
        : await showModalBottomSheet<_Satir>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (ctx) => ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  title: Text(
                    d.dersAdi,
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                ),
                for (final r in satirlar)
                  ListTile(
                    title: Text(_konu(r)),
                    subtitle: Text(
                      '${_gun(tarihler[r]!.$1)} – ${_gun(tarihler[r]!.$2)}',
                    ),
                    onTap: () => Navigator.pop(ctx, r),
                    trailing: const Icon(Icons.chevron_right),
                  ),
              ],
            ),
          );
    if (!context.mounted || secim == null) return;
    final tarih = tarihler[secim]!.$1;
    ac(d, tarih: tarih.isAfter(bas) ? tarih : bas);
  }

  @override
  Widget build(BuildContext context) {
    final bugun = DateTime.now();
    final simdi = DateTime.utc(bugun.year, bugun.month, bugun.day);
    final tarihler = <_Satir, _Aralik>{};
    final tarihsiz = <_YillikPlanDurumu>{};
    final aylar = <DateTime>{};
    for (final d in dersler) {
      for (final r in d.detaylar) {
        final a = BireyselYillikPlanIcerigi.gecerliTarihAraligi(r);
        if (a == null || a.$2.year - a.$1.year > 2) {
          tarihsiz.add(d);
          continue;
        }
        tarihler[r] = a;
        for (
          var m = DateTime.utc(a.$1.year, a.$1.month);
          !m.isAfter(a.$2);
          m = DateTime.utc(m.year, m.month + 1)
        ) {
          aylar.add(m);
        }
      }
    }
    final sirali = aylar.toList()..sort();
    final buAy = DateTime.utc(simdi.year, simdi.month);
    final secili = aylar.contains(ay)
        ? ay!
        : sirali.firstWhere(
            (m) => !m.isBefore(buAy),
            orElse: () => sirali.isEmpty ? buAy : sirali.last,
          );
    final sira = sirali.indexOf(secili);
    final son = DateTime.utc(secili.year, secili.month + 1, 0);
    final tema = Theme.of(context);
    final renk = tema.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sirali.isNotEmpty) ...[
          Card(
            margin: EdgeInsets.zero,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Önceki ay',
                  onPressed: sira > 0 ? () => aySec(sirali[sira - 1]) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: PopupMenuButton<DateTime>(
                    tooltip: 'Ay seç',
                    initialValue: secili,
                    onSelected: aySec,
                    itemBuilder: (_) => [
                      for (final m in sirali)
                        PopupMenuItem(value: m, child: Text(_ayAdi(m))),
                    ],
                    child: Center(
                      child: Text(
                        _ayAdi(secili),
                        style: tema.textTheme.titleMedium,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Sonraki ay',
                  onPressed: sira + 1 < sirali.length
                      ? () => aySec(sirali[sira + 1])
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (ctx, c) {
              final olcek = MediaQuery.textScalerOf(ctx).scale(13) / 13;
              final sol = (c.maxWidth * .21 * olcek).clamp(78.0, 110.0);
              final adet = ((c.maxWidth - sol) / (90 * olcek)).floor().clamp(
                1,
                dersler.length,
              );
              final sayfa = (ilk.clamp(0, dersler.length - 1) ~/ adet);
              final ilkDers = sayfa * adet;
              final sayfaSayisi = (dersler.length + adet - 1) ~/ adet;
              final gorunen = dersler.skip(ilkDers).take(adet).toList();
              void git(int i) {
                if (i >= 0 && i < sayfaSayisi) dersSec(i * adet);
              }

              Widget kutu(Widget child, {VoidCallback? tikla, Color? zemin}) =>
                  Material(
                    color: zemin ?? Colors.transparent,
                    child: InkWell(
                      onTap: tikla,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 64),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 10,
                        ),
                        child: child,
                      ),
                    ),
                  );
              final satirlar = <TableRow>[
                TableRow(
                  children: [
                    kutu(
                      Text('Hafta', style: tema.textTheme.labelLarge),
                      zemin: renk.surfaceContainer,
                    ),
                    for (final (i, d) in gorunen.indexed)
                      kutu(
                        Text(
                          '${d.sinifSeviyesi}. Sınıf\n${d.dersAdi.replaceAll(RegExp(r'\s+'), '\n')}',
                          style: tema.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0,
                          ),
                        ),
                        zemin: _dersRengi(
                          renk,
                          ilkDers + i,
                        ).withValues(alpha: .11),
                        tikla: () => ac(d, tumYil: true),
                      ),
                  ],
                ),
              ];
              for (
                var bas = secili.subtract(Duration(days: secili.weekday - 1));
                !bas.isAfter(son);
                bas = bas.add(const Duration(days: 7))
              ) {
                final bit = bas.add(const Duration(days: 6));
                final pazartesi = bas;
                final aktif = !simdi.isBefore(bas) && !simdi.isAfter(bit);
                final kayitlar = <_YillikPlanDurumu, List<_Satir>>{
                  for (final d in dersler)
                    d: [
                      for (final r in d.detaylar)
                        if (tarihler[r] case final a?)
                          if (!a.$1.isAfter(bit) && !a.$2.isBefore(bas)) r,
                    ],
                };
                final no = kayitlar.values
                    .expand((v) => v)
                    .map((r) => r['HaftaNo'])
                    .whereType<int>()
                    .where((n) => n > 0)
                    .toSet();
                final cuma = bas.add(const Duration(days: 4));
                final haftaSonu = kayitlar.values
                    .expand((v) => v)
                    .any((r) => tarihler[r]!.$2.isAfter(cuma));
                final sonGun = haftaSonu ? bit : cuma;
                final tarih = bas.month == sonGun.month
                    ? '${bas.day}–${_gun(sonGun)}'
                    : '${_gun(bas)} – ${_gun(sonGun)}';
                satirlar.add(
                  TableRow(
                    decoration: BoxDecoration(
                      color: aktif
                          ? renk.primaryContainer.withValues(alpha: .46)
                          : renk.surface,
                    ),
                    children: [
                      kutu(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (no.length == 1 || aktif)
                              Text(
                                no.length == 1
                                    ? '${no.single}. hafta'
                                    : 'Bu hafta',
                                style: tema.textTheme.labelLarge?.copyWith(
                                  color: aktif ? renk.primary : null,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            Text(tarih, style: tema.textTheme.bodySmall),
                          ],
                        ),
                        zemin: aktif
                            ? renk.primary.withValues(alpha: .09)
                            : renk.surfaceContainerLow,
                      ),
                      for (final d in gorunen)
                        Builder(
                          builder: (context) {
                            final liste = kayitlar[d]!;
                            final metin = liste.isEmpty
                                ? (d.planYuklu ? '—' : 'Plan yükle')
                                : _konu(liste.first);
                            return kutu(
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    metin,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: tema.textTheme.bodyMedium?.copyWith(
                                      letterSpacing: 0,
                                      fontSize: 12,
                                      color: d.planYuklu ? null : renk.primary,
                                    ),
                                  ),
                                  if (liste.length > 1)
                                    Text(
                                      '+${liste.length - 1} daha',
                                      style: tema.textTheme.labelMedium
                                          ?.copyWith(color: renk.primary),
                                    ),
                                ],
                              ),
                              tikla: liste.isNotEmpty
                                  ? () => _haftaAc(
                                      context,
                                      d,
                                      liste,
                                      pazartesi,
                                      tarihler,
                                    )
                                  : d.planYuklu
                                  ? null
                                  : () => ac(d),
                            );
                          },
                        ),
                    ],
                  ),
                );
              }
              var kayma = 0.0;
              return Card(
                clipBehavior: Clip.antiAlias,
                margin: EdgeInsets.zero,
                child: GestureDetector(
                  onHorizontalDragStart: (_) => kayma = 0,
                  onHorizontalDragUpdate: (v) => kayma += v.delta.dx,
                  onHorizontalDragEnd: (v) {
                    final hiz = v.primaryVelocity ?? 0;
                    if (kayma.abs() > 36 || hiz.abs() > 180) {
                      git(
                        sayfa - (kayma.abs() > 36 ? kayma : hiz).sign.toInt(),
                      );
                    }
                  },
                  child: Column(
                    children: [
                      Table(
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.intrinsicHeight,
                        columnWidths: {0: FixedColumnWidth(sol)},
                        border: TableBorder.all(
                          color: renk.outlineVariant,
                          width: .8,
                        ),
                        children: satirlar,
                      ),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Önceki dersler',
                            onPressed: sayfa > 0 ? () => git(sayfa - 1) : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Expanded(
                            child: Text(
                              '${ilkDers + 1}–${ilkDers + gorunen.length} / ${dersler.length} ders',
                              textAlign: TextAlign.center,
                              style: tema.textTheme.labelLarge,
                            ),
                          ),
                          if (sayfaSayisi > 1 &&
                              sayfaSayisi <= 5 &&
                              olcek < 1.4)
                            for (var i = 0; i < sayfaSayisi; i++)
                              Padding(
                                padding: const EdgeInsets.all(3),
                                child: CircleAvatar(
                                  radius: 4,
                                  backgroundColor: i == sayfa
                                      ? renk.primary
                                      : renk.outlineVariant,
                                ),
                              ),
                          IconButton(
                            tooltip: 'Sonraki dersler',
                            onPressed: sayfa + 1 < sayfaSayisi
                                ? () => git(sayfa + 1)
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ] else
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              dersler.any((d) => d.planYuklu)
                  ? 'Haftalara yerleştirilebilecek tarihli plan satırı yok.'
                  : 'Henüz plan yüklenmedi. Ders Listesi sekmesinden ders seçip plan yükleyebilirsiniz.',
            ),
          ),
        if (tarihsiz.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Takvime yerleştirilemeyen satırlar',
            style: tema.textTheme.titleSmall,
          ),
          for (final d in tarihsiz)
            ListTile(
              title: Text('${d.sinifSeviyesi}. Sınıf • ${d.dersAdi}'),
              subtitle: const Text('Tüm yıl tablosunda görüntüle'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => ac(d, tumYil: true),
            ),
        ],
      ],
    );
  }
}
