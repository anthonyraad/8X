import 'package:flutter/material.dart';

/// Tactile Toy colours (from the design page) and shared paint helpers.
class TactilePalette {
  TactilePalette._();

  static const Color ink = Color(0xFF2A1B4D); // plum ink: outlines, hard shadows
  static const Color cream = Color(0xFFFFF3D6);
  static const Color sun = Color(0xFFFFC93C);
  static const Color coral = Color(0xFFFF5D6C);
  static const Color sky = Color(0xFF5BC0FF);
  static const Color mint = Color(0xFF3DDC84);
  static const Color lavender = Color(0xFFB58CFF);
  /// Deep blue-violet for the Lucky Mode checkbox (cream tick 5.3:1).
  static const Color indigo = Color(0xFF4B54D6);
  /// Light lavender: was the home Play fill, now the Versus fill (ink label 7.4:1).
  static const Color playLavender = Color(0xFFC4A3FF);
  /// Deeper violet than [playLavender], for the home Trials slab (ink label 4.9:1).
  static const Color trialsViolet = Color(0xFFA978F5);
  /// Soft light blue: left/top 135° half of the home 2X Trials slab (with violet).
  static const Color trials2xBlue = Color(0xFF8BB8E8);
  /// Yellow-orange: left/top 135° half of the home 3X Arcade slab (with [sky]).
  static const Color arcade3xOrange = Color(0xFFFF9A2E);
  /// Brighter seafoam for the home Play slab (ink label contrast 11.3:1).
  static const Color playSeafoam = Color(0xFF74F2D2);
  /// Pale wash of [playSeafoam], for a previously completed trial's condition box.
  static const Color trialCompleteFill = Color(0xFFD4FBF0);
  /// Deeper blue than [sky], for the home Unlocks slab (ink label 4.9:1).
  static const Color unlocksBlue = Color(0xFF2E96E6);
  /// Readable blue for the tutorial step-4 pulse on the cream bubble.
  static const Color hintBlue = Color(0xFF2563EB);
  static const Color orange = Color(0xFFFF8A1F);
  static const Color felt = Color(0xFF0F5C63);

  /// Darker text tints that stay readable on cream.
  static const Color mintInk = Color(0xFF13804A);
  static const Color coralInk = Color(0xFFD12A3D);
  static const Color orangeInk = Color(0xFFC25A00);

  /// Face of a hexed card in a Hexed trial (cream type on this).
  static const Color hexedBlack = Color(0xFF0B0B10);

  /// Face of a charmed card in a Charmed trial (cream type on this).
  static const Color charmedSeafoam = Color(0xFF3FB68B);

  /// Face of a rushed card (cream type on this).
  static const Color rushedRed = Color(0xFFFF3131);

  /// Winged card diagonal gradient (top-left → bottom-right).
  static const Color wingedLightBlue = Color(0xFFD6F3FF);
  static const Color wingedBlue = Color(0xFF24AEFF);
  static const Color wingedLavender = Color(0xFF99A7FF);

  /// Chaotic card cloudy pattern: purple / dark grey / light grey / light blue.
  static const Color chaoticPurple = Color(0xFF6C2BD9);
  static const Color chaoticDarkGrey = Color(0xFF2E2E36);
  static const Color chaoticLightGrey = Color(0xFF6E6E78);
  static const Color chaoticLightBlue = Color(0xFF8EB8D8);

  /// Face of an XL card (15-20): grey slab with cream type.
  static const Color xlGrey = Color(0xFF6A6478);
  /// Soft grey slab fill (Settings Leaderboard), readable with ink labels.
  static const Color softGrey = Color(0xFFC9C3D1);

  /// Corner brackets on card backs stay black, as on the real card backs.
  static const Color bracket = Color(0xFF15111C);

  /// Numeral colour for each card value (the mock's per-value colours).
  static Color numeral(int value) {
    switch (value) {
      case 1:
      case 2:
      case 14:
        return const Color(0xFFE5384A);
      case 3:
        return orange;
      case 4:
        return const Color(0xFF0D9488);
      case 5:
      case 13:
        return const Color(0xFF1FA463);
      case 6:
      case 11:
        return const Color(0xFF1E88E5);
      case 7:
        return const Color(0xFF4A3FBF);
      case 8:
      case 12:
        return const Color(0xFF9C27B0);
      case 9:
        return const Color(0xFFE0559A);
      default:
        return ink;
    }
  }

  /// Eight hard shadows that draw a solid outline around text.
  static List<Shadow> outline(double w, {Color color = ink, double drop = 0}) => [
        Shadow(color: color, offset: Offset(0, w + drop)),
        Shadow(color: color, offset: Offset(w, 0)),
        Shadow(color: color, offset: Offset(-w, 0)),
        Shadow(color: color, offset: Offset(0, -w)),
        Shadow(color: color, offset: Offset(w, w + drop)),
        Shadow(color: color, offset: Offset(-w, w + drop)),
        Shadow(color: color, offset: Offset(w, -w)),
        Shadow(color: color, offset: Offset(-w, -w)),
      ];

