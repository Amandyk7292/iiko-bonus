import 'dart:convert';

import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cashier_workspace_test.dart' show BadgeFixtureApi;
import 'helpers/selected_bakery_locations.dart';

class _MotionApi extends BulkaApiClient {
  _MotionApi(http.Client client) : super(client: client);

  @override
  Stream<Map<String, dynamic>> get customerEvents => const Stream.empty();

  @override
  Future<List<PromoStory>> getStories({bool includeBanners = false}) async =>
      const [];
}

Finder _slot(int index) =>
    find.byKey(ValueKey('tab-slot-$index'), skipOffstage: false);

double _position(WidgetTester tester, int index) => tester
    .widget<SlideTransition>(
      find.byKey(ValueKey('tab-slide-$index'), skipOffstage: false),
    )
    .position
    .value
    .dx;

Map<int, double> _paintedPositions(WidgetTester tester, int count) => {
  for (var index = 0; index < count; index++)
    if (_slot(index).evaluate().isNotEmpty &&
        !tester.widget<Offstage>(_slot(index)).offstage)
      index: _position(tester, index),
};

void _expectNoGap(WidgetTester tester, int count) {
  // Every tab fills the same viewport. Its painted horizontal interval is
  // [dx, dx + 1]; a union covering [0, 1] proves no empty strip is exposed.
  final positions = _paintedPositions(tester, count).values.toList()..sort();
  expect(positions, isNotEmpty);
  expect(positions.first, lessThanOrEqualTo(0.000001));
  var covered = positions.first + 1;
  for (final position in positions.skip(1)) {
    expect(position, lessThanOrEqualTo(covered + 0.000001));
    if (position + 1 > covered) covered = position + 1;
  }
  expect(covered, greaterThanOrEqualTo(0.999999));
}

