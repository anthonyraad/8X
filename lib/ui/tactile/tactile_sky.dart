import 'dart:math';

import 'package:flutter/material.dart';

import '../visual_theme.dart';

/// One playmat's Tactile restyle: flat cel bands over the original sky,
/// outlined clouds with hard shadows, its extras and a readability scrim.
class TactileSkyStyle {
  const TactileSkyStyle({
    required this.name,
    required this.bands,
    required this.ink,
    required this.scrim,
    required this.cloud,
    required this.shade,
    required this.clouds,
    this.sun = false,
    this.stars = false,
    this.tower = false,
    this.streaks = false,
    this.glitch = false,
    this.cloud2,
    this.shade2,
  });

  final String name;
  final List<Color> bands;
  final Color ink;
  final Color scrim;
  final Color cloud;
  final Color shade;

  /// Clouds as (x, y, scale) in a 390 x 844 design frame.
  final List<(double, double, double)> clouds;
  final bool sun, stars, tower, streaks, glitch;
  final Color? cloud2, shade2;
}

/// Styles for playmat1.webp .. playmat6.webp, in order (working names from the design page).
const List<TactileSkyStyle> kTactileSkies = [
  TactileSkyStyle(
    name: 'Daybreak',
    bands: [Color(0xFF8CC0FF), Color(0xFFA3CDFF), Color(0xFFBCDBFF), Color(0xFFD3E7FF)],
    ink: Color(0xFF26407F),
    scrim: Color(0xFF1C3078),
    cloud: Color(0xFFFFF1CF),
    shade: Color(0xFFF0CC96),
    clouds: [(40, 640, 2.3), (300, 700, 2.5), (90, 150, .8), (330, 230, .9), (330, 470, 1.5), (40, 420, 1.3), (200, 800, 3.0), (250, 100, 1.2)],
  ),
  TactileSkyStyle(
    name: 'Sunset',
    bands: [Color(0xFFB26A9C), Color(0xFFC9788F), Color(0xFFE58A82), Color(0xFFFFA574)],
    ink: Color(0xFF4B2556),
    scrim: Color(0xFF3A1846),
    cloud: Color(0xFF8B4F87),
    shade: Color(0xFF6A3A78),
    sun: true,
    clouds: [(60, 130, 1.4), (320, 220, 1.1), (110, 560, 1.9), (300, 690, 2.3), (40, 420, 1.5), (330, 500, 1.7), (200, 800, 3.0), (220, 80, 1.2)],
  ),
  TactileSkyStyle(
    name: 'Open Sky',
    bands: [Color(0xFF00A2F2), Color(0xFF12B0F7), Color(0xFF32BEFA), Color(0xFF58CBFB)],
    ink: Color(0xFF0B4C86),
    scrim: Color(0xFF063C78),
    cloud: Color(0xFFE9F8FF),
    shade: Color(0xFF9FDAF6),
    streaks: true,
    clouds: [(70, 600, 2.2), (330, 690, 2.4), (200, 150, 1.0), (330, 310, .9), (60, 300, .8), (40, 470, 1.5), (320, 520, 1.6), (200, 800, 3.0), (130, 60, 1.1)],
  ),
  TactileSkyStyle(
    name: 'Cotton Candy',
    bands: [Color(0xFFE2B1D6), Color(0xFFE8BFDF), Color(0xFFEECBE6), Color(0xFFF3D8EC)],
    ink: Color(0xFF5A2C66),
    scrim: Color(0xFF5C2864),
    cloud: Color(0xFFF7F2F6),
    shade: Color(0xFFD9C8DE),
    stars: true,
    clouds: [(60, 610, 2.2), (320, 680, 2.4), (110, 170, 1.0), (320, 260, .9), (40, 500, 1.5), (330, 560, 1.6), (200, 800, 3.0), (300, 80, 1.1)],
  ),
  TactileSkyStyle(
    name: 'Lavender Haze',
    bands: [Color(0xFF7F86EE), Color(0xFF8F8CF1), Color(0xFFA092F3), Color(0xFFB09DF5)],
    ink: Color(0xFF2E2A82),
    scrim: Color(0xFF282278),
    cloud: Color(0xFFF0EEFF),
    shade: Color(0xFFC4C0F6),
    tower: true,
    clouds: [(50, 640, 2.0), (340, 700, 2.2), (80, 330, .8), (330, 430, .9), (40, 500, 1.4), (320, 560, 1.6), (200, 800, 3.0), (330, 80, 1.2)],
  ),
  TactileSkyStyle(
    name: 'Glitch Neon',
    bands: [Color(0xFF2E8FA3), Color(0xFF3B9DB0), Color(0xFF4EA9BB), Color(0xFF68B6C6)],
    ink: Color(0xFF3A1450),
    scrim: Color(0xFF2A0A46),
    cloud: Color(0xFFFF63AA),
    shade: Color(0xFFC23C9C),
    glitch: true,
    cloud2: Color(0xFF5B4FA8),
    shade2: Color(0xFF3B2F86),
    clouds: [(70, 150, 1.5), (320, 260, 1.2), (120, 590, 2.0), (310, 690, 2.2), (40, 480, 1.6), (330, 520, 1.6), (200, 800, 3.0), (300, 70, 1.3), (80, 60, 1.3)],
  ),
];

