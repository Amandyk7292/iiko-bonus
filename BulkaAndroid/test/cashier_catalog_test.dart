import 'dart:async';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StockApi extends StaffApiClient {
  StockApi({
    this.largeCatalog = false,
    this.frontConnected = false,
    this.showCounters = false,
  });
  final bool largeCatalog;
  final bool frontConnected;
  final bool showCounters;
  bool manual = true;
  final changes = <Map<String, dynamic>>[];
  final eventsFeed = StreamController<Map<String, dynamic>>.broadcast();
  num quantity = 5;
  int revision = 1;
  String unit = 'шт';
  bool stopped = false;
  @override
  Stream<Map<String, dynamic>> events({String? lastEventId}) =>
      eventsFeed.stream;
  @override
  Future<dynamic> request(
    String endpoint, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
    Map<String, String> headers = const {},
    Map<String, String> query = const {},
  }) async {
    if (endpoint == '/scope') {
      return {
        'locations': [
          {'id': 'branch', 'name': '19а ЖК Жасыл дала'},
        ],
        'selectedBranchId': 'branch',
      };
    }
    if (method == 'PATCH') {
      final change = Map<String, dynamic>.from(body as Map);
      changes.add(change);
      if (change['expectedRevision'] != revision) {
        throw const StaffApiException(409, 'conflict', 'Остаток уже изменился');
      }
      if (change.containsKey('sourceQuantity')) {
        final entered = change['sourceQuantity'] as num;
        quantity = change['stockReason'] == 'receipt'
            ? quantity + entered
            : entered;
        unit = '${change['unit'] ?? unit}';
      }
      if (change.containsKey('manualStop')) {
        stopped = change['manualStop'] as bool;
      }
      if (change['useIiko'] == true) {
        quantity = 3;
        manual = false;
      }
      revision++;
      return {
        'success': true,
        'inventory': {
          'sourceQuantity': quantity,
          'availableQuantity': quantity - 1,
          'reserved': 1,
          'manualStop': stopped,
          'revision': revision,
          'stockSource': manual ? 'manual' : 'iiko',
          'frontQuantity': 3,
          'quantityStep': unit == 'кг' ? 0.001 : 1,
          'unit': unit,
        },
      };
    }
    if (endpoint == '/staff/catalog') {
      return {
        'frontSync': {
          'configured': frontConnected,
          'connected': frontConnected,
        },
        'products': [
          {
            'id': 'bun',
            'name': 'Плюшка Московская',
            'category': 'Выпечка',
            'imageUrl': '',
            'sourceQuantity': quantity,
            'availableQuantity': quantity - 1,
            'reserved': 1,
            'manualStop': stopped,
            'revision': revision,
            'quantityStep': unit == 'кг' ? 0.001 : 1,
            'unit': unit,
            if (frontConnected) ...{
              'stockSource': manual ? 'manual' : 'iiko',
              'isIikoProduct': true,
              'frontQuantity': 3,
            },
          },
          {
            'id': 'dessert',
            'name': 'Десерт Молочная девочка',
            'category': 'Десерты',
            'imageUrl': '',
            'sourceQuantity': 0,
            'availableQuantity': 0,
            'reserved': 0,
            'manualStop': true,
            'revision': 1,
          },
          if (largeCatalog)
            for (var i = 0; i < 118; i++)
              {
                'id': 'product-$i',
                'name': i < 8
                    ? [
                        'Баурсак вес',
                        'Блины — 17',
                        'Булочка с корицей',
                        'Булочка с маком',
                        'Ватрушка с творогом',
                        'Десерт Медовик',
                        'Круассан классический',
                        'Смесь для блинов',
                      ][i]
                    : 'Выпечка ${i.toString().padLeft(3, '0')}',
                'category': i < 2 ? 'Блины и бауырсак' : 'Выпечка',
                'imageUrl': '',
                'sourceQuantity': i == 5 ? 0 : 8 + i,
                'availableQuantity': i == 5 ? 0 : 8 + i,
                'reserved': 0,
                'manualStop': i == 5,
                'revision': 1,
              },
        ],
      };
    }
    return {
      'orders': [],
      'total': 0,
      if (showCounters) 'counters': {'newOrders': 7, 'preparing': 3},
    };
  }
}

