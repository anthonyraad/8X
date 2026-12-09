import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../card_widget.dart';
import '../menu_sound.dart';
import '../visual_theme.dart';
import 'glyph_text.dart';
import 'tactile_cards.dart';
import 'tactile_palette.dart';

/// Balatro text with a solid ink outline and a hard drop, for titles on skies.
class TactileOutlinedText extends StatelessWidget {
  const TactileOutlinedText(
    this.text, {
    super.key,
    required this.fontSize,
    this.color = TactilePalette.cream,
    this.outline = 2.5,
    this.drop = 3,
    this.textAlign = TextAlign.center,
  });

  final String text;
  final double fontSize;
  final Color color;
  final double outline;
  final double drop;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) => GlyphText(
        text,
        textAlign: textAlign,
        style: TextStyle(
          fontFamily: GameVisuals.fontFamily,
          fontSize: fontSize,
          height: 1.1,
          color: color,
          shadows: TactilePalette.outline(outline, drop: drop),
        ),
      );
}

/// Tilted results plaque. Victory is seafoam with ink letters (same fill as
/// Play); defeat stays lavender with cream letters. Both keep the ink outline
/// and hard drop on the type.
class TactileResultBanner extends StatelessWidget {
  const TactileResultBanner({super.key, required this.isWin, required this.fontSize});

  final bool isWin;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    // A little padding so the tilt and the hard drop don't overflow their parent.
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
      child: Transform.rotate(
        angle: -0.05,
        child: Container(
          padding: const EdgeInsets.fromLTRB(26, 12, 26, 8),
          decoration: BoxDecoration(
            color: isWin ? TactilePalette.playSeafoam : TactilePalette.lavender,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: TactilePalette.ink, width: 4),
            boxShadow: const [
              BoxShadow(color: TactilePalette.ink, offset: Offset(0, 7)),
            ],
          ),
          // Victory letters are ink on seafoam, like Play: a hard drop only,
          // because a 3 px ink outline on chunky Balatro type merges into a blob.
          // Defeat keeps the cream letters and full ink outline on lavender.
          child: TactileOutlinedText(
            isWin ? 'VICTORY!' : 'GAME OVER',
            fontSize: fontSize,
            color: isWin ? TactilePalette.ink : TactilePalette.cream,
            outline: isWin ? 0 : 3,
            drop: 4,
          ),
        ),
      ),
    );
  }
}

/// The chunky pressable slab button. On press it squashes to (1.05, 0.90) and
/// drops onto its hard shadow, then springs back (300 ms, easeOut keyframes).
/// The action fires about 140 ms in, as the spec asks.
class TactileSlabButton extends StatefulWidget {
  const TactileSlabButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = TactilePalette.sun,
    this.textColor = TactilePalette.ink,
    this.fontSize = 26,
    this.height = 62,
    this.width,
    this.depth = 7,
    this.icon,
    this.horizontalPadding = 22,
    this.leading,
    this.radius = 18,
    this.outline = 3.5,
    this.cssShine = false,
    this.letterSpacing,
    this.labelGap = 8,
    this.labelTopNudge = 0,
    this.playSound = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final Color textColor;
  final double fontSize;
  final double height;
  final double? width;
  final double depth;
  final IconData? icon;
  final double horizontalPadding;

  /// A custom leading glyph (used instead of [icon]).
  final Widget? leading;
  final double radius;
  final double outline;

  /// Cel highlight/shade bands at the mock's true 135deg CSS angle.
  final bool cssShine;
  final double? letterSpacing;
  final double labelGap;

  /// Extra top padding for the label (the mock's .btn has padding-top: 4px).
  final double labelTopNudge;

  /// Plays the menu click when tapped.
  final bool playSound;

  @override
  State<TactileSlabButton> createState() => _TactileSlabButtonState();
}

/// Squash-and-stretch curve values for a 0..1 press animation.
({double sx, double sy, double press, double lift}) tactilePressPose(double t) {
  // 0 -> 0.35 squash and drop, 0.35 -> 0.7 stretch 2 px up, 0.7 -> 1 settle.
  double lerp(double a, double b, double x) => a + (b - a) * Curves.easeOut.transform(x.clamp(0, 1));
  if (t <= 0) return (sx: 1, sy: 1, press: 0, lift: 0);
  if (t < 0.35) {
    final x = t / 0.35;
    return (sx: lerp(1, 1.05, x), sy: lerp(1, 0.90, x), press: lerp(0, 1, x), lift: 0);
  }
  if (t < 0.7) {
    final x = (t - 0.35) / 0.35;
    return (sx: lerp(1.05, 0.97, x), sy: lerp(0.90, 1.05, x), press: lerp(1, 0, x), lift: lerp(0, 2, x));
  }
  final x = (t - 0.7) / 0.3;
  return (sx: lerp(0.97, 1, x), sy: lerp(1.05, 1, x), press: 0, lift: lerp(2, 0, x));
}

