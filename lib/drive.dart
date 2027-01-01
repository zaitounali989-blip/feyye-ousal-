/// Siwe2a: wein sorna 3al tari2, shu l leffe l jeye, w emta mne7ke. Bala UI w bala GPS, la yenfa7as la7alo.
library;

import 'dart:math';

import 'settings.dart';
import 'trip.dart';
import 'voice.dart';

enum Turn { right, left, slightRight, slightLeft, uturn, roundabout, arrive }

/// Leffe: [at] ra2em l no2ta bel khat.
class Step {
  const Step(this.turn, this.at, {this.street = '', this.exit = 0});
  final Turn turn;
  final int at, exit;
  final String street;

  /// Asma2 l leffet 3and Valhalla. Li ma bi ghayyer shi (kammel, endmej...) mnesktou 3anno.
  static Turn? turnOf(int type) => switch (type) {
        4 || 5 || 6 => Turn.arrive,
        10 || 11 => Turn.right,
        14 || 15 => Turn.left,
        9 || 18 || 20 || 23 => Turn.slightRight,
        16 || 19 || 21 || 24 => Turn.slightLeft,
        12 || 13 => Turn.uturn,
        26 => Turn.roundabout,
        _ => null,
      };

  /// Men "maneuvers" taba3 l jaweb. [shift]: awwal no2ta la hal leg bel khat l kemel.
  static List<Step> parse(List<dynamic> maneuvers, int shift) => [
        for (final m in maneuvers.cast<Map<dynamic, dynamic>>())
          if (turnOf((m['type'] as num).toInt()) case final turn?)
            Step(turn, shift + (m['begin_shape_index'] as num).toInt(),
                exit: (m['roundabout_exit_count'] as num?)?.toInt() ?? 0,
                street: streetOf([for (final s in m['street_names'] as List? ?? const []) s as String])),
      ];

  /// "M51" aw "شارع 76" ma 7ada bya3refon.
  static String streetOf(List<String> names) =>
      names.where((n) => !RegExp(r'[0-9\u0660-\u0669]').hasMatch(n)).firstOrNull ?? '';

  String get text {
    final on = street.isEmpty ? '' : tr(' إلى $street', ' onto $street', ' sur $street');
    return switch (turn) {
      Turn.right => tr('انعطف يميناً', 'Turn right', 'Tournez à droite') + on,
      Turn.left => tr('انعطف يساراً', 'Turn left', 'Tournez à gauche') + on,
      Turn.slightRight => tr('خذ اليمين', 'Keep right', 'Serrez à droite') + on,
      Turn.slightLeft => tr('خذ اليسار', 'Keep left', 'Serrez à gauche') + on,
      Turn.uturn => tr('استدر إلى الخلف', 'Make a U-turn', 'Faites demi-tour'),
      Turn.roundabout => exit == 0
          ? tr('ادخل الدوّار', 'Enter the roundabout', 'Prenez le rond-point')
          : tr('عند الدوّار، المخرج $exit', 'At the roundabout, exit $exit', 'Au rond-point, sortie $exit') + on,
      Turn.arrive => tr('وجهتك', 'Your destination', 'Votre destination'),
    };
  }
}

/// 50, 100, 250, 1200: ma 7ada by2oul "ba3d 237 metr".
int roundMeters(double m) => m < 100 ? max(10, (m / 10).round() * 10) : m < 1000 ? (m / 50).round() * 50 : (m / 100).round() * 100;

String metersText(double m) {
  final r = roundMeters(m);
  return r < 1000 ? tr('$r م', '$r m', '$r m') : tr('${(r / 1000).toStringAsFixed(1)} كلم', '${(r / 1000).toStringAsFixed(1)} km', '${(r / 1000).toStringAsFixed(1)} km');
}

/// [meters] null: hala2.
String sayStep(Step s, double? meters) {
  if (settings.lang == AppLang.ar) return lebaneseStep(s, meters == null ? null : roundMeters(meters));
  if (s.turn == Turn.arrive) {
    return meters == null
        ? tr('', 'You have arrived', 'Vous êtes arrivé')
        : tr('', 'Your destination is in ${_far(meters)}', 'Votre destination est à ${_far(meters)}');
  }
  return meters == null ? s.text : tr('', 'In ${_far(meters)}, ${s.text}', 'Dans ${_far(meters)}, ${s.text}');
}

String _far(double m) {
  final r = roundMeters(m);
  return r < 1000 ? tr('', '$r meters', '$r mètres') : tr('', '${r / 1000} kilometers', '${r / 1000} kilomètres');
}

