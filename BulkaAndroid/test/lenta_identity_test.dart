import 'package:flutter/rendering.dart';
import 'dart:ui' as ui;
import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final width in [320.0, 360.0, 430.0])
    testWidgets('Lenta layout at $width', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(width, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var registered = false;
      final api = BulkaApiClient(
        client: MockClient((r) async {
          const me = '{"nick":"ali","avatar":"kz_male_01"}';
          const other =
              '{"nick":"alice","follows_me":true,"avatar":"kz_female_01"}';
          if (r.url.path.endsWith('/connections'))
            return http.Response(
              '{"items":[$me],"followers":1,"following":0}',
              200,
            );
          if (r.url.path.endsWith('/follow'))
            return http.Response(
              '{"identity":{"nick":"alice","subscribed":true,"follows_me":true,"followers":1}}',
              200,
            );
          if (r.url.path.endsWith('/identity')) {
            registered = true;
            return http.Response('{"identity":$me}', 200);
          }
          if (r.url.path.endsWith('/search'))
            return http.Response('{"items":[$other],"posts":[]}', 200);
          if (r.url.path.endsWith('/people'))
            return http.Response('{"items":[$other]}', 200);
          return http.Response(
            '{"balance":0,"identity":${registered ? me : "null"},"visitor":$other,"posts":[],"more":false}',
            200,
          );
        }),
      );
      await t.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: HomeScreen(
              api: api,
              customer: Customer.fromJson({
                'id': 'test',
                'name': 'Ali',
                'avatar_key': 'kz_female_04',
              }),
              transactions: const [],
              onHistoryTap: () {},
              onProfileTap: () {},
              onRequireAuth: () async => true,
              onOpenCatalog: (_) async {},
            ),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      final tile = find.byKey(const ValueKey('home-lenta-card'));
      await t.ensureVisible(tile);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));

      await t.tap(tile);
      await t.pumpAndSettle();
      expect(find.text('Придумайте ник'), findsOneWidget);
      expect(
        t.widget<CustomerAvatar>(find.byType(CustomerAvatar).last).avatarKey,
        'kz_female_04',
      );
      await t.tap(find.byType(CustomerAvatar).last);
      await t.pumpAndSettle();
      expect(find.text('Выберите аватар'), findsOneWidget);
      await t.tap(find.byType(CustomerAvatar).last);
      await t.pumpAndSettle();
      expect(find.textContaining('amandyk'), findsNothing);
      final input = find.byType(TextField).first;
      await t.enterText(input, 'Әлі123_!');
      await t.pump();
      expect(t.widget<TextField>(input).controller!.text, isEmpty);
      await t.enterText(input, '@Alіi_1');
      await t.pump();
      expect(t.widget<TextField>(input).controller!.text, 'Ali');
      expect(find.text('@itsali'), findsOneWidget);
      await t.enterText(input, '@alice');
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.text('Этот ник уже занят'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'ali');
      await t.ensureVisible(find.text('Войти в Ленту'));
      await t.pumpAndSettle();
      await t.tap(find.text('Войти в Ленту'));
      await t.pumpAndSettle();
      expect(registered, isTrue);
      await t.tap(find.byTooltip('Поиск'));
      await t.pumpAndSettle();
      await t.tap(find.text('Посты'));
      await t.pumpAndSettle();
      expect(find.text('Ничего не найдено'), findsOneWidget);
      await t.tap(find.text('Люди'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '@ali');
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      await t.tap(find.text('@alice'));
      await t.pumpAndSettle();
      expect(find.text('Подписаться в ответ'), findsOneWidget);
      expect(find.byKey(const ValueKey('lenta-close')), findsNothing);
      expect(find.text('Пока нет публикаций'), findsOneWidget);
      await t.tap(find.text('Подписаться в ответ'));
      await t.pumpAndSettle();
      expect(find.text('Друг'), findsOneWidget);
      final actions = find.byKey(const ValueKey('guest-actions'));
      final back = find.byKey(const ValueKey('guest-back'));
      expect(t.getCenter(actions).dy, t.getCenter(back).dy);
      expect(t.getCenter(actions).dx, greaterThan(t.getCenter(back).dx));
      await t.tap(actions);
      await t.pumpAndSettle();
      expect(find.text('Отписаться'), findsOneWidget);
      expect(find.text('Заблокировать'), findsOneWidget);
      await t.tapAt(const Offset(8, 300));
      await t.pumpAndSettle();
      await t.tap(find.text('Подписчики'));
      await t.pumpAndSettle();
      expect(find.text('@ali'), findsOneWidget);
      await t.tap(find.text('Подписки · 0'));
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('guest-back')));
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField).last).controller!.text,
        '@ali',
      );
      expect(t.takeException(), isNull);
    });
}