void _expectGuards(
  WidgetTester tester, {
  required int active,
  required int count,
  Set<int> alwaysTicking = const {},
}) {
  for (var index = 0; index < count; index++) {
    final slot = _slot(index);
    if (slot.evaluate().isEmpty) continue;
    T guard<T extends Widget>() => tester.widget<T>(
      find
          .descendant(
            of: slot,
            matching: find.byType(T, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    );
    expect(guard<IgnorePointer>().ignoring, index != active);
    expect(guard<ExcludeSemantics>().excluding, index != active);
    expect(guard<ExcludeFocus>().excluding, index != active);
    expect(guard<HeroMode>().enabled, index == active);
    expect(
      guard<TickerMode>().enabled,
      index == active || alwaysTicking.contains(index),
    );
  }
}

Future<void> _openCustomer(
  WidgetTester tester, {
  bool reduced = false,
  TargetPlatform platform = TargetPlatform.android,
  ValueNotifier<Customer?>? account,
  bool Function()? isRestoringProfile,
}) async {
  _usePhoneViewport(tester);
  SharedPreferences.setMockInitialValues({
    'selected_order_type': 'pickup',
    'selected_bakery_location_id_pickup': 'branch-one',
    'selected_bakery_location_pickup': 'Филиал',
  });
  clientRouteNotifier.value = Uri(path: '/');
  final client = MockClient((request) async {
    if (request.url.path == '/api/guest/locations') {
      return selectedBakeryLocationsResponse();
    }
    return http.Response(
      jsonEncode({'success': true, 'categories': [], 'products': []}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
  final api = _MotionApi(client);
  final cart = CartProvider();
  await cart.restored;
  Widget shell(Customer? customer) => MainShell(
    api: api,
    customer: customer,
    restoringProfile: isRestoringProfile?.call() ?? false,
    transactions: const [],
    onLogout: () async {},
    onRefreshProfile: () async {},
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
    cart.dispose();
    clientRouteNotifier.value = Uri(path: '/');
  });
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: cart,
      child: MaterialApp(
        theme: buildBulkaTheme().copyWith(platform: platform),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: account == null
            ? shell(null)
            : ValueListenableBuilder<Customer?>(
                valueListenable: account,
                builder: (_, customer, _) => shell(customer),
              ),
      ),
    ),
  );
  if (isRestoringProfile?.call() == true) {
    await tester.pump(const Duration(milliseconds: 500));
  } else {
    await tester.pumpAndSettle();
  }
}

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _selectCustomer(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(ValueKey('nav-$index')));
  await tester.pump();
}

Duration _elapsedForProgress(double desired) {
  var lower = 0.0, upper = 1.0;
  for (var iteration = 0; iteration < 40; iteration++) {
    final middle = (lower + upper) / 2;
    if (Curves.easeInOutCubic.transform(middle) < desired) {
      lower = middle;
    } else {
      upper = middle;
    }
  }
  return Duration(microseconds: (260000 * (lower + upper) / 2).round());
}

Future<void> _selectCashier(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    appLanguageNotifier.value = 'ru';
  });

  testWidgets('profile opens during session restoration and clears on logout', (
    tester,
  ) async {
    const customer = Customer(
      id: 'customer-a',
      name: 'A',
      phone: '77010000001',
      balance: 0,
      totalSpent: 0,
      createdAt: '2026-08-08T00:00:00Z',
      isVip: false,
      cashbackPercent: 0,
      vipThreshold: 0,
      tier: null,
    );
    final account = ValueNotifier<Customer?>(null);
    var restoring = true;
    addTearDown(account.dispose);
    await _openCustomer(
      tester,
      account: account,
      isRestoringProfile: () => restoring,
    );
    final chip = find.byKey(const ValueKey('qr-chip-loading'));
    expect(tester.getSize(chip), const Size(182,66));
    expect(find.byKey(const ValueKey('qr-preview-button')), findsNothing);
    expect(find.byKey(const ValueKey('loyalty-cascade')), findsNothing);
    expect(find.text('Накопительная'), findsNothing);
    expect(find.text('Бонусы и Wallet'), findsNothing);
    await _selectCustomer(tester, 4);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Загрузка профиля…'), findsNothing);
    final profile = tester.state(find.byType(ProfileScreen));
    expect(find.byType(LoyaltyTierCard), findsOneWidget);
    for (final field in ['avatar', 'name', 'tier', 'bonus', 'balance']) {
      expect(find.byKey(ValueKey('profile-$field-loading')), findsOneWidget);
    }
    for (final text in ['—', '— Б', '— ₸']) {
      expect(find.text(text), findsNothing);
    }
    final shimmer = tester
        .widget<LoyaltyTierCard>(find.byType(LoyaltyTierCard))
        .loadingAnimation!;
    final frame = shimmer.value;
    await tester.pump(const Duration(milliseconds: 300));
    expect(shimmer.value, isNot(frame));
    final wallet = find.byKey(const ValueKey('loyalty-personal-account'));
    expect(tester.widget<InkWell>(wallet).onTap, isNull);
    expect(
      find.byType(AccountProfileScreen, skipOffstage: false),
      findsNothing,
    );
    restoring = false;
    account.value = customer;
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('qr-chip-loading'), skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('qr-preview-button'), skipOffstage: false), findsOneWidget);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(tester.state(find.byType(ProfileScreen)), same(profile));
    expect(tester.widget<InkWell>(wallet).onTap, isNotNull);
    expect(find.text(customer.phone), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-name-loading')), findsNothing);
    expect(find.byKey(const ValueKey('profile-bonus-loading')), findsNothing);
    await _selectCustomer(tester, 1);
    await tester.pumpAndSettle();
    final updated = Customer.fromJson({...customer.toJson(), 'balance': 200});
    account.value = updated;
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<HomeScreen>(find.byType(HomeScreen, skipOffstage: false))
          .customer,
      same(updated),
    );
    expect(
      tester
          .widget<ProfileScreen>(
            find.byType(ProfileScreen, skipOffstage: false),
          )
          .customer,
      same(updated),
    );
    await _selectCustomer(tester, 4);
    await tester.pumpAndSettle();
    account.value = null;
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen, skipOffstage: false), findsNothing);
    expect(find.byType(AccountProfileScreen), findsOneWidget);
    expect(
      tester
          .widget<HomeScreen>(find.byType(HomeScreen, skipOffstage: false))
          .customer,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'switching other tabs does not rebuild the hidden catalog: $platform',
      (tester) async {
        await _openCustomer(tester, platform: platform);
        await _selectCustomer(tester, 1);
        await tester.pumpAndSettle();
        await _selectCustomer(tester, 0);
        await tester.pumpAndSettle();
        var catalogBuilds = 0;
        final previous = debugOnRebuildDirtyWidget;
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          previous?.call(element, builtOnce);
          if (element.widget is CatalogScreen) catalogBuilds++;
        };
        addTearDown(() => debugOnRebuildDirtyWidget = previous);

        await _selectCustomer(tester, 3);
        await tester.pumpAndSettle();
        await _selectCustomer(tester, 4);
        await tester.pumpAndSettle();
        expect(catalogBuilds, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'fade keeps opaque base and intermediate opacity on reversal: $platform',
      (tester) async {
        await _openCustomer(tester, platform: platform);
        await _selectCustomer(tester, 3);
        await tester.pump(_elapsedForProgress(0.1));
        _expectNoGap(tester, 5);
        await _selectCustomer(tester, 1);
        await tester.pump(_elapsedForProgress(0.9));
        _expectNoGap(tester, 5);
        final before = _paintedPositions(tester, 5);
        double opacity(int slot) => tester
            .widget<FadeTransition>(find.byKey(ValueKey('tab-fade-$slot')))
            .opacity
            .value;
        expect(opacity(0), 1);
        final partial = opacity(1);
        expect(partial, inExclusiveRange(.8, 1));
        await _selectCustomer(tester, 0);
        expect(opacity(1), closeTo(partial, .0001));
        for (final entry in before.entries) {
          expect(_position(tester, entry.key), closeTo(entry.value, 0.000001));
        }
        _expectGuards(tester, active: 0, count: 5);
        for (var frame = 0; frame < 21; frame++) {
          _expectNoGap(tester, 5);
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pump(const Duration(milliseconds: 1));
        expect(_paintedPositions(tester, 5), {0: 0.0});
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('cart fades in and closes to the previous tab: $platform', (
      tester,
    ) async {
      await _openCustomer(tester, platform: platform);
      await _selectCustomer(tester, 1);
      await tester.pumpAndSettle();

      double cartOpacity() => tester
          .widget<FadeTransition>(find.byKey(const ValueKey('tab-fade-2')))
          .opacity
          .value;
      await _selectCustomer(tester, 2);
      expect(cartOpacity(), 0);
      expect(_position(tester, 1), 0);
      await tester.pump(const Duration(milliseconds: 130));
      expect(cartOpacity(), inExclusiveRange(0.4, 0.6));
      await tester.pumpAndSettle();
      expect(find.byType(FloatingNavBar), findsNothing);
      final panel = tester.getRect(
        find.byKey(const ValueKey('compact-empty-cart')),
      );
      expect(panel.height, inInclusiveRange(180, 280));
      expect(panel.bottom, 844);
      expect(_paintedPositions(tester, 5), {1: 0.0, 2: 0.0});
      _expectGuards(tester, active: 2, count: 5);

      await tester.tapAt(Offset(panel.center.dx, panel.top / 2));
      await tester.pump();
      expect(_position(tester, 1), 0);
      await tester.pump(const Duration(milliseconds: 130));
      expect(cartOpacity(), inExclusiveRange(0.4, 0.6));
      expect(
        find.byKey(const ValueKey('cart-sheet-backdrop')).hitTestable(),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Offstage>(_slot(2)).offstage, isTrue);
      expect(
        tester
            .widget<FloatingNavBar>(find.byType(FloatingNavBar))
            .selectedIndex,
        1,
      );
    });

    testWidgets(
      'rapid customer tabs preserve pixels and never expose a gap: $platform',
      (tester) async {
        await _openCustomer(tester, platform: platform);
        final home = tester.state(find.byType(HomeScreen));
        await _selectCustomer(tester, 1);
        final catalog = tester.state(find.byType(CatalogScreen));
        await tester.pump(const Duration(milliseconds: 130));
        final beforeThird = _paintedPositions(tester, 5);
        expect(beforeThird.keys, unorderedEquals([0, 1]));
        expect(beforeThird[0], 0);
        double alpha(int i) => tester
            .widget<FadeTransition>(find.byKey(ValueKey('tab-fade-$i')))
            .opacity
            .value;
        final midway = alpha(1);
        expect(midway, inExclusiveRange(.4, .6));

        await _selectCustomer(tester, 3);
        expect(alpha(1), closeTo(midway, .00001));
        expect(alpha(3), 0);
        expect(_paintedPositions(tester, 5).keys, unorderedEquals([0, 1, 3]));
        for (final entry in beforeThird.entries) {
          expect(_position(tester, entry.key), closeTo(entry.value, 0.000001));
        }
        _expectNoGap(tester, 5);
        _expectGuards(tester, active: 3, count: 5);
        await tester.pump(const Duration(milliseconds: 105));
        _expectNoGap(tester, 5);

        // Reverse before the third tab has finished entering. All currently
        // painted tabs must again retain their exact positions on the first frame.
        final beforeReversal = _paintedPositions(tester, 5);
        await _selectCustomer(tester, 0);
        for (final entry in beforeReversal.entries) {
          expect(_position(tester, entry.key), closeTo(entry.value, 0.000001));
        }
        _expectGuards(tester, active: 0, count: 5);
        for (var frame = 0; frame < 7; frame++) {
          _expectNoGap(tester, 5);
          await tester.pump(const Duration(milliseconds: 60));
        }
        await tester.pump(const Duration(milliseconds: 1));
        expect(_paintedPositions(tester, 5), {0: 0.0});
        expect(tester.state(find.byType(HomeScreen)), same(home));
        expect(
          tester.state(find.byType(CatalogScreen, skipOffstage: false)),
          same(catalog),
        );
        expect(tester.widget<Offstage>(_slot(1)).offstage, isTrue);
        expect(tester.widget<Offstage>(_slot(3)).offstage, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'reduced motion settles immediately during quick navigation: $platform',
      (tester) async {
        await _openCustomer(tester, reduced: true, platform: platform);
        var previous = 0;
        for (final index in [1, 2, 1, 0, 2]) {
          if (find.byType(FloatingNavBar).evaluate().isEmpty) {
            await tester.tap(find.byTooltip('Закрыть'));
            await tester.pump();
          } else {
            await _selectCustomer(tester, index);
          }
          expect(_paintedPositions(tester, 5), {
            if (index == 2) previous: 0.0,
            index: 0.0,
          });
          _expectGuards(tester, active: index, count: 5);
          previous = index;
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'cashier slides without a blank frame and retains the live kitchen',
    (tester) async {
      _usePhoneViewport(tester);
      SharedPreferences.setMockInitialValues({'staffKitchenSound': false});
      final api = BadgeFixtureApi();
      addTearDown(api.close);
      addTearDown(api.feed.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: CashierWorkspace(
            api: api,
            user: const {'role': 'cashier'},
            nativePushEnabled: false,
            onLogout: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final orders = tester.state(find.byType(StaffOrders));
      final kitchen = tester.state(
        find.byType(StaffKitchen, skipOffstage: false),
      );
      final catalog = tester.state(
        find.byType(CashierCatalog, skipOffstage: false),
      );
      expect(find.byType(CashierReports, skipOffstage: false), findsNothing);
      _expectGuards(tester, active: 0, count: 4, alwaysTicking: {1});

      await _selectCashier(tester, 'Стоп-лист');
      expect(_paintedPositions(tester, 4), {0: 0.0, 2: 1.0});
      // The previous whole-body FadeTransition began at opacity zero here.
      final fades = tester.widgetList<FadeTransition>(
        find.ancestor(
          of: find.byType(CashierCatalog),
          matching: find.byType(FadeTransition),
        ),
      );
      expect(fades.every((fade) => fade.opacity.value == 1), isTrue);
      _expectNoGap(tester, 4);
      _expectGuards(tester, active: 2, count: 4, alwaysTicking: {1});
      await tester.pump(const Duration(milliseconds: 210));
      final beforeReports = _paintedPositions(tester, 4);
      await _selectCashier(tester, 'Отчёты');
      for (final entry in beforeReports.entries) {
        expect(_position(tester, entry.key), closeTo(entry.value, 0.000001));
      }
      _expectNoGap(tester, 4);
      await tester.pumpAndSettle();
      final reports = tester.state(find.byType(CashierReports));
      await _selectCashier(tester, 'Заказы');
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(StaffOrders)), same(orders));
      expect(
        tester.state(find.byType(StaffKitchen, skipOffstage: false)),
        same(kitchen),
      );
      expect(
        tester.state(find.byType(CashierCatalog, skipOffstage: false)),
        same(catalog),
      );
      expect(
        tester.state(find.byType(CashierReports, skipOffstage: false)),
        same(reports),
      );
      expect(_paintedPositions(tester, 4), {0: 0.0});
      _expectGuards(tester, active: 0, count: 4, alwaysTicking: {1});
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
