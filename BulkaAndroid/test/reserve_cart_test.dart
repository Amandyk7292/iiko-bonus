import 'package:bulka_bonus/main.dart';
import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PickupApi extends BulkaApiClient {
  String bankStatus = 'pending';
  @override
  Future<Map<String, dynamic>> checkFortePaymentStatus(String id) async => {
    'status': bankStatus,
  };
  _PickupApi() {
    setSession(accessToken: 'fixture');
  }
  final at = DateTime.now().toUtc().add(const Duration(hours: 1));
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
  Future<List<String>> getRecommendationProductIds() async => [];
  @override
  Future<List<DeliveryAddress>> getCustomerAddresses() async => [];
  @override
  Future<bool> isFortePaymentAvailable() async => true;
  @override
  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async => [
    {'id': 'card', 'lastFour': '0920', 'brand': 'visa', 'isDefault': true},
  ];
  @override
  Future<Map<String, dynamic>> getPersonalAccount() async => {
    'enabled': true,
    'balance': 5000,
    'blocked': false,
  };
  @override
  Future<List<BakeryLocation>> getFulfillmentLocations() async => const [
    BakeryLocation(
      id: 'branch',
      name: '19а ЖК Жасыл дала',
      address: '19а, дом 11',
      city: 'Актау',
    ),
  ];
  @override
  Future<List<FulfillmentSlot>> getFulfillmentSlots({
    required String branchId,
    required String orderType,
    int days = 7,
    List<String> productIds = const [],
  }) async => [
    FulfillmentSlot(
      startsAt: at,
      endsAt: at.add(const Duration(hours: 1)),
      capacity: 10,
      remaining: 10,
      serverTime: at.subtract(const Duration(hours: 1)),
    ),
  ];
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
    expect(cartItems.first.containsKey('imageUrl'), isFalse);
    final amount = (1800 * (cartItems.first['quantity'] as num)).round();
    return {
      'success': true,
      'subtotal': amount,
      'discount': amount > 1800 ? 100 : 0,
      'deliveryFee': 0,
      'bonusAvailable': 0,
      'bonusMaximum': 0,
      'bonusSpent': 0,
      'total': amount > 1800 ? amount - 100 : amount,
    };
  }
}

void main() {
  for (final status in ['failed', 'expired', 'paid']) {
    const lang = 'ru', width = 390.0;
    testWidgets('Cart reserve to $status', (tester) async {
      appLanguageNotifier.value = lang;
      tester.view.physicalSize = Size(width, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        'selected_order_type': 'pickup',
        'selected_bakery_location': '19а ЖК Жасыл дала',
        'selected_bakery_location_id': 'branch',
      });
      final api = _PickupApi();
      final cart = CartProvider();
      await cart.restored;
      cart.addItem(
        productId: 'test',
        name: 'Муравейник десерт',
        price: 1800,
        imageUrl: '',
      );
      if (lang == 'kk') {
        cart.addItem(
          productId: 'test',
          name: 'Муравейник десерт',
          price: 1800,
          imageUrl: '',
        );
      }
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 300));
        cart.dispose();
        api.dispose();
        appLanguageNotifier.value = 'ru';
      });
      await PendingForteOperationStore.save(
        api,
        operationId: 'op',
        checkoutId: 'check',
        cartRevision: cart.checkoutRevision,
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('checkout-ui-render'),
          child: ChangeNotifierProvider.value(
            value: cart,
            child: MaterialApp(
              theme: buildBulkaTheme(),
              debugShowCheckedModeBanner: false,
              home: OrdersScreen(
                api: api,
                customer: Customer.fromJson({
                  'id': 'fixture',
                  'name': 'Тест',
                  'phone': '+77000000000',
                  'balance': 0,
                }),
                orderType: 'pickup',
                restoreCheckout: false,
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Товары в резерве за вами'), findsOneWidget);
      expect(find.text('Нет в наличии'), findsNothing);
      api.bankStatus = status;
      await tester.pump(const Duration(seconds: 13));
      await tester.pumpAndSettle();
      expect(await PendingForteOperationStore.load(api), isNull);
      expect(cart.items.isEmpty, status == 'paid');
      expect(find.text('Товары в резерве за вами'), findsNothing);
    });
  }
}
