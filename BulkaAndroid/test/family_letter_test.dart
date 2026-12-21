import 'dart:convert';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('only a profile invitation fragment can select a family letter', () {
    const id = '6175f021-7f27-452d-a5cf-020f52c1fe4a';
    final target = familyInvitationFromUri(
      Uri.parse('/profile#family-invite=$id'),
    );
    expect(target?.kind, NotificationTargetKind.familyInvitation);
    expect(target?.resourceId, id);
    expect(
      familyInvitationFromUri(Uri.parse('/orders#family-invite=$id')),
      isNull,
    );
    expect(
      familyInvitationFromUri(Uri.parse('/profile#family-invite=bad')),
      isNull,
    );
  });

  const letter = ValueKey('family-letter');
  for (final mode in ['accept', 'decline', 'close', 'expired', 'legacy']) {
    testWidgets('family invitation $mode', (tester) async {
      tester.view.physicalSize = Size(
        mode == 'close' ? 320 : 390,
        mode == 'close' ? 610 : 844,
      );
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      appLanguageNotifier.value = mode == 'decline' ? 'kk' : 'ru';
      final calls = <String>[];
      final api = BulkaApiClient(
        client: MockClient((r) async {
          http.Response reply(Object body) => http.Response(
            jsonEncode(body),
            200,
            headers: {'content-type': 'application/json'},
          );
          if (r.url.path == '/api/customer/notifications') {
            return reply({
              'success': true,
              'notifications': [
                {
                  'id': 'notice',
                  'type': 'family_invitation',
                  'payload': {'invitationId': 'target'},
                },
              ],
            });
          }
          if (r.method == 'POST') {
            expect(
              r.url.path,
              '/api/customer/family/invitations/target/answer',
            );
            calls.add(jsonDecode(r.body)['decision'] as String);
            return reply({'success': true});
          }
          return reply({
            'success': true,
            'invitations': [
              {
                'id': 'other',
                'ownerName': 'Other',
                'relation': 'wife',
                'dailyLimit': 25,
              },
              if (mode != 'expired' && calls.isEmpty)
                {
                  'id': 'target',
                  'ownerName': 'Sender',
                  'relation': 'sister',
                  'dailyLimit': mode == 'legacy' ? 0 : 5000,
                },
            ],
          });
        }),
      );
      addTearDown(api.dispose);
      final target = resolveNotificationPayload({
        'type': 'family_invitation',
        'destination': 'notifications',
        'notificationId': 'notice',
        if (mode != 'legacy') 'invitationId': 'target',
      });
      expect(notificationTargetRequiresCustomerAuth(target.kind), true);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: mode == 'legacy',
              textScaler: TextScaler.linear(mode == 'close' ? 1.35 : 1),
            ),
            child: child!,
          ),
          home: FamilyScreen(
            api: api,
            invitationTarget: target,
            onRefreshProfile: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      if (mode == 'expired') {
        expect(find.byKey(letter), findsNothing);
        expect(
          find.textContaining('Приглашение уже недоступно'),
          findsOneWidget,
        );
        return;
      }
      expect(find.byKey(letter), findsOneWidget);
      if (mode == 'legacy') {
        expect(
          find.text('Оплата со счёта отправителя отключена.'),
          findsOneWidget,
        );
        return;
      }
      expect(find.textContaining('5 000 ₸'), findsNWidgets(2));
      if (mode == 'close') {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(calls, isEmpty);
      } else {
        await tester.tap(find.byKey(ValueKey('letter-$mode')));
        await tester.pumpAndSettle();
        expect(calls, isEmpty);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(FilledButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(calls, [mode]);
      }
      expect(find.byKey(letter), findsNothing);
    });
  }
}
