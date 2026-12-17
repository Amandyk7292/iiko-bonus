import 'package:flutter_svg/flutter_svg.dart';
import 'dart:async';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget loginApp({
  Future<String?> Function(String, String)? customerLogin,
  Future<void> Function(String, String, String)? adminLogin,
  Future<void> Function(BuildContext)? openPortal,
  Future<OtpRequestResult> Function(String, String)? startPhone,
  Future<String?> Function(String, String)? verifyPhone,
  Future<String?> Function(String)? setPassword,
  double textScale = 1,
  bool reduced = false,
}) => MaterialApp(
  theme: buildBulkaTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: reduced,
      textScaler: TextScaler.linear(textScale),
    ),
    child: child!,
  ),
  home: LoginScreen(
    onLogin: customerLogin ?? (_, _) async => null,
    onAdminLogin: adminLogin ?? (_, _, _) async {},
    onOpenAdminPortal: openPortal ?? (_) async {},
    onStartRegistration: (_, _, _) async => const OtpRequestResult(),
    onStartPhoneAuthentication: startPhone,
    onSetRegistrationPassword: setPassword,
    onVerifyRegistration: verifyPhone ?? (_, _) async => null,
    onStartPasswordReset: (_, _) async => const OtpRequestResult(),
    onResetPassword: (_, _, _) async => null,
  ),
);

