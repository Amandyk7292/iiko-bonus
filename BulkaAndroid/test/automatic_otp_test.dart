import 'dart:convert';

import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    appLanguageNotifier.value = 'ru';
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'API retains automatic delivery metadata and legacy four-digit defaults',
    () async {
      var automatic = true;
      final api = BulkaApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/api/auth/register/start');
          final body = jsonDecode(request.body) as Map;
          expect(body['phone'], '+77012345678');
          expect(body['otpDeliveryVersion'], 2);
          expect(body['channel'], 'sms');
          return http.Response(
            jsonEncode(
              automatic
                  ? {
                      'success': true,
                      'deliveryMode': 'automatic',
                      'channel': 'sms',
                      'codeLength': 6,
                      'retryAfterSeconds': 60,
                      'whatsappUrl': null,
                    }
                  : {
                      'success': true,
                      'whatsappUrl': 'https://wa.me/77000000000',
                    },
            ),
            200,
          );
        }),
      );
      addTearDown(api.dispose);
      final result = await api.startPasswordRegistration(
        phone: '+77012345678',
        password: 'Register2026',
        token: 'RequestToken23456',
      );
      expect(result.isAutomatic, isTrue);
      expect(result.channel, 'sms');
      expect(result.codeLength, 6);
      expect(result.retryAfterSeconds, 60);
      expect(result.whatsappUrl, isNull);
      automatic = false;
      final legacy = await api.startPasswordRegistration(
        phone: '+77012345678',
        password: 'Register2026',
        token: 'RequestToken23456',
      );
      expect(legacy.isAutomatic, isFalse);
      expect(legacy.codeLength, 4);
    },
  );

  test('failed API replies never report that a code was sent', () async {
    for (final status in [200, 503]) {
      final api = BulkaApiClient(
        client: MockClient(
          (_) async => http.Response(
            '{"success":false,"code":"OTP_SEND_FAILED","error":"Cannot send code"}',
            status,
          ),
        ),
      );
      await expectLater(
        api.startPasswordRegistration(
          phone: '+77012345678',
          password: 'Register2026',
          token: 'RequestToken23456',
        ),
        throwsA(isA<ApiException>()),
      );
      api.dispose();
    }
    appLanguageNotifier.value = 'kk';
    expect(
      localizeErrorMessage(ApiException('wait', code: 'OTP_RATE_LIMITED')),
      contains('күтіп'),
    );
  });

  testWidgets(
    'registration verifies the SMS code automatically on the compact screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var sends = 0;
      final requestedChannels = <String>[];
      String? verifiedCode;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: LoginScreen(
            onLogin: (_, _) async => null,
            onStartRegistration: (_, _, _) async {
              sends += 1;
              requestedChannels.add('sms');
              return OtpRequestResult(
                deliveryMode: 'automatic',
                channel: 'sms',
                codeLength: 6,
                retryAfterSeconds: 60,
                // Even an unexpected old link must not reintroduce the bot flow.
                whatsappUrl: 'https://wa.me/77000000000?text=code',
              );
            },
            onVerifyRegistration: (_, code) async {
              verifiedCode = code;
              return null;
            },
            onStartPasswordReset: (_, _) async => const OtpRequestResult(),
            onResetPassword: (_, _, _) async => null,
          ),
        ),
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('create-account-button')),
      );
      await tester.tap(find.byKey(const ValueKey('create-account-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('auth-phone-field')),
        '7012345678',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-password-field')),
        'Register2026',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-confirm-password-field')),
        'Register2026',
      );
      for (final channel in ['whatsapp', 'telegram', 'sms']) {
        expect(find.byKey(ValueKey('otp-channel-$channel')), findsNothing);
      }
      expect(find.text('otp_sms_delivery_note'.tr), findsOneWidget);
      await tester.ensureVisible(find.text('Подтвердить номер'));
      await tester.tap(find.text('Подтвердить номер'));
      await tester.pumpAndSettle();

      expect(sends, 1);
      expect(requestedChannels, ['sms']);
      expect(find.byKey(const ValueKey('otp-change-phone')), findsOneWidget);
      expect(find.text('sms_minimal_sent'.trArgs({'count': '6'})), findsOneWidget);
      expect(find.text('Открыть WhatsApp ещё раз'), findsNothing);
      expect(find.text('Введите 6 цифр из сообщения'), findsNothing);
      final resend = find.byKey(const ValueKey('otp-resend-button'));
      expect(tester.widget<FilledButton>(resend).onPressed, isNull);
      final rect = tester.getRect(find.byKey(const ValueKey('auth-otp-field')));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.byKey(const ValueKey('auth-otp-field')),
        '1234',
      );
      // An incomplete focused Pinput keeps its cursor animation running.
      await tester.pump(const Duration(milliseconds: 300));
      expect(verifiedCode, isNull);
      await tester.enterText(
        find.byKey(const ValueKey('auth-otp-field')),
        '123456',
      );
      await tester.pumpAndSettle();
      expect(verifiedCode, '123456');
      expect(find.text('reg_finish_card'.tr), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'SMS-link recovery waits for browser reset without accepting an OTP',
    (tester) async {
      String? recoveredCode;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: LoginScreen(
            onLogin: (_, _) async => null,
            onStartRegistration: (_, _, _) async => const OtpRequestResult(),
            onVerifyRegistration: (_, _) async => null,
            onStartPasswordReset: (_, _) async => const OtpRequestResult(
              deliveryMode: 'sms_link',
              channel: 'sms',
              retryAfterSeconds: 60,
            ),
            onResetPassword: (_, code, _) async {
              recoveredCode = code;
              return null;
            },
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-phone-field')),
        '7012345678',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('forgot-password-button')),
      );
      await tester.tap(find.byKey(const ValueKey('forgot-password-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Получить ссылку по SMS'));
      await tester.tap(find.text('Получить ссылку по SMS'));
      await tester.pumpAndSettle();
      expect(find.text('Проверьте SMS'), findsOneWidget);
      expect(find.byKey(const ValueKey('auth-otp-field')), findsNothing);
      expect(find.byKey(const ValueKey('auth-password-field')), findsNothing);
      expect(find.textContaining('WhatsApp'), findsNothing);
      expect(recoveredCode, isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