TactileSkyStyle tactileSkyForPlaymat(String asset) {
  var i = GameVisuals.playmats.indexOf(asset);
  if (i < 0) i = GameVisuals.playmatRecolors.indexOf(asset);
  return kTactileSkies[(i < 0 ? 0 : i) % kTactileSkies.length];
}

/// Drawn over a playmat image when the Tactile theme is on. It lives inside the
/// playmat's AnimatedSwitcher child, so it cross-fades with the playmat (900 ms).
class TactileSkyOverlay extends StatefulWidget {
  const TactileSkyOverlay({super.key, required this.playmatAsset});
  final String playmatAsset;

  @override
  State<TactileSkyOverlay> createState() => _TactileSkyOverlayState();
}

class _TactileSkyOverlayState extends State<TactileSkyOverlay> with SingleTickerProviderStateMixin {
  // Temporary: show the playmat art only. The readability scrim stays.
  static const _hidePlaymatArt = true;

  // One slow loop drives every ambient layer (clouds bob/drift, sun breathes,
  // stars twinkle). Only transforms and a tiny painter move.
  AnimationController? _loop;

  AnimationController _ensureLoop() => _loop ??=
      AnimationController(vsync: this, duration: const Duration(seconds: 14));

  @override
  void initState() {
    super.initState();
    if (GameVisuals.ambientMotion && !_hidePlaymatArt) _ensureLoop().repeat();
  }

  @override
  void dispose() {
    _loop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = tactileSkyForPlaymat(widget.playmatAsset);
    return IgnorePointer(
      child: Stack(fit: StackFit.expand, children: [
        if (!_hidePlaymatArt) ...[
          // Flat cel bands over the original sky keep its colours but flatten it.
          RepaintBoundary(child: CustomPaint(painter: _BandsPainter(style))),
          // Ambient extras (sun, stars, streaks, scanlines).
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _ensureLoop(),
              builder: (context, _) => CustomPaint(painter: _ExtrasPainter(style, _loop!.value)),
            ),
          ),
          // Outlined clouds: painted once, then only translated.
          AnimatedBuilder(
            animation: _ensureLoop(),
            builder: (context, child) {
              final t = _loop!.value * 2 * pi;
              return Transform.translate(offset: Offset(sin(t) * 8, cos(t * 2) * 3), child: child);
            },
            child: RepaintBoundary(child: CustomPaint(painter: _CloudsPainter(style))),
          ),
        ],
        // Readability scrim behind the board, plus darker strips top and bottom.
        RepaintBoundary(child: CustomPaint(painter: _ScrimPainter(style))),
      ]),
    );
  }
}

