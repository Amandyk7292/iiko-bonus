part of '../main.dart';

@visibleForTesting
bool shouldProbeStaffSession({
  required bool isWeb,
  required bool isAuthenticated,
  required Uri currentUri,
  bool hasPreviousWebSession = false,
}) =>
    !isWeb ||
    isAuthenticated ||
    hasPreviousWebSession ||
    currentUri.path == '/profile' ||
    currentUri.path.startsWith('/admin') ||
    isStaffDesktopUri(currentUri);

@visibleForTesting
bool shouldProbeCustomerSession({
  required bool isWeb,
  required bool hasCachedIdentity,
  required bool hasAccessToken,
  required bool hasRefreshToken,
}) =>
    (isWeb && hasCachedIdentity) ||
    (!isWeb && !hasAccessToken && hasRefreshToken);

@visibleForTesting
bool matchesCurrentAvatarSave({
  required Customer? currentCustomer,
  required String? savedPhone,
  required String? apiSessionPhone,
  required String customerId,
  required String phone,
}) {
  if (currentCustomer == null || currentCustomer.id != customerId) {
    return false;
  }
  if (!_sameSessionPhone(savedPhone, phone) ||
      !_sameSessionPhone(currentCustomer.phone, phone)) {
    return false;
  }
  return apiSessionPhone != null && _sameSessionPhone(apiSessionPhone, phone);
}

@visibleForTesting
Future<void> reconcileReturnedForteCheckout({
  required BulkaApiClient api,
  required CartProvider cart,
  required SharedPreferences prefs,
}) async {
  await cart.restored;
  final pending = await PendingForteOperationStore.load(api);
  if (pending != null) {
    try {
      final result = await api.checkFortePaymentStatus(pending.operationId);
      final status = _asString(
        result['paymentStatus'] ?? result['status'],
        fallback: 'pending',
      ).toLowerCase();
      final current = await PendingForteOperationStore.load(api);
      if (current?.checkoutId != pending.checkoutId) return;
      if (status == 'paid') {
        if (pending.cartRevision == null ||
            pending.cartRevision == cart.checkoutRevision) {
          await cart.clearAndWait();
        }
        await PendingForteOperationStore.clear(
          api,
          expectedCheckoutId: pending.checkoutId,
        );
      } else if (isTerminalForteFailure(status)) {
        await PendingForteOperationStore.clear(
          api,
          expectedCheckoutId: pending.checkoutId,
        );
      }
    } catch (_) {
      // Keep the pending operation and cart. Reconciliation continues from the
      // orders screen without creating another checkout.
    }
  }
  await prefs.setString('lastAppScreen', 'customer-orders');
}

@visibleForTesting
Future<void> resumePushNotifications() => PushNotifications.initialize();

class BulkaBonusApp extends StatefulWidget {
  const BulkaBonusApp({
    super.key,
    this.appReleaseChecksEnabled = true,
    this.staffSession,
    this.nativeCashierPushEnabled = true,
    this.staffDesktopModeOverride,
  });

  final bool appReleaseChecksEnabled;
  @visibleForTesting
  final StaffAccountSession? staffSession;
  @visibleForTesting
  final bool nativeCashierPushEnabled;
  @visibleForTesting
  final bool? staffDesktopModeOverride;

  @override
  State<BulkaBonusApp> createState() => _BulkaBonusAppState();
}

