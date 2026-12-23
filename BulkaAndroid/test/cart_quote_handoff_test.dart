import 'dart:async';

import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _address = DeliveryAddress(
  id: 'home',
  title: 'Дом',
  house: '14',
  location: DeliveryLocation(
    city: 'Актау',
    address: '34 микрорайон',
    latitude: 43.65,
    longitude: 51.16,
  ),
);

class _CartQuoteApi extends BulkaApiClient {
  _CartQuoteApi() {
    setSession(accessToken: 'fixture');
  }
  final events = StreamController<Map<String, dynamic>>.broadcast();
  final courier = <Completer<Map<String, dynamic>>>[];
  Completer<void>? delay;
  int bonusCalls=0;
  @override
  Future<int> checkoutBonusBalance() async {
    bonusCalls++;
    if(delay!=null) await delay!.future;
    return 1000;
  }
  int previewCalls = 0, addressCalls = 0;
  String? rejection;
  @override
  Stream<Map<String, dynamic>> get customerEvents => events.stream;
  @override
  void trackEvent(
    String event, {
    String? productId,
    String? categoryId,
    String? branchId,
    String? orderId,
    Map<String, dynamic> properties = const {},
  }) {}
  @override
  Future<List<DeliveryAddress>> getCustomerAddresses() async {
    addressCalls++;
    return [_address];
  }

  @override
  Future<List<BakeryLocation>> getFulfillmentLocations() async => [];
  @override
  Future<List<String>> getRecommendationProductIds() async => [];
  @override
  Future<bool> isFortePaymentAvailable() async => true;
  @override
  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async => [
    {'id': 'card', 'lastFour': '1328', 'brand': 'visa', 'isDefault': true},
  ];
  Map<String, dynamic> result({int subtotal = 180, int? fee}) => {
    'success': true,
    'subtotal': subtotal,
    'discount': 0,
    'deliveryFee': fee,
    'total': subtotal + (fee ?? 0),
    'bonusAvailable': 1000,
    'bonusMaximum': subtotal * 3 ~/ 10,
    'bonusSpent': 0,
    'promoCode': '',
    if (fee != null) 'deliveryQuoteToken': 'signed-fixture',
  };
  @override
  Future<Map<String, dynamic>> quoteForteOrder({
    required List<Map<String, dynamic>> cartItems,
    String? orderType,
    String? branch,
    String? branchId,
    String? scheduledAt,
    String? preorderFulfillmentType,
    DeliveryAddress? deliveryAddress,
    String? promoCode,
    bool useBonuses = false,
    bool promotionPreview = false,
  }) async {
    expectSync(orderType, 'delivery');
    expectSync(deliveryAddress?.id, 'home');
    if (rejection != null) throw ApiException(rejection!, statusCode: 400);
    expectSync(useBonuses,false);
    if (promotionPreview) {
      previewCalls++;
      if (delay != null) await delay!.future;
      return result(
        subtotal: (180 * (cartItems.single['quantity'] as num)).round(),
      );
    }
    final pending = Completer<Map<String, dynamic>>();
    courier.add(pending);
    return pending.future;
  }
}

Future<({CartProvider cart, _CartQuoteApi api})> _open(
  WidgetTester tester, {
  String? rejection,
  Completer<void>? delay,
}) async {
  appLanguageNotifier.value = 'ru';
  SharedPreferences.setMockInitialValues({'selected_order_type': 'delivery'});
  tester.view.physicalSize = const Size(430, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = _CartQuoteApi()
    ..rejection = rejection
    ..delay = delay;
  final repository = AddressRepository(api: api);
  // Prime a customer-scoped cached address as the selection flow does.
  await repository.loadAddresses();
  api.addressCalls = 0;
  final cart = CartProvider();
  await cart.restored;
  cart.addItem(productId: 'bun', name: 'Булочка', price: 180, imageUrl: '');
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: cart,
      child: MaterialApp(
        theme: buildBulkaTheme(),
        home: OrdersScreen(
          api: api,
          customer: Customer.fromJson({
            'id': 'customer',
            'name': 'Тест',
            'phone': '+77000000100',
            'balance': 1000,
          }),
          orderType: 'delivery',
          restoreCheckout: false,
          onClose: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 250));
    await api.events.close();
    api.dispose();
    cart.dispose();
  });
  return (cart: cart, api: api);
}

