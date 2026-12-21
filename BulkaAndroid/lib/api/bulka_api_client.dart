part of '../main.dart';

Object? _parseApiJsonBytes(List<int> bytes) {
  final text = utf8.decode(bytes);
  return text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
}

String get _apiBaseUrl => bulkaApiBaseUrl;

@visibleForTesting
const bulkaPublicOfferVersion = '2026-07-27';

@visibleForTesting
const bulkaPrivacyPolicyVersion = '2026-07-27';

String preferredWalletPath(Map<String, dynamic> json, TargetPlatform platform) {
  if (platform == TargetPlatform.iOS) return _asString(json['appleUrl']);
  if (platform == TargetPlatform.android) return _asString(json['googleUrl']);
  return _asString(json['url']);
}

enum _SessionRefreshResult { refreshed, identityChanged, rejected, unavailable }

String? _canonicalSessionPhone(String? value) {
  if (value != null && RegExp(r'^family:[0-9a-fA-F-]{36}$').hasMatch(value)) {
    return value.toLowerCase();
  }
  final digits = value?.replaceAll(RegExp(r'\D'), '') ?? '';
  return digits.isEmpty ? null : digits;
}

bool _sameSessionPhone(String? left, String? right) {
  final normalizedLeft = _canonicalSessionPhone(left);
  final normalizedRight = _canonicalSessionPhone(right);
  return normalizedLeft != null && normalizedLeft == normalizedRight;
}

class BulkaApiClient {
 Future<Map<String,dynamic>> play(Map<String,dynamic> data)=>_post('/api/customer/play',data);
  BulkaApiClient({
    http.Client? client,
    Future<void> Function(String? accessToken, String? refreshToken)?
    onSessionChanged,
    @visibleForTesting bool? useCookieSessionTransport,
    Future<String> Function()? sessionRecoveryKey,
  }) : _client = client ?? createBulkaHttpClient(),
       _onSessionChanged = onSessionChanged,
       _sessionRecoveryKey = sessionRecoveryKey,
       _usesCookieSessionTransport = useCookieSessionTransport ?? kIsWeb;

  final http.Client _client;
  final Map<String, _FaqCacheEntry> _faqCache = {};
  final Map<String, Future<List<FaqItem>>> _faqRequests = {};
  final Map<
    ({
      String path,
      int revision,
      int generation,
      String language,
      String? token,
      Duration timeout,
    }),
    Future<http.Response>
  >
  _readRequests = {};
  int _readGeneration = 0;
  final bool _usesCookieSessionTransport;
  final Future<String> Function()? _sessionRecoveryKey;
  int _sessionRevision = 0;
  bool _sessionRestoreUnavailable = false;
  final String _analyticsSessionId = _newAnalyticsId();
  Future<void> Function(String? accessToken, String? refreshToken)?
  _onSessionChanged;
  String? _accessToken;
  String? _refreshToken;
  String? _sessionPhone;
  String? _sessionCacheScope;
  Map<String, Object> _webCustomerDataCache = {};
  Future<_SessionRefreshResult>? _refreshRequest;
  StreamController<Map<String, dynamic>>? _eventController;
  StreamSubscription<String>? _eventStreamSubscription;
  Completer<void>? _eventStreamDone;
  Completer<void> _eventWakeUp = Completer<void>();
  int _eventGeneration = 0;
  bool _eventLoopRunning = false;
  DateTime? _lastEventReconnect;
  bool _disposed = false;
  Future<void>? _referralDeviceSync;
  String? _referralDeviceSyncAccount;
  String? _referralDeviceSyncedAccount;
  String? _referralDeviceAttemptedAccount;

  Stream<Map<String, dynamic>> get customerEvents {
    _eventController ??= StreamController<Map<String, dynamic>>.broadcast(
      onListen: _startEventLoopIfAuthenticated,
      onCancel: () {
        _wakeEventLoop();
        unawaited(_cancelEventStream());
      },
    );
    return _eventController!.stream;
  }

  bool get isAuthenticated => _accessToken?.isNotEmpty == true;
  bool get isFamilyChildSession => _sessionPhone?.startsWith('family:') == true;
  bool get sessionRestoreUnavailable => _sessionRestoreUnavailable;
  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;
  String? get sessionPhone => _sessionPhone;
  String? get sessionCacheScope => _sessionCacheScope;

  void setSession({
    String? accessToken,
    String? refreshToken,
    String? cacheScope,
  }) {
    if (kIsWeb &&
        (_sessionCacheScope != cacheScope || accessToken?.isNotEmpty != true)) {
      _webCustomerDataCache = {};
    }
    final changed =
        _accessToken != accessToken ||
        _refreshToken != refreshToken ||
        _sessionCacheScope != cacheScope;
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _sessionPhone = accessToken?.isNotEmpty == true
        ? (_nullableString(cacheScope) ?? _sessionPhone)
        : null;
    _sessionCacheScope = cacheScope;
    if (changed) {
      _sessionRevision++;
      _refreshRequest = null;
      _eventGeneration++;
      _wakeEventLoop();
      unawaited(_cancelEventStream());
    }
    _startEventLoopIfAuthenticated();
    if (changed &&
        isAuthenticated &&
        !isFamilyChildSession &&
        _referralDeviceAttemptedAccount != _referralAccount) {
      _referralDeviceAttemptedAccount = _referralAccount;
      unawaited(_rememberReferralDevice().catchError((_) {}));
    }
  }

  void setAccessToken(String? token) {
    setSession(
      accessToken: token,
      refreshToken: _refreshToken,
      cacheScope: _sessionCacheScope,
    );
  }

  void setSessionListener(
    Future<void> Function(String? accessToken, String? refreshToken)? listener,
  ) {
    _onSessionChanged = listener;
  }

  Map<String, String> _headers({String? bearerToken, bool json = true}) {
    final token = bearerToken ?? _accessToken;
    return {
      if (json) 'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      'Accept-Language': AppLang.current,
      'X-Bulka-Session': _analyticsSessionId,
      if (_usesCookieSessionTransport) 'X-Bulka-Session-Transport': 'cookie',
    };
  }

  Uri _uri(String path) {
    final base = _apiBaseUrl.endsWith('/')
        ? _apiBaseUrl.substring(0, _apiBaseUrl.length - 1)
        : _apiBaseUrl;
    return Uri.parse('$base$path');
  }

  Future<ProfileResponse> getProfile(String phone) async {
    final json = isFamilyChildSession
        ? await _get('/api/family-child/profile')
        : await _post('/api/guest/profile', {'phone': phone});
    return ProfileResponse.fromJson(json);
  }

  Future<ProfileResponse> getProfileWithoutRefresh(String phone) async {
    final json = await _request(
      isFamilyChildSession ? 'GET' : 'POST',
      isFamilyChildSession ? '/api/family-child/profile' : '/api/guest/profile',
      body: isFamilyChildSession ? null : {'phone': phone},
      allowRefresh: false,
    );
    return ProfileResponse.fromJson(json);
  }

  Future<({List<BonusTransaction> items, bool hasMore})> getOlderBonuses(
    BonusTransaction cursor,
  ) async {
    final json = await _post('/api/guest/bonus-history', {
      'before': cursor.timestamp,
      'id': cursor.id,
    });
    if (json['success'] != true || json['transactions'] is! List) {
      throw ApiException('error_network'.tr);
    }
    return (
      items: ProfileResponse.fromJson(json).transactions,
      hasMore: json['hasMore'] == true,
    );
  }

  Future<Tier?> getCustomerLoyalty() async {
    if (isFamilyChildSession) return null;
    final json = await _get('/api/customer/loyalty');
    if (json['success'] == false) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    final nested = json['loyalty'] ?? json['tier'] ?? json['data'];
    final source = _asMap(nested);
    if (source.isNotEmpty) return Tier.fromJson(source);
    if (json.containsKey('name') ||
        json.containsKey('level') ||
        json.containsKey('progress')) {
      return Tier.fromJson(json);
    }
    return null;
  }

  Future<BonusExpirySummary> getBonusExpiry({int days = 30}) async {
    final json = await _get('/api/customer/bonus-expiry?days=$days');
    final summary = _asMap(json['summary']);
    if (json['success'] != true || summary.isEmpty) {
      throw ApiException(_messageFrom(json, 'bonus_expiry_load_error'.tr));
    }
    return BonusExpirySummary.fromJson(summary);
  }