Future<void> selectMethod(WidgetTester tester, String method) async {
  final target = find.byKey(ValueKey('auth-method-$method'));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> submitAdmin(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final target = find.byKey(const ValueKey('auth-admin-submit'));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
}

void main() {
  setUp(() => appLanguageNotifier.value = 'ru');

  for (final reduced in [true, false]) {
    testWidgets('password layers and two rejections, reduced=$reduced', (
      tester,
    ) async {
      int attempts = 0;
      await tester.pumpWidget(
        loginApp(
          reduced: reduced,
          setPassword: (_) async => null,
          startPhone: (phone, _) async =>
              const OtpRequestResult(nextStep: 'password'),
          customerLogin: (_, _) async {
            attempts++;
            return 'Неверный номер или пароль.';
          },
        ),
      );
      final phone = find.byKey(const ValueKey('auth-phone-field'));
      final pass = find.byKey(const ValueKey('auth-password-field'));
      await tester.enterText(phone, '7000000001');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Продолжить'));
      await tester.tap(find.text('Продолжить'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final layers = find.byKey(const ValueKey('password-layers'));
      final partial = tester.getSize(layers).height;
      await tester.pumpAndSettle();
      final full = tester.getSize(layers).height;
      if (reduced) {
        expect(partial, full);
      } else {
        expect(partial, lessThan(full));
      }
      await tester.enterText(pass, 'test1234');
      double dx() => tester
          .widget<Transform>(find.byKey(const ValueKey('login-offset')))
          .transform
          .getTranslation()
          .x;
      for (int i = 1; i <= 2; i++) {
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Войти'));
        await tester.tap(find.text('Войти'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        expect(attempts, i);
        expect(dx(), closeTo(reduced ? 0 : 4, .01));
        await tester.pumpAndSettle();
        expect(dx(), 0);
      }
    });
  }
  testWidgets('phone field groups digits while typing and editing', (
    tester,
  ) async {
    await tester.pumpWidget(loginApp());
    final phone = find.byKey(const ValueKey('auth-phone-field'));
    expect(find.text('000 000 0000'), findsOneWidget);
    expect(find.text('Номер телефона'), findsOneWidget);
    await tester.tap(phone);
    await tester.pumpAndSettle();
    final controller = tester.widget<TextField>(phone).controller!;

    void update(String text, int offset) {
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: offset),
        ),
      );
    }

    for (final digit in '7001112233'.split('')) {
      final text = controller.text + digit;
      update(text, text.length);
      await tester.pump();
      expect(controller.selection.extentOffset, controller.text.length);
    }
    expect(controller.text, '700 111 2233');
    update(controller.text + '9', controller.text.length + 1);
    expect(controller.text, '700 111 2233');

    controller.selection = const TextSelection.collapsed(offset: 4);
    update('700111 2233', 3);
    expect(controller.text, '701 112 233');
    expect(controller.selection.extentOffset, 2);

    await tester.enterText(phone, '8 (700) 111-22-33');
    expect(controller.text, '700 111 2233');
    controller.selection = const TextSelection.collapsed(offset: 3);
    update('700111 2233', 3);
    expect(controller.text, '700 112 233');
    expect(controller.selection.extentOffset, 3);
  });

  testWidgets('phone check accepts only Kazakhstan mobile prefixes', (
    tester,
  ) async {
    final checkedPhones = <String>[];
    await tester.pumpWidget(
      loginApp(
        startPhone: (phone, _) async {
          checkedPhones.add(phone);
          return const OtpRequestResult(nextStep: 'password');
        },
        setPassword: (_) async => null,
      ),
    );
    final field = find.byKey(const ValueKey('auth-phone-field'));
    final next = find.text('Продолжить');
    final error = find.text('Введите мобильный номер Казахстана');

    await tester.enterText(field, '78');
    await tester.pump();
    expect(error, findsNothing);

    await tester.enterText(field, '788');
    await tester.pump();
    expect(error, findsOneWidget);

    await tester.enterText(field, '7880000000');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(checkedPhones, isEmpty);

    await tester.enterText(field, '+7 (776) 000-00-00');
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(checkedPhones, ['+77760000000']);
  });

  testWidgets('phone check reveals password only for an existing account', (
    tester,
  ) async {
    final checkedPhones = <String>[];
    final logins = <List<String>>[];
    await tester.pumpWidget(
      loginApp(
        startPhone: (phone, _) async {
          checkedPhones.add(phone);
          return const OtpRequestResult(nextStep: 'password');
        },
        setPassword: (_) async => fail('Existing account uses its password'),
        customerLogin: (phone, password) async {
          logins.add([phone, password]);
          return null;
        },
      ),
    );
    final phone = find.byKey(const ValueKey('auth-phone-field'));
    final password = find.byKey(const ValueKey('auth-password-field'));
    expect(
      tester.widget(find.byKey(const ValueKey('auth-kazakhstan-flag'))),
      isA<SvgPicture>(),
    );
    expect(find.text('+7'), findsOneWidget);
    expect(password, findsNothing);
    await tester.enterText(phone, '+7 (700) 000-00-01');
    expect(tester.widget<TextField>(phone).controller!.text, '700 000 0001');
    await tester.pumpAndSettle();
    final continueButton = find.text('Продолжить');
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(checkedPhones, ['+77000000001']);
    expect(password, findsOneWidget);
    await tester.enterText(password, 'Existing42');
    await tester.pump();
    for (final field in [phone, password]) {
      final decoration = tester.widget<TextField>(field).decoration!;
      expect(decoration.fillColor, Colors.white);
      expect(decoration.hoverColor, Colors.transparent);
      for (final border in [
        decoration.enabledBorder,
        decoration.disabledBorder,
      ]) {
        expect(border!.borderSide, const BorderSide(color: Color(0xFFE7D9C7)));
      }
      expect(
        decoration.focusedBorder!.borderSide.color,
        const Color(0xFFCE8A09),
      );
    }
    await tester.tap(find.text('Войти'));
    await tester.pumpAndSettle();
    expect(logins, [
      ['+77000000001', 'Existing42'],
    ]);
    await tester.enterText(phone, '7000000002');
    await tester.pumpAndSettle();
    expect(password, findsNothing);
    expect(find.text('Продолжить'), findsOneWidget);
  });

  testWidgets('new number verifies SMS before a password can be set', (
    tester,
  ) async {
    final verified = <List<String>>[];
    final passwords = <String>[];
    await tester.pumpWidget(
      loginApp(
        startPhone: (_, _) async => const OtpRequestResult(
          deliveryMode: 'automatic',
          channel: 'sms',
          codeLength: 6,
        ),
        verifyPhone: (phone, code) async {
          verified.add([phone, code]);
          return null;
        },
        setPassword: (password) async {
          passwords.add(password);
          return null;
        },
      ),
    );
    final password = find.byKey(const ValueKey('auth-password-field'));
    await tester.enterText(
      find.byKey(const ValueKey('auth-phone-field')),
      '7000000002',
    );
    await tester.pumpAndSettle();
    final continueButton = find.text('Продолжить');
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(password, findsNothing);
    final otp = find.byKey(const ValueKey('auth-otp-field'));
    expect(otp, findsOneWidget);
    await tester.enterText(otp, '123456');
    await tester.pumpAndSettle();
    if (otp.evaluate().isNotEmpty) {
      await tester.tap(find.text('Продолжить регистрацию'));
      await tester.pumpAndSettle();
    }
    expect(verified, [
      ['+77000000002', '123456'],
    ]);
    await tester.enterText(password, 'NewBulka42');
    await tester.enterText(
      find.byKey(const ValueKey('auth-confirm-password-field')),
      'NewBulka42',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(passwords, ['NewBulka42']);
    expect(find.text('Завершите регистрацию'), findsOneWidget);
  });

  testWidgets('login methods fit small screens and keep credentials separate', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(loginApp(textScale: 1.4));
    await tester.enterText(
      find.byKey(const ValueKey('auth-password-field')),
      'customer-secret',
    );
    await selectMethod(tester, 'password');
    expect(find.text('Вход для сотрудников'), findsNothing);
    expect(find.byKey(const ValueKey('auth-phone-field')), findsNothing);
    expect(find.byKey(const ValueKey('auth-admin-code')), findsNothing);
    expect(find.byKey(const ValueKey('forgot-password-button')), findsNothing);
    final username = tester.widget<TextField>(
      find.byKey(const ValueKey('auth-admin-username')),
    );
    expect(username.controller!.text, isEmpty);
    for (final key in [
      'auth-method-phone',
      'auth-admin-username',
      'auth-admin-password',
    ]) {
      final rect = tester.getRect(find.byKey(ValueKey(key)));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    await tester.enterText(
      find.byKey(const ValueKey('auth-admin-password')),
      'admin-secret',
    );
    await selectMethod(tester, 'phone');
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('auth-password-field')))
          .controller!
          .text,
      isEmpty,
    );
    await selectMethod(tester, 'password');
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('auth-admin-password')))
          .controller!
          .text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'admin MFA challenge stays in the main form and opens portal once',
    (tester) async {
      final calls = <List<String>>[];
      var opens = 0;
      await tester.pumpWidget(
        loginApp(
          customerLogin: (_, _) async {
            fail('Admin login must not use the customer account');
          },
          adminLogin: (name, password, code) async {
            calls.add([name, password, code]);
            if (code.isEmpty) {
              throw const AdminPortalLoginException(
                'auth_admin_code_required',
                needsCode: true,
              );
            }
          },
          openPortal: (_) async {
            opens++;
          },
        ),
      );
      await selectMethod(tester, 'password');
      await tester.enterText(
        find.byKey(const ValueKey('auth-admin-username')),
        'admin',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-admin-password')),
        'secret',
      );
      await submitAdmin(tester);
      await tester.pumpAndSettle();
      expect(opens, 0);
      expect(find.byKey(const ValueKey('auth-admin-code')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('auth-admin-code')),
        '123456',
      );
      await submitAdmin(tester);
      await tester.pumpAndSettle();
      expect(calls, [
        ['admin', 'secret', ''],
        ['admin', 'secret', '123456'],
      ]);
      expect(opens, 1);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('auth-admin-password')),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('busy admin login cannot switch methods or submit twice', (
    tester,
  ) async {
    final pending = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      loginApp(
        adminLogin: (_, _, _) {
          calls++;
          return pending.future;
        },
      ),
    );
    await selectMethod(tester, 'password');
    await tester.enterText(
      find.byKey(const ValueKey('auth-admin-username')),
      'admin',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-admin-password')),
      'secret',
    );
    await submitAdmin(tester);
    await tester.pump();
    expect(
      tester
          .widget<InkWell>(find.byKey(const ValueKey('auth-method-phone')))
          .onTap,
      isNull,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('auth-admin-password')))
          .enabled,
      false,
    );
    expect(calls, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'phone method still authenticates the customer with their password',
    (tester) async {
      final calls = <List<String>>[];
      await tester.pumpWidget(
        loginApp(
          customerLogin: (phone, password) async {
            calls.add([phone, password]);
            return null;
          },
          adminLogin: (_, _, _) async {
            fail('Customer login must not authenticate as admin');
          },
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-phone-field')),
        '7012345678',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-password-field')),
        'secret',
      );
      await tester.ensureVisible(find.text('Войти'));
      await tester.tap(find.text('Войти'));
      await tester.pumpAndSettle();
      expect(calls, [
        ['+77012345678', 'secret'],
      ]);
    },
  );
}