class _TactileSlabButtonState extends State<TactileSlabButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  bool _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _fire() {
    final cb = widget.onPressed;
    if (cb == null) return;
    if (widget.playSound) MenuSound.play();
    _c.forward(from: 0);
    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) cb();
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTap: enabled ? _fire : null,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final pose = _c.isAnimating ? tactilePressPose(_c.value) : (sx: 1.0, sy: 1.0, press: _down ? 0.6 : 0.0, lift: 0.0);
          return Transform.translate(
            offset: Offset(0, -pose.lift),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(pose.sx, pose.sy, 1),
              child: Opacity(
                opacity: enabled ? 1 : 0.55,
                child: SizedBox(
                  width: widget.width,
                  height: widget.height,
                  child: CustomPaint(
                    painter: _ButtonPainter(
                      color: widget.color,
                      depth: widget.depth,
                      press: pose.press,
                      radius: widget.radius,
                      outline: widget.outline,
                      cssShine: widget.cssShine,
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: widget.depth * pose.press + widget.labelTopNudge,
                        bottom: widget.depth * (1 - pose.press),
                        left: widget.horizontalPadding,
                        right: widget.horizontalPadding,
                      ),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.leading != null) ...[
                              widget.leading!,
                              SizedBox(width: widget.labelGap),
                            ] else if (widget.icon != null) ...[
                              Icon(widget.icon, color: widget.textColor, size: widget.fontSize * 0.9),
                              SizedBox(width: widget.labelGap),
                            ],
                            Flexible(
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: GameVisuals.fontFamily,
                                  fontSize: widget.fontSize,
                                  height: 1.15,
                                  letterSpacing: widget.letterSpacing,
                                  color: widget.textColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ButtonPainter extends CustomPainter {
  _ButtonPainter({
    required this.color,
    required this.depth,
    required this.press,
    this.radius = 18,
    this.outline = 3.5,
    this.cssShine = false,
  });
  final Color color;
  final double depth;
  final double press;
  final double radius;
  final double outline;
  final bool cssShine;

  @override
  void paint(Canvas canvas, Size size) {
    TactilePalette.paintSlab(canvas, size,
        fill: color, radius: radius, outline: outline, depth: depth, press: press, cssAngle: cssShine);
  }

  @override
  bool shouldRepaint(_ButtonPainter old) =>
      old.color != color ||
      old.depth != depth ||
      old.press != press ||
      old.radius != radius ||
      old.outline != outline ||
      old.cssShine != cssShine;
}

/// The mock's home buttons (demo2.html .btn): 4 px ink border, 20 px radius,
/// hard ink drop, CSS-angle cel shine, Balatro label with 0.4 px tracking.
/// Play (.btn.pri) is 76 px tall with an 8 px drop and a 34 px label;
/// Versus/Arcade (.btn.sec) are 54 px with a 6 px drop and a 21 px label,
/// a 22 px stroked icon and a 10 px gap. Heights here include the drop.
class TactileHomeButtonSpec {
  const TactileHomeButtonSpec._();
  static const double sideMargin = 28;
  static const double rowGap = 16; // 390 - 2*28 - 2*159
  static const double radius = 20;
  static const double outline = 4;
  static const double letterSpacing = 0.4;
  static const double labelTopNudge = 4;
  static const double primaryBody = 76, primaryDepth = 8, primaryFont = 34;
  static const double secondaryBody = 54, secondaryDepth = 6, secondaryFont = 21;
  static const double iconSize = 22, iconGap = 10;
  static const double gapPlayToRow = 12; // mock: Play top 604 + 76 + 8 drop -> row top 700

  /// Full button width: the screen minus the mock's 28 px side margins.
  static double width(BuildContext context, {required bool isMobile}) =>
      min(MediaQuery.sizeOf(context).width - 2 * sideMargin, isMobile ? 360.0 : 420.0);
}

/// Mock .ib: a 46 px cream square slab (15 px radius, 3.5 px ink border,
/// 5 px hard drop, cel shine) holding a 22 px mark. The home Settings button
/// shows a Balatro "&"; [glyph] is the stroked-icon alternative.
class TactileIconSlab extends StatefulWidget {
  const TactileIconSlab({
    super.key,
    this.glyph,
    this.mark,
    required this.onPressed,
    this.tooltip,
    this.color = TactilePalette.cream,
    this.size = side,
  }) : assert(glyph != null || mark != null);
  final TactileGlyphIcon? glyph;
  final String? mark;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color color;

  /// Slab width and height (46 on the home screen; smaller in-game).
  final double size;

  static const double side = 46, depth = 5;

  @override
  State<TactileIconSlab> createState() => _TactileIconSlabState();
}

/// Presses like the main menu slabs: sinks while held, then squashes, stretches
/// and settles when tapped, running the action partway through.
class _TactileIconSlabState extends State<TactileIconSlab> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  bool _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _fire() {
    final cb = widget.onPressed;
    if (cb == null) return;
    MenuSound.play();
    _c.forward(from: 0);
    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) cb();
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    const depth = TactileIconSlab.depth;
    const side = TactileIconSlab.side;
    final size = widget.size;
    Widget w = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTap: enabled ? _fire : null,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final pose = _c.isAnimating
              ? tactilePressPose(_c.value)
              : (sx: 1.0, sy: 1.0, press: _down ? 0.6 : 0.0, lift: 0.0);
          return Transform.translate(
            offset: Offset(0, -pose.lift),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(pose.sx, pose.sy, 1),
              child: SizedBox(
                width: size,
                height: size + depth,
                child: CustomPaint(
                  painter: _ButtonPainter(
                      color: widget.color,
                      depth: depth,
                      press: pose.press,
                      radius: 15 * size / side,
                      outline: 3.5,
                      cssShine: true),
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: depth * pose.press,
                      bottom: depth * (1 - pose.press),
                    ),
                    child: Center(
                      child: widget.mark != null
                          ? Text(
                              widget.mark!,
                              style: const TextStyle(
                                fontFamily: GameVisuals.fontFamily,
                                fontSize: 22,
                                height: 1,
                                color: TactilePalette.ink,
                              ),
                            )
                          : TactileStrokeIcon(widget.glyph!,
                              color: TactilePalette.ink, size: 22 * size / side),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    if (widget.tooltip != null) w = Tooltip(message: widget.tooltip!, child: w);
    return Semantics(button: true, label: widget.tooltip, child: w);
  }
}
/// Mock .chip: a 38 px cream pill slab (19 px radius, 3.5 px ink border,
/// 5 px drop, cel shine), 14 px side padding, an icon, an 8 px gap and a
/// 17 px Balatro label. The Tactile home shows "Best N" (best win streak) here.
class TactileStatusPill extends StatelessWidget {
  const TactileStatusPill({super.key, required this.leading, required this.label});
  final Widget leading;
  final String label;

  static const double height = 38, depth = 5;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height + depth,
        child: CustomPaint(
          painter: _ButtonPainter(
              color: TactilePalette.cream,
              depth: depth,
              press: 0,
              radius: 19,
              outline: 3.5,
              cssShine: true),
          child: Padding(
            padding: const EdgeInsets.only(left: 14, right: 14, bottom: depth, top: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                leading,
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: 17,
                    height: 1.15,
                    letterSpacing: 0.4,
                    color: TactilePalette.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Home difficulty control: a cream slab matching [TactileIconSlab] exactly
/// (46 px body, 5 px drop, 15 px radius, 3.5 px ink outline, cel shine),
/// growing horizontally to fit the Dull / Keen / Sharp label and a caret.
/// [scale] shrinks the whole slab (used in a match); the menu stays full size.
class TactileDifficultySlab extends StatelessWidget {
  const TactileDifficultySlab({super.key, required this.value, required this.onChanged, this.scale = 1});
  final int value;
  final ValueChanged<int> onChanged;
  final double scale;

  static const double height = TactileIconSlab.side, depth = TactileIconSlab.depth;
  static const List<String> labels = ['', 'Dull', 'Keen', 'Sharp'];

  String get label => (value >= 1 && value <= 3) ? labels[value] : 'Keen';

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return PopupMenuButton<int>(
      key: const ValueKey('tactile-home-difficulty-menu'),
      initialValue: value,
      tooltip: 'Difficulty',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      offset: Offset(0, 4 * s),
      color: TactilePalette.cream,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: TactilePalette.ink, width: 3.5),
      ),
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (var i = 1; i <= 3; i++)
          PopupMenuItem<int>(
            value: i,
            height: 40,
            child: Text(
              labels[i],
              style: const TextStyle(
                fontFamily: GameVisuals.fontFamily,
                fontSize: 17,
                letterSpacing: 0.4,
                color: TactilePalette.ink,
              ),
            ),
          ),
      ],
      child: Semantics(
        button: true,
        label: 'Difficulty $label',
        child: SizedBox(
          height: (height + depth) * s,
          child: CustomPaint(
            painter: _ButtonPainter(
              color: TactilePalette.cream,
              depth: depth * s,
              press: 0,
              radius: 15 * s,
              outline: 3.5 * s,
              cssShine: true,
            ),
            child: Padding(
              padding: EdgeInsets.only(left: 12 * s, right: 8 * s, bottom: depth * s, top: 2 * s),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 17 * s,
                      height: 1.15,
                      letterSpacing: 0.4 * s,
                      color: TactilePalette.ink,
                    ),
                  ),
                  Icon(Icons.arrow_drop_down, color: TactilePalette.ink, size: 22 * s),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mock's stroked USERS / CLOCK icons (24-unit viewBox, 2.6 stroke).
enum TactileGlyphIcon { users, clock, scissors, gear, home }

class TactileStrokeIcon extends StatelessWidget {
  const TactileStrokeIcon(this.icon, {super.key, required this.color, this.size = 22});
  final TactileGlyphIcon icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _StrokeIconPainter(icon, color));
}

class _StrokeIconPainter extends CustomPainter {
  _StrokeIconPainter(this.icon, this.color);
  final TactileGlyphIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.scale(k);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (icon) {
      case TactileGlyphIcon.users:
        // <circle cx=9 cy=8 r=3.2/><path d="M2.8 20c.4-3.6 3-5.6 6.2-5.6s5.8 2 6.2 5.6"/>
        // <circle cx=17.6 cy=9 r=2.5/><path d="M18 14.6c2.2.3 3.8 2 4 4.6"/>
        canvas.drawCircle(const Offset(9, 8), 3.2, p);
        canvas.drawPath(
            Path()
              ..moveTo(2.8, 20)
              ..cubicTo(3.2, 16.4, 5.8, 14.4, 9.0, 14.4)
              ..cubicTo(12.2, 14.4, 14.8, 16.4, 15.2, 20),
            p);
        canvas.drawCircle(const Offset(17.6, 9), 2.5, p);
        canvas.drawPath(
            Path()
              ..moveTo(18, 14.6)
              ..cubicTo(20.2, 14.9, 21.8, 16.6, 22, 19.2),
            p);
      case TactileGlyphIcon.clock:
        // <circle cx=12 cy=13.5 r=7.5/><path d="M12 9.5v4.2l2.6 1.6M9.5 2.8h5"/>
        canvas.drawCircle(const Offset(12, 13.5), 7.5, p);
        canvas.drawPath(
            Path()
              ..moveTo(12, 9.5)
              ..lineTo(12, 13.7)
              ..lineTo(14.6, 15.3)
              ..moveTo(9.5, 2.8)
              ..lineTo(14.5, 2.8),
            p);
      case TactileGlyphIcon.scissors:
        // SC: <circle 6,6 r3/><circle 6,18 r3/><path d="M8.6 7.6 20 19M8.6 16.4 20 5"/>
        canvas.drawCircle(const Offset(6, 6), 3, p);
        canvas.drawCircle(const Offset(6, 18), 3, p);
        canvas.drawPath(
            Path()
              ..moveTo(8.6, 7.6)
              ..lineTo(20, 19)
              ..moveTo(8.6, 16.4)
              ..lineTo(20, 5),
            p);
      case TactileGlyphIcon.gear:
        // GEAR: two circles (r 3.2, 7.6) and eight short spokes.
        canvas.drawCircle(const Offset(12, 12), 3.2, p);
        canvas.drawCircle(const Offset(12, 12), 7.6, p);
        canvas.drawPath(
            Path()
              ..moveTo(12, 1.8)
              ..lineTo(12, 4.4)
              ..moveTo(12, 19.6)
              ..lineTo(12, 22.2)
              ..moveTo(1.8, 12)
              ..lineTo(4.4, 12)
              ..moveTo(19.6, 12)
              ..lineTo(22.2, 12)
              ..moveTo(4.8, 4.8)
              ..lineTo(6.6, 6.6)
              ..moveTo(17.4, 17.4)
              ..lineTo(19.2, 19.2)
              ..moveTo(4.8, 19.2)
              ..lineTo(6.6, 17.4)
              ..moveTo(17.4, 6.6)
              ..lineTo(19.2, 4.8),
            p);
      case TactileGlyphIcon.home:
        // A chunky house: roof, walls and a door.
        canvas.drawPath(
            Path()
              ..moveTo(2.6, 11.6)
              ..lineTo(12, 3.2)
              ..lineTo(21.4, 11.6)
              ..moveTo(5.2, 9.8)
              ..lineTo(5.2, 20.6)
              ..lineTo(18.8, 20.6)
              ..lineTo(18.8, 9.8)
              ..moveTo(10, 20.6)
              ..lineTo(10, 14.6)
              ..lineTo(14, 14.6)
              ..lineTo(14, 20.6),
            p);
    }
  }

  @override
  bool shouldRepaint(_StrokeIconPainter old) => old.icon != icon || old.color != color;
}

/// The Tactile turn timer: a cream dial whose sun ring steps down once a
/// second (180 ms easeOut per tick) and turns coral at 3 s or less. The
/// number bumps to 1.14 on each tick.
class TactileTimer extends StatelessWidget {
  const TactileTimer({super.key, required this.secondsLeft, required this.totalSeconds, required this.size});

  final int secondsLeft;
  final int totalSeconds;
  final double size;

  @override
  Widget build(BuildContext context) {
    final frac = totalSeconds <= 0 ? 0.0 : (secondsLeft / totalSeconds).clamp(0.0, 1.0);
    final low = secondsLeft <= 3;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: frac),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (context, f, _) => CustomPaint(
        painter: _TimerPainter(frac: f, color: low ? TactilePalette.coral : TactilePalette.sun),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(secondsLeft),
              tween: Tween(begin: 1.14, end: 1),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              builder: (context, sc, child) => Transform.scale(scale: sc, child: child),
              child: Padding(
                padding: EdgeInsets.only(bottom: size * 0.06),
                child: Text(
                  '$secondsLeft',
                  style: TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: size * 0.36,
                    height: 1,
                    color: low ? TactilePalette.coralInk : TactilePalette.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimerPainter extends CustomPainter {
  _TimerPainter({required this.frac, required this.color});
  final double frac;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.shortestSide;
    final depth = d * 0.06;
    final r = (d - depth) / 2;
    final c = Offset(size.width / 2, r);
    canvas.drawCircle(c.translate(0, depth), r, Paint()..color = TactilePalette.ink);
    canvas.drawCircle(c, r, Paint()..color = TactilePalette.cream);
    final ring = r * 0.80;
    final sweep = 2 * pi * frac;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: ring),
      -pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.26
        ..color = color,
    );
    canvas.drawCircle(
      c,
      r - 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = TactilePalette.ink,
    );
  }

  @override
  bool shouldRepaint(_TimerPainter old) => old.frac != frac || old.color != color;
}

/// Victory confetti: 34 pieces from the banner, seeded so it repeats the same
/// way, parabolic flight (linear x, gravity y), 850-1200 ms per piece.
class TactileConfetti extends StatefulWidget {
  const TactileConfetti({super.key, this.seed = 8});
  final int seed;

  @override
  State<TactileConfetti> createState() => _TactileConfettiState();
}

class _TactileConfettiState extends State<TactileConfetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            painter: _ConfettiPainter(t: _c.value * 1400, seed: widget.seed),
            size: Size.infinite,
          ),
        ),
      );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.t, required this.seed});
  final double t;
  final int seed;
  // Pink, seafoam, and shades of blue, indigo, and purple.
  static const colors = [
    Color(0xFFFF6EB4),
    TactilePalette.playSeafoam,
    TactilePalette.sky,
    Color(0xFF6366F1),
    TactilePalette.lavender,
    Color(0xFFFF9EC8),
    Color(0xFF3DDEC0),
    Color(0xFF7FD4FF),
    Color(0xFF818CF8),
    Color(0xFFC084FC),
    TactilePalette.hintBlue,
    Color(0xFFA855F7),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = Random(seed);
    final origin = Offset(size.width / 2, size.height * 0.36);
    for (var i = 0; i < 34; i++) {
      final dur = 850 + rnd.nextDouble() * 350;
      final delay = rnd.nextDouble() * 160;
      final angle = -pi / 2 + (rnd.nextDouble() - 0.5) * pi * 0.95;
      final speed = 380 + rnd.nextDouble() * 420; // px per second
      final spin = (rnd.nextDouble() - 0.5) * 12;
      final w = 6 + rnd.nextDouble() * 6;
      final isDot = rnd.nextBool();
      final color = colors[i % colors.length];
      final local = (t - delay) / 1000;
      if (local <= 0 || local * 1000 > dur) continue;
      const g = 1300.0;
      final p = origin +
          Offset(cos(angle) * speed * local, sin(angle) * speed * local + 0.5 * g * local * local);
      final fade = (1 - (local * 1000 / dur)).clamp(0.0, 1.0);
      final paint = Paint()..color = color.withValues(alpha: fade < 0.25 ? fade * 4 : 1);
      final edge = Paint()..color = TactilePalette.ink.withValues(alpha: fade < 0.25 ? fade * 4 : 1);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(spin * local);
      if (isDot) {
        canvas.drawCircle(Offset.zero, w / 2 + 1.5, edge);
        canvas.drawCircle(Offset.zero, w / 2, paint);
      } else {
        final r = Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.55);
        canvas.drawRect(r.inflate(1.5), edge);
        canvas.drawRect(r, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// The Tactile title gem: option C's four-facet silhouette (flat top, crown to
/// row 5, blunt tip) filled with the C1 seafoam colours, a 6 dp ink outline
/// and a hard drop. Aspect matches the old 19 x 13 card-back occupancy so the
/// home, victory and unlock-toast sizes stay put. Card backs keep their own art.
const double kTactileGemCellAspect = 9.714 / 14.533;
const double kTactilePixelGemAspect = 19 * 9.714 / (13 * 14.533);

const Color kTactileGemTable = Color(0xFFE8FFF9);
const Color kTactileGemLeftCrown = Color(0xFF4AF5D8);
const Color kTactileGemRightCrown = Color(0xFFB8FFF0);
const Color kTactileGemPavilion = Color(0xFF32C4A8);
const Color kTactileGemGlint = Color(0xFFFFFFFF);

/// Flat facet fills (plus the white slash) used by tests and the painter.
const List<Color> kTactileGemFacetColors = [
  kTactileGemTable,
  kTactileGemLeftCrown,
  kTactileGemRightCrown,
  kTactileGemPavilion,
  kTactileGemGlint,
];

/// Outline and drop at the full 176 dp gem, scaling with it, snapped to whole
/// device pixels. 6 dp / 7 dp sit next to the buttons' 4 px border and 6–8 px
/// hard ink drop without looking like the old oversized gem shadow.
const double kTactileGemOutlineAt176 = 6;
const double kTactileGemDepthAt176 = 7;
const Color kTactileGemOutlineColor = TactilePalette.ink;

/// Widget aspect of the home gem, including the hard drop under the body.
const double kTactileGemWidgetAspect =
    kTactilePixelGemAspect * 176 / (176 + kTactileGemDepthAt176);

/// The home, victory and unlock-toast Diamond gem. A smooth vector silhouette
/// with four flat facets, a small white slash, a rounded ink outline fully
/// outside the facets, and the same solid downward ink drop as the slabs.
class TactilePixelGem extends StatelessWidget {
  const TactilePixelGem({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '8X',
        image: true,
        child: CustomPaint(
          painter: TactilePixelGemPainter(dpr: MediaQuery.devicePixelRatioOf(context)),
          size: Size.infinite,
        ),
      );
}

class TactilePixelGemPainter extends CustomPainter {
  TactilePixelGemPainter({required this.dpr});
  final double dpr;

  /// Outline width in logical px for a gem body [height] tall.
  static double outlineFor(double height, double dpr) {
    final dp = max(4.5, kTactileGemOutlineAt176 * height / 176);
    return max(1.0, (dp * dpr).roundToDouble()) / dpr;
  }

  /// Hard ink drop in logical px for a gem body [height] tall.
  static double depthFor(double height, double dpr) {
    final dp = max(5.0, kTactileGemDepthAt176 * height / 176);
    return max(1.0, (dp * dpr).roundToDouble()) / dpr;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // The widget is the body (outline included) plus the hard drop under it.
    final bodyH = size.height / (1 + kTactileGemDepthAt176 / kTactileHomeGemMaxHeight);
    final depth = depthFor(bodyH, dpr);
    final o = outlineFor(bodyH, dpr);
    final body = Size(size.width, bodyH);
    final inner = _roundedPoints(_silhouette(body, o), o * 0.9);

    final inkFill = Paint()
      ..color = kTactileGemOutlineColor
      ..isAntiAlias = true;
    final inkStroke = Paint()
      ..color = kTactileGemOutlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * o
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.save();
    canvas.translate(0, depth);
    canvas.drawPath(inner, inkFill);
    canvas.drawPath(inner, inkStroke);
    canvas.restore();
    canvas.drawPath(inner, inkFill);
    canvas.drawPath(inner, inkStroke);

    // Hard clip so anti-aliased facet edges cannot leave a light seam on the
    // ink outline. The outer silhouette stays smooth via the stroke above.
    canvas.save();
    canvas.clipPath(inner, doAntiAlias: false);
    _paintFacets(canvas, body, o, inner);
    canvas.restore();
  }

  List<Offset> _silhouette(Size body, double o) {
    final box = Rect.fromLTRB(o, o, body.width - o, body.height - o);
    Offset p(double c, double r) =>
        Offset(box.left + box.width * c / 19, box.top + box.height * r / 13);
    return [
      p(2, 0),
      p(17, 0),
      p(19, 2),
      p(19, 5),
      p(11, 13),
      p(8, 13),
      p(0, 5),
      p(0, 2),
    ];
  }

  void _paintFacets(Canvas canvas, Size body, double o, Path inner) {
    final box = Rect.fromLTRB(o, o, body.width - o, body.height - o);
    Offset p(double c, double r) =>
        Offset(box.left + box.width * c / 19, box.top + box.height * r / 13);
    final fill = Paint()..isAntiAlias = false;

    Path poly(List<Offset> pts) => Path()..addPolygon(pts, true);

    void paintPath(Path path, Color color) {
      canvas.drawPath(Path.combine(PathOperation.intersect, path, inner), fill..color = color);
    }

    const tableY = 2.4;
    const girdleY = 5.0;
    const midX = 9.5;

    double leftAt(double r) {
      if (r <= 0) return 2;
      if (r <= 2) return 2 + (0 - 2) * (r / 2);
      if (r <= 5) return 0;
      return 0 + (8 - 0) * ((r - 5) / 8);
    }

    double rightAt(double r) {
      if (r <= 0) return 17;
      if (r <= 2) return 17 + (19 - 17) * (r / 2);
      if (r <= 5) return 19;
      return 19 + (11 - 19) * ((r - 5) / 8);
    }

    // Lay down a solid base so no ink or holes show between facets.
    canvas.drawPath(inner, fill..color = kTactileGemPavilion);
    paintPath(
      poly([
        p(2, 0),
        p(17, 0),
        p(rightAt(tableY), tableY),
        p(leftAt(tableY), tableY),
      ]),
      kTactileGemTable,
    );
    paintPath(
      poly([
        p(leftAt(tableY), tableY),
        p(midX, tableY),
        p(midX, girdleY),
        p(leftAt(girdleY), girdleY),
      ]),
      kTactileGemLeftCrown,
    );
    paintPath(
      poly([
        p(midX, tableY),
        p(rightAt(tableY), tableY),
        p(rightAt(girdleY), girdleY),
        p(midX, girdleY),
      ]),
      kTactileGemRightCrown,
    );
    paintPath(
      poly([
        p(leftAt(girdleY), girdleY),
        p(rightAt(girdleY), girdleY),
        p(11, 13),
        p(8, 13),
      ]),
      kTactileGemPavilion,
    );
    // Same small white slash as option C.
    canvas.drawPath(
      _roundedPoints([p(3.4, 0.4), p(8.4, 0.4), p(7.7, 1.65), p(2.8, 1.65)], 3.0),
      fill..color = kTactileGemGlint,
    );
  }

  Path _roundedPoints(List<Offset> pts, double r) {
    final path = Path();
    final n = pts.length;
    for (var i = 0; i < n; i++) {
      final prev = pts[(i - 1) % n];
      final cur = pts[i];
      final next = pts[(i + 1) % n];
      final d0 = cur - prev;
      final d1 = next - cur;
      final l0 = d0.distance, l1 = d1.distance;
      if (l0 < 0.001 || l1 < 0.001) continue;
      final rr = min(r, min(l0, l1) / 2.05);
      final p0 = cur - d0 * (rr / l0);
      final p1 = cur + d1 * (rr / l1);
      if (i == 0) {
        path.moveTo(p0.dx, p0.dy);
      } else {
        path.lineTo(p0.dx, p0.dy);
      }
      path.quadraticBezierTo(cur.dx, cur.dy, p1.dx, p1.dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(TactilePixelGemPainter old) => old.dpr != dpr;
}

/// Home gem size: the long side of the mock's "8X" wordmark (150 px Balatro,
/// ~168 px of glyphs plus its 4 px outline each side = ~176 px wide).
const double kTactileHomeGemMaxHeight = 176;
const double kTactileHomeGemMaxHeightWide = 212;

/// Space the Tactile home column keeps clear of the corner widgets: the top
/// band holds the gear and the matching difficulty slab; the bottom band holds
/// How to Play and the subtle streak chip beside it.
const double kTactileHomeTopReserve = 80;
const double kTactileHomeBottomReserve = 70;

/// Short screens (under 720 dp tall, e.g. 360x640) tighten the home spacing so
/// the gem keeps as much size as it can; button sizes never change.
bool tactileHomeCompact(BuildContext context) => MediaQuery.sizeOf(context).height < 720;

/// Ranks (and the joker) that can appear in the Tactile home fan.
const List<String> kTactileHomeDeck = [
  '2', '3', '4', '5', '6', '7', '8', '9', '10', 'j', 'q', 'k', 'a', 'jkr',
];

const Duration kTactileHomeFlipDuration = Duration(milliseconds: 320);

/// Finger travel before a home-fan gesture counts as a swipe (not a tap).
const double kTactileHomeSwipeSlop = 12;

/// Three distinct values from [kTactileHomeDeck].
List<String> pickTactileHomeValues(Random rng, {int count = 3}) {
  final deck = List<String>.from(kTactileHomeDeck)..shuffle(rng);
  return deck.take(count).toList();
}

/// A new face that is not [previous] and not on [taken] (the other two cards).
String nextTactileHomeValue(Random rng, {required String previous, required Set<String> taken}) {
  final preferred = kTactileHomeDeck.where((v) => v != previous && !taken.contains(v)).toList();
  if (preferred.isNotEmpty) return preferred[rng.nextInt(preferred.length)];
  final fallback = kTactileHomeDeck.where((v) => !taken.contains(v)).toList();
  return fallback[rng.nextInt(fallback.length)];
}

/// The Tactile home hero: the gem title mark and a fan of three flippable cards.
class TactileHomeHero extends StatefulWidget {
  const TactileHomeHero({super.key, required this.isMobile, this.onFlipSound, this.random});
  final bool isMobile;
  final VoidCallback? onFlipSound;
  final Random? random;

  /// Test/capture hook: when set, the fan starts with these three values.
  static List<String>? debugInitialValues;

  @override
  State<TactileHomeHero> createState() => TactileHomeHeroState();
}

class TactileHomeHeroState extends State<TactileHomeHero> {
  late final Random _rng;
  late List<String> values;
  final List<GlobalKey<TactileHomeFlippableCardState>> _cardKeys = List.generate(
    3,
    (i) => GlobalKey<TactileHomeFlippableCardState>(debugLabel: 'tactile-home-card-$i'),
  );

  Offset? _pointerDown;
  bool _swipeArmed = false;
  /// Last card under the finger this swipe. Changing cards (including back
  /// the other way) flips again without lifting.
  int? _lastEnteredIndex;

  @override
  void initState() {
    super.initState();
    _rng = widget.random ?? Random();
    final debug = TactileHomeHero.debugInitialValues;
    if (debug != null && debug.length >= 3) {
      values = List<String>.from(debug.take(3));
    } else {
      values = pickTactileHomeValues(_rng);
    }
  }

  void _replaceValue(int index) {
    final taken = <String>{for (var i = 0; i < values.length; i++) if (i != index) values[i]};
    values[index] = nextTactileHomeValue(_rng, previous: values[index], taken: taken);
  }

  List<Offset?> _cardCenters() {
    return [
      for (final key in _cardKeys)
        () {
          final box = key.currentContext?.findRenderObject() as RenderBox?;
          if (box == null || !box.hasSize) return null;
          return box.localToGlobal(box.size.center(Offset.zero));
        }(),
    ];
  }

  /// Nearest card by X within the fan's vertical band. Bridges the gaps so a
  /// horizontal sweep still catches every card, including from off the fan.
  int? _cardIndexBand(Offset global) {
    final centers = _cardCenters();
    if (centers.any((c) => c == null)) return null;
    final pts = centers.cast<Offset>();
    final cardH = (_cardKeys.first.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 90;
    final cardW = (_cardKeys.first.currentContext?.findRenderObject() as RenderBox?)?.size.width ?? 62;
    final minY = pts.map((c) => c.dy).reduce(min) - cardH * 0.65;
    final maxY = pts.map((c) => c.dy).reduce(max) + cardH * 0.65;
    if (global.dy < minY || global.dy > maxY) return null;
    final left = pts.first.dx - cardW * 0.55;
    final right = pts.last.dx + cardW * 0.55;
    if (global.dx < left || global.dx > right) return null;
    var best = 0;
    var bestDist = (global.dx - pts[0].dx).abs();
    for (var i = 1; i < pts.length; i++) {
      final d = (global.dx - pts[i].dx).abs();
      if (d < bestDist) {
        best = i;
        bestDist = d;
      }
    }
    return best;
  }

  void _flipCard(int index) => _cardKeys[index].currentState?.flip();

  /// Home overlay forwards full-screen pointers here so a swipe may begin
  /// anywhere and still flip every card the finger crosses, both ways.
  void onFanPointerDown(PointerDownEvent e) {
    _pointerDown = e.position;
    _swipeArmed = false;
    _lastEnteredIndex = null;
  }

  void onFanPointerMove(PointerMoveEvent e) {
    final down = _pointerDown;
    if (down == null) return;
    if (!_swipeArmed) {
      if ((e.position - down).distance < kTactileHomeSwipeSlop) return;
      _swipeArmed = true;
    }
    final idx = _cardIndexBand(e.position);
    if (idx == null) {
      // Left the fan band; coming back onto a card can flip it again.
      _lastEnteredIndex = null;
      return;
    }
    if (idx == _lastEnteredIndex) return;
    _lastEnteredIndex = idx;
    _flipCard(idx);
  }

  void onFanPointerEnd(PointerEvent e) {
    _pointerDown = null;
    _lastEnteredIndex = null;
    _swipeArmed = false;
  }

  @override
  Widget build(BuildContext context) {
    final cardW = widget.isMobile ? 62.0 : 76.0;
    Widget card(int i, double angle, double dy) => Transform.translate(
          offset: Offset(0, dy),
          child: Transform.rotate(
            angle: angle * pi / 180,
            child: SizedBox(
              width: cardW,
              height: cardW / kTactileCardAspect,
              child: TactileHomeFlippableCard(
                key: _cardKeys[i],
                valueKey: ValueKey('tactile-home-card-$i'),
                value: values[i],
                onFlipSound: widget.onFlipSound,
                onRequestNewValue: () {
                  setState(() => _replaceValue(i));
                },
              ),
            ),
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The gem takes the place (and footprint) of the mock's 150 px "8X"
        // wordmark: its long side matches the wordmark's ~176 px width. On short
        // screens it gives up height first so the buttons never shrink.
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (widget.isMobile ? kTactileHomeGemMaxHeight : kTactileHomeGemMaxHeightWide) + kTactileGemDepthAt176,
            ),
            child: const AspectRatio(
              aspectRatio: kTactileGemWidgetAspect,
              child: TactilePixelGem(key: ValueKey('tactile-home-gem')),
            ),
          ),
        ),
        SizedBox(height: tactileHomeCompact(context) ? 6 : 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            card(0, -10, 8),
            const SizedBox(width: 4),
            card(1, 0, 0),
            const SizedBox(width: 4),
            card(2, 10, 8),
          ],
        ),
      ],
    );
  }
}

/// One card in the home fan: tap or swipe a face to flip to the back; tap or
/// swipe the back to flip to a new value. Y-axis 3D flip. Does not write saves.
class TactileHomeFlippableCard extends StatefulWidget {
  const TactileHomeFlippableCard({
    super.key,
    required this.value,
    required this.onRequestNewValue,
    this.onFlipSound,
    this.valueKey,
  });

  final String value;
  final VoidCallback onRequestNewValue;
  final VoidCallback? onFlipSound;
  /// Stable finder key for tests (the [GlobalKey] lives on [key] for state).
  final Key? valueKey;

  @override
  State<TactileHomeFlippableCard> createState() => TactileHomeFlippableCardState();
}

class TactileHomeFlippableCardState extends State<TactileHomeFlippableCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool showingBack = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: kTactileHomeFlipDuration);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> flip() async {
    if (!mounted || _ctrl.isAnimating || _ctrl.value > 0) return;
    widget.onFlipSound?.call();
    HapticFeedback.selectionClick();
    if (showingBack) {
      widget.onRequestNewValue();
    }
    await _ctrl.forward(from: 0);
    if (!mounted) return;
    // Toggle resting face first, then clear the controller so we never render
    // value==0 with the pre-flip side (that flash was the post-flip blink).
    setState(() => showingBack = !showingBack);
    _ctrl.value = 0;
  }

  Future<void> _tap() => flip();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: widget.valueKey,
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          // Keep using the controller while value > 0 even after isAnimating
          // flips false at completion — otherwise one frame shows the old face.
          final flipping = _ctrl.value > 0;
          final t = flipping ? Curves.easeOutCubic.transform(_ctrl.value) : 0.0;
          final angle = t * pi;
          final pastMid = angle >= pi / 2;
          final showBack = flipping
              ? (showingBack ? !pastMid : pastMid)
              : showingBack;
          Widget child = showBack
              ? TactileCardBack(asset: CardWidget.defaultCardBackAsset)
              : TactileCardFace(
                  value: widget.value,
                  isJoker: widget.value.toLowerCase() == 'jkr',
                  wearEquip: true,
                );
          // Un-mirror the incoming face once the rotation has passed 90°.
          if (pastMid) {
            child = Transform(
              alignment: Alignment.center,
              transform: Matrix4.rotationY(pi),
              child: child,
            );
          }
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle),
            child: child,
          );
        },
      ),
    );
  }
}

