import 'package:bulka_bonus/widgets/order_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'motion pair loads, pauses on other tabs, and respects reduced motion',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      Widget page({bool active = true, bool reduce = false}) => MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 800),
          disableAnimations: reduce,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: TickerMode(
            enabled: active,
            child: SingleChildScrollView(
              controller: scroll,
              child: const Padding(
                padding: EdgeInsets.only(bottom: 1200),
                child: OrderMotionPair(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 150,
                        child: OrderFigure(
                          pickup: true,
                          fallback: Text('pickup'),
                        ),
                      ),
                      SizedBox.square(
                        dimension: 150,
                        child: OrderFigure(
                          pickup: false,
                          fallback: Text('delivery'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(reduce: true));
      expect(find.text('pickup'), findsOneWidget);
      expect(find.text('delivery'), findsOneWidget);
      await tester.pumpWidget(page());
      final painted = find.descendant(
        of: find.byType(OrderFigure),
        matching: find.byType(CustomPaint),
      );
      for (var i = 0; i < 40 && painted.evaluate().length < 2; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(painted, findsNWidgets(2));
      expect(find.byType(BeretPickup), findsOneWidget);
      final dynamic pickupPainter = tester
          .widget<CustomPaint>(painted.first)
          .painter;
      expect(pickupPainter.image, isNotNull);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      for (var i = 0; i < 216; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          tester.binding.transientCallbackCount,
          state == AppLifecycleState.hidden ? equals(0) : greaterThan(0),
        );
      }
      final drag = await tester.startGesture(const Offset(80, 110));
      await drag.moveBy(const Offset(0, -35));
      await tester.pump(const Duration(milliseconds: 50));
      final dynamic painter = tester.widget<CustomPaint>(painted.first).painter;
      final Animation<double> motion = painter.clock;
      final before = motion.value;
      await drag.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 50));
      expect(scroll.position.isScrollingNotifier.value, isTrue);
      expect(scroll.offset, greaterThan(0));
      expect(motion.value, isNot(before));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await drag.up();
      scroll.jumpTo(500);
      await tester.pump();
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      scroll.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(page(active: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(page());
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(page(reduce: true));
      expect(find.text('pickup'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