  Future<List<City>> getCities() async {
    final json = await _get('/api/public/cities');
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_load_cities'.tr));
    }
    final list = json['cities'] as List?;
    if (list == null) return [];
    return list.map((item) => City.fromJson(_asMap(item))).toList();
  }

  Future<void> changeOwnPassword(String current, String password) async {
    final result = await _post('/api/customer/change-password', {
      'currentPassword': current,
      'password': password,
    });
    if (result['success'] != true)
      throw ApiException(
        'Password update failed',
        code: result['code']?.toString(),
      );
  }

  Future<ProfileResponse> loginWithPassword({
    required String phone,
    required String password,
  }) async {
    final json = await _post('/api/auth/login', {
      'phone': phone,
      'password': password,
    }, refreshOnUnauthorized: false);
    return ProfileResponse.fromJson(json);
  }

  OtpRequestResult _otpRequestResult(Map<String, dynamic> json) {
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_send_code'.tr));
    }
    return OtpRequestResult(
      whatsappUrl: _nullableString(json['whatsappUrl'] ?? json['whatsapp_url']),
      whatsappPhone: _nullableString(
        json['whatsappPhone'] ?? json['whatsapp_phone'],
      ),
      deliveryMode: _nullableString(json['deliveryMode']),
      nextStep: _nullableString(json['next']),
      channel: _nullableString(json['channel']),
      codeLength: json['codeLength'] == 6 ? 6 : 4,
      retryAfterSeconds: json['retryAfterSeconds'] is num
          ? (json['retryAfterSeconds'] as num).toInt().clamp(0, 86400)
          : 0,
    );
  }

  Future<Map<String, dynamic>> _postSmsRequest(
    String path,
    Map<String, dynamic> body,
  ) async {
    final proofBody = {...body, 'smsProof': <String, Object>{}};
    try {
      return await _post(
        path,
        proofBody,
        timeout: const Duration(seconds: 30),
        refreshOnUnauthorized: false,
      );
    } on ApiException catch (error) {
      final challenge = error.smsChallenge;
      if (error.code != 'OTP_SMS_CHALLENGE' || challenge == null) rethrow;
      final counter = await solveSmsChallenge(challenge);
      if (counter == null) rethrow;
      return _post(
        path,
        {
          ...body,
          'smsProof': {'challenge': challenge, 'counter': counter},
        },
        timeout: const Duration(seconds: 30),
        refreshOnUnauthorized: false,
      );
    }
  }

  Future<OtpRequestResult> startPasswordRegistration({
    required String phone,
    required String? password,
    required String token,
  }) async {
    final requestBody = <String, dynamic>{
      'phone': phone,
      if (password != null) 'password': password,
      'token': token,
      'otpDeliveryVersion': 2,
    };
    requestBody['channel'] = 'sms';
    final json = await _postSmsRequest('/api/auth/register/start', requestBody);
    return _otpRequestResult(json);
  }

  Future<String> setRegistrationPassword({
    required String password,
    required String phoneProof,
  }) async {
    final json = await _post(
      '/api/auth/register/password',
      {'password': password},
      bearerToken: phoneProof,
      refreshOnUnauthorized: false,
    );
    return _nullableString(json['registrationToken']) ??
        (throw ApiException('error_register'.tr));
  }

  Future<OtpRequestResult> startPasswordReset({
    required String phone,
    required String token,
  }) async {
    final json = await _postSmsRequest('/api/auth/password-reset/start', {
      'phone': phone,
      'token': token,
      'otpDeliveryVersion': 2,
    });
    return _otpRequestResult(json);
  }

  Future<ProfileResponse> completePasswordReset({
    required String phone,
    required String code,
    required String password,
  }) async {
    final json = await _post('/api/auth/password-reset/complete', {
      'phone': phone,
      'code': code,
      'password': password,
    });
    return ProfileResponse.fromJson(json);
  }

  Future<OtpRequestResult> requestOtp({
    required String phone,
    required String token,
  }) async {
    final json = await _postSmsRequest('/api/auth/request-otp', {
      'phone': phone,
      'token': token,
      'otpDeliveryVersion': 2,
    });
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_send_code'.tr));
    }
    return _otpRequestResult(json);
  }

  Future<ProfileResponse> verifyOtp({
    required String phone,
    required String code,
  }) async {
    final json = await _post('/api/auth/verify-otp', {
      'phone': phone,
      'code': code,
    });
    final response = ProfileResponse.fromJson(json);
    if (!response.success) {
      throw ApiException(
        response.message ?? response.error ?? 'error_verify_code'.tr,
        code: _nullableString(json['code']),
      );
    }
    return response;
  }

  Future<ProfileResponse> registerCustomer({
    required String phone,
    required String name,
    String? surname,
    String? gender,
    String? birthdate,
    String? email,
    String? cashierInviteToken,
    required String registrationToken,
  }) async {
    final normalizedCashierToken = PendingCashierInvite.validToken(
      cashierInviteToken,
    );
    if (cashierInviteToken != null && normalizedCashierToken == null) {
      throw ApiException('cashier_qr_invalid'.tr);
    }
    final referralCode = await PendingReferral.read();
    final referralDevice = await ReferralDeviceIdentity.read();
    final json = await _post('/api/auth/register', {
      'cashierInviteToken': ?normalizedCashierToken,
      if (referralCode != null && referralCode.isNotEmpty)
        'referralCode':
            PendingReferral.registrationCode(referralCode) ?? referralCode,
      'installationId': await PushNotifications.installationId(),
      'referralDevice': ?referralDevice,
      'phone': phone,
      'name': name,
      'surname': surname,
      'gender': gender,
      'birthdate': birthdate,
      'email': ?email,
      'acceptedLegal': true,
      'legalConsent': {
        'offerVersion': bulkaPublicOfferVersion,
        'privacyVersion': bulkaPrivacyPolicyVersion,
        'locale': AppLang.current,
        'channel': kIsWeb ? 'web' : 'mobile_app',
        'acceptedAt': DateTime.now().toUtc().toIso8601String(),
      },
    }, bearerToken: registrationToken);
    final response = ProfileResponse.fromJson(json);
    if (!response.success) {
      throw ApiException(
        response.message ?? response.error ?? 'error_register'.tr,
      );
    }
    await PendingReferral.set('');
    await PendingCashierInvite.clear();
    return response;
  }

  Future<CashierInviteDetails> getCashierInvite(String token) async {
    final normalized = PendingCashierInvite.validToken(token);
    if (normalized == null) throw ApiException('cashier_qr_invalid'.tr);
    final json = await _get('/api/public/cashier-invites/$normalized');
    final cashier = _asMap(json['cashier']);
    final returnedToken = PendingCashierInvite.validToken(
      _asString(json['inviteToken']),
    );
    final name = _asString(cashier['name']).trim();
    if (json['success'] != true ||
        returnedToken != normalized ||
        name.isEmpty) {
      throw ApiException('cashier_qr_unavailable'.tr);
    }
    return CashierInviteDetails(
      token: normalized,
      name: name,
      branchName: _asString(cashier['branchName']),
      city: _asString(cashier['city']),
    );
  }

  Future<void> updateProfile({
    required String phone,
    String? name,
    String? lastName,
    String? gender,
    String? birthDate,
    String? email,
    String? region,
    String? avatarKey,
  }) async {
    final json = await _put('/api/customer/profile', {
      'name': ?name,
      'last_name': ?lastName,
      'gender': ?gender,
      'birth_date': ?birthDate,
      'email': ?email,
      'region': ?region,
      'avatar_key': ?avatarKey,
    });
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<Map<String, dynamic>> uploadCustomerAvatar({
    required List<int> bytes,
    required String fileName,
    required String mimeType,
  }) => _withReadBarrier(
    () => _uploadCustomerAvatar(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    ),
  );

  Future<Map<String, dynamic>> _uploadCustomerAvatar({
    required List<int> bytes,
    required String fileName,
    required String mimeType,
  }) async {
    final mediaType = MediaType.parse(mimeType);
    final request = http.MultipartRequest(
      'POST',
      _uri('/api/customer/profile/avatar'),
    );
    request.headers.addAll(_headers(json: false));
    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        bytes,
        filename: fileName,
        contentType: mediaType,
      ),
    );
    final streamed = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(
      streamed,
    ).timeout(const Duration(seconds: 30));
    if (response.statusCode == 413) {
      throw ApiException(
        'avatar_file_too_large'.tr,
        code: 'CUSTOMER_AVATAR_TOO_LARGE',
        statusCode: 413,
      );
    }
    if (response.statusCode == 401) {
      throw ApiException('avatar_auth_error'.tr, statusCode: 401);
    }
    if (response.statusCode >= 500 || response.statusCode == 404) {
      throw ApiException(
        'avatar_storage_error'.tr,
        code: 'CUSTOMER_AVATAR_STORAGE',
        statusCode: response.statusCode,
      );
    }
    final json = _decode(response);
    final avatar = _asMap(json['avatar']);
    if (json['success'] != true || avatar.isEmpty) {
      throw ApiException(_messageFrom(json, 'avatar_save_error'.tr));
    }
    return avatar;
  }

  Future<AppReleasePolicy> getAppReleasePolicy(String platform) async {
    final normalized = platform.toLowerCase();
    final json = await _get(
      '/api/public/app-release?platform=${Uri.encodeQueryComponent(normalized)}',
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return AppReleasePolicy.fromJson(json);
  }

  Future<void> deleteAccount(String phone) async {
    final json = await _delete('/api/customer/profile');
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_delete_account'.tr));
    }
  }

  Future<void> registerFcmToken(
    String fcmToken, {
    required String platform,
    required String installationId,
  }) async {
    if (isFamilyChildSession) return;
    final json = await _post('/api/customer/fcm-token', {
      'fcmToken': fcmToken,
      'language': AppLang.current,
      'platform': platform,
      'installationId': installationId,
    });
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
  }

  Future<void> clearFcmToken({
    required String installationId,
    String? fcmToken,
  }) async {
    if (isFamilyChildSession) return;
    await _delete('/api/customer/fcm-token', {
      'installationId': installationId,
      if (fcmToken != null && fcmToken.isNotEmpty) 'fcmToken': fcmToken,
    });
  }

  Future<String> getQrToken(String phone) async {
    final json = await _post('/api/guest/qr-token', {});
    final token = _asString(json['token']);
    if (json['success'] == true && token.isNotEmpty) return token;
    throw ApiException(_messageFrom(json, 'qr_unavailable'.tr));
  }

  Future<String> createWalletUrl(
    String phone, {
    TargetPlatform? platform,
  }) async {
    final json = await _post('/api/wallet/token', {});
    final preferred = preferredWalletPath(
      json,
      platform ?? defaultTargetPlatform,
    );
    if (platform != null && preferred.isEmpty)
      throw ApiException('wallet_unavailable'.tr);
    final path = preferred.isNotEmpty ? preferred : _asString(json['url']);
    if (path.isNotEmpty) {
      return path.startsWith('http') ? path : _uri(path).toString();
    }
    throw ApiException(_messageFrom(json, 'wallet_unavailable'.tr));
  }

  Future<List<PromoStory>> getStories({bool includeBanners = false}) async {
    final json = await _get(
      includeBanners
          ? '/api/guest/stories?includeBanners=1'
          : '/api/guest/stories',
    );
    final stories = json['stories'];
    if (json['success'] == true && stories is List) {
      return stories.map((item) => PromoStory.fromJson(_asMap(item))).toList();
    }
    return const [];
  }

  Future<List<AppContactCard>> getContactCards() async {
    final json = await _get('/api/public/contact-center');
    final cards = json['cards'];
    if (json['success'] != true || cards is! List) return const [];
    return cards
        .map((item) => AppContactCard.fromJson(_asMap(item)))
        .where((card) => card.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<({List<AppNotification> items, String? cursor, int? unread})>
  getNotificationPage({String? cursor}) async {
    final uri = Uri(
      path: '/api/customer/notifications',
      queryParameters: {'limit': '20', if (cursor != null) 'cursor': cursor},
    );
    final json = await _get(uri.toString());
    final rows = json['notifications'];
    if (json['success'] != true || rows is! List)
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    return (
      items: rows
          .map((item) => AppNotification.fromJson(_asMap(item)))
          .toList(),
      cursor: json['nextCursor'] as String?,
      unread: (json['unreadCount'] as num?)?.toInt(),
    );
  }

  Future<List<AppNotification>> getNotifications() async {
    final json = await _get('/api/customer/notifications');
    final items = json['notifications'];
    if (json['success'] != true || items is! List) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return items.map((item) => AppNotification.fromJson(_asMap(item))).toList();
  }

  Future<void> markNotificationRead(String id) async {
    final json = await _post('/api/customer/notifications/$id/read', {});
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
  }

  Future<void> markAllNotificationsRead() async {
    final json = await _post('/api/customer/notifications/read-all', {});
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
  }

  Future<NotificationPreferences> getNotificationPreferences() async {
    final json = await _get('/api/customer/notification-preferences');
    final preferences = _asMap(json['preferences']);
    if (json['success'] != true || preferences.isEmpty) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return NotificationPreferences.fromJson(preferences);
  }

  Future<NotificationPreferences> updateNotificationPreferences(
    NotificationPreferences preferences,
  ) async {
    final json = await _patch(
      '/api/customer/notification-preferences',
      preferences.toJson(),
    );
    final saved = _asMap(json['preferences']);
    if (json['success'] != true || saved.isEmpty) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return NotificationPreferences.fromJson(saved);
  }

  Future<Map<String, List<String>>> getLocations() async {
    final json = await _get('/api/guest/locations');
    if (json['success'] == true && json['cityLocations'] is Map) {
      final data = json['cityLocations'] as Map;
      final result = <String, List<String>>{};
      for (final entry in data.entries) {
        if (entry.value is List) {
          result[entry.key.toString()] = (entry.value as List)
              .map((e) => e.toString())
              .toList();
        }
      }
      return result;
    }
    return const {};
  }

  Future<int> checkoutBonusBalance() async {
    final result = await _post(
      '/api/customer/forte-pay/bonus-balance',
      const {},
    );
    final balance = result['bonusAvailable'];
    if (result['success'] != true || balance is! num || balance < 0)
      throw ApiException('cart_quote_failed'.tr);
    return balance.floor();
  }

  Future<Map<String, dynamic>> quoteForteOrder({
    required List<Map<String, dynamic>> cartItems,
    String? orderType,
    String? branch,
    String? branchId,
    String? scheduledAt,
    DeliveryAddress? deliveryAddress,
    String? promoCode,
    bool useBonuses = false,
    bool promotionPreview = false,
  }) async {
    final json = await _post(
      useBonuses
          ? '/api/customer/forte-pay/quote'
          : '/api/customer/forte-pay/quote?bonuses=off',
      {
        'useBonuses': useBonuses,
        'deliveryQuoteVersion': 1,
        if (promotionPreview) 'promotionPreview': true,
        'items': cartItems,
        'orderType': orderType,
        'branch': branch,
        'branchId': branchId,
        'scheduledAt': scheduledAt,
        'deliveryAddress': deliveryAddress?.toOrderPayload(),
        'promoCode': promoCode,
      },
    );
    if (json['success'] != true) {
      throw ApiException(
        _messageFrom(json, 'error_forte_payment'.tr),
        code: _nullableString(json['code']),
        requestId: _requestIdFrom(json),
      );
    }
    return json;
  }

  Future<Map<String, dynamic>> createFortePayment({
    String paymentMethod = 'forte_card',
    double? expectedTotal,
    required List<Map<String, dynamic>> cartItems,
    required String orderType,
    required String? scheduledAt,
    required String checkoutId,
    String? savedPaymentMethodId,
    bool useNewCard = false,
    bool useBonuses = false,
    int expectedBonusSpent = 0,
    String? deliveryQuoteToken,
    String? branch,
    String? branchId,
    DeliveryAddress? deliveryAddress,
    String? additionalPhone,
    String? promoCode,
    String? comment,
    String? pickupPhotoId,
    String substitutionPreference = 'call_customer',
  }) async {
    final json = await _post('/api/customer/forte-pay/create', {
      'paymentMethod': paymentMethod,
      'expectedTotal': ?expectedTotal,
      'useBonuses': useBonuses,
      'expectedBonusSpent': expectedBonusSpent,
      'deliveryQuoteVersion': 1,
      'deliveryQuoteToken': deliveryQuoteToken,
      'items': cartItems,
      'orderType': orderType,
      'branch': branch,
      'branchId': branchId,
      'scheduledAt': scheduledAt,
      'pickupTime': scheduledAt,
      'deliveryAddress': deliveryAddress?.toOrderPayload(),
      'checkoutId': checkoutId,
      'savedPaymentMethodId': savedPaymentMethodId,
      if (useNewCard) 'useNewCard': true,
      'additionalPhone': additionalPhone,
      'promoCode': promoCode,
      'comment': comment,
      'pickupPhotoId': ?pickupPhotoId,
      'substitutionPreference': substitutionPreference,
      'language': AppLang.current,
    });
    if (json['success'] != true) {
      throw ApiException(
        _messageFrom(json, 'error_forte_payment'.tr),
        code: _nullableString(json['code']),
        requestId: _requestIdFrom(json),
      );
    }
    return json;
  }

  String? _forteSavedCardLabel;
  Future<bool> isPickupOrderPhotoAvailable(String branchId) async {
    final json = await _get(
      '/api/customer/checkout-photo/capability?branchId=${Uri.encodeQueryComponent(branchId)}',
    );
    return json['success'] == true && json['available'] == true;
  }

  Future<Map<String, dynamic>> uploadPickupOrderPhoto({
    required List<int> bytes,
    required String mimeType,
  }) => _withReadBarrier(() async {
    final revision = _sessionRevision;
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ApiException(
        'checkout_photo_too_large'.tr,
        code: 'CHECKOUT_PHOTO_TOO_LARGE',
      );
    }
    final mediaType = MediaType.parse(mimeType);
    if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(mimeType)) {
      throw ApiException('checkout_photo_upload_error'.tr);
    }
    final response = await _sendPickupPhotoRequest(() async {
      final request = http.MultipartRequest(
        'POST',
        _uri('/api/customer/checkout-photo'),
      );
      request.headers.addAll(_headers(json: false));
      request.files.add(
        http.MultipartFile.fromBytes(
          'photo',
          bytes,
          filename: 'pickup-photo.${mediaType.subtype}',
          contentType: mediaType,
        ),
      );
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      return http.Response.fromStream(
        streamed,
      ).timeout(const Duration(seconds: 30));
    });
    final json = await _decodeResponse(response);
    if (revision != _sessionRevision) {
      throw ApiException(
        'error_session_changed'.tr,
        code: 'SESSION_IDENTITY_CHANGED',
      );
    }
    final id = _asString(json['photoId']);
    final expiresAt = DateTime.tryParse(_asString(json['expiresAt']));
    if (json['success'] != true ||
        !_validPickupPhotoId(id) ||
        expiresAt == null) {
      throw ApiException('checkout_photo_upload_error'.tr);
    }
    return json;
  });

  Future<Uint8List> getPickupOrderPhotoImage(String photoId) async {
    final revision = _sessionRevision;
    if (!_validPickupPhotoId(photoId)) {
      throw ApiException('checkout_photo_upload_error'.tr);
    }
    final response = await _sendPickupPhotoRequest(
      () => _client
          .get(
            _uri(
              '/api/customer/checkout-photo/${Uri.encodeComponent(photoId)}/image',
            ),
            headers: _headers(json: false),
          )
          .timeout(const Duration(seconds: 15)),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await _decodeResponse(response);
      throw ApiException('checkout_photo_upload_error'.tr);
    }
    final type = response.headers['content-type']?.split(';').first;
    if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(type) ||
        response.bodyBytes.isEmpty ||
        response.bodyBytes.length > 1024 * 1024) {
      throw ApiException('checkout_photo_upload_error'.tr);
    }
    if (revision != _sessionRevision) {
      throw ApiException(
        'error_session_changed'.tr,
        code: 'SESSION_IDENTITY_CHANGED',
      );
    }
    return response.bodyBytes;
  }

  Future<void> removePickupOrderPhoto(String photoId) async {
    if (!_validPickupPhotoId(photoId)) return;
    await _delete(
      '/api/customer/checkout-photo/${Uri.encodeComponent(photoId)}',
    );
  }

  Future<http.Response> _sendPickupPhotoRequest(
    Future<http.Response> Function() send,
  ) async {
    if (isFamilyChildSession) {
      throw ApiException(
        _familyText('childHelp'),
        statusCode: 403,
        code: 'FAMILY_CHILD_RESTRICTED',
      );
    }
    final revision = _sessionRevision;
    final accessToken = _accessToken;
    void checkSession() {
      if (revision != _sessionRevision) {
        throw ApiException(
          'error_session_changed'.tr,
          code: 'SESSION_IDENTITY_CHANGED',
        );
      }
    }

    var response = await send();
    checkSession();
    if (response.statusCode == 401 &&
        (_usesCookieSessionTransport || _refreshToken?.isNotEmpty == true)) {
      final refresh = accessToken != _accessToken && isAuthenticated
          ? _SessionRefreshResult.refreshed
          : await _refreshSession();
      checkSession();
      if (refresh == _SessionRefreshResult.refreshed) {
        response = await send();
      } else if (refresh == _SessionRefreshResult.unavailable) {
        throw ApiException(
          'error_network'.tr,
          code: 'SESSION_REFRESH_UNAVAILABLE',
        );
      }
    }
    checkSession();
    return response;
  }

  Future<Map<String, dynamic>> getPersonalAccount() =>
      _get('/api/customer/personal-account');
  Future<Map<String, dynamic>> createPersonalAccountTopup(
    String requestId,
    int amount,
  ) => _post('/api/customer/personal-account/topups', {
    'requestId': requestId,
    'amount': amount,
    'language': AppLang.current,
  });
  Future<Map<String, dynamic>> checkPersonalAccountTopup(
    String id, {
    bool resume = false,
  }) => _get(
    '/api/customer/personal-account/topups/${Uri.encodeComponent(id)}'
    '${resume ? '?resume=1&language=${AppLang.current}' : ''}',
  );
  Future<Map<String, dynamic>> recoverPersonalAccountTopup(
    String requestId,
  ) => _get(
    '/api/customer/personal-account/topups/by-request/'
    '${Uri.encodeComponent(requestId)}?resume=1&language=${AppLang.current}',
  );
  String? get forteSavedCardLabel => _forteSavedCardLabel;
  bool _onlineOrderingDisabled = false;
  bool _forteCardSetupAvailable = true;
  bool get forteCardSetupAvailable => _forteCardSetupAvailable;
  bool get onlineOrderingDisabled => _onlineOrderingDisabled;

  Future<bool> isFortePaymentAvailable() async {
    final json = await _get('/api/customer/forte-pay/availability');
    _onlineOrderingDisabled = json['onlineOrderingDisabled'] == true;
    _forteCardSetupAvailable =
        json['cardSetup'] != false && json['integration'] != 'hosted_page';
    final savedCard = json['savedCard'];
    if (savedCard is Map) {
      final brand = (savedCard['brand'] ?? 'card').toString().trim();
      final lastFour = (savedCard['lastFour'] ?? '').toString().trim();
      _forteSavedCardLabel = lastFour.length == 4
          ? '${brand.toUpperCase()} •••• $lastFour'
          : null;
    } else {
      _forteSavedCardLabel = null;
    }
    return json['success'] == true && json['available'] == true;
  }

  Future<List<Map<String, dynamic>>> getFortePaymentMethods() async {
    final json = await _get('/api/customer/forte-pay/methods');
    final methods = json['methods'];
    if (json['success'] != true || methods is! List) return const [];
    return methods
        .whereType<Map>()
        .map((method) => Map<String, dynamic>.from(method))
        .toList();
  }

  Future<Map<String, dynamic>> createForteCardSetup() async {
    final json = await _post('/api/customer/forte-pay/card-setup', {
      'language': AppLang.current,
    });
    if (json['success'] != true) {
      throw ApiException(
        _messageFrom(json, 'payment_methods_add_error'.tr),
        code: _nullableString(json['code']),
      );
    }
    return json;
  }

  Future<Map<String, dynamic>> checkForteCardSetupStatus(
    String operationId,
  ) async {
    final json = await _get(
      '/api/customer/forte-pay/card-setup/${Uri.encodeComponent(operationId)}',
    );
    if (json['success'] != true) {
      throw ApiException(
        _messageFrom(json, 'payment_methods_add_error'.tr),
        code: _nullableString(json['code']),
        requestId: _requestIdFrom(json),
      );
    }
    return json;
  }

  Future<Map<String, dynamic>> resumeForteCardSetup(String operationId) => _get(
    '/api/customer/forte-pay/card-setup/${Uri.encodeComponent(operationId)}'
    '?resume=1&language=${Uri.encodeComponent(AppLang.current)}',
  );

  Future<Map<String, dynamic>> cancelForteCardSetup(
    String operationId,
  ) => _post(
    '/api/customer/forte-pay/card-setup/${Uri.encodeComponent(operationId)}/cancel',
    const {},
  );

  Future<void> removeFortePaymentMethod(String methodId) async {
    final json = await _delete(
      '/api/customer/forte-pay/methods/${Uri.encodeComponent(methodId)}',
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_forte_payment'.tr));
    }
    _forteSavedCardLabel = null;
  }

  Future<void> setDefaultFortePaymentMethod(String methodId) async {
    final json = await _patch(
      '/api/customer/forte-pay/methods/${Uri.encodeComponent(methodId)}/default',
      const {},
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_forte_payment'.tr));
    }
  }

  Future<Map<String, dynamic>> cancelCartPayment(String id) => _post(
    '/api/customer/forte-pay/status/${Uri.encodeComponent(id)}/cancel',
    const {},
  );

  Future<Map<String, dynamic>> resumeCartPayment(String id) => _get(
    '/api/customer/forte-pay/status/${Uri.encodeComponent(id)}?resume=1&language=${AppLang.current}',
  );

  Future<Map<String, dynamic>> checkFortePaymentStatus(
    String operationId,
  ) async {
    final json = await _get(
      '/api/customer/forte-pay/status/${Uri.encodeComponent(operationId)}',
    );
    if (json['success'] != true) {
      throw ApiException(
        _messageFrom(json, 'error_forte_status'.tr),
        code: _nullableString(json['code']),
        requestId: _requestIdFrom(json),
      );
    }
    return json;
  }

  Future<Map<String, dynamic>> checkForteCheckoutStatus(
    String checkoutId,
  ) async {
    final json = await _get(
      '/api/customer/forte-pay/checkout/${Uri.encodeComponent(checkoutId)}',
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_forte_status'.tr));
    }
    return json;
  }

  Future<List<BakeryLocation>> getFulfillmentLocations() async {
    final json = await _get('/api/guest/locations');
    final rawLocations = json['locations'];
    if (json['success'] == true && rawLocations is List) {
      return rawLocations
          .map((item) => BakeryLocation.fromJson(_asMap(item)))
          .where(
            (location) => location.active && location.displayLabel.isNotEmpty,
          )
          .toList();
    }

    final legacy = json['cityLocations'];
    if (json['success'] == true && legacy is Map) {
      final result = <BakeryLocation>[];
      for (final entry in legacy.entries) {
        if (entry.value is! List) continue;
        for (final item in entry.value as List) {
          final label = item.toString().trim();
          if (label.isEmpty) continue;
          result.add(
            BakeryLocation(
              id: '',
              name: label,
              address: '',
              city: entry.key.toString(),
            ),
          );
        }
      }
      return result;
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> searchDeliveryAddress(
    String query, {
    String? city,
  }) async {
    final normalizedCity = city?.trim() ?? '';
    final cityParameter = normalizedCity.isEmpty
        ? ''
        : '&city=${Uri.encodeQueryComponent(normalizedCity)}';
    final uri =
        '/api/public/geocode/search?q=${Uri.encodeQueryComponent(query)}$cityParameter';
    final json = await _get(uri);
    final results = json['results'];
    if (json['success'] != true || results is! List) return const [];
    return results.map((item) => _asMap(item)).toList();
  }

  Future<Map<String, dynamic>> reverseDeliveryAddress({
    required double latitude,
    required double longitude,
  }) async {
    final json = await _get(
      '/api/public/geocode/reverse?lat=$latitude&lon=$longitude',
    );
    if (json['success'] != true || json['result'] is! Map) {
      throw ApiException(_messageFrom(json, 'map_search_not_found'.tr));
    }
    return _asMap(json['result']);
  }

  Future<List<DeliveryAddress>> getCustomerAddresses() async {
    final json = await _get('/api/customer/addresses');
    final items = json['addresses'];
    if (json['success'] != true || items is! List) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return items
        .map((item) => DeliveryAddress.fromJson(_asMap(item)))
        .where(
          (address) => address.id.isNotEmpty && address.hasValidCoordinates,
        )
        .toList();
  }

  Future<DeliveryAddress> createCustomerAddress(DeliveryAddress address) async {
    final json = await _post(
      '/api/customer/addresses',
      address.toOrderPayload(),
    );
    final value = _asMap(json['address']);
    if (json['success'] != true || value.isEmpty) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return DeliveryAddress.fromJson(value);
  }

  Future<DeliveryAddress> updateCustomerAddress(DeliveryAddress address) async {
    final json = await _put(
      '/api/customer/addresses/${Uri.encodeComponent(address.id)}',
      address.toOrderPayload(),
    );
    final value = _asMap(json['address']);
    if (json['success'] != true || value.isEmpty) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return DeliveryAddress.fromJson(value);
  }

  Future<void> deleteCustomerAddress(String id) async {
    final json = await _delete(
      '/api/customer/addresses/${Uri.encodeComponent(id)}',
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<void> setDefaultCustomerAddress(String id) async {
    final json = await _patch(
      '/api/customer/addresses/${Uri.encodeComponent(id)}/default',
      const {},
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<List<CustomerOrder>> getCustomerOrders({
    bool completed = false,
  }) async {
    final scope = completed ? 'completed' : 'active';
    final json = await _get('/api/customer/orders?scope=$scope&pageSize=50');
    final orders = json['orders'];
    if (json['success'] != true || orders is! List) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return orders.map((item) => CustomerOrder.fromJson(_asMap(item))).toList();
  }

  Future<CustomerOrder> getCustomerOrder(String orderId) async {
    final json = await _get(
      '/api/customer/orders/${Uri.encodeComponent(orderId)}',
    );
    final order = _asMap(json['order']);
    if (json['success'] != true || order.isEmpty) {
      throw ApiException(_messageFrom(json, 'orders_load_error'.tr));
    }
    return CustomerOrder.fromJson(order);
  }

  Future<List<CustomerOrder>> getMoreCustomerOrders(
    CustomerOrder before, {
    bool completed = false,
  }) async {
    final scope = completed ? 'completed' : 'active';
    final date = Uri.encodeComponent(
      before.createdAt.toUtc().toIso8601String(),
    );
    final json = await _get(
      '/api/customer/orders?scope=$scope&pageSize=50&beforeCreatedAt=$date&beforeId=${Uri.encodeComponent(before.id)}',
    );
    if (json['success'] != true || json['orders'] is! List) {
      throw ApiException(_messageFrom(json, 'orders_load_error'.tr));
    }
    return (json['orders'] as List)
        .map((item) => CustomerOrder.fromJson(_asMap(item)))
        .toList();
  }

  Future<CustomerOrder> markCustomerArrived(String orderId) async {
    final json = await _post(
      '/api/customer/orders/${Uri.encodeComponent(orderId)}/arrived',
      const {},
    );
    final order = _asMap(json['order']);
    if (json['success'] != true || order.isEmpty) {
      throw ApiException(_messageFrom(json, 'orders_arrival_error'.tr));
    }
    return CustomerOrder.fromJson(order);
  }

  Future<CustomerOrder> cancelCustomerOrder(String orderId) async {
    final json = await _post(
      '/api/customer/orders/${Uri.encodeComponent(orderId)}/cancel',
      const {},
    );
    final order = _asMap(json['order']);
    if (json['success'] != true || order.isEmpty) {
      throw ApiException(
        _messageFrom(json, 'order_cancel_error'.tr),
        code: _asString(json['code']),
      );
    }
    return CustomerOrder.fromJson(order);
  }

  Future<PickupHandoff> getPickupHandoff(String orderId) async {
    final json = await _get(
      '/api/customer/orders/${Uri.encodeComponent(orderId)}/pickup-handoff',
    );
    final handoff = _asMap(json['handoff']);
    if (json['success'] != true || handoff.isEmpty) {
      throw ApiException(_messageFrom(json, 'pickup_handoff_load_error'.tr));
    }
    return PickupHandoff.fromJson(handoff);
  }

  Future<OrderSubstitution> respondToOrderSubstitution({
    required String orderId,
    required String requestId,
    required bool approved,
  }) async {
    final json = await _post(
      '/api/customer/orders/${Uri.encodeComponent(orderId)}/substitutions/'
      '${Uri.encodeComponent(requestId)}/respond',
      {'approved': approved},
    );
    final substitution = _asMap(json['substitution']);
    if (json['success'] != true || substitution.isEmpty) {
      throw ApiException(
        _messageFrom(json, 'substitution_response_error'.tr),
        code: _asString(json['code']),
      );
    }
    return OrderSubstitution.fromJson(substitution);
  }

  final Map<String, ({DateTime expires, Map<String, dynamic> value})>
  _productOptionsCache = {};
  final Map<String, Future<Map<String, dynamic>>> _productOptionsPending = {};

  void invalidateProductOptions(String productId) {
    _productOptionsCache.remove(productId);
  }

  Future<Map<String, dynamic>> getProductOptions(String productId) async {
    final cached = _productOptionsCache[productId];
    if (cached != null && DateTime.now().isBefore(cached.expires)) {
      return cached.value;
    }
    final pending = _productOptionsPending[productId];
    if (pending != null) return pending;
    final request = _fetchProductOptions(productId);
    _productOptionsPending[productId] = request;
    try {
      return await request;
    } finally {
      _productOptionsPending.remove(productId);
    }
  }

  Future<Map<String, dynamic>> _fetchProductOptions(String productId) async {
    final json = await _request(
      'GET',
      '/api/public/product-options?ids=${Uri.encodeQueryComponent(productId)}',
      allowRefresh: false,
      timeout: const Duration(seconds: 8),
    );
    final products = _asMap(json['products']);
    if (products[productId] is! Map) {
      throw const FormatException('Missing product options');
    }
    final options = _asMap(products[productId]);
    if (_productOptionsCache.length >= 200) {
      _productOptionsCache.remove(_productOptionsCache.keys.first);
    }
    _productOptionsCache[productId] = (
      expires: DateTime.now().add(const Duration(seconds: 30)),
      value: options,
    );
    return options;
  }

  Future<Map<String, Map<String, dynamic>>> getProductOptionsBatch(
    Iterable<String> productIds,
  ) async {
    final ids = productIds
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final result = <String, Map<String, dynamic>>{};
    for (var offset = 0; offset < ids.length; offset += 40) {
      final end = min(offset + 40, ids.length);
      final batch = ids.sublist(offset, end);
      final json = await _get(
        '/api/public/product-options'
        '?ids=${Uri.encodeQueryComponent(batch.join(','))}',
      );
      final products = _asMap(json['products']);
      for (final id in batch) {
        result[id] = _asMap(products[id]);
      }
    }
    return result;
  }

  Future<Map<String, bool>> getProductOptionFlagsBatch(
    Iterable<String> productIds,
  ) async {
    final ids = productIds
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final result = <String, bool>{};
    for (var offset = 0; offset < ids.length; offset += 200) {
      final end = min(offset + 200, ids.length);
      final batch = ids.sublist(offset, end);
      final json = await _request(
        'POST',
        '/api/public/product-options/summary',
        body: {'productIds': batch},
        allowRefresh: false,
      );
      final products = _asMap(json['products']);
      for (final id in batch) {
        final flag = products[id];
        if (flag is bool) result[id] = flag;
      }
    }
    return result;
  }

  Future<List<String>> getBoughtTogetherProductIds(
    String productId, {
    String? branchId,
    bool Function()? isActive,
  }) async {
    for (var attempt = 0; attempt < 60; attempt++) {
      if (isActive != null && !isActive()) return const [];
      final query = branchId == null || branchId.isEmpty
          ? ''
          : '?branchId=${Uri.encodeQueryComponent(branchId)}';
      final json = await _get(
        '/api/public/products/${Uri.encodeComponent(productId)}/bought-together$query',
      );
      final ids = json['productIds'];
      if (json['ready'] != false) {
        return ids is List ? ids.whereType<String>().toList() : const [];
      }
      await Future<void>.delayed(Duration(seconds: attempt < 3 ? 3 : 10));
    }
    return const [];
  }

  Future<Set<String>> getFavorites() async {
    if (!isAuthenticated) return const {};
    final json = await _get('/api/customer/favorites');
    final values = json['favorites'];
    if (values is! List) return const {};
    return values
        .map((value) => _asString(_asMap(value)['productId']))
        .where((value) => value.isNotEmpty)
        .toSet();
  }

  Future<void> setFavorite(String productId, bool favorite) async {
    final json = await _put('/api/customer/favorites/$productId', {
      'favorite': favorite,
    });
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<List<Map<String, dynamic>>> getSavedVariants(String productId) async {
    if (!isAuthenticated) return const [];
    final json = await _get(
      '/api/customer/saved-variants?productId=${Uri.encodeQueryComponent(productId)}',
    );
    if (json['success'] != true || json['variants'] is! List) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return (json['variants'] as List).map((value) => _asMap(value)).toList();
  }

  Future<Map<String, dynamic>> saveVariant({
    required String productId,
    required String name,
    required String branchId,
    required String orderType,
    required Map<String, dynamic> configuration,
    required List<Map<String, dynamic>> modifiers,
  }) async {
    final json = await _post('/api/customer/saved-variants', {
      'productId': productId,
      'name': name,
      'branchId': branchId,
      'orderType': orderType,
      'configuration': configuration,
      'modifiers': modifiers,
    });
    if (json['success'] != true || json['variant'] is! Map) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return _asMap(json['variant']);
  }

  Future<Map<String, dynamic>> quoteSavedVariant({
    required String id,
    required String branchId,
    required String orderType,
    required num quantity,
  }) async {
    final json = await _post(
      '/api/customer/saved-variants/${Uri.encodeComponent(id)}/quote',
      {'branchId': branchId, 'orderType': orderType, 'quantity': quantity},
    );
    if (json['success'] != true || json['item'] is! Map) {
      throw ApiException(
        _messageFrom(json, 'catalog_selected_product_unavailable'.tr),
      );
    }
    return _asMap(json['item']);
  }

  Future<void> deleteSavedVariant(String id) async {
    final json = await _delete(
      '/api/customer/saved-variants/${Uri.encodeComponent(id)}',
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<List<StockSubscription>> getStockSubscriptions() async {
    final json = await _get('/api/customer/stock-subscriptions');
    final values = json['subscriptions'];
    if (json['success'] != true || values is! List) {
      throw ApiException(_messageFrom(json, 'stock_notify_load_error'.tr));
    }
    return values
        .map((value) => StockSubscription.fromJson(_asMap(value)))
        .where(
          (value) =>
              value.id.isNotEmpty &&
              value.productId.isNotEmpty &&
              value.branchId.isNotEmpty,
        )
        .toList(growable: false);
  }

  Future<StockSubscription> createStockSubscription({
    required String productId,
    required String branchId,
  }) async {
    final json = await _post('/api/customer/stock-subscriptions', {
      'productId': productId,
      'branchId': branchId,
    });
    final value = _asMap(json['subscription']);
    if (json['success'] != true || value.isEmpty) {
      throw ApiException(_messageFrom(json, 'stock_notify_save_error'.tr));
    }
    return StockSubscription.fromJson(value);
  }

  Future<void> deleteStockSubscription(String id) async {
    final json = await _delete(
      '/api/customer/stock-subscriptions/${Uri.encodeComponent(id)}',
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'stock_notify_save_error'.tr));
    }
  }

  Future<void> recordProductView(String productId) async {
    if (!isAuthenticated) return;
    await _post('/api/customer/recent/$productId', const {});
  }

  Future<List<String>> getRecentProductIds() async {
    if (!isAuthenticated) return const [];
    final json = await _get('/api/customer/recent?limit=20');
    return (json['recent'] as List? ?? const [])
        .map((value) => _asString(_asMap(value)['productId']))
        .where((value) => value.isNotEmpty)
        .toList();
  }

  Future<List<String>> getRecommendationProductIds() async {
    if (!isAuthenticated) return const [];
    final json = await _get('/api/customer/recommendations?limit=16');
    return (json['recommendations'] as List? ?? const [])
        .map((value) => _asString(_asMap(value)['productId']))
        .where((value) => value.isNotEmpty)
        .toList();
  }

  Future<List<Map<String, dynamic>>> reorder(
    String orderId, {
    String? branchId,
  }) async {
    final json = await _post('/api/customer/orders/$orderId/reorder', {
      if (branchId?.isNotEmpty == true) 'branchId': branchId,
    });
    final cart = _asMap(json['cart']);
    final items = cart['items'];
    if (json['success'] != true || items is! List) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return items.map((value) => _asMap(value)).toList();
  }

  Future<List<SupportRequest>> getSupportRequests() async {
    final json = await _get('/api/customer/support');
    final requests = json['requests'];
    if (json['success'] != true || requests is! List) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return requests
        .map((item) => SupportRequest.fromJson(_asMap(item)))
        .toList();
  }

  Future<SupportRequest> createSupportRequest({
    String? orderId,
    required String category,
    required String message,
    bool refundRequested = false,
    List<String> attachments = const [],
  }) async {
    final json = await _post('/api/customer/support', {
      'orderId': orderId,
      'category': category,
      'message': message,
      'refundRequested': refundRequested,
      'attachments': attachments,
    });
    final request = _asMap(json['request']);
    if (json['success'] != true || request.isEmpty) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return SupportRequest.fromJson(request);
  }

  Future<SupportThread> getSupportThread(String requestId) async {
    final json = await _get(
      '/api/customer/support/${Uri.encodeComponent(requestId)}',
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return SupportThread.fromJson(json);
  }

  Future<SupportThread> sendSupportReply(
    String requestId,
    String message,
  ) async {
    final json = await _post(
      '/api/customer/support/${Uri.encodeComponent(requestId)}/messages',
      {'body': message},
    );
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return SupportThread.fromJson(json);
  }

  Future<String> uploadSupportAttachment({
    required List<int> bytes,
    required String fileName,
  }) => _withReadBarrier(
    () => _uploadSupportAttachment(bytes: bytes, fileName: fileName),
  );

  Future<String> _uploadSupportAttachment({
    required List<int> bytes,
    required String fileName,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _uri('/api/customer/support/upload'),
    );
    request.headers.addAll(_headers(json: false));
    final extension = fileName.split('.').last.toLowerCase();
    final subtype = extension == 'png'
        ? 'png'
        : extension == 'webp'
        ? 'webp'
        : 'jpeg';
    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        bytes,
        filename: fileName,
        contentType: MediaType('image', subtype),
      ),
    );
    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    final json = _asMap(jsonDecode(response.body));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return _asString(_asMap(json['attachment'])['path']);
  }

  Future<void> registerLiveActivity({
    required String pushToken,
    required String activityId,
    required String installationId,
    required String orderId,
    required String environment,
  }) async {
    final json = await _post('/api/customer/live-activity', {
      'pushToken': pushToken,
      'activityId': activityId,
      'installationId': installationId,
      'orderId': orderId,
      'environment': environment,
    });
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<void> deactivateLiveActivity({
    String? activityId,
    String? orderId,
  }) async {
    await _delete('/api/customer/live-activity', {
      if (activityId?.isNotEmpty == true) 'activityId': activityId,
      if (orderId?.isNotEmpty == true) 'orderId': orderId,
    });
  }

  Future<void> submitOrderReview({
    required String orderId,
    required int rating,
    String? comment,
    List<Map<String, dynamic>> items = const [],
  }) async {
    final json = await _put('/api/customer/orders/$orderId/review', {
      'rating': rating,
      'comment': comment,
      'items': items,
    });
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<Map<String, dynamic>> getReferral() async {
    await _rememberReferralDevice().catchError((_) {});
    final installation = await PushNotifications.installationId();
    final json = await _get(
      '/api/customer/referral?installationId=${Uri.encodeQueryComponent(installation)}',
    );
    return _asMap(json['referral']);
  }

  Future<Map<String, dynamic>> getReferralHistory({int offset = 0}) async {
    final json = await _get('/api/customer/referral/history?offset=$offset');
    return _asMap(json['history']);
  }

  Future<void> redeemReferral(String code) async {
    await _rememberReferralDevice();
    final json = await _post('/api/customer/referral/redeem', {'code': code});
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
  }

  Future<void> _rememberReferralDevice() async {
    if (isFamilyChildSession) return;
    if (!isAuthenticated || _referralDeviceSyncedAccount == _referralAccount) {
      return;
    }
    while (_referralDeviceSync != null) {
      final pending = _referralDeviceSync!;
      if (_referralDeviceSyncAccount == _referralAccount) {
        return pending;
      }
      await pending.catchError((_) {});
      if (identical(_referralDeviceSync, pending)) {
        _referralDeviceSync = null;
        _referralDeviceSyncAccount = null;
      }
      // A different account may have logged in during the previous request.
      if (!isAuthenticated ||
          _referralDeviceSyncedAccount == _referralAccount) {
        return;
      }
    }
    final request = _syncReferralDevice();
    _referralDeviceSync = request;
    _referralDeviceSyncAccount = _referralAccount;
    try {
      await request;
    } finally {
      if (identical(_referralDeviceSync, request)) {
        _referralDeviceSync = null;
        _referralDeviceSyncAccount = null;
      }
    }
  }

  String? get _referralAccount =>
      _sessionCacheScope ?? _sessionPhone ?? _accessToken;

  Future<void> _syncReferralDevice() async {
    final account = _referralAccount;
    final device = await ReferralDeviceIdentity.read();
    if (device == null ||
        _disposed ||
        account != _referralAccount ||
        !isAuthenticated) {
      return;
    }
    final request = {
      'installationId': await PushNotifications.installationId(),
      'referralDevice': device,
    };
    if (_disposed || account != _referralAccount || !isAuthenticated) return;
    final challenge = await _post(
      '/api/customer/referral/device/challenge',
      request,
    );
    if (challenge['success'] != true) return;
    final token = await ReferralDeviceIdentity.proof(
      _asString(challenge['nonce']),
    );
    if (token == null ||
        token.isEmpty ||
        _disposed ||
        account != _referralAccount ||
        !isAuthenticated) {
      return;
    }
    final json = await _post('/api/customer/referral/device', {
      ...request,
      'proof': {'challenge': challenge['challenge'], 'token': token},
    });
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'referral_load_error'.tr));
    }
    if (!_disposed && isAuthenticated && account == _referralAccount) {
      _referralDeviceSyncedAccount = account;
    }
  }

  Future<int> redeemGiftCard(String code) async {
    final json = await _post('/api/customer/gift-cards/redeem', {'code': code});
    if (json['success'] != true) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return (json['amount'] as num?)?.round() ?? 0;
  }

  Future<Map<String, dynamic>> previewGiftLink(String token) =>
      _post('/api/public/gift-link', {'token': token});

  Future<int> redeemGiftLink(String token) async {
    final json = await _post('/api/customer/gift-link/activate', {
      'token': token,
    });
    if (json['success'] != true)
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    return (json['amount'] as num).round();
  }

  Future<Map<String, dynamic>> createGiftCertificatePurchase({
    required String requestId,
    required int amount,
    required String recipientPhone,
    String? recipientName,
    String? message,
    DateTime? deliveryAt,
    String design = 'honey',
    required String paymentMethod,
  }) async {
    final json = await _post('/api/customer/gift-certificate-purchases', {
      'requestId': requestId,
      'amount': amount,
      'recipient': {
        'phone': recipientPhone,
        if (recipientName?.trim().isNotEmpty == true)
          'name': recipientName!.trim(),
        if (message?.trim().isNotEmpty == true) 'message': message!.trim(),
      },
      if (design != 'honey') 'design': design,
      if (deliveryAt != null)
        'deliveryAt': deliveryAt.toUtc().toIso8601String(),
      'paymentMethod': paymentMethod.split(':').first,
      if (paymentMethod.startsWith('forte:'))
        'savedPaymentMethodId': paymentMethod.substring(6),
      'locale': AppLang.current,
    });
    final purchase = _asMap(json['purchase']);
    final payment = _asMap(json['payment']);
    final purchaseStatus = _asString(purchase['status']).trim().toLowerCase();
    if (json['success'] != true ||
        purchase.isEmpty ||
        (payment.isEmpty && purchaseStatus != 'active')) {
      throw ApiException(_messageFrom(json, 'gift_purchase_error'.tr));
    }
    return {'purchase': purchase, 'payment': payment};
  }

  Future<String> cancelGiftCheckout(String requestId) async {
    final response = await _post(
      '/api/customer/gift-certificate-purchases/${Uri.encodeComponent(requestId)}/cancel-checkout',
      {},
    );
    return _asString(response['status']);
  }

  Future<List<Map<String, dynamic>>> getGiftCertificatePurchases() async {
    final json = await _get('/api/customer/gift-certificate-purchases');
    if (json['success'] != true || json['purchases'] is! List) {
      throw ApiException(_messageFrom(json, 'gift_purchase_error'.tr));
    }
    return (json['purchases'] as List)
        .map(_asMap)
        .where((purchase) => purchase.isNotEmpty)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> getGiftCertificatePurchase(String id) async {
    final json = await _get(
      '/api/customer/gift-certificate-purchases/${Uri.encodeComponent(id)}',
    );
    final purchase = _asMap(json['purchase']);
    if (json['success'] != true || purchase.isEmpty) {
      throw ApiException(_messageFrom(json, 'gift_purchase_error'.tr));
    }
    return purchase;
  }

  Future<List<Map<String, dynamic>>> getReceivedGiftCards() async {
    final json = await _get('/api/customer/gift-cards');
    if (json['success'] != true || json['cards'] is! List) {
      throw ApiException(_messageFrom(json, 'gift_purchase_error'.tr));
    }
    return (json['cards'] as List)
        .map(_asMap)
        .where((card) => card.isNotEmpty)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> exportPersonalData() async {
    final json = await _get('/api/customer/profile/export');
    if (json['success'] != true || json['export'] is! Map) {
      throw ApiException(_messageFrom(json, 'error_network'.tr));
    }
    return _asMap(json['export']);
  }

  Future<String> uploadCakeReference({
    required List<int> bytes,
    required String fileName,
  }) => _withReadBarrier(
    () => _uploadCakeReference(bytes: bytes, fileName: fileName),
  );

  Future<String> _uploadCakeReference({
    required List<int> bytes,
    required String fileName,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _uri('/api/customer/cake-reference'),
    );
    request.headers.addAll(_headers(json: false));
    final extension = fileName.split('.').last.toLowerCase();
    final subtype = extension == 'png'
        ? 'png'
        : extension == 'webp'
        ? 'webp'
        : 'jpeg';
    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        bytes,
        filename: fileName,
        contentType: MediaType('image', subtype),
      ),
    );
    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    final json = _asMap(jsonDecode(response.body));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_messageFrom(json, 'error_save'.tr));
    }
    return _asString(json['url']);
  }

  Future<List<FulfillmentSlot>> getFulfillmentSlots({
    required String branchId,
    required String orderType,
    int days = 7,
    List<String> productIds = const [],
  }) async {
    final query = Uri(
      queryParameters: {
        'branchId': branchId,
        'orderType': orderType,
        'days': '$days',
        if (productIds.isNotEmpty) 'productIds': productIds.toSet().join(','),
      },
    ).query;
    final json = await _get('/api/public/fulfillment-slots?$query');
    final slots = json['slots'];
    if (json['success'] != true || slots is! List) {
      throw ApiException(_messageFrom(json, 'checkout_no_time_slots'.tr));
    }
    if (slots.isEmpty && json['unavailableReason'] == 'closed') {
      throw FulfillmentSlotsUnavailable('checkout_time_closed'.tr);
    }
    if (slots.isEmpty && json['unavailableReason'] == 'closing_soon') {
      throw FulfillmentSlotsUnavailable('checkout_time_closing_soon'.tr);
    }
    final requestedOffset = _asInt(
      json['timezoneOffsetMinutes'],
      fallback: 300,
    );
    final timezoneOffsetMinutes = requestedOffset.abs() <= 840
        ? requestedOffset
        : 300;
    final serverTime = DateTime.tryParse(_asString(json['serverTime']));
    return slots
        .map(
          (item) => FulfillmentSlot.fromJson(
            _asMap(item),
            timezoneOffsetMinutes: timezoneOffsetMinutes,
            serverTime: serverTime,
          ),
        )
        .toList();
  }

  Future<void> recordAnalyticsEvents(List<Map<String, dynamic>> events) async {
    if (isFamilyChildSession) return;
    if (events.isEmpty) return;
    final body = {'events': events};
    if (isAuthenticated) {
      await _post('/api/customer/analytics/events', body);
      return;
    }
    await _request(
      'POST',
      '/api/public/analytics/events',
      body: body,
      allowRefresh: false,
    );
  }

  void trackEvent(
    String type, {
    String? productId,
    String? categoryId,
    String? branchId,
    String? orderId,
    Map<String, dynamic> properties = const {},
  }) {
    unawaited(
      recordAnalyticsEvents([
        {
          'eventId': _newAnalyticsId(),
          'type': type,
          'occurredAt': DateTime.now().toUtc().toIso8601String(),
          if (productId?.isNotEmpty == true) 'productId': productId,
          if (categoryId?.isNotEmpty == true) 'categoryId': categoryId,
          if (branchId?.isNotEmpty == true) 'branchId': branchId,
          if (orderId?.isNotEmpty == true) 'orderId': orderId,
          if (properties.isNotEmpty) 'properties': properties,
        },
      ]).catchError((_) {}),
    );
  }

  static String _newAnalyticsId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> logoutSession({bool requireServerConfirmation = false}) async {
    final refreshToken = _refreshToken;
    if (!_usesCookieSessionTransport &&
        (refreshToken == null || refreshToken.isEmpty)) {
      if (requireServerConfirmation) {
        throw ApiException(
          'logout_failed_retry'.tr,
          code: 'LOGOUT_RETRY_REQUIRED',
        );
      }
      return;
    }
    try {
      await _request(
        'POST',
        '/api/auth/logout',
        body: {
          if (!_usesCookieSessionTransport && refreshToken != null)
            'refreshToken': refreshToken,
        },
        allowRefresh: false,
      );
    } catch (_) {
      if (requireServerConfirmation) rethrow;
    }
  }

  void _startEventLoopIfAuthenticated() {
    if (isFamilyChildSession) return;
    if (_disposed || _eventController?.hasListener != true) {
      return;
    }
    if (_eventLoopRunning) return;
    _eventLoopRunning = true;
    unawaited(_runEventLoop());
  }

  void _wakeEventLoop() {
    if (!_eventWakeUp.isCompleted) _eventWakeUp.complete();
    _eventWakeUp = Completer<void>();
  }

  void reconnectEvents() {
    if (_disposed || _eventController?.hasListener != true) return;
    final now = DateTime.now();
    if (_lastEventReconnect != null &&
        now.difference(_lastEventReconnect!) < const Duration(seconds: 1)) {
      return;
    }
    _lastEventReconnect = now;
    _eventGeneration++;
    _wakeEventLoop();
    unawaited(_cancelEventStream());
    _startEventLoopIfAuthenticated();
  }

  Future<void> _cancelEventStream() async {
    final done = _eventStreamDone;
    _eventStreamDone = null;
    if (done != null && !done.isCompleted) done.complete();
    final subscription = _eventStreamSubscription;
    _eventStreamSubscription = null;
    await subscription?.cancel();
  }

  Future<void> _consumeEventStream(
    http.StreamedResponse response,
    int generation,
  ) async {
    final done = Completer<void>();
    Timer? watchdog;
    void heartbeat() {
      watchdog?.cancel();
      // The server heartbeat is every 20 seconds; allow two missed beats.
      watchdog = Timer(const Duration(seconds: 45), () {
        if (!done.isCompleted) done.complete();
      });
    }

    heartbeat();
    late final StreamSubscription<String> subscription;
    subscription = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            heartbeat();
            if (generation != _eventGeneration || !line.startsWith('data:')) {
              return;
            }
            try {
              final decoded = jsonDecode(line.substring(5).trim());
              final event = _asMap(decoded);
              if (event.isNotEmpty) _eventController?.add(event);
            } catch (_) {
              // Ignore a malformed SSE frame without dropping the connection.
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!done.isCompleted) done.completeError(error, stackTrace);
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );

    if (generation != _eventGeneration || _disposed) {
      watchdog?.cancel();
      await subscription.cancel();
      return;
    }
    _eventStreamSubscription = subscription;
    _eventStreamDone = done;
    try {
      await done.future;
    } finally {
      watchdog?.cancel();
      if (identical(_eventStreamSubscription, subscription)) {
        _eventStreamSubscription = null;
      }
      if (identical(_eventStreamDone, done)) _eventStreamDone = null;
      await subscription.cancel();
    }
  }

  Future<void> _runEventLoop() async {
    try {
      while (!_disposed &&
          !isFamilyChildSession &&
          _eventController?.hasListener == true) {
        final generation = _eventGeneration;
        try {
          final path = _accessToken == null
              ? '/api/public/events'
              : '/api/customer/events';
          final request = http.Request('GET', _uri(path));
          request.headers.addAll(_headers(json: false));
          var response = await _client
              .send(request)
              .timeout(const Duration(seconds: 15));
          if (generation != _eventGeneration || _disposed) break;
          if (response.statusCode == 401) {
            final refresh =
                request.headers['Authorization'] != 'Bearer $_accessToken' &&
                    isAuthenticated
                ? _SessionRefreshResult.refreshed
                : await _refreshSession();
            if (generation != _eventGeneration || _disposed) break;
            if (refresh == _SessionRefreshResult.refreshed) {
              final retry = http.Request('GET', _uri('/api/customer/events'));
              retry.headers.addAll(_headers(json: false));
              response = await _client
                  .send(retry)
                  .timeout(const Duration(seconds: 15));
            } else if (refresh == _SessionRefreshResult.rejected ||
                refresh == _SessionRefreshResult.identityChanged) {
              break;
            } else {
              throw ApiException(
                'error_network'.tr,
                code: 'SESSION_REFRESH_UNAVAILABLE',
              );
            }
          }
          if (generation != _eventGeneration || _disposed) break;
          if (response.statusCode >= 400) {
            throw ApiException('error_network'.tr);
          }
          await _consumeEventStream(response, generation);
        } catch (_) {
          // Reconnect below for both a dropped stream and an HTTP failure.
        }
        if (generation != _eventGeneration ||
            _disposed ||
            _eventController?.hasListener != true) {
          break;
        }
        final retryDone = Completer<void>();
        final retryTimer = Timer(
          const Duration(seconds: 1),
          retryDone.complete,
        );
        try {
          await Future.any<void>([retryDone.future, _eventWakeUp.future]);
        } finally {
          retryTimer.cancel();
        }
      }
    } finally {
      await _cancelEventStream();
      _eventLoopRunning = false;
      _startEventLoopIfAuthenticated();
    }
  }

  Future<Map<String, dynamic>> _get(String path) async {
    return _request('GET', path);
  }

  Future<http.Response> _read(
    Uri uri,
    Map<String, String> headers,
    Duration timeout,
  ) {
    final key = (
      path: uri.toString(),
      revision: _sessionRevision,
      generation: _readGeneration,
      language: headers['Accept-Language'] ?? '',
      token: headers['Authorization'],
      timeout: timeout,
    );
    final pending = _readRequests[key];
    if (pending != null) return pending;
    final request = _client.get(uri, headers: headers).timeout(timeout);
    _readRequests[key] = request;
    void remove() {
      if (identical(_readRequests[key], request)) _readRequests.remove(key);
    }

    // Share only the transport. Each caller still decodes an independent JSON
    // tree and passes its own session guards, including after auth refresh.
    unawaited(
      request.then<void>(
        (_) => remove(),
        onError: (Object _, StackTrace _) => remove(),
      ),
    );
    return request;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String? bearerToken,
    bool refreshOnUnauthorized = true,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    return _request(
      'POST',
      path,
      body: body,
      bearerToken: bearerToken,
      allowRefresh: bearerToken == null,
      refreshOnUnauthorized: refreshOnUnauthorized,
      timeout: timeout,
    );
  }

  Future<Map<String, dynamic>> _put(
    String path,
    Map<String, dynamic> body,
  ) async {
    return _request('PUT', path, body: body);
  }

  Future<Map<String, dynamic>> _patch(
    String path,
    Map<String, dynamic> body,
  ) async {
    return _request('PATCH', path, body: body);
  }

  Future<Map<String, dynamic>> _delete(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    return _request('DELETE', path, body: body);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? bearerToken,
    bool allowRefresh = true,
    bool refreshOnUnauthorized = true,
    Duration timeout = const Duration(seconds: 15),
  }) {
    Future<Map<String, dynamic>> send() => _sendRequest(
      method,
      path,
      body: body,
      bearerToken: bearerToken,
      allowRefresh: allowRefresh,
      refreshOnUnauthorized: refreshOnUnauthorized,
      timeout: timeout,
    );
    return method == 'GET' ? send() : _withReadBarrier(send);
  }

  Future<T> _withReadBarrier<T>(Future<T> Function() operation) async {
    // Reads started before/during any write must never satisfy a new read after
    // it. Advance on both boundaries, even for unknown/failed write outcomes.
    _readGeneration++;
    try {
      return await operation();
    } finally {
      _readGeneration++;
    }
  }

  Future<Map<String, dynamic>> _sendRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? bearerToken,
    bool allowRefresh = true,
    bool refreshOnUnauthorized = true,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (isFamilyChildSession &&
        (path.startsWith('/api/customer/') ||
            path.startsWith('/api/guest/') ||
            path.startsWith('/api/wallet/'))) {
      throw ApiException(
        _familyText('childHelp'),
        statusCode: 403,
        code: 'FAMILY_CHILD_RESTRICTED',
      );
    }
    final requestRevision = _sessionRevision;
    final requestAccessToken = _accessToken;
    Future<http.Response> send() {
      final uri = _uri(path);
      final headers = _headers(bearerToken: bearerToken, json: body != null);
      final encodedBody = body == null ? null : jsonEncode(body);
      return switch (method) {
        'GET' => _read(uri, headers, timeout),
        'POST' => _client.post(uri, headers: headers, body: encodedBody),
        'PUT' => _client.put(uri, headers: headers, body: encodedBody),
        'PATCH' => _client.patch(uri, headers: headers, body: encodedBody),
        'DELETE' => _client.delete(uri, headers: headers, body: encodedBody),
        _ => throw ArgumentError.value(method, 'method'),
      }.timeout(timeout);
    }

    var response = await send();
    if (allowRefresh &&
        bearerToken == null &&
        requestRevision != _sessionRevision) {
      throw ApiException(
        'error_session_changed'.tr,
        code: 'SESSION_IDENTITY_CHANGED',
      );
    }
    // A public password-login 401 rejects credentials, not the current session.
    // Disabling that refresh leaves all session revision guards active.
    if (response.statusCode == 401 &&
        allowRefresh &&
        refreshOnUnauthorized &&
        bearerToken == null &&
        (_usesCookieSessionTransport || _refreshToken?.isNotEmpty == true)) {
      final refresh = requestAccessToken != _accessToken && isAuthenticated
          ? _SessionRefreshResult.refreshed
          : await _refreshSession();
      if (refresh == _SessionRefreshResult.refreshed) {
        response = await send();
      } else if (refresh == _SessionRefreshResult.identityChanged) {
        throw ApiException(
          'error_session_changed'.tr,
          code: 'SESSION_IDENTITY_CHANGED',
        );
      } else if (refresh == _SessionRefreshResult.unavailable) {
        throw ApiException(
          'error_network'.tr,
          code: 'SESSION_REFRESH_UNAVAILABLE',
        );
      }
    }
    if (allowRefresh &&
        bearerToken == null &&
        requestRevision != _sessionRevision) {
      throw ApiException(
        'error_session_changed'.tr,
        code: 'SESSION_IDENTITY_CHANGED',
      );
    }
    final decoded = await _decodeResponse(response);
    // Parsing a large response yields to another isolate. Do not expose its
    // result if the customer changes while that work is in flight.
    if (allowRefresh &&
        bearerToken == null &&
        requestRevision != _sessionRevision) {
      throw ApiException(
        'error_session_changed'.tr,
        code: 'SESSION_IDENTITY_CHANGED',
      );
    }
    return decoded;
  }

  Future<bool> restoreSession({bool force = false}) async {
    if (isAuthenticated && !force) return true;
    if (!_usesCookieSessionTransport && _refreshToken?.isNotEmpty != true) {
      return false;
    }
    final result = await _refreshSession();
    _sessionRestoreUnavailable = result == _SessionRefreshResult.unavailable;
    return result == _SessionRefreshResult.refreshed ||
        result == _SessionRefreshResult.identityChanged;
  }

  Future<_SessionRefreshResult> _refreshSession() {
    final inFlight = _refreshRequest;
    if (inFlight != null) return inFlight;
    final request = _performRefresh();
    _refreshRequest = request;
    request.whenComplete(() {
      if (identical(_refreshRequest, request)) _refreshRequest = null;
    });
    return request;
  }

  Future<void> _rejectSession() async {
    final hadLocalSession =
        _accessToken?.isNotEmpty == true ||
        _refreshToken?.isNotEmpty == true ||
        _sessionPhone?.isNotEmpty == true ||
        _sessionCacheScope?.isNotEmpty == true;
    _accessToken = null;
    _refreshToken = null;
    _sessionPhone = null;
    _sessionCacheScope = null;
    _webCustomerDataCache = {};
    _sessionRevision++;
    _eventGeneration++;
    _wakeEventLoop();
    await _cancelEventStream();
    if (hadLocalSession) await _onSessionChanged?.call(null, null);
  }

  Future<_SessionRefreshResult> _performRefresh() async {
    final requestRevision = _sessionRevision;
    final refreshToken = _refreshToken;
    final previousSessionPhone =
        _sessionPhone ?? _nullableString(_sessionCacheScope);
    if (!_usesCookieSessionTransport &&
        (refreshToken == null || refreshToken.isEmpty)) {
      return _SessionRefreshResult.rejected;
    }
    try {
      final proof = await _sessionRecoveryKey?.call();
      if (requestRevision != _sessionRevision) {
        return _SessionRefreshResult.identityChanged;
      }
      final response = await _client
          .post(
            _uri('/api/auth/refresh'),
            headers: {..._headers(), 'X-Bulka-Session-Recovery': ?proof},
            body: jsonEncode({
              if (!_usesCookieSessionTransport && refreshToken != null)
                'refreshToken': refreshToken,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (requestRevision != _sessionRevision) {
        return _SessionRefreshResult.identityChanged;
      }
      if (response.statusCode >= 400) {
        if (response.statusCode != 401) {
          return _SessionRefreshResult.unavailable;
        }
        await _rejectSession();
        return _SessionRefreshResult.rejected;
      }
      final json = _asMap(jsonDecode(utf8.decode(response.bodyBytes)));
      final accessToken = _nullableString(json['accessToken']);
      final nextRefresh = _nullableString(json['refreshToken']);
      final sessionIdentity = _asMap(json['sessionIdentity']);
      final sessionPhone = _nullableString(
        sessionIdentity['phone'] ?? json['phone'],
      );
      if (accessToken == null ||
          (!_usesCookieSessionTransport && nextRefresh == null)) {
        return _SessionRefreshResult.unavailable;
      }
      if (_usesCookieSessionTransport && sessionPhone == null) {
        return _SessionRefreshResult.unavailable;
      }
      final identityChanged =
          previousSessionPhone != null &&
          sessionPhone != null &&
          !_sameSessionPhone(previousSessionPhone, sessionPhone);
      _accessToken = accessToken;
      _refreshToken = _usesCookieSessionTransport ? null : nextRefresh;
      _sessionPhone = sessionPhone ?? _sessionPhone;
      if (sessionPhone != null) _sessionCacheScope = sessionPhone;
      if (identityChanged) {
        _webCustomerDataCache = {};
        _sessionRevision++;
        _eventGeneration++;
        _wakeEventLoop();
      }
      try {
        await _onSessionChanged?.call(accessToken, nextRefresh);
      } catch (_) {
        // Keep the valid in-memory session if persistence is temporarily
        // unavailable. The durable proof recovers the previous stored token.
      }
      if (_accessToken != accessToken) {
        return _SessionRefreshResult.identityChanged;
      }
      return identityChanged
          ? _SessionRefreshResult.identityChanged
          : _SessionRefreshResult.refreshed;
    } catch (_) {
      return _SessionRefreshResult.unavailable;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _webCustomerDataCache = {};
    _eventGeneration++;
    _wakeEventLoop();
    unawaited(_cancelEventStream());
    unawaited(_eventController?.close() ?? Future<void>.value());
    _client.close();
  }

  Future<Map<String, dynamic>> _decodeResponse(http.Response response) async {
    if (kIsWeb || response.bodyBytes.length < 64 * 1024) {
      return _decode(response);
    }
    Object? decoded;
    try {
      decoded = await compute(
        _parseApiJsonBytes,
        response.bodyBytes,
        debugLabel: 'bulka-api-json',
      );
    } on FormatException {
      throw ApiException(
        'error_network'.tr,
        statusCode: response.statusCode,
        code: 'INVALID_API_RESPONSE',
      );
    }
    return _validateDecodedResponse(response, decoded);
  }

  Map<String, dynamic> _decode(http.Response response) {
    Object? decoded;
    try {
      decoded = _parseApiJsonBytes(response.bodyBytes);
    } on FormatException {
      throw ApiException(
        'error_network'.tr,
        statusCode: response.statusCode,
        code: 'INVALID_API_RESPONSE',
      );
    }
    return _validateDecodedResponse(response, decoded);
  }

  Map<String, dynamic> _validateDecodedResponse(
    http.Response response,
    Object? decoded,
  ) {
    final json = _asMap(decoded);
    final responseRequestId =
        _requestIdFrom(json) ??
        _nullableString(
          response.headers['x-request-id'] ?? response.headers['request-id'],
        );
    if (response.statusCode >= 400) {
      throw ApiException(
        _messageFrom(json, 'error_network'.tr),
        statusCode: response.statusCode,
        code: _nullableString(json['code']),
        requestId: responseRequestId,
        smsChallenge: response.statusCode == 428
            ? _nullableString(json['smsChallenge'])
            : null,
        retryAfterSeconds: response.statusCode == 429
            ? _retryAfterSeconds(json['retryAfterSeconds']) ??
                  _retryAfterSeconds(response.headers['retry-after'])
            : null,
      );
    }
    if (responseRequestId != null && !json.containsKey('_requestId')) {
      json['_requestId'] = responseRequestId;
    }
    return json;
  }
}

String? _requestIdFrom(Map<String, dynamic> json) {
  final nested = _asMap(json['error']);
  final value = _nullableString(
    json['requestId'] ??
        json['request_id'] ??
        json['_requestId'] ??
        nested['requestId'] ??
        nested['request_id'],
  );
  if (value == null ||
      value.length > 160 ||
      !RegExp(r'^[A-Za-z0-9._:-]+$').hasMatch(value)) {
    return null;
  }
  return value;
}

class ApiException implements Exception {
  ApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.requestId,
    this.retryAfterSeconds,
    this.smsChallenge,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final String? requestId;
  final int? retryAfterSeconds;
  final String? smsChallenge;

  String? get supportCode {
    final raw = requestId?.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (raw == null || raw.isEmpty) return null;
    final short = raw.length <= 10 ? raw : raw.substring(raw.length - 10);
    return short.toUpperCase();
  }

  @override
  String toString() => message;
}

int? _retryAfterSeconds(Object? value) {
  final seconds = value is num ? value : num.tryParse('$value');
  if (seconds == null || !seconds.isFinite || seconds <= 0) return null;
  return seconds.ceil().clamp(1, 86400);
}