/// Cream slab used for Tactile modals: ink outline and a hard drop.
class TactilePanel extends StatelessWidget {
  const TactilePanel({
    super.key,
    required this.child,
    this.width,
    this.maxHeight,
    this.padding = const EdgeInsets.fromLTRB(22, 20, 22, 18),
    this.radius = 20,
    this.outline = 4,
    this.depth = 8,
    this.color = TactilePalette.cream,
    this.duration,
    this.curve = Curves.easeInOut,
  });

  final Widget child;
  final double? width;
  final double? maxHeight;
  final EdgeInsets padding;
  final double radius;
  final double outline;
  final double depth;
  final Color color;

  /// When set, the fill/layout tween through [AnimatedContainer].
  final Duration? duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: TactilePalette.ink, width: outline),
      boxShadow: [BoxShadow(color: TactilePalette.ink, offset: Offset(0, depth))],
    );
    final body = DefaultTextStyle(
      style: const TextStyle(
        fontFamily: GameVisuals.fontFamily,
        color: TactilePalette.ink,
        decoration: TextDecoration.none,
      ),
      child: child,
    );
    final box = duration == null
        ? Container(
            width: width,
            constraints: maxHeight != null ? BoxConstraints(maxHeight: maxHeight!) : null,
            padding: padding,
            decoration: decoration,
            child: body,
          )
        : AnimatedContainer(
            duration: duration!,
            curve: curve,
            width: width,
            constraints: maxHeight != null ? BoxConstraints(maxHeight: maxHeight!) : null,
            padding: padding,
            decoration: decoration,
            child: body,
          );
    return Padding(
      padding: EdgeInsets.only(bottom: depth),
      child: box,
    );
  }
}

