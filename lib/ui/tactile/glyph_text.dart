import 'package:flutter/material.dart';

import '../visual_theme.dart';

/// Text that renders the characters Balatro lacks (×, − and ½) as painted
/// pixel glyphs on Balatro's own 14-unit pixel grid, so they match the stroke
/// weight and never fall back to another font.
///
/// In the classic theme this is a plain [Text], byte for byte.
class GlyphText extends StatelessWidget {
  const GlyphText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  /// Characters Balatro has no glyph for, drawn by [PixelGlyphPainter].
  static const String paintedGlyphs = '×−½';

  static bool needsPainting(String text) =>
      text.runes.any((r) => paintedGlyphs.runes.contains(r));

  @override
  Widget build(BuildContext context) {
    if (!GameVisuals.isTactile || !needsPainting(text)) {
      return Text(text, style: style, textAlign: textAlign, maxLines: maxLines);
    }
    final effective = DefaultTextStyle.of(context).style.merge(style);
    final fontSize = effective.fontSize ?? 14;
    final color = effective.color ?? const Color(0xFF2A1B4D);
    final spans = <InlineSpan>[];
    final buffer = StringBuffer();
    void flush() {
      if (buffer.isNotEmpty) {
        spans.add(TextSpan(text: buffer.toString()));
        buffer.clear();
      }
    }

    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      if (paintedGlyphs.contains(ch)) {
        flush();
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: PixelGlyph(ch, fontSize: fontSize, color: color, shadows: effective.shadows),
        ));
      } else {
        buffer.write(ch);
      }
    }
    flush();
    return Text.rich(
      TextSpan(children: spans),
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
    );
  }
}

/// One painted glyph sized like a Balatro character at [fontSize].
class PixelGlyph extends StatelessWidget {
  const PixelGlyph(this.char, {super.key, required this.fontSize, required this.color, this.shadows});

  final String char;
  final double fontSize;
  final Color color;
  final List<Shadow>? shadows;

  /// Balatro is drawn on a 146-unit pixel inside a 2048-unit em.
  static double pixel(double fontSize) => fontSize * 146 / 2048;

  /// Advance width in Balatro pixels, matching '-' (7) and 'x' (8).
  static int advancePixels(String char) {
    switch (char) {
      case '−':
        return 7;
      case '×':
        return 8;
      case '½':
        return 12;
    }
    return 8;
  }

  @override
  Widget build(BuildContext context) {
    final p = pixel(fontSize);
    return SizedBox(
      width: advancePixels(char) * p,
      height: fontSize * 2066 / 2048, // Balatro ascent; baseline is the bottom edge
      child: CustomPaint(painter: PixelGlyphPainter(char, color: color, shadows: shadows)),
    );
  }
}

class PixelGlyphPainter extends CustomPainter {
  PixelGlyphPainter(this.char, {required this.color, this.shadows});

  final String char;
  final Color color;
  final List<Shadow>? shadows;

  /// Pixel cells (x, y measured up from the baseline) in Balatro units.
  static List<Rect> cells(String char) {
    final out = <Rect>[];
    switch (char) {
      case '−':
        // Same bar as Balatro's hyphen: 6 px wide, 2 px tall, 6 px up.
        out.add(const Rect.fromLTWH(0, 6, 6, 2));
        break;
      case '×':
        // A 7x7 pixel X with a 2 px stroke, centred where '+' is (4..10 px up).
        for (var i = 0; i < 6; i++) {
          out.add(Rect.fromLTWH(i.toDouble(), 10 - i - 2.0 + 0.0, 2, 2));
          out.add(Rect.fromLTWH((5 - i).toDouble(), 10 - i - 2.0, 2, 2));
        }
        break;
      case '½':
        // Small 1 (top left), a pixel slash, small 2 (bottom right).
        // "1": stem 2 px wide, 6 px tall, flag and foot.
        out.add(const Rect.fromLTWH(1, 7, 2, 6));
        out.add(const Rect.fromLTWH(0, 12, 1, 1));
        out.add(const Rect.fromLTWH(0, 7, 4, 1));
        // slash from (2,1) up to (9,13)
        for (var i = 0; i < 6; i++) {
          out.add(Rect.fromLTWH(2.0 + i, 1.0 + i * 2, 1.5, 2));
        }
        // "2": 4 px wide, 6 px tall, 1 px strokes doubled to 2 where it reads.
        out.add(const Rect.fromLTWH(7, 5, 4, 1)); // top
        out.add(const Rect.fromLTWH(10, 3, 1, 2)); // right upper
        out.add(const Rect.fromLTWH(7, 3, 4, 1)); // middle
        out.add(const Rect.fromLTWH(7, 1, 1, 2)); // left lower
        out.add(const Rect.fromLTWH(7, 0, 4, 1)); // bottom
        break;
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = size.height * 2048 / 2066 * 146 / 2048;
    final baseline = size.height;
    Rect toCanvas(Rect c) => Rect.fromLTWH(c.left * p, baseline - (c.top + c.height) * p, c.width * p, c.height * p);
    final rects = cells(char).map(toCanvas).toList();
    for (final s in shadows ?? const <Shadow>[]) {
      final paint = Paint()..color = s.color;
      if (s.blurRadius > 0) {
        paint.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurSigma);
      }
      for (final r in rects) {
        canvas.drawRect(r.shift(s.offset), paint);
      }
    }
    final paint = Paint()..color = color;
    for (final r in rects) {
      canvas.drawRect(r, paint);
    }
  }

  @override
  bool shouldRepaint(PixelGlyphPainter old) =>
      old.char != char || old.color != color || old.shadows != shadows;
}
