import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:ui' as ui;
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _childId = 'bd648ffb-b4a3-4bf4-9c1e-582663f1f171';
const _childPhone = 'family:$_childId';
const _captureUi = bool.fromEnvironment('BULKA_FAMILY_UI_CAPTURE');
// Production token shape with a deliberate fake signature; cannot authorize a sale.
const _childQrProof =
    'BULKA-FAMILY:$_childId:1:l:1790935500:0123456789abcdef0123456789abcdef';
Map<String, dynamic> _childJson() => {
  'id': _childId,
  'phone': _childPhone,
  'name': 'Алина',
  'balance': 1800,
  'isFamilyChild': true,
  'family': {
    'ownerName': 'Амандық',
    'memberId': _childId,
    'relation': 'child',
    'dailyLimit': 2000,
    'remainingToday': 1500,
  },
};
http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);
Widget _app(Widget home, {double scale = 1}) => MaterialApp(
  theme: buildBulkaTheme(),
  home: home,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
);

Future<void> _loadCaptureFonts(WidgetTester tester) async {
  await tester.runAsync(() async {
    final regular = FontLoader('Montserrat')
      ..addFont(rootBundle.load('assets/fonts/Montserrat-Regular-subset.ttf'));
    final bold = FontLoader('MontserratBold')
      ..addFont(rootBundle.load('assets/fonts/Montserrat-Bold-subset.ttf'));
    final configFile = io.File('.dart_tool/package_config.json').absolute;
    final config = jsonDecode(await configFile.readAsString()) as Map;
    final flutterPackage = (config['packages'] as List).cast<Map>().firstWhere(
      (package) => package['name'] == 'flutter',
    );
    final packageRoot = flutterPackage['rootUri'] as String;
    final flutterRoot = configFile.uri.resolve(
      packageRoot.endsWith('/') ? packageRoot : '$packageRoot/',
    );
    final iconFile = io.File.fromUri(
      flutterRoot.resolve(
        '../../bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
    );
    final icons = FontLoader('MaterialIcons')
      ..addFont(iconFile.readAsBytes().then(ByteData.sublistView));
    await regular.load();
    await bold.load();
    await icons.load();
  });
}

Future<void> _captureFamilyUi(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String filename,
) async {
  if (!_captureUi) return;
  await tester.runAsync(() async {
    final context = boundaryKey.currentContext!;
    await Future.wait([
      precacheImage(
        const AssetImage('assets/brand/loyalty_background.jpg'),
        context,
      ),
      precacheImage(const AssetImage('assets/brand/qr_logo.png'), context),
    ]);
  });
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final image =
        await (boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await io.Directory('outputs').create(recursive: true);
    await io.File('outputs/$filename').writeAsBytes(png!.buffer.asUint8List());
    image.dispose();
  });
}

