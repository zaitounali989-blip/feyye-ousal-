import 'package:flutter/material.dart';

import 'models.dart';
import 'settings.dart';
import 'theme.dart';

/// Zerr zghir fo2 l map: bayt, shoghol, tabligh.
class MapChip extends StatelessWidget {
  const MapChip({super.key, required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        elevation: 3,
        color: Sign.surface,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 16, 6),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                Icon(icon, size: 20, color: color ?? Sign.accent),
                Text(label,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Sign.text)),
              ]),
            ),
          ),
        ),
      );
}

/// Santur a7mar fete7: l tari2 ma2tou3a.
class ClosedNote extends StatelessWidget {
  const ClosedNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
            color: Sign.dark ? const Color(0xFF4A2629) : const Color(0xFFFCEBEA),
            borderRadius: BorderRadius.circular(14)),
        child: Row(spacing: 10, children: [
          CustomPaint(size: const Size.square(24), painter: MarkPainter(Mark.closed)),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    color: Sign.dark ? const Color(0xFFFFD5D1) : const Color(0xFF8E1B1B))),
          ),
        ]),
      );
}

enum Mark { closed, open, pending }

/// Nafs l rmouz 3al map w bel list.
class MarkPainter extends CustomPainter {
  MarkPainter(this.mark);
  final Mark mark;

  static void draw(Canvas canvas, double size, Mark mark) {
    final c = Offset(size / 2, size / 2);
    final r = size / 2;
    final white = Paint()..color = Colors.white;
    canvas.drawCircle(c, r, white);
    canvas.drawCircle(
        c,
        r * .86,
        Paint()
          ..color = switch (mark) {
            Mark.closed => Sign.red,
            Mark.open => Sign.green,
            Mark.pending => Sign.amber,
          });
    switch (mark) {
      case Mark.closed:
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: c, width: r * 1.12, height: r * .34), Radius.circular(r * .06)),
            white);
      case Mark.open:
        canvas.drawPath(
            Path()
              ..moveTo(c.dx - r * .42, c.dy + r * .02)
              ..lineTo(c.dx - r * .1, c.dy + r * .34)
              ..lineTo(c.dx + r * .44, c.dy - r * .3),
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = r * .22
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
      case Mark.pending:
        final ink = Paint()..color = Sign.ink;
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTRB(c.dx - r * .11, c.dy - r * .5, c.dx + r * .11, c.dy + r * .14),
                Radius.circular(r * .1)),
            ink);
        canvas.drawCircle(c + Offset(0, r * .42), r * .13, ink);
    }
  }

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size.shortestSide, mark);
  @override
  bool shouldRepaint(MarkPainter old) => old.mark != mark;
}

class RoadRow extends StatelessWidget {
  const RoadRow({super.key, required this.mark, required this.title, required this.subtitle, required this.onTap});
  final Mark mark;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(spacing: 14, children: [
            CustomPaint(size: Size.square(34), painter: MarkPainter(mark)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.4)),
                Text(subtitle, style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
              ]),
            ),
          ]),
        ),
      );
}

/// Ekhtiyar l sabab ba3d ma y7ott l dabbous 3al tari2.
class ReportPanel extends StatefulWidget {
  const ReportPanel({super.key, required this.onCancel, required this.onSend});
  final VoidCallback onCancel;
  final Future<void> Function(String reason) onSend;

  @override
  State<ReportPanel> createState() => _ReportPanelState();
}

class _ReportPanelState extends State<ReportPanel> {
  String? _reason;
  bool _sending = false;

  @override
  Widget build(BuildContext context) => Material(
        elevation: 12,
        color: Sign.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('حرّك الخريطة حتى تصير العلامة على الطريق', 'Move the map until the marker is on the road', "Déplacez la carte jusqu'à placer le repère sur la route"),
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.4)),
              SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final e in reasons.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _reason == e.key,
                    showCheckmark: false,
                    labelStyle: TextStyle(
                        fontFamily: 'Plex',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _reason == e.key ? Colors.white : Sign.text),
                    selectedColor: Sign.button,
                    backgroundColor: Sign.surface,
                    side: BorderSide(color: _reason == e.key ? Sign.button : Sign.muted),
                    onSelected: (_) => setState(() => _reason = e.key),
                  ),
              ]),
              SizedBox(height: 14),
              Row(spacing: 10, children: [
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Sign.red),
                    onPressed: _reason == null || _sending
                        ? null
                        : () async {
                            setState(() => _sending = true);
                            await widget.onSend(_reason!);
                            if (mounted) setState(() => _sending = false);
                          },
                    child: Text(_reason == null ? tr('اختر السبب', 'Choose a reason', 'Choisissez la raison') : tr('بلّغ', 'Report', 'Signaler')),
                  ),
                ),
                Expanded(child: OutlinedButton(onPressed: widget.onCancel, child: Text(tr('إلغاء', 'Cancel', 'Annuler')))),
              ]),
            ]),
          ),
        ),
      );
}

/// Ta7did l bayt aw l shoghol.
class SpotPanel extends StatelessWidget {
  SpotPanel(
      {super.key, required this.isHome, required this.busy, required this.onCancel, required this.onPlace});
  final bool isHome, busy;
  final VoidCallback onCancel, onPlace;

