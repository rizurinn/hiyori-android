import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Teru, Hiyori's own mascot: a *teru teru bōzu*, the cloth doll hung up to ask for a sunny day.
///
/// Drawn from the same shapes as the launcher icon, so there is no image to load. It swings once when
/// it appears and again when tapped, then rests: nothing keeps animating in the background.
class Teru extends StatefulWidget {
  const Teru({super.key, this.size = 96});

  /// Height; the doll is about two thirds as wide.
  final double size;

  @override
  State<Teru> createState() => _TeruState();
}

class _TeruState extends State<Teru> with SingleTickerProviderStateMixin {
  late final AnimationController _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
    value: 1,
  );
  bool _greeted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_greeted) {
      _greeted = true;
      _play();
    }
  }

  void _play() {
    if (MediaQuery.maybeDisableAnimationsOf(context) != true) {
      _swing.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: GestureDetector(
      onTap: _play,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.size * 0.62, widget.size),
          painter: _TeruPainter(_swing),
        ),
      ),
    ),
  );
}

class _TeruPainter extends CustomPainter {
  _TeruPainter(this.swing) : super(repaint: swing);

  final Animation<double> swing;

  static const Color _green = Color(0xFF12694F);
  static const Color _ink = Color(0xFF24352E);

  static final Path _cloth = Path()
    ..moveTo(46, 58)
    ..cubicTo(44, 68, 38, 76, 33, 83)
    ..relativeQuadraticBezierTo(5.2, 4.5, 10.5, 0)
    ..relativeQuadraticBezierTo(5.2, 4.5, 10.5, 0)
    ..relativeQuadraticBezierTo(5.2, 4.5, 10.5, 0)
    ..relativeQuadraticBezierTo(5.2, 4.5, 10.5, 0)
    ..cubicTo(70, 76, 64, 68, 62, 58)
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(54, 44), radius: 18));

  static final Path _face = Path()
    ..moveTo(44.5, 45)
    ..relativeQuadraticBezierTo(2.5, -3, 5, 0)
    ..moveTo(58.5, 45)
    ..relativeQuadraticBezierTo(2.5, -3, 5, 0)
    ..moveTo(51.5, 49.5)
    ..relativeQuadraticBezierTo(2.5, 2.6, 5, 0);

  static final Path _play = Path()
    ..moveTo(50.5, 67)
    ..lineTo(60.5, 72.5)
    ..lineTo(50.5, 78)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    // The icon's 108-unit grid, cropped to the doll and its string.
    canvas
      ..scale(size.height / 82)
      ..translate(-54 + size.width / (size.height / 82) / 2, -6);
    final double t = swing.value;
    canvas
      ..translate(54, 6)
      ..rotate(math.sin(t * math.pi * 5) * 0.16 * (1 - t))
      ..translate(-54, -6);
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(
        const Offset(54, 6),
        const Offset(54, 28),
        line
          ..color = _green
          ..strokeWidth = 1.8,
      )
      ..drawPath(
        _cloth.shift(const Offset(0, 1.2)),
        Paint()..color = const Color(0x22000000),
      )
      ..drawPath(_cloth, Paint()..color = Colors.white)
      ..drawRRect(
        RRect.fromLTRBR(41.5, 57, 66.5, 63, const Radius.circular(3)),
        Paint()..color = _green,
      )
      ..drawPath(_play, Paint()..color = _green)
      ..drawPath(
        _face,
        line
          ..color = _ink
          ..strokeWidth = 2,
      );
    final Paint cheek = Paint()..color = const Color(0xFFF7A8A0);
    canvas
      ..drawCircle(const Offset(43, 49.6), 2.2, cheek)
      ..drawCircle(const Offset(65, 49.6), 2.2, cheek);
  }

  @override
  bool shouldRepaint(_TeruPainter old) => old.swing != swing;
}

/// The weather over the home page: morning, day, evening or night, by the clock of the phone.
/// The dark theme always gets the night, so it never glares.
enum HiyoriSky {
  morning(
    Color(0xFFFFE2B4),
    Color(0xFFD3EDF3),
    Color(0xFF3A2A12),
    'Selamat pagi',
  ),
  day(Color(0xFFB5DFF6), Color(0xFFE2F4EA), Color(0xFF15323C), 'Selamat siang'),
  evening(
    Color(0xFFFFC48A),
    Color(0xFFF9D3C4),
    Color(0xFF45200F),
    'Selamat sore',
  ),
  night(
    Color(0xFF1C2B47),
    Color(0xFF23423F),
    Color(0xFFF3F6EE),
    'Selamat malam',
  );

  const HiyoriSky(this.top, this.bottom, this.ink, this.greeting);

  final Color top;
  final Color bottom;
  final Color ink;
  final String greeting;

  static HiyoriSky at(DateTime time) => switch (time.hour) {
    >= 4 && < 11 => HiyoriSky.morning,
    >= 11 && < 15 => HiyoriSky.day,
    >= 15 && < 18 => HiyoriSky.evening,
    _ => HiyoriSky.night,
  };
}

/// Paints [sky] with a sun or a moon and a few clouds or stars.
class HiyoriSkyPainter extends CustomPainter {
  const HiyoriSkyPainter(this.sky);

  final HiyoriSky sky;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = Offset.zero & size;
    canvas.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[sky.top, sky.bottom],
        ).createShader(box),
    );
    final Paint light = Paint()..color = const Color(0xFFFFC94D);
    if (sky == HiyoriSky.night) {
      final Paint star = Paint()..color = const Color(0xAAFFFFFF);
      for (final (double x, double y, double r)
          in const <(double, double, double)>[
            (0.08, 0.22, 1.2),
            (0.2, 0.62, 0.9),
            (0.33, 0.16, 1.4),
            (0.47, 0.4, 0.9), //
            (0.58, 0.14, 1.1),
            (0.68, 0.55, 1.3),
            (0.94, 0.24, 1),
            (0.9, 0.7, 0.9), //
          ]) {
        canvas.drawCircle(Offset(size.width * x, size.height * y), r, star);
      }
      light.color = const Color(0xFFFFE9B0);
    } else {
      final Offset sun = Offset(size.width - 48, math.min(size.height * 0.5, 104));
      canvas.drawCircle(sun, 44, Paint()..color = const Color(0x40FFC94D));
      canvas.drawCircle(sun, 28, light);
      final Paint cloud = Paint()..color = const Color(0x99FFFFFF);
      void puff(double x, double y, double s) {
        canvas
          ..drawCircle(Offset(x, y), 13 * s, cloud)
          ..drawCircle(Offset(x + 16 * s, y - 6 * s), 16 * s, cloud)
          ..drawCircle(Offset(x + 34 * s, y), 12 * s, cloud);
      }

      puff(size.width * 0.42, size.height * 0.98, 1.3);
      puff(-6, size.height * 1.02, 1.1);
      return;
    }
    // A crescent: the full disc minus a shifted one, so no sky colour has to be guessed.
    final Offset moon = Offset(size.width - 44, math.min(size.height * 0.5, 100));
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: moon, radius: 20)),
        Path()..addOval(
          Rect.fromCircle(center: moon.translate(-9, -5), radius: 17),
        ),
      ),
      light,
    );
  }

  @override
  bool shouldRepaint(HiyoriSkyPainter old) => old.sky != sky;
}
