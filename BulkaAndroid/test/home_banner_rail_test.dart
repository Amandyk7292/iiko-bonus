import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulka_bonus/widgets/home_banner_rail.dart';

void main() {
  testWidgets('5s cycle, tap, loop, swipe and dispose', (t) async {
    int tapped = -1;
    Widget host(int count, {bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Material(
          child: HomeBannerRail(
            key: ValueKey(count),
            items: List.generate(
              count,
              (i) => InkWell(
                onTap: () => tapped = i,
                child: Center(child: Text('slide$i')),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpWidget(host(3));
    for (int i = 0; i < 3; i++) {
      await t.pump(Duration(milliseconds: i == 0 ? 4999 : 4279));
      expect(find.text('slide$i'), findsOneWidget);
      await t.tap(find.text('slide$i'));
      expect(tapped, i);
      await t.pump(const Duration(milliseconds: 1));
      await t.pump(const Duration(milliseconds: 350));
      expect(find.text('slide${(i + 1) % 3}'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 370));
      await t.pump();
      expect(find.text('slide$i'), findsNothing);
    }
    await t.drag(find.text('slide0'), const Offset(220, 0));
    await t.pumpAndSettle();
    expect(find.text('slide2'), findsOneWidget);
    await t.pumpWidget(host(3, reduced: true));
    await t.pump(const Duration(seconds: 8));
    expect(find.text('slide2'), findsOneWidget);
    await t.pumpWidget(host(1));
    await t.pump(const Duration(seconds: 11));
    expect(find.text('slide0'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (int effect = 1; effect <= 10; effect++) {
    testWidgets('effect $effect uses admin interval', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: HomeBannerRail(
            effect: effect,
            seconds: 3,
            items: const [Text('A'), Text('B')],
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 2999));
      expect(find.text('B'), findsNothing);
      await t.pump(const Duration(milliseconds: 1));
      await t.pump(const Duration(milliseconds: 350));
      expect(find.text('B'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(find.text('A'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
}
