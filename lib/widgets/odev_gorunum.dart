import 'ortak_ui.dart';
import 'package:flutter/material.dart';
import '../models/odev_kontrol.dart';
import 'modul_ust_bar.dart';

const odevMavi = Color(0xff0066ff);
const odevBaslikMavi = Color(0xff125f9c);
const odevCizgi = Color(0xffe7edf4);

class OdevTema extends StatelessWidget {
  const OdevTema({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => OrtakTema(child: child);
}

class OdevBaslik extends ModulUstBar {
  const OdevBaslik({super.key, super.title, super.actions, super.kompakt});
}

String odevDurumAdi(OdevKontrolDurumu d) => d.baslik;

Color odevDurumRengi(OdevKontrolDurumu d) => switch (d) {
  OdevKontrolDurumu.yapti => const Color(0xff14802a),
  OdevKontrolDurumu.kismen => const Color(0xff886500),
  OdevKontrolDurumu.yapmadi => const Color(0xffe43e52),
  _ => const Color(0xff48515c),
};
Color odevDurumZemini(OdevKontrolDurumu d) => switch (d) {
  OdevKontrolDurumu.yapti => const Color(0xffdef6df),
  OdevKontrolDurumu.kismen => const Color(0xfffff4cf),
  OdevKontrolDurumu.yapmadi => const Color(0xffffe5e8),
  _ => const Color(0xffeceef0),
};

class OdevFormSayfasi extends StatelessWidget {
  const OdevFormSayfasi({
    super.key,
    required this.title,
    required this.content,
    this.actions = const [],
    this.subtitle,
  });
  final Widget title, content;
  final String? subtitle;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    child: OdevTema(
      child: OrtakSayfa(
        appBar: OdevBaslik(
          title: subtitle == null
              ? title
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    Text(subtitle!, style: const TextStyle(fontSize: 12)),
                  ],
                ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: content,
          ),
        ),
        bottomNavigationBar: actions.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      for (var i = 0; i < actions.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: actions[i]),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    ),
  );
}

/// Ekran sırası; kayıtların kimliğini ve veritabanındaki sıra numarasını değiştirmez.
int odevKontrolTarihSirasi(OdevKontrol a, OdevKontrol b) {
  final tarih = b.kontrolTarihi.compareTo(a.kontrolTarihi);
  return tarih != 0 ? tarih : b.odevKontrolId.compareTo(a.odevKontrolId);
}

String odevKontrolEtiketi(OdevKontrol k) =>
    '${odevTarihYaz(k.kontrolTarihi)}${k.aciklama?.trim().isNotEmpty == true ? ' • ${k.aciklama!.trim()}' : ''}${k.aktif ? '' : ' • Pasif'}';

class OdevKontrolBilgisi extends StatelessWidget {
  const OdevKontrolBilgisi({super.key, required this.kontrol, this.onTap});
  final OdevKontrol? kontrol;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: InkWell(
      borderRadius: BorderRadius.circular(OrtakUi.radius),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            const Icon(Icons.calendar_month_outlined, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kontrol tarihi',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  Text(
                    kontrol == null
                        ? 'Kontrol seçin'
                        : odevTarihYaz(kontrol!.kontrolTarihi),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    kontrol?.aciklama?.trim().isNotEmpty == true
                        ? kontrol!.aciklama!
                        : 'Kontrol açıklaması yok.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (kontrol?.aktif == false) const Text('Pasif'),
                ],
              ),
            ),
            if (onTap != null) const Icon(Icons.expand_more),
          ],
        ),
      ),
    ),
  );
}

/// Ödev türleri aynı tablo yüzeyini kullanır; hücrelerin davranışı ekrana aittir.
class OdevTabloSatiri extends StatelessWidget {
  const OdevTabloSatiri({super.key, required this.child, this.baslik = false});
  final Widget child;
  final bool baslik;

  @override
  Widget build(BuildContext context) {
    final renk = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: baslik ? 8 : 4),
      decoration: BoxDecoration(
        color: baslik ? renk.surfaceContainer : renk.surfaceContainerLowest,
        border: Border.all(
          color: renk.primary.withValues(alpha: .25),
          width: .7,
        ),
        borderRadius: baslik
            ? const BorderRadius.vertical(top: Radius.circular(12))
            : null,
      ),
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: baslik ? FontWeight.w700 : FontWeight.normal,
        ),
        child: child,
      ),
    );
  }
}