/// A compact cream pill with an ink outline and hard drop, for unlock toasts.
class TactileToast extends StatelessWidget {
  const TactileToast({super.key, required this.message, this.emphasis, this.leading, this.error = false});

  final String message;

  /// Substring of [message] drawn heavier so the trial name stands out.
  final String? emphasis;
  final Widget? leading;

  /// Errors keep the cream pill and add a coral "!" badge.
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
        decoration: BoxDecoration(
          color: TactilePalette.cream,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TactilePalette.ink, width: 3),
          boxShadow: const [BoxShadow(color: TactilePalette.ink, offset: Offset(0, 5))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 10),
            ] else if (error) ...[
              const _TactileErrorBadge(),
              const SizedBox(width: 10),
            ],
            Flexible(child: _emphasizedLine(message, emphasis, TactilePalette.ink)),
          ],
        ),
      ),
    );
  }
}

/// [emphasis] is painted heavier than the rest of [message].
Widget _emphasizedLine(String message, String? emphasis, Color color) {
  final base = TextStyle(
    fontFamily: GameVisuals.fontFamily,
    fontSize: 15,
    height: 1.2,
    color: color,
    decoration: TextDecoration.none,
  );
  final at = emphasis == null ? -1 : message.indexOf(emphasis);
  if (emphasis == null || emphasis.isEmpty || at < 0) {
    return Text(message, style: base);
  }
  final strong = base.copyWith(
    fontWeight: FontWeight.w800,
    shadows: [Shadow(color: color, offset: const Offset(0.8, 0))],
  );
  return Text.rich(
    TextSpan(style: base, children: [
      TextSpan(text: message.substring(0, at)),
      TextSpan(text: emphasis, style: strong),
      TextSpan(text: message.substring(at + emphasis.length)),
    ]),
  );
}

