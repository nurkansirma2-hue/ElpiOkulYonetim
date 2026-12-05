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
  OdevKontrolDurumu.gelmedi || OdevKontrolDurumu.mazeretli => const Color(0xff7842ce),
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
  const OdevKontrolBilgisi({
    super.key,
    required this.kontrol,
    this.onTap,
    this.azamiPuan = 10,
  });
  final OdevKontrol? kontrol;
  final VoidCallback? onTap;
  final int azamiPuan;

  @override
  Widget build(BuildContext context) {
    final renk = Theme.of(context).colorScheme;
    return Material(
      color: renk.primaryContainer.withValues(alpha: .35),
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        size: 15,
                        color: renk.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Kontrol tarihi: ',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(fontSize: 10),
                      ),
                      Text(
                        kontrol == null
                            ? 'Kontrol seçin'
                            : '${kontrol!.kontrolTarihi.day.toString().padLeft(2, '0')}.${kontrol!.kontrolTarihi.month.toString().padLeft(2, '0')}.${kontrol!.kontrolTarihi.year}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.workspace_premium_outlined,
                        size: 15,
                        color: renk.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Toplam Puan: $azamiPuan',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                  if (kontrol?.aktif == false) const Text('Pasif'),
                ],
              ),
              if (kontrol?.aciklama?.trim().isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: OrtakBaslik(
                    kontrol!.aciklama!,
                    maxLines: 2,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(fontSize: 10),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Referanstaki seçim satırı ve ince kontrol şeridi aynı kompakt kabı paylaşır.
class OdevDegerlendirmeKarti extends StatelessWidget {
  const OdevDegerlendirmeKarti({
    super.key,
    required this.baslik,
    required this.kontrol,
  });
  final Widget baslik, kontrol;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: .25), width: .7),
      boxShadow: [BoxShadow(color: Theme.of(context).colorScheme.primary.withValues(alpha: .06),
        blurRadius: 3, offset: const Offset(0, 2))],
    ),
    padding: const EdgeInsets.all(8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [baslik, const SizedBox(height: 6), kontrol]),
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
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: baslik ? 5 : 2),
      decoration: BoxDecoration(
        color: baslik ? renk.surfaceContainer : renk.surfaceContainerLowest,
        border: baslik ? Border.all(color: renk.primary.withValues(alpha: .25), width: .7)
          : Border(left: BorderSide(color: renk.primary.withValues(alpha: .25), width: .7),
              right: BorderSide(color: renk.primary.withValues(alpha: .25), width: .7),
              bottom: BorderSide(color: renk.primary.withValues(alpha: .25), width: .7)),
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
