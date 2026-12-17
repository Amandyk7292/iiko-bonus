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
    'bonusMaximum': subtotal ~/ 2,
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
    expectSync(useBonuses,false);
    expectSync(orderType, 'delivery');
    expectSync(deliveryAddress?.id, 'home');
    if (rejection != null) throw ApiException(rejection!, statusCode: 400);
    if (promotionPreview) {
      previewCalls++;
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
}) async {
  appLanguageNotifier.value = 'ru';
  SharedPreferences.setMockInitialValues({'selected_order_type': 'delivery'});
  tester.view.physicalSize = const Size(430, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = _CartQuoteApi()..rejection = rejection;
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
        home: MainShell(
          api: api,
          customer: Customer.fromJson({
            'id': 'customer',
            'name': 'Тест',
            'phone': '+77000000100',
            'balance': 1000,
          }),
          transactions: const [],
          onLogout: () async {},
          onRefreshProfile: () async {},
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  expect(api.previewCalls, 0);
  expect(api.courier, isEmpty);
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
  testWidgets('no delivery bonus preview before switch', (
    tester,
  ) async {
    final fixture = await _open(tester);
    expect(fixture.api.previewCalls, 0);
    expect(fixture.api.courier, hasLength(1));
  });
}