  /// Paints Irodoku's three-band cel shade (hard diagonal highlight and shadow)
  /// inside [rrect]. Callers clip or rely on the rrect for the shape.
  static void paintCelBands(
    Canvas canvas,
    RRect rrect, {
    Color highlight = const Color(0x80FFFFFF),
    Color shade = const Color(0x21000000),
    double highlightStop = 0.23,
    double shadeStop = 0.78,
    bool cssAngle = false,
    double inset = 0,
  }) {
    final r = rrect.outerRect.deflate(inset);
    canvas.save();
    canvas.clipRRect(rrect);
    if (cssAngle) {
      // CSS linear-gradient(135deg): the band edges are true 45-degree lines and
      // the gradient runs x + y = 0 .. (w + h) across the padding box.
      final span = r.width + r.height;
      final a = span * highlightStop, b = span * (1 - shadeStop);
      canvas.drawPath(
          Path()
            ..moveTo(r.left - 1, r.top - 1)
            ..lineTo(r.left + a, r.top - 1)
            ..lineTo(r.left - 1, r.top + a)
            ..close(),
          Paint()..color = highlight);
      canvas.drawPath(
          Path()
            ..moveTo(r.right + 1, r.bottom + 1)
            ..lineTo(r.right - b, r.bottom + 1)
            ..lineTo(r.right + 1, r.bottom - b)
            ..close(),
          Paint()..color = shade);
      canvas.restore();
      return;
    }
    // 135deg bands: t = (x/w + y/h) / 2 runs 0 at top-left to 1 at bottom-right.
    final hi = Path()
      ..moveTo(r.left, r.top)
      ..lineTo(r.left + r.width * 2 * highlightStop, r.top)
      ..lineTo(r.left, r.top + r.height * 2 * highlightStop)
      ..close();
    final lo = Path()
      ..moveTo(r.right, r.bottom)
      ..lineTo(r.right - r.width * 2 * (1 - shadeStop), r.bottom)
      ..lineTo(r.right, r.bottom - r.height * 2 * (1 - shadeStop))
      ..close();
    canvas.drawPath(hi, Paint()..color = highlight);
    canvas.drawPath(lo, Paint()..color = shade);
    canvas.restore();
  }

  /// A chunky slab: hard ink shadow, fill, cel bands and an ink outline.
  /// [depth] is how far the hard shadow drops; the body sits above it.
  static void paintSlab(
    Canvas canvas,
    Size size, {
    required Color fill,
    required double radius,
    required double outline,
    required double depth,
    double press = 0,
    Color shadow = ink,
    Color highlight = const Color(0x80FFFFFF),
    Color shade = const Color(0x21000000),
    bool cssAngle = false,
    Color? splitFill,
  }) {
    final bodyH = size.height - depth;
    final drop = depth * press;
    final shadowRect = RRect.fromLTRBR(0, depth, size.width, size.height, Radius.circular(radius));
    final body = RRect.fromLTRBR(0, drop, size.width, bodyH + drop, Radius.circular(radius));
    if (depth > 0 && press < 1) {
      canvas.drawRRect(shadowRect, Paint()..color = shadow);
    }
    canvas.drawRRect(body, Paint()..color = fill);
    if (splitFill != null) {
      canvas.save();
      canvas.clipRRect(body);
      if (cssAngle) {
        // Same upright 135° diagonal as [paintCelBands] gloss/shade (x + y = mid).
        final r = body.outerRect;
        final mid = (r.width + r.height) / 2;
        final a = mid <= r.width
            ? Offset(r.left + mid, r.top)
            : Offset(r.right, r.top + (mid - r.width));
        final b = mid <= r.height
            ? Offset(r.left, r.top + mid)
            : Offset(r.left + (mid - r.height), r.bottom);
        final path = Path()..moveTo(a.dx, a.dy);
        if (a.dy == r.top && a.dx < r.right) path.lineTo(r.right, r.top);
        path.lineTo(r.right, r.bottom);
        if (b.dy == r.bottom && b.dx < r.right) {
          path.lineTo(b.dx, b.dy);
        } else {
          path.lineTo(r.left, r.bottom);
          path.lineTo(b.dx, b.dy);
        }
        path.close();
        canvas.drawPath(path, Paint()..color = splitFill);
      } else {
        // Card-face split: bottom-right half across the opposite diagonal.
        canvas.drawPath(
          Path()
            ..moveTo(body.right, body.top)
            ..lineTo(body.right, body.bottom)
            ..lineTo(body.left, body.bottom)
            ..close(),
          Paint()..color = splitFill,
        );
      }
      canvas.restore();
    }
    paintCelBands(canvas, body,
        highlight: highlight, shade: shade, cssAngle: cssAngle, inset: cssAngle ? outline : 0);
    canvas.drawRRect(
      body.deflate(outline / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outline
        ..color = ink,
    );
  }
}
