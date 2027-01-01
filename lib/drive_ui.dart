import 'package:flutter/material.dart';

import 'drive.dart';
import 'models.dart';
import 'settings.dart';
import 'theme.dart';

IconData turnIcon(Turn t) => switch (t) {
      Turn.right => Icons.turn_right,
      Turn.left => Icons.turn_left,
      Turn.slightRight => Icons.turn_slight_right,
      Turn.slightLeft => Icons.turn_slight_left,
      Turn.uturn => Icons.u_turn_left,
      Turn.roundabout => Icons.roundabout_right,
      Turn.arrive => Icons.flag,
    };

/// Fo2 l map: l leffe l jeye. Kbir, la yen2ara b nazra.
class TurnCard extends StatelessWidget {
  const TurnCard({super.key, required this.now, required this.rerouting});
  final Progress? now;
  final bool rerouting;

  @override
  Widget build(BuildContext context) {
    final step = now?.next;
    const white = Colors.white;
    return Material(
      elevation: 6,
      color: const Color(0xFF0F429A),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: rerouting || step == null
            ? Row(spacing: 16, children: [
                const SizedBox.square(dimension: 30, child: CircularProgressIndicator(strokeWidth: 3, color: white)),
                Expanded(
                    child: Text(
                        rerouting
                            ? tr('نحسب طريقاً جديدة', 'Finding a new route', 'Nouveau trajet en cours')
                            : tr('نحدد موقعك', 'Finding your location', 'Recherche de votre position'),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: white))),
              ])
            : Row(spacing: 16, children: [
                // L leffe yamin btodal yamin, 7atta bel 3arabe.
                Directionality(
                    textDirection: TextDirection.ltr, child: Icon(turnIcon(step.turn), size: 54, color: white)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(metersText(now!.toNext),
                        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.25, color: white)),
                    Text(step.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.4, color: white)),
                  ]),
                ),
              ]),
      ),
    );
  }
}

/// Ta7et: addeh ba2e, sawt, w enha2.
class DrivePanel extends StatelessWidget {
  const DrivePanel({super.key, required this.seconds, required this.meters, required this.mute, required this.onMute, required this.onEnd});
  final double seconds, meters;
  final bool mute;
  final VoidCallback onMute, onEnd;

  @override
  Widget build(BuildContext context) {
    final at = DateTime.now().add(Duration(seconds: seconds.round()));
    final clock = '${at.hour}:${at.minute.toString().padLeft(2, '0')}';
    return Material(
      elevation: 12,
      color: Sign.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 16, 14),
          child: Row(spacing: 10, children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(duration(seconds),
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.3, color: Sign.text)),
                Text('${metersText(meters)}$sep${tr('تصل $clock', 'arrive $clock', 'arrivée $clock')}',
                    style: TextStyle(fontSize: 15, height: 1.5, color: Sign.muted)),
              ]),
            ),
            IconButton.outlined(
                iconSize: 26,
                tooltip: mute ? tr('شغّل الصوت', 'Turn voice on', 'Activer la voix') : tr('أوقف الصوت', 'Mute', 'Couper la voix'),
                onPressed: onMute,
                icon: Icon(mute ? Icons.volume_off_outlined : Icons.volume_up_outlined)),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Sign.red, foregroundColor: Colors.white),
                onPressed: onEnd,
                child: Text(tr('إنهاء', 'End', 'Terminer'))),
          ]),
        ),
      ),
    );
  }
}
