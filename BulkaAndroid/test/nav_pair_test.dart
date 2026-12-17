import 'package:bulka_bonus/main.dart';
import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('navigation fills both edges and cart centered', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final cart = CartProvider();
    await cart.restored;
    for (final width in [320.0, 390.0, 430.0]) {
      for (int i = 0; i < 5; i++) {
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: cart,
            child: MaterialApp(
              theme: buildBulkaTheme(),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width,
                    child: FloatingNavBar(selectedIndex: i, onChanged: (_) {}),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        double x(int idx) =>
            tester.getCenter(find.byKey(ValueKey('nav-$idx'))).dx;
        expect(
          x(2),
          closeTo(tester.getCenter(find.byType(FloatingNavBar)).dx, .1),
        );
        final bar = tester.getRect(find.byType(FloatingNavBar));
        Rect slot(int i) => tester.getRect(find.byKey(ValueKey('nav-$i')));
        expect(slot(0).left - bar.left, closeTo(17, .1));
        expect(bar.right - slot(4).right, closeTo(17, .1));
        for (int j = 1; j < 5; j++) {
          expect(slot(j).left, closeTo(slot(j - 1).right, .1));
        }
        expect(tester.takeException(), isNull);
      }
    }
  });
}