/// SnackBar used for unlock (and similar) toasts. Tactile gets a cream pill
/// that slides in; Classic keeps the original floating black bar.
SnackBar gameSnackBar(
  String message, {
  String? emphasis,
  Duration duration = const Duration(seconds: 2),
  Color? classicColor,
  Widget? leading,
  bool error = false,
}) {
  if (GameVisuals.isTactile) {
    return SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      padding: EdgeInsets.zero,
      duration: duration,
      content: TactileToast(message: message, emphasis: emphasis, leading: leading, error: error),
    );
  }
  return SnackBar(
    content: _emphasizedLine(message, emphasis, Colors.white),
    behavior: SnackBarBehavior.floating,
    backgroundColor: classicColor ?? Colors.black87,
    margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    elevation: 6,
    duration: duration,
  );
}

/// Leaderboard body in the Tactile language. The player's row, if any, sits
/// on a sun slab so it reads against the cream panel.
class TactileLeaderboardPanel extends StatelessWidget {
  const TactileLeaderboardPanel({
    super.key,
    required this.entries,
    required this.loading,
    required this.onClose,
    this.playerName,
    this.isMobile = true,
  });

  final List<Map<String, dynamic>> entries;
  final bool loading;
  final VoidCallback onClose;
  final String? playerName;
  final bool isMobile;

