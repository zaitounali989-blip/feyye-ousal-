import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

/// Lawhet tari2: lawn wa7ad w khat abyad men jouwwa.
class RoadSign extends StatelessWidget {
  const RoadSign({super.key, required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(color: Color(0x40102030), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 6, 14, 12),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white, width: 2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: child,
        ),
      );
}

enum Mark { closed, open, pending }

/// Nafs l rmouz 3al map w bel list.
class MarkPainter extends CustomPainter {
  const MarkPainter(this.mark);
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
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(spacing: 14, children: [
            CustomPaint(size: const Size.square(34), painter: MarkPainter(mark)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.4)),
                Text(subtitle, style: const TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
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
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('حرّك الخريطة حتى تصير العلامة على الطريق',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.4)),
              const SizedBox(height: 14),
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
                        color: _reason == e.key ? Colors.white : Sign.ink),
                    selectedColor: Sign.blue,
                    backgroundColor: Colors.white,
                    side: BorderSide(color: _reason == e.key ? Sign.blue : const Color(0xFFB9C2CB)),
                    onSelected: (_) => setState(() => _reason = e.key),
                  ),
              ]),
              const SizedBox(height: 14),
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
                    child: Text(_reason == null ? 'اختر السبب' : 'بلّغ'),
                  ),
                ),
                Expanded(child: OutlinedButton(onPressed: widget.onCancel, child: const Text('إلغاء'))),
              ]),
            ]),
          ),
        ),
      );
}

/// Ta7did l bayt aw l shoghol.
class SpotPanel extends StatelessWidget {
  const SpotPanel(
      {super.key, required this.isHome, required this.busy, required this.onCancel, required this.onPlace});
  final bool isHome, busy;
  final VoidCallback onCancel, onPlace;

  @override
  Widget build(BuildContext context) => Material(
        elevation: 12,
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(isHome ? 'أين بيتك؟' : 'أين عملك؟',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.35)),
              const Text('ابحث عنه فوق، ثم حرّك الخريطة إذا لزم حتى تصير العلامة فوقه.', style: TextStyle(fontSize: 16, height: 1.6)),
              const SizedBox(height: 6),
              const Text(
                  'يُحفظ المكانان على هاتفك فقط. كلمات البحث تُرسل إلى خدمة Photon، ولحساب الطريق نرسل موقعاً مقرّباً (نحو 100 متر) إلى خدمة OpenStreetMap الألمانية.',
                  style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
              const SizedBox(height: 14),
              Row(spacing: 10, children: [
                Expanded(
                  flex: 2,
                  child: FilledButton(
                      onPressed: busy ? null : onPlace,
                      child: Text(busy
                          ? 'جارٍ حساب الطريق'
                          : isHome
                              ? 'هذا بيتي'
                              : 'هذا عملي')),
                ),
                Expanded(child: OutlinedButton(onPressed: onCancel, child: const Text('إلغاء'))),
              ]),
            ]),
          ),
        ),
      );
}