/// Maps the 390 x 844 design frame onto the screen (cover, centred).
Matrix4 _designTransform(Size size) {
  final s = max(size.width / 390, size.height / 844);
  final dx = (size.width - 390 * s) / 2;
  final dy = (size.height - 844 * s) / 2;
  return Matrix4.identity()
    ..translateByDouble(dx, dy, 0, 1)
    ..scaleByDouble(s, s, 1, 1);
}

class _BandsPainter extends CustomPainter {
  _BandsPainter(this.style);
  final TactileSkyStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-7 * pi / 180);
    final w = size.longestSide * 1.6;
    final h = size.longestSide * 1.3;
    final top = -h / 2;
    const stops = [0.0, 0.24, 0.47, 0.71, 1.0];
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(
        Rect.fromLTRB(-w / 2, top + h * stops[i], w / 2, top + h * stops[i + 1]),
        Paint()..color = style.bands[i].withValues(alpha: 0.62),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BandsPainter old) => old.style != style;
}

/// One cloud: overlapping puffs on a flat base, ink outline, hard shadow,
/// and a flat shade band at the bottom.
void paintTactileCloud(Canvas canvas, Offset at, double scale,
    {required Color fill, required Color shade, required Color ink}) {
  const puffs = [(0.0, -8.0, 26.0), (-34.0, 2.0, 20.0), (34.0, 0.0, 22.0), (-62.0, 14.0, 14.0), (62.0, 14.0, 14.0), (8.0, -20.0, 16.0)];
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(scale);
  Path shape([double grow = 0]) {
    final p = Path();
    for (final (x, y, r) in puffs) {
      p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r + grow));
    }
    p.addRRect(RRect.fromLTRBR(-68 - grow, 2 - grow, 68 + grow, 32 + grow, Radius.circular(15 + grow)));
    return p;
  }

  final outline = shape(3.5);
  canvas.drawPath(outline.shift(const Offset(0, 8)), Paint()..color = ink.withValues(alpha: 0.28));
  canvas.drawPath(outline, Paint()..color = ink);
  final body = shape();
  canvas.save();
  canvas.clipPath(body);
  canvas.drawRect(const Rect.fromLTRB(-100, -60, 100, 60), Paint()..color = fill);
  canvas.drawPath(
    Path()
      ..moveTo(-100, 20)
      ..lineTo(100, 4)
      ..lineTo(100, 60)
      ..lineTo(-100, 60)
      ..close(),
    Paint()..color = shade,
  );
  canvas.restore();
  canvas.restore();
}

class _CloudsPainter extends CustomPainter {
  _CloudsPainter(this.style);
  final TactileSkyStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(_designTransform(size).storage);
    if (style.tower) {
      for (final (x, y, s) in [(190.0, 60.0, 1.7), (205.0, 150.0, 1.9), (185.0, 240.0, 1.7), (210.0, 325.0, 1.5)]) {
        paintTactileCloud(canvas, Offset(x, y), s,
            fill: style.cloud, shade: style.shade, ink: style.ink);
      }
    }
    var i = 0;
    for (final (x, y, s) in style.clouds) {
      final alt = style.cloud2 != null && i.isOdd;
      paintTactileCloud(canvas, Offset(x, y), s,
          fill: alt ? style.cloud2! : style.cloud,
          shade: alt ? style.shade2! : style.shade,
          ink: style.ink);
      i++;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CloudsPainter old) => old.style != style;
}

