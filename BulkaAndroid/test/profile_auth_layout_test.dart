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
    testWidgets(
      'auth controls stay separated and profile shows language above account, text $scale',
      (tester) async {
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
        await tester.pumpWidget(
          app(
            LoginScreen(
              onLogin: (_, _) async => null,
              onStartRegistration: (_, _, _) async =>
                  throw StateError('unused'),
              onVerifyRegistration: (_, _) async => null,
              onStartPasswordReset: (_, _) async => throw StateError('unused'),
              onResetPassword: (_, _, _) async => null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final phone = find.byKey(const ValueKey('auth-method-phone'));
        final password = find.byKey(const ValueKey('auth-method-password'));
        expect(
          tester.getTopLeft(password).dx - tester.getTopRight(phone).dx,
          greaterThanOrEqualTo(8),
        );
        expect(tester.takeException(), isNull);
        await screenshot(tester, boundary, 'login-$scale');
        await tester.ensureVisible(find.text('Создать аккаунт'));
        await tester.tap(find.text('Создать аккаунт'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await screenshot(tester, boundary, 'registration-$scale');

        await tester.pumpWidget(const SizedBox());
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
              onOpenOrders: () async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final language = find.ancestor(
          of: find.byIcon(Icons.language_rounded),
          matching: find.byWidgetPredicate((widget) => widget is TextButton),
        );
        final account = find.text('Амандык');
        expect(
          tester.getBottomLeft(language).dy,
          lessThan(tester.getTopLeft(account).dy),
        );
        final languageButton = tester.widget<TextButton>(language);
        expect(languageButton.style?.side?.resolve({}), isNull);
        expect(find.byIcon(Icons.qr_code_2_rounded), findsNothing);
        await screenshot(tester, boundary, 'profile-$scale');
        await tester.tap(language);
        await tester.pumpAndSettle();
        expect(find.text('Қазақша'), findsOneWidget);
        Navigator.of(tester.element(find.text('Қазақша'))).pop();
        await tester.pumpAndSettle();
        final invite = find.text('Пригласите друга');
        await tester.ensureVisible(invite);
        await tester.tap(invite);
        await tester.pumpAndSettle();
        expect(find.text('Бонусы вам и другу'), findsOneWidget);
        const gift = AssetImage('assets/brand/referral_gift.webp');
        final artwork = find.byWidgetPredicate(
          (widget) => widget is Image && widget.image == gift,
        );
        expect(artwork, findsOneWidget);
        if (capture) {
          await tester.runAsync(
            () => precacheImage(gift, tester.element(artwork)),
          );
          await tester.pumpAndSettle();
        }
        await screenshot(tester, boundary, 'referral-$scale');
        final copyCode = find.byTooltip('Скопировать код');
        await tester.scrollUntilVisible(copyCode.hitTestable(), 160);
        await tester.pumpAndSettle();
        expect(find.text('1234ABCD'), findsOneWidget);
        expect(find.text('BULKA-1234ABCD'), findsNothing);
        String? copied;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.tap(copyCode);
        await tester.pump();
        expect(copied, '1234ABCD');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
