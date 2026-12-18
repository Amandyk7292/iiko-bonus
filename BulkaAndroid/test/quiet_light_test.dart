import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulka_bonus/widgets/quiet_light.dart';

void main() {
  testWidgets('dough loader keeps layout and respects reduced motion', (
    t,
  ) async {
    for (final reduced in [false, true]) {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: const Center(child: BulkaLoading()),
          ),
        ),
      );
      double phase() =>
          (t
                      .widget<CustomPaint>(
                        find.byWidgetPredicate(
                          (w) => w is CustomPaint && w.painter is DoughPainter,
                        ),
                      )
                      .painter!
                  as DoughPainter)
              .clock
              .value;
      await t.pump();
      final initial = phase();
      final size = t.getSize(find.byType(BulkaLoading));
      await t.pump(const Duration(milliseconds: 700));
      expect(phase(), reduced ? equals(0.0) : greaterThan(initial));
      expect(t.getSize(find.byType(BulkaLoading)), size);
    }
  });
  testWidgets('pull refresh calls callback without spinner', (t) async {
    int calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BulkaRefresh(
            onRefresh: () async {
              calls++;
              await Future<void>.delayed(const Duration(milliseconds: 500));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [Text('demo')],
            ),
          ),
        ),
      ),
    );
    await t.drag(find.byType(ListView), const Offset(0, 450));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.byType(BulkaLoading), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    await t.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(BulkaLoading), findsNothing);
  });
}
