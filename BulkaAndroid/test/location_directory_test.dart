import 'package:bulka_bonus/main.dart';
import 'package:bulka_bonus/widgets/yandex_map/yandex_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const branch = BakeryLocation(
  id: 'one',
  name: 'Ardager',
  city: 'Актау',
  address: '9-й микрорайон, 30/3',
  latitude: 43.65,
  longitude: 51.16,
  hours: {
    'daily': {'open': '08:00', 'close': '21:00'},
  },
);

const branchWithSundayOff = BakeryLocation(
  id: 'one-with-sunday-off',
  name: 'Ardager',
  city: 'Актау',
  address: '9-й микрорайон, 30/3',
  latitude: 43.65,
  longitude: 51.16,
  hours: {
    'daily': {'open': '08:00', 'close': '21:00'},
    'sun': {'closed': true},
  },
);

class DirectoryApi extends BulkaApiClient {
  @override
  Future<List<BakeryLocation>> getFulfillmentLocations() async => const [
    branch,
    BakeryLocation(
      id: 'other-in-aktau',
      name: 'Dukat',
      city: 'Актау',
      address: '17-й микрорайон, 23/1',
      latitude: 43.67,
      longitude: 51.20,
    ),
    BakeryLocation(
      id: 'two',
      name: 'Almaty bakery',
      city: 'Алматы',
      address: 'Абая, 10',
      deliveryEnabled: true,
    ),
    BakeryLocation(
      id: 'hidden',
      name: 'Inactive',
      city: 'Актау',
      address: '',
      active: false,
    ),
  ];
}

