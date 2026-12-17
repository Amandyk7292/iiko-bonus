import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tier cache preserves custom artwork and tier code', () {
    final tier = Tier.fromJson({
      'name': 'Платина',
      'code': 'platinum',
      'percent': 5,
      'backgroundImageUrl': 'https://images.example.test/custom.webp',
    });
    final restored = Tier.fromJson(tier.toJson());
    expect(restored.code, 'platinum');
    expect(
      restored.backgroundImageUrl,
      'https://images.example.test/custom.webp',
    );
    expect(Tier.fromJson({'name': 'Бронза'}).backgroundImageUrl, isNull);
  });

  for (final code in ['bronze', 'silver', 'gold', 'platinum']) {
    testWidgets(
      '$code remains readable at narrow width with large text and unavailable image',
      (tester) async {
        appLanguageNotifier.value = 'ru';
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final tier = Tier.fromJson({
          'name': 'Очень длинное название уровня',
          'code': code,
          'percent': 5,
          'level': 3,
          'allTiers': [
            {'name': 'Бронза', 'percent': 3},
            {'name': 'Серебро', 'percent': 4},
            {'name': 'Очень длинное название уровня', 'percent': 5},
          ],
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: LoyaltyTierCard(tier: tier),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('5%'), findsWidgets);
        final title = tester.widget<Text>(
          find.textContaining('Очень длинное название уровня').first,
        );
        expect(title.style?.color, const Color(0xFFFFF5DC));
        final gradients = tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: find.byType(LoyaltyTierCard),
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((box) => box.decoration)
            .whereType<BoxDecoration>()
            .map((box) => box.gradient)
            .whereType<LinearGradient>();
        final expected = switch (code) {
          'bronze' => const Color(0xFFE69B60),
          'silver' => const Color(0xFFC3CEDB),
          _ => const Color(0xFFFFCC46),
        };
        expect(gradients.any((g) => g.colors.first == expected), isTrue);
        expect(
          find.byKey(const ValueKey('loyalty-personal-account')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('loyalty-card-logo')), findsNothing);
      },
    );
  }
  testWidgets('wallet follows profile changes and respects reduced motion', (
    tester,
  ) async {
    appLanguageNotifier.value = 'ru';
    Widget profile(Tier? tier) => MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: LoyaltyTierCard(
            tier: tier,
            cashbackPercent: 2,
            bonusBalance: 997859,
            personalAccountBalance: 15410,
          ),
        ),
      ),
    );
    await tester.pumpWidget(profile(null));
    expect(find.text('Кешбэк 2%'), findsOneWidget);
    await tester.pumpWidget(
      profile(Tier.fromJson({'name': 'Родной', 'percent': 7})),
    );
    expect(find.text('Кешбэк 7%'), findsOneWidget);
    expect(find.text('Кешбэк 2%'), findsNothing);
    expect(find.text('997 859 Б'), findsOneWidget);
    expect(find.text('15 410 ₸'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(LoyaltyTierCard),
        matching: find.byType(TweenAnimationBuilder<double>),
      ),
      findsNothing,
    );
  });
}