  bool _isYou(Map<String, dynamic> e) {
    final mine = playerName?.trim() ?? '';
    if (mine.isEmpty) return false;
    final theirs = (e['playerName']?.toString() ?? '').trim();
    return theirs.toUpperCase() == mine.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.of(context).size.width - 40;
    final width = (isMobile ? 320.0 : 420.0).clamp(0.0, maxW).toDouble();
    return TactilePanel(
      width: width,
      maxHeight: MediaQuery.of(context).size.height * 0.7,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'High Scores',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: GameVisuals.fontFamily,
              fontSize: 22,
              height: 1.15,
              color: TactilePalette.ink,
            ),
          ),
          const SizedBox(height: 16),
          Flexible(
            child: loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator(color: TactilePalette.sky)),
                  )
                : entries.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No scores yet',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: GameVisuals.fontFamily,
                            fontSize: 16,
                            color: TactilePalette.ink,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: entries.length,
                        itemBuilder: (context, i) {
                          final e = entries[i];
                          final you = _isYou(e);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Container(
                              key: you ? const ValueKey('leaderboard-you') : ValueKey('leaderboard-row-$i'),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: you ? TactilePalette.sun : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                border: you ? Border.all(color: TactilePalette.ink, width: 2.5) : null,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      '#${i + 1}  ${e['playerName']}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: GameVisuals.fontFamily,
                                        fontSize: 16,
                                        color: TactilePalette.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${e['score']}',
                                    style: const TextStyle(
                                      fontFamily: GameVisuals.fontFamily,
                                      fontSize: 16,
                                      color: TactilePalette.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: TactileSlabButton(
              label: 'Close',
              onPressed: onClose,
              color: TactilePalette.sky,
              textColor: TactilePalette.ink,
              height: 52,
              fontSize: 18,
              depth: 6,
              radius: 16,
              outline: 3,
              cssShine: true,
            ),
          ),
        ],
      ),
    );
  }
}


class _TactileErrorBadge extends StatelessWidget {
  const _TactileErrorBadge();

  @override
  Widget build(BuildContext context) => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: TactilePalette.coral,
          shape: BoxShape.circle,
          border: Border.all(color: TactilePalette.ink, width: 2.5),
        ),
        child: const Text(
          '!',
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            fontSize: 14,
            height: 1.1,
            color: TactilePalette.ink,
            decoration: TextDecoration.none,
          ),
        ),
      );
}

