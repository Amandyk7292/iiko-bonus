import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulka_bonus/main.dart';

void main() {
  testWidgets(
    'Welcome moves four limbs, then settles without replaying the award',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: WelcomeAward(balance: 3000)));
      final parts = find.byWidgetPredicate(
        (widget) =>
            widget is Transform &&
            widget.child is ClipPath &&
            (widget.child as ClipPath).child is Image,
      );
      List<double> angles() => t
          .widgetList<Transform>(parts)
          .map((w) => w.transform.storage[1])
          .toList();
      await t.pump(const Duration(milliseconds: 500));
      final first = angles();
      expect(first, hasLength(5));
      await t.pump(const Duration(milliseconds: 340));
      final second = angles();
      expect(
        [
          for (int i = 0; i < 5; i++)
            if (first[i] != second[i]) i,
        ],
        [0, 1, 2, 4],
      );
      await t.pumpAndSettle();
      final end = angles();
      await t.pump(const Duration(seconds: 2));
      expect(angles(), end);
      expect(find.text('+3 000 Б'), findsOneWidget);
    },
  );
  testWidgets('Reduced motion shows the final award immediately', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: WelcomeAward(balance: 3000),
        ),
      ),
    );
    await t.pump();
    expect(find.text('+3 000 Б'), findsOneWidget);
  });

  testWidgets('Only the explicit registration award opens the welcome flow', (
    tester,
  ) async {
    expect(ProfileResponse.fromJson({'balance': 3000}).welcomeAward, 0);
    expect(ProfileResponse.fromJson({'welcomeAward': 3000}).welcomeAward, 3000);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    for (final code in ['ru', 'kk']) {
      appLanguageNotifier.value = code;
      await tester.pumpWidget(
        MaterialApp(home: WelcomeAward(key: ValueKey(code), balance: 3200)),
      );
      await tester.pumpAndSettle();
      expect(find.text('+3 000 Б'), findsOneWidget);
      expect(find.text('3 200 Б'), findsOneWidget);
      expect(tester.getSize(find.byType(SingleChildScrollView)).width, 360);
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.text('3 200 Б'), findsNWidgets(2));
      expect(
        find.text(code == 'ru' ? 'Продолжить' : 'Жалғастыру'),
        findsOneWidget,
      );
    }
  });
}
