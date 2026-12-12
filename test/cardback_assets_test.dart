import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:scssrs/ui/card_widget.dart";
import "package:scssrs/ui/tactile/tactile_cards.dart";
import "package:scssrs/ui/visual_theme.dart";

void main() {
  testWidgets("trial cardbacks never Image.asset missing PNGs in classic", (tester) async {
    final errors = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d.exceptionAsString());
    addTearDown(() => FlutterError.onError = old);

    GameVisuals.current = VisualTheme.classic;
    addTearDown(() => GameVisuals.current = kVisualTheme);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(children: [
          for (final o in kCardbackOptions)
            SizedBox(
              width: 60,
              height: 90,
              child: CardWidget(isCardBack: true, cardBackAsset: o.asset),
            ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    final bad = errors.where((e) => e.contains("Unable to load")).toList();
    expect(bad, isEmpty, reason: bad.toString());
    // Trial backs must paint via TactileCardBack even in classic.
    expect(find.byType(TactileCardBack), findsNWidgets(4));
    expect(cardbackHasClassicPng("assets/images/cardback.png"), isTrue);
    expect(cardbackHasClassicPng("assets/images/cardback-emerald.png"), isFalse);
  });
}
