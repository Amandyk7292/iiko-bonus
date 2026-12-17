import 'helpers/selected_bakery_locations.dart';
import 'dart:async';
import 'dart:convert';

import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({
      'selected_bakery_location_id_pickup': 'branch-one',
      'selected_bakery_location_pickup': 'Филиал',
    });
  });

  testWidgets('catalog asks for a bakery instead of showing skeletons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    var menuRequests = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/guest/locations')) {
        return selectedBakeryLocationsResponse();
      }
      if (request.url.path.endsWith('/api/guest/menu')) menuRequests++;
      return http.Response(
        jsonEncode({'success': true}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: Scaffold(
            extendBody: true,
            bottomNavigationBar: const SizedBox(
              height: 88,
              child: ColoredBox(color: Colors.white),
            ),
            body: CatalogScreen(api: BulkaApiClient(client: client)),
          ),
        ),
      ),
    );
    // The nearby radar keeps animating until a branch is selected.
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.byKey(const ValueKey('catalog-select-bakery-state')),
      findsOneWidget,
    );
    expect(find.text('Пекарни рядом'), findsOneWidget);
    expect(find.text('Найти ближайшую'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('catalog-skeleton-categories')),
      findsNothing,
    );
    expect(menuRequests, 0);
    expect(find.byIcon(Icons.storefront_rounded), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    // The nearby radar keeps animating until a branch is selected.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final button = find.descendant(
      of: find.byKey(const ValueKey('catalog-select-bakery-state')),
      matching: find.text('Выбрать вручную'),
    );
    expect(button.hitTestable(), findsOneWidget);
    expect(tester.getBottomRight(button).dy, lessThanOrEqualTo(520 - 88));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('search and categories stay pinned while products scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/guest/locations')) {
        return selectedBakeryLocationsResponse();
      }
      if (request.url.path.endsWith('/api/guest/menu')) {
        expect(request.url.queryParameters['orderType'], 'pickup');
      }
      final payload = request.url.path.endsWith('/api/guest/menu')
          ? {
              'success': true,
              'categories': List.generate(
                12,
                (index) => {
                  'id': 'category-$index',
                  'name': 'Категория $index',
                  'imageUrl': '',
                },
              ),
              'products': List.generate(
                12,
                (index) => {
                  'id': 'product-$index',
                  'categoryId': 'category-$index',
                  'name': 'Товар $index',
                  'price': 500 + index,
                  'imageUrl': '',
                  'onlineOrderable': true,
                },
              ),
            }
          : {'success': true};
      return http.Response(
        jsonEncode(payload),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: CatalogScreen(api: BulkaApiClient(client: client)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final firstCategory = find.byKey(
      const ValueKey('catalog-product-image-product-0'),
    );
    final search = find.byKey(const ValueKey('catalog-sticky-search'));
    final scrollView = find.byType(CustomScrollView);
    expect(firstCategory, findsOneWidget);
    expect(search, findsOneWidget);
    expect(
      find.byKey(const ValueKey('catalog-category-strip')),
      findsOneWidget,
    );
    final categoryY = tester
        .getTopLeft(find.byKey(const ValueKey('catalog-category-strip')))
        .dy;

    await tester.drag(scrollView, const Offset(0, -700));
    await tester.pumpAndSettle();
    final firstSearchY = tester.getCenter(search).dy;

    await tester.drag(scrollView, const Offset(0, -500));
    await tester.pumpAndSettle();
    final secondSearchY = tester.getCenter(search).dy;

    expect(secondSearchY, moreOrLessEquals(firstSearchY, epsilon: 0.5));
    expect(firstSearchY, lessThan(150));
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('catalog-category-strip')))
          .dy,
      closeTo(categoryY, 0.1),
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'products open immediately and categories navigate the same page',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final client = MockClient((request) async {
        if (request.url.path.endsWith('/api/guest/locations')) {
          return selectedBakeryLocationsResponse();
        }
        final payload = request.url.path.endsWith('/api/guest/menu')
            ? {
                'success': true,
                'categories': [
                  {'id': 'buns', 'name': 'Булочки', 'imageUrl': ''},
                  {'id': 'drinks', 'name': 'Напитки', 'imageUrl': ''},
                ],
                'products': [
                  {
                    'id': 'bun-1',
                    'categoryId': 'buns',
                    'name': 'Плюшка',
                    'price': 500,
                    'imageUrl': '',
                    'onlineOrderable': true,
                  },
                  {
                    'id': 'bun-2',
                    'categoryId': 'buns',
                    'name': 'Слойка',
                    'price': 600,
                    'imageUrl': '',
                    'onlineOrderable': false,
                  },
                  {
                    'id': 'drink-1',
                    'categoryId': 'drinks',
                    'name': 'Капучино',
                    'price': 900,
                    'imageUrl': '',
                    'onlineOrderable': false,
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

      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: CatalogScreen(
              api: BulkaApiClient(client: client),
              cashbackPercent: 5,
              hasSelectedOrderType: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('catalog-category-grid')), findsNothing);
      expect(
        find.byKey(const ValueKey('catalog-category-strip')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('catalog-product-image-bun-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('catalog-results-filter')),
        findsOneWidget,
      );
      final search = find.byKey(const ValueKey('catalog-sticky-search'));
      final source = find.byKey(
        const ValueKey('catalog-fulfillment-banner-pickup'),
      );
      expect(
        tester.getBottomLeft(source).dy,
        lessThan(tester.getTopLeft(search).dy),
      );
      final photo = find.byKey(const ValueKey('catalog-product-image-bun-1'));
      final add = find.byKey(const ValueKey('catalog-image-add')).first;
      expect(
        tester.getBottomLeft(photo).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Плюшка')).dy),
      );
      expect(
        tester.getBottomLeft(find.text('Плюшка')).dy,
        lessThan(tester.getTopLeft(find.text('500 ₸')).dy),
      );
      expect(
        tester.getBottomLeft(find.text('500 ₸')).dy,
        lessThan(tester.getTopLeft(add).dy),
      );
      expect(
        tester.getSize(add).width,
        closeTo(tester.getSize(photo).width - 22, 0.1),
      );
      expect(
        find.descendant(of: add, matching: find.text('В корзину')),
        findsOneWidget,
      );
      final field = tester.widget<TextField>(search);
      expect(field.autofillHints, isEmpty);
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      await tester.enterText(search, 'zzzzzzz');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('Ничего не нашли'), findsOneWidget);
      await tester.tap(find.text('Открыть меню'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      await tester.enterText(search, 'плю');
      await tester.pumpAndSettle();
      expect(find.text('Результаты поиска'), findsOneWidget);
      expect(find.text('Слойка'), findsNothing);
      expect(
        find.byKey(const ValueKey('catalog-fulfillment-banner-pickup')),
        findsOneWidget,
      );
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('catalog-category-chip-Булочки')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('catalog-category-page-Булочки')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('catalog-products-list')),
        findsOneWidget,
      );
      expect(find.text('Плюшка'), findsOneWidget);
      expect(find.text('Слойка'), findsOneWidget);
      final image = find.byKey(const ValueKey('catalog-product-image-bun-1'));
      expect(
        find.ancestor(of: image, matching: find.byType(RepaintBoundary)),
        findsWidgets,
      );
      final cashback = find.text('475 ₸ с кешбэком');
      expect(cashback, findsOneWidget);
      final mask = find
          .ancestor(of: cashback, matching: find.byType(ShaderMask))
          .first;
      final before = tester.widget<ShaderMask>(mask);
      final bounds = tester.getRect(cashback);
      final label = tester.widget<Text>(cashback);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 420));
      expect(tester.widget<ShaderMask>(mask), isNot(same(before)));
      expect(tester.widget<Text>(cashback), same(label));
      expect(tester.getRect(cashback), bounds);
      final price = tester.widget<Text>(find.text('500 ₸'));
      expect(price.style?.fontFamily, 'Montserrat');
      expect(price.style?.fontWeight, FontWeight.w700);
      await tester.tap(find.byKey(const ValueKey('catalog-favorite-bun-1')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Удалить из избранного'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('catalog-results-filter')));
      await tester.pumpAndSettle();
      expect(find.text('Сортировка'), findsOneWidget);
      expect(find.text('Наличие'), findsNothing);
      expect(find.textContaining('Показать · '), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('catalog-filter-apply')));
      await tester.pumpAndSettle();
      expect(find.text('Плюшка'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final saved in [true, false]) {
    testWidgets(
      'pickup skips the order type prompt after choosing a branch; saved=$saved',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        if (!saved) SharedPreferences.setMockInitialValues({});
        var homeRequests = 0;
        var confirmations = 0;

        final client = MockClient((request) async {
          if (request.url.path.endsWith('/api/guest/locations')) {
            return selectedBakeryLocationsResponse();
          }
          if (request.url.path == '/api/public/product-options/summary') {
            return http.Response(
              '{"success":true,"products":{"bun-1":false}}',
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          final payload = request.url.path.endsWith('/api/guest/menu')
              ? {
                  'success': true,
                  'categories': [
                    {'id': 'buns', 'name': 'Булочки', 'imageUrl': ''},
                  ],
                  'products': [
                    {
                      'id': 'bun-1',
                      'categoryId': 'buns',
                      'name': 'Плюшка',
                      'price': 500,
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

        await tester.pumpWidget(
          MaterialApp(
            theme: buildBulkaTheme(),
            home: ChangeNotifierProvider(
              create: (_) => CartProvider(),
              child: CatalogScreen(
                api: BulkaApiClient(client: client)
                  ..setSession(accessToken: 'fixture-token'),
                onRequestOrderType: () => homeRequests++,
                onConfirmOrderType: () => confirmations++,
              ),
            ),
          ),
        );
        // The pickup prompt has a continuously animated radar.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));

        if (!saved) {
          await tester.tap(
            find.byKey(const ValueKey('catalog-fulfillment-banner-pickup')),
          );
          // City selection also animates the radar continuously.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          final city = find.text('Актау').first;
          expect(city.hitTestable(), findsOneWidget);
          await tester.tap(city);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Филиал').first);
          await tester.pumpAndSettle();
          final prefs = await SharedPreferences.getInstance();
          expect(prefs.getString('selected_order_type'), 'pickup');
          expect(confirmations, 1);
        }

        final categoryCard = find.byKey(
          const ValueKey('catalog-category-chip-Булочки'),
        );
        await tester.ensureVisible(categoryCard);
        await tester.tap(categoryCard);
        await tester.pumpAndSettle();

        final addButton = find.byKey(const ValueKey('catalog-image-add')).first;
        await tester.ensureVisible(addButton);
        await tester.tap(addButton);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(
          Provider.of<CartProvider>(
            tester.element(find.byType(CatalogScreen)),
            listen: false,
          ).itemCount,
          1,
        );
        expect(homeRequests, 0);
      },
    );
  }

  testWidgets('catalog shows placeholders while the menu is loading', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final menuResponse = Completer<http.Response>();

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/guest/locations')) {
        return selectedBakeryLocationsResponse();
      }
      if (request.url.path.endsWith('/api/guest/menu')) {
        return menuResponse.future;
      }
      return http.Response(
        jsonEncode({'success': true}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: CatalogScreen(api: BulkaApiClient(client: client)),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('catalog-category-skeleton-strip')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('catalog-skeleton-categories')),
      findsOneWidget,
    );
    final loadingCardSize = tester.getSize(
      find.byKey(const ValueKey('catalog-skeleton-category-0')),
    );
    final banner = find.byKey(
      const ValueKey('catalog-fulfillment-banner-pickup'),
    );
    final loadingBannerTop = tester.getTopLeft(banner).dy;
    final pill = tester.getRect(
      find.byKey(const ValueKey('catalog-loading-all')),
    );

    menuResponse.complete(_menuResponse('pickup'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('catalog-skeleton-categories')),
      findsNothing,
    );
    final loadedCardSize = tester.getSize(
      find.byKey(const ValueKey('catalog-product-image-pickup-product')),
    );
    expect(loadingCardSize.width, closeTo(loadedCardSize.width, 0.01));
    expect(tester.getTopLeft(banner).dy, closeTo(loadingBannerTop, 0.01));
    expect(
      tester.getRect(find.text('Все')).center.dy,
      closeTo(pill.center.dy, 1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('fulfillment banner keeps the full address in a tooltip', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const bakeryAddress =
        'ЖК Акеспе, 17-й микрорайон, дом 24, вход со стороны парковки';
    SharedPreferences.setMockInitialValues({
      'selected_order_type': 'pickup',
      'selected_bakery_location_pickup': bakeryAddress,
      'selected_bakery_location_id_pickup': 'branch-one',
    });

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/guest/locations')) {
        return selectedBakeryLocationsResponse();
      }
      if (request.url.path.endsWith('/api/guest/menu')) {
        return _menuResponse('pickup');
      }
      return http.Response(
        jsonEncode({'success': true}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: CatalogScreen(
            api: BulkaApiClient(client: client),
            orderType: 'pickup',
            hasSelectedOrderType: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('catalog-fulfillment-banner-pickup')),
      findsOneWidget,
    );
    final addressText = tester.widget<Text>(find.textContaining(bakeryAddress));
    expect(addressText.maxLines, 1);
    expect(addressText.overflow, TextOverflow.ellipsis);
    expect(find.byTooltip(addressText.data!), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add action becomes quantity control without a floating cart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/guest/locations')) {
        return selectedBakeryLocationsResponse();
      }
      if (request.url.path == '/api/public/product-options/summary') {
        return http.Response(
          '{"success":true,"products":{"bun-1":false}}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      final payload = request.url.path.endsWith('/api/guest/menu')
          ? {
              'success': true,
              'categories': [
                {'id': 'buns', 'name': 'Булочки', 'imageUrl': ''},
              ],
              'products': [
                {
                  'id': 'bun-1',
                  'categoryId': 'buns',
                  'name': 'Плюшка',
                  'price': 500,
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

    final active = ValueNotifier(true);
    addTearDown(active.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: ValueListenableBuilder<bool>(
            valueListenable: active,
            builder: (_, value, child) =>
                CartFlightScope(active: value, child: child!),
            child: Scaffold(
              extendBody: true,
              bottomNavigationBar: FloatingNavBar(
                selectedIndex: 1,
                onChanged: (_) {},
              ),
              body: CatalogScreen(
                api: BulkaApiClient(client: client)
                  ..setSession(accessToken: 'fixture-token'),
                hasSelectedOrderType: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final categoryCard = find.byKey(
      const ValueKey('catalog-category-chip-Булочки'),
    );
    await tester.ensureVisible(categoryCard);
    await tester.tap(categoryCard);
    await tester.pumpAndSettle();

    final addButton = find.byKey(const ValueKey('catalog-image-add')).first;
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    final confirmation = find.byKey(const ValueKey('catalog-cart-flight'));
    expect(confirmation, findsOneWidget);
    final quantityControl = find.byKey(const ValueKey('catalog-quantity'));
    expect(quantityControl, findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-mini-cart')), findsNothing);
    expect(
      find.descendant(of: quantityControl, matching: find.text('1')),
      findsOneWidget,
    );

    final increase = find.descendant(
      of: quantityControl,
      matching: find.byIcon(Icons.add_rounded),
    );
    await tester.tap(increase);
    await tester.pump();
    expect(confirmation, findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 600));
    expect(confirmation, findsOneWidget);
    await tester.pumpAndSettle();
    expect(confirmation, findsNothing);
    expect(
      find.descendant(of: quantityControl, matching: find.text('2')),
      findsOneWidget,
    );
    expect(find.text('Перейти в корзину'), findsNothing);
    final decrease = find.descendant(
      of: quantityControl,
      matching: find.byIcon(Icons.remove_rounded),
    );
    await tester.tap(decrease);
    await tester.pump();
    final fromCart = tester.getCenter(confirmation);
    expect(fromCart.dy, greaterThan(700));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.getCenter(confirmation).dy, lessThan(fromCart.dy));
    active.value = false;
    await tester.pump();
    expect(confirmation, findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('late pickup response cannot replace the delivery catalog', (
    tester,
  ) async {
    const address = DeliveryAddress(
      id: 'delivery-home',
      house: '1',
      title: 'Дом',
      location: DeliveryLocation(
        city: 'Актау',
        address: 'Адрес',
        latitude: 43.65,
        longitude: 51.16,
      ),
    );
    SharedPreferences.setMockInitialValues({
      'selected_bakery_location_id_pickup': 'branch-one',
      'selected_bakery_location_pickup': 'Филиал',
      'selected_bakery_location_id_delivery': 'branch-one',
      'selected_bakery_location_delivery': 'Филиал',
    });
    final pickupResponse = Completer<http.Response>();
    final requestedTypes = <String>[];
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/api/guest/locations')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'locations': [
              {
                'id': 'branch-one',
                'name': 'Филиал',
                'address': 'Адрес',
                'city': 'Актау',
                'deliveryEnabled': true,
                'latitude': 43.65,
                'longitude': 51.16,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (!request.url.path.endsWith('/api/guest/menu')) {
        return http.Response(
          jsonEncode({'success': true}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      final orderType = request.url.queryParameters['orderType'] ?? '';
      requestedTypes.add(orderType);
      if (orderType == 'pickup') return pickupResponse.future;
      return _menuResponse(orderType);
    });
    addTearDown(client.close);
    final api = BulkaApiClient(client: client);
    await AddressRepository(api: api).saveAddress(address);

    Widget catalog(String orderType, int revision) => MaterialApp(
      theme: buildBulkaTheme(),
      home: ChangeNotifierProvider(
        create: (_) => CartProvider(),
        child: CatalogScreen(
          api: api,
          orderType: orderType,
          selectionRevision: revision,
        ),
      ),
    );

    await tester.pumpWidget(catalog('pickup', 0));
    for (
      var attempt = 0;
      attempt < 10 && !requestedTypes.contains('pickup');
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(requestedTypes, contains('pickup'));

    await tester.pumpWidget(catalog('delivery', 1));
    await tester.pumpAndSettle();
    final categoryCard = find.byKey(
      const ValueKey('catalog-category-chip-Булочки'),
    );
    await tester.ensureVisible(categoryCard);
    await tester.tap(categoryCard);
    await tester.pumpAndSettle();
    expect(find.text('Товар delivery'), findsOneWidget);

    pickupResponse.complete(_menuResponse('pickup'));
    await tester.pumpAndSettle();
    expect(find.text('Товар delivery'), findsOneWidget);
    expect(find.text('Товар pickup'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

http.Response _menuResponse(String orderType) => http.Response(
  jsonEncode({
    'success': true,
    'categories': [
      {'id': 'buns', 'name': 'Булочки', 'imageUrl': ''},
    ],
    'products': [
      {
        'id': '$orderType-product',
        'categoryId': 'buns',
        'name': 'Товар $orderType',
        'price': 500,
        'imageUrl': '',
        'onlineOrderable': true,
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
