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
  int changes = 0;
  @override
  Future<void> changeOwnPassword(String current, String password) async {
    changes++;
    if (current != 'Demo1234')
      throw ApiException('invalid', code: 'WRONG_CURRENT_PASSWORD');
  }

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
    testWidgets('language and password settings, text $scale', (tester) async {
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
            onPasswordChanged: () async {
              opened = true;
            },
            onRefreshProfile: () async {},
            onOpenOrders: () async {
              opened = true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('profile-settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Қазақша'));
      await tester.pumpAndSettle();
      expect(find.text('Баптаулар'), findsOneWidget);
      await tester.tap(find.text('Русский'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Изменить пароль'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text('Изменить пароль')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Изменить пароль'));
      await tester.pumpAndSettle();
      Future<void> submit() async {
        await tester.scrollUntilVisible(
          find.text('Сохранить пароль'),
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(find.text('Сохранить пароль')),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Сохранить пароль'));
        await tester.pumpAndSettle();
      }

      final inputs = find.byType(TextField);
      await tester.enterText(inputs.at(0), 'Other123');
      await tester.enterText(inputs.at(1), 'NextDemo42');
      await tester.enterText(inputs.at(2), 'NextDemo43');
      await submit();
      expect(api.changes, 0);
      expect(find.text('Пароли не совпадают'), findsOneWidget);
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(inputs.at(2), 'NextDemo42');
      await submit();
      expect(find.text('Действующий пароль неверный'), findsOneWidget);
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(inputs.at(0), 'Demo1234');
      await submit();
      expect(find.text('Пароль изменён'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(opened, true);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
