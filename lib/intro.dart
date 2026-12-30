import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import 'settings.dart';
import 'theme.dart';
import 'update.dart';
import 'widgets.dart';

/// Awwal fat7a: shu bya3mol l app, l maw2e3, w l tari2.
class IntroPage extends StatefulWidget {
  const IntroPage({super.key});

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> {
  final _pages = PageController();
  int _at = 0;
  bool _asking = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() => _pages.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOut);

  Future<void> _askLocation() async {
    if (_asking) return;
    settings.noLocation = false;
    setState(() => _asking = true);
    try {
      if (await Geolocator.checkPermission() == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
    } catch (e) {
      debugPrint('intro location: $e');
    }
    if (!mounted) return;
    setState(() => _asking = false);
    _next();
  }

  @override
  Widget build(BuildContext context) {
    final last = _at == 2;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (Sign.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextButton(
                      onPressed: settings.finishIntro,
                      child: Text(tr('تخطّي', 'Skip', 'Passer'),
                          style: TextStyle(fontSize: 16, color: Sign.muted))),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _at = i),
                  children: [
                    _page(
                      IntroArt.detour,
                      tr('اعرف المقطوع قبل أن تنطلق', 'Know what is closed before you go', 'Sachez ce qui est coupé avant de partir'),
                      tr('نجمع أخبار الطرقات المقطوعة في لبنان ونضعها على الخريطة. إذا كانت طريقك مقطوعة، نعطيك طريقاً غيرها.',
                          'We gather news of closed roads in Lebanon and put them on the map. If your road is closed, we give you another one.',
                          'Nous réunissons les infos sur les routes coupées au Liban et les plaçons sur la carte. Si votre route est coupée, nous en proposons une autre.'),
                      SegmentedButton<AppLang>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: AppLang.ar, label: Text('العربية')),
                          ButtonSegment(value: AppLang.en, label: Text('English')),
                          ButtonSegment(value: AppLang.fr, label: Text('Français')),
                        ],
                        selected: {settings.lang},
                        onSelectionChanged: (v) => settings.setLang(v.first),
                      ),
                    ),
                    _page(
                      IntroArt.location,
                      tr('من أين تنطلق؟', 'Where do you start from?', "D'où partez-vous ?"),
                      tr('لتفتح الخريطة عند مكانك مباشرة، ولنحسب الطريق من عندك عندما تطلبها.',
                          'So the map opens right where you are, and we can work out a route from there when you ask.',
                          "Pour que la carte s'ouvre là où vous êtes, et calculer un trajet depuis là quand vous le demandez."),
                    ),
                    _page(
                      IntroArt.trip,
                      tr('طريقك كل يوم', 'Your daily road', 'Votre trajet quotidien'),
                      tr('اختر من أين وإلى أين: البيت، العمل، الجامعة أو أي عنوان. وكلما فتحت التطبيق نخبرك إن كان على طريقك قطع.',
                          'Choose from and to: home, work, university or any address. Each time you open the app, we tell you if there is a closure on your way.',
                          "Choisissez le départ et l'arrivée : maison, travail, université ou toute adresse. À chaque ouverture, nous signalons les coupures sur votre route."),
                    ),
                  ],
                ),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
                for (var i = 0; i < 3; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == _at ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                        color: i == _at ? Sign.accent : Sign.muted.withValues(alpha: .4),
                        borderRadius: BorderRadius.circular(4)),
                  ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                  FilledButton(
                    onPressed: switch (_at) {
                      0 => _next,
                      1 => _asking ? null : _askLocation,
                      _ => () => settings.finishIntro(trip: true),
                    },
                    child: Text(switch (_at) {
                      0 => tr('التالي', 'Next', 'Suivant'),
                      // Apple (5.1.1): abel so2el l iPhone, l zerr "Continue" bas, bala "Not now".
                      1 when isIPhone => tr('متابعة', 'Continue', 'Continuer'),
                      1 => tr('اسمح بالموقع', 'Allow location', 'Autoriser la position'),
                      _ => tr('حدّد طريقك', 'Set your route', 'Définir votre trajet'),
                    }),
                  ),
                  // Byeb2a l matra7 ma7jouz la ma yenatto l zrar.
                  Visibility(
                    visible: _at > (isIPhone ? 1 : 0),
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: OutlinedButton(
                        onPressed: last
                            ? settings.finishIntro
                            : () {
                                settings.noLocation = true;
                                _next();
                              },
                        child: Text(last
                            ? tr('لاحقاً', 'Later', 'Plus tard')
                            : tr('ليس الآن', 'Not now', 'Pas maintenant'))),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
      ),
    );
  }

  Widget _page(IntroArt art, String title, String text, [Widget? more]) => LayoutBuilder(
        builder: (_, box) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              ExcludeSemantics(
                  child: CustomPaint(size: const Size(260, 200), painter: IntroPainter(art, Sign.dark))),
              const SizedBox(height: 28),
              Text(title,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.35, color: Sign.text)),
              const SizedBox(height: 10),
              Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, height: 1.65, color: Sign.muted)),
              if (more != null) ...[const SizedBox(height: 22), more],
            ]),
          ),
        ),
      );
}

