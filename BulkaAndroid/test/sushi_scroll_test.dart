import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulka_bonus/widgets/sushi_banner.dart';

void main() {
  testWidgets('sushi animation advances while dragging', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(
                width: 360,
                height: 135,
                child: SushiBanner(
                  url:
                      '/storage/v1/object/public/stories/promo/sushi01-20261215-ru.jpg',
                  fallback: SizedBox(),
                ),
              ),
              SizedBox(height: 1500),
            ],
          ),
        ),
      ),
    );
    final dynamic state = t.state(find.byType(SushiBanner));
    for (int i = 0; i < 60 && !state.ready; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump(const Duration(milliseconds: 25));
    }
    final AnimationController clock = state.clock;
    expect(clock.isAnimating, isTrue);
    final drag = await t.startGesture(const Offset(300, 115));
    await drag.moveBy(const Offset(0, -32));
    await t.pump(const Duration(milliseconds: 60));
    final before = clock.value;
    await drag.moveBy(const Offset(0, -20));
    await t.pump(const Duration(milliseconds: 100));
    expect(clock.value, isNot(before));
    await drag.moveBy(const Offset(0, -200));
    await t.pump();
    expect(clock.isAnimating, isFalse);
    await drag.cancel();
  });
}