void _expectLabelInsideClips(WidgetTester tester, Finder label, String reason) {
  final box = tester.renderObject<RenderBox>(label);
  var disclosureClips = 0;
  RenderObject? parent = box.parent;
  while (parent != null) {
    if (parent is RenderClipRect && parent.clipBehavior != Clip.none) {
      final painted = MatrixUtils.transformRect(
        box.getTransformTo(parent),
        Offset.zero & box.size,
      );
      expect(painted.top, greaterThanOrEqualTo(-0.5), reason: reason);
      disclosureClips++;
    }
    parent = parent.parent;
  }
  expect(disclosureClips, greaterThan(0));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'invite amount and submit button fit narrow screens at all text scales',
    (tester) async {
      await _loadCaptureFonts(tester);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = BulkaApiClient(
        client: MockClient((_) async => _json({'success': true})),
      );
      addTearDown(api.dispose);
      for (final lang in ['ru', 'kk']) {
        appLanguageNotifier.value = lang;
        for (final scale in [1.0, 1.3, 2.0]) {
          tester.view.physicalSize = const Size(320, 780);
          final boundaryKey = GlobalKey();
          await tester.pumpWidget(
            _app(
              RepaintBoundary(
                key: boundaryKey,
                child: FamilyFormScreen(
                  key: ValueKey('invite-$lang-$scale'),
                  api: api,
                ),
              ),
              scale: scale,
            ),
          );
          final phone = find.byKey(const ValueKey('family-invite-phone'));
          await tester.enterText(phone, '7012345678');
          final next = find.text(lang == 'ru' ? 'Продолжить' : 'Жалғастыру');
          await tester.ensureVisible(next);
          await tester.tap(next);
          await tester.pumpAndSettle();
          final manual = find.text(
            lang == 'ru' ? 'Ввести сумму' : 'Соманы енгізу',
          );
          await tester.ensureVisible(manual);
          await tester.tap(manual);
          await tester.pumpAndSettle();
          final label = find.descendant(
            of: find.byType(InputDecorator),
            matching: find.text(
              lang == 'ru' ? 'Лимит в день, ₸' : 'Күндік лимит, ₸',
            ),
          );
          await tester.ensureVisible(label);
          await tester.pumpAndSettle();
          expect(label, findsOneWidget);
          expect(tester.getTopLeft(label).dy, greaterThanOrEqualTo(0));
          final actionLabel = find.text(
            lang == 'ru' ? 'Отправить приглашение' : 'Шақыру жіберу',
          );
          await tester.ensureVisible(actionLabel);
          await tester.pumpAndSettle();
          final paragraph = tester.renderObject<RenderParagraph>(actionLabel);
          expect(paragraph.didExceedMaxLines, isFalse);
          final button = find.ancestor(
            of: actionLabel,
            matching: find.byType(FilledButton),
          );
          final textRect = tester.getRect(actionLabel);
          final buttonRect = tester.getRect(button);
          expect(textRect.top, greaterThanOrEqualTo(buttonRect.top + 8));
          expect(textRect.bottom, lessThanOrEqualTo(buttonRect.bottom - 8));
          expect(tester.takeException(), isNull);
          if (scale == 1.3) {
            await _captureFamilyUi(
              tester,
              boundaryKey,
              'family-expanded-invite-320-$lang.png',
            );
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    },
  );

  testWidgets('expanded password field keeps its focused label visible', (
    tester,
  ) async {
    await _loadCaptureFonts(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = BulkaApiClient(
      client: MockClient((_) async => _json({'success': true})),
    );
    addTearDown(api.dispose);
    for (final lang in ['ru', 'kk']) {
      appLanguageNotifier.value = lang;
      for (final scale in [1.0, 1.3, 2.0]) {
        await tester.pumpWidget(
          _app(
            FamilyFormScreen(
              key: ValueKey('manage-child-$lang-$scale'),
              api: api,
              member: {
                'id': _childId,
                'isChild': true,
                'name': 'Алина',
                'relation': 'child',
                'login': 'child_demo',
                'email': 'child@example.test',
              },
            ),
            scale: scale,
          ),
        );
        final disclosure = find.text(
          lang == 'ru' ? 'Изменить пароль' : 'Құпиясөзді өзгерту',
        );
        await tester.ensureVisible(disclosure);
        await tester.tap(disclosure);
        await tester.pumpAndSettle();
        final field = find.byType(TextFormField).last;
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        final label = find.descendant(
          of: field,
          matching: find.text(lang == 'ru' ? 'Пароль' : 'Құпиясөз'),
        );
        _expectLabelInsideClips(
          tester,
          label,
          '$lang at $scale: password label',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  test(
    'child identity and family wallet metadata survive cache and tier copy',
    () {
      final customer = Customer.fromJson(_childJson());
      final restored = Customer.fromJson(
        jsonDecode(jsonEncode(customer.copyWith().toJson())),
      );
      expect(restored.isFamilyChild, isTrue);
      expect(restored.phone, _childPhone);
      expect(restored.family?['remainingToday'], 1500);
      expect(
        matchesCurrentAvatarSave(
          currentCustomer: restored,
          savedPhone: _childPhone,
          apiSessionPhone: _childPhone,
          customerId: _childId,
          phone: _childId.replaceAll(RegExp(r'\D'), ''),
        ),
        isFalse,
      );
    },
  );

  test(
    'child uses dedicated profile and QR endpoints; no orders, cards, referrals, events or FCM calls',
    () async {
      final paths = <String>[];
      final api = BulkaApiClient(
        client: MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path == '/api/family-child/profile') {
            expect(request.method, 'GET');
            return _json({
              'success': true,
              'exists': true,
              'customer': _childJson(),
            });
          }
          expect(request.url.path, '/api/family-child/qr');
          expect(jsonDecode(request.body)['purpose'], 'payment');
          return _json({
            'success': true,
            'token': 'BULKA-FAMILY:proof',
            'expiresAt': DateTime.now()
                .add(const Duration(minutes: 4))
                .millisecondsSinceEpoch,
          });
        }),
      );
      api.setSession(
        accessToken: 'child-token',
        refreshToken: 'FCH-refresh',
        cacheScope: _childPhone,
      );
      addTearDown(api.dispose);
      final events = api.customerEvents.listen((_) {});
      addTearDown(events.cancel);
      expect(
        (await api.getProfile(_childPhone)).customer?.isFamilyChild,
        isTrue,
      );
      expect(
        (await api.getProfileWithoutRefresh(_childPhone)).customer?.phone,
        _childPhone,
      );
      await api.getFamilyQr(payment: true);
      await api.recordAnalyticsEvents([
        {'type': 'app_open'},
      ]);
      await api.registerFcmToken(
        'token',
        platform: 'ios',
        installationId: 'test',
      );
      await api.clearFcmToken(installationId: 'test');
      await PushNotifications.register(api);
      await PushNotifications.requestCustomerPermissionAfterSignIn(api);
      expect(await PushNotifications.unregister(api), isTrue);
      await expectLater(
        api.getCustomerOrders(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'FAMILY_CHILD_RESTRICTED',
          ),
        ),
      );
      await expectLater(
        api.getFortePaymentMethods(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'FAMILY_CHILD_RESTRICTED',
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(paths, [
        '/api/family-child/profile',
        '/api/family-child/profile',
        '/api/family-child/qr',
      ]);
    },
  );

  test(
    'child refresh preserves family alias and retries only the child profile',
    () async {
      var expired = true;
      final api = BulkaApiClient(
        useCookieSessionTransport: false,
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/refresh') {
            expect(jsonDecode(request.body)['refreshToken'], 'FCH-refresh');
            expired = false;
            return _json({
              'accessToken': 'renewed',
              'refreshToken': 'FCH-refresh',
              'sessionIdentity': {'id': _childId, 'phone': _childPhone},
            });
          }
          expect(request.url.path, '/api/family-child/profile');
          return expired
              ? _json({'error': 'expired'}, status: 401)
              : _json({
                  'success': true,
                  'exists': true,
                  'customer': _childJson(),
                });
        }),
      );
      api.setSession(
        accessToken: 'expired',
        refreshToken: 'FCH-refresh',
        cacheScope: _childPhone,
      );
      addTearDown(api.dispose);
      final profile = await api.getProfile(_childPhone);
      expect(profile.customer?.id, _childId);
      expect(api.sessionPhone, _childPhone);
      expect(api.isFamilyChildSession, isTrue);
      expect(api.accessToken, 'renewed');
    },
  );

  testWidgets(
    'expired family QR disappears immediately while replacement is loading',
    (tester) async {
      var now = DateTime(2026, 10, 2, 10);
      var calls = 0;
      final replacement = Completer<http.Response>();
      final api = BulkaApiClient(
        client: MockClient((request) async {
          calls++;
          return calls == 1
              ? _json({
                  'success': true,
                  'token': 'BULKA-FAMILY:first',
                  'expiresAt': now
                      .add(const Duration(seconds: 2))
                      .millisecondsSinceEpoch,
                })
              : replacement.future;
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: FamilyQrWidget(api: api, now: () => now),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('BULKA-FAMILY:first')), findsOneWidget);
      now = now.add(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(QrImageView), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(calls, 2);
      replacement.complete(
        _json({
          'success': true,
          'token': 'BULKA-FAMILY:new',
          'expiresAt': now
              .add(const Duration(minutes: 3))
              .millisecondsSinceEpoch,
        }),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('BULKA-FAMILY:new')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'unavailable QR stays hidden and does not retry every timer tick',
    (tester) async {
      var calls = 0;
      final api = BulkaApiClient(
        client: MockClient((request) async {
          calls++;
          return _json({'error': 'unavailable'}, status: 503);
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(_app(Scaffold(body: FamilyQrWidget(api: api))));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      expect(calls, 1);
      expect(find.byType(QrImageView), findsNothing);
      await tester.tap(find.text('Обновить QR'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'child screen has only cashier QR and wallet allowance on narrow phone in RU and KK',
    (tester) async {
      await _loadCaptureFonts(tester);
      tester.view.physicalSize = const Size(320, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = BulkaApiClient(
        client: MockClient(
          (request) async => _json({
            'success': true,
            'token': _childQrProof,
            'expiresAt': DateTime.now()
                .add(const Duration(minutes: 3))
                .millisecondsSinceEpoch,
          }),
        ),
      );
      addTearDown(api.dispose);
      api.setSession(accessToken: 'child', cacheScope: _childPhone);
      for (final lang in ['ru', 'kk']) {
        final boundaryKey = GlobalKey();
        appLanguageNotifier.value = lang;
        await tester.pumpWidget(
          _app(
            RepaintBoundary(
              key: boundaryKey,
              child: FamilyChildScreen(
                key: ValueKey(lang),
                api: api,
                customer: Customer.fromJson(_childJson()),
                onLogout: () async {},
                onRefresh: () async {},
              ),
            ),
            scale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BottomNavigationBar), findsNothing);
        expect(find.text('Заказы'), findsNothing);
        expect(find.text('Каталог'), findsNothing);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _captureFamilyUi(
          tester,
          boundaryKey,
          'family-child-320-$lang.png',
        );
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'owner dashboard shows shared bonus, adults, child and pending invitation on narrow phone in RU and KK',
    (tester) async {
      await _loadCaptureFonts(tester);
      tester.view.physicalSize = const Size(320, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final paths = <String>[];
      final api = BulkaApiClient(
        client: MockClient((request) async {
          paths.add(request.url.path);
          expect(request.method, 'GET');
          expect(request.url.path, '/api/customer/family');
          return _json({
            'success': true,
            'groupId': 'proof-family',
            'isOwner': true,
            'ownerName': 'Амандық',
            'sharedBalance': 8500,
            'members': [
              {
                'id': 'proof-adult-one',
                'name': 'Мария',
                'relation': 'wife',
                'isChild': false,
                'dailyLimit': 5000,
                'blocked': false,
              },
              {
                'id': 'proof-adult-two',
                'name': 'Болат',
                'relation': 'father',
                'isChild': false,
                'dailyLimit': 0,
                'blocked': true,
              },
              {
                'id': 'proof-child',
                'name': 'Алина',
                'relation': 'child',
                'isChild': true,
                'login': 'Alina.proof',
                'dailyLimit': 2000,
                'blocked': false,
              },
            ],
            'invitations': [],
            'sentInvitations': [
              {
                'id': 'proof-invitation',
                'name': 'Айгүл',
                'relation': 'sister',
                'status': 'pending',
              },
            ],
          });
        }),
      );
      addTearDown(api.dispose);
      for (final lang in ['ru', 'kk']) {
        final boundaryKey = GlobalKey();
        appLanguageNotifier.value = lang;
        await tester.pumpWidget(
          _app(
            RepaintBoundary(
              key: boundaryKey,
              child: FamilyScreen(
                key: ValueKey(lang),
                api: api,
                onRefreshProfile: () async {},
              ),
            ),
            scale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('8 500'), findsOneWidget);
        expect(
          find.text(lang == 'ru' ? 'Общие бонусы' : 'Ортақ бонустар'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('family-invite')), findsOneWidget);
        expect(find.byKey(const ValueKey('family-add-child')), findsOneWidget);
        expect(find.byType(QrImageView), findsNothing);
        expect(
          find.text(lang == 'ru' ? 'Выйти из семьи' : 'Отбасынан шығу'),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await _captureFamilyUi(
          tester,
          boundaryKey,
          'family-owner-320-$lang.png',
        );
        for (final name in ['Мария', 'Болат', 'Алина', 'Айгүл']) {
          await tester.ensureVisible(find.text(name));
          await tester.pumpAndSettle();
          expect(find.text(name), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        expect(find.textContaining('2 000 ₸'), findsOneWidget);
        expect(
          find.textContaining(
            lang == 'ru' ? 'Ожидает ответа' : 'Жауап күтілуде',
          ),
          findsOneWidget,
        );
        await _captureFamilyUi(
          tester,
          boundaryKey,
          'family-owner-members-320-$lang.png',
        );
      }
      expect(paths, ['/api/customer/family', '/api/customer/family']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'recipient accepts invitation from existing account with clear shared bonus consent',
    (tester) async {
      var accepted = false;
      var profileRefreshes = 0;
      final api = BulkaApiClient(
        client: MockClient((request) async {
          if (request.method == 'POST') {
            expect(
              request.url.path,
              '/api/customer/family/invitations/invitation-id/answer',
            );
            expect(jsonDecode(request.body)['decision'], 'accept');
            accepted = true;
            return _json({'success': true, 'status': 'accepted'});
          }
          return _json({
            'success': true,
            'groupId': accepted ? 'group' : null,
            'isOwner': false,
            'ownerName': 'Амандық',
            'memberId': accepted ? 'member' : null,
            'members': [],
            'invitations': accepted
                ? []
                : [
                    {
                      'id': 'invitation-id',
                      'ownerName': 'Амандық',
                      'relation': 'sister',
                      'dailyLimit': 0,
                    },
                  ],
          });
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(
        _app(
          FamilyScreen(
            api: api,
            onRefreshProfile: () async {
              profileRefreshes++;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Принять'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Ваши прежние бонусы сохранятся отдельно'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Принять').last);
      await tester.pumpAndSettle();
      expect(accepted, isTrue);
      expect(profileRefreshes, 1);
      expect(find.text('Выйти из семьи'), findsOneWidget);
      expect(find.text('Пригласить взрослого'), findsNothing);
    },
  );

  testWidgets(
    'five children share a scrollable row and the fifth can be managed',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var count = 4;
      final api = BulkaApiClient(
        client: MockClient(
          (request) async => _json({
            'success': true,
            'isOwner': true,
            'groupId': 'group',
            'members': [
              {
                'id': 'adult',
                'name': 'Анна',
                'relation': 'wife',
                'isChild': false,
                'avatarKey': 'kz_female_02',
              },
              for (var i = 1; i <= count; i++)
                {
                  'id': 'c$i',
                  'name': 'Ребёнок $i',
                  'relation': 'child',
                  'isChild': true,
                  'login': 'child$i',
                  'blocked': i == 2,
                },
            ],
          }),
        ),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(
        _app(FamilyScreen(api: api, onRefreshProfile: () async {})),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('family-add-child')), findsOneWidget);
      expect(
        tester.widget<CustomerAvatar>(find.byType(CustomerAvatar)).avatarKey,
        'kz_female_02',
      );
      count = 5;
      await tester.tap(find.byIcon(Icons.refresh_rounded));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('family-add-child')), findsNothing);
      expect(find.byKey(const ValueKey('family-invite')), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Ребёнок 1')).dy,
        tester.getTopLeft(find.text('Ребёнок 5')).dy,
      );
      await tester.drag(
        find.byKey(const ValueKey('family-members-row')),
        const Offset(-510, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ребёнок 5'));
      await tester.pumpAndSettle();
      expect(find.textContaining('child5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'family sheets stay scrollable above the keyboard and close without saving',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      final api = BulkaApiClient(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          return _json({
            'success': true,
            'isOwner': true,
            'groupId': 'g',
            'members': [
              {
                'id': 'c1',
                'name': 'Данияр',
                'relation': 'child',
                'isChild': true,
                'login': 'danik',
                'dailyLimit': 200000,
              },
            ],
          });
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(
        _app(FamilyScreen(api: api, onRefreshProfile: () async {})),
      );
      await tester.pumpAndSettle();
      for (final editing in [false, true]) {
        final open = editing
            ? find.text('Данияр')
            : find.byKey(const ValueKey('family-add-child'));
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(tester.getTopLeft(find.byType(BottomSheet)).dy, greaterThan(0));
        final limit = find.text('Лимит в день');
        await tester.ensureVisible(limit);
        await tester.tap(limit);
        await tester.pumpAndSettle();
        final field = find.byType(TextFormField).last;
        await tester.ensureVisible(field);
        await tester.tap(field);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        await tester.enterText(field, '2500');
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(find.byType(EditableText).last).dy,
          lessThanOrEqualTo(340),
        );
        final save = find.byType(FilledButton);
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(340));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        final close = find.byIcon(Icons.close_rounded);
        await tester.ensureVisible(close);
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'invitation keeps role, phone and budget on back and sends only on confirmation',
    (tester) async {
      Map? sent;
      final api = BulkaApiClient(
        client: MockClient((request) async {
          if (request.method == 'POST') {
            expect(request.url.path, '/api/customer/family/invitations');
            sent = jsonDecode(request.body) as Map;
          }
          return _json({'success': true, 'members': [], 'isOwner': true});
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(
        _app(FamilyScreen(api: api, onRefreshProfile: () async {})),
      );
      await tester.pumpAndSettle();
      final open = find.byKey(const ValueKey('family-invite'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      final phone = find.byKey(const ValueKey('family-invite-phone'));
      await tester.enterText(phone, '+77762003590');
      final sister = find.byKey(const ValueKey('family-role-sister'));
      await tester.tap(sister);
      final next = find.text('Продолжить');
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(sent, isNull);
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(find.text('500 ₸'), findsOneWidget);
      await tester.tap(find.text('Назад'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '776 200 3590',
      );
      expect(
        tester
            .widget<Semantics>(
              find.ancestor(of: sister, matching: find.byType(Semantics)).first,
            )
            .properties
            .selected,
        isTrue,
      );
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('500 ₸'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pumpAndSettle();
      expect(find.text('0 ₸'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(phone, findsOneWidget);
      await tester.tap(next);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ввести сумму'));
      await tester.pumpAndSettle();
      final custom = find.byType(TextFormField);
      await tester.enterText(custom, '200001');
      final send = find.text('Отправить приглашение');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent, isNull);
      expect(
        find.text('Введите целую сумму от 0 до 200 000 ₸'),
        findsOneWidget,
      );
      await tester.enterText(custom, '1375');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent, {
        'phone': '+77762003590',
        'relation': 'sister',
        'dailyLimit': 1375,
      });
      expect(find.byType(BottomSheet), findsNothing);
    },
  );

  testWidgets(
    'adult invite is phone plus role; no login or password is created',
    (tester) async {
      Map? sent;
      final api = BulkaApiClient(
        client: MockClient((request) async {
          sent = jsonDecode(request.body) as Map;
          return _json({'success': true});
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(_app(FamilyFormScreen(api: api)));
      expect(find.text('Пароль'), findsNothing);
      final phone = find.byKey(const ValueKey('family-invite-phone'));
      final submit = find.text('Продолжить');
      expect(find.text('+7'), findsOneWidget);
      expect(find.text('000 000 0000'), findsOneWidget);
      await tester.enterText(phone, '7881234567');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(sent, isNull);
      await tester.enterText(phone, '+7 700 123 45 67');
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: phone, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        '700 123 4567',
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(sent, isNull);
      await tester.tap(find.text('Отправить приглашение'));
      await tester.pumpAndSettle();
      expect(sent, {
        'phone': '+77001234567',
        'relation': 'wife',
        'dailyLimit': 0,
      });
    },
  );

  testWidgets(
    'child password errors explain what to change in both languages',
    (tester) async {
      final api = BulkaApiClient(
        client: MockClient(
          (_) async => throw StateError('invalid form submitted'),
        ),
      );
      addTearDown(api.dispose);
      for (final lang in ['ru', 'kk']) {
        appLanguageNotifier.value = lang;
        await tester.pumpWidget(
          _app(FamilyFormScreen(key: ValueKey(lang), api: api, child: true)),
        );
        final field = find.byType(TextFormField).at(2);
        final validator = tester.widget<TextFormField>(field).validator!;
        expect(
          validator('short'),
          lang == 'ru'
              ? 'Введите не меньше 8 символов.'
              : 'Кемінде 8 таңба енгізіңіз.',
        );
        expect(
          validator('onlyletters'),
          lang == 'ru'
              ? 'Добавьте хотя бы одну цифру.'
              : 'Кемінде бір цифр қосыңыз.',
        );
        expect(
          validator('12345678'),
          lang == 'ru'
              ? 'Добавьте хотя бы одну букву.'
              : 'Кемінде бір әріп қосыңыз.',
        );
        expect(
          validator('Ж' * 36 + '1'),
          lang == 'ru'
              ? 'Пароль слишком длинный. Сократите его.'
              : 'Құпиясөз тым ұзын. Оны қысқартыңыз.',
        );
        expect(validator('onlyletters1'), isNull);
      }
    },
  );

  testWidgets(
    'parent creates child credentials and daily allowance without email or a customer phone',
    (tester) async {
      Map? sent;
      final api = BulkaApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/api/customer/family/children');
          sent = jsonDecode(request.body) as Map;
          return _json({'success': true});
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(_app(FamilyFormScreen(api: api, child: true)));
      expect(find.text('Почта ребёнка'), findsNothing);
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(3));
      await tester.tap(find.text('Лимит в день'));
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(4));
      await tester.enterText(fields.at(0), 'Алина');
      await tester.enterText(fields.at(1), 'Alina.bulka');
      await tester.enterText(fields.at(2), 'ChildPassword2026');
      await tester.enterText(fields.at(3), '2500');
      final submit = find.widgetWithText(FilledButton, 'Добавить ребёнка');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(sent, {
        'name': 'Алина',
        'login': 'Alina.bulka',
        'password': 'ChildPassword2026',
        'dailyLimit': 2500,
      });
      expect(sent!.containsKey('phone'), isFalse);
      expect(sent!.containsKey('ownerCustomerId'), isFalse);
    },
  );

  testWidgets(
    'owner can block adult and set limit without changing their password',
    (tester) async {
      Map? sent;
      final api = BulkaApiClient(
        client: MockClient((request) async {
          expect(request.method, 'PATCH');
          expect(request.url.path, '/api/customer/family/members/adult-member');
          sent = jsonDecode(request.body) as Map;
          return _json({'success': true});
        }),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(
        _app(
          FamilyFormScreen(
            api: api,
            member: {
              'id': 'adult-member',
              'name': 'Мария',
              'relation': 'mother',
              'isChild': false,
              'dailyLimit': 5000,
              'blocked': false,
            },
          ),
        ),
      );
      expect(find.text('Изменить пароль'), findsNothing);
      await tester.tap(find.text('Лимит в день'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '3000');
      await tester.pump();
      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.tap(find.byType(SwitchListTile));
      await tester.ensureVisible(find.text('Сохранить'));
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(sent, {'dailyLimit': 3000, 'blocked': true});
    },
  );

  testWidgets('child login uses parent-issued username, not OTP or phone', (
    tester,
  ) async {
    List<String>? credentials;
    await tester.pumpWidget(
      _app(
        FamilyChildLoginScreen(
          onBack: () {},
          onLogin: (login, password) async {
            credentials = [login, password];
            return null;
          },
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).at(0), 'Alina.bulka');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'ChildPassword2026',
    );
    expect(find.text('Телефон'), findsNothing);
    expect(find.text('Код подтверждения'), findsNothing);
    await tester.tap(find.text('Войти'));
    await tester.pumpAndSettle();
    expect(credentials, ['Alina.bulka', 'ChildPassword2026']);
  });

  testWidgets(
    'inviting with a 5000 tenge limit distinguishes failed and unconfirmed requests',
    (tester) async {
      final scenarios = <int, String>{
        429: 'Слишком много запросов.',
        422: 'Проверьте введённые данные',
        503: 'Отправка не подтверждена.',
        0: 'Отправка не подтверждена.',
      };
      var calls = 0;
      for (final entry in scenarios.entries) {
        final api = BulkaApiClient(
          client: MockClient((request) async {
            expect(request.url.path, '/api/customer/family/invitations');
            expect(jsonDecode(request.body)['dailyLimit'], 5000);
            calls++;
            if (entry.key == 0) throw http.ClientException('connection closed');
            return _json({
              'success': false,
              'code': 'UNEXPECTED',
            }, status: entry.key);
          }),
        );
        addTearDown(api.dispose);
        await tester.pumpWidget(
          _app(FamilyFormScreen(key: ValueKey(entry.key), api: api)),
        );
        await tester.enterText(
          find.byKey(const ValueKey('family-invite-phone')),
          '7010000000',
        );
        await tester.tap(find.text('Продолжить'));
        await tester.pumpAndSettle();
        for (var n = 0; n < 10; n++) {
          await tester.tap(find.byIcon(Icons.add_rounded));
          await tester.pump();
        }
        await tester.tap(find.text('Отправить приглашение'));
        await tester.pumpAndSettle();
        expect(find.textContaining(entry.value), findsOneWidget);
        expect(find.textContaining('Нет связи с сервером'), findsNothing);
      }
      expect(calls, scenarios.length);
    },
  );

  testWidgets(
    'missing adult account is explained in selected language, not as network error',
    (tester) async {
      appLanguageNotifier.value = 'kk';
      final api = BulkaApiClient(
        client: MockClient(
          (request) async => _json({
            'error': 'По этому номеру нет аккаунта Bulka.',
            'code': 'FAMILY_RECIPIENT_MISSING',
          }, status: 409),
        ),
      );
      addTearDown(api.dispose);
      await tester.pumpWidget(_app(FamilyFormScreen(api: api)));
      await tester.enterText(
        find.byKey(const ValueKey('family-invite-phone')),
        '+77001234567',
      );
      await tester.tap(find.text('Жалғастыру'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Шақыру жіберу'));
      await tester.tap(find.text('Шақыру жіберу'));
      await tester.pumpAndSettle();
      expect(
        find.text('Бұл нөмірге Bulka аккаунты тіркелмеген.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('family QR is invalidated when session identity changes', (
    tester,
  ) async {
    var calls = 0;
    final next = Completer<http.Response>();
    final api = BulkaApiClient(
      client: MockClient((request) async {
        calls++;
        return calls == 1
            ? _json({
                'success': true,
                'token': 'BULKA-FAMILY:old-account',
                'ttlSeconds': 300,
                'expiresAt': 0,
              })
            : next.future;
      }),
    );
    addTearDown(api.dispose);
    api.setSession(accessToken: 'first', cacheScope: _childPhone);
    await tester.pumpWidget(_app(Scaffold(body: FamilyQrWidget(api: api))));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('BULKA-FAMILY:old-account')),
      findsOneWidget,
    );
    api.setSession(
      accessToken: 'second',
      cacheScope: 'family:48c2d1e7-e6c6-4108-b2e3-5900c853dd98',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(QrImageView), findsNothing);
    next.complete(
      _json({
        'success': true,
        'token': 'BULKA-FAMILY:new-account',
        'ttlSeconds': 200,
        'expiresAt': 0,
      }),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('BULKA-FAMILY:new-account')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