class SortedStockApi extends StockApi {
  @override
  Future<dynamic> request(
    String endpoint, {
    String method = 'GET',
    Object? body,
    bool authenticated = true,
    Map<String, String> headers = const {},
    Map<String, String> query = const {},
  }) {
    if (endpoint == '/staff/catalog' && method == 'GET') {
      Map<String, dynamic> row(
        String id,
        String name, {
        num? source = 5,
        num? available = 5,
        bool stopped = false,
      }) => {
        'id': id,
        'name': name,
        'category': 'Выпечка',
        'imageUrl': '',
        'sourceQuantity': source,
        'availableQuantity': available,
        'reserved': 0,
        'manualStop': stopped,
        'revision': 1,
        'quantityStep': 1,
        'unit': 'шт',
      };
      return Future.value({
        'frontSync': {'configured': false, 'connected': false},
        'products': [
          row('unknown', 'Без количества', source: null, available: null),
          row('stopped', 'Стоп', stopped: true),
          row('zero', 'Ноль', source: 0, available: 0),
          row('available', 'В наличии', source: 8, available: 8),
        ],
      });
    }
    return super.request(
      endpoint,
      method: method,
      body: body,
      authenticated: authenticated,
      headers: headers,
      query: query,
    );
  }
}

void main() {
  test('cashier search ranks names, layout fixes, typos and categories', () {
    const bun = {'name': 'Плюшка Московская', 'category': 'Выпечка'};
    for (final text in [
      'мос плю',
      'gk.irf',
      'плющка',
      'выпеч',
      'ПЛЮШКА московская!',
    ]) {
      expect(CashierSearch(text).score(bun), greaterThan(0), reason: text);
    }
    expect(
      CashierSearch('медовк').score({'name': 'Мини Медовик'}),
      greaterThan(0),
    );
    expect(CashierSearch('медовк').score(bun), 0);
    expect(CashierSearch('17').score({'name': 'Блины 18'}), 0);
    expect(CashierSearch('тоқ').score({'name': 'Тоқаш'}), greaterThan(0));
    for (final query in [
      'пушка московская',
      'плющка масковская',
      'плюшка московский',
      'плюшкамосковская',
      'gk.irf',
    ]) {
      final hit = CashierSearch(query).match(bun);
      expect(hit.score, greaterThan(0), reason: query);
      expect(hit.suggest, isTrue, reason: query);
    }
    for (final query in [
      '',
      'мос плю',
      'Плюшка Московская!',
      'выпеч',
      'помидоры',
    ]) {
      expect(CashierSearch(query).match(bun).suggest, isFalse, reason: query);
    }
    expect(CashierSearch('плюшка 1800').score({'name': 'Плюшка 1801'}), 0);
    final s = CashierSearch('плюшка');
    expect(s.score(bun), greaterThan(s.score({'name': 'Плюшки'})));
  });

  testWidgets('speech only fills the field, recents never save inventory', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = StockApi(largeCatalog: true);
    addTearDown(api.eventsFeed.close);
    addTearDown(api.close);
    const channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
    final messenger = t.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(
      MaterialApp(
        theme: staffTheme(),
        home: Scaffold(body: CashierCatalog(api: api)),
      ),
    );
    await t.pumpAndSettle();
    final mic = find.byKey(const ValueKey('cashier-voice'));
    final field = find.byType(TextField).first;
    await t.tap(mic);
    await t.pump();
    expect(calls.last.arguments['localeId'], 'ru-RU');
    Future<void> result(String text) async {
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(
            'textRecognition',
            '{"alternates":[{"recognizedWords":"$text","confidence":1.0}],"resultType":2}',
          ),
        ),
        (_) {},
      );
      await t.pumpAndSettle();
    }

    await result('пушка масковская');
    const hint = ValueKey('cashier-suggest-Плюшка Московская');
    expect(find.text('Возможно, вы имели в виду…'), findsOneWidget);
    expect(t.widget<TextField>(field).controller!.text, 'пушка масковская');
    await t.tap(find.byKey(hint));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field).controller!.text, 'Плюшка Московская');
    expect(find.byKey(hint), findsNothing);
    expect(api.changes, isEmpty);
    await t.enterText(field, 'булочкв');
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('cashier-suggest-Булочка с корицей')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cashier-suggest-Булочка с маком')),
      findsOneWidget,
    );
    await t.enterText(field, 'мос плю');
    await t.pumpAndSettle();
    expect(find.text('Возможно, вы имели в виду…'), findsNothing);
    expect(find.text('Найдено: 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('stock-bun')), findsOneWidget);
    await t.tap(find.text('РУС'));
    await t.pumpAndSettle();
    await t.tap(mic);
    await t.pump();
    expect(calls.last.arguments['localeId'], 'kk-KZ');
    await t.tap(mic);
    await t.pump();
    await result('десерт');
    expect(t.widget<TextField>(field).controller!.text, 'мос плю');
    await t.tap(find.widgetWithText(OutlinedButton, '5'));
    await t.pumpAndSettle();
    Navigator.pop(t.element(find.byType(TextField).last));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Очистить поиск'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('recent-bun')));
    await t.pumpAndSettle();
    expect(find.text('Найдено: 1'), findsOneWidget);
    expect(api.changes, isEmpty);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'quick amounts replace the selection, preserve stock until confirmed and allow a zero correction',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = StockApi();
      addTearDown(api.close);
      addTearDown(api.eventsFeed.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: staffTheme(),
          home: Scaffold(body: CashierCatalog(api: api)),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      final apply = find.byKey(const ValueKey('stock-apply'));
      await press(find.widgetWithText(OutlinedButton, '5'));
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('Добавить 1 шт.'), findsOneWidget);
      await press(find.byKey(const ValueKey('stock-preset-3')));
      await press(find.byKey(const ValueKey('stock-preset-5')));
      expect(find.text('Будет 10 шт.'), findsOneWidget);
      await press(find.byTooltip('Уменьшить'));
      expect(find.text('Будет 9 шт.'), findsOneWidget);
      await press(apply);
      expect(find.textContaining('Остаток: 5 → 9 шт'), findsOneWidget);
      await press(find.text('Отмена'));
      expect(api.changes, isEmpty);
      await press(find.text('Задать остаток'));
      await press(find.byKey(const ValueKey('stock-preset-0')));
      expect(find.text('Установить 0 шт.'), findsOneWidget);
      await press(apply);
      expect(api.changes, isEmpty);
      await press(find.text('Сохранить'));
      expect(api.changes.single['stockReason'], 'correction');
      expect(api.changes.single['sourceQuantity'], 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  setUpAll(() async {
    final regular = FontLoader('Montserrat')
      ..addFont(rootBundle.load('assets/fonts/Montserrat-Regular-subset.ttf'));
    await regular.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('assets/fonts/BulkaIcons.ttf'))).load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({'staffKitchenSound': false});
    appLanguageNotifier.value = 'ru';
  });
  testWidgets('cashier badges remain legible above the full stock list', (
    tester,
  ) async {
    final api = StockApi(largeCatalog: true, showCounters: true);
    addTearDown(api.eventsFeed.close);
    addTearDown(api.close);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: staffTheme().copyWith(
          textTheme: ThemeData(fontFamily: 'Montserrat').textTheme,
        ),
        home: RepaintBoundary(
          key: const ValueKey('badge-preview'),
          child: CashierWorkspace(
            api: api,
            user: const {'role': 'cashier'},
            onLogout: () async {},
            nativePushEnabled: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Стоп-лист').last);
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('badge-preview')),
      matchesGoldenFile('goldens/cashier-order-badges.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cashier stock saves quantity, streams changes and stays white', (
    tester,
  ) async {
    final api = StockApi();
    addTearDown(() {
      api.eventsFeed.close();
      api.close();
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: staffTheme().copyWith(
          textTheme: ThemeData(fontFamily: 'Montserrat').textTheme,
        ),
        home: RepaintBoundary(
          key: const ValueKey('screen'),
          child: CashierWorkspace(
            api: api,
            user: const {'role': 'cashier', 'username': 'cashier'},
            onLogout: () async {},
            nativePushEnabled: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('screen')),
      matchesGoldenFile('goldens/cashier-orders.png'),
    );
    await tester.tap(find.text('Кухня').last);
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('screen')),
      matchesGoldenFile('goldens/cashier-kitchen.png'),
    );
    await tester.tap(find.text('Стоп-лист').last);
    await tester.pumpAndSettle();
    expect(find.text('Плюшка Московская'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('screen')),
      matchesGoldenFile('goldens/cashier-stock.png'),
    );
    await tester.tap(find.widgetWithText(OutlinedButton, '5'));
    await tester.pumpAndSettle();
    final input = find.byType(TextField).last;
    await tester.enterText(input, '7');
    await tester.tap(find.byKey(const ValueKey('stock-apply')));
    await tester.pumpAndSettle();
    expect(find.text('Сохранить изменения?'), findsOneWidget);
    expect(api.changes, isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Отмена'));
    await tester.pumpAndSettle();
    expect(api.changes, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      '7',
    );
    await tester.tap(find.byKey(const ValueKey('stock-apply')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Сохранить'),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.changes.single, {
      'expectedRevision': 1,
      'sourceQuantity': 7,
      'stockReason': 'receipt',
      'unit': 'шт',
      'operationId': isA<String>(),
    });
    expect(find.widgetWithText(OutlinedButton, '12'), findsOneWidget);
    api.quantity = 3;
    api.revision++;
    api.eventsFeed.add({
      'type': 'inventory.updated',
      'data': {'branchId': 'branch'},
    });
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, '3'), findsOneWidget);
    final navigation = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(
      Theme.of(
        tester.element(find.byType(NavigationBar)),
      ).navigationBarTheme.backgroundColor,
      Colors.white,
    );
    expect(navigation.selectedIndex, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'returning to Front confirms and restores the register quantity',
    (tester) async {
      final api = StockApi(frontConnected: true);
      addTearDown(() {
        api.eventsFeed.close();
        api.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: staffTheme(),
          home: Scaffold(body: CashierCatalog(api: api)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('iikoFront подключён'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, '5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Использовать остаток iikoFront'));
      await tester.pumpAndSettle();
      expect(api.changes, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Сохранить'),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.changes.single, {'expectedRevision': 1, 'useIiko': true});
      expect(find.widgetWithText(OutlinedButton, '3'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('cashier keeps catalog kilograms for an absolute correction', (
    tester,
  ) async {
    final api = StockApi()..unit = 'кг';
    addTearDown(() {
      api.eventsFeed.close();
      api.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: staffTheme(),
        home: Scaffold(body: CashierCatalog(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '5'));
    await tester.pumpAndSettle();
    expect(find.text('Единица измерения'), findsNothing);
    await tester.tap(find.text('Задать остаток'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1.25');
    await tester.tap(find.byKey(const ValueKey('stock-apply')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Фактический остаток: 5 → 1.25 кг'),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Сохранить'),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.changes.single, {
      'expectedRevision': 1,
      'sourceQuantity': 1.25,
      'stockReason': 'correction',
      'unit': 'кг',
      'operationId': isA<String>(),
    });
    expect(find.widgetWithText(OutlinedButton, '1.25'), findsOneWidget);
  });

  testWidgets('stock list orders available, zero, stopped and unknown', (
    tester,
  ) async {
    final api = SortedStockApi();
    addTearDown(() {
      api.eventsFeed.close();
      api.close();
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: staffTheme(),
        home: Scaffold(body: CashierCatalog(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stock-available')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stock-unknown')),
      120,
      scrollable: find
          .descendant(
            of: find.byType(CashierCatalog),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    expect(find.byKey(const ValueKey('stock-unknown')), findsOneWidget);
  });
  testWidgets(
    '120 products use a lazy list with pinned search and category selection',
    (tester) async {
      final api = StockApi(largeCatalog: true);
      addTearDown(() {
        api.eventsFeed.close();
        api.close();
      });
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: staffTheme(),
          home: RepaintBoundary(
            key: const ValueKey('large-screen'),
            child: CashierWorkspace(
              api: api,
              user: const {'role': 'cashier', 'username': 'cashier'},
              onLogout: () async {},
              nativePushEnabled: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Стоп-лист').last);
      await tester.pumpAndSettle();
      expect(find.text('Найдено: 120'), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('large-screen')),
        matchesGoldenFile('goldens/cashier-stock-120.png'),
      );
      final search = find.byType(TextField).hitTestable().first;
      final before = tester.getTopLeft(search);
      final list = find.descendant(
        of: find.byType(CashierCatalog),
        matching: find.byType(ListView),
      );
      await tester.drag(list, const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(search), before);
      await tester.enterText(search, 'Плюшка Московская');
      await tester.pumpAndSettle();
      expect(find.text('Найдено: 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('stock-bun')), findsOneWidget);
      await tester.tap(find.byTooltip('Очистить поиск'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Все категории'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Блины и бауырсак'));
      await tester.pumpAndSettle();
      expect(find.text('Найдено: 2'), findsOneWidget);
      expect(find.text('Блины — 17'), findsOneWidget);
      expect(find.text('Плюшка Московская'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  for (final lang in ['ru', 'kk', 'en']) {
    testWidgets('cashier catalog fits a narrow screen in $lang', (
      tester,
    ) async {
      appLanguageNotifier.value = lang;
      final api = StockApi();
      addTearDown(() {
        api.eventsFeed.close();
        api.close();
      });
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: staffTheme(),
          home: Scaffold(body: CashierCatalog(api: api)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('tablet stock list uses photo-first cards with direct actions', (
    tester,
  ) async {
    final api = StockApi(largeCatalog: true);
    addTearDown(() {
      api.eventsFeed.close();
      api.close();
    });
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: staffTheme(),
        home: Scaffold(body: CashierCatalog(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('Остаток'), findsWidgets);
    expect(find.text('В стоп-лист'), findsWidgets);
    final first = tester.getRect(find.byKey(const ValueKey('stock-product-0')));
    final second = tester.getRect(
      find.byKey(const ValueKey('stock-product-1')),
    );
    expect(first.top, second.top);
    expect(first.width, greaterThan(400));
    expect(tester.takeException(), isNull);
  });
}
