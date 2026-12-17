import 'dart:convert';
import 'dart:async';

import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SuggestionApi extends BulkaApiClient {
  _SuggestionApi(http.Client client) : super(client: client);
  final events = StreamController<Map<String, dynamic>>.broadcast();
  @override
  Stream<Map<String, dynamic>> get customerEvents => events.stream;
}

void main() {
  testWidgets('inventory updates remove sold-out recommendations', (
    tester,
  ) async {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({
      'selected_order_type': 'pickup',
      'selected_bakery_location_id_pickup': 'branch-one',
    });
    var inStock = true;
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({
          'success': true,
          'products': [
            {
              'id': 'bun',
              'name': 'Булочка',
              'price': 180,
              'availableQuantity': inStock ? 1 : 0,
              'onlineOrderable': inStock,
              'inStopList': !inStock,
            },
            {'id': 'stopped', 'name': 'Стоп', 'price': 100, 'inStopList': true},
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    final api = _SuggestionApi(client);
    final cart = CartProvider();
    await cart.restored;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: cart,
        child: MaterialApp(
          theme: buildBulkaTheme(),
          home: OrdersScreen(api: api, customer: null, onClose: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('empty-cart-handle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('cart-popular-product-bun')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cart-popular-product-stopped')),
      findsNothing,
    );
    cart.addItem(productId: 'bun', name: 'Булочка', price: 180, imageUrl: '');
    await tester.pumpAndSettle();
    inStock = false;
    api.events.add({
      'type': 'client.data.changed',
      'data': {
        'domains': ['menu'],
        'inventory': true,
        'branchId': 'branch-one',
      },
    });
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('cart-popular-product-bun')),
      findsNothing,
    );
    expect(cart.items['bun']?.isStopListed, true);
    expect(find.text('Нет в наличии'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    api.dispose();
    cart.dispose();
  });

  testWidgets('empty cart shows clear copy and three popular products', (
    tester,
  ) async {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({
      'selected_order_type': 'pickup',
      'selected_bakery_location_id_pickup': 'branch-one',
    });
    var catalogOpens = 0;
    final openedProducts = <String>[];
    final client = MockClient((request) async {
      final payload = request.url.path == '/api/guest/menu'
          ? {
              'success': true,
              'products': [
                for (var index = 1; index <= 4; index++)
                  {
                    'id': 'popular-$index',
                    'name': 'Популярный товар $index',
                    'price': 100 * index,
                    'imageUrl': '',
                    'onlineOrderable': true,
                  },
              ],
            }
          : {'success': true};
      return http.Response(
        jsonEncode(payload),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);
    final cart = CartProvider();
    await cart.restored;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: cart,
        child: MaterialApp(
          theme: buildBulkaTheme(),
          home: OrdersScreen(
            api: BulkaApiClient(client: client),
            customer: null,
            onExplore: () => catalogOpens++,
            onOpenProduct: openedProducts.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
    final emptyState = find.byKey(const ValueKey('cart-empty-state'));
    expect(tester.widget(emptyState), isA<Padding>());
    final illustration = tester.widget<Image>(
      find.descendant(of: emptyState, matching: find.byType(Image)),
    );
    expect(
      illustration.image,
      const AssetImage('assets/brand/cart_empty_basket.webp'),
    );
    expect(find.text('Корзина пока пуста'), findsOneWidget);
    expect(find.text('Ой!'), findsNothing);
    expect(find.text('Ничего не найдено!'), findsNothing);
    expect(find.byKey(const ValueKey('cart-popular-products')), findsOneWidget);
    for (var index = 1; index <= 3; index++) {
      expect(
        find.byKey(ValueKey('cart-popular-product-popular-$index')),
        findsOneWidget,
      );
    }
    expect(
      find.byKey(const ValueKey('cart-popular-product-popular-4')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('cart-popular-photo-popular-1')),
    );
    expect(openedProducts, ['popular-1']);
    expect(catalogOpens, 0);
    await tester.tap(find.byKey(const ValueKey('cart-popular-name-popular-2')));
    expect(openedProducts, ['popular-1', 'popular-2']);
    await tester.tap(find.text('Перейти в каталог').first);
    expect(catalogOpens, 1);
    // Price/background do nothing, while + adds without opening details/auth.
    await tester.tap(find.text('100 ₸'));
    expect(openedProducts, ['popular-1', 'popular-2']);
    await tester.tap(find.byKey(const ValueKey('cart-popular-add-popular-1')));
    expect(cart.getQuantity('popular-1'), 1);
    expect(openedProducts, ['popular-1', 'popular-2']);
    await tester.pumpWidget(const SizedBox.shrink());
    cart.dispose();
  });

  testWidgets(
    'selected branch hides suggestions when everything is unavailable',
    (tester) async {
      appLanguageNotifier.value = 'ru';
      SharedPreferences.setMockInitialValues({
        'selected_order_type': 'pickup',
        'selected_bakery_location_id_pickup':
            '62fa7ada-3d67-4f85-bb37-5b13f0e1345c',
      });
      final client = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'success': true,
            'products': [
              for (var index = 1; index <= 3; index++)
                {
                  'id': 'branch-$index',
                  'name': 'Товар точки $index',
                  'price': 500 + index,
                  'onlineOrderable': false,
                  'inStopList': true,
                  'availableQuantity': 0,
                },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      addTearDown(client.close);
      final cart = CartProvider();
      await cart.restored;

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: cart,
          child: MaterialApp(
            theme: buildBulkaTheme(),
            home: OrdersScreen(
              api: BulkaApiClient(client: client),
              customer: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('cart-popular-products')), findsNothing);
      expect(
        find.byKey(const ValueKey('cart-popular-product-branch-1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('cart-popular-product-branch-3')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      cart.dispose();
    },
  );
}
