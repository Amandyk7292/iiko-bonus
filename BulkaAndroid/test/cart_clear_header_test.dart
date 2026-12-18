import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final lang in ['ru', 'kk'])
    testWidgets('cart clear fits in narrow header $lang', (tester) async {
      SharedPreferences.setMockInitialValues({});
      appLanguageNotifier.value = lang;
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cart = CartProvider();
      await tester.runAsync(() async {
        await Future<void>.delayed(Duration.zero);
      });
      cart.addItem(
        productId: 'test',
        name: 'Кулич бездрожжевой 450гр',
        price: 1800,
        imageUrl: '',
      );
      final api = BulkaApiClient();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: cart,
          child: MaterialApp(
            theme: buildBulkaTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(1.4),
                padding: const EdgeInsets.only(bottom: 34),
                viewPadding: const EdgeInsets.only(bottom: 34),
              ),
              child: child!,
            ),
            home: Scaffold(
              extendBody: true,
              body: OrdersScreen(api: api, customer: null, onClose: () {}),
              bottomNavigationBar: FloatingNavBar(
                selectedIndex: 2,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = find.text('cart_clear'.tr);
      expect(label, findsOneWidget);
      expect(tester.widget<Text>(label).maxLines, 1);
      expect(
        tester.getRect(label).right,
        lessThan(tester.getRect(find.byIcon(Icons.close_rounded).first).left),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      cart.dispose();
    });
}