class _BulkaBonusAppState extends State<BulkaBonusApp>
    with WidgetsBindingObserver {
  late final bool _staffDesktopMode =
      widget.staffDesktopModeOverride ??
      (kIsWeb && isStaffDesktopUri(currentClientUri()));
  bool _restoringStaff = false;
  final _api = BulkaApiClient(sessionRecoveryKey: SessionStore.recoveryKey);
  late final _staff = widget.staffSession ?? StaffAccountSession();
  late final Future<void> _staffReady;
  Future<void>? _staffRestoreTask;
  int _cashierKitchenRequest = 0;
  bool _staffPortalOpen = false;
  String _lastStaffIdentity = '';
  final _appLinks = AppLinks();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  SharedPreferences? _prefs;
  Timer? _refreshTimer;
  Timer? _startupShellTimer;
  StreamSubscription<Map<String, dynamic>>? _pushOpenSubscription;
  StreamSubscription<Map<String, dynamic>>? _pushOrderSubscription;
  StreamSubscription<Map<String, dynamic>>? _customerEventSubscription;
  StreamSubscription<Uri>? _appLinkSubscription;
  Future<void>? _profileRefreshTask;
  String? _profileRefreshPhone;
  bool _profileRefreshQueued = false;
  int _profileMutationRevision = 0;
  int _authenticationRevision = 0;
  bool _widgetRefreshInFlight = false;
  Completer<void>? _widgetRefreshDone;
  bool _widgetRefreshQueued = false;
  bool _loginRouteOpen = false;
  MaterialPageRoute<bool>? _automaticGuestLoginRoute;
  bool _staffSessionChecked = false;
  bool _booting = true;
  bool _loadingSavedCustomer = false;
  bool _sessionRecoveryPending = false;
  Future<void>? _sessionRecoveryTask;
  bool _publicShellReady = false;
  final _startupReady = Completer<void>();
  String? _savedPhone;
  String? _accessToken;
  String? _refreshToken;
  String? _registrationToken;
  Customer? _customer;
  CustomerOrder? _widgetOrder;
  List<BonusTransaction> _transactions = const [];
  int _lastMainTab = 0;
  bool _ordersCompleted = false;
  bool _restoreOrdersScreen = false;
  String? _pendingTrackingId;
  bool _openingSavedOrders = false;
  bool _ordersRouteOpen = false;
  PaymentReturnNotice? _pendingPaymentReturnNotice;
  bool _checkingSavedTopup = false;
  (String, String, String)? _shownTopupStatus;
  NotificationTarget? _pendingPushTarget;
  RequiredAppUpdate? _requiredAppUpdate;
  late final _deliveryResolution = DeliveryResolutionCoordinator(
    api: _api,
    canPresent: () =>
        mounted &&
        !_booting &&
        !_staff.isAuthenticated &&
        !_loginRouteOpen &&
        _requiredAppUpdate == null &&
        _customer != null &&
        _api.isAuthenticated &&
        !_api.isFamilyChildSession &&
        (WidgetsBinding.instance.lifecycleState == null ||
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed),
    onOrderChanged: (_) => unawaited(_refreshWidgetOrder()),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _staff.addListener(_handleStaffChanged);
    _staffReady = _restoreStaffSessionIfRelevant();
    _api.setSessionListener(_handleSessionChanged);
    OrderLiveStatus.attach(_api);
    _customerEventSubscription = _api.customerEvents.listen(
      _handleCustomerEvent,
    );
    _pushOpenSubscription = PushNotifications.openedTargets.listen(
      _handlePushPayload,
    );
    _pushOrderSubscription = PushNotifications.orderEvents.listen(
      (_) => unawaited(_refreshWidgetOrder()),
    );
    final initialPush = PushNotifications.takeInitialOpenedTarget();
    if (initialPush != null) {
      _pendingPushTarget = resolveNotificationPayload(
        initialPush,
        fallbackType: _asString(initialPush['type']),
      );
    }
    _pendingPushTarget ??= _initialFamilyInvitation;
    _initialFamilyInvitation = null;
    _appLinkSubscription = _appLinks.uriLinkStream.listen(_handleIncomingLink);
    if (!kIsWeb) unawaited(_captureInitialReferral());
    unawaited(
      _bootstrap().catchError((Object error, StackTrace stack) {
        _startupShellTimer?.cancel();
        _reportUnhandledError(error, stack, source: 'startup');
        if (mounted) setState(() => _booting = false);
        if (!_startupReady.isCompleted) _startupReady.complete();
      }),
    );
  }

  Future<void> _restoreStaffSessionIfRelevant() =>
      _staffRestoreTask ??= _restoreRelevantStaffSession().whenComplete(
        () => _staffRestoreTask = null,
      );

  Future<void> _restoreRelevantStaffSession() async {
    // Read the non-secret hint before the route gate. A refreshed page has no
    // in-memory identity even though the browser still holds its HttpOnly cookie.
    if (kIsWeb && mounted) setState(() => _restoringStaff = true);
    try {
      final hasPreviousWebSession = await _staff.readPreviousWebSession();
      if (!mounted ||
          !shouldProbeStaffSession(
            isWeb: kIsWeb,
            isAuthenticated: _staff.isAuthenticated,
            hasPreviousWebSession: hasPreviousWebSession,
            currentUri: currentClientUri(),
          )) {
        return;
      }
      if (mounted) setState(() => _restoringStaff = true);
      _staffSessionChecked = true;
      await _staff.restore();
    } finally {
      if (mounted) setState(() => _restoringStaff = false);
    }
  }

  @override
  void dispose() {
    _snapshotTimer?.cancel();
    _snapshotCart?.removeListener(_cartChanged);
    _authenticationRevision++;
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _startupShellTimer?.cancel();
    _pushOpenSubscription?.cancel();
    _pushOrderSubscription?.cancel();
    _customerEventSubscription?.cancel();
    _appLinkSubscription?.cancel();
    _deliveryResolution.dispose();
    _api.dispose();
    _staff.removeListener(_handleStaffChanged);
    if (widget.staffSession == null) _staff.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && !kIsWeb) {
      // Capture any steps reached since the last foreground poll before the
      // operating system suspends the app. The normal consent, session and
      // signed-measurement checks still apply.
      unawaited(_api.autoSyncWalking());
    }
    if (state == AppLifecycleState.resumed) {
      // This is deliberately independent of customer authentication. A forced
      // logout can leave a Firebase token deletion pending while the app stays
      // alive for days. initialize() is silent, coalesced, and in the ready
      // state retries only that durable cleanup; it never prompts permission.
      unawaited(resumePushNotifications());
      unawaited(_restoreStaffAfterResume());
      unawaited(_refreshRequiredAppUpdate());
    }
    final phone = _savedPhone;
    if (state == AppLifecycleState.resumed && _sessionRecoveryPending) {
      unawaited(_resumeSessionRecovery());
      _startSessionRecovery();
    } else if (state == AppLifecycleState.resumed && phone != null) {
      unawaited(_checkSavedTopup());
      unawaited(_refreshProfile(phone));
      unawaited(_refreshWidgetOrder());
      unawaited(PushNotifications.register(_api));
      _startProfileRefresh(phone);
    } else if (state != AppLifecycleState.resumed) {
      _refreshTimer?.cancel();
    }
  }

  Future<void> _restoreStaffAfterResume() async {
    final guestRoute = _automaticGuestLoginRoute;
    if (guestRoute == null || !guestRoute.isCurrent) {
      await _restoreStaffSessionIfRelevant();
      return;
    }
    await _staff.restore();
    if (mounted &&
        _staff.isAuthenticated &&
        identical(_automaticGuestLoginRoute, guestRoute) &&
        guestRoute.isCurrent) {
      guestRoute.navigator?.pop(false);
    }
  }

  void _handleStaffChanged() {
    if (!mounted) return;
    final identity = _staff.isAuthenticated
        ? '${_staff.user?['username']}:${_staff.role}'
        : '';
    final changed = identity != _lastStaffIdentity;
    if (changed) _authenticationRevision++;
    final hadStaff = _lastStaffIdentity.isNotEmpty;
    _lastStaffIdentity = identity;
    if (_staff.isAuthenticated) _deliveryResolution.clear();
    setState(() {});
    if (changed && !_loginRouteOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Remove any route left over from a previous identity, including order
        // details after session revocation or customer pages after cashier login.
        if (_staff.isCashier || (hadStaff && !_staff.isAuthenticated)) {
          _navigatorKey.currentState?.popUntil((route) => route.isFirst);
        }
      });
    }
  }

  Future<void> _openStaffPortal({bool kitchen = false}) async {
    await _staff.restore();
    if (!mounted) return;
    if (_staff.isCashier) {
      if (kitchen) setState(() => _cashierKitchenRequest++);
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      return;
    }
    if (!_staff.canOpenPortal) {
      await _requireAuthentication(staffOnly: true);
      return;
    }
    final navigator = _navigatorKey.currentState;
    if (navigator == null || _staffPortalOpen) return;
    final uri = kitchen ? bulkaAdminKitchenUri() : bulkaAdminPortalUri();
    if (kIsWeb) {
      navigateCurrentWindow(uri);
      return;
    }
    _staffPortalOpen = true;
    try {
      await navigator.push<void>(
        MaterialPageRoute(
          settings: const RouteSettings(name: 'admin-portal'),
          fullscreenDialog: true,
          builder: (_) => AdminPortalScreen(initialUri: uri),
        ),
      );
    } finally {
      _staffPortalOpen = false;
      if (mounted) await _staff.restore();
    }
  }

  Future<void> _logoutStaff() async {
    await _staff.logout();
    if (!mounted) return;
    setState(() {
      _cashierKitchenRequest = 0;
      _lastMainTab = 4;
    });
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  void _handleCustomerEvent(Map<String, dynamic> event) {
    final type = _asString(event['type']);
    if (_dataEventMatches(event, {'personal-account.updated'})) {
      unawaited(_checkSavedTopup());
    }
    if (_dataEventMatches(event, {
      'order.created',
      'order.updated',
      'delivery.updated',
      'order.customer_arrived',
    })) {
      unawaited(_refreshWidgetOrder());
      return;
    }
    if (_dataEventMatches(event, {'settings'})) {
      unawaited(_refreshRequiredAppUpdate());
    }
    if (_dataEventMatches(event, {
      'customer.updated',
      'transaction.created',
      'loyalty',
      'settings',
    })) {
      final phone = _savedPhone;
      if (phone != null && _api.isAuthenticated) {
        unawaited(_refreshProfile(phone));
      }
    }
    if (type != 'loyalty.balance.updated') return;
    final current = _customer;
    final phone = _savedPhone;
    final accessToken = _accessToken;
    if (current == null || phone == null || accessToken == null) return;
    final data = _asMap(event['data']);
    final rawBalance = data['balance'];
    if (rawBalance is! num) {
      unawaited(_refreshProfile(phone));
      return;
    }
    final updated = Customer.fromJson({
      ...current.toJson(),
      'balance': rawBalance,
      if (data['totalSpent'] is num) 'total_spent': data['totalSpent'],
    });
    if (!mounted) return;
    setState(() => _customer = updated);
    unawaited(
      HomeWidgetSync.update(customer: updated, activeOrder: _widgetOrder),
    );
    unawaited(
      _saveSession(phone, updated, _transactions, accessToken, _refreshToken),
    );
    unawaited(_refreshProfile(phone));
  }

  Future<void> _captureInitialReferral() async {
    try {
      final link = await _appLinks.getInitialLink();
      if (link != null) {
        await PendingReferral.capture(link);
        await PendingCashierInvite.capture(link);
        if (_giftToken(link) != null || await PendingFortuneClaim.capture(link)) {
          _handleIncomingLink(link);
        }
      }
    } catch (_) {
      // Link lookup must never block startup or a restored staff session.
    }
  }

  Timer? _snapshotTimer;
  CartProvider? _snapshotCart;
  String? _lastCartRevision;
  Future<void> _snapshotWrite = Future.value();
  void _cartChanged() {
    final cart = _snapshotCart;
    if (cart==null || cart.checkoutRevision==_lastCartRevision) return;
    _lastCartRevision=cart.checkoutRevision;
    _snapshotTimer?.cancel();
    final id=_customer?.id;
    if(id==null || !_api.isAuthenticated || _api.isFamilyChildSession) return;
    final revision=cart.checkoutRevision;
    _snapshotTimer=Timer(Duration(milliseconds:cart.items.isEmpty?0:1200),(){
      _snapshotWrite=_snapshotWrite.then((_) async {
        if(!mounted || _customer?.id!=id || !_api.isAuthenticated || cart.checkoutRevision!=revision) return;
        try {
          await _api._post('/api/customer/cart-snapshot',{'items':cart.items.values.map((x)=> {
            'id':x.id,'quantity':x.quantity,if(x.configuration!=null)'configuration':x.configuration,
            if(x.modifiers.isNotEmpty)'modifiers':x.modifiers,
          }).toList()});
        } catch (_) { /* Checkout must work offline. */ }
      });
    });
  }
  Future<void> _bootstrap() async {
    final cart = context.read<CartProvider>();
    unawaited(cart.restored.then((_) {
      if (!mounted || _snapshotCart!=null) return;
      _snapshotCart=cart;
      _lastCartRevision=cart.checkoutRevision;
      cart.addListener(_cartChanged);
    }));
    final requiredUpdateFuture = widget.appReleaseChecksEnabled
        ? resolveRequiredAppUpdate(_api)
        : Future<RequiredAppUpdate?>.value();
    final prefs = await SharedPreferences.getInstance();
    // Mount the public home while session restoration runs. Account actions
    // still await _startupReady, and saved destinations retain their own gate.
    if (!kIsWeb && mounted &&
        (prefs.getInt('lastMainTab') ?? 0) == 0 &&
        prefs.getString('lastAppScreen') != 'customer-orders' &&
        !_initialOrdersLink && _pendingPushTarget == null &&
        paymentReturnNoticeFromUri(currentClientUri()) == null) {
      setState(() {
        _prefs = prefs;
        _publicShellReady = true;
      });
    }
    await prefs.remove('app_theme_mode');
    await PendingReferral.capture(currentClientUri());
    await PendingCashierInvite.capture(currentClientUri());
    await PendingFortuneClaim.capture(currentClientUri());
    await SessionStore.clearLegacyCustomerData(prefs);
    await AddressRepository.removePersistedGuestAddresses(prefs);
    final hadWebSession =
        kIsWeb && await SessionStore.migrateWebCustomerCache(prefs);
    var phone = kIsWeb ? null : prefs.getString('phone');
    SessionTokens tokens;
    try {
      tokens = await SessionStore.readAndMigrate(prefs);
    } catch (_) {
      // Locked/unavailable device storage is not a logout.
      tokens = const SessionTokens();
      _sessionRecoveryPending = true;
    }
    var accessToken = tokens.accessToken;
    var refreshToken = tokens.refreshToken;
    var cachedCustomer = kIsWeb
        ? null
        : _readCustomer(prefs.getString('customer'));
    var cachedTransactions = kIsWeb
        ? const <BonusTransaction>[]
        : _readTransactions(prefs.getString('transactions'));
    final hasPreviousWebSession =
        hadWebSession || (kIsWeb && accessToken != null);
    var profileHydratedDuringBootstrap = false;
    final savedTab =
        (kIsWeb
            ? _MainShellState._tabForClientUri(currentClientUri())
            : null) ??
        (prefs.getInt('lastMainTab') ?? 0).clamp(0, 4).toInt();
    final initialUri = currentClientUri();
    final paymentReturnNotice = paymentReturnNoticeFromUri(initialUri);
    final restoreOrdersScreen =
        _initialOrdersLink ||
        initialUri.path == '/orders' ||
        (prefs.getString('lastAppScreen') == 'customer-orders' &&
            !kIsWeb &&
            !isProfileBankReturn(initialUri));
    _initialOrdersLink = false;
    final ordersCompleted = prefs.getBool('ordersCompleted') ?? false;

    // Returning customers should not see a guest header flash before their
    // session is verified. Public browsing still opens promptly for guests,
    // and a bounded grace period keeps slow authentication from blocking it.
    if (mounted && kIsWeb && paymentReturnNotice == null) {
      final returningCustomer = hasPreviousWebSession;
      setState(() {
        _prefs = prefs;
        _lastMainTab = savedTab;
        _publicShellReady = !returningCustomer;
      });
      if (returningCustomer) {
        _startupShellTimer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted && _booting) {
            setState(() => _publicShellReady = true);
          }
        });
      }
    }

    _api.setSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      cacheScope: phone,
    );
    if (shouldProbeCustomerSession(
      isWeb: kIsWeb,
      hasCachedIdentity: hasPreviousWebSession,
      hasAccessToken: accessToken != null,
      hasRefreshToken: refreshToken != null,
    )) {
      final previousPhone = phone;
      final previousCustomerPhone = cachedCustomer?.phone;
      if (await _api.restoreSession(force: true)) {
        accessToken = _api.accessToken;
        refreshToken = _api.refreshToken;
        final restoredPhone = _api.sessionPhone;
        final identityChanged =
            restoredPhone != null &&
            ((previousPhone != null &&
                    !_sameSessionPhone(previousPhone, restoredPhone)) ||
                (previousCustomerPhone != null &&
                    !_sameSessionPhone(previousCustomerPhone, restoredPhone)));
        if (identityChanged) {
          cachedCustomer = null;
          cachedTransactions = const [];
          await SessionStore.clearCustomerData(prefs);
          await HomeWidgetSync.clear();
          await OrderLiveStatus.clear(order: _widgetOrder);
        }
        phone = restoredPhone;
        _api.setSession(
          accessToken: accessToken,
          refreshToken: refreshToken,
          cacheScope: phone,
        );
        if (phone != null && accessToken != null) {
          await SessionStore.saveCustomerIdentity(prefs, phone);
          await SessionStore.write(accessToken, refreshToken);
          if (cachedCustomer == null ||
              !_sameSessionPhone(cachedCustomer.phone, phone)) {
            try {
              final restoredProfile = await _api.getProfileWithoutRefresh(
                phone,
              );
              final restoredCustomer = restoredProfile.customer;
              if (restoredProfile.exists &&
                  restoredCustomer != null &&
                  _sameSessionPhone(restoredCustomer.phone, phone)) {
                cachedCustomer = kIsWeb
                    ? restoredCustomer
                    : await _withLatestLoyalty(restoredCustomer);
                cachedTransactions = restoredProfile.transactions;
                await _saveSession(
                  phone,
                  cachedCustomer,
                  cachedTransactions,
                  accessToken,
                  refreshToken,
                );
                profileHydratedDuringBootstrap = true;
              }
            } catch (_) {
              // Never restore another account's cached profile. A verified
              // session can retry hydration on the normal startup refresh.
              if (identityChanged) {
                cachedCustomer = null;
                cachedTransactions = const [];
              }
            }
          }
        }
      } else if (_api.sessionRestoreUnavailable) {
        _sessionRecoveryPending = true;
      } else if (!_api.isAuthenticated) {
        phone = null;
        accessToken = null;
        refreshToken = null;
        cachedCustomer = null;
        cachedTransactions = const [];
        await SessionStore.clearCustomerData(prefs);
        await SessionStore.clear();
      }
    }
    if (accessToken != null && phone != null) {
      await PendingCashierInvite.clear();
    }
    if (paymentReturnNotice != null &&
        prefs.getString('lastAppScreen') == 'checkout' &&
        accessToken != null &&
        !_api.isFamilyChildSession) {
      await reconcileReturnedForteCheckout(api: _api, cart: cart, prefs: prefs);
    }

    await _staffReady;
    _startupShellTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _savedPhone = accessToken == null && !_sessionRecoveryPending
          ? null
          : phone;
      _accessToken = accessToken;
      _refreshToken = refreshToken;
      _customer = accessToken == null ? null : cachedCustomer;
      _loadingSavedCustomer = phone != null && accessToken != null && cachedCustomer == null && !profileHydratedDuringBootstrap;
      _transactions = accessToken == null ? const [] : cachedTransactions;
      if (!_publicShellReady) _lastMainTab = savedTab;
      _restoreOrdersScreen = restoreOrdersScreen || _pendingTrackingId != null;
      _openingSavedOrders =
          kIsWeb &&
          restoreOrdersScreen &&
          phone != null &&
          accessToken != null &&
          currentClientUri() == initialUri;
      _ordersCompleted = ordersCompleted;
      _pendingPaymentReturnNotice = paymentReturnNotice;
      _booting = false;
    });
    if (kIsWeb && profileHydratedDuringBootstrap && _customer != null) {
      unawaited(_completeStartupTier(_customer!));
    }
    if (_openingSavedOrders) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (currentClientUri().path == '/orders') {
          unawaited(_openCustomerOrders(restoring: true));
        }
        setState(() => _openingSavedOrders = false);
      });
    }
    if (!_startupReady.isCompleted) _startupReady.complete();
    unawaited(
      _applyRequiredAppUpdate(
        requiredUpdateFuture,
      ).then((_) => _openGuestLoginOnStartup()),
    );
    if (paymentReturnNotice != null && kIsWeb) {
      publishClientRoute(Uri(path: '/orders'), replace: true);
    }

    if (phone != null && accessToken != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_checkSavedTopup()),
      );
      _api.trackEvent('app_open');
      unawaited(PushNotifications.register(_api));
      if (prefs.getBool(BulkaPermissionGate.completedKey) == true) {
        unawaited(PushNotifications.requestCustomerPermissionAfterSignIn(_api));
      }
      if (!profileHydratedDuringBootstrap) {
        try {
          await _refreshProfile(phone);
        } finally {
          if (mounted && _loadingSavedCustomer) setState(() => _loadingSavedCustomer = false);
        }
      }
      unawaited(_refreshWidgetOrder());
      _startProfileRefresh(phone);
      if (!kIsWeb && _restoreOrdersScreen && _savedPhone != null && _pendingPushTarget == null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_openCustomerOrders(restoring: true)),
        );
      }
    }
    if (_sessionRecoveryPending) _startSessionRecovery();
    if (_pendingPushTarget != null) {
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) unawaited(_openPendingPushTarget());
    }
  }

  Future<void> _checkSavedTopup() async {
    final session = _api.sessionCacheScope;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!mounted ||
        _booting ||
        _checkingSavedTopup ||
        (_accountViewCount[_api] ?? 0) > 0 ||
        currentClientUri().queryParameters.containsKey('topup') ||
        session == null ||
        !_api.isAuthenticated ||
        _api.isFamilyChildSession ||
        _staff.isAuthenticated ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    _checkingSavedTopup = true;
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final pending = _savedAccountTopup(prefs, session);
      if (pending == null || session != _api.sessionCacheScope) return;
      final requestId = pending.requestId;
      final result = requestId != null
          ? await _api.recoverPersonalAccountTopup(requestId)
          : await _api.checkPersonalAccountTopup(pending.operationId!);
      final status = _terminalAccountTopupStatus(result);
      if (!mounted ||
          session != _api.sessionCacheScope ||
          (_accountViewCount[_api] ?? 0) > 0 ||
          _savedAccountTopup(prefs, session) != pending ||
          status == null) {
        return;
      }
      final notice = (session, requestId ?? pending.operationId!, status);
      if (_shownTopupStatus == notice) return;
      final context = _navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      _shownTopupStatus = notice;
      messenger.showSnackBar(
        bulkaSnackBar(content: Text(_accountText(status))),
      );
    } catch (_) {
      // An interrupted lookup leaves the original request available to recover.
    } finally {
      _checkingSavedTopup = false;
    }
  }

  Future<void> _saveMainTab(int tab) async {
    _lastMainTab = tab.clamp(0, 4).toInt();
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setInt('lastMainTab', _lastMainTab);
  }

  Future<void> _refreshRequiredAppUpdate() async {
    await _applyRequiredAppUpdate(resolveRequiredAppUpdate(_api));
  }

  Future<void> _applyRequiredAppUpdate(
    Future<RequiredAppUpdate?> requirementFuture,
  ) async {
    final requirement = await requirementFuture;
    if (!mounted) return;
    final current = _requiredAppUpdate;
    if (current?.targetVersion == requirement?.targetVersion &&
        current?.storeUri == requirement?.storeUri) {
      return;
    }
    setState(() => _requiredAppUpdate = requirement);
  }

  Future<void> _openRequiredUpdateStore() async {
    final requirement = _requiredAppUpdate;
    if (requirement == null) return;
    try {
      final opened = await launchUrl(
        requirement.storeUri,
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    } catch (_) {}
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      bulkaSnackBar(
        content: Text('app_update_store_error'.tr),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BulkaRadii.control),
        ),
      ),
    );
  }

  Future<void> _saveOrdersScope(bool completed) async {
    _ordersCompleted = completed;
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setBool('ordersCompleted', completed);
  }

  Future<void> _openCustomerOrders({
    bool startTracking = false,
    String? initialOrderId,
    bool restoring = false,
  }) async {
    if (_api.isFamilyChildSession) return;
    if (_deliveryResolution.hasPendingDecision) return;
    if (_staff.isCashier || _ordersRouteOpen || _savedPhone == null) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _ordersRouteOpen = true;
    final trackingId = _pendingTrackingId;
    _pendingTrackingId = null;
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    if (restoring) {
      unawaited(prefs.setString('lastAppScreen', 'customer-orders'));
    } else {
      await prefs.setString('lastAppScreen', 'customer-orders');
    }
    final detailKey = _orderDetailKey(_api, _savedPhone);
    final savedDetail = !kIsWeb && restoring && detailKey != null &&
            _pendingPaymentReturnNotice == null
        ? prefs.getString(detailKey)
        : null;
    final paymentReturnNotice = _pendingPaymentReturnNotice;
    _pendingPaymentReturnNotice = null;
    try {
      Widget orders(BuildContext context) => CustomerOrdersScreen(
        api: _api,
        cacheScope: _savedPhone ?? 'session',
        initialCompleted: _ordersCompleted,
        onScopeChanged: (value) => unawaited(_saveOrdersScope(value)),
        paymentReturnNotice: paymentReturnNotice,
        initialTracking: startTracking || (trackingId != null && initialOrderId == null),
        initialOrderId:
            initialOrderId ?? trackingId ??
            (kIsWeb ? _linkedOrderId(currentClientUri()) : savedDetail),
      );
      await _pushClientPage(
        navigator,
        restoring
            ? PageRouteBuilder<void>(
                transitionDuration: Duration.zero,
                pageBuilder: (context, _, __) => orders(context),
              )
            : MaterialPageRoute<void>(
                settings: kIsWeb
                    ? null
                    : const RouteSettings(name: 'customer-orders'),
                builder: orders,
              ),
        Uri(path: '/orders'),
        parent: Uri(path: '/profile'),
        matches: (uri) => uri.path == '/orders',
      );
    } finally {
      _ordersRouteOpen = false;
      _restoreOrdersScreen = false;
      if (!kIsWeb && detailKey != null) await prefs.remove(detailKey);
      await prefs.setString('lastAppScreen', 'main');
      unawaited(_refreshWidgetOrder());
    }
  }

  void _handlePushPayload(Map<String, dynamic> payload) {
    unawaited(_refreshWidgetOrder());
    _pendingPushTarget = resolveNotificationPayload(
      payload,
      fallbackType: _asString(payload['type']),
    );
    if (!_booting) unawaited(_openPendingPushTarget());
  }

  Future<void> _openPendingPushTarget() async {
    if (_api.isFamilyChildSession) {
      _pendingPushTarget = null;
      return;
    }
    final target = _pendingPushTarget;
    if (target == null) return;
    await _staffReady;
    if (!mounted) return;
    if (_staff.isCashier &&
        target.kind != NotificationTargetKind.staffKitchen) {
      _pendingPushTarget = null;
      return;
    }
    final requiresAuth = notificationTargetRequiresCustomerAuth(target.kind);
    if (!identical(_pendingPushTarget, target)) return;
    if (requiresAuth && _savedPhone == null) {
      if (target.kind == NotificationTargetKind.familyInvitation &&
          !_loginRouteOpen &&
          !await _requireAuthentication() &&
          mounted &&
          identical(_pendingPushTarget, target)) {
        _pendingPushTarget = null;
      }
      return;
    }
    _pendingPushTarget = null;
    if (target.kind == NotificationTargetKind.order ||
        target.kind == NotificationTargetKind.orders) {
      await _refreshWidgetOrder();
      if (!mounted || _deliveryResolution.hasPendingDecision) return;
    }
    switch (target.kind) {
      case NotificationTargetKind.order:
        _restoreOrdersScreen = true;
        await _openCustomerOrders(initialOrderId: target.resourceId);
        return;
      case NotificationTargetKind.orders:
        _restoreOrdersScreen = true;
        await _openCustomerOrders();
        return;
      case NotificationTargetKind.cart:
        publishClientRoute(Uri(path: '/cart'));
        return;
      case NotificationTargetKind.catalogLink:
        publishClientRoute(target.uri!);
        return;
      case NotificationTargetKind.promos:
        if(target.resourceId!=null){
          await _navigatorKey.currentState?.push<void>(MaterialPageRoute(
            builder: (_) => PromosScreen(api:_api,initialPromoId:target.resourceId)));
          return;
        }
        publishClientRoute(Uri(path: '/promos'));
        return;
      case NotificationTargetKind.support:
        final navigator = _navigatorKey.currentState;
        if (navigator != null) {
          await navigator.push<void>(
            MaterialPageRoute(
              builder: (_) => OrderSupportScreen(
                api: _api,
                initialRequestId: target.resourceId,
              ),
            ),
          );
        }
        return;
      case NotificationTargetKind.familyInvitation:
        if (_api.isFamilyChildSession) return;
        await _navigatorKey.currentState?.push<void>(
          MaterialPageRoute(
            builder: (_) => FamilyScreen(
              api: _api,
              onRefreshProfile: _refreshProfileAfterMutation,
              invitationTarget: target,
            ),
          ),
        );
        return;
      case NotificationTargetKind.notifications:
        final navigator = _navigatorKey.currentState;
        if (navigator != null) {
          await navigator.push<void>(
            MaterialPageRoute(
              builder: (_) => NotificationsScreen(
                transactions: _transactions,
                phone: _customer?.phone,
                api: _api,
                onRequireAuth: _requireAuthentication,
                onRefreshProfile: _refreshProfileAfterMutation,
                onOpenOrders: (orderId) =>
                    _openCustomerOrders(initialOrderId: orderId),
              ),
            ),
          );
        }
        return;
      case NotificationTargetKind.giftCards:
        await _navigatorKey.currentState?.push<void>(
          MaterialPageRoute(builder: (_) => RewardsScreen(api: _api)),
        );
        return;
      case NotificationTargetKind.staffKitchen:
        await _openStaffPortal(kitchen: true);
        return;
      case NotificationTargetKind.external:
        final uri = target.uri;
        if (uri != null) {
          try {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          } catch (_) {}
        }
        return;
      case NotificationTargetKind.none:
        return;
    }
  }

  Future<void> _refreshWidgetOrder() async {
    if (_api.isFamilyChildSession || _staff.isAuthenticated) return;
    final customer = _customer;
    if (customer == null || !_api.isAuthenticated) {
      return;
    }
    if (_widgetRefreshInFlight) {
      _widgetRefreshQueued = true;
      await _widgetRefreshDone?.future;
      return;
    }
    _widgetRefreshInFlight = true;
    final done = Completer<void>();
    _widgetRefreshDone = done;
    try {
      final orders = await _api.getCustomerOrders();
      if (_customer?.id != customer.id || !_api.isAuthenticated) return;
      _deliveryResolution.updateOrders(orders);
      final activeOrder = orders
          .where((order) => order.paymentStatus == 'paid' && !order.isClosed)
          .firstOrNull;
      if (mounted) {
        setState(() => _widgetOrder = activeOrder);
      } else {
        _widgetOrder = activeOrder;
      }
      await HomeWidgetSync.update(
        customer: _customer ?? customer,
        activeOrder: activeOrder,
      );
      await OrderLiveStatus.sync(activeOrder);
    } catch (_) {
      if (_customer?.id != customer.id || !_api.isAuthenticated) return;
      await HomeWidgetSync.update(
        customer: _customer ?? customer,
        activeOrder: _widgetOrder,
      );
      await OrderLiveStatus.sync(_widgetOrder);
    } finally {
      _widgetRefreshInFlight = false;
      done.complete();
      if (identical(_widgetRefreshDone, done)) _widgetRefreshDone = null;
      if (_widgetRefreshQueued && mounted) {
        _widgetRefreshQueued = false;
        unawaited(_refreshWidgetOrder());
      }
    }
  }

  Future<void> _refreshProfile(String phone) async {
    while (_profileRefreshTask != null) {
      final activeTask = _profileRefreshTask!;
      if (_sameSessionPhone(_profileRefreshPhone, phone)) {
        _profileRefreshQueued = true;
        await activeTask;
        return;
      }
      await activeTask;
      if (identical(_profileRefreshTask, activeTask)) {
        _profileRefreshTask = null;
        _profileRefreshPhone = null;
      }
    }
    if (!_sameSessionPhone(_savedPhone, phone)) return;
    if (_api.accessToken == null) return;

    late final Future<void> refreshTask;
    refreshTask = _runProfileRefreshLoop(phone);
    _profileRefreshTask = refreshTask;
    _profileRefreshPhone = phone;
    try {
      await refreshTask;
    } finally {
      if (identical(_profileRefreshTask, refreshTask)) {
        _profileRefreshTask = null;
        _profileRefreshPhone = null;
      }
    }
  }

  Future<void> _runProfileRefreshLoop(String phone) async {
    do {
      _profileRefreshQueued = false;
      await _refreshProfileOnce(phone);
    } while (_profileRefreshQueued &&
        mounted &&
        _sameSessionPhone(_savedPhone, phone) &&
        _api.accessToken != null);
  }

  Future<void> _refreshProfileOnce(String phone) async {
    if (_sessionRecoveryPending) {
      await _resumeSessionRecovery();
      return;
    }
    if (!_sameSessionPhone(_savedPhone, phone)) return;
    final requestAccessToken = _api.accessToken;
    if (requestAccessToken == null) return;
    final requestMutationRevision = _profileMutationRevision;
    unawaited(_api.autoSyncWalking());
    try {
      final profile = await _api.getProfile(phone);
      if (!mounted) return;
      if (_api.accessToken != requestAccessToken ||
          !_sameSessionPhone(_savedPhone, phone)) {
        return;
      }
      if (!profile.exists || profile.customer == null) return;
      if (!_sameSessionPhone(profile.customer!.phone, phone)) return;
      final customer = await _withLatestLoyalty(profile.customer!);
      if (_api.accessToken != requestAccessToken ||
          !_sameSessionPhone(_savedPhone, phone)) {
        return;
      }
      if (requestMutationRevision != _profileMutationRevision) {
        _profileRefreshQueued = true;
        return;
      }
      final changed = await _saveSession(
        phone,
        customer,
        profile.transactions,
        requestAccessToken,
        _refreshToken,
      );
      if (requestMutationRevision != _profileMutationRevision) {
        _profileRefreshQueued = true;
        return;
      }
      if (!changed || !mounted) return;
      setState(() {
        _customer = customer;
        _transactions = profile.transactions;
      });
      unawaited(
        HomeWidgetSync.update(customer: customer, activeOrder: _widgetOrder),
      );
    } catch (_) {
      // Only a rejected refresh invokes the logout callback. A failed or
      // delayed profile request must not invalidate the current session.
    }
  }

  Future<void> _resumeSessionRecovery() => _sessionRecoveryTask ??=
      _recoverSavedSession().whenComplete(() => _sessionRecoveryTask = null);

  void _startSessionRecovery() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_resumeSessionRecovery());
    });
  }

  Future<void> _recoverSavedSession() async {
    final revision = _api._sessionRevision;
    try {
      if (!kIsWeb && _api.refreshToken == null) {
        final prefs = _prefs ?? await SharedPreferences.getInstance();
        final tokens = await SessionStore.readAndMigrate(prefs);
        if (revision != _api._sessionRevision) return;
        _api.setSession(
          accessToken: tokens.accessToken,
          refreshToken: tokens.refreshToken,
          cacheScope: _savedPhone,
        );
      }
      if (!await _api.restoreSession(force: true)) {
        if (!_api.sessionRestoreUnavailable) await _forceLocalLogout();
        return;
      }
      final phone = _api.sessionPhone;
      final access = _api.accessToken;
      if (phone == null || access == null || !mounted) return;
      _sessionRecoveryPending = false;
      await _adoptRefreshedWebIdentity(access, _api.refreshToken, phone);
    } catch (_) {
      // Retry on resume or the next profile tick without deleting credentials.
    }
  }

  Future<void> _refreshProfileAfterMutation() async {
    if (_sessionRecoveryPending) {
      await _resumeSessionRecovery();
      return;
    }
    final phone = _savedPhone;
    if (phone == null) return;
    _profileMutationRevision++;
    await _refreshProfile(phone);
  }

  Future<void> _applySavedAvatar({
    required String customerId,
    required String phone,
    required String avatarKey,
    required String? avatarUrl,
  }) async {
    final customer = _customer;
    final accessToken = _api.accessToken;
    final apiSessionPhone = _api.sessionPhone;
    if (customer == null ||
        accessToken == null ||
        !matchesCurrentAvatarSave(
          currentCustomer: customer,
          savedPhone: _savedPhone,
          apiSessionPhone: apiSessionPhone,
          customerId: customerId,
          phone: phone,
        )) {
      return;
    }

    _profileMutationRevision++;
    final updated = customer.copyWith(
      avatarKey: avatarKey,
      avatarUrl: avatarUrl,
      clearAvatarUrl: avatarKey != 'custom',
    );
    if (mounted) setState(() => _customer = updated);
    unawaited(
      HomeWidgetSync.update(customer: updated, activeOrder: _widgetOrder),
    );
    try {
      await _saveSession(
        phone,
        updated,
        _transactions,
        accessToken,
        _refreshToken,
      );
    } catch (_) {
      // The server update is already authoritative. A background profile read
      // repairs the local cache if storage was temporarily unavailable.
    }
    unawaited(_refreshProfile(phone));
  }

  void _startProfileRefresh(String phone) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_refreshProfile(phone));
      unawaited(_refreshWidgetOrder());
      // Retry late APNs tokens and temporary registration/network failures
      // while the authenticated app stays open, without asking permission.
      if (!kIsWeb) unawaited(PushNotifications.register(_api));
    });
  }

  bool _isCurrentAuthentication(
    int revision, {
    String? phone,
    String? accessToken,
  }) =>
      mounted &&
      revision == _authenticationRevision &&
      !_staff.isAuthenticated &&
      (phone == null || _sameSessionPhone(_api.sessionPhone, phone)) &&
      (accessToken == null || _api.accessToken == accessToken);

  Future<String?> _acceptAuthenticatedProfile(
    String phone,
    ProfileResponse profile, {
    required int authenticationRevision,
    String fallbackKey = 'error_login',
  }) async {
    if (!_isCurrentAuthentication(authenticationRevision)) {
      return 'error_session_changed'.tr;
    }
    if (!profile.exists || profile.customer == null) return fallbackKey.tr;
    final token = profile.accessToken;
    final refreshToken = profile.refreshToken;
    if (token == null || (!kIsWeb && refreshToken == null)) {
      return 'error_session_missing'.tr;
    }
    final sessionRevision = _api._sessionRevision;
    bool canInstall() =>
        _isCurrentAuthentication(authenticationRevision) &&
        sessionRevision == _api._sessionRevision;
    await PendingReferral.set('');
    if (!canInstall()) return 'error_session_changed'.tr;
    await PendingCashierInvite.clear();
    if (!canInstall()) return 'error_session_changed'.tr;
    _api.setSession(
      accessToken: token,
      refreshToken: refreshToken,
      cacheScope: phone,
    );
    bool current() => _isCurrentAuthentication(
      authenticationRevision,
      phone: phone,
      accessToken: token,
    );
    final customer = await _withLatestLoyalty(profile.customer!);
    if (!current()) return 'error_session_changed'.tr;
    await _saveSession(
      phone,
      customer,
      profile.transactions,
      token,
      refreshToken,
      isCurrent: current,
    );
    if (!current()) return 'error_session_changed'.tr;
    setState(() {
      _accessToken = token;
      _refreshToken = refreshToken;
      _savedPhone = phone;
      _customer = customer;
      _transactions = profile.transactions;
    });
    if (customer.isFamilyChild) {
      _widgetOrder = null;
      await HomeWidgetSync.clear();
      if (!current()) return 'error_session_changed'.tr;
      await OrderLiveStatus.sync(null);
      if (!current()) return 'error_session_changed'.tr;
    }
    _startProfileRefresh(phone);
    unawaited(PushNotifications.register(_api));
    unawaited(PushNotifications.requestCustomerPermissionAfterSignIn(_api));
    unawaited(_refreshWidgetOrder());
    return null;
  }

  Future<String?> _loginWithPassword(String phone, String password) async {
    final revision = ++_authenticationRevision;
    _registrationToken = null;
    try {
      final profile = await _api.loginWithPassword(
        phone: phone,
        password: password,
      );
      return await _acceptAuthenticatedProfile(
        phone,
        profile,
        authenticationRevision: revision,
      );
    } catch (error) {
      return _userError(error, 'error_login');
    }
  }

  Future<String?> _loginFamilyChild(String login, String password) async {
    final revision = ++_authenticationRevision;
    _registrationToken = null;
    try {
      final profile = await _api.loginFamilyChild(
        login: login,
        password: password,
      );
      if (profile.customer?.isFamilyChild != true) return 'error_login'.tr;
      return await _acceptAuthenticatedProfile(
        profile.customer!.phone,
        profile,
        authenticationRevision: revision,
      );
    } catch (error) {
      return _familyError(error);
    }
  }

  Future<OtpRequestResult> _startPasswordRegistration(
    String phone,
    String? password,
    String token,
  ) async {
    final revision = ++_authenticationRevision;
    _registrationToken = null;
    try {
      final result = await _api.startPasswordRegistration(
        phone: phone,
        password: password,
        token: token,
      );
      return _isCurrentAuthentication(revision)
          ? result
          : OtpRequestResult(error: 'error_session_changed'.tr);
    } catch (error) {
      return OtpRequestResult(error: _userError(error, 'error_register'));
    }
  }

  Future<String?> _verifyPasswordRegistration(String phone, String code) async {
    final revision = ++_authenticationRevision;
    try {
      final profile = await _api.verifyOtp(phone: phone, code: code);
      if (!_isCurrentAuthentication(revision)) {
        return 'error_session_changed'.tr;
      }
      if (profile.exists || profile.registrationToken == null) {
        return 'auth_account_exists'.tr;
      }
      _registrationToken = profile.registrationToken;
      return null;
    } catch (error) {
      return _userError(error, 'error_verify_code');
    }
  }

  Future<String?> _setRegistrationPassword(String password) async {
    final phoneProof = _registrationToken;
    if (phoneProof == null) return 'error_otp_inactive'.tr;
    final revision = ++_authenticationRevision;
    try {
      final token = await _api.setRegistrationPassword(
        password: password,
        phoneProof: phoneProof,
      );
      if (!_isCurrentAuthentication(revision))
        return 'error_session_changed'.tr;
      _registrationToken = token;
      return null;
    } catch (error) {
      return _userError(error, 'error_register');
    }
  }

  Future<OtpRequestResult> _startPasswordReset(
    String phone,
    String token,
  ) async {
    final revision = ++_authenticationRevision;
    _registrationToken = null;
    try {
      final result = await _api.startPasswordReset(phone: phone, token: token);
      return _isCurrentAuthentication(revision)
          ? result
          : OtpRequestResult(error: 'error_session_changed'.tr);
    } catch (error) {
      if (error is ApiException &&
          error.statusCode == 429 &&
          error.code == 'PASSWORD_RESET_RATE_LIMITED') {
        return OtpRequestResult(
          error: 'auth_recovery_limit'.tr,
          errorCode: error.code,
          retryAfterSeconds: error.retryAfterSeconds ?? 0,
        );
      }
      return OtpRequestResult(error: _userError(error, 'error_recovery_link'));
    }
  }

  Future<String?> _completePasswordReset(
    String phone,
    String code,
    String password,
  ) async {
    final revision = ++_authenticationRevision;
    _registrationToken = null;
    try {
      final profile = await _api.completePasswordReset(
        phone: phone,
        code: code,
        password: password,
      );
      return await _acceptAuthenticatedProfile(
        phone,
        profile,
        authenticationRevision: revision,
      );
    } catch (error) {
      return _userError(error, 'error_password_reset');
    }
  }

  Future<String?> _registerCustomer({
    required ValueChanged<int> onAward,
    required String phone,
    required String name,
    String? surname,
    String? gender,
    String? birthdate,
    String? email,
    String? cashierInviteToken,
  }) async {
    final revision = ++_authenticationRevision;
    try {
      final profile = await _api.registerCustomer(
        phone: phone,
        name: name,
        surname: surname,
        gender: gender,
        birthdate: birthdate,
        email: email,
        cashierInviteToken: cashierInviteToken,
        registrationToken: _registrationToken ?? '',
      );
      if (!_isCurrentAuthentication(revision)) {
        return 'error_session_changed'.tr;
      }
      _registrationToken = null;
      onAward(profile.welcomeAward);
      return await _acceptAuthenticatedProfile(
        phone,
        profile,
        authenticationRevision: revision,
        fallbackKey: 'error_register',
      );
    } catch (error) {
      return _userError(error, 'error_register');
    }
  }

  Future<bool> _saveSession(
    String phone,
    Customer customer,
    List<BonusTransaction> transactions,
    String accessToken,
    String? refreshToken, {
    bool Function()? isCurrent,
  }) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    bool current() =>
        (isCurrent?.call() ?? true) &&
        _api.accessToken == accessToken &&
        _sameSessionPhone(_api.sessionPhone, phone);
    if (!current()) {
      return false;
    }
    final customerJson = jsonEncode(customer.toJson());
    final transactionsJson = jsonEncode(
      transactions.map((tx) => tx.toJson()).toList(),
    );
    final profileChanged = kIsWeb
        ? jsonEncode(_customer?.toJson()) != customerJson ||
              jsonEncode(_transactions.map((tx) => tx.toJson()).toList()) !=
                  transactionsJson
        : prefs.getString('customer') != customerJson ||
              prefs.getString('transactions') != transactionsJson;

    await SessionStore.saveCustomerIdentity(prefs, phone);
    if (!current()) return false;
    await SessionStore.write(accessToken, refreshToken);
    if (!current()) return false;
    if (kIsWeb) {
      SessionStore.rememberPalette(accessToken, customer);
      return profileChanged;
    }
    if (prefs.getString('customer') != customerJson) {
      await prefs.setString('customer', customerJson);
    }
    if (!current()) return false;
    if (prefs.getString('transactions') != transactionsJson) {
      await prefs.setString('transactions', transactionsJson);
    }
    return profileChanged;
  }

  Future<void> _completeStartupTier(Customer initial) async {
    final token = _api.accessToken;
    final revision = _profileMutationRevision;
    try {
      final updated = await _withLatestLoyalty(initial);
      if (!mounted ||
          identical(updated, initial) ||
          !identical(_customer, initial) ||
          token != _api.accessToken ||
          revision != _profileMutationRevision)
        return;
      if (token != null) SessionStore.rememberPalette(token, updated);
      setState(() => _customer = updated);
    } on ApiException catch (error) {
      if (error.code != 'SESSION_IDENTITY_CHANGED') rethrow;
    }
  }

  Future<Customer> _withLatestLoyalty(Customer customer) async {
    if (customer.isFamilyChild) return customer;
    if (customer.tier != null && customer.tier!.allTiers.isNotEmpty) {
      return customer;
    }
    try {
      final tier = await _api.getCustomerLoyalty();
      return tier == null ? customer : customer.copyWith(tier: tier);
    } catch (error) {
      if (error is ApiException && error.code == 'SESSION_IDENTITY_CHANGED') {
        rethrow;
      }
      return customer;
    }
  }

  Future<void> _logout() async {
    _pendingTrackingId = null;
    _refreshTimer?.cancel();
    final pushUnregistered = await PushNotifications.unregister(
      _api,
      customerIdentity: _savedPhone,
    );
    if (!pushUnregistered) {
      if (!_api.isAuthenticated) {
        await _clearSession();
        return;
      }
      throw ApiException(
        'logout_failed_retry'.tr,
        code: 'LOGOUT_RETRY_REQUIRED',
      );
    }
    try {
      await _api.logoutSession(requireServerConfirmation: true);
    } catch (_) {
      if (!_api.isAuthenticated) {
        await _clearSession();
        return;
      }
      throw ApiException(
        'logout_failed_retry'.tr,
        code: 'LOGOUT_RETRY_REQUIRED',
      );
    }
    await _clearSession();
  }

  Future<void> _forceLocalLogout() async {
    _refreshTimer?.cancel();
    if (!_api.isFamilyChildSession) {
      await PushNotifications.deferCustomerUnregister(
        _api,
        customerIdentity: _savedPhone,
        invalidateInstallationToken: true,
      );
    }
    await _clearSession();
  }

  bool get _canOpenGuestLogin =>
      mounted &&
      _requiredAppUpdate == null &&
      !_sessionRecoveryPending &&
      _savedPhone == null &&
      !_api.isAuthenticated &&
      !_staffDesktopMode &&
      !_restoringStaff &&
      !_staff.isAuthenticated &&
      !_loginRouteOpen &&
      _pendingPushTarget == null &&
      _pendingPaymentReturnNotice == null &&
      _navigatorKey.currentState?.canPop() == false;

  Future<void> _openGuestLoginOnStartup() async {
    if (!kIsWeb) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    var uri = clientRouteNotifier.value;
    // The guest profile has its own explicit sign-in button.
    if (kIsWeb && uri.path == '/profile' && !uri.hasFragment) return;
    if (kIsWeb) {
      if (uri.hasQuery ||
          (uri.hasFragment && uri.fragment != 'authentication') ||
          !const {
            '',
            '/',
            '/catalog',
            '/profile',
            '/cart',
            '/locations',
          }.contains(uri.path)) {
        return;
      }
      if (uri.hasFragment && _navigatorKey.currentState?.canPop() == false) {
        uri = uri.removeFragment();
        publishClientRoute(uri, replace: true);
        uri = clientRouteNotifier.value;
      }
    }
    if (!_canOpenGuestLogin) return;
    if (kIsWeb && !_staffSessionChecked) {
      // An admin signed in through the portal can have a valid cookie without
      // the storefront's local hint. Verify it before automatically asking for login.
      _staffSessionChecked = true;
      await _staff.restore();
      if (!_canOpenGuestLogin || clientRouteNotifier.value != uri) return;
    }
    await _requireAuthentication(automaticGuestLogin: true);
  }

  Future<bool> _requireAuthentication({
    bool staffOnly = false,
    bool automaticGuestLogin = false,
  }) async {
    if (!staffOnly && _api.isFamilyChildSession) return false;
    if (_booting) await _startupReady.future;
    if (!mounted) return false;
    if (_savedPhone != null && _customer == null && _api.isAuthenticated) {
      await _refreshProfile(_savedPhone!);
      if (!mounted) return false;
    }
    if (_staff.isCashier) return false;
    if (!staffOnly &&
        _savedPhone != null &&
        _customer != null &&
        _api.isAuthenticated) {
      return _adoptGuestDeliveryAddresses();
    }
    if (_loginRouteOpen) return false;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return false;
    _loginRouteOpen = true;
    _authenticationRevision++;
    _registrationToken = null;
    var staffAuthenticated = false;
    final clientUri = clientRouteNotifier.value;
    final cashierRegistration =
        !staffOnly &&
        _savedPhone == null &&
        clientUri.path == '/cashier-register' &&
        clientUri.queryParametersAll['cashier']?.length == 1 &&
        PendingCashierInvite.validToken(clientUri.queryParameters['cashier']) !=
            null;
    final startRegistration =
        cashierRegistration ||
        (!staffOnly &&
            _savedPhone == null &&
            !_api.isAuthenticated &&
            !_staff.isAuthenticated &&
            isRegistrationClientUri(clientUri));

    var welcomeAward = 0;
    late final MaterialPageRoute<bool> authenticationRoute;
    Future<void> finishAuthentication(
      int revision, {
      bool created = false,
    }) async {
      bool current() =>
          _isCurrentAuthentication(revision) &&
          _loginRouteOpen &&
          authenticationRoute.isCurrent &&
          navigator.mounted &&
          navigator.canPop();
      if (!current()) return;
      final show = !_api.isFamilyChildSession;
      if (show) {
        void reveal() {
            if (!current()) return;
            // Preserve pending checkout, invite and deep-link flows.
            if (kIsWeb && (automaticGuestLogin ||
                startRegistration ||
                created ||
                const {'', '/', '/profile'}.contains(clientUri.path))) {
              publishClientRoute(Uri(path: '/profile'), replace: true);
            }
            navigator.pop(true);
        }
        final customer = _customer;
        if (created && welcomeAward == 3000 && customer != null) {
          FocusManager.instance.primaryFocus?.unfocus();
          await navigator.push<void>(MaterialPageRoute<void>(
            builder: (_) => WelcomeAward(balance: customer.personalBonusBalance ?? customer.balance),
          ));
          reveal();
        } else {
          await _showLoginResult(navigator, created: created, reveal: reveal);
        }
      } else {
        await WidgetsBinding.instance.endOfFrame;
        if (current()) navigator.pop(true);
      }
    }

    try {
      authenticationRoute = _BulkaLoginRoute(
        reduceMotion: BulkaMotion.reduced(navigator.context),
        settings: startRegistration || (kIsWeb && automaticGuestLogin)
            ? null
            : const RouteSettings(name: 'authentication'),
        builder: (routeContext) => LoginScreen(
          startRegistration: startRegistration,
          onChildLogin: (login, password) async {
            final operation = _loginFamilyChild(login, password);
            final revision = _authenticationRevision;
            final result = await operation;
            if (result == null) await finishAuthentication(revision);
            return result;
          },
          onClose: () {
            _authenticationRevision++;
            _registrationToken = null;
            Navigator.of(routeContext).pop(false);
          },
          onAdminLogin: _staff.signIn,
          onOpenAdminPortal: (_) async {
            staffAuthenticated = _staff.isAuthenticated;
            if (routeContext.mounted) Navigator.of(routeContext).pop(false);
          },
          onLogin: (phone, password) async {
            final operation = _loginWithPassword(phone, password);
            final revision = _authenticationRevision;
            final result = await operation;
            if (result == null) await finishAuthentication(revision);
            return result;
          },
          onStartRegistration: _startPasswordRegistration,
          onStartPhoneAuthentication: (phone, token) =>
              _startPasswordRegistration(phone, null, token),
          onSetRegistrationPassword: _setRegistrationPassword,
          onVerifyRegistration: _verifyPasswordRegistration,
          onLookupCashierInvite: _api.getCashierInvite,
          onStartPasswordReset: _startPasswordReset,
          onResetPassword: (phone, code, password) async {
            final operation = _completePasswordReset(phone, code, password);
            final revision = _authenticationRevision;
            final result = await operation;
            if (result == null) await finishAuthentication(revision);
            return result;
          },
          onRegister:
              ({
                required phone,
                required name,
                surname,
                gender,
                birthdate,
                email,
                cashierInviteToken,
              }) async {
                final operation = _registerCustomer(
                  onAward: (amount) => welcomeAward = amount,
                  phone: phone,
                  name: name,
                  surname: surname,
                  gender: gender,
                  birthdate: birthdate,
                  email: email,
                  cashierInviteToken: cashierInviteToken,
                );
                final revision = _authenticationRevision;
                final result = await operation;
                if (result == null)
                  await finishAuthentication(revision, created: true);
                return result;
              },
        ),
      );
      if (kIsWeb && automaticGuestLogin) {
        _automaticGuestLoginRoute = authenticationRoute;
      }
      final authenticated = await navigator.push<bool>(authenticationRoute);
      if (staffAuthenticated && mounted) {
        navigator.popUntil((route) => route.isFirst);
        if (_staff.isCashier) {
          setState(() => _cashierKitchenRequest++);
        } else {
          unawaited(_openStaffPortal());
        }
        return false; // A staff login never authorizes customer checkout.
      }
      final succeeded =
          authenticated == true &&
          _savedPhone != null &&
          _customer != null &&
          _api.isAuthenticated;
      if (_api.isFamilyChildSession) {
        if (mounted) navigator.popUntil((route) => route.isFirst);
        return false;
      }
      if (succeeded && !await _adoptGuestDeliveryAddresses()) return false;
      if (succeeded && _pendingPushTarget != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_openPendingPushTarget());
        });
      }
      return succeeded;
    } finally {
      _authenticationRevision++;
      _registrationToken = null;
      _loginRouteOpen = false;
      if (_waitingGift != null && _customer != null && _api.isAuthenticated) {
        unawaited(_resumeGift());
      }
      _automaticGuestLoginRoute = null;
    }
  }

  Future<bool> _adoptGuestDeliveryAddresses() async {
    final count = AddressRepository.guestDraftCount(_api);
    if (count == 0) return true;
    final context = _navigatorKey.currentContext;
    if (context == null) return false;
    final save = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => BulkaActionDialog(
        title: Text('guest_address_save_title'.tr),
        content: Text('guest_address_save_body'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('guest_address_discard'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('guest_address_save_action'.tr),
          ),
        ],
      ),
    );
    if (save != true) {
      AddressRepository.discardGuestDrafts(_api);
      return true;
    }
    try {
      await AddressRepository.adoptGuestDrafts(_api);
      return true;
    } catch (error) {
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(localizeErrorMessage(error))),
        );
      }
      return false;
    }
  }

  String? _waitingGift;
  String? _lastGift;
  final _giftClock = Stopwatch();

  String? _giftToken(Uri uri) {
    if (kIsWeb || uri.scheme != 'bulka' || uri.host != 'profile' ||
        uri.path.isNotEmpty || uri.queryParameters['section'] != 'gifts') return null;
    final token = uri.queryParameters['gift'];
    return token != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(token) ? token : null;
  }

  Future<void> _resumeGift() async {
    await _startupReady.future;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _waitingGift == null || _loginRouteOpen) return;
    if (_staff.isAuthenticated || _api.isFamilyChildSession) {
      _waitingGift = null;
      return;
    }
    if (_customer == null || !_api.isAuthenticated) {
      await _requireAuthentication();
      return;
    }
    _restoreOrdersScreen = false;
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    applyExternalClientRoute(Uri(path: '/profile'));
    setState(() => _lastMainTab = 4);
    unawaited(_saveMainTab(4));
    _incomingGift.value = _waitingGift;
    _waitingGift = null;
  }

  void _handleIncomingLink(Uri uri) async {
    final gift = _giftToken(uri);
    if (gift != null) {
      if (_lastGift == gift && _giftClock.elapsedMilliseconds < 2000) return;
      _lastGift = gift;
      _giftClock..reset()..start();
      _waitingGift = gift;
      unawaited(_resumeGift());
      return;
    }
    if (PendingFortuneClaim.tokenFromUri(uri) != null) {
      await PendingFortuneClaim.capture(uri);
      if (!mounted) return;
    }
    if (_api.accessToken == null) {
      unawaited(PendingReferral.capture(uri));
      unawaited(PendingCashierInvite.capture(uri));
    }
    if (_staff.isCashier) {
      if (uri.path == '/admin/kitchen' || uri.host == 'kitchen') {
        unawaited(_openStaffPortal(kitchen: true));
      }
      return;
    }
    final isBonus = uri.scheme == 'bulka' && uri.host == 'bonus';
    if (isBonus) {
      _restoreOrdersScreen = false;
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      if (mounted) {
        setState(() => _lastMainTab = 0);
      } else {
        _lastMainTab = 0;
      }
      unawaited(_saveMainTab(0));
      return;
    }
    final isOrders =
        uri.path == '/orders' ||
        (uri.scheme == 'bulka' && uri.host == 'orders');
    if (isOrders) {
      if (!kIsWeb && !_ordersRouteOpen) {
        _pendingTrackingId = uri.queryParameters['track'] == '1'
            ? _linkedOrderId(uri.replace(path: '/orders')) : null;
      }
      _pendingPaymentReturnNotice = paymentReturnNoticeFromUri(uri);
      _restoreOrdersScreen = true;
      if (_savedPhone != null) unawaited(_openCustomerOrders());
      return;
    }

    final clientUri = uri.scheme == 'bulka'
        ? Uri(
            pathSegments: ['', uri.host, ...uri.pathSegments],
            queryParameters: uri.queryParametersAll.isEmpty
                ? null
                : uri.queryParametersAll,
            fragment: uri.fragment.isEmpty ? null : uri.fragment,
          )
        : normalizedClientUri(uri);
    final segments = clientUri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (segments.isEmpty) return;
    final tab = switch (segments.first) {
      'catalog' || 'p' => 1,
      'cart' => 2,
      'locations' => 3,
      'promos' => 0,
      'profile' || 'cashier-register' => 4,
      _ => null,
    };
    if (tab == null) return;

    _restoreOrdersScreen = false;
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    applyExternalClientRoute(clientUri);
    if (mounted) {
      setState(() => _lastMainTab = tab);
    } else {
      _lastMainTab = tab;
    }
    unawaited(_saveMainTab(tab));
  }

  Future<void> _adoptRefreshedWebIdentity(
    String accessToken,
    String? refreshToken,
    String sessionPhone,
  ) async {
    _authenticationRevision++;
    _deliveryResolution.clear();
    final previousOrder = _widgetOrder;
    _refreshTimer?.cancel();
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _savedPhone = sessionPhone;
    _customer = null;
    _transactions = const [];
    _widgetOrder = null;
    _api.setSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      cacheScope: sessionPhone,
    );
    if (mounted) {
      setState(() {});
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }

    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await SessionStore.clearCustomerData(prefs);
    await SessionStore.saveCustomerIdentity(prefs, sessionPhone);
    await SessionStore.write(accessToken, refreshToken);
    await HomeWidgetSync.clear();
    await OrderLiveStatus.clear(order: previousOrder);

    try {
      final profile = await _api.getProfileWithoutRefresh(sessionPhone);
      final customer = profile.customer;
      if (!profile.exists ||
          customer == null ||
          !_sameSessionPhone(customer.phone, sessionPhone)) {
        throw ApiException(
          'error_session_missing'.tr,
          code: 'SESSION_IDENTITY_MISMATCH',
        );
      }
      if (_api.accessToken != accessToken ||
          !_sameSessionPhone(_api.sessionPhone, sessionPhone)) {
        return;
      }
      await _saveSession(
        sessionPhone,
        customer,
        profile.transactions,
        accessToken,
        refreshToken,
      );
      if (_api.accessToken != accessToken ||
          !_sameSessionPhone(_api.sessionPhone, sessionPhone) ||
          !mounted) {
        return;
      }
      setState(() {
        _customer = customer;
        _transactions = profile.transactions;
      });
      _startProfileRefresh(sessionPhone);
      unawaited(
        HomeWidgetSync.update(customer: customer, activeOrder: _widgetOrder),
      );
      unawaited(_refreshWidgetOrder());
    } catch (_) {
      if (_api.accessToken == accessToken &&
          _sameSessionPhone(_api.sessionPhone, sessionPhone)) {
        _startProfileRefresh(sessionPhone);
      }
    }
  }

  Future<void> _handleSessionChanged(
    String? accessToken,
    String? refreshToken,
  ) async {
    if (accessToken == null || (!kIsWeb && refreshToken == null)) {
      await _forceLocalLogout();
      return;
    }
    final verifiedPhone = _api.sessionPhone;
    if (kIsWeb && verifiedPhone == null) {
      await _forceLocalLogout();
      return;
    }
    if (kIsWeb &&
        !_booting &&
        verifiedPhone != null &&
        _savedPhone != null &&
        !_sameSessionPhone(_savedPhone, verifiedPhone)) {
      await _adoptRefreshedWebIdentity(
        accessToken,
        refreshToken,
        verifiedPhone,
      );
      return;
    }
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    if (verifiedPhone != null) {
      _api.setSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        cacheScope: verifiedPhone,
      );
    }
    await SessionStore.write(accessToken, refreshToken);
    final current = _customer;
    if (current != null && verifiedPhone != null && _sameSessionPhone(current.phone, verifiedPhone)) {
      SessionStore.rememberPalette(accessToken, current);
    }
  }

  Future<void> _clearSession() async {
    _authenticationRevision++;
    _registrationToken = null;
    _deliveryResolution.clear();
    _sessionRecoveryPending = false;
    _refreshTimer?.cancel();
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await SessionStore.clearCustomerData(prefs);
    AddressRepository.discardGuestDrafts(_api);
    await Future.wait([
      prefs.remove('lastAppScreen'),
      prefs.remove('lastMainTab'),
    ]);
    await SessionStore.clear();
    await PendingCashierInvite.clear();
    await HomeWidgetSync.clear();
    await OrderLiveStatus.clear(order: _widgetOrder);
    _api.setSession();
    if (!mounted) return;
    setState(() {
      _savedPhone = null;
      _accessToken = null;
      _refreshToken = null;
      _registrationToken = null;
      _customer = null;
      _widgetOrder = null;
      _transactions = const [];
      _lastMainTab = 0;
      _restoreOrdersScreen = false;
    });
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLanguageNotifier,
      builder: (context, lang, child) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          navigatorObservers: [_deliveryResolution],
          debugShowCheckedModeBanner: false,
          title: 'Bulka',
          locale: Locale(lang),
          supportedLocales: const [Locale('ru'), Locale('kk')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => StaffDesktopScope(
            enabled: _staffDesktopMode,
            child: BulkaDesktopPhoneViewport(
              staffDesktopMode: _staffDesktopMode,
              child: BulkaInputDismissal(
                child: _AppLockGate(
                  avatarKey: _customer?.avatarKey,
                  avatarUrl: _customer?.avatarUrl,
                  login: _openGuestLoginOnStartup,
                  identity: _staff.isAuthenticated || _api.isFamilyChildSession
                      ? null
                      : _savedPhone,
                  logout: _logout,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          theme: buildBulkaTheme(),
          themeMode: ThemeMode.light,
          home: kIsWeb
              ? _WebStartupGuard(
                  waiting: _booting,
                  child: BulkaAppStage(child: _buildHome()),
                )
              : BulkaAppStage(child: _buildHome()),
        );
      },
    );
  }

  Widget _buildHome() {
    if (kIsWeb &&
        (_openingSavedOrders || _booting) &&
        currentClientUri().path == '/orders') {
      return Builder(builder:(context)=>_linkedPageFrame(
        context, 'orders',
        onBack: () => navigateCurrentWindow(Uri(path: '/profile')),
      ));
    }
    if (!kIsWeb && _booting && !_publicShellReady) {
      return SplashScreen(
        key: const ValueKey('app-stage-boot'),
        text: 'splash_loading'.tr,
      );
    }
    final requiredUpdate = _requiredAppUpdate;
    if (requiredUpdate != null) {
      return RequiredAppUpdateScreen(
        key: const ValueKey('app-stage-required-update'),
        requirement: requiredUpdate,
        onUpdate: () => unawaited(_openRequiredUpdateStore()),
      );
    }
    if (_staff.isCashier) {
      return CashierWorkspace(
        key: ValueKey(
          'cashier:${_staff.user?['id'] ?? _staff.user?['username']}:${_staff.user?['branchIds']}',
        ),
        api: _staff.api,
        user: _staff.user!,
        onLogout: _logoutStaff,
        kitchenRequest: _cashierKitchenRequest,
        nativePushEnabled: widget.nativeCashierPushEnabled,
      );
    }
    if (kIsWeb &&
        !_staff.isAuthenticated &&
        (_restoringStaff ||
            (_staff.hasPreviousWebSession && _staff.error != null))) {
      return StaffSessionRestorationScreen(
        key: const ValueKey('app-stage-staff-restoration'),
        loading: _restoringStaff,
        error: _staff.error,
        onRetry: _restoreStaffSessionIfRelevant,
      );
    }
    if (_staffDesktopMode) {
      if (_restoringStaff) {
        return const Scaffold(body: Center(child: BulkaLoading()));
      }
      return StaffDesktopLogin(
        key: const ValueKey('app-stage-staff-desktop-login'),
        session: _staff,
        onLogout: _logoutStaff,
      );
    }
    final customer = _booting ? null : _customer;
    if (_api.isFamilyChildSession || customer?.isFamilyChild == true) {
      if (customer?.isFamilyChild != true) {
        return const Scaffold(body: Center(child: BulkaLoading()));
      }
      return FamilyChildScreen(
        key: ValueKey('app-stage-family-child:${customer!.id}'),
        api: _api,
        customer: customer,
        onLogout: _logout,
        onRefresh: _refreshProfileAfterMutation,
      );
    }
    return MainShell(
      onPasswordChanged: _clearSession,
      key: const ValueKey('app-stage-main'),
      api: _api,
      customer: customer,
      transactions: _booting ? const [] : _transactions,
      restoringProfile: _booting || (_loadingSavedCustomer && customer == null),
      profileNeedsRecovery:
          kIsWeb &&
          !_booting &&
          (_sessionRecoveryPending ||
              (_api.isAuthenticated && customer == null)),
      onLogout: _logout,
      onRefreshProfile: _refreshProfileAfterMutation,
      onAvatarSaved: _applySavedAvatar,
      onRequireAuth: _requireAuthentication,
      staff: _staff,
      onOpenStaffPortal: () => _openStaffPortal(),
      onStaffLogout: _logoutStaff,
      initialTab: _lastMainTab,
      onTabChanged: (tab) => unawaited(_saveMainTab(tab)),
      onOpenOrders: _openCustomerOrders,
      onOpenOrder: (orderId) => _openCustomerOrders(
        initialOrderId: orderId,
        startTracking: orderId != null && orderId == _widgetOrder?.id,
      ),
      activeOrder: _widgetOrder,
    );
  }
}

class BulkaAppStage extends StatelessWidget {
  const BulkaAppStage({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: BulkaMotionSwitcher(
        duration: BulkaMotion.standard,
        offset: const Offset(0.025, 0),
        scale: 0.995,
        child: child,
      ),
    );
  }
}

/// Matches the native launch surface through preference and session loading.
class SplashScreen extends StatelessWidget {
  const SplashScreen({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F4EE),
      body: Semantics(
        container: true,
        liveRegion: true,
        label: text,
        child: Center(
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox.square(
                        dimension: 32,
                        child: BulkaLoading(color: Color(0xFF8A481E)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        text,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF592910),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _WebStartupGuard extends StatefulWidget {
  const _WebStartupGuard({required this.waiting, required this.child});
  final bool waiting;
  final Widget child;
  @override
  State<_WebStartupGuard> createState() => _WebStartupGuardState();
}

class _WebStartupGuardState extends State<_WebStartupGuard> {
  Timer? _timer;
  bool slow = false;
  @override
  void initState() {
    super.initState();
    if (widget.waiting)
      _timer = Timer(const Duration(seconds: 6), () {
        if (mounted && widget.waiting) setState(() => slow = true);
      });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (slow && widget.waiting)
          SafeArea(
            child: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 0, 12, 96),
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: _bulkaYellow,
                    foregroundColor: _textDark,
                  ),
                  tooltip: 'retry_btn'.tr,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => navigateCurrentWindow(currentClientUri()),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
