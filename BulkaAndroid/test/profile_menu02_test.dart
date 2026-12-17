import 'dart:convert';

import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_availability_filter_test.dart' show capture, screenshot;

class ProfileApi extends BulkaApiClient {
  ProfileApi()
    : super(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'success': true,
              'items': [],
              'enabled': false,
              'balance': 0,
            }),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ) {
    setSession(
      accessToken: 'fixture-token',
      refreshToken: 'fixture-refresh',
      cacheScope: 'profile-fixture',
    );
  }
  @override
  Stream<Map<String, dynamic>> get customerEvents => const Stream.empty();

  @override
  Future<Map<String, dynamic>> getReferral() async => {
    'enabled': true,
    'code': 'BULKA-1234ABCD',
    'url': 'https://bulka.com.kz/catalog?ref=BULKA-1234ABCD',
    'reward_referrer': 1000,
    'reward_friend': 300,
  };
}

void main() {
  for (final scale in [1.0, 1.8]) {
    testWidgets('profile tiles and navigation, text $scale', (tester) async {
      appLanguageNotifier.value = 'ru';
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.physicalSize = Size(scale == 1 ? 390 : 320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      if (capture) {
        await tester.runAsync(() async {
          for (final entry in {
            'Montserrat': 'assets/fonts/Montserrat-Regular-subset.ttf',
            'MontserratBold': 'assets/fonts/Montserrat-Bold-subset.ttf',
            'MaterialIcons': 'assets/fonts/BulkaIcons.ttf',
          }.entries) {
            await (FontLoader(
              entry.key,
            )..addFont(rootBundle.load(entry.value))).load();
          }
        });
      }
      final boundary = GlobalKey();
      Widget app(Widget home) => RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildBulkaTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      );
      var opened = false;
      final api = ProfileApi();
      addTearDown(api.dispose);
      await tester.pumpWidget(
        app(
          ProfileScreen(
            api: api,
            customer: Customer.fromJson({
              'id': 'fixture',
              'name': 'Амандык',
              'phone': '77000000000',
            }),
            transactions: const [],
            onBack: () {},
            onLogout: () async {},
            onRefreshProfile: () async {},
            onOpenOrders: () async {
              opened = true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Семья'));
      expect(
        tester.getTopLeft(find.text('Семья')).dx,
        greaterThan(tester.getTopLeft(find.text('Подарочные карты')).dx),
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Мои покупки'));
      await tester.tap(find.text('Мои покупки'));
      await tester.pumpAndSettle();
      expect(opened, isTrue);
      for (final entry in {
        'Сохранённые карты': PaymentMethodsScreen,
        'Подарочные карты': RewardsScreen,
        'Семья': FamilyScreen,
      }.entries) {
        await tester.ensureVisible(find.text(entry.key));
        await tester.tap(find.text(entry.key));
        await tester.pumpAndSettle();
        expect(find.byType(entry.value), findsOneWidget);
        Navigator.of(
          tester.element(find.byType(entry.value)),
          rootNavigator: true,
        ).popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('Пригласите друга'));
      await tester.tap(find.text('Пригласите друга'));
      await tester.pumpAndSettle();
      expect(find.text('Отправить приглашение'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