  @override
  Widget build(BuildContext context) => Material(
        elevation: 12,
        color: Sign.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(isHome ? tr('أين بيتك؟', 'Where is your home?', 'Où est votre maison ?') : tr('أين عملك؟', 'Where do you work?', 'Où travaillez-vous ?'),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.35)),
              Text(tr('ابحث عنه فوق، ثم حرّك الخريطة إذا لزم حتى تصير العلامة فوقه.', 'Search for it above, then move the map if needed until the marker is on it.', 'Cherchez en haut, puis déplacez la carte si besoin pour placer le repère dessus.'), style: TextStyle(fontSize: 16, height: 1.6)),
              SizedBox(height: 6),
              Text(
                  tr('يُحفظ المكانان على هاتفك فقط. كلمات البحث تُرسل إلى خدمة Photon، ولحساب الطريق نرسل موقعاً مقرّباً (نحو 100 متر) إلى خدمة OpenStreetMap الألمانية.', 'Both places are saved on your phone only. Search words go to the Photon service, and to work out the route we send a rounded location (about 100 m) to the German OpenStreetMap service.', 'Les deux lieux restent sur votre téléphone. Les mots cherchés vont au service Photon et, pour le trajet, une position arrondie (environ 100 m) va au service OpenStreetMap allemand.'),
                  style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
              SizedBox(height: 14),
              Row(spacing: 10, children: [
                Expanded(
                  flex: 2,
                  child: FilledButton(
                      onPressed: busy ? null : onPlace,
                      child: Text(busy
                          ? tr('جارٍ حساب الطريق', 'Working out the route', 'Calcul du trajet')
                          : isHome
                              ? tr('هذا بيتي', 'This is my home', 'Ma maison est ici')
                              : tr('هذا عملي', 'This is my work', 'Mon travail est ici'))),
                ),
                Expanded(child: OutlinedButton(onPressed: onCancel, child: Text(tr('إلغاء', 'Cancel', 'Annuler')))),
              ]),
            ]),
          ),
        ),
      );
}

/// Ekhtiyar men l directions: l wa2et, l masefe, w iza 3laya 2ate3.
class OptionRow extends StatelessWidget {
  const OptionRow({super.key, required this.title, required this.length, required this.state,
      required this.closed, required this.chosen, required this.onTap});
  final String title, length, state;
  final bool closed, chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: chosen,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(spacing: 14, children: [
              Icon(chosen ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: chosen ? Sign.accent : Sign.muted),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$title: $length', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.4)),
                  Text(state, style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
                ]),
              ),
              if (closed) CustomPaint(size: Size.square(30), painter: MarkPainter(Mark.closed)),
            ]),
          ),
        ),
      );
}

/// Ta7did l wijhe aw no2tet l inti2al.
class EndPanel extends StatelessWidget {
  const EndPanel(
      {super.key, required this.isStart, required this.busy, required this.onCancel, required this.onPlace});
  final bool isStart, busy;
  final VoidCallback onCancel;
  final ValueChanged<bool> onPlace;

  @override
  Widget build(BuildContext context) => Material(
        elevation: 12,
        color: Sign.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(isStart ? tr('من أين تنطلق؟', 'Where do you start?', "D'où partez-vous ?") : tr('إلى أين؟', 'Where to?', 'Où allez-vous ?'),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.35)),
              Text(tr('ابحث عن المكان فوق، أو حرّك الخريطة حتى تصير العلامة فوقه.', 'Search for the place above, or move the map until the marker is on it.', 'Cherchez le lieu en haut, ou déplacez la carte pour placer le repère dessus.'), style: TextStyle(fontSize: 16, height: 1.6)),
              SizedBox(height: 6),
              Text(
                  tr('لحساب الطريق نرسل نقطتي الانطلاق والوصول إلى خدمة OpenStreetMap الألمانية.', 'To work out the route we send your start and destination to the German OpenStreetMap service.', 'Pour calculer le trajet, le départ et la destination sont envoyés au service OpenStreetMap allemand.'),
                  style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
              SizedBox(height: 14),
              FilledButton(
                  onPressed: busy ? null : () => onPlace(!isStart),
                  child: Text(busy
                      ? tr('جارٍ حساب الطريق', 'Working out the route', 'Calcul du trajet')
                      : isStart
                          ? tr('أنطلق من هنا', 'Start here', 'Partir d’ici')
                          : tr('خذني من موقعي', 'Go from my location', 'Partir de ma position'))),
              SizedBox(height: 10),
              Row(spacing: 10, children: [
                if (!isStart)
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                        onPressed: busy ? null : () => onPlace(false),
                        child: Text(tr('من مكان آخر', 'From another place', "D'un autre lieu"))),
                  ),
                Expanded(child: OutlinedButton(onPressed: onCancel, child: Text(tr('إلغاء', 'Cancel', 'Annuler')))),
              ]),
            ]),
          ),
        ),
      );
}

/// Shakl l lista w l akhbar 3am te7mal.
class LoadingRows extends StatefulWidget {
  const LoadingRows({super.key});

  @override
  State<LoadingRows> createState() => _LoadingRowsState();
}

class _LoadingRowsState extends State<LoadingRows> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _pulse.stop() : _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Widget _bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: Sign.line, borderRadius: BorderRadius.circular(6)));

  @override
  Widget build(BuildContext context) => Semantics(
        label: tr('جارٍ تحميل الأخبار', 'Loading news', 'Chargement des infos'),
        child: FadeTransition(
          opacity: _pulse.drive(Tween(begin: 1, end: .45)),
          child: Column(children: [
            for (final w in const [150.0, 110.0, 170.0])
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(spacing: 14, children: [
                  Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: Sign.line, shape: BoxShape.circle)),
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [_bar(w, 14), _bar(w * .7, 11)]),
                ]),
              ),
          ]),
        ),
      );
}

/// L lawha btotla3 men ta7et.
class SlideUp extends StatelessWidget {
  const SlideUp({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 0 : 60, end: 0),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        builder: (_, y, child) => Transform.translate(offset: Offset(0, y), child: child),
        child: child,
      );
}
