import 'dart:io';
import 'dart:ui' as ui;
import 'package:bulka_bonus/main.dart';
import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PickupApi extends BulkaApiClient {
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
  for (final (lang, width) in [('ru', 390.0), ('kk', 320.0)]) {
    testWidgets('Pickup order summary and payment at $width in $lang', (
      tester,
    ) async {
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
      await tester.runAsync(_loadFonts);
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
      await tester.tap(find.byType(GradientButton).last);
      await tester.pumpAndSettle();
      await _capture(tester, 'pickup-$lang');
      expect(
        find.text(lang == 'ru' ? '1 товар · Самовывоз' : '2 тауар · Алып кету'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout-comment-input')),
        findsOneWidget,
      );
      final submit = find.byKey(const ValueKey('checkout-submit'));
      expect(tester.widget<GradientButton>(submit).onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('checkout-choose-card')));
      await tester.pumpAndSettle();
      await _capture(tester, 'methods-$lang');
      await tester.tap(find.byKey(const ValueKey('checkout-personal-account')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pickup-confirm-choice')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('checkout_select_time'.tr));
      await tester.pumpAndSettle();
      await _capture(tester, 'times-$lang');
      expect(find.byType(BottomSheet), findsAtLeastNWidgets(2));
      await tester.tap(find.text('continue_btn'.tr));
      await tester.pumpAndSettle();
      await _capture(tester, 'ready-$lang');
      if (lang == 'kk') expect(find.text('3 500 ₸'), findsOneWidget);
      expect(tester.widget<GradientButton>(submit).onPressed, isNotNull);
      await tester.enterText(
        find.byKey(const ValueKey('checkout-comment-input')),
        'Без пакета',
      );
      await tester.tap(find.text('19а ЖК Жасыл дала').last);
      await tester.pumpAndSettle();
      expect(find.text('19а, дом 11'), findsOneWidget);
      await tester.tap(find.byType(CloseButton).last);
      await tester.pumpAndSettle();
      expect(find.text('Без пакета'), findsOneWidget);
    });
  }
}

Future<void> _loadFonts() async {
  for (final entry in {
    'MontserratBold': 'assets/fonts/Montserrat-Bold-subset.ttf',
    'Montserrat': 'assets/fonts/Montserrat-Regular-subset.ttf',
    'MaterialIcons': 'assets/fonts/BulkaIcons.ttf',
  }.entries) {
    final loader = FontLoader(entry.key)..addFont(rootBundle.load(entry.value));
    await loader.load();
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  final directory = Platform.environment['BULKA_CHECKOUT_RENDER_DIR'];
  if (directory == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('checkout-ui-render')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File(
      '$directory/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
