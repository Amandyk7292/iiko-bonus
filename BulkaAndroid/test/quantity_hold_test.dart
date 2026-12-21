import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/widgets/quantity_hold.dart';

void main() {
  testWidgets(
    'quantity changes on press, repeats after 400ms, accelerates and stops',
    (tester) async {
      int count = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => QuantityHold(
                value: count,
                step: count >= 20 ? null : () => set(() => count++),
                builder: (press) => IconButton(
                  onPressed: press,
                  tooltip: 'add',
                  icon: const Icon(Icons.add),
                ),
              ),
            ),
          ),
        ),
      );
      final target = find.byIcon(Icons.add);
      await tester.tap(target);
      await tester.pump();
      expect(count, 1);
      final g = await tester.startGesture(tester.getCenter(target));
      expect(count, 2);
      await tester.pump(const Duration(milliseconds: 399));
      expect(count, 2);
      await tester.pump(const Duration(milliseconds: 1));
      expect(count, 3);
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(count, greaterThanOrEqualTo(9));
      await g.up();
      final n = count;
      await tester.pump(const Duration(seconds: 1));
      expect(count, n);
      final c = await tester.startGesture(tester.getCenter(target));
      await tester.pump();
      await c.cancel();
      await tester.pump(const Duration(seconds: 1));
      expect(count, n + 1);
      final h = await tester.startGesture(tester.getCenter(target));
      await tester.pump();
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await h.up();
      expect(count, 20);
    },
  );
}