/// Cream inset field: a slightly deeper cream fill, a 3 px ink border and an
/// ink cursor (set [cursorColor] on the field too — see [TactileTextField]).
const Color kTactileFieldFill = Color(0xFFF6E7C1);

InputDecoration tactileFieldDecoration({String? hint, bool hideCounter = false}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: TactilePalette.ink, width: 3),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(
      fontFamily: GameVisuals.fontFamily,
      color: TactilePalette.ink.withValues(alpha: 0.45),
    ),
    counterText: hideCounter ? '' : null,
    filled: true,
    fillColor: kTactileFieldFill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
  );
}

/// A Tactile modal title in the shared ink Balatro style.
class TactileDialogTitle extends StatelessWidget {
  const TactileDialogTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: GameVisuals.fontFamily,
          fontSize: 24,
          height: 1.15,
          color: TactilePalette.ink,
          decoration: TextDecoration.none,
        ),
      );
}

/// Shows [builder]'s content as a Tactile dialog: ink scrim, no Material card.
/// The [Dialog] supplies the Material ancestor so no text can pick up the
/// yellow debug underline.
Future<T?> showTactileDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = false,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: GameVisuals.homeScrim,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: builder(ctx),
        ),
      ),
    ),
  );
}

/// Tactile "Set Name" / "New High Score!" dialog body. The text field keeps the
/// caller's controller and formatters, so validation is unchanged.
class TactileNameDialog extends StatelessWidget {
  const TactileNameDialog({
    super.key,
    required this.title,
    required this.controller,
    required this.inputFormatters,
    required this.isValid,
    required this.onChanged,
    required this.onCancel,
    required this.onOk,
  });

  final String title;
  final TextEditingController controller;
  final List<TextInputFormatter> inputFormatters;
  final bool isValid;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancel;
  final VoidCallback onOk;