class _ExtrasPainter extends CustomPainter {
  _ExtrasPainter(this.style, this.t);
  final TactileSkyStyle style;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(_designTransform(size).storage);
    if (style.sun) {
      // Chunky cel-shaded sun that breathes over ~7 s.
      final b = sin(t * 2 * pi * 2);
      final c = Offset(268, 600 + b * 6);
      final k = 1 + 0.015 * (b + 1);
      canvas.drawCircle(c, 110 * k, Paint()..color = const Color(0x61FFB27A));
      canvas.drawCircle(c.translate(0, 8), 86 * k, Paint()..color = style.ink.withValues(alpha: 0.35));
      canvas.drawCircle(c, 86 * k, Paint()..color = style.ink);
      canvas.drawCircle(c, 82 * k, Paint()..color = const Color(0xFFFFC48A));
      canvas.drawCircle(c, 58 * k, Paint()..color = style.ink);
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: 54 * k)));
      canvas.drawCircle(c, 54 * k, Paint()..color = const Color(0xFFFFE08E));
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - 60, c.dy - 60)
          ..lineTo(c.dx + 20, c.dy - 60)
          ..lineTo(c.dx - 60, c.dy + 20)
          ..close(),
        Paint()..color = const Color(0xFFFFF1C2),
      );
      canvas.restore();
    }
    if (style.streaks) {
      final p = Paint()
        ..color = const Color(0xCCFFFFFF)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round;
      final edge = Paint()
        ..color = style.ink.withValues(alpha: 0.55)
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round;
      final drift = sin(t * 2 * pi) * 10;
      for (final (x, y, w) in [(120.0, 110.0, 100.0), (250.0, 250.0, 80.0), (60.0, 380.0, 70.0)]) {
        canvas.drawLine(Offset(x + drift, y), Offset(x + w + drift, y), edge);
        canvas.drawLine(Offset(x + drift, y), Offset(x + w + drift, y), p);
      }
    }
    if (style.stars) {
      // Outlined four-point stars that pulse every ~2.6 s.
      const stars = [(70.0, 260.0), (300.0, 150.0), (350.0, 400.0), (30.0, 560.0), (250.0, 30.0), (160.0, 470.0)];
      var i = 0;
      for (final (x, y) in stars) {
        final pulse = 0.75 + 0.25 * sin((t * 5.4 + i * 0.37) * 2 * pi);
        _star(canvas, Offset(x, y), 9 * pulse, style.ink, const Color(0xFFFFF7FD));
        i++;
      }
    }
    if (style.glitch) {
      // Static scanlines.
      final scan = Paint()..color = const Color(0x14000000);
      for (double y = 0; y < 844; y += 4) {
        canvas.drawRect(Rect.fromLTWH(0, y, 390, 1.5), scan);
      }
    }
    canvas.restore();
  }

  void _star(Canvas canvas, Offset c, double r, Color ink, Color fill) {
    Path star(double k) => Path()
      ..moveTo(c.dx, c.dy - r * k)
      ..lineTo(c.dx + r * 0.3 * k, c.dy - r * 0.3 * k)
      ..lineTo(c.dx + r * k, c.dy)
      ..lineTo(c.dx + r * 0.3 * k, c.dy + r * 0.3 * k)
      ..lineTo(c.dx, c.dy + r * k)
      ..lineTo(c.dx - r * 0.3 * k, c.dy + r * 0.3 * k)
      ..lineTo(c.dx - r * k, c.dy)
      ..lineTo(c.dx - r * 0.3 * k, c.dy - r * 0.3 * k)
      ..close();
    canvas.drawPath(
        star(1),
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeJoin = StrokeJoin.round);
    canvas.drawPath(star(1), Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_ExtrasPainter old) =>
      old.style != style || (old.t != t && (style.sun || style.stars || style.streaks));
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter(this.style);
  final TactileSkyStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.05),
          radius: 0.85,
          colors: [style.scrim.withValues(alpha: 0.40), style.scrim.withValues(alpha: 0.0)],
        ).createShader(rect),
    );
    // Darker strips behind the modifiers / prizes at the top and bottom.
    final stripH = size.height * 0.2;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, stripH),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [style.scrim.withValues(alpha: 0.42), style.scrim.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, stripH)),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - stripH, size.width, stripH),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [style.scrim.withValues(alpha: 0.42), style.scrim.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, size.height - stripH, size.width, stripH)),
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.style != style;
}
