// Renders the REAL home C1 gem (TactilePixelGemPainter) to a tight transparent
// PNG, used as the master for the app icon, splash and web icons.
//
//   flutter test tool/tactile_icons/render_gem_test.dart
//
// Output: build/icon-v15/gem-master.png (a few hundred px wide, transparent).
// tool/tactile_icons/make_icons.py turns it into every icon size.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:scssrs/ui/tactile/tactile_widgets.dart';

void main() {
  testWidgets('render home gem master', (tester) async {
    await tester.runAsync(() async {
      // Home gem logical size: 176 body + 7 hard drop, widget aspect as on home.
      const h = kTactileHomeGemMaxHeight + kTactileGemDepthAt176;
      const w = h * kTactileGemWidgetAspect;
      const k = 6.0; // pixels per logical px; the painter snaps strokes to it.
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec);
      canvas.scale(k);
      TactilePixelGemPainter(dpr: k).paint(canvas, const ui.Size(w, h));
      final img = await rec.endRecording().toImage((w * k).ceil(), (h * k).ceil());
      final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
      final out = File('build/icon-v15/gem-master.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes.buffer.asUint8List());
    });
  });
}