  @override
  Widget build(BuildContext context) {
    return TactilePanel(
      key: const ValueKey('tactile-name-dialog'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TactileDialogTitle(title),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('tactile-name-field'),
            controller: controller,
            maxLength: 6,
            textCapitalization: TextCapitalization.characters,
            textAlign: TextAlign.center,
            cursorColor: TactilePalette.ink,
            cursorWidth: 3,
            style: const TextStyle(
              fontFamily: GameVisuals.fontFamily,
              fontSize: 26,
              letterSpacing: 2,
              color: TactilePalette.ink,
            ),
            decoration: tactileFieldDecoration(hint: 'Enter Name', hideCounter: true),
            inputFormatters: inputFormatters,
            onChanged: onChanged,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TactileSlabButton(
                  label: 'Cancel',
                  onPressed: onCancel,
                  color: TactilePalette.playLavender,
                  height: 52,
                  fontSize: 18,
                  depth: 6,
                  radius: 16,
                  outline: 3,
                  cssShine: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TactileSlabButton(
                  key: const ValueKey('tactile-name-ok'),
                  label: 'OK',
                  onPressed: isValid ? onOk : null,
                  color: isValid ? TactilePalette.playSeafoam : kTactileUsedGrey,
                  height: 52,
                  fontSize: 18,
                  depth: 6,
                  radius: 16,
                  outline: 3,
                  cssShine: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A confirm modal body: title, a line of text, Cancel and a confirm slab.
class TactileConfirmDialog extends StatelessWidget {
  const TactileConfirmDialog({
    super.key,
    required this.title,
    this.message,
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return TactilePanel(
      key: const ValueKey('tactile-confirm-dialog'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TactileDialogTitle(title),
          if (message != null) ...[
            const SizedBox(height: 10),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: GameVisuals.fontFamily,
                fontSize: 16,
                height: 1.2,
                color: TactilePalette.ink.withValues(alpha: 0.8),
                decoration: TextDecoration.none,
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TactileSlabButton(
                  key: const ValueKey('tactile-confirm-cancel'),
                  label: 'Cancel',
                  onPressed: onCancel,
                  color: TactilePalette.playLavender,
                  height: 52,
                  fontSize: 18,
                  depth: 6,
                  radius: 16,
                  outline: 3,
                  cssShine: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TactileSlabButton(
                  key: const ValueKey('tactile-confirm-ok'),
                  label: confirmLabel,
                  onPressed: onConfirm,
                  color: TactilePalette.playSeafoam,
                  height: 52,
                  fontSize: 18,
                  depth: 6,
                  radius: 16,
                  outline: 3,
                  cssShine: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Irodoku's dice New Game control in Tactile ink: a die face that shows a new
/// random number and gives a quick rotational shake each time it is pressed.
class TactileDiceButton extends StatefulWidget {
  const TactileDiceButton({super.key, required this.onPressed, this.size = 18, this.tooltip = 'New trial'});
  final VoidCallback? onPressed;
  final double size;
  final String tooltip;

  @override
  State<TactileDiceButton> createState() => _TactileDiceButtonState();
}

class _TactileDiceButtonState extends State<TactileDiceButton> with SingleTickerProviderStateMixin {
  late final AnimationController _shake;
  late final Animation<double> _turns;
  int _number = 1;
  final _random = Random();

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
    _turns = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: 0.08), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.08, end: -0.08), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.08, end: 0.05), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.05, end: -0.03), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.03, end: 0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shake, curve: Curves.linear));
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _tap() {
    final onPressed = widget.onPressed;
    if (onPressed == null) return;
    MenuSound.play();
    _shake.forward(from: 0);
    setState(() => _number = _random.nextInt(6) + 1);
    onPressed();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: GestureDetector(
        key: const ValueKey('tactile-dice-button'),
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: RotationTransition(
            turns: _turns,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: CustomPaint(painter: _DiceFacePainter(number: _number, color: TactilePalette.ink)),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiceFacePainter extends CustomPainter {
  _DiceFacePainter({required this.number, required this.color});
  final int number;
  final Color color;

  static const List<List<Offset>> _dots = [
    [Offset(0.5, 0.5)],
    [Offset(0.2, 0.2), Offset(0.8, 0.8)],
    [Offset(0.2, 0.2), Offset(0.5, 0.5), Offset(0.8, 0.8)],
    [Offset(0.2, 0.2), Offset(0.8, 0.2), Offset(0.2, 0.8), Offset(0.8, 0.8)],
    [Offset(0.2, 0.2), Offset(0.8, 0.2), Offset(0.5, 0.5), Offset(0.2, 0.8), Offset(0.8, 0.8)],
    [Offset(0.2, 0.2), Offset(0.2, 0.5), Offset(0.2, 0.8), Offset(0.8, 0.2), Offset(0.8, 0.5), Offset(0.8, 0.8)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.09;
    final inset = stroke / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inset, inset, size.width - stroke, size.height - stroke),
        Radius.circular(size.shortestSide * 0.18),
      ),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final dot = Paint()..color = color;
    for (final pos in _dots[number.clamp(1, 6) - 1]) {
      canvas.drawCircle(Offset(pos.dx * size.width, pos.dy * size.height), size.width * 0.1, dot);
    }
  }

  @override
  bool shouldRepaint(_DiceFacePainter old) => old.number != number || old.color != color;
}
/// The soft grey used for used chips, a waiting slab and the defeat Next Game.
const Color kTactileUsedGrey = Color(0xFFB9B3C6);

/// Tactile "Choose Value / 1 or 14?" ace dialog body.
class TactileAceDialog extends StatelessWidget {
  const TactileAceDialog({super.key, required this.onPick});
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return TactilePanel(
      key: const ValueKey('tactile-ace-dialog'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TactileDialogTitle('Choose Value'),
          const SizedBox(height: 8),
          const Text(
            '1 or 14?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: GameVisuals.fontFamily,
              fontSize: 18,
              color: TactilePalette.ink,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: TactileSlabButton(
                  label: '1',
                  onPressed: () => onPick(1),
                  color: TactilePalette.sky,
                  height: 64,
                  fontSize: 30,
                  depth: 6,
                  radius: 16,
                  outline: 3,
                  cssShine: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TactileSlabButton(
                  label: '14',
                  onPressed: () => onPick(14),
                  color: TactilePalette.playLavender,
                  height: 64,
                  fontSize: 30,
                  depth: 6,
                  radius: 16,
                  outline: 3,
                  cssShine: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class TactileMenuItem<T> {
  const TactileMenuItem(this.value, this.label, {this.locked = false});
  final T value;
  final String label;
  final bool locked;
}

/// A cream pill that opens a Tactile menu (cream, 3.5 px ink border, hard
/// corners) in place of Material's DropdownButton. [onSelected] fires for every
/// item, locked or not, so the caller keeps its own lock handling.
class TactileMenuField<T> extends StatelessWidget {
  const TactileMenuField({
    super.key,
    required this.value,
    required this.items,
    required this.onSelected,
    this.tooltip,
    this.compact = false,
    this.bareStyle,
  });

  final T value;
  final List<TactileMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final String? tooltip;
  final bool compact;

  /// When set, the trigger is just this-styled text and a caret (for use inside
  /// an existing chip, such as the in-game HUD) instead of a slab pill.
  final TextStyle? bareStyle;

  @override
  Widget build(BuildContext context) {
    final current = items.firstWhere((i) => i.value == value, orElse: () => items.first);
    final body = compact ? 34.0 : 40.0;
    const depth = 4.0;
    return PopupMenuButton<T>(
      initialValue: value,
      tooltip: tooltip ?? '',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      color: TactilePalette.cream,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: TactilePalette.ink, width: 3.5),
      ),
      onOpened: MenuSound.play,
      onSelected: (v) {
        MenuSound.play();
        onSelected(v);
      },
      itemBuilder: (context) => [
        for (final item in items)
          PopupMenuItem<T>(
            value: item.value,
            height: 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.label,
                  style: TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: 17,
                    letterSpacing: 0.4,
                    color: item.locked ? TactilePalette.ink.withValues(alpha: 0.45) : TactilePalette.ink,
                    decoration: TextDecoration.none,
                  ),
                ),
                if (item.locked) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.lock, size: 14, color: TactilePalette.ink.withValues(alpha: 0.45)),
                ],
              ],
            ),
          ),
      ],
      child: bareStyle != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(current.label, style: bareStyle!.copyWith(decoration: TextDecoration.none)),
                Icon(Icons.arrow_drop_down, color: bareStyle!.color, size: 15),
              ],
            )
          : SizedBox(
        height: body + depth,
        child: CustomPaint(
          painter: _ButtonPainter(
            color: TactilePalette.cream,
            depth: depth,
            press: 0,
            radius: 14,
            outline: 3,
            cssShine: true,
          ),
          child: Padding(
            padding: EdgeInsets.only(left: 14, right: 6, bottom: depth, top: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  current.label,
                  style: TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: compact ? 15 : 17,
                    height: 1.15,
                    letterSpacing: 0.4,
                    color: TactilePalette.ink,
                    decoration: TextDecoration.none,
                  ),
                ),
                const Icon(Icons.arrow_drop_down, color: TactilePalette.ink, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled on/off row: a chunky ink-bordered square that fills sky with an
/// ink tick when on. Replaces Material's CheckboxListTile in Tactile. Pressing
/// it sinks the box a couple of pixels into its hard shadow, then it springs back.
class TactileCheckRow extends StatefulWidget {
  const TactileCheckRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.activeColor = TactilePalette.sky,
    this.checkColor = TactilePalette.ink,
    this.speed = 1.0,
  });
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Box fill when on.
  final Color activeColor;

  /// Tick colour when on.
  final Color checkColor;

  /// How fast the press dip plays: 1.5 is 50% faster.
  final double speed;

  @override
  State<TactileCheckRow> createState() => _TactileCheckRowState();
}

class _TactileCheckRowState extends State<TactileCheckRow> {
  bool _down = false;
  int _pressToken = 0;

  /// Lets go of the press, but never before the dip has been visible for a beat,
  /// so a quick tap still reads as a press.
  void _release() {
    final token = ++_pressToken;
    Future.delayed(Duration(milliseconds: (110 / widget.speed).round()), () {
      if (mounted && token == _pressToken) setState(() => _down = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    const dip = 2.0;
    return Semantics(
      checked: widget.value,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          _pressToken++;
          setState(() => _down = true);
        },
        onTapCancel: _release,
        onTapUp: (_) => _release(),
        onTap: () {
          MenuSound.play();
          widget.onChanged(!widget.value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: const TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: 16,
                    color: TactilePalette.ink,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              AnimatedContainer(
                key: const ValueKey('tactile-check-box'),
                duration: Duration(milliseconds: (70 / widget.speed).round()),
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(0, _down ? dip : 0, 0),
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: widget.value ? widget.activeColor : kTactileFieldFill,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: TactilePalette.ink, width: 3),
                  boxShadow: [BoxShadow(color: TactilePalette.ink, offset: Offset(0, _down ? 3 - dip : 3))],
                ),
                child: widget.value ? Icon(Icons.check, size: 20, color: widget.checkColor) : null,
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}
/// Tactile Time's Up (Arcade) result: banner, stat panel and a Try Again slab.
class TactileArcadeResult extends StatelessWidget {
  const TactileArcadeResult({
    super.key,
    required this.score,
    required this.highScore,
    required this.isNewHighScore,
    required this.time,
    required this.streak,
    required this.plays,
    required this.onTryAgain,
    this.fontSize = 36,
  });

  final int score, highScore, time, streak, plays;
  final bool isNewHighScore;
  final VoidCallback onTryAgain;
  final double fontSize;

  Widget _stat(String label, String value) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontFamily: GameVisuals.fontFamily,
              fontSize: 22,
              color: TactilePalette.ink,
              decoration: TextDecoration.none,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontFamily: GameVisuals.fontFamily,
              fontSize: 12,
              color: TactilePalette.ink.withValues(alpha: 0.7),
              decoration: TextDecoration.none,
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.timer_off, size: 90, color: TactilePalette.sky, shadows: [
          Shadow(color: TactilePalette.ink, offset: Offset(0, 3)),
          Shadow(color: TactilePalette.ink, offset: Offset(3, 0)),
          Shadow(color: TactilePalette.ink, offset: Offset(-3, 0)),
          Shadow(color: TactilePalette.ink, offset: Offset(0, -3)),
          Shadow(color: TactilePalette.ink, offset: Offset(0, 6)),
        ]),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 18),
          child: Transform.rotate(
            angle: -0.05,
            child: Container(
              padding: const EdgeInsets.fromLTRB(26, 12, 26, 8),
              decoration: BoxDecoration(
                color: TactilePalette.sky,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: TactilePalette.ink, width: 4),
                boxShadow: const [BoxShadow(color: TactilePalette.ink, offset: Offset(0, 7))],
              ),
              child: TactileOutlinedText(
                "TIME'S UP!",
                fontSize: fontSize,
                color: TactilePalette.cream,
                outline: 3,
                drop: 4,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        TactilePanel(
          key: const ValueKey('tactile-arcade-stats'),
          width: 300,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$score',
                style: const TextStyle(
                  fontFamily: GameVisuals.fontFamily,
                  fontSize: 40,
                  color: TactilePalette.ink,
                  decoration: TextDecoration.none,
                ),
              ),
              if (isNewHighScore)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
                  decoration: BoxDecoration(
                    color: TactilePalette.sun,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: TactilePalette.ink, width: 2.5),
                  ),
                  child: const Text(
                    'NEW HIGH SCORE!',
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 14,
                      color: TactilePalette.ink,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _stat('Time', '${time}s'),
                  _stat('Streak', '$streak'),
                  _stat('Plays', '$plays'),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'High Score: $highScore',
                style: TextStyle(
                  fontFamily: GameVisuals.fontFamily,
                  fontSize: 13,
                  color: TactilePalette.ink.withValues(alpha: 0.7),
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TactileSlabButton(
          label: 'Try Again',
          onPressed: onTryAgain,
          color: TactilePalette.playSeafoam,
          width: 240,
          height: 60,
          fontSize: 24,
        ),
      ],
    );
  }
}