void main() {
  testWidgets(
    'switch stays available while pricing and ignores late result when off',
    (tester) async {
      final delay = Completer<void>();
      final fixture = await _open(tester, delay: delay);
      final control = find.byKey(const ValueKey('cart-use-bonuses'));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('cart-use-bonuses')),
          matching: find.text('Рассчитываем…'),
        ),
        findsNothing,
      );
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('cart-use-bonuses')),
          matching: find.text('Рассчитываем…'),
        ),
        findsOneWidget,
      );
      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('cart-use-bonuses')),
          matching: find.text('Рассчитываем…'),
        ),
        findsNothing,
      );
      expect(fixture.api.bonusCalls,1);
      delay.complete();
      fixture.api.courier.single.complete(fixture.api.result(fee: 500));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(control).value, isFalse);
      expect(find.text('−54 ₸'), findsNothing);
    },
  );
  testWidgets('cart shows the rejected product instead of a generic error', (
    tester,
  ) async {
    await _open(tester, rejection: '«Муравейник десерт» сейчас недоступен');
    expect(find.text('«Муравейник десерт» сейчас недоступен.'), findsOneWidget);
    expect(find.text('Не удалось обновить сумму корзины.'), findsNothing);
    expect(find.byKey(const ValueKey('cart-sheet-handle')), findsNothing);
    expect(find.byTooltip('Закрыть'), findsOneWidget);
    expect(
      tester
          .widget<GradientButton>(
            find.widgetWithText(GradientButton, 'Оформить заказ'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('bonuses are ready before courier; checkout reuses signed quote', (
    tester,
  ) async {
    final fixture = await _open(tester);
    final api = fixture.api;
    final checkout = find.widgetWithText(GradientButton, 'Оформить заказ');
    // The amount is obtained from the server; courier remains deliberately pending.
    expect(api.previewCalls, 0);
    expect(api.courier, hasLength(1));
    expect(api.addressCalls, 0);
    expect(tester.widget<GradientButton>(checkout).onPressed, isNull);
    final spend = find.byKey(const ValueKey('cart-use-bonuses'));
    expect(tester.widget<SwitchListTile>(spend).value, isFalse);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('cart-use-bonuses')),
        matching: find.text('Рассчитываем…'),
      ),
      findsNothing,
    );
    expect(api.bonusCalls,0);
    await tester.tap(spend);
    expect(api.bonusCalls,1);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(spend).value, isTrue);
    expect(find.text('−54 ₸'), findsOneWidget);
    api.courier.single.complete(api.result(fee: 500));
    await tester.pumpAndSettle();
    expect(tester.widget<GradientButton>(checkout).onPressed, isNotNull);
    await tester.tap(checkout);
    await tester.pumpAndSettle();
    expect(find.text('Ваш заказ'), findsOneWidget);
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,
      false,
    );
    expect(find.text('626 ₸'), findsOneWidget);
    expect(
      tester
          .widget<GradientButton>(find.byKey(const ValueKey('checkout-submit')))
          .onPressed,
      isNotNull,
    );
    expect(api.previewCalls, 0);
    expect(api.courier, hasLength(1));
    expect(api.addressCalls, 0);
  });

  testWidgets('late courier response cannot unlock a changed basket', (
    tester,
  ) async {
    final fixture = await _open(tester);
    fixture.cart.setQuantity('bun', 2);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(fixture.api.courier, hasLength(2));
    fixture.api.courier.first.complete(fixture.api.result(fee: 500));
    await tester.pumpAndSettle();
    final checkout = find.widgetWithText(GradientButton, 'Оформить заказ');
    expect(tester.widget<GradientButton>(checkout).onPressed, isNull);
    fixture.api.courier.last.complete(
      fixture.api.result(subtotal: 360, fee: 700),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<GradientButton>(checkout).onPressed, isNotNull);
    expect(find.text('700 ₸'), findsOneWidget);
  });
}
