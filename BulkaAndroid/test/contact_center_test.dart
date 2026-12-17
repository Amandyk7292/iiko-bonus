import 'dart:async';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'dart:convert';

import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestLauncher extends UrlLauncherPlatform {
  @override
  Null get linkDelegate => null;
  final urls = <String>[];
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    return true;
  }
}

void main() {
  const cardJson = {
    'id': 'card-1',
    'displayMode': 'standard',
    'titles': {'ru': 'Булка', 'kk': 'Бөлке', 'en': 'Bulka'},
    'iconKey': 'bulka',
    'actions': [
      {
        'id': 'action-1',
        'type': 'phone',
        'labels': {'ru': 'Позвонить', 'kk': 'Қоңырау шалу', 'en': 'Call'},
        'target': '+77000000000',
        'iconKey': 'phone',
      },
    ],
  };
  const compactCardJson = {
    'id': 'card-compact',
    'displayMode': 'compact',
    'titles': {'ru': 'Дополнительно', 'kk': 'Қосымша', 'en': 'More contacts'},
    'iconKey': 'bulka',
    'actions': [
      {
        'id': 'action-instagram',
        'type': 'instagram',
        'labels': {'ru': 'Instagram', 'kk': 'Instagram', 'en': 'Instagram'},
        'target': 'https://instagram.com/bulka',
        'iconKey': 'instagram',
      },
      {
        'id': 'action-whatsapp',
        'type': 'whatsapp',
        'labels': {'ru': 'WhatsApp', 'kk': 'WhatsApp', 'en': 'WhatsApp'},
        'target': 'https://wa.me/77000000000',
        'iconKey': 'whatsapp',
      },
      {
        'id': 'action-telegram',
        'type': 'telegram',
        'labels': {'ru': 'Telegram', 'kk': 'Telegram', 'en': 'Telegram'},
        'target': 'https://t.me/bulka',
        'iconKey': 'telegram',
      },
    ],
  };

  test('headings use Montserrat Bold while descriptions use Montserrat', () {
    final theme = buildBulkaTheme();
    final textTheme = theme.textTheme;
    final headingStyles = <TextStyle?>[
      textTheme.displayLarge,
      textTheme.displayMedium,
      textTheme.displaySmall,
      textTheme.headlineLarge,
      textTheme.headlineMedium,
      textTheme.headlineSmall,
      textTheme.titleLarge,
      textTheme.titleMedium,
      textTheme.titleSmall,
    ];
    final descriptionStyles = <TextStyle?>[
      textTheme.bodyLarge,
      textTheme.bodyMedium,
      textTheme.bodySmall,
      textTheme.labelLarge,
      textTheme.labelMedium,
      textTheme.labelSmall,
    ];

    expect(headingStyles, everyElement(isNotNull));
    expect(
      headingStyles.map((style) => style?.fontFamily),
      everyElement('MontserratBold'),
    );
    expect(descriptionStyles, everyElement(isNotNull));
    expect(
      descriptionStyles.map((style) => style?.fontFamily),
      everyElement('Montserrat'),
    );

    final style = theme.appBarTheme.titleTextStyle;

    expect(style?.fontFamily, 'MontserratBold');
    expect(style?.fontSize, BulkaTypeScale.pageTitle);
    expect(style?.fontWeight, FontWeight.w400);
  });

  test('contact cards parse, localize, and round-trip cache data', () {
    final card = AppContactCard.fromJson(cardJson);

    expect(card.titleFor('kk'), 'Бөлке');
    expect(card.titleFor('de'), 'Булка');
    expect(card.actions.single.labelFor('en'), 'Call');
    expect(AppContactCard.fromJson(card.toJson()).toJson(), cardJson);
  });

  test('contact action URI builder allows only expected safe schemes', () {
    AppContactAction action(String type, String target) => AppContactAction(
      id: 'action',
      type: type,
      labels: const {'ru': 'Тест', 'kk': 'Тест', 'en': 'Test'},
      target: target,
      iconKey: 'link',
    );

    expect(
      contactActionUri(action('phone', '+7 700 000 00 00'))?.scheme,
      'tel',
    );
    expect(
      contactActionUri(action('email', 'hello@bulka.kz'))?.scheme,
      'mailto',
    );
    expect(
      contactActionUri(action('website', 'https://bulka.com.kz/help'))?.scheme,
      'https',
    );
    expect(contactActionUri(action('website', 'http://bulka.com.kz')), isNull);
    expect(
      contactActionUri(action('custom_url', 'javascript:alert(1)')),
      isNull,
    );
    expect(
      contactActionUri(action('custom_url', 'https://user:pass@example.com')),
      isNull,
    );
  });

  test(
    'contact repository falls back to the last valid public cache',
    () async {
      SharedPreferences.setMockInitialValues({
        'contact_center_cache_v1': jsonEncode([cardJson]),
      });
      final preferences = await SharedPreferences.getInstance();
      final client = MockClient((_) async => http.Response('offline', 503));
      final repository = ContactCenterRepository(
        api: BulkaApiClient(client: client),
        preferences: preferences,
      );

      final cards = await repository.load();

      expect(cards, hasLength(1));
      expect(cards.single.id, 'card-1');
    },
  );

  test(
    'notification payload resolves only known destinations and safe URLs',
    () {
      AppNotification notification(String type, Map<String, dynamic> payload) =>
          AppNotification(
            id: 'notification',
            title: 'Title',
            body: 'Body',
            createdAt: '2026-07-18T10:00:00Z',
            isRead: false,
            type: type,
            payload: payload,
          );

      final exactOrder = resolveNotificationTarget(
        notification('order_status', {'orderId': 'order-1'}),
      );
      expect(exactOrder.kind, NotificationTargetKind.order);
      expect(exactOrder.resourceId, 'order-1');
      expect(
        resolveNotificationTarget(
          notification('broadcast', {'destination': 'promos'}),
        ).kind,
        NotificationTargetKind.promos,
      );
      expect(
        resolveNotificationTarget(
          notification('support_reply', {'supportId': 'support-1'}),
        ).kind,
        NotificationTargetKind.support,
      );
      expect(
        resolveNotificationTarget(
          notification('broadcast', {'url': 'https://bulka.com.kz/news'}),
        ).uri?.host,
        'bulka.com.kz',
      );
      expect(
        resolveNotificationTarget(
          notification('broadcast', {'url': 'javascript:alert(1)'}),
        ).kind,
        NotificationTargetKind.notifications,
      );
    },
  );

  test('system notifications use RU and KK with legacy EN fallback', () {
    final ready = AppNotification.fromJson({
      'id': 'notification-ready',
      'title': 'Заказ готов',
      'body': 'Заказ №100016 готов к выдаче.',
      'type': 'order',
      'payload': {'orderNumber': 100016},
      'created_at': '2026-07-18T10:00:00Z',
      'is_read': false,
    });
    final bonus = AppNotification.fromJson({
      'id': 'notification-bonus',
      'title': 'Начислены бонусы',
      'body': 'Баланс Bulka пополнен',
      'type': 'bonus',
      'payload': const <String, dynamic>{},
      'created_at': '2026-07-18T10:00:00Z',
      'is_read': false,
    });

    expect(ready.titleFor('kk'), 'Тапсырыс дайын');
    expect(ready.bodyFor('kk'), '№100016 тапсырыс алып кетуге дайын.');
    expect(ready.titleFor('en'), ready.titleFor('ru'));
    expect(ready.bodyFor('en'), ready.bodyFor('ru'));
    expect(bonus.titleFor('kk'), 'Бонустар қосылды');
    expect(bonus.bodyFor('en'), bonus.bodyFor('ru'));
  });

  test('notification payload translations override the legacy system copy', () {
    final notification = AppNotification.fromJson({
      'id': 'notification-localized',
      'title': 'Русский заголовок',
      'body': 'Русский текст',
      'type': 'broadcast',
      'payload': {
        'i18n': {
          'titles': {'ru': 'RU', 'kk': 'KK', 'en': 'EN'},
          'bodies': {'ru': 'Текст RU', 'kk': 'Мәтін KK', 'en': 'Text EN'},
        },
      },
      'created_at': '2026-07-18T10:00:00Z',
      'is_read': false,
    });

    expect(notification.titleFor('kk'), 'KK');
    expect(notification.bodyFor('en'), notification.bodyFor('ru'));
  });

  testWidgets('guest can open admin-managed contacts without authentication', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 28);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'app_lang_code': 'ru'});
    await AppLang.init();
    final client = MockClient((request) async {
      expect(request.url.path, '/api/public/contact-center');
      return http.Response(
        jsonEncode({
          'success': true,
          'cards': [cardJson, compactCardJson, cardJson],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: NotificationsScreen(api: BulkaApiClient(client: client)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Войдите, чтобы увидеть уведомления'), findsOneWidget);
    final header = find.byKey(const ValueKey('notification-center-header'));
    expect(tester.getTopLeft(header).dy, 0);
    expect(
      tester.getTopLeft(find.byIcon(Icons.arrow_back_rounded)).dy,
      greaterThanOrEqualTo(28),
    );
    final notificationsTab = tester.getRect(
      find.byKey(const ValueKey('notification-tab-notifications')),
    );
    final contactsTab = tester.getRect(
      find.byKey(const ValueKey('notification-tab-contacts')),
    );
    expect(contactsTab.left - notificationsTab.right, greaterThanOrEqualTo(10));
    final pill = find.byKey(const ValueKey('inbox-indicator'));
    final left = tester.getCenter(pill).dx;
    final first = find.byKey(const ValueKey('notification-tab-notifications'));
    final second = find.byKey(const ValueKey('notification-tab-contacts'));
    await tester.tap(second);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getCenter(pill).dx, greaterThan(left));
    expect(tester.getCenter(pill).dx, lessThan(contactsTab.center.dx));
    await tester.tap(first);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.text('Контакты'));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(header).dy, 0);
    expect(find.text('БУЛКА'), findsOneWidget);
    expect(find.text('Мы на связи'), findsOneWidget);
    expect(find.text('+7 700 000 00 00'), findsOneWidget);
    expect(find.text('@bulka'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Telegram'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Instagram')).dy,
      lessThan(tester.getTopLeft(find.text('WhatsApp')).dy),
    );
    final oldLauncher = UrlLauncherPlatform.instance;
    final launcher = _TestLauncher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = oldLauncher);
    for (final label in ['+7 700 000 00 00', 'Instagram']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    }
    expect(launcher.urls, ['tel:+77000000000', 'https://instagram.com/bulka']);
    expect(
      find.byKey(const ValueKey('contact-social-icon-instagram')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('contact-social-icon-whatsapp')),
      findsOneWidget,
    );
  });

  testWidgets(
    'notification tab title keeps the catalog typography with enlarged text',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'app_lang_code': 'kk'});
      await AppLang.init();
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'success': true,
            'cards': [cardJson, compactCardJson],
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: NotificationsScreen(api: BulkaApiClient(client: client)),
        ),
      );
      await tester.pumpAndSettle();

      final titleHost = find.byKey(const ValueKey('notification-center-title'));
      final titleFinder = find.descendant(
        of: titleHost,
        matching: find.text('Хабарламалар'),
      );
      final title = tester.widget<Text>(titleFinder);

      expect(title.style?.fontFamily, 'MontserratBold');
      expect(title.style?.fontSize, BulkaTypeScale.pageTitle);
      expect(title.style?.fontWeight, FontWeight.w400);
      expect(title.maxLines, 2);
      expect(title.softWrap, isTrue);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(
        find.descendant(of: titleHost, matching: find.byType(FittedBox)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('magnet stops and restores unread on failed mark all', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    final api = BulkaApiClient(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/read-all')) return response.future;
        return http.Response(
          jsonEncode({
            'success': true,
            'notifications': [
              for (var i = 0; i < 3; i++)
                {
                  'id': 'n$i',
                  'title': 'Test $i',
                  'body': 'Message',
                  'type': 'broadcast',
                  'createdAt': '2026-08-03T12:00:00Z',
                  'isRead': false,
                },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    )..setSession(accessToken: 'token', refreshToken: 'refresh');
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: NotificationsScreen(api: api),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('notifications-read-all'));
    await tester.tap(button);
    await tester.pump();
    expect(find.byKey(const ValueKey('read-magnet')), findsOneWidget);
    response.complete(
      http.Response(
        '{"success":false}',
        400,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
    expect(find.byKey(const ValueKey('read-magnet')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('inbox loads 20 + 20 + 3 on scroll, with a global count', (
    tester,
  ) async {
    final calls = <String?>[];
    final api = BulkaApiClient(
      client: MockClient((request) async {
        expect(request.url.queryParameters['limit'], '20');
        final cursor = request.url.queryParameters['cursor'];
        calls.add(cursor);
        final start = cursor == null ? 0 : int.parse(cursor.split('~').last);
        return http.Response(
          jsonEncode({
            'success': true,
            'unreadCount': 43,
            'nextCursor': start < 40 ? 'date+05:00~${start + 20}' : null,
            'notifications': [
              for (var i = start; i < start + 20 && i < 43; i++)
                {
                  'id': 'n$i',
                  'title': 'Item $i',
                  'body': 'Message',
                  'type': 'broadcast',
                  'createdAt': '2026-08-03T12:00:00Z',
                  'isRead': false,
                },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    )..setSession(accessToken: 'token', refreshToken: 'refresh');
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: NotificationsScreen(api: api),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, [null]);
    expect(find.textContaining('43'), findsOneWidget);
    final inbox = find.byKey(const PageStorageKey('bulka-inbox'));
    Future<void> checkDepth(double dy) async {
      await tester.drag(inbox, Offset(0, dy));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 30));
      final rows = tester.widgetList<ScaleTransition>(
        find.byKey(const ValueKey('inbox-depth')),
      );
      expect(
        rows.any((row) => row.scale.value > .79 && row.scale.value < 1.0),
        isTrue,
      );
      await tester.pumpAndSettle();
    }

    await checkDepth(-320);
    await checkDepth(320);
    for (var i = 0; i < 20 && find.text('Item 42').evaluate().isEmpty; i++) {
      await tester.drag(inbox, const Offset(0, -420));
      await tester.pumpAndSettle();
    }
    expect(find.text('Item 42'), findsOneWidget);
    expect(calls, [null, 'date+05:00~20', 'date+05:00~40']);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('mark all notifications updates before the server responds', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_lang_code': 'ru'});
    await AppLang.init();
    final response = Completer<http.Response>();
    var markAllStarted = false;
    var contactsRequests = 0;
    var reads = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/public/contact-center') {
        contactsRequests++;
        return http.Response(
          jsonEncode({'success': true, 'cards': const []}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/customer/notifications') {
        return http.Response(
          jsonEncode({
            'success': true,
            'notifications': [
              {
                'id': 'notification-1',
                'title': 'Новинка',
                'body': 'Попробуйте сегодня',
                'type': 'broadcast',
                'createdAt': '2026-08-03T12:00:00Z',
                'isRead': false,
              },
              {
                'id': 'notification-2',
                'title': 'Заказ готов',
                'body': 'Курьер едет за вашим заказом.',
                'type': 'order',
                'payload': {
                  'messageKey': 'order_ready',
                  'orderNumber': '102',
                  'orderId': '102',
                },
                'createdAt': '2026-08-03T11:00:00Z',
                'isRead': false,
              },
              for (var i = 0; i < 12; i++)
                {
                  'id': 'old-$i',
                  'title': 'Архив $i',
                  'body': 'Текст уведомления',
                  'createdAt': '2026-08-01T10:00:00Z',
                  'isRead': true,
                },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path ==
          '/api/customer/notifications/notification-2/read') {
        reads++;
        return http.Response('{"success":true}', 200);
      }
      if (request.url.path == '/api/customer/notifications/read-all') {
        markAllStarted = true;
        return response.future;
      }
      return http.Response('{}', 404);
    });
    final api = BulkaApiClient(client: client)
      ..setSession(accessToken: 'access-token', refreshToken: 'refresh-token');

    String? openedOrder;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: NotificationsScreen(
          api: api,
          onOpenOrders: (id) async {
            openedOrder = id;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(contactsRequests, 0);
    expect(find.text('Заказ готов'), findsOneWidget);
    expect(find.text('Прочитать все'), findsOneWidget);

    final inbox = find.byKey(const PageStorageKey('bulka-inbox'));
    final scroll = find
        .descendant(of: inbox, matching: find.byType(Scrollable))
        .first;
    await tester.drag(inbox, const Offset(0, -230));
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(scroll).position.pixels;
    expect(offset, greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('notification-tab-contacts')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('notification-tab-notifications')),
    );
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scroll).position.pixels,
      closeTo(offset, 1),
    );
    tester.state<ScrollableState>(scroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Заказ готов'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('К заказу'), findsOneWidget);
    expect(find.text('К уведомлениям'), findsNothing);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(find.text('Заказ готов'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final panel = find.byType(BottomSheet);
    final route = ModalRoute.of(tester.element(panel))!;
    expect(route.transitionDuration, const Duration(milliseconds: 350));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 273));
    final openingY = tester.getTopLeft(panel).dy;
    await tester.tapAt(const Offset(50, 50));
    await tester.pump();
    expect(tester.getTopLeft(panel).dy, closeTo(openingY, 0.5));
    await tester.pump(const Duration(milliseconds: 32));
    expect(tester.getTopLeft(panel).dy, greaterThan(openingY));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(find.text('Заказ готов'));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      tester.getTopLeft(find.byType(BottomSheet)) + const Offset(120, 12),
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(find.text('Прочитать все'));
    await tester.pump();

    expect(markAllStarted, isTrue);
    expect(find.byKey(const ValueKey('read-magnet')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 230));
    expect(find.byKey(const ValueKey('read-magnet')), findsOneWidget);
    expect(find.text('Прочитать все'), findsNothing);

    response.complete(
      http.Response(
        '{"success":true}',
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-magnet')), findsNothing);
    expect(find.text('✓ Всё прочитано'), findsOneWidget);
    expect(openedOrder, isNull);
    await tester.tap(find.text('Заказ готов'));
    await tester.pumpAndSettle();
    expect(openedOrder, isNull);
    await tester.tap(find.text('К заказу'));
    await tester.pumpAndSettle();
    expect(openedOrder, '102');
    expect(reads, 1);
    api.dispose();
  });
}
