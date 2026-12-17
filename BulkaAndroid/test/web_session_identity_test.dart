import 'dart:convert';

import 'package:bulka_bonus/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('web cache migration retains only a customer session hint', () async {
    SharedPreferences.setMockInitialValues({
      'phone': '77000000001',
      'customer': '{"id":"customer-a"}',
      'transactions': '[]',
      'delivery_addresses_customer-a': ['{"id":"address-a"}'],
      'selected_delivery_address_id_customer-a': 'address-a',
      'customer_orders_cache_customer-a_all': '{"orders":[]}',
      'lastMainTab': 3,
      'pending_forte_operation_v1_customer-a': 'pending-payment',
    });
    final prefs = await SharedPreferences.getInstance();

    expect(await SessionStore.migrateWebCustomerCache(prefs), isTrue);
    expect(prefs.getKeys(), {
      'bulka_customer_signed_in_v1',
      'lastMainTab',
      'pending_forte_operation_v1_customer-a',
    });
    expect(await SessionStore.migrateWebCustomerCache(prefs), isTrue);

    await SessionStore.clearCustomerData(prefs);
    expect(await SessionStore.migrateWebCustomerCache(prefs), isFalse);
  });

  test('browser keeps addresses in the active account session only', () async {
    SharedPreferences.setMockInitialValues({});
    const address = DeliveryAddress(
      id: 'address-a',
      title: 'Home',
      location: DeliveryLocation(
        city: 'Aktau',
        address: '19A',
        latitude: 43.64,
        longitude: 51.17,
      ),
      house: '11',
      isDefault: true,
    );
    var online = true;
    final api = BulkaApiClient(
      client: MockClient((request) async {
        if (request.url.path != '/api/customer/addresses') {
          return http.Response('{"success":true}', 200);
        }
        if (!online) return http.Response('{"success":false}', 503);
        return http.Response(
          jsonEncode({
            'success': true,
            'addresses': [address.toJson()],
          }),
          200,
        );
      }),
    )..setSession(accessToken: 'account-a', cacheScope: 'customer-a');
    addTearDown(api.dispose);
    final repository = AddressRepository(api: api);
    expect((await repository.loadSelectedAddress())?.id, 'address-a');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('delivery_addresses_customer-a'), isFalse);
    expect(
      prefs.containsKey('selected_delivery_address_id_customer-a'),
      isFalse,
    );
    online = false;
    expect((await repository.loadSelectedAddress())?.id, 'address-a');

    api.setSession();
    api.setSession(accessToken: 'next-login-a', cacheScope: 'customer-a');
    await expectLater(repository.loadAddresses(), throwsA(isA<ApiException>()));
  }, skip: !kIsWeb);

  test(
    'web refresh aborts an account A retry after the cookie switches to B',
    () async {
      var staleRequestCalls = 0;
      var identityHydrated = false;
      late final BulkaApiClient api;
      api = BulkaApiClient(
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/refresh') {
            return http.Response(
              jsonEncode({
                'success': true,
                'accessToken': 'account-b-access',
                'sessionIdentity': {'id': 'account-b', 'phone': '77000000002'},
              }),
              200,
            );
          }
          if (request.url.path == '/api/customer/loyalty') {
            staleRequestCalls++;
            return http.Response('{"error":"expired"}', 401);
          }
          return http.Response('{"success":true}', 200);
        }),
        onSessionChanged: (access, refresh) async {
          if (access == null) return;
          expect(api.sessionPhone, '77000000002');
          await Future<void>.delayed(const Duration(milliseconds: 1));
          api.setSession(accessToken: access, cacheScope: api.sessionPhone);
          identityHydrated = true;
        },
        useCookieSessionTransport: true,
      )..setSession(accessToken: 'account-a-access', cacheScope: '77000000001');

      await expectLater(
        api.getCustomerLoyalty(),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'SESSION_IDENTITY_CHANGED',
          ),
        ),
      );

      expect(identityHydrated, isTrue);
      expect(staleRequestCalls, 1);
      expect(api.accessToken, 'account-b-access');
      expect(api.sessionPhone, '77000000002');
      api.dispose();
    },
  );

  test('web force restore refreshes an existing tab access token', () async {
    var refreshCalls = 0;
    final api = BulkaApiClient(
      client: MockClient((request) async {
        expect(request.url.path, '/api/auth/refresh');
        refreshCalls++;
        return http.Response(
          jsonEncode({
            'success': true,
            'accessToken': 'cookie-verified-access',
            'sessionIdentity': {'id': 'account-a', 'phone': '77000000001'},
          }),
          200,
        );
      }),
      useCookieSessionTransport: true,
    )..setSession(accessToken: 'tab-cached-access', cacheScope: '77000000001');

    expect(await api.restoreSession(force: true), isTrue);
    expect(refreshCalls, 1);
    expect(api.accessToken, 'cookie-verified-access');
    api.dispose();
  });
}
