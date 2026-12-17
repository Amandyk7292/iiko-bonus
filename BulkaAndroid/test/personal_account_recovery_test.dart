import 'dart:async';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AccountApi extends BulkaApiClient {
  _AccountApi()
    : super(
        client: MockClient((_) async => throw StateError('Unexpected request')),
      );
  final events = StreamController<Map<String, dynamic>>.broadcast();
  bool offline = true;
  int calls = 0;
  double balance = 1200;
  final created = <String>[];
  final amounts = <int>[];
  Completer<Map<String, dynamic>>? delayedCheck;
  final recovered = <String>[];
  String? topupStatus = 'pending';
  bool loseTopupResponse = true;

  @override
  Future<Map<String, dynamic>> checkPersonalAccountTopup(
    String id, {
    bool resume = false,
  }) async {
    recovered.add(id);
    return {
      'operationId': id,
      'paymentStatus': topupStatus,
      'amount': 1500,
      if (resume && topupStatus == 'pending')
        'redirectUrl': 'https://bulka.com.kz/forte-widget',
    };
  }

  @override
  Stream<Map<String, dynamic>> get customerEvents => events.stream;
  @override
  void reconnectEvents() {}
  @override
  Future<Map<String, dynamic>> getPersonalAccount() async {
    calls++;
    if (offline) throw http.ClientException('offline');
    return {
      'enabled': true,
      'blocked': false,
      'balance': balance,
      'entries': [
        {
          'kind': 'payment',
          'createdAt': '2026-11-05T12:00:00',
          'amount': -2450,
          'orderNumber': '42',
        },
        {'kind': 'topup', 'createdAt': '2026-11-04T10:00:00', 'amount': 5000},
        {'kind': 'refund', 'createdAt': '2026-11-04T09:00:00', 'amount': 700},
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> createPersonalAccountTopup(
    String requestId,
    int amount,
  ) async {
    created.add(requestId);
    amounts.add(amount);
    if (loseTopupResponse) throw http.ClientException('offline');
    return {'operationId': 'registered-topup', 'paymentStatus': topupStatus};
  }

  @override
  Future<Map<String, dynamic>> recoverPersonalAccountTopup(
    String requestId,
  ) async {
    recovered.add(requestId);
    if (requestId == 'old-request' && delayedCheck != null) {
      return delayedCheck!.future;
    }
    if (topupStatus == null) {
      throw ApiException('missing', code: 'PERSONAL_ACCOUNT_TOPUP_NOT_FOUND');
    }
    return {'operationId': 'registered-topup', 'paymentStatus': topupStatus};
  }
}

void main() {
  testWidgets('history cascades from icon to label to amount only once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    appLanguageNotifier.value = 'ru';
    final api = _AccountApi()..offline = false;
    await tester.pumpWidget(MaterialApp(home: PersonalAccountScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('history-filter-refund')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 195));
    final list = find.byKey(const ValueKey('history-list-refund'));
    double alpha(Finder target) => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.descendant(of: list, matching: target),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;
    expect(
      alpha(find.byIcon(Icons.replay_rounded)),
      greaterThan(alpha(find.text('Возврат'))),
    );
    expect(
      alpha(find.text('Возврат')),
      greaterThan(alpha(find.text('+700 ₸'))),
    );
    await tester.pumpAndSettle();
    expect(alpha(find.text('+700 ₸')), 1);
    api.balance = 1400;
    api.events.add({'type': 'personal-account.updated'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(alpha(find.text('+700 ₸')), 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    api.dispose();
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'history keeps latest selection through rapid taps and refresh, reduced: $reduced',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        appLanguageNotifier.value = 'ru';
        final api = _AccountApi()..offline = false;
        tester.view.physicalSize = const Size(320, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: reduced,
                textScaler: TextScaler.linear(1.25),
              ),
              child: child!,
            ),
            home: PersonalAccountScreen(api: api),
          ),
        );
        await tester.pumpAndSettle();
        final indicator = find.byKey(const ValueKey('history-indicator'));
        for (final kind in ['refund', 'topup', 'all', 'payment']) {
          await tester.tap(find.byKey(ValueKey('history-filter-$kind')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 70));
          expect(indicator, reduced ? findsNothing : findsOneWidget);
          expect(find.byKey(ValueKey('history-list-$kind')), findsOneWidget);
        }
        await tester.pumpAndSettle();
        expect(indicator, findsNothing);
        expect(find.byKey(const ValueKey('history-list-all')), findsNothing);
        api.events.add({'type': 'personal-account.updated'});
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('history-list-payment')),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Фильтры операций'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('history-list-all')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await api.events.close();
        api.dispose();
      },
    );
  }

  for (final entry in {
    'cancelled': 'closed',
    'returned': 'closed',
    'restored': 'closed',
    'failed': 'unfinished',
    'successful': 'waiting',
  }.entries) {
    testWidgets('bank return ${entry.key} cannot override a late credit', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      appLanguageNotifier.value = 'ru';
      final api = _AccountApi()..offline = false;
      final restored = entry.key == 'restored';
      if (restored) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          customerPreferenceKey(
            'personal_account_topup',
            api.sessionCacheScope,
          ),
          '{"topupId":"topup","amount":1500}',
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: PersonalAccountScreen(
            api: api,
            initialTopupId: restored ? null : 'topup',
            returnStatus: restored ? null : entry.key,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Счёт пополнен'), findsNothing);
      if (entry.value == 'closed') {
        for (final seconds in [0, 5]) {
          await tester.pump(Duration(seconds: seconds));
          await tester.pumpAndSettle();
          expect(find.text('История операций'), findsOneWidget);
          expect(find.text('Оплата не завершена'), findsNothing);
          expect(find.text('Окно оплаты закрыто'), findsNothing);
          expect(find.text('Ждём ответ банка'), findsNothing);
          expect(find.byKey(const ValueKey('topup-check-now')), findsNothing);
          expect(find.byKey(const ValueKey('topup-result-done')), findsNothing);
        }
      } else {
        expect(
          find.byKey(ValueKey('topup-result-${entry.value}')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('topup-result-done')), findsNothing);
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
      }
      if (entry.value == 'closed') {
        expect(find.text('Пополнить счёт'), findsOneWidget);
        expect(find.text('Продолжить пополнение'), findsNothing);
      } else {
        expect(find.text('Продолжить пополнение'), findsOneWidget);
      }
      expect(find.text('Проверяем пополнение'), findsNothing);
      api.topupStatus = 'paid';
      api.events.add({'type': 'personal-account.updated'});
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('+1 500 ₸'), findsOneWidget);
      expect(api.created, isEmpty);
      final checks = api.recovered.length;
      await tester.pump(const Duration(seconds: 30));
      expect(api.recovered.length, checks);
      await tester.pumpWidget(const SizedBox.shrink());
      await api.events.close();
      api.dispose();
    });
  }

  testWidgets('closed form allows a fresh amount during a late bank check', (
    tester,
  ) async {
    final api = _AccountApi()..offline = false;
    final key = customerPreferenceKey(
      'personal_account_topup',
      api.sessionCacheScope,
    );
    SharedPreferences.setMockInitialValues({
      key: '{"requestId":"old-request","topupId":"old-form","amount":1500}',
    });
    final late = Completer<Map<String, dynamic>>();
    api.delayedCheck = late;
    await tester.pumpWidget(
      MaterialApp(
        home: PersonalAccountScreen(
          api: api,
          initialTopupId: 'old-form',
          returnStatus: 'cancelled',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.recovered, ['old-request']);
    final open = find.byKey(const ValueKey('personal-account-topup'));
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    expect(api.created, isEmpty);
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('personal-account-topup-amount')),
      '5000',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-confirm-amount')));
    await tester.pumpAndSettle();
    expect(api.amounts, [5000]);
    expect(api.created.single, isNot('old-request'));
    late.complete({
      'operationId': 'old-form',
      'paymentStatus': 'paid',
      'amount': 1500,
    });
    await tester.pumpAndSettle();
    expect(find.text('+1 500 ₸'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(key), contains(api.created.single));
    expect(prefs.getString(key), isNot(contains('old-form')));
    api.topupStatus = 'paid';
    api.events.add({'type': 'personal-account.updated'});
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('+5 000 ₸'), findsOneWidget);
    expect(prefs.getString(key), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    api.dispose();
  });

  for (final status in ['declined', 'cancelled', 'expired', 'refunded']) {
    testWidgets('full-screen top-up result for $status', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final api = _AccountApi()
        ..offline = false
        ..topupStatus = status;
      await tester.pumpWidget(
        MaterialApp(
          home: PersonalAccountScreen(
            api: api,
            initialTopupId: 'topup',
            returnStatus: 'successful',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final expected =
          {'declined': 'failed', 'refunded': 'reversed'}[status] ?? status;
      expect(find.byKey(ValueKey('topup-result-$expected')), findsOneWidget);
      expect(find.text('Счёт пополнен'), findsNothing);
      expect(find.byKey(const ValueKey('topup-result-done')), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Пополнить счёт'), findsOneWidget);
      expect(api.created, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await api.events.close();
      api.dispose();
    });
  }

  for (final reduced in [false, true]) {
    testWidgets('top-up coin lands once (reduced motion: $reduced)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final api = _AccountApi()..offline = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: child!,
          ),
          home: PersonalAccountScreen(api: api),
        ),
      );
      await tester.pumpAndSettle();
      final open = find.byKey(const ValueKey('personal-account-topup'));
      final coin = find.byKey(const ValueKey('topup-coin'));
      double translation() =>
          tester.widget<Transform>(coin).transform.storage[13];
      await tester.tap(open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      if (reduced) {
        expect(translation(), 0);
      } else {
        expect(translation(), lessThan(-50));
      }
      await tester.tap(find.byKey(const ValueKey('topup-plus')));
      await tester.pump(const Duration(milliseconds: 380));
      expect(translation(), closeTo(0, .01));
      expect(find.text('2 700 ₸'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('topup-minus')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(translation(), closeTo(0, .01));

      final plus = find.byKey(const ValueKey('topup-plus'));
      final minus = find.byKey(const ValueKey('topup-minus'));
      double transform(String key, int index) => tester
          .widget<Transform>(find.byKey(ValueKey(key)))
          .transform
          .storage[index];
      for (final increasing in [true, false]) {
        await tester.tap(increasing ? plus : minus);
        await tester.pump();
        final slide = transform('topup-amount-slide', 13);
        expect(slide, reduced ? 0 : (increasing ? 11 : -11));
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          transform(increasing ? 'topup-plus-scale' : 'topup-minus-scale', 0),
          closeTo(reduced ? 1 : .83, .01),
        );
        expect(
          transform(increasing ? 'topup-minus-scale' : 'topup-plus-scale', 0),
          1,
        );
      }
      // Fast taps must count even before the next animation frame.
      await tester.tap(plus);
      await tester.tap(plus);
      await tester.tap(minus);
      await tester.pumpAndSettle();
      expect(find.text('2 700 ₸'), findsOneWidget);
      expect(transform('topup-amount-slide', 13), 0);
      expect(transform('topup-minus-scale', 0), 1);
      expect(translation(), closeTo(0, .01));
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();
      expect(coin, findsNothing);
      await tester.tap(open);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 330));
      expect(translation(), reduced ? equals(0) : lessThan(-50));
      await tester.pumpWidget(const SizedBox.shrink());
      await api.events.close();
      api.dispose();
    });
  }

  testWidgets('small Kazakh top-up sheet stays usable above the keyboard', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    appLanguageNotifier.value = 'kk';
    addTearDown(() => appLanguageNotifier.value = 'ru');
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final api = _AccountApi()
      ..offline = false
      ..balance = 15410.25;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: PersonalAccountScreen(api: api),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personal-account-topup')));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 285);
    await tester.enterText(
      find.byKey(const ValueKey('personal-account-topup-amount')),
      '5000',
    );
    await tester.pumpAndSettle();
    expect(find.text('20 410,25 ₸'), findsOneWidget);
    final confirm = find.byKey(const ValueKey('account-confirm-amount'));
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(confirm).dy, lessThanOrEqualTo(355.1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    api.dispose();
  });

  testWidgets('filters local days and validates amount before payment', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    appLanguageNotifier.value = 'ru';
    final api = _AccountApi()..offline = false;
    await tester.pumpWidget(MaterialApp(home: PersonalAccountScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Возвраты'));
    await tester.pumpAndSettle();
    expect(find.text('5 ноября 2026'), findsNothing);
    expect(find.text('+700 ₸'), findsOneWidget);
    expect(find.text('+5 000 ₸'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('personal-account-topup')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('personal-account-topup-amount'));
    expect(find.text('2 200 ₸'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('topup-plus')));
    await tester.pumpAndSettle();
    expect(find.text('2 700 ₸'), findsOneWidget);
    expect(find.text('Пополнить на 1 500 ₸'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('topup-minus')));
    await tester.pumpAndSettle();
    expect(find.text('2 200 ₸'), findsOneWidget);
    await tester.enterText(field, '200000');
    await tester.pumpAndSettle();
    expect(find.text('201 200 ₸'), findsOneWidget);
    await tester.enterText(field, '200001');
    await tester.pumpAndSettle();
    expect(find.text('—'), findsOneWidget);
    await tester.enterText(field, '100');
    await tester.pumpAndSettle();
    expect(find.text('1 300 ₸'), findsOneWidget);
    await tester.enterText(field, '99');
    await tester.pumpAndSettle();
    expect(find.textContaining('Введите целую сумму'), findsOneWidget);
    await tester.tap(find.text('2 000 ₸'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, '2000');
    expect(find.text('3 200 ₸'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(api.created, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    api.dispose();
  });

  testWidgets('lost top-up response is recovered after restarting the screen', (
    tester,
  ) async {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final api = _AccountApi()..offline = false;
    final topup = find.byKey(const ValueKey('personal-account-topup'));
    final app = MaterialApp(
      theme: buildBulkaTheme(),
      home: PersonalAccountScreen(api: api),
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.text('Заказ №42'), findsOneWidget);
    expect(find.text('5 ноября 2026'), findsOneWidget);
    expect(find.text('4 ноября 2026'), findsOneWidget);
    expect(find.text('−2 450 ₸'), findsOneWidget);
    expect(find.text('+5 000 ₸'), findsOneWidget);
    expect(find.text('+700 ₸'), findsOneWidget);
    expect(find.text('Обновить'), findsNothing);
    await tester.tap(topup);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-confirm-amount')));
    await tester.pumpAndSettle();
    final requestId = api.created.single;
    expect(api.recovered.last, requestId);
    expect(find.text('Проверяем пополнение'), findsOneWidget);
    expect(topup, findsNothing);
    final accountReads = api.calls;
    await tester.pump(const Duration(seconds: 5));
    expect(api.recovered.length, greaterThan(1));
    expect(api.calls, accountReads);

    await tester.pumpWidget(const SizedBox.shrink());
    api.topupStatus = 'paid';
    api.balance = 2200;
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(api.created, [requestId]);
    expect(api.recovered.last, requestId);
    expect(find.text('Деньги зачислены на личный счёт'), findsOneWidget);
    expect(find.text('+1 000 ₸'), findsOneWidget);
    expect(find.byKey(const ValueKey('topup-result-done')), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('2 200 ₸'), findsOneWidget);
    final idleReads = api.calls;
    final idleChecks = api.recovered.length;
    await tester.pump(const Duration(seconds: 10));
    expect(api.calls, idleReads);
    expect(api.recovered.length, idleChecks);
    api.balance = 2300;
    api.events.add({'type': 'personal-account.updated'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('2 300 ₸'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await api.events.close();
    api.dispose();
  });

  testWidgets(
    'a missing top-up reuses the same request until confirmed failed',
    (tester) async {
      appLanguageNotifier.value = 'ru';
      SharedPreferences.setMockInitialValues({});
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = _AccountApi()
        ..offline = false
        ..topupStatus = null;
      await tester.pumpWidget(
        MaterialApp(home: PersonalAccountScreen(api: api)),
      );
      await tester.pumpAndSettle();
      final topup = find.byKey(const ValueKey('personal-account-topup'));
      await tester.tap(topup);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('account-confirm-amount')));
      await tester.pumpAndSettle();
      final requestId = api.created.single;
      expect(find.text('Продолжить пополнение'), findsOneWidget);
      api
        ..topupStatus = 'failed'
        ..loseTopupResponse = false;
      await tester.tap(topup);
      await tester.pumpAndSettle();
      expect(api.created, [requestId, requestId]);
      expect(find.text('Пополнение не прошло'), findsOneWidget);
      expect(find.byKey(const ValueKey('topup-result-done')), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.tap(topup);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('account-confirm-amount')));
      await tester.pumpAndSettle();
      expect(api.created.last, isNot(requestId));
      await tester.pumpWidget(const SizedBox.shrink());
      await api.events.close();
      api.dispose();
    },
  );

  for (final recovery in ['connected', 'resume', 'retry', 'backoff']) {
    testWidgets(
      'personal account returns after initial offline via $recovery',
      (tester) async {
        final api = _AccountApi();
        var available = false;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: buildBulkaTheme(),
            home: Scaffold(
              body: PersonalAccountOption(
                api: api,
                selected: false,
                onAvailable: (value) => available = value,
                onSelect: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(api.calls, 1);
        expect(available, isFalse);
        expect(
          find.byKey(const ValueKey('checkout-personal-account-retry')),
          findsOneWidget,
        );
        api.offline = false;
        switch (recovery) {
          case 'connected':
            api.events.add({'type': 'connected'});
            await tester.pump();
            // A reconnect supersedes the previous failure's bounded backoff.
            await tester.pump(const Duration(seconds: 2));
          case 'resume':
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.paused,
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
          case 'retry':
            await tester.tap(
              find.byKey(const ValueKey('checkout-personal-account-retry')),
            );
          case 'backoff':
            await tester.pump(const Duration(seconds: 2));
        }
        await tester.pumpAndSettle();
        expect(api.calls, greaterThan(1));
        expect(available, isTrue);
        expect(
          find.byKey(const ValueKey('checkout-personal-account')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('checkout-personal-account-retry')),
          findsNothing,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await api.events.close();
        api.dispose();
      },
    );
  }
  testWidgets(
    'background outage keeps a previously available account and retries',
    (tester) async {
      final api = _AccountApi()..offline = false;
      var available = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: Scaffold(
            body: PersonalAccountOption(
              api: api,
              selected: true,
              onAvailable: (value) => available = value,
              onSelect: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(available, isTrue);
      api.offline = true;
      api.events.add({'type': 'personal-account.updated'});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(available, isTrue);
      expect(
        find.byKey(const ValueKey('checkout-personal-account')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout-personal-account-retry')),
        findsOneWidget,
      );
      api.offline = false;
      await tester.tap(
        find.byKey(const ValueKey('checkout-personal-account-retry')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('checkout-personal-account-retry')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await api.events.close();
      api.dispose();
    },
  );
}
