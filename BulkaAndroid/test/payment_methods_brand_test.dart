import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PaymentMethodsApi extends BulkaApiClient {
  String? selected;
  bool reject = false;
  @override
  Future<bool> isFortePaymentAvailable() async => true;
  @override
  Future<void> setDefaultFortePaymentMethod(String methodId) async {
    if (reject) throw StateError('failed');
    selected = methodId;
  }

  @override
  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async => const [
    {
      'id': 'visa-card',
      'brand': 'visa',
      'lastFour': '3803',
      'expMonth': 10,
      'expYear': 2026,
      'isDefault': true,
    },
    {
      'id': 'mastercard-card',
      'brand': 'mastercard',
      'lastFour': '1328',
      'expMonth': 12,
      'expYear': 2028,
      'isDefault': false,
    },
  ];
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('saved cards show the payment network mark', (tester) async {
    appLanguageNotifier.value = 'ru';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: PaymentMethodsScreen(api: _PaymentMethodsApi()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('payment-brand-visa')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('payment-brand-mastercard')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('payment-brand-generic')), findsNothing);
  });

  for (final locale in ['ru', 'kk']) {
    testWidgets(
      'primary card switches and rolls back on error at 320px ($locale)',
      (tester) async {
        appLanguageNotifier.value = locale;
        final api = _PaymentMethodsApi();
        await tester.binding.setSurfaceSize(const Size(320, 660));
        addTearDown(() async {
          await tester.binding.setSurfaceSize(null);
          appLanguageNotifier.value = 'ru';
          api.dispose();
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: buildBulkaTheme(),
            home: PaymentMethodsScreen(api: api),
          ),
        );
        await tester.pumpAndSettle();
        final primary = find.byKey(const ValueKey('saved-card-primary'));
        expect(
          find.descendant(of: primary, matching: find.textContaining('3803')),
          findsOneWidget,
        );
        Future<void> select(String id) async {
          await tester.tap(find.byKey(ValueKey('saved-card-options-$id')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('payment_methods_make_default'.tr));
          await tester.pumpAndSettle();
        }

        await select('mastercard-card');
        expect(api.selected, 'mastercard-card');
        expect(
          find.descendant(of: primary, matching: find.textContaining('1328')),
          findsOneWidget,
        );
        final mini = find.byKey(const ValueKey('saved-card-thumbnail'));
        expect(tester.getSize(mini), const Size(59, 41));
        final visa = tester.widget<Text>(
          find.descendant(
            of: mini,
            matching: find.byKey(const ValueKey('payment-brand-visa')),
          ),
        );
        expect(visa.style?.color, Colors.white);
        expect(find.text('Visa •••• 3803'), findsOneWidget);
        api.reject = true;
        await select('visa-card');
        expect(
          find.descendant(of: primary, matching: find.textContaining('1328')),
          findsOneWidget,
        );
        expect(find.text('payment_methods_update_error'.tr), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'gold reflection repeats every 5 seconds and respects reduced motion',
    (tester) async {
      final api = _PaymentMethodsApi();
      final reduce = ValueNotifier(false);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ValueListenableBuilder<bool>(
            valueListenable: reduce,
            builder: (context, value, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: value),
              child: PaymentMethodsScreen(api: api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final key = find.byKey(const ValueKey('saved-card-sheen'));
      final dynamic painter = tester
          .widget<CustomPaint>(key)
          .foregroundPainter!;
      final Animation<double> sweep = painter.sweep;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 440));
      await tester.pump(const Duration(milliseconds: 220));
      expect(sweep.value, inExclusiveRange(0, 1));
      for (var cycle = 0; cycle < 2; cycle++) {
        await tester.pump(const Duration(milliseconds: 4770));
        expect(sweep.value, 1);
        await tester.pump(const Duration(milliseconds: 10));
        await tester.pump(const Duration(milliseconds: 220));
        expect(sweep.value, inExclusiveRange(0, 1));
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 6));
      expect(sweep.value, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      reduce.value = true;
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      expect(sweep.value, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      api.dispose();
      reduce.dispose();
    },
  );
}