void main() {
  setUp(() {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({});
  });

  test('2GIS opens a branch in the correct Kazakhstan city', () {
    expect(bakeryDirectionsUri(branch).host, '2gis.kz');
    expect(
      Uri.decodeComponent(bakeryDirectionsUri(branch).path),
      '/aktau/directions/points/|51.16,43.65',
    );
    expect(
      bakeryDirectionsUri(
        const BakeryLocation(
          id: 'x',
          name: 'Bakery',
          city: 'Астана',
          address: '',
          latitude: 51.13,
          longitude: 71.42,
          twoGisId: '70000001000000000',
        ),
      ).path,
      '/astana/firm/70000001000000000',
    );
    expect(
      bakeryDirectionsUri(
        const BakeryLocation(
          id: 'x',
          name: 'Bakery',
          city: 'Актау',
          address: '10',
        ),
      ).path,
      startsWith('/aktau/search/Bulka'),
    );
  });

  test('hours use branch time, closing boundary and individual days off', () {
    expect(
      bakeryHoursToday(branch, DateTime.utc(2026, 9, 7, 2, 59)).open,
      false,
    );
    expect(bakeryHoursToday(branch, DateTime.utc(2026, 9, 7, 3)).open, true);
    expect(bakeryHoursToday(branch, DateTime.utc(2026, 9, 7, 16)).open, false);
    expect(
      bakeryHoursToday(branchWithSundayOff, DateTime.utc(2026, 9, 6, 8)).label,
      'Выходной',
    );
  });

  test('overnight hours stay open after midnight until the closing time', () {
    const overnight = BakeryLocation(
      id: 'overnight',
      name: 'Night bakery',
      city: 'Актау',
      address: '19а',
      hours: {
        'daily': {'open': '08:00', 'close': '02:00'},
      },
    );

    expect(
      bakeryHoursToday(overnight, DateTime.utc(2026, 9, 12, 19, 7)).open,
      true,
    );
    expect(
      bakeryHoursToday(overnight, DateTime.utc(2026, 9, 12, 20, 59)).open,
      true,
    );
    expect(
      bakeryHoursToday(overnight, DateTime.utc(2026, 9, 12, 21)).open,
      false,
    );
    expect(
      bakeryHoursToday(overnight, DateTime.utc(2026, 9, 13, 3)).open,
      true,
    );
  });

  test('previous day overnight hours carry into a configured day off', () {
    const saturdayNight = BakeryLocation(
      id: 'saturday-night',
      name: 'Night bakery',
      city: 'Актау',
      address: '19а',
      hours: {
        'sat': {'open': '08:00', 'close': '02:00'},
        'sun': {'closed': true},
      },
    );

    final afterMidnight = bakeryHoursToday(
      saturdayNight,
      DateTime.utc(2026, 9, 12, 19, 7),
    );
    expect(afterMidnight.open, true);
    expect(afterMidnight.label, '08:00 – 02:00');
    expect(
      bakeryHoursToday(saturdayNight, DateTime.utc(2026, 9, 12, 22)).open,
      false,
    );
  });

  test('open locations are listed first and keep their relative order', () {
    const closed = BakeryLocation(
      id: 'closed',
      name: 'Closed first from API',
      city: 'Актау',
      address: '1',
      hours: {
        'daily': {'open': '08:00', 'close': '21:00'},
      },
    );
    const unknown = BakeryLocation(
      id: 'unknown',
      name: 'Unknown hours',
      city: 'Актау',
      address: '2',
    );
    const openOne = BakeryLocation(
      id: 'open-one',
      name: 'Open one',
      city: 'Актау',
      address: '3',
      hours: {
        'daily': {'open': '08:00', 'close': '23:30'},
      },
    );
    const openTwo = BakeryLocation(
      id: 'open-two',
      name: 'Open two',
      city: 'Актау',
      address: '4',
      hours: {
        'daily': {'open': '09:00', 'close': '23:45'},
      },
    );

    final ordered = orderBakeryLocationsOpenFirst(const [
      closed,
      unknown,
      openOne,
      openTwo,
    ], DateTime.utc(2026, 11, 25, 17, 35));

    expect(ordered.map((branch) => branch.id), [
      'open-one',
      'open-two',
      'closed',
      'unknown',
    ]);
  });

  for (final language in ['ru', 'kk', 'en']) {
    testWidgets(
      'directory city picker and inline selection work in $language',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        appLanguageNotifier.value = language;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildBulkaTheme(),
            home: Scaffold(body: LocationDirectoryScreen(api: DirectoryApi())),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ardager'), findsOneWidget);
        expect(find.text('Inactive'), findsNothing);
        await tester.tap(find.text('Ardager'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('directory_route'.tr), findsWidgets);
        expect(find.byType(BottomSheet), findsNothing);
        expect(
          find.ancestor(
            of: find.text('Ardager'),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.selected == true,
            ),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('08:00 – 21:00'), findsWidgets);
        await tester.tap(find.text(localizeCityName('Актау')));
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        expect(sheet, findsOneWidget);
        expect(find.text('directory_city'.tr), findsOneWidget);
        expect(find.byTooltip('close_btn'.tr), findsOneWidget);
        expect(
          find.descendant(of: sheet, matching: find.byIcon(Icons.check)),
          findsOneWidget,
        );
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        await tester.tap(find.text(localizeCityName('Актау')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Алматы'));
        await tester.pumpAndSettle();
        expect(find.text('Almaty bakery'), findsOneWidget);
        expect(find.text('Ardager'), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('directory_city'), 'Алматы');
        expect(prefs.getString('selected_bakery_location_id'), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('search filters map and list and selecting a result focuses it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBulkaTheme(),
        home: Scaffold(body: LocationDirectoryScreen(api: DirectoryApi())),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('directory-search'));
    final map = find.byType(YandexMapView);
    final initialMapHeight = tester.getSize(map).height;
    await tester.enterText(search, '23/1 17');
    await tester.pumpAndSettle();
    expect(tester.getSize(map).height, lessThan(initialMapHeight));
    expect(find.text('Ardager'), findsNothing);
    expect(
      tester.widget<YandexMapView>(map).branches.single.id,
      'other-in-aktau',
    );

    await tester.tap(find.text('Dukat'));
    await tester.pumpAndSettle();
    final focusedMap = tester.widget<YandexMapView>(map);
    expect(focusedMap.branches.single.selected, isTrue);
    expect(focusedMap.zoom, 15);
    expect(tester.getSize(map).height, initialMapHeight);

    await tester.enterText(search, 'нет точки');
    await tester.pumpAndSettle();
    expect(find.text('locations_search_empty'.tr), findsOneWidget);
    expect(tester.widget<YandexMapView>(map).branches, isEmpty);
    await tester.tap(find.byTooltip('catalog_clear_search'.tr));
    await tester.pumpAndSettle();
    expect(tester.widget<YandexMapView>(map).branches, hasLength(2));
    expect(tester.takeException(), isNull);
  });
}