/// Shu sar ba3d kel mawke3 jdid.
typedef Progress = ({Spot at, double bearing, double off, Step? next, double toNext, double left, String? say, bool arrived});

class Drive {
  Drive(this.line, List<Step> steps, {this.seconds = 0})
      : steps = steps.isNotEmpty && steps.last.turn == Turn.arrive ? steps : [...steps, Step(Turn.arrive, line.length - 1)] {
    _at.add(0);
    for (var i = 1; i < line.length; i++) {
      _at.add(_at.last + metersBetween(line[i - 1][0], line[i - 1][1], line[i][0], line[i][1]));
    }
  }

  final List<List<double>> line;
  final List<Step> steps;
  final double seconds;

  /// B3d kel no2ta 3an l bdeye, bel metr.
  final _at = <double>[];
  double get length => _at.last;
  double _done = 0;
  double get done => _done;
  final _early = <int>{}, _now = <int>{};
  bool _started = false;

  /// L be2e men l khat, la nshuf iza fi 2ate3 eddemna.
  List<List<double>> get ahead {
    final i = _at.indexWhere((d) => d > _done);
    return line.sublist(i < 0 ? line.length - 2 : max(0, i - 1));
  }

  double secondsLeft(double left) => length == 0 ? 0 : seconds * left / length;

  Progress update(Spot me, {double speed = 0}) {
    // Mndawwer 2arib men wein kenna: l tari2 bi yerja3 yemro2 marrat 7ad nafso.
    var best = _near(me, from: _started ? _done - 60 : 0, to: _started ? _done + max(400, speed * 20) : length);
    if (best.off > 60 && _started) {
      final any = _near(me, from: 0, to: length);
      if (any.off < 30 && any.done >= _done - 60) best = any;
    }
    _started = true;
    if (best.off < 60) _done = max(_done - 60, best.done);
    final left = max(0.0, length - _done);
    final arrived = left < 30;

    var i = steps.indexWhere((s) => _at[s.at] > _done + 8);
    if (i < 0) i = steps.length - 1;
    final next = steps[i];
    final far = max(0.0, _at[next.at] - _done);
    String? say;
    if (best.off < 60) {
      if (arrived) {
        if (_now.add(steps.length - 1)) say = sayStep(steps.last, null);
      } else if (next.turn == Turn.arrive) {
        if (far < 250 && _early.add(i)) say = sayStep(next, far);
      } else if (far <= max(35, speed * 5)) {
        if (_now.add(i)) {
          say = sayStep(next, null);
          // Leffe lez2a bel leffe: mn2olon sawa.
          final then = i + 1 < steps.length ? steps[i + 1] : null;
          if (then != null && then.turn != Turn.arrive && _at[then.at] - _at[next.at] < 60) {
            _early.add(i + 1);
            _now.add(i + 1);
            say = '$say${tr('، وبعدا ', ', then ', ', puis ')}${sayStep(then, null)}';
          }
        }
      } else if (far <= max(250, speed * 20)) {
        if (_early.add(i)) say = sayStep(next, far);
      }
    }
    return (at: best.at, bearing: best.bearing, off: best.off, next: next, toNext: far, left: left, say: say, arrived: arrived);
  }

  ({Spot at, double off, double done, double bearing}) _near(Spot me, {required double from, required double to}) {
    var best = (at: me, off: double.infinity, done: _done, bearing: 0.0);
    final k = cos(me.lat * pi / 180);
    for (var i = 1; i < line.length; i++) {
      if (_at[i] < from || _at[i - 1] > to) continue;
      final a = line[i - 1], b = line[i];
      final bx = (b[1] - a[1]) * k, by = b[0] - a[0], px = (me.lng - a[1]) * k, py = me.lat - a[0];
      final l = bx * bx + by * by;
      if (l == 0) continue;
      final t = ((px * bx + py * by) / l).clamp(0.0, 1.0);
      final at = (lat: a[0] + by * t, lng: a[1] + (b[1] - a[1]) * t);
      final off = metersBetween(me.lat, me.lng, at.lat, at.lng);
      if (off < best.off) {
        best = (at: at, off: off, done: _at[i - 1] + (_at[i] - _at[i - 1]) * t, bearing: (atan2(bx, by) * 180 / pi + 360) % 360);
      }
    }
    return best;
  }
}

/// No2ta 2eddem [at] b [meters].
Spot forward(Spot at, double bearing, double meters) {
  final r = bearing * pi / 180;
  return (lat: at.lat + meters * cos(r) / 111195, lng: at.lng + meters * sin(r) / (111195 * cos(at.lat * pi / 180)));
}
