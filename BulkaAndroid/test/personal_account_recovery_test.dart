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
  final recovered = <String>[];
  String? topupStatus = 'pending';
  bool loseTopupResponse = true;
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
        {'kind': 'payment', 'amount': -2450, 'orderNumber': '42'},
        {'kind': 'topup', 'amount': 5000},
        {'kind': 'refund', 'amount': 700},
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> createPersonalAccountTopup(
    String requestId,
    int amount,
  ) async {
    created.add(requestId);
    if (loseTopupResponse) throw http.ClientException('offline');
    return {'operationId': 'registered-topup', 'paymentStatus': topupStatus};
  }

  @override
  Future<Map<String, dynamic>> recoverPersonalAccountTopup(
    String requestId,
  ) async {
    recovered.add(requestId);
    if (topupStatus == null) {
      throw ApiException('missing', code: 'PERSONAL_ACCOUNT_TOPUP_NOT_FOUND');
    }
    return {'operationId': 'registered-topup', 'paymentStatus': topupStatus};
  }
}

void main() {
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
    expect(find.text('−2 450 ₸ · Заказ №42'), findsOneWidget);
    expect(find.text('+5 000 ₸ · Пополнение'), findsOneWidget);
    expect(find.text('+700 ₸ · Возврат'), findsOneWidget);
    expect(find.text('Обновить'), findsNothing);
    await tester.tap(topup);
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
      final requestId = api.created.single;
      expect(find.text('Продолжить пополнение'), findsOneWidget);
      api
        ..topupStatus = 'failed'
        ..loseTopupResponse = false;
      await tester.tap(topup);
      await tester.pumpAndSettle();
      expect(api.created, [requestId, requestId]);
      expect(find.text('Пополнение не прошло'), findsOneWidget);
      await tester.tap(topup);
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