enum IntroArt { detour, location, trip }

/// Rasmet b nafs loghet l app: tari2 rmediye, khat azra2, w l 3aleme l 7amra.
class IntroPainter extends CustomPainter {
  IntroPainter(this.art, this.dark);
  final IntroArt art;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    final road = dark ? const Color(0xFF3B4752) : const Color(0xFFD3D9DD);
    final route = dark ? const Color(0xFF6FA5EA) : Sign.blue;
    void icon(Offset c, IconData i) {
      canvas.drawCircle(c, 26, Paint()..color = Sign.blue);
      canvas.drawCircle(c, 22, Paint()..color = Colors.white);
      final g = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
              text: String.fromCharCode(i.codePoint),
              style: TextStyle(fontFamily: i.fontFamily, fontSize: 28, color: Sign.blue)))
        ..layout();
      g.paint(canvas, c - Offset(g.width / 2, g.height / 2));
    }

    void mark(Offset c, double s) {
      canvas.save();
      canvas.translate(c.dx - s / 2, c.dy - s / 2);
      MarkPainter.draw(canvas, s, Mark.closed);
      canvas.restore();
    }

    switch (art) {
      case IntroArt.detour:
        canvas.drawLine(const Offset(130, 188), const Offset(130, 12), line(road, 26));
        canvas.drawPath(
            Path()
              ..moveTo(130, 188)
              ..cubicTo(130, 150, 224, 160, 224, 100)
              ..cubicTo(224, 40, 130, 50, 130, 12),
            line(route, 10));
        mark(const Offset(130, 100), 84);
      case IntroArt.location:
        canvas.drawLine(const Offset(14, 60), const Offset(246, 140), line(road, 22));
        canvas.drawLine(const Offset(80, 190), const Offset(180, 10), line(road, 22));
        const c = Offset(130, 100);
        canvas.drawCircle(c, 58, Paint()..color = const Color(0x330B84FF));
        canvas.drawCircle(c, 26, Paint()..color = Colors.white);
        canvas.drawCircle(c, 19, Paint()..color = const Color(0xFF0B84FF));
      case IntroArt.trip:
        canvas.drawPath(
            Path()
              ..moveTo(36, 160)
              ..cubicTo(100, 160, 60, 60, 130, 60)
              ..cubicTo(190, 60, 160, 40, 224, 40),
            line(route, 10));
        icon(const Offset(36, 160), Icons.home);
        icon(const Offset(224, 40), Icons.work);
        mark(const Offset(108, 70), 46);
    }
  }

  @override
  bool shouldRepaint(IntroPainter old) => old.art != art || old.dark != dark;
}
