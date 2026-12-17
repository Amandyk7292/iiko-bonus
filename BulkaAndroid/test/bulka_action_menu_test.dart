import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final alignment in [Alignment.topRight, Alignment.bottomLeft]) {
    testWidgets('Action menu fits narrow edge $alignment with larger text', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 580));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? chosen;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 580),
                textScaler: TextScaler.linear(1.55),
              ),
              child: Align(
                alignment: alignment,
                child: BulkaActionMenu(
                  onSelected: (v) => chosen = v,
                  actions: const [
                    BulkaMenuAction(
                      'main',
                      'Негізгі карта ретінде белгілеу',
                      Icons.star_outline,
                    ),
                    BulkaMenuAction(
                      'delete',
                      'Удалить карту',
                      Icons.delete_outline_rounded,
                      destructive: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final trigger = find.byType(BulkaActionMenu);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      final first = find.byType(PopupMenuItem<String>).first;
      final last = find.byType(PopupMenuItem<String>).last;
      if (alignment == Alignment.topRight) {
        expect(
          tester.getTopLeft(first).dy,
          greaterThan(tester.getBottomLeft(trigger).dy),
        );
      } else {
        expect(
          tester.getBottomLeft(last).dy,
          lessThan(tester.getTopLeft(trigger).dy),
        );
      }
      expect(tester.getTopLeft(first).dx, greaterThanOrEqualTo(8));
      expect(tester.getBottomRight(last).dx, lessThanOrEqualTo(312));
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(chosen, 'delete');
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Report menu scrolls and keeps the selected field', (
    tester,
  ) async {
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: BulkaActionMenu(
              caption: 'Сортировка',
              icon: Icons.arrow_downward,
              onSelected: (v) => chosen = v,
              actions: [
                for (var i = 0; i < 35; i++)
                  BulkaMenuAction(
                    '$i',
                    'Поле $i',
                    Icons.view_column_outlined,
                    selected: i == 0,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Сортировка'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    final last = find.text('Поле 34');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(chosen, '34');
  });
}
