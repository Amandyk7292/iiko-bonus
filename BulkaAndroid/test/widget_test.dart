import 'pump_transition.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:bulka_bonus/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bulka_bonus/core/cart_provider.dart';

class _RestoredGuestStaffSession extends StaffAccountSession {
  @override
  Future<void> restore() async {}
}

void main() {
  setUp(() {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('all translations contain ru, kk and en values', () {
    expect(translationValidationErrors(), isEmpty);
  });

  test('delivery minimum errors retain the amount in every app language', () {
    final expected = {
      'ru': 'Минимальная сумма заказа для доставки — 2 000 ₸.',
      'kk': 'Жеткізуге арналған тапсырыстың ең төменгі сомасы — 2 000 ₸.',
    };
    for (final entry in expected.entries) {
      appLanguageNotifier.value = entry.key;
      expect(
        localizeErrorMessage(
          ApiException('Минимальная сумма доставки — 2\u00a0000 ₸'),
        ),
        entry.value,
      );
    }
  });

  test('fulfillment slots use branch time instead of the device timezone', () {
    final slot = FulfillmentSlot.fromJson(
      {
        'startsAt': '2026-07-27T16:00:00.000Z',
        'endsAt': '2026-07-27T17:00:00.000Z',
        'capacity': 20,
        'remaining': 19,
      },
      timezoneOffsetMinutes: 300,
      serverTime: DateTime.parse('2026-07-27T15:22:00.000Z'),
    );

    expect(slot.startsAt.isUtc, isTrue);
    expect(slot.branchStartsAt.hour, 21);
    expect(slot.branchEndsAt.hour, 22);
    expect(slot.branchServerTime.hour, 20);
  });

  test('Forte checkout sends the selected language to its WebView', () {
    expect(forteCheckoutAcceptLanguage('ru'), startsWith('ru-RU'));
    expect(forteCheckoutAcceptLanguage('kk'), startsWith('kk-KZ'));
    expect(forteCheckoutAcceptLanguage('en'), startsWith('ru'));
    expect(forteCheckoutAcceptLanguage('unknown'), startsWith('ru-RU'));
  });

  test('Forte checkout accepts only the legacy bank page or Bulka widget', () {
    expect(
      isAllowedForteCheckoutUri(
        Uri.parse(
          'https://ecom.fortebank.com/flex/?id=1000001918261&password=test123',
        ),
      ),
      isTrue,
    );
    expect(
      isAllowedForteCheckoutUri(
        Uri.parse(
          'https://bulka.com.kz/payments/forte-widget#token=abc1234567890123&order=117615f9-b35f-4eb4-9f6d-777f2236bb25',
        ),
      ),
      isTrue,
    );
    expect(
      isAllowedForteCheckoutUri(
        Uri.parse(
          'https://bulka.com.kz.attacker.example/payments/forte-widget#token=abc1234567890123',
        ),
      ),
      isFalse,
    );
    expect(
      isAllowedForteCheckoutUri(
        Uri.parse(
          'https://bulka.com.kz/payments/forte-widget?token=logged-secret',
        ),
      ),
      isFalse,
    );
  });

  test('Forte WebView recognizes both order and card-setup returns', () {
    expect(
      forteCheckoutReturnFromUri(
        Uri.parse(
          'https://bulka.com.kz/orders?payment=forte&order=117615f9-b35f-4eb4-9f6d-777f2236bb25&status=successful',
        ),
      ),
      ForteCheckoutReturn.completed,
    );
    expect(
      forteCheckoutReturnFromUri(
        Uri.parse(
          'https://bulka.com.kz/profile?payment=forte&setup=117615f9-b35f-4eb4-9f6d-777f2236bb25&status=cancelled',
        ),
      ),
      ForteCheckoutReturn.cancelled,
    );
  });

  test('product storage conditions parse and localize duration units', () {
    final conditions = productStorageConditionsFromJson([
      {'temperature': '-18 °C', 'durationValue': 90, 'durationUnit': 'days'},
      {'temperature': '4±2 °C', 'durationValue': 72, 'durationUnit': 'hours'},
    ]);
    expect(conditions, hasLength(2));

    appLanguageNotifier.value = 'ru';
    expect(productStorageDurationLabel(conditions[0]), '90 дней');
    expect(productStorageDurationLabel(conditions[1]), '72 часа');
    appLanguageNotifier.value = 'kk';
    expect(productStorageDurationLabel(conditions[0]), '90 күн');
    expect(productStorageDurationLabel(conditions[1]), '72 сағат');
  });

  test(
    'product details exist only when at least one optional fact is filled',
    () {
      const emptyProduct = CatalogProduct(
        id: 'empty-facts',
        title: 'Товар',
        price: 100,
        category: 'Категория',
        imageUrl: '',
        inStockCount: 1,
        preparationMinutes: 10,
      );
      const partialProduct = CatalogProduct(
        id: 'partial-facts',
        title: 'Товар',
        price: 100,
        category: 'Категория',
        imageUrl: '',
        inStockCount: 1,
        preparationMinutes: 10,
        proteinGrams: 4.2,
      );

      expect(emptyProduct.hasNutrition, isFalse);
      expect(emptyProduct.hasAllergens, isFalse);
      expect(emptyProduct.hasProductDetails, isFalse);
      expect(partialProduct.hasNutrition, isTrue);
      expect(partialProduct.hasProductDetails, isTrue);
    },
  );

  test('every localization key used by the client exists', () {
    final missing = <String>{};
    final keyPattern = RegExp(r"'([a-z][a-z0-9_]*)'\.tr(?:Args)?");
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final match in keyPattern.allMatches(source)) {
        final key = match.group(1)!;
        if (!hasAppTranslationKey(key)) missing.add(key);
      }
    }
    expect(missing, isEmpty);
  });

  test('web starts Flutter without a preloader overlay', () {
    final source = File('web/index.html').readAsStringSync();
    expect(source, isNot(contains('id="app-loading"')));
    expect(source, isNot(contains('app-loading-error')));
    expect(source, contains('app_bootstrap.js?v=__BULKA_RELEASE_VERSION__'));
  });

  test('client UI has no hardcoded Cyrillic labels', () {
    final violations = <String>[];
    final uiRoots = ['lib/screens', 'lib/widgets', 'lib/app', 'lib/shell'];
    final cyrillic = r'А-Яа-яЁёӘәҒғҚқҢңӨөҰұҮүҺһІі';
    final patterns = [
      RegExp(
        "\\b(?:Text|_BulkaPageTitle)\\(\\s*(?:const\\s+)?['\"][^'\"]*[$cyrillic]",
        multiLine: true,
      ),
      RegExp(
        "(?:hintText|helperText|labelText|tooltip|semanticLabel|description|title)\\s*:\\s*['\"][^'\"]*[$cyrillic]",
        multiLine: true,
      ),
    ];
    for (final root in uiRoots) {
      for (final entity in Directory(root).listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        for (final pattern in patterns) {
          if (pattern.hasMatch(source)) violations.add(entity.path);
        }
      }
    }
    expect(violations.toSet(), isEmpty);
  });

  test('all product mark transparent PNG assets are bundled', () {
    for (final name in [
      'gluten',
      'milk',
      'egg',
      'nuts',
      'peanut',
      'sesame',
      'soy',
      'halal',
      'eac',
      'iso',
      'traces-nuts-sesame',
      'under-3',
      'vegetarian',
      'vegan',
      'sugar-free',
      'lactose-free',
    ]) {
      expect(File('assets/product_marks/$name.png').existsSync(), isTrue);
    }
  });

  test('Montserrat typography and custom Bulka icon font are bundled', () {
    const familyWeights = {
      'Montserrat': [
        'Regular-subset',
        'Medium-subset',
        'SemiBold-subset',
        'Bold-subset',
      ],
    };
    for (final MapEntry(key: family, value: weights) in familyWeights.entries) {
      for (final weight in weights) {
        expect(File('assets/fonts/$family-$weight.ttf').existsSync(), isTrue);
      }
      expect(File('assets/fonts/$family-OFL.txt').existsSync(), isTrue);
    }

    final pubspec = File('pubspec.yaml').readAsStringSync();
    final declaredFamilies = RegExp(
      r'^\s*-\s+family:\s*([^\s]+)',
      multiLine: true,
    ).allMatches(pubspec).map((match) => match.group(1)).toSet();
    expect(declaredFamilies, {
      'MontserratBold',
      'Montserrat',
      'MaterialIcons',
      'packages/cupertino_icons/CupertinoIcons',
    });
    expect(pubspec, matches(RegExp(r'uses-material-design:\s*false')));
    expect(
      pubspec,
      matches(
        RegExp(
          r'family:\s*MaterialIcons\s+fonts:\s+-\s+asset:\s*assets/fonts/BulkaIcons\.ttf',
        ),
      ),
    );
    expect(File('assets/fonts/BulkaIcons.ttf').lengthSync(), greaterThan(1000));
    expect(
      File('assets/fonts/BulkaCupertinoIcons.ttf').lengthSync(),
      greaterThan(1000),
    );
    expect(
      pubspec,
      isNot(matches(RegExp(r'^\s+cupertino_icons:', multiLine: true))),
    );
  });

  test('customer UI uses only the two semantic font roles', () {
    final violations = <String>[];
    final familyPattern = RegExp(r'fontFamily\s*:\s*([^,\r\n)]+)');
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final match in familyPattern.allMatches(source)) {
        final role = match.group(1)!.trim();
        if (!RegExp(
          r'^(?:[^?:]+\?\s*_(?:heading|description)Font\s*:\s*)?_(?:heading|description)Font$',
        ).hasMatch(role)) {
          violations.add('${entity.path}: $role');
        }
      }
    }
    expect(violations, isEmpty);

    final theme = buildBulkaTheme();
    expect(theme.textTheme.headlineMedium?.fontFamily, 'MontserratBold');
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Montserrat');
    for (final style in [
      theme.filledButtonTheme.style,
      theme.elevatedButtonTheme.style,
      theme.outlinedButtonTheme.style,
      theme.textButtonTheme.style,
    ]) {
      expect(style?.textStyle?.resolve({})?.fontFamily, 'MontserratBold');
    }
  });

  test('cream storefront keeps white cards and fields', () {
    final theme = buildBulkaTheme();
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF7F3EC));
    expect(theme.colorScheme.surface, Colors.white);
    expect(theme.inputDecorationTheme.fillColor, Colors.white);
  });

  test('wallet URL follows the device platform in web and native builds', () {
    final urls = {
      'url': '/wallet/choice',
      'appleUrl': '/api/wallet/download/apple',
      'googleUrl': '/api/wallet/google/download/google',
    };

    expect(
      preferredWalletPath(urls, TargetPlatform.iOS),
      '/api/wallet/download/apple',
    );
    expect(
      preferredWalletPath(urls, TargetPlatform.android),
      '/api/wallet/google/download/google',
    );
    expect(preferredWalletPath(urls, TargetPlatform.windows), '/wallet/choice');
  });

  test('delivery payload preserves exact address coordinates and details', () {
    const address = DeliveryAddress(
      id: 'address-1',
      title: 'Дом',
      location: DeliveryLocation(
        city: 'Актау',
        address: '17-й микрорайон',
        latitude: 43.66944,
        longitude: 51.136929,
      ),
      house: '1',
      entrance: '2',
      floor: '4',
      apartment: '18',
      courierComment: 'Позвонить заранее',
    );

    expect(address.hasValidCoordinates, isTrue);
    expect(address.toOrderPayload(), {
      'label': 'Дом',
      'address': '17-й микрорайон',
      'city': 'Актау',
      'latitude': 43.66944,
      'longitude': 51.136929,
      'house': '1',
      'entrance': '2',
      'floor': '4',
      'apartment': '18',
      'comment': 'Позвонить заранее',
    });

    final restored = DeliveryAddress.fromJson(address.toJson());
    expect(restored.house, '1');
    expect(restored.entrance, '2');
    expect(restored.floor, '4');
    expect(restored.apartment, '18');
  });

  test('mandatory update policy compares semantic versions safely', () {
    expect(compareAppVersions('1.0.0', '1.0.0'), 0);
    expect(compareAppVersions('1.2.0+14', '1.1.9'), greaterThan(0));
    expect(compareAppVersions('1.0.9', '1.1.0'), lessThan(0));

    final update = requiredAppUpdateForPolicy(
      currentVersion: '1.0.0',
      policy: AppReleasePolicy(
        platform: 'android',
        latestVersion: '1.2.0',
        minimumVersion: '1.1.0',
        storeUri: Uri.parse(
          'https://play.google.com/store/apps/details?id=com.bulka.bonus',
        ),
      ),
    );
    expect(update?.targetVersion, '1.2.0');

    expect(
      requiredAppUpdateForPolicy(
        currentVersion: '1.1.0',
        policy: const AppReleasePolicy(
          platform: 'ios',
          latestVersion: '1.1.0',
          minimumVersion: '1.1.0',
          storeUri: null,
        ),
      ),
      isNull,
    );
  });

  testWidgets('mandatory update follows the language selected in Bulka', (
    tester,
  ) async {
    const expectedTitles = {
      'ru': 'Новая версия Bulka',
      'kk': 'Bulka қолданбасының жаңа нұсқасы',
    };
    const expectedButtons = {
      'ru': 'Обновить в Google Play',
      'kk': 'Google Play арқылы жаңарту',
    };
    final requirement = RequiredAppUpdate(
      currentVersion: '1.0.0',
      targetVersion: '1.1.0',
      storeUri: Uri.parse(
        'https://play.google.com/store/apps/details?id=com.bulka.bonus',
      ),
    );

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    var taps = 0;
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      tester.view.physicalSize = platform == TargetPlatform.iOS
          ? const Size(390, 844)
          : const Size(320, 568);
      for (final code in AppLang.supportedCodes) {
        appLanguageNotifier.value = code;
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(code),
            theme: buildBulkaTheme().copyWith(platform: platform),
            home: RequiredAppUpdateScreen(
              requirement: requirement,
              onUpdate: () => taps++,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(expectedTitles[code]!), findsOneWidget);
        expect(
          find.text(
            expectedButtons[code]!.replaceAll(
              'Google Play',
              platform == TargetPlatform.iOS ? 'App Store' : 'Google Play',
            ),
          ),
          findsOneWidget,
        );
        final before = taps;
        await tester.tap(
          find.byKey(const ValueKey('required-app-update-button')),
        );
        await tester.pumpAndSettle();
        expect(taps, before + 1);
      }
    }
    appLanguageNotifier.value = 'ru';
  });

  test(
    'fulfillment location ignores historical tariffs and keeps delivery availability',
    () {
      final location = BakeryLocation.fromJson({
        'id': '48f71218-aa08-51bf-a6d9-2497c4a1e55b',
        'name': 'ЖК Дукат',
        'address': '17-й микрорайон, 1',
        'city': 'Актау',
        'latitude': 43.66944,
        'longitude': 51.136929,
        'hours': {
          'daily': {'open': '08:00', 'close': '24:00'},
        },
        'deliveryEnabled': true,
        'deliveryRadiusKm': 5.5,
        'deliveryFee': 800,
        'deliveryMinOrder': 5000,
      });

      expect(location.supports('delivery'), isTrue);
    },
  );

  test('coordinate distance uses real haversine kilometers', () {
    final distance = distanceBetweenCoordinatesKm(
      firstLatitude: 43.6532,
      firstLongitude: 51.1975,
      secondLatitude: 43.6632,
      secondLongitude: 51.1975,
    );

    expect(distance, closeTo(1.112, 0.01));
  });

  test('cart immediately reconciles menu price, image and stop-list state', () {
    final cart = CartProvider();
    cart.addItem(
      productId: 'product-1',
      name: 'Старое название',
      price: 1000,
      imageUrl: 'old.jpg',
    );

    cart.reconcileMenu(const [
      CartProductSnapshot(
        id: 'product-1',
        name: 'Новое название',
        price: 1250,
        imageUrl: 'new.jpg',
        isStopListed: true,
      ),
    ]);

    final item = cart.items['product-1']!;
    expect(item.name, 'Новое название');
    expect(item.price, 1250);
    expect(item.imageUrl, 'new.jpg');
    expect(item.isStopListed, isTrue);
    expect(item.quantity, 1);

    cart.setQuantity('product-1', 2);
    expect(cart.getQuantity('product-1'), 1);
    cart.setQuantity('product-1', 0);
    expect(cart.items, isEmpty);
  });

  testWidgets('address header fits a narrow screen with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const AddressSelectionScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Куда доставить?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout remains usable at 320px with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cart = CartProvider()
      ..addItem(
        productId: 'product-1',
        name: 'Вишнёво-яблочный пирог четвертинка',
        price: 2500,
        imageUrl: '',
      );
    final api = _FakeBulkaApiClient()
      ..setSession(accessToken: 'test-access', refreshToken: 'test-refresh');

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: ChangeNotifierProvider.value(
          value: cart,
          child: MainShell(
            api: api,
            customer: _testCustomer,
            transactions: _testTransactions,
            initialTab: 2,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Оформить заказ'));
    await tester.pumpAndSettle();

    expect(find.text('Оформление'), findsOneWidget);
    expect(find.text('1 товар · Самовывоз'), findsOneWidget);
    expect(find.text('Ассортимент выбран для этого типа заказа'), findsNothing);
    expect(find.text('Если товара не будет'), findsNothing);
    expect(
      find.byKey(const ValueKey('checkout-substitution-call_customer')),
      findsNothing,
    );

    expect(find.text('Карта •••• 1328'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('checkout-choose-card')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-choose-card')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const ValueKey(
          'checkout-saved-card-31f0d793-0102-4d2f-a5a1-744d12cffe7c',
        ),
      ),
      findsOneWidget,
    );
    final addCard = find.byKey(const ValueKey('checkout-add-saved-card'));
    await tester.scrollUntilVisible(
      addCard,
      100,
      scrollable: find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(addCard.hitTestable(), findsOneWidget);
    expect(find.text('Способ оплаты'), findsNWidgets(2));
    expect(find.text('Kaspi Pay'), findsNothing);
    expect(find.text('Оплатить картой'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout offers one-time payment and optional card linking', (
    tester,
  ) async {
    final cart = CartProvider()
      ..addItem(
        productId: 'product-without-card',
        name: 'Плюшка',
        price: 500,
        imageUrl: '',
      );
    final api = _NoSavedCardsApiClient()
      ..setSession(accessToken: 'test-access', refreshToken: 'test-refresh');

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider.value(
          value: cart,
          child: MainShell(
            api: api,
            customer: _testCustomer,
            transactions: _testTransactions,
            initialTab: 2,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оформить заказ'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('checkout-choose-card')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('checkout-add-saved-card')),
      findsOneWidget,
    );
    expect(find.text('Добавить карту'), findsOneWidget);
    final oneTimeCard = find.byKey(const ValueKey('checkout-new-card'));
    expect(isChosen(tester, oneTimeCard), isTrue);
    expect(
      find.descendant(
        of: oneTimeCard,
        matching: find.byIcon(Icons.credit_card_outlined),
      ),
      findsOneWidget,
    );
    expect(find.text('Сохранённых карт пока нет.'), findsNothing);
    expect(find.text('Способ оплаты'), findsNWidgets(2));
    expect(find.text('Kaspi Pay'), findsNothing);
    expect(find.text('Оплатить картой'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'globally disabled online ordering blocks checkout and hides cards',
    (tester) async {
      final cart = CartProvider()
        ..addItem(
          productId: 'ordering-disabled-product',
          name: 'Плюшка',
          price: 500,
          imageUrl: '',
        );
      final api = _OnlineOrderingDisabledApiClient()
        ..setSession(accessToken: 'test-access', refreshToken: 'test-refresh');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider.value(
            value: cart,
            child: MainShell(
              api: api,
              customer: _testCustomer,
              transactions: _testTransactions,
              initialTab: 2,
              onLogout: () async {},
              onRefreshProfile: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Оформить заказ'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('checkout-online-ordering-disabled')),
        findsOneWidget,
      );
      expect(find.text('Онлайн-заказы временно отключены'), findsOneWidget);
      expect(
        find.text(
          'Каталог и корзина доступны, но оформить и оплатить заказ сейчас нельзя.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('checkout-saved-cards')), findsNothing);
      expect(api.paymentMethodsCalls, 0);

      final submitButton = tester.widget<GradientButton>(
        find.byKey(const ValueKey('checkout-submit')),
      );
      expect(submitButton.onPressed, isNull);
      expect(find.text('Онлайн-заказы отключены'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'checkout switches between three saved cards and enforces limit',
    (tester) async {
      final cart = CartProvider()
        ..addItem(
          productId: 'product-three-cards',
          name: 'Плюшка',
          price: 500,
          imageUrl: '',
        );
      final api = _ThreeSavedCardsApiClient()
        ..setSession(accessToken: 'test-access', refreshToken: 'test-refresh');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider.value(
            value: cart,
            child: MainShell(
              api: api,
              customer: _testCustomer,
              transactions: _testTransactions,
              initialTab: 2,
              onLogout: () async {},
              onRefreshProfile: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Оформить заказ'));
      await tester.pumpAndSettle();

      final firstCard = find.byKey(
        const ValueKey(
          'checkout-saved-card-31f0d793-0102-4d2f-a5a1-744d12cffe7c',
        ),
      );
      final secondCard = find.byKey(
        const ValueKey(
          'checkout-saved-card-41f0d793-0102-4d2f-a5a1-744d12cffe7d',
        ),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('checkout-choose-card')),
        420,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-choose-card')));
      await tester.pumpAndSettle();

      expect(isChosen(tester, firstCard), isTrue);
      expect(isChosen(tester, secondCard), isFalse);

      await tester.tap(secondCard);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pickup-confirm-choice')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-choose-card')));
      await tester.pumpAndSettle();

      expect(isChosen(tester, secondCard), isTrue);

      expect(
        find.byKey(const ValueKey('checkout-add-saved-card')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('checkout-saved-cards-limit')),
        findsOneWidget,
      );
      expect(find.text('Можно сохранить не более 3 карт.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final rejectInitialQuote in [false, true]) {
    testWidgets(
      rejectInitialQuote
          ? 'checkout prevents payment after a failed quote and recovers on retry'
          : 'saved card checkout routes only through Forte',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        SharedPreferences.setMockInitialValues({
          'selected_order_type': 'pickup',
          'selected_bakery_location': 'Bulka, Астана',
          'selected_bakery_location_id': 'astana-1',
        });
        final cart = CartProvider()
          ..addItem(
            productId: 'saved-card-product',
            name: 'Плюшка',
            price: 500,
            imageUrl: '',
          );
        final api = _CheckoutPaymentRoutingApiClient()
          ..rejectQuote = rejectInitialQuote
          ..setSession(
            accessToken: 'test-access',
            refreshToken: 'test-refresh',
          );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildBulkaTheme(),
            home: ChangeNotifierProvider.value(
              value: cart,
              child: MainShell(
                api: api,
                customer: _testCustomer,
                transactions: _testTransactions,
                initialTab: 2,
                onLogout: () async {},
                onRefreshProfile: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Оформить заказ'));
        await tester.pumpAndSettle();

        final selectTime = find.text('Выберите время');
        await tester.scrollUntilVisible(
          selectTime,
          420,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(selectTime);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(BottomSheet), findsNWidgets(2));
        final continueButton = tester.widget<GradientButton>(
          find.ancestor(
            of: find.text('Продолжить'),
            matching: find.byType(GradientButton),
          ),
        );
        continueButton.onPressed!();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        if (rejectInitialQuote) {
          expect(
            find.text('Минимальная сумма заказа для доставки — 2 000 ₸.'),
            findsNWidgets(2),
          );
          final blockedButton = tester.widget<GradientButton>(
            find.byKey(const ValueKey('checkout-submit')),
          );
          expect(blockedButton.onPressed, isNull);
          expect(api.forteCreateCalls, 0);
          api.rejectQuote = false;
          final retryQuote = find.text('Повторить расчёт');
          await tester.scrollUntilVisible(
            retryQuote,
            240,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.tap(retryQuote);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('checkout-quote-error')),
            findsNothing,
          );
        }

        final submitButton = tester.widget<GradientButton>(
          find.byKey(const ValueKey('checkout-submit')),
        );
        expect(submitButton.onPressed, isNotNull);
        submitButton.onPressed!();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(api.forteQuoteCalls, rejectInitialQuote ? 3 : 2);
        expect(api.forteCreateCalls, 1);
        expect(
          api.savedPaymentMethodId,
          '31f0d793-0102-4d2f-a5a1-744d12cffe7c',
        );
        expect(
          find.byKey(const ValueKey('checkout-choose-card')),
          findsOneWidget,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets('rapid time taps request slots and open the picker only once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'selected_order_type': 'pickup',
      'selected_bakery_location': 'Bulka, Астана',
      'selected_bakery_location_id': 'astana-1',
    });
    final cart = CartProvider()
      ..addItem(
        productId: 'time-product',
        name: 'Товар для проверки времени',
        price: 1500,
        imageUrl: '',
      );
    final api = _DelayedSlotsApiClient()
      ..setSession(accessToken: 'test-access', refreshToken: 'test-refresh');

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider.value(
          value: cart,
          child: MainShell(
            api: api,
            customer: _testCustomer,
            transactions: _testTransactions,
            initialTab: 2,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оформить заказ'));
    await tester.pumpAndSettle();

    final selectTime = find.text('Выберите время');
    await tester.scrollUntilVisible(
      selectTime,
      420,
      scrollable: find.byType(Scrollable).last,
    );
    final center = tester.getCenter(selectTime);
    expect(selectTime.hitTestable(), findsOneWidget);
    await tester.tapAt(center);
    await tester.tapAt(center);
    await tester.pump();

    expect(api.slotRequests, 2); // Basket pricing and checkout prefetch.
    expect(find.byKey(const ValueKey('checkout-field-loading')), findsNothing);
    expect(find.byType(BottomSheet), findsNWidgets(2));

    api.releaseSlots();
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.slotRequests, 2); // Basket pricing and checkout prefetch.
    expect(find.byType(BottomSheet), findsNWidgets(2));
    Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('clear cart confirmation is compact and action-first', (
    tester,
  ) async {
    final cart = CartProvider()
      ..addItem(
        productId: 'clear-product',
        name: 'Плюшка Московская',
        price: 500,
        imageUrl: '',
      );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider.value(
          value: cart,
          child: MainShell(
            api: _FakeBulkaApiClient(),
            customer: _testCustomer,
            transactions: _testTransactions,
            initialTab: 2,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Очистить').first);
    await tester.pumpAndSettle();

    expect(find.text('Очистить корзину?'), findsOneWidget);
    expect(find.text('Все добавленные товары будут удалены.'), findsNothing);
    expect(find.text('Очистить'), findsNWidgets(2));
    expect(find.text('Отмена'), findsOneWidget);
  });

  testWidgets(
    'checkout keeps the catalog order type when delivery is unavailable',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'selected_order_type': 'delivery',
      });
      final cart = CartProvider()
        ..addItem(
          productId: 'delivery-product',
          name: 'Товар для доставки',
          price: 1500,
          imageUrl: '',
        );
      final api = _NoDeliveryLocationsApiClient()
        ..setSession(accessToken: 'test-access', refreshToken: 'test-refresh');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider.value(
            value: cart,
            child: MainShell(
              api: api,
              customer: _testCustomer,
              transactions: _testTransactions,
              initialTab: 2,
              onLogout: () async {},
              onRefreshProfile: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Оформить заказ'));
      await tester.pumpAndSettle();

      expect(find.text('Доставка').hitTestable(), findsNothing);
      expect(
        find.textContaining('Адрес доставки', findRichText: true),
        findsWidgets,
      );
      expect(
        (await SharedPreferences.getInstance()).getString(
          'selected_order_type',
        ),
        'delivery',
      );
      expect(
        find.text('Ассортимент выбран для этого типа заказа'),
        findsNothing,
      );
      expect(
        find.textContaining('доставка временно недоступна'),
        findsOneWidget,
      );
    },
  );

  testWidgets('saved preorder opens pickup checkout', (tester) async {
    SharedPreferences.setMockInitialValues({
      'selected_order_type': 'preorder',
      'selected_bakery_location': 'Bulka, Астана',
      'selected_bakery_location_id': 'astana-1',
    });
    final cart = CartProvider()
      ..addItem(
        productId: 'preorder-product',
        name: 'Товар для предзаказа',
        price: 2500,
        imageUrl: '',
      );
    final api = _FakeBulkaApiClient()
      ..setSession(accessToken: 'test-access', refreshToken: 'test-refresh');

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider.value(
          value: cart,
          child: MainShell(
            api: api,
            customer: _testCustomer,
            transactions: _testTransactions,
            initialTab: 2,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оформить заказ'));
    await tester.pumpAndSettle();

    expect(find.text('Предзаказ'), findsNothing);
    expect(
      find.textContaining('Время самовывоза', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Самовывоз из выбранного филиала'),
      findsNothing,
    );
    expect(
      find.textContaining('Адрес доставки', findRichText: true),
      findsNothing,
    );

    expect(
      tester
          .widget<GradientButton>(find.byKey(const ValueKey('checkout-submit')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('all main tabs fit 320px with larger text', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MainShell(
            api: _FakeBulkaApiClient(),
            customer: _testCustomer,
            transactions: _testTransactions,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await pumpTransition(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(BulkaNavIcon), findsNWidgets(5));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is BulkaNavIcon &&
            widget.kind == BulkaNavIconKind.catalog &&
            !widget.active,
      ),
      findsOneWidget,
    );

    for (final tab in [1, 3, 4]) {
      await tester.tap(find.byKey(ValueKey('nav-$tab')));
      await pumpTransition(tester);
      expect(tester.takeException(), isNull, reason: 'tab $tab overflowed');
      if (tab == 1) {
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is BulkaNavIcon &&
                widget.kind == BulkaNavIconKind.catalog &&
                widget.active,
          ),
          findsOneWidget,
        );
      }
    }
  });

  testWidgets('shows login screen', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: LoginScreen(
          onLogin: (_, _) async => null,
          onStartRegistration: (_, _, _) async => const OtpRequestResult(),
          onVerifyRegistration: (_, _) async => null,
          onStartPasswordReset: (_, _) async => const OtpRequestResult(),
          onResetPassword: (_, _, _) async => null,
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/brand/launch-brandbook-logo.webp',
      ),
      findsOneWidget,
    );
    expect(find.text('Войти'), findsOneWidget);
    expect(find.text('Создать аккаунт'), findsOneWidget);
  });

  testWidgets(
    'password login sends phone and password without requesting OTP',
    (tester) async {
      String? submittedPhone;
      String? submittedPassword;
      var otpRequests = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: LoginScreen(
            onLogin: (phone, password) async {
              submittedPhone = phone;
              submittedPassword = password;
              return null;
            },
            onStartRegistration: (_, _, _) async {
              otpRequests++;
              return const OtpRequestResult();
            },
            onVerifyRegistration: (_, _) async => null,
            onStartPasswordReset: (_, _) async {
              otpRequests++;
              return const OtpRequestResult();
            },
            onResetPassword: (_, _, _) async => null,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('auth-phone-field')),
        '7001234567',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-password-field')),
        'Secure2026',
      );
      await tester.ensureVisible(find.text('Войти'));
      await tester.tap(find.text('Войти'));
      await tester.pump();

      expect(submittedPhone, '+77001234567');
      expect(submittedPassword, 'Secure2026');
      expect(otpRequests, 0);
    },
  );

  testWidgets('registration confirms SMS before opening the profile form', (
    tester,
  ) async {
    String? startedPhone;
    String? startedPassword;
    String? verifiedCode;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: LoginScreen(
          onLogin: (_, _) async => null,
          onStartRegistration: (phone, password, token) async {
            startedPhone = phone;
            startedPassword = password;
            expect(token, hasLength(16));
            return const OtpRequestResult(
              deliveryMode: 'automatic',
              channel: 'sms',
              codeLength: 6,
            );
          },
          onVerifyRegistration: (_, code) async {
            verifiedCode = code;
            return null;
          },
          onStartPasswordReset: (_, _) async => const OtpRequestResult(),
          onResetPassword: (_, _, _) async => null,
          onRegister:
              ({
                required phone,
                required name,
                surname,
                gender,
                birthdate,
                email,
                cashierInviteToken,
              }) async => null,
        ),
      ),
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('create-account-button')),
    );
    await tester.tap(find.byKey(const ValueKey('create-account-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '7012345678',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password-field')),
      'Register2026',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-confirm-password-field')),
      'Register2026',
    );
    await tester.ensureVisible(find.text('Подтвердить номер'));
    await tester.tap(find.text('Подтвердить номер'));
    await tester.pumpAndSettle();

    expect(startedPhone, '+77012345678');
    expect(startedPassword, 'Register2026');
    expect(find.byKey(const ValueKey('otp-change-phone')), findsOneWidget);
    expect(
      find.text('sms_minimal_sent'.trArgs({'count': '6'})),
      findsOneWidget,
    );
    expect(find.textContaining('WhatsApp'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('auth-otp-field')),
      '123456',
    );
    await tester.pumpAndSettle();
    expect(verifiedCode, '123456');
    expect(find.text('reg_finish_card'.tr), findsOneWidget);
  });

  testWidgets('legacy WhatsApp recovery never opens OTP or resets password', (
    tester,
  ) async {
    String? resetPhone;
    String? resetCode;
    String? resetPassword;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: LoginScreen(
          onLogin: (_, _) async => null,
          onStartRegistration: (_, _, _) async => const OtpRequestResult(),
          onVerifyRegistration: (_, _) async => null,
          onStartPasswordReset: (_, _) async => const OtpRequestResult(),
          onResetPassword: (phone, code, password) async {
            resetPhone = phone;
            resetCode = code;
            resetPassword = password;
            return null;
          },
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '7077654321',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('forgot-password-button')),
    );
    await tester.tap(find.byKey(const ValueKey('forgot-password-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Получить ссылку по SMS'));
    await tester.tap(find.text('Получить ссылку по SMS'));
    await tester.pumpAndSettle();
    expect(
      find.text('Не удалось отправить ссылку. Повторите.'),
      findsOneWidget,
    );
    expect(find.textContaining('WhatsApp'), findsNothing);
    expect(find.byKey(const ValueKey('auth-otp-field')), findsNothing);
    expect(find.byKey(const ValueKey('auth-password-field')), findsNothing);
    expect(resetPhone, isNull);
    expect(resetCode, isNull);
    expect(resetPassword, isNull);
  });

  testWidgets('opens the public shell without a second splash', (tester) async {
    final staff = _RestoredGuestStaffSession();
    addTearDown(staff.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => CartProvider(),
        child: BulkaBonusApp(
          appReleaseChecksEnabled: false,
          staffSession: staff,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byKey(const ValueKey('splash-clean-logo')), findsNothing);

    await tester.pump(const Duration(milliseconds: 699));
    expect(find.byType(MainShell), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1));
    await pumpTransition(tester);
    await tester.pump();
    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('guest keeps catalog and cart open until checkout', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var authRequests = 0;
    final cart = CartProvider()
      ..addItem(
        productId: 'guest-product',
        name: 'Круассан',
        price: 1200,
        imageUrl: '',
      );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider.value(
          value: cart,
          child: MainShell(
            api: _FakeBulkaApiClient(),
            customer: null,
            transactions: const [],
            initialTab: 2,
            onLogout: () async {},
            onRefreshProfile: () async {},
            onRequireAuth: () async {
              authRequests++;
              return false;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Круассан'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Корзина')), findsWidgets);
    await tester.tap(find.text('Оформить заказ'));
    await tester.pumpAndSettle();

    expect(authRequests, 1);
    expect(find.text('Оформление'), findsNothing);
    expect(cart.itemCount, 1);
    semantics.dispose();
  });

  testWidgets('guest profile stays light with dark system preference', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        themeMode: ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MainShell(
            api: _FakeBulkaApiClient(),
            customer: null,
            transactions: const [],
            initialTab: 4,
            onLogout: () async {},
            onRefreshProfile: () async {},
            onRequireAuth: () async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(MainShell));
    expect(Theme.of(context).brightness, Brightness.light);
    expect(find.text('Войдите в Bulka'), findsOneWidget);
    expect(find.text('Оформление'), findsNothing);
    expect(find.bySemanticsLabel('Войти по номеру телефона'), findsWidgets);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('purchases show newest orders first and retain branch and type', (
    tester,
  ) async {
    final api = _MixedOrdersApiClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: CustomerOrdersScreen(api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.scopes, containsAll([false, true]));
    expect(find.text('Активные'), findsOneWidget);
    expect(find.text('Завершённые'), findsOneWidget);
    expect(find.text('Самовывоз'), findsOneWidget);
    expect(find.text('Доставка'), findsOneWidget);
    expect(find.textContaining('17-й микрорайон, 1'), findsNothing);
    expect(find.textContaining('9-й микрорайон, 30/3'), findsNothing);
    expect(find.text('ЖК Дукат'), findsOneWidget);
    expect(find.text('ТЦ Ardager'), findsOneWidget);
    final active = find.byKey(const ValueKey('customer-order-active-fixture'));
    final closed = find.byKey(const ValueKey('customer-order-closed-fixture'));
    expect(
      tester.getTopLeft(closed).dy,
      lessThan(tester.getTopLeft(active).dy),
    );
    expect(find.byTooltip('Повторить'), findsOneWidget);
    await tester.tap(find.text('Активные'));
    await tester.pumpAndSettle();
    expect(active, findsOneWidget);
    expect(closed, findsNothing);
    expect(find.byTooltip('Повторить'), findsNothing);
    await tester.tap(find.text('Завершённые'));
    await tester.pumpAndSettle();
    expect(active, findsNothing);
    expect(closed, findsOneWidget);
    await tester.tap(find.text('Все'));
    await tester.pumpAndSettle();
    expect(closed, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('customer orders omit arrival, handoff and receipt controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = _ArrivalApiClient();
    api.order = CustomerOrder.fromJson({
      ...api.order.toJson(),
      'receiptUrl': 'https://example.test/receipt',
      'deliveryPin': '4812',
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: CustomerOrdersScreen(api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == 'Я приехал',
      ),
      findsNothing,
    );
    await tester.tap(
      find
          .byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key as ValueKey<String>).value.startsWith(
                  'customer-order-',
                ),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(api.arrivalCalls, 0);
    expect(api.handoffCalls, 0);
    expect(find.text('Я приехал'), findsNothing);
    expect(find.text('Код выдачи заказа'), findsNothing);
    expect(find.text('4812'), findsNothing);
    expect(find.text('Открыть торговый чек'), findsNothing);
    semantics.dispose();
  });

  testWidgets(
    'legacy preorder stays in history without repeat or courier controls',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _PreorderDeliveryApiClient();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: CustomerOrdersScreen(api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Курьер назначен'), findsNothing);
      expect(find.text('Я приехал'), findsNothing);

      expect(find.byTooltip('Повторить'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('selected_order_type'), isNull);
    },
  );

  testWidgets('customer orders do not expose cancellation controls', (
    tester,
  ) async {
    final api = _CancellationApiClient();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: CustomerOrdersScreen(api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Отменить заказ'), findsNothing);
    expect(find.text('Отменить заказ?'), findsNothing);
    expect(api.cancellationCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ETA range remains readable and announced at 200 percent text', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final order = CustomerOrder(
      id: 'eta-order',
      number: 1010,
      paymentStatus: 'paid',
      orderStatus: 'preparing',
      amount: 4200,
      subtotal: 4200,
      discount: 0,
      branch: 'Bulka, Актау',
      items: const [
        {'id': 'pie', 'name': 'Пирог', 'quantity': 1, 'price': 4200},
      ],
      earnedBonus: 210,
      createdAt: now.subtract(const Duration(minutes: 5)),
      fulfillmentType: 'delivery',
      deliveryStatus: 'assigned',
      etaMinAt: now.add(const Duration(minutes: 25)),
      etaMaxAt: now.add(const Duration(minutes: 35)),
      etaConfidence: 'high',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: OrderDetailsScreen(
          api: _FakeBulkaApiClient(),
          initialOrder: order,
          onRepeat: (_) async {},
          onReview: (_) async {},
          onOrderChanged: (_) {},
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Примерно'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Высокая точность прогноза')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('product facts remain usable at 200 percent text', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final liveProducts = ValueNotifier<Map<String, CatalogProduct>>(const {});
    addTearDown(liveProducts.dispose);
    const product = CatalogProduct(
      id: 'facts-product',
      title: 'Вишнёво-яблочный семейный пирог',
      price: 4500,
      category: 'Пироги',
      imageUrl: '',
      inStockCount: 5,
      preparationMinutes: 25,
      description: 'Песочное тесто и фруктовая начинка',
      ingredients: 'Пшеничная мука, сливочное масло, яблоко, вишня',
      allergens: ['Глютен', 'Молоко'],
      dietaryTags: ['Без яиц', 'Вегетарианское'],
      weightGrams: 850,
      caloriesKcal: 1000.3,
      proteinGrams: 4.2,
      fatGrams: 10.5,
      carbsGrams: 36.8,
      storageConditions: [
        ProductStorageCondition(
          temperature: '-18 °C',
          durationValue: 90,
          durationUnit: 'days',
        ),
        ProductStorageCondition(
          temperature: '4±2 °C',
          durationValue: 72,
          durationUnit: 'hours',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: ProductDetailsScreen(
            api: _FakeBulkaApiClient(),
            product: product,
            liveProducts: liveProducts,
            initialQuantity: 0,
            onQuantityChanged: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    expect(find.textContaining('Готовим'), findsNothing);
    expect(find.text('Выбрать дату готовности'), findsNothing);
    final ingredientsButton = find.byKey(
      const ValueKey('product-show-allergens'),
    );
    await tester.scrollUntilVisible(
      ingredientsButton,
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(ingredientsButton);
    await tester.pumpAndSettle();
    expect(find.text('Состав'), findsNothing);
    expect(
      find.text('Пшеничная мука, сливочное масло, яблоко, вишня'),
      findsNothing,
    );
    expect(find.text('Глютен'), findsOneWidget);
    expect(find.text('Молоко'), findsOneWidget);
    expect(find.text('Срок и условия хранения'), findsOneWidget);
    expect(find.text('-18 °C'), findsOneWidget);
    expect(find.text('90 дней'), findsOneWidget);
    expect(find.text('4±2 °C'), findsOneWidget);
    expect(find.text('72 часа'), findsOneWidget);
    expect(find.text('1000.3 ккал'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('product page hides every unfilled optional information block', (
    tester,
  ) async {
    appLanguageNotifier.value = 'ru';
    final api = _FakeBulkaApiClient()..setSession(accessToken: 'fixture-token');
    final productCart = CartProvider();
    num selectedQuantity = 0;
    final liveProducts = ValueNotifier<Map<String, CatalogProduct>>(const {});
    addTearDown(liveProducts.dispose);
    const product = CatalogProduct(
      id: 'empty-details-product',
      title: 'Товар без характеристик',
      price: 300,
      category: 'Выпечка',
      imageUrl: '',
      inStockCount: 5,
      preparationMinutes: 10,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => productCart,
          child: ProductDetailsScreen(
            api: api,
            product: product,
            liveProducts: liveProducts,
            initialQuantity: 0,
            onQuantityChanged: (item, quantity) {
              selectedQuantity = quantity;
              if (quantity > 0 && productCart.getQuantity(item.id) == 0) {
                productCart.addItem(
                  productId: item.id,
                  name: item.title,
                  price: item.price,
                  imageUrl: item.imageUrl,
                  quantity: quantity,
                );
              } else {
                productCart.setQuantity(item.id, quantity);
              }
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('О продукте'), findsNothing);
    expect(find.text('Информация скоро появится'), findsNothing);
    expect(find.byKey(const ValueKey('product-show-allergens')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('catalog-image-add')));
    await tester.pumpAndSettle();
    expect(selectedQuantity, 1);
    expect(find.byKey(const ValueKey('catalog-quantity')), findsOneWidget);
    await tester.tap(find.byIcon(Icons.remove_rounded));
    await tester.pumpAndSettle();
    expect(selectedQuantity, 0);
    expect(find.textContaining('В корзину'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('motion primitives honor the system reduced-motion setting', (
    tester,
  ) async {
    var second = false;
    late StateSetter update;

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return Scaffold(
              body: Column(
                children: [
                  BulkaMotionSwitcher(
                    key: const ValueKey('motion-switcher'),
                    child: SizedBox(
                      key: ValueKey(second ? 'second' : 'first'),
                      width: 40,
                      height: 40,
                    ),
                  ),
                  const BulkaPressScale(
                    key: ValueKey('press-scale'),
                    child: SizedBox(width: 40, height: 40),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );

    final switcher = find.descendant(
      of: find.byKey(const ValueKey('motion-switcher')),
      matching: find.byType(AnimatedSwitcher),
    );
    final pressScale = find.descendant(
      of: find.byKey(const ValueKey('press-scale')),
      matching: find.byType(Transform),
    );
    expect(tester.widget<AnimatedSwitcher>(switcher).duration, Duration.zero);
    expect(
      tester.widget<Transform>(pressScale).transform.storage[0],
      closeTo(1, 0.0001),
    );

    final gesture = await tester.startGesture(tester.getCenter(pressScale));
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester.widget<Transform>(pressScale).transform.storage[0],
      closeTo(1, 0.0001),
    );
    await gesture.up();

    update(() => second = true);
    await tester.pump();
    expect(find.byKey(const ValueKey('first')), findsNothing);
    expect(find.byKey(const ValueKey('second')), findsOneWidget);
  });

  testWidgets('press feedback is immediate, interruptible, and spring-based', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: BulkaPressScale(
              key: ValueKey('spring-press'),
              pressedScale: 0.94,
              child: SizedBox(width: 120, height: 56),
            ),
          ),
        ),
      ),
    );

    final target = find.byKey(const ValueKey('spring-press'));
    final transform = find.descendant(
      of: target,
      matching: find.byType(Transform),
    );
    final gesture = await tester.startGesture(tester.getCenter(target));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final pressedScale = tester
        .widget<Transform>(transform)
        .transform
        .storage[0];
    expect(pressedScale, lessThan(0.99));
    expect(pressedScale, greaterThanOrEqualTo(0.94));

    await gesture.moveTo(const Offset(1, 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final cancelledScale = tester
        .widget<Transform>(transform)
        .transform
        .storage[0];
    expect(cancelledScale, greaterThan(pressedScale));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      tester.widget<Transform>(transform).transform.storage[0],
      closeTo(1, 0.001),
    );
  });

  test('Bulka theme uses quiet iOS-style button feedback', () {
    final theme = buildBulkaTheme();
    expect(theme.splashFactory, NoSplash.splashFactory);

    final filledStyle = theme.filledButtonTheme.style!;
    expect(
      filledStyle.minimumSize!.resolve({}),
      const Size(0, BulkaTouch.primaryButton),
    );
    expect(filledStyle.overlayColor!.resolve({WidgetState.pressed}), isNotNull);
    final filledShape =
        filledStyle.shape!.resolve({})! as RoundedRectangleBorder;
    expect(filledShape.borderRadius, BorderRadius.circular(BulkaRadii.control));

    final iconStyle = theme.iconButtonTheme.style!;
    expect(
      iconStyle.minimumSize!.resolve({}),
      const Size.square(BulkaTouch.minimum),
    );
  });

  testWidgets('reduced motion pauses automatic story progress', (tester) async {
    const stories = [
      PromoStory(
        id: 1,
        title: 'FIRST',
        imageUrl: '',
        contentUrl: '',
        groupId: 'test',
        groupTitle: 'Test',
        groupCoverUrl: '',
        duration: 1,
      ),
      PromoStory(
        id: 2,
        title: 'SECOND',
        imageUrl: '',
        contentUrl: '',
        groupId: 'test',
        groupTitle: 'Test',
        groupCoverUrl: '',
        duration: 1,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const StoryViewer(
          stories: stories,
          initialIndex: 0,
          heroTag: 'reduced-motion-story',
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(StoryViewer), findsOneWidget);
    expect(find.text('FIRST'), findsWidgets);
    expect(find.text('SECOND'), findsNothing);
  });

  testWidgets('story navigation is labelled and keyboard accessible', (
    tester,
  ) async {
    const stories = [
      PromoStory(
        id: 1,
        title: 'FIRST',
        imageUrl: '',
        contentUrl: '',
        groupId: 'test',
        groupTitle: 'Test',
        groupCoverUrl: '',
        duration: 5,
      ),
      PromoStory(
        id: 2,
        title: 'SECOND',
        imageUrl: '',
        contentUrl: '',
        groupId: 'test',
        groupTitle: 'Test',
        groupCoverUrl: '',
        duration: 5,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const StoryViewer(
          stories: stories,
          initialIndex: 0,
          heroTag: 'accessible-story',
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Предыдущая история'), findsOneWidget);
    expect(find.bySemanticsLabel('Следующая история'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('SECOND'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('FIRST'), findsWidgets);
  });

  testWidgets('home uses one compact 16dp mobile grid', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MainShell(
            api: _FakeBulkaApiClient(),
            customer: _testCustomer,
            transactions: _testTransactions,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await pumpTransition(tester);

    final headerRect = tester.getRect(
      find.byKey(const ValueKey('home-header')),
    );
    final promoRect = tester.getRect(
      find.byKey(const ValueKey('promo-card-new')),
    );
    final pickupRect = tester.getRect(
      find.byKey(const ValueKey('order-card-pickup')),
    );
    expect(find.byKey(const ValueKey('order-card-preorder')), findsNothing);
    final deliveryRect = tester.getRect(
      find.byKey(const ValueKey('order-card-delivery')),
    );
    final deliveryArtworkRect = tester.getRect(
      find.byKey(const ValueKey('order-illustration-delivery')),
    );
    expect(find.text('Накопительная'), findsNothing);

    expect(find.text('Тут много интересного'), findsNothing);
    expect(promoRect.top - headerRect.bottom, closeTo(16, 0.01));
    expect(promoRect.left, closeTo(16, 0.01));
    expect(promoRect.width, closeTo(104, 0.01));
    expect(promoRect.height, closeTo(116, 0.01));
    expect(
      tester
          .widget<ListView>(find.byKey(const ValueKey('home-stories-list')))
          .scrollDirection,
      Axis.horizontal,
    );
    expect(pickupRect.left, closeTo(16, 0.01));
    expect(deliveryRect.right, closeTo(374, 0.01));
    expect(deliveryRect.left - pickupRect.right, closeTo(12, 0.01));
    expect(pickupRect.height, closeTo(200, 0.01));
    expect(deliveryRect.height, closeTo(pickupRect.height, 0.01));
    expect(pickupRect.top, closeTo(deliveryRect.top, 0.01));
    expect(pickupRect.bottom, closeTo(deliveryRect.bottom, 0.01));

    for (final name in const ['pickup', 'delivery']) {
      final ink = tester.widget<Ink>(
        find.byKey(ValueKey('order-card-background-$name')),
      );
      final decoration = ink.decoration! as BoxDecoration;
      expect(
        decoration.image?.image,
        const AssetImage('assets/brand/order_background.png'),
      );
      expect(decoration.image?.fit, BoxFit.cover);
    }
    expect(find.byKey(const ValueKey('order-splash-pickup')), findsNothing);
    expect(deliveryArtworkRect.left, greaterThan(deliveryRect.left));
    expect(deliveryArtworkRect.right, closeTo(deliveryRect.right - 5, 0.01));
    expect(deliveryArtworkRect.width, lessThan(deliveryRect.width));
    expect(
      find.descendant(
        of: find.byType(FloatingNavBar),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );

    for (var slot = 0; slot < 5; slot++) {
      expect(find.byKey(ValueKey('nav-$slot')), findsOneWidget);
    }

    final deliveryClip = tester.widget<Material>(
      find.byKey(const ValueKey('order-card-clip-delivery')),
    );
    expect(deliveryClip.borderRadius, BorderRadius.circular(BulkaRadii.card));
    expect(deliveryClip.clipBehavior, Clip.antiAlias);
  });

  testWidgets(
    'balance history groups local dates and preserves transaction direction',
    (tester) async {
      const records = [
        BonusTransaction(
          id: 'old',
          customerId: 'c',
          type: 'deposit',
          amount: 25,
          timestamp: '2026-09-01T12:00:00',
          orderId: '23960000',
        ),
        BonusTransaction(
          id: 'spent',
          customerId: 'c',
          type: 'withdrawal',
          amount: 7,
          timestamp: '2026-09-02T12:00:00',
        ),
        BonusTransaction(
          id: 'new',
          customerId: 'c',
          type: 'deposit',
          amount: 10,
          timestamp: '2026-09-02T13:06:00',
          orderId: '23962450',
          items: [
            {'name': 'Плюшка', 'quantity': 1, 'price': 35},
          ],
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: BalanceHistoryScreen(transactions: records),
        ),
      );
      await pumpTransition(tester);
      expect(
        find.byKey(const ValueKey('balance-day-2026-9-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('balance-day-2026-9-1')),
        findsOneWidget,
      );
      expect(find.text('+10 бонусов'), findsOneWidget);
      expect(find.text('−7 бонусов'), findsOneWidget);
      expect(find.text('13:06'), findsOneWidget);
      expect(find.text('Вам начислено за покупку №23962450'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('+10 бонусов')).dy,
        lessThan(tester.getTopLeft(find.text('−7 бонусов')).dy),
      );
      expect(records.first.id, 'old');
      await tester.tap(find.text('+10 бонусов'));
      await pumpTransition(tester);
      expect(find.text('Плюшка x1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('pinned loyalty card on mobile $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 760);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: MainShell(
              api: _FakeBulkaApiClient(),
              customer: _testCustomer,
              transactions: _testTransactions,
              onLogout: () async {},
              onRefreshProfile: () async {},
            ),
          ),
        ),
      );
      await pumpTransition(tester);

      final card = find.byKey(const ValueKey('qr-preview-button'));
      final nav = find.byType(FloatingNavBar);
      final rect = tester.getRect(card);
      expect(rect.center.dx, closeTo(width / 2, .1));
      expect(rect.bottom, lessThan(tester.getRect(nav).top));
      await tester.tap(card);
      await pumpTransition(tester);
      expect(tester.getRect(card).width, greaterThan(rect.width));
      expect(tester.getRect(card).bottom, closeTo(rect.bottom, .1));
      await tester.drag(
        find.byKey(const PageStorageKey('home-scroll')),
        const Offset(0, -500),
      );
      await pumpTransition(tester);
      expect(tester.getRect(card), rect);
      expect(
        find.byKey(const ValueKey('balance-history-button')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('profile back returns to populated home', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MainShell(
            api: _FakeBulkaApiClient(),
            customer: _testCustomer,
            transactions: _testTransactions,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await pumpTransition(tester);

    expect(find.byType(Image), findsWidgets);
    expect(find.text(homeGreetingKey(DateTime.now().hour).tr), findsOneWidget);
    expect(find.text('Тут много интересного'), findsNothing);
    expect(find.text('НОВИНКА'), findsWidgets);
    expect(find.text('Выберите тип заказа'), findsNothing);
    expect(find.text('Накопительная'), findsNothing);
    expect(find.text('Статус: Бронза (5%)'), findsNothing);
    expect(find.byType(Hero), findsAtLeastNWidgets(2));
    expect(find.byKey(const ValueKey('add-wallet-button')), findsNothing);
    expect(find.text('Добавить в Apple Wallet'), findsNothing);
    expect(find.text('Добавить в Google Wallet'), findsNothing);

    final promoTapTarget = find.byKey(const ValueKey('promo-card-new'));
    expect(promoTapTarget, findsOneWidget);
    await tester.tap(promoTapTarget);
    await tester.pump();
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
      isTrue,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StoryViewer), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('story-controls')),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await pumpTransition(tester);

    final qrButton = find.byKey(const ValueKey('qr-preview-button'));
    final pinned = tester.getRect(qrButton);
    await tester.drag(
      find.byKey(const PageStorageKey('home-scroll')),
      const Offset(0, -200),
    );
    await pumpTransition(tester);
    expect(tester.getRect(qrButton), pinned);
    await tester.tap(qrButton);
    await pumpTransition(tester);
    expect(find.text('Покажите QR на кассе'), findsOneWidget);
    expect(find.byType(QrDialog), findsNothing);
    await tester.tap(qrButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(QrDialog), findsOneWidget);
    expect(
      find.text('Добавить в Apple Wallet').evaluate().length +
          find.text('Добавить в Google Wallet').evaluate().length,
      1,
    );
    final modalBarriers = tester.widgetList<ModalBarrier>(
      find.byType(ModalBarrier),
    );
    expect(
      modalBarriers.any((barrier) => (barrier.color?.a ?? 1) < 0.25),
      isTrue,
    );
    await tester.tap(find.byIcon(Icons.close_rounded));
    await pumpTransition(tester);

    expect(find.byTooltip('Свернуть'), findsNothing);
    expect(find.textContaining('Баланс:'), findsNothing);
    expect(find.textContaining('Дарим 5%'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final fade = tester.widget<FadeTransition>(
      find.byKey(const ValueKey('tab-fade-4')),
    );
    expect(fade.opacity.value, inExclusiveRange(0, 1));
    final outgoingHero = find
        .descendant(
          of: find.byKey(const ValueKey('tab-slot-0')),
          matching: find.byType(HeroMode),
        )
        .first;
    expect(tester.widget<HeroMode>(outgoingHero).enabled, isFalse);
    await pumpTransition(tester);
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await pumpTransition(tester);
    expect(find.byKey(const ValueKey('balance-history-button')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await pumpTransition(tester);
    expect(find.byType(ProfileScreen).hitTestable(), findsOneWidget);
    for (final removed in ['История баланса', 'Личные данные', 'Мои адреса']) {
      expect(
        find.descendant(
          of: find.byType(ProfileScreen),
          matching: find.text(removed),
        ),
        findsNothing,
      );
    }
    expect(
      tester
          .widget<Offstage>(find.byKey(const ValueKey('tab-slot-4')))
          .offstage,
      isFalse,
    );

    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await pumpTransition(tester);

    expect(
      tester
          .widget<Offstage>(find.byKey(const ValueKey('tab-slot-0')))
          .offstage,
      isFalse,
    );
    expect(
      tester
          .widget<Offstage>(find.byKey(const ValueKey('tab-slot-4')))
          .offstage,
      isTrue,
    );
    expect(find.byType(ProfileScreen).hitTestable(), findsNothing);
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
    expect(find.text(homeGreetingKey(DateTime.now().hour).tr), findsOneWidget);
    expect(find.text('Накопительная'), findsNothing);
  });

  testWidgets('tablet uses compact stories and honors reduced motion', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1024, 1366);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MainShell(
            api: _FakeBulkaApiClient(),
            customer: _testCustomer,
            transactions: _testTransactions,
            onLogout: () async {},
            onRefreshProfile: () async {},
          ),
        ),
      ),
    );
    await pumpTransition(tester);

    final stories = tester.widget<ListView>(
      find.byKey(const ValueKey('home-stories-list')),
    );
    expect(stories.scrollDirection, Axis.horizontal);
    expect(
      tester.getSize(find.byKey(const ValueKey('promo-card-new'))),
      const Size(104, 116),
    );
    expect(BulkaMotion.reduced(tester.element(find.byType(MainShell))), isTrue);
    expect(find.byType(NavigationRail), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Профиль'),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<Offstage>(find.byKey(const ValueKey('tab-slot-0')))
          .offstage,
      isTrue,
    );
    expect(
      tester
          .widget<Offstage>(find.byKey(const ValueKey('tab-slot-4')))
          .offstage,
      isFalse,
    );
  });

  for (final orderType in ['pickup', 'delivery']) {
    testWidgets('staff home $orderType opens without customer sign-in', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: HomeScreen(
              api: _DeliveryListApiClient(),
              customer: null,
              hasStaffSession: true,
              transactions: const [],
              onHistoryTap: () {},
              onProfileTap: () {},
              onRequireAuth: () async {
                fail('Staff should choose an order type without a login');
              },
              onOpenCatalog: (_) async {},
            ),
          ),
        ),
      );
      await pumpTransition(tester);

      final card = find.byKey(ValueKey('order-card-$orderType'));
      await tester.ensureVisible(card);
      await tester.tap(card);
      await pumpTransition(tester);

      if (orderType == 'delivery') {
        expect(find.byType(AddressSelectionScreen), findsOneWidget);
      } else {
        final locations = tester.widget<LocationsScreen>(
          find.byType(LocationsScreen),
        );
        expect(locations.orderType, orderType);
      }
    });

    testWidgets('guest home $orderType waits for customer sign-in', (
      tester,
    ) async {
      var attempts = 0;
      var authentication = Completer<bool>();
      final api = _DeliveryListApiClient();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: HomeScreen(
              api: api,
              customer: null,
              transactions: const [],
              onHistoryTap: () {},
              onProfileTap: () {},
              onRequireAuth: () {
                attempts++;
                return authentication.future;
              },
              onOpenCatalog: (_) async {},
            ),
          ),
        ),
      );
      await pumpTransition(tester);

      final card = find.byKey(ValueKey('order-card-$orderType'));
      await tester.ensureVisible(card);
      await tester.tap(card);
      await pumpTransition(tester);
      expect(attempts, 1);
      expect(find.byType(AddressSelectionScreen), findsNothing);
      expect(find.byType(LocationsScreen), findsNothing);
      await tester.tap(card);
      await pumpTransition(tester);
      expect(attempts, 1);

      authentication.complete(false);
      await pumpTransition(tester);
      expect(find.byType(AddressSelectionScreen), findsNothing);
      expect(find.byType(LocationsScreen), findsNothing);
      authentication = Completer<bool>();
      await tester.tap(card);
      await pumpTransition(tester);
      expect(attempts, 2);
      authentication.complete(true);
      await pumpTransition(tester);

      if (orderType == 'delivery') {
        expect(find.byType(AddressSelectionScreen), findsOneWidget);
        expect(find.byType(LocationsScreen), findsNothing);
      } else {
        final locations = tester.widget<LocationsScreen>(
          find.byType(LocationsScreen),
        );
        expect(locations.orderType, orderType);
        expect(find.byType(AddressSelectionScreen), findsNothing);
      }
    });
  }

  testWidgets(
    'home delivery opens address selection instead of a branch picker',
    (tester) async {
      String? openedType;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: HomeScreen(
              api: _DeliveryListApiClient(),
              customer: _testCustomer,
              transactions: _testTransactions,
              onHistoryTap: () {},
              onProfileTap: () {},
              onRequireAuth: () async => true,
              onOpenCatalog: (type) async {
                openedType = type;
              },
            ),
          ),
        ),
      );
      await pumpTransition(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('order-card-delivery')),
      );
      await tester.tap(find.byKey(const ValueKey('order-card-delivery')));
      await pumpTransition(tester);
      expect(find.byType(AddressSelectionScreen), findsOneWidget);
      expect(find.byType(LocationsScreen), findsNothing);
      expect(openedType, isNull);
      Navigator.of(tester.element(find.byType(AddressSelectionScreen))).pop(
        const DeliveryAddress(
          id: 'chosen-address',
          title: 'Home',
          house: '1',
          location: DeliveryLocation(
            city: 'Астана',
            address: 'Street 1',
            latitude: 51.16,
            longitude: 71.43,
          ),
        ),
      );
      await pumpTransition(tester);
      expect(openedType, 'delivery');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('selected_bakery_location_id_delivery'), isNull);
      expect(prefs.getString('selected_order_type'), 'delivery');
    },
  );

  testWidgets(
    'home location pin opens saved addresses without changing order type',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selected_order_type', 'pickup');
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: HomeScreen(
            api: _FakeBulkaApiClient(),
            customer: _testCustomer,
            transactions: _testTransactions,
            onHistoryTap: () {},
            onProfileTap: () {},
            onRequireAuth: () async => true,
            onOpenCatalog: (_) async {},
          ),
        ),
      );
      await pumpTransition(tester);
      await tester.tap(find.byTooltip('Мои адреса'));
      await pumpTransition(tester);
      expect(find.byType(AddressSelectionScreen), findsOneWidget);
      expect(find.text('Адреса пока не добавлены'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(prefs.getString('selected_order_type'), 'pickup');
    },
  );

  testWidgets('delivery address flow saves selected address', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: AddressSelectionScreen(api: _FakeBulkaApiClient()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Куда доставить?'), findsOneWidget);
    expect(find.text('Адреса пока не добавлены'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Адрес доставки'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('yandex-map-fallback')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Уточнить адрес'));
    await tester.pumpAndSettle();
    expect(find.text('Название адреса'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'тест');
    await tester.enterText(find.byType(TextFormField).at(1), '9');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final detailsList = find.byKey(const ValueKey('delivery-address-form'));
    expect(detailsList, findsOneWidget);
    expect(
      find.descendant(
        of: detailsList,
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    final saveButton = find.text('Использовать адрес');
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Куда доставить?'), findsOneWidget);
    expect(find.text('тест'), findsOneWidget);
    expect(find.text('Дом 9'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsWidgets);
    final addressTile = find
        .ancestor(of: find.text('тест'), matching: find.byType(InkWell))
        .first;
    final addressColors = Theme.of(
      tester.element(addressTile),
    ).extension<BulkaThemeColors>()!;
    expect(
      tester
          .widget<Icon>(
            find
                .descendant(
                  of: addressTile,
                  matching: find.byIcon(Icons.check_rounded),
                )
                .first,
          )
          .color,
      addressColors.brandBrown,
    );
  });

  testWidgets(
    'delivery address outside historical radii reaches normal address validation',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: AddressMapScreen(api: _OutsideDeliveryApiClient()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Уточнить адрес'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('yandex-map-fallback')));
      await tester.pumpAndSettle();

      expect(find.text('Сюда пока не доставляем'), findsNothing);
      await tester.tap(find.text('Уточнить адрес'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Использовать адрес'));
      await tester.pumpAndSettle();
      expect(find.text('Нет доступных филиалов для доставки'), findsNothing);
      expect(find.text('Заполните поле'), findsWidgets);
    },
  );

  testWidgets('delivery map hides the internal branch and tariff', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: AddressMapScreen(api: _FakeBulkaApiClient()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('yandex-map-fallback')));
    await tester.pumpAndSettle();

    expect(find.text('Доставка из «Bulka» доступна'), findsNothing);
    expect(find.textContaining('Стоимость'), findsNothing);
    expect(find.textContaining('расстояние'), findsNothing);
    await tester.tap(find.text('Уточнить адрес'));
    await tester.pumpAndSettle();
    expect(find.text('Название адреса'), findsOneWidget);
    expect(find.text('Дом'), findsWidgets);
    expect(find.text('Подъезд'), findsOneWidget);
    expect(find.text('Этаж'), findsOneWidget);
    expect(find.text('Квартира'), findsOneWidget);
  });

  testWidgets('gift cards title stays centered on the viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'gift_cards_intro_seen_v1': true});
    appLanguageNotifier.value = 'kk';

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: Builder(
          builder: (context) => TextButton(
            key: const ValueKey('open-rewards'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => RewardsScreen(api: _FakeBulkaApiClient()),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-rewards')));
    await tester.pumpAndSettle();

    const titleText = 'Сыйлық карталары';
    final title = find.text(titleText);
    expect(title, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(title);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: titleText.length),
    );
    final titleOrigin = tester.getTopLeft(title);
    final paintedLeft = boxes.map((box) => box.left).reduce(min);
    final paintedRight = boxes.map((box) => box.right).reduce(max);
    final paintedCenter = titleOrigin.dx + (paintedLeft + paintedRight) / 2;
    expect(paintedCenter, closeTo(tester.view.physicalSize.width / 2, 1));
    expect(tester.takeException(), isNull);
  });
}

class _DeliveryListApiClient extends _FakeBulkaApiClient {
  @override
  Future<List<BakeryLocation>> getFulfillmentLocations() async {
    final active = (await super.getFulfillmentLocations()).single;
    return [
      active,
      const BakeryLocation(
        id: 'pickup-only',
        name: 'Только самовывоз',
        address: 'Адрес 2',
        city: 'Астана',
      ),
      BakeryLocation(
        id: 'closed',
        name: 'Закрытый филиал',
        address: 'Адрес 3',
        city: 'Астана',
        active: false,
        deliveryEnabled: true,
        latitude: active.latitude,
        longitude: active.longitude,
      ),
      const BakeryLocation(
        id: 'no-zone',
        name: 'Без зоны доставки',
        address: 'Адрес 4',
        city: 'Астана',
        deliveryEnabled: true,
        latitude: 51.1282,
        longitude: 71.4304,
      ),
    ];
  }
}

class _FakeBulkaApiClient extends BulkaApiClient {
  final List<DeliveryAddress> _addresses = [];

  @override
  Future<void> recordProductView(String productId) async {}

  @override
  Future<List<Map<String, dynamic>>> getSavedVariants(String productId) async =>
      const [];

  @override
  Future<bool> isFortePaymentAvailable() async => true;

  @override
  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async => const [
    {
      'id': '31f0d793-0102-4d2f-a5a1-744d12cffe7c',
      'brand': 'visa',
      'lastFour': '1328',
      'expMonth': 9,
      'expYear': 2030,
      'isDefault': true,
    },
  ];

  @override
  Future<Map<String, dynamic>> getReferral() async => const {
    'code': 'BULKA-TEST',
  };

  @override
  Future<List<PromoStory>> getStories({bool includeBanners = false}) async =>
      const [
        PromoStory(
          id: 1,
          title: 'НОВИНКА',
          imageUrl: '',
          contentUrl: '',
          groupId: 'new',
          groupTitle: 'НОВИНКА',
          groupCoverUrl: '',
        ),
      ];

  @override
  Future<Map<String, dynamic>> getProductOptions(String productId) async =>
      const {};

  @override
  Future<String> getQrToken(String phone) async => 'test-live-token';

  @override
  Future<List<BakeryLocation>> getFulfillmentLocations() async => const [
    BakeryLocation(
      id: 'astana-1',
      name: 'Bulka',
      address: 'Астана',
      city: 'Астана',
      latitude: 51.1282,
      longitude: 71.4304,
      deliveryEnabled: true,
    ),
  ];

  @override
  Future<List<DeliveryAddress>> getCustomerAddresses() async =>
      List.unmodifiable(_addresses);

  @override
  Future<Map<String, dynamic>> reverseDeliveryAddress({
    required double latitude,
    required double longitude,
  }) async => {
    'displayName': 'Астана, проспект Кабанбай батыра',
    'address': 'проспект Кабанбай батыра',
    'city': 'Астана',
    'latitude': latitude,
    'longitude': longitude,
  };

  @override
  Future<DeliveryAddress> createCustomerAddress(DeliveryAddress address) async {
    _addresses.insert(0, address);
    return address;
  }

  @override
  Future<void> setDefaultCustomerAddress(String id) async {}

  @override
  Future<void> deleteCustomerAddress(String id) async {
    _addresses.removeWhere((address) => address.id == id);
  }
}

class _NoSavedCardsApiClient extends _FakeBulkaApiClient {
  @override
  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async => const [];
}

class _OnlineOrderingDisabledApiClient extends _FakeBulkaApiClient {
  int paymentMethodsCalls = 0;

  @override
  bool get onlineOrderingDisabled => true;

  @override
  Future<bool> isFortePaymentAvailable() async => false;

  @override
  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async {
    paymentMethodsCalls++;
    return const [];
  }
}

class _ThreeSavedCardsApiClient extends _FakeBulkaApiClient {
  @override
  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async => const [
    {
      'id': '31f0d793-0102-4d2f-a5a1-744d12cffe7c',
      'brand': 'visa',
      'lastFour': '1328',
      'expMonth': 9,
      'expYear': 2030,
      'isDefault': true,
    },
    {
      'id': '41f0d793-0102-4d2f-a5a1-744d12cffe7d',
      'brand': 'mastercard',
      'lastFour': '5678',
      'expMonth': 10,
      'expYear': 2031,
      'isDefault': false,
    },
    {
      'id': '51f0d793-0102-4d2f-a5a1-744d12cffe7e',
      'brand': 'visa',
      'lastFour': '9012',
      'expMonth': 11,
      'expYear': 2032,
      'isDefault': false,
    },
  ];
}

class _CheckoutPaymentRoutingApiClient extends _FakeBulkaApiClient {
  final DateTime _slotStartsAt = DateTime.now().toUtc().add(
    const Duration(hours: 2),
  );
  int forteQuoteCalls = 0;
  int forteCreateCalls = 0;
  bool rejectQuote = false;
  String? savedPaymentMethodId;

  @override
  Future<List<FulfillmentSlot>> getFulfillmentSlots({
    required String branchId,
    required String orderType,
    int days = 7,
    List<String> productIds = const [],
  }) async => [
    FulfillmentSlot(
      startsAt: _slotStartsAt,
      endsAt: _slotStartsAt.add(const Duration(hours: 1)),
      capacity: 10,
      remaining: 9,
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
    bool promotionPreview = false,
    bool useBonuses = false,
  }) async {
    forteQuoteCalls++;
    if (rejectQuote) {
      throw ApiException('Минимальная сумма доставки — 2\u00a0000 ₸');
    }
    return const {
      'subtotal': 500,
      'discount': 0,
      'deliveryFee': 0,
      'total': 500,
    };
  }

  @override
  Future<Map<String, dynamic>> createFortePayment({
    String paymentMethod = 'forte_card',
    double? expectedTotal,
    required List<Map<String, dynamic>> cartItems,
    required String orderType,
    required String? scheduledAt,
    required String checkoutId,
    String? savedPaymentMethodId,
    bool useNewCard = false,
    bool useBonuses = false,
    int expectedBonusSpent = 0,
    String? deliveryQuoteToken,
    String? preorderFulfillmentType,
    String? branch,
    String? branchId,
    DeliveryAddress? deliveryAddress,
    String? additionalPhone,
    String? promoCode,
    String? comment,
    String? pickupPhotoId,
    String substitutionPreference = 'call_customer',
  }) async {
    forteCreateCalls++;
    this.savedPaymentMethodId = savedPaymentMethodId;
    return const {
      'operationId': 'f5557b78-8344-44f8-ab5d-bdeb6e313547',
      'redirectUrl':
          'https://bulka.com.kz/payments/forte-widget#checkout-token',
    };
  }

  @override
  Future<Map<String, dynamic>> checkFortePaymentStatus(
    String operationId,
  ) async => const {'paymentStatus': 'pending'};
}

class _OutsideDeliveryApiClient extends _FakeBulkaApiClient {
  @override
  Future<List<BakeryLocation>> getFulfillmentLocations() async => const [
    BakeryLocation(
      id: 'far-away',
      name: 'Far Bulka',
      address: 'Вне Астаны',
      city: 'Астана',
      latitude: 50.0,
      longitude: 70.0,
      deliveryEnabled: true,
    ),
  ];
}

class _NoDeliveryLocationsApiClient extends _FakeBulkaApiClient {
  @override
  Future<List<BakeryLocation>> getFulfillmentLocations() async => const [];
}

class _DelayedSlotsApiClient extends _FakeBulkaApiClient {
  final Completer<void> _slotsReady = Completer<void>();
  int slotRequests = 0;

  void releaseSlots() {
    if (!_slotsReady.isCompleted) _slotsReady.complete();
  }

  @override
  Future<List<FulfillmentSlot>> getFulfillmentSlots({
    required String branchId,
    required String orderType,
    int days = 7,
    List<String> productIds = const [],
  }) async {
    slotRequests++;
    await _slotsReady.future;
    final start = DateTime.now().add(const Duration(hours: 2));
    return [
      FulfillmentSlot(
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        capacity: 10,
        remaining: 9,
      ),
    ];
  }
}

class _ArrivalApiClient extends _FakeBulkaApiClient {
  int arrivalCalls = 0;
  int handoffCalls = 0;
  @override
  Future<PickupHandoff> getPickupHandoff(String orderId) async {
    handoffCalls++;
    throw StateError('The customer page must not fetch removed handoff codes');
  }

  CustomerOrder order = _readyPickupOrder;

  @override
  Future<List<CustomerOrder>> getCustomerOrders({
    bool completed = false,
  }) async {
    return completed ? const [] : [order];
  }

  @override
  Future<CustomerOrder> markCustomerArrived(String orderId) async {
    arrivalCalls++;
    order = CustomerOrder(
      id: order.id,
      number: order.number,
      paymentStatus: order.paymentStatus,
      orderStatus: order.orderStatus,
      amount: order.amount,
      subtotal: order.subtotal,
      discount: order.discount,
      branch: order.branch,
      items: order.items,
      earnedBonus: order.earnedBonus,
      createdAt: order.createdAt,
      fulfillmentType: order.fulfillmentType,
      deliveryStatus: order.deliveryStatus,
      customerArrivedAt: DateTime.utc(2026, 7, 16, 12),
    );
    return order;
  }
}

class _PreorderDeliveryApiClient extends _FakeBulkaApiClient {
  @override
  Future<List<CustomerOrder>> getCustomerOrders({
    bool completed = false,
  }) async => completed ? const [] : [_preorderDeliveryOrder];

  @override
  Future<List<Map<String, dynamic>>> reorder(
    String orderId, {
    String? branchId,
  }) async => const [
    {
      'id': 'croissant',
      'name': 'Круассан',
      'quantity': 1,
      'price': 1200,
      'imageUrl': '',
    },
  ];
}

class _CancellationApiClient extends _FakeBulkaApiClient {
  int cancellationCalls = 0;
  CustomerOrder order = _newPaidOrder;

  @override
  Future<List<CustomerOrder>> getCustomerOrders({
    bool completed = false,
  }) async {
    if (completed) return order.isClosed ? [order] : const [];
    return order.isClosed ? const [] : [order];
  }

  @override
  Future<CustomerOrder> cancelCustomerOrder(String orderId) async {
    cancellationCalls++;
    order = CustomerOrder(
      id: order.id,
      number: order.number,
      paymentStatus: 'refunded',
      paymentProvider: 'forte',
      orderStatus: 'cancelled',
      amount: order.amount,
      subtotal: order.subtotal,
      discount: order.discount,
      branch: order.branch,
      items: order.items,
      earnedBonus: order.earnedBonus,
      createdAt: order.createdAt,
      fulfillmentType: order.fulfillmentType,
      deliveryStatus: order.deliveryStatus,
      cancellationReason: 'Отменено клиентом',
      refundStatus: 'succeeded',
      refundAmount: order.amount,
      refundedAt: DateTime.utc(2026, 7, 28, 12),
    );
    return order;
  }
}

final _readyPickupOrder = CustomerOrder(
  id: 'ready-order',
  number: 100124,
  paymentStatus: 'paid',
  orderStatus: 'ready',
  amount: 2400,
  subtotal: 2400,
  discount: 0,
  branch: 'Bulka, 17-й микрорайон',
  items: const [
    {'id': 'croissant', 'name': 'Круассан', 'quantity': 2, 'price': 1200},
  ],
  earnedBonus: 120,
  createdAt: DateTime.utc(2026, 7, 16, 10),
  fulfillmentType: 'pickup',
  deliveryStatus: 'unassigned',
);

final _preorderDeliveryOrder = CustomerOrder(
  id: 'preorder-delivery-order',
  number: 100126,
  paymentStatus: 'paid',
  orderStatus: 'ready',
  amount: 1200,
  subtotal: 1200,
  discount: 0,
  branch: 'Bulka, Астана',
  branchId: 'astana-1',
  items: const [
    {'id': 'croissant', 'name': 'Круассан', 'quantity': 1, 'price': 1200},
  ],
  earnedBonus: 60,
  createdAt: DateTime.utc(2026, 7, 29, 10),
  fulfillmentType: 'preorder',
  preorderFulfillmentType: 'delivery',
  effectiveFulfillmentType: 'delivery',
  deliveryStatus: 'assigned',
  estimatedDeliveryAt: DateTime.utc(2026, 7, 30, 14, 40),
);

final _newPaidOrder = CustomerOrder(
  id: 'new-paid-order',
  number: 100125,
  paymentStatus: 'paid',
  paymentProvider: 'forte',
  orderStatus: 'new',
  amount: 2400,
  subtotal: 2400,
  discount: 0,
  branch: 'Bulka, 17-й микрорайон',
  items: const [
    {'id': 'croissant', 'name': 'Круассан', 'quantity': 2, 'price': 1200},
  ],
  earnedBonus: 120,
  createdAt: DateTime.utc(2026, 7, 28, 10),
  fulfillmentType: 'pickup',
  deliveryStatus: 'unassigned',
);

final _testTransactions = [
  BonusTransaction(
    id: 'tx1',
    customerId: '1',
    type: 'deposit',
    amount: 50,
    orderTotal: 1000,
    timestamp: DateTime.now()
        .subtract(const Duration(days: 2))
        .toIso8601String(),
  ),
  BonusTransaction(
    id: 'tx2',
    customerId: '1',
    type: 'deposit',
    amount: 75,
    orderTotal: 1500,
    timestamp: DateTime.now()
        .subtract(const Duration(days: 8))
        .toIso8601String(),
  ),
];

const _testCustomer = Customer(
  id: '1',
  name: 'Алия',
  phone: '77000000000',
  balance: 1200,
  totalSpent: 24000,
  createdAt: '2026-01-01T00:00:00Z',
  isVip: false,
  cashbackPercent: 5,
  vipThreshold: 300000,
  tier: Tier(name: 'Бронза', percent: 5, remaining: 10000, progress: 0.2),
);

class _MixedOrdersApiClient extends _FakeBulkaApiClient {
  final scopes = <bool>[];
  @override
  Future<List<CustomerOrder>> getCustomerOrders({
    bool completed = false,
  }) async {
    scopes.add(completed);
    return [
      CustomerOrder.fromJson({
        ..._readyPickupOrder.toJson(),
        'id': completed ? 'closed-fixture' : 'active-fixture',
        'orderStatus': completed ? 'completed' : 'new',
        'fulfillmentType': completed ? 'delivery' : 'pickup',
        'branch': completed ? 'ЖК Дукат, 17-й микрорайон, 1' : 'ТЦ Ardager',
        'branchAddress': completed
            ? '17-й микрорайон, 1'
            : '9-й микрорайон, 30/3',
        'createdAt': completed
            ? '2026-09-07T10:00:00Z'
            : '2026-09-06T10:00:00Z',
      }),
    ];
  }
}

bool isChosen(WidgetTester tester, Finder item) => tester
    .widget<Semantics>(
      find
          .ancestor(
            of: item,
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.selected != null,
            ),
          )
          .first,
    )
    .properties
    .selected!;
