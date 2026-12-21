part of '../main.dart';

bool isRegistrationClientUri(Uri uri) =>
    uri.path == '/profile' &&
    uri.queryParametersAll['register']?.length == 1 &&
    uri.queryParameters['register'] == '1';

// A bank return is a destination, not an ordinary visit to the profile tab.
@visibleForTesting
bool isProfileBankReturn(Uri uri) {
  if (uri.path.replaceFirst(RegExp(r'/+$'), '') != '/profile' ||
      forteCheckoutReturnFromUri(uri) == null) {
    return false;
  }
  final operations = uri.queryParametersAll.entries.where(
    (entry) => const {'topup', 'setup'}.contains(entry.key.toLowerCase()),
  );
  return operations.length == 1 &&
      operations.single.value.length == 1 &&
      const {'topup', 'setup'}.contains(operations.single.key);
}

class MainShell extends StatefulWidget {
  const MainShell({
    required this.api,
    required this.customer,
    required this.transactions,
    required this.onLogout,
    this.onPasswordChanged,
    required this.onRefreshProfile,
    this.restoringProfile = false,
    this.profileNeedsRecovery = false,
    this.onAvatarSaved,
    this.onRequireAuth,
    this.initialTab = 0,
    this.onTabChanged,
    this.onOpenOrders,
    this.onOpenOrder,
    this.activeOrder,
    this.staff,
    this.onOpenStaffPortal,
    this.onStaffLogout,
    super.key,
  });

  final BulkaApiClient api;
  final Customer? customer;
  final List<BonusTransaction> transactions;
  final Future<void> Function() onLogout;
  final Future<void> Function()? onPasswordChanged;
  final Future<void> Function() onRefreshProfile;
  final bool restoringProfile;
  final bool profileNeedsRecovery;
  final CustomerAvatarSavedCallback? onAvatarSaved;
  final Future<bool> Function()? onRequireAuth;
  final int initialTab;
  final ValueChanged<int>? onTabChanged;
  final Future<void> Function()? onOpenOrders;
  final Future<void> Function(String? orderId)? onOpenOrder;
  final CustomerOrder? activeOrder;
  final StaffAccountSession? staff;
  final Future<void> Function()? onOpenStaffPortal, onStaffLogout;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final GlobalKey<_CatalogScreenState> _catalogKey = GlobalKey(
    debugLabel: 'catalog-tab',
  );
  late int _tab;
  Uri? _pendingCatalogProduct;
  String _catalogOrderType = 'pickup';
  String? _lastOrderableCartType;
  int _catalogSelectionRevision = 0;
  bool _hasCatalogOrderType = false;
  bool _authFlowInProgress = false;
  bool _fortuneFlowInProgress = false;
  final _navigationGate = _AsyncActionGate();
  Route<void>? _faqRoute;
  Uri? _bankReturn;
  bool _openingBankReturn = false;

  void _resumeBankReturn() {
    final uri = _bankReturn;
    final customer = widget.customer;
    if (uri == null ||
        customer == null ||
        _openingBankReturn ||
        widget.staff?.isAuthenticated == true) {
      return;
    }
    _openingBankReturn = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (widget.customer?.id != customer.id ||
          widget.staff?.isAuthenticated == true ||
          currentClientUri() != uri) {
        setState(() => _bankReturn = null);
        return;
      }
      final topup = uri.queryParameters['topup'];
      if (topup != null) {
        final query = Map.of(uri.queryParametersAll)
          ..remove('payment')
          ..remove('topup')
          ..remove('status');
        publishClientRoute(uri.replace(queryParameters: query), replace: true);
      }
      // Saved cards consume their own return URL after persisting the setup.
      final api = widget.api;
      await Navigator.of(context).push<void>(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => topup == null
              ? PaymentMethodsScreen(api: api)
              : PersonalAccountScreen(
                  api: api,
                  initialTopupId: topup,
                  returnStatus: uri.queryParameters['status'],
                ),
        ),
      );
      if (mounted) setState(() => _bankReturn = null);
    });
  }

  static int? _tabForClientUri(Uri uri) {
    final segments = uri.pathSegments
        .where((value) => value.isNotEmpty)
        .toList();
    if (segments.isEmpty) return 0;
    return switch (segments.first) {
      'catalog' || 'p' => 1,
      'cart' => 2,
      'locations' => 3,
      'orders' || 'profile' || 'cashier-register' => 4,
      _ => null,
    };
  }

  static Uri _uriForTab(int index) {
    return switch (index) {
      1 => Uri(path: '/catalog'),
      2 => Uri(path: '/cart'),
      3 => Uri(path: '/locations'),
      4 => Uri(path: '/profile'),
      _ => Uri(path: '/'),
    };
  }

  @override
  void initState() {
    super.initState();
    _tab =
        (kIsWeb
            ? _tabForClientUri(clientRouteNotifier.value)
            : widget.initialTab) ??
        widget.initialTab;
    _tab = _tab.clamp(0, 4).toInt();
    final uri = currentClientUri();
    if (kIsWeb &&
        widget.staff?.isAuthenticated != true &&
        isProfileBankReturn(uri)) {
      _bankReturn = uri;
      _tab = 4;
      _resumeBankReturn();
    }
    clientRouteNotifier.addListener(_onClientRouteChanged);
    unawaited(_restoreCatalogOrderType());
    unawaited(_restoreCartReturnMode());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _catalogKey.currentState?.applyClientUri(clientRouteNotifier.value);
      if (mounted) {
        unawaited(_resumeFortuneClaim());
        if (clientRouteNotifier.value.path == '/promos' ||
            clientRouteNotifier.value.path == '/faq' ||
            clientRouteNotifier.value.path == '/cashier-register' ||
            isRegistrationClientUri(clientRouteNotifier.value)) {
          _onClientRouteChanged();
        }
        // Staff devices can be intentionally signed out of the customer
        // account while remaining registered to a branch in the admin portal.
        unawaited(PushNotifications.listenForeground(context));
      }
    });
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_bankReturn != null && !_openingBankReturn) {
      _tab = 4;
      _resumeBankReturn();
    } else if (_bankReturn == null &&
        (!kIsWeb || _tabForClientUri(clientRouteNotifier.value) == null) &&
        oldWidget.initialTab != widget.initialTab &&
        _tab != widget.initialTab) {
      _tab = widget.initialTab.clamp(0, 4).toInt();
    }
    if (oldWidget.customer == null && widget.customer != null) {
      unawaited(_resumeFortuneClaim());
    }
  }

  @override
  void dispose() {
    clientRouteNotifier.removeListener(_onClientRouteChanged);
    super.dispose();
  }

  void _onClientRouteChanged() {
    if (!mounted) return;
    final uri = clientRouteNotifier.value;
    if (_bankReturn != null &&
        !_openingBankReturn &&
        normalizedClientUri(_bankReturn!) != normalizedClientUri(uri)) {
      setState(() => _bankReturn = null);
    }
    if (uri.path == '/profile' &&
        PendingFortuneClaim.tokenFromFragment(uri) != null) {
      unawaited(_resumeFortuneClaim(promptForAuth: true));
      if (_tab != 4) setState(() => _tab = 4);
      widget.onTabChanged?.call(4);
      return;
    }
    if (uri.path == '/faq') {
      unawaited(_openFaq(publishRoute: false));
      return;
    }
    final faqRoute = _faqRoute;
    if (faqRoute != null) {
      _faqRoute = null;
      Navigator.of(context).removeRoute(faqRoute);
    }
    if (_pendingCatalogProduct != null && uri != _pendingCatalogProduct) {
      _pendingCatalogProduct = null;
      _catalogKey.currentState?.cancelPendingProductNavigation();
    }
    if (uri.path == '/promos') {
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => PromosScreen(api: widget.api)),
      );
      return;
    }
    if (uri.path == '/orders' &&
        widget.customer != null &&
        !widget.restoringProfile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && clientRouteNotifier.value.path == '/orders')
          widget.onOpenOrders?.call();
      });
      WidgetsBinding.instance.scheduleFrame();
    }
    final routedTab = _tabForClientUri(uri);
    if (routedTab != null && routedTab != _tab) {
      if (routedTab == 2) _tabBeforeCart = _tab;
      setState(() => _tab = routedTab);
      widget.onTabChanged?.call(routedTab);
    }
    final cashierRegistration =
        uri.path == '/cashier-register' &&
        PendingCashierInvite.validToken(uri.queryParameters['cashier']) !=
            null &&
        uri.queryParametersAll['cashier']?.length == 1;
    if ((cashierRegistration || isRegistrationClientUri(uri)) &&
        widget.customer == null &&
        !widget.api.isAuthenticated &&
        widget.staff?.isAuthenticated != true) {
      unawaited(_requireAuth());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && clientRouteNotifier.value == uri) {
        _catalogKey.currentState?.applyClientUri(uri);
      }
    });
  }

  Future<bool> _requireAuth() async {
    if (widget.customer != null && widget.api.isAuthenticated) return true;
    if (_authFlowInProgress) return false;
    _authFlowInProgress = true;
    try {
      return await widget.onRequireAuth?.call() ?? false;
    } finally {
      _authFlowInProgress = false;
    }
  }

  Future<void> _resumeFortuneClaim({bool promptForAuth = false}) async {
    if (_fortuneFlowInProgress ||
        widget.staff?.isAuthenticated == true ||
        widget.api.isFamilyChildSession) {
      return;
    }
    _fortuneFlowInProgress = true;
    try {
      final token = await PendingFortuneClaim.read();
      if (!mounted || token == null) return;
      final routeToken = PendingFortuneClaim.tokenFromFragment(
        clientRouteNotifier.value,
      );
      if (!widget.api.isAuthenticated && !promptForAuth && routeToken == null) {
        return;
      }
      if (!await _requireAuth() || !mounted) return;
      if (await PendingFortuneClaim.read() != token || !mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          settings: const RouteSettings(name: 'fortune-prizes'),
          builder: (_) => FortunePrizesScreen(
            api: widget.api,
            onRefreshProfile: widget.onRefreshProfile,
          ),
        ),
      );
    } catch (_) {
      // Leave the token intact: opening My prizes can safely retry the claim.
    } finally {
      _fortuneFlowInProgress = false;
    }
  }

  Future<void> _openFaq({bool publishRoute = true}) async {
    if (!mounted || _faqRoute != null) return;
    final currentUri = normalizedClientUri(clientRouteNotifier.value);
    final returnUri = currentUri.path == '/faq' ? _uriForTab(_tab) : currentUri;
    final route = BulkaPageRoute<void>(
      builder: (_) => FaqScreen(api: widget.api, tier: widget.customer?.tier),
      reduceMotion: BulkaMotion.reduced(context),
    );
    _faqRoute = route;
    if (publishRoute) publishClientRoute(Uri(path: '/faq'));
    try {
      await Navigator.of(context).push<void>(route);
    } finally {
      if (identical(_faqRoute, route)) _faqRoute = null;
      if (mounted && clientRouteNotifier.value.path == '/faq') {
        publishClientRoute(returnUri, replace: true);
      }
    }
  }

  Future<void> _openBalanceHistory() async {
    await _navigationGate.run(() async {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => BalanceHistoryScreen(
            transactions: widget.transactions,
            api: widget.api,
            phone: widget.customer?.phone,
          ),
        ),
      );
    });
  }

  Future<void> _restoreCatalogOrderType() async {
    final prefs = await SharedPreferences.getInstance();
    final savedOrderType = prefs.getString('selected_order_type')?.trim() ?? '';
    final restored = _orderTypeFromWire(savedOrderType).wireValue;
    if (mounted && _catalogSelectionRevision == 0 && !_hasCatalogOrderType) {
      setState(() {
        _catalogOrderType = restored;
        _hasCatalogOrderType = savedOrderType == restored;
      });
    }
  }

  Future<void> _restoreCartReturnMode() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final cart = context.read<CartProvider>();
    await cart.restored;
    if (!mounted) return;
    final savedType = prefs.getString('last_orderable_cart_type');
    final savedRevision = prefs.getString('last_orderable_cart_revision');
    if (cart.items.isNotEmpty &&
        (savedType == 'pickup' || savedType == 'delivery') &&
        savedRevision == cart.checkoutRevision) {
      setState(() => _lastOrderableCartType = savedType);
    }
  }

  Future<void> _openCatalogFor(String orderType) async {
    final normalized = _orderTypeFromWire(orderType).wireValue;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_order_type', normalized);
    if (!mounted) return;
    final cart = context.read<CartProvider>();
    final cartItems = cart.items.values;
    if (_hasCatalogOrderType &&
        normalized != _catalogOrderType &&
        cartItems.isNotEmpty &&
        cartItems.every((item) => !item.isStopListed)) {
      _lastOrderableCartType = _catalogOrderType;
      await prefs.setString('last_orderable_cart_type', _catalogOrderType);
      await prefs.setString(
        'last_orderable_cart_revision',
        cart.checkoutRevision,
      );
    } else if (cartItems.isEmpty) {
      _lastOrderableCartType = null;
      await prefs.remove('last_orderable_cart_type');
      await prefs.remove('last_orderable_cart_revision');
    }
    setState(() {
      _catalogOrderType = normalized;
      _hasCatalogOrderType = true;
      _catalogSelectionRevision++;
    });
    _changeTab(1);
  }

  void _openCatalogProduct(String id) {
    final uri = productClientUri(id);
    _pendingCatalogProduct = uri;
    setState(() => _tab = 1);
    widget.onTabChanged?.call(1);
    publishClientRoute(uri);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _tab == 1 &&
          _pendingCatalogProduct == uri &&
          (!kIsWeb || clientRouteNotifier.value == uri)) {
        _pendingCatalogProduct = null;
        _catalogKey.currentState?.applyClientUri(uri);
      }
    });
  }

  void _adoptChatGptCart(ChatGptCartDraft draft) {
    setState(() {
      _catalogOrderType = draft.orderType;
      _hasCatalogOrderType = true;
      _lastOrderableCartType = null;
      _catalogSelectionRevision++;
    });
    _changeTab(2);
  }

  Future<void> _selectChatGptCartOptions(ChatGptCartDraft draft) async {
    final item = draft.items
        .where((value) => value.requiresSelection)
        .firstOrNull;
    if (item == null) return;
    await _openCatalogFor(draft.orderType);
    if (!mounted) return;
    final uri = productClientUri(
      item.cartItem.id,
    ).replace(queryParameters: {'branch': draft.branch.id});
    _pendingCatalogProduct = uri;
    publishClientRoute(uri);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tab == 1 && _pendingCatalogProduct == uri) {
        _pendingCatalogProduct = null;
        _catalogKey.currentState?.applyClientUri(uri);
      }
    });
  }

  void _selectTab(int index) => _changeTab(index);

  int _tabBeforeCart = 0;

  void _closeCart() => _changeTab(_tabBeforeCart);

  void _changeTab(int index) {
    _pendingCatalogProduct = null;
    _catalogKey.currentState?.cancelPendingProductNavigation();
    if (index == _tab) {
      if (index == 1) {
        _catalogKey.currentState?.closeCategoryPage();
      } else {
        publishClientRoute(_uriForTab(index), replace: true);
      }
      return;
    }
    if (index == 2) _tabBeforeCart = _tab;
    final destination = _uriForTab(index);
    if (index == 1) {
      _catalogKey.currentState?.applyClientUri(destination);
    }
    BulkaMotion.selection();
    setState(() => _tab = index);
    publishClientRoute(destination);
    widget.onTabChanged?.call(index);
  }

  @override
  Widget build(BuildContext context) {
    final customer = widget.customer;
    final bankReturn = _bankReturn;
    if (bankReturn != null &&
        widget.staff?.isAuthenticated != true &&
        (widget.restoringProfile || customer != null)) {
      // Keep the profile and tab bar out of the first frame while restoring
      // the signed-in session. No payment API calls until a customer is ready.
      final account = bankReturn.queryParameters.containsKey('topup');
      final surface = account
          ? const Color(0xFF48200F)
          : const Color(0xFFFFFAF3);
      return Scaffold(
        backgroundColor: const Color(0xFFFFFAF3),
        appBar: AppBar(
          centerTitle: true,
          backgroundColor: surface,
          foregroundColor: account
              ? Colors.white
              : context.bulkaColors.brandBrown,
          title: _BulkaPageTitle(
            account ? _accountText('title') : 'payment_methods_title'.tr,
            color: account ? Colors.white : context.bulkaColors.brandBrown,
          ),
        ),
        body: const Center(child: BulkaLoading()),
      );
    }
    final pages = [
      HomeScreen(
        key: const PageStorageKey('home-tab'),
        onRefreshProfile: widget.onRefreshProfile,
        api: widget.api,
        customer: customer,
        hasStaffSession: widget.staff?.isAuthenticated == true,
        restoringProfile: widget.restoringProfile,
        transactions: widget.transactions,
        onHistoryTap: customer == null
            ? () => unawaited(_requireAuth())
            : _openBalanceHistory,
        onProfileTap: () => _selectTab(4),
        onRequireAuth: _requireAuth,
        onOpenCatalog: _openCatalogFor,
        onOpenNotificationTab: _changeTab,
        onOfferProduct: _openCatalogProduct,
        onOpenOrders: widget.onOpenOrder,
        activeOrder: widget.activeOrder,
      ),
      CatalogScreen(
        cashbackPercent:
            widget.customer?.tier?.percent ??
            widget.customer?.cashbackPercent ??
            0,
        key: _catalogKey,
        onOpenCart: () => _selectTab(2),
        api: widget.api,
        staff: widget.staff,
        orderType: _catalogOrderType,
        hasSelectedOrderType: _hasCatalogOrderType,
        selectionRevision: _catalogSelectionRevision,
        onRequestOrderType: () => _changeTab(0),
        onConfirmOrderType: () {
          if (!_hasCatalogOrderType) {
            setState(() => _hasCatalogOrderType = true);
          }
        },
        onRequireAuth: _requireAuth,
        initialClientUri: _pendingCatalogProduct ?? clientRouteNotifier.value,
      ),
      OrdersScreen(
        key: const PageStorageKey('orders-tab'),
        api: widget.api,
        customer: customer,
        transactions: widget.transactions,
        orderType: _catalogOrderType,
        selectionRevision: _catalogSelectionRevision,
        returnOrderType: _lastOrderableCartType,
        onReturnToOrderType: _openCatalogFor,
        onChooseOrderType: () => _changeTab(0),
        onExplore: () => _changeTab(1),
        onOpenProduct: _openCatalogProduct,
        onRequireAuth: _requireAuth,
        onOpenOrders: widget.onOpenOrders,
        restoreCheckout: !PendingChatGptCartLink.isPending,
        onClose: _closeCart,
      ),
      LocationDirectoryScreen(
        key: const PageStorageKey('locations-tab'),
        api: widget.api,
      ),
      if (widget.staff?.isAuthenticated == true ||
          (customer == null &&
              !widget.restoringProfile &&
              !widget.profileNeedsRecovery))
        AccountProfileScreen(
          key: const PageStorageKey('guest-profile-tab'),
          onSignIn: _requireAuth,
          staff: widget.staff,
          onOpenStaffPortal: widget.onOpenStaffPortal,
          onStaffLogout: widget.onStaffLogout,
        )
      else
        ProfileScreen(
          key: const PageStorageKey('profile-tab'),
          profileNeedsRecovery: widget.profileNeedsRecovery,
          api: widget.api,
          customer: customer,
          transactions: widget.transactions,
          onBack: () => _changeTab(0),
          onLogout: widget.onLogout,
          onPasswordChanged: widget.onPasswordChanged,
          onRefreshProfile: widget.onRefreshProfile,
          onAvatarSaved: widget.onAvatarSaved,
          onOpenOrders: widget.onOpenOrders ?? () async {},
          onOpenFaq: _openFaq,
        ),
    ];
    // Parent updates refresh account data/callbacks; tab-only changes retain
    // each page's widget so hidden screens do not rebuild during navigation.
    final pageInputs = <Object?>[
      widget,
      _catalogOrderType,
      _hasCatalogOrderType,
      _catalogSelectionRevision,
      _lastOrderableCartType,
      _pendingCatalogProduct,
    ];
    final tabPages = memoizedInput<List<Widget>>(this, pageInputs, () => pages);
    return ChatGptCartHandoff(
      api: widget.api,
      onImported: _adoptChatGptCart,
      onSelectOptions: _selectChatGptCartOptions,
      child: PopScope(
        canPop: _tab == 0,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _tab != 0) {
            if (_tab == 1 &&
                (_catalogKey.currentState?.closeCategoryPage() ?? false)) {
              return;
            }
            if (_tab == 2) {
              _closeCart();
            } else {
              _changeTab(0);
            }
          }
        },
        child: CartFlightScope(
          active: _tab == 1,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useDesktopNavigation = constraints.maxWidth >= 900;
              final tabSwitcher = _PersistentTabSwitcher(
                index: _tab,
                overlayTab: 2,
                overlayBackgroundTab: _tabBeforeCart,
                onDismissOverlay: _closeCart,
                children: tabPages,
              );
              if (useDesktopNavigation) {
                return Scaffold(
                  backgroundColor: _storefrontBackground,
                  body: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1360),
                      child: Row(
                        children: [
                          _DesktopNavigation(
                            selectedIndex: _tab,
                            onChanged: _selectTab,
                          ),
                          Expanded(child: tabSwitcher),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return Scaffold(
                backgroundColor: _storefrontBackground,
                extendBody: true,
                body: BulkaAdaptiveFrame(child: tabSwitcher),
                bottomNavigationBar: _tab == 2
                    ? null
                    : ValueListenableBuilder<Uri>(
                        valueListenable: clientRouteNotifier,
                        builder: (_, uri, nav) => kIsWeb && _tab == 4 &&
                            widget.restoringProfile && !widget.profileNeedsRecovery &&
                            widget.staff?.isAuthenticated != true &&
                            uri.path == '/profile' && !isProfileBankReturn(uri) &&
                            _sectionTitles.containsKey(uri.queryParameters['section'])
                            ? const SizedBox.shrink() : nav!,
                        child: FloatingNavBar(
                          selectedIndex: _tab,
                          onChanged: _selectTab,
                        ),
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PersistentTabSwitcher extends StatefulWidget {
  const _PersistentTabSwitcher({
    required this.index,
    required this.children,

    this.overlayTab,
    this.overlayBackgroundTab,
    this.onDismissOverlay,
    this.initiallyMountedSlots = const {},
    this.alwaysTickingSlots = const {},
    this.shortSlide = false,
  });

  final int index;
  final List<Widget> children;

  final int? overlayTab;
  final int? overlayBackgroundTab;
  final VoidCallback? onDismissOverlay;
  final Set<int> initiallyMountedSlots;
  final Set<int> alwaysTickingSlots;
  final bool shortSlide;

  @override
  State<_PersistentTabSwitcher> createState() => _PersistentTabSwitcherState();
}

class _PersistentTabSwitcherState extends State<_PersistentTabSwitcher>
    with SingleTickerProviderStateMixin {
  late final Set<int> _visited = {
    ..._restingPositions.keys,
    ...widget.initiallyMountedSlots,
  };
  late final AnimationController _transition;
  final _fades = <int, Animation<double>>{};
  Animation<double> _opacity(int slot) =>
      _fades[slot] ?? const AlwaysStoppedAnimation(1.0);
  late Map<int, Animation<Offset>> _positions = _restingPositions;

  Map<int, Animation<Offset>> get _restingPositions => {
    if (widget.index == widget.overlayTab)
      if (widget.overlayBackgroundTab case final background?)
        background: const AlwaysStoppedAnimation(Offset.zero),
    widget.index: const AlwaysStoppedAnimation(Offset.zero),
  };

  @override
  void initState() {
    super.initState();
    _transition = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.overlayTab == null ? 420 : 260),
      value: 1,
    )..addStatusListener(_finishTransition);
  }

  void _finishTransition(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _positions.length > 1 &&
        mounted) {
      setState(_settle);
    }
  }

  void _settle() {
    _fades.clear();
    _positions = _restingPositions;
    _transition.value = 1;
  }

  @override
  void didUpdateWidget(covariant _PersistentTabSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.addAll({
      ..._restingPositions.keys,
      ...widget.initiallyMountedSlots,
    });
    if (oldWidget.index == widget.index) return;
    if (BulkaMotion.reduced(context)) {
      _settle();
      return;
    }
    // Retain every still-painted tab when a third tap interrupts the slide.
    // Snapshot positions before resetting the controller, so even reversals
    // start at the current pixels rather than exposing an empty screen region.
    final starts = {
      for (final entry in _positions.entries) entry.key: entry.value.value,
    };
    final overlay = widget.overlayTab;
    if (overlay != null) {
      final target = widget.index == overlay
          ? widget.overlayBackgroundTab ?? oldWidget.index
          : widget.index;
      final slots = {...starts.keys, ..._restingPositions.keys, target};
      final initial = {
        for (final i in slots)
          i: starts.containsKey(i) ? _opacity(i).value : 0.0,
      };
      final curve = _transition.drive(CurveTween(curve: Curves.easeInOutCubic));
      // Keep the lowest painted page opaque. Fade layers above it in place,
      // starting from their current opacity if another tap interrupts us.
      final base = slots
          .where((i) => i != overlay)
          .reduce((a, b) => a < b ? a : b);
      _positions = {
        for (final i in slots) i: const AlwaysStoppedAnimation(Offset.zero),
      };
      for (final i in slots) {
        final end = i == overlay
            ? (widget.index == overlay ? 1.0 : 0.0)
            : i == target
            ? 1.0
            : i > target
            ? 0.0
            : initial[i]!;
        _fades[i] = i == base
            ? const AlwaysStoppedAnimation(1.0)
            : Tween<double>(begin: initial[i]!, end: end).animate(curve);
      }
      _transition.forward(from: 0);
      return;
    }
    if (widget.shortSlide) {
      final direction = widget.index > oldWidget.index ? 1.0 : -1.0;
      final distance = min(.22, 70 / MediaQuery.sizeOf(context).width);
      final initial = {for (final i in starts.keys) i: _opacity(i).value};
      starts.putIfAbsent(widget.index, () => Offset(direction * distance, 0));
      final curve = _transition.drive(
        CurveTween(curve: const Cubic(.22, .77, .18, 1)),
      );
      for (final entry in starts.entries) {
        final active = entry.key == widget.index;
        _positions[entry.key] = Tween<Offset>(
          begin: entry.value,
          end: active ? Offset.zero : Offset(-direction * .06, 0),
        ).animate(curve);
        _fades[entry.key] = Tween<double>(
          begin: initial[entry.key] ?? .18,
          end: active ? 1.0 : 0.0,
        ).animate(curve);
      }
      _transition.forward(from: 0);
      return;
    }
    // An interrupted destination may already be on the opposite side from
    // its logical index. Keep the outgoing content on its other side so the
    // viewport stays covered until that destination reaches the center.
    final incomingStart = starts[widget.index]?.dx;
    final direction = incomingStart != null && incomingStart != 0
        ? incomingStart.sign
        : widget.index > oldWidget.index
        ? 1.0
        : -1.0;
    starts.putIfAbsent(widget.index, () => Offset(direction, 0));
    final curve = _transition.drive(CurveTween(curve: Curves.easeInOutCubic));
    _positions = {
      for (final entry in starts.entries)
        entry.key: Tween<Offset>(
          begin: entry.value,
          end: entry.key == widget.index ? Offset.zero : Offset(-direction, 0),
        ).animate(curve),
    };
    _transition.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BulkaMotion.reduced(context)) {
      _settle();
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          if (_visited.contains(i) && i != widget.overlayTab) _buildTabSlot(i),
        if (widget.overlayTab case final overlay?) ...[
          if (_positions.containsKey(overlay))
            AnimatedBuilder(
              animation: _opacity(overlay),
              child: GestureDetector(
                key: const ValueKey('cart-sheet-backdrop'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: widget.index == overlay ? widget.onDismissOverlay : null,
                child: const SizedBox.expand(),
              ),
              builder: (context, child) => IgnorePointer(
                ignoring: widget.index != overlay,
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: 0.26 * _opacity(overlay).value,
                  ),
                  child: child,
                ),
              ),
            ),
          if (_visited.contains(overlay)) _buildTabSlot(overlay),
        ],
      ],
    ),
  );

  Widget _buildTabSlot(int slotIndex) {
    final active = slotIndex == widget.index;
    return Offstage(
      key: ValueKey('tab-slot-$slotIndex'),
      offstage: !_positions.containsKey(slotIndex),
      child: SlideTransition(
        key: ValueKey('tab-slide-$slotIndex'),
        position:
            _positions[slotIndex] ?? const AlwaysStoppedAnimation(Offset.zero),
        child: FadeTransition(
          key: ValueKey('tab-fade-$slotIndex'),
          opacity: _opacity(slotIndex),
          child: _buildTabContent(slotIndex, active),
        ),
      ),
    );
  }

  Widget _buildTabContent(int slotIndex, bool active) {
    final content = TickerMode(
      enabled: active || widget.alwaysTickingSlots.contains(slotIndex),
      child: ExcludeSemantics(
        excluding: !active,
        child: ExcludeFocus(
          excluding: !active,
          child: IgnorePointer(
            ignoring: !active,
            child: HeroMode(
              enabled: active,
              child: RepaintBoundary(child: widget.children[slotIndex]),
            ),
          ),
        ),
      ),
    );
    if (slotIndex != widget.overlayTab) return content;

    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = max(
          MediaQuery.viewPaddingOf(context).top + 12,
          (constraints.maxHeight * 0.08).clamp(38.0, 72.0),
        );
        return Stack(
          children: [
            Positioned(
              top: gap,
              bottom: 0,
              left: 0,
              right: 0,
              child: ClipRRect(
                key: const ValueKey('cart-sheet-panel'),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: content,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

const _floatingTabOrder = [0, 1, 2, 3, 4];

class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    required this.selectedIndex,
    required this.onChanged,
    super.key,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final cartCount = context.select<CartProvider, int>(
      (cart) => cart.itemCount,
    );
    final safeBottom = BulkaLayout.safeBottomInset(context);
    final duration = BulkaMotion.duration(
      context,
      const Duration(milliseconds: 260),
    );

    final items = [
      _NavItem('nav_home'.tr, BulkaNavIconKind.home),
      _NavItem('nav_catalog'.tr, BulkaNavIconKind.catalog),
      _NavItem('nav_cart'.tr, BulkaNavIconKind.cart),
      _NavItem('nav_locations'.tr, BulkaNavIconKind.locations),
      _NavItem('nav_profile'.tr, BulkaNavIconKind.profile),
    ];
    return SizedBox(
      height: BulkaLayout.floatingNavBarHeight + safeBottom,
      child: BulkaAdaptiveFrame(
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 2, 12, 6 + safeBottom),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xfffffefa),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: context.bulkaColors.cardBorder,
                width: BulkaStrokes.hairline,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x18542816),
                  blurRadius: 16,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: LayoutBuilder(
                builder: (context, box) {
                  // Each side shares its available width, keeping the cart exactly centered.
                  final width = box.maxWidth;
                  final active = min(
                    102.0,
                    max(width / 5, (width - 44) / 2 - 44),
                  );
                  final middle = selectedIndex == 2
                      ? active
                      : min(66.0, max(44.0, width - 2 * (active + 44)));
                  final side = (width - middle) / 2;
                  final widths = [
                    side / 2,
                    side / 2,
                    middle,
                    side / 2,
                    side / 2,
                  ];
                  if (selectedIndex != 2) {
                    widths[selectedIndex] = active;
                    widths[selectedIndex < 2
                            ? 1 - selectedIndex
                            : 7 - selectedIndex] =
                        side - active;
                  }
                  final offsets = <double>[0];
                  for (final w in widths) {
                    offsets.add(offsets.last + w);
                  }
                  return Stack(
                    children: [
                      AnimatedPositionedDirectional(
                        key: const ValueKey('nav-selection-indicator'),
                        duration: duration,
                        curve: Curves.easeInOutCubic,
                        start: offsets[selectedIndex],
                        width: widths[selectedIndex],
                        top: 0,
                        bottom: 0,
                        child: const IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0xffffcc43),
                              borderRadius: BorderRadius.all(
                                Radius.circular(28),
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (final index in _floatingTabOrder)
                        AnimatedPositionedDirectional(
                          duration: duration,
                          curve: Curves.easeInOutCubic,
                          start: offsets[index],
                          width: widths[index],
                          top: 0,
                          bottom: 0,
                          child: _NavButton(
                            key: ValueKey('nav-$index'),
                            item: items[index],
                            selected: selectedIndex == index,
                            badgeCount: index == 2 ? cartCount : 0,
                            onTap: () => onChanged(index),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    super.key,
  });

  final _NavItem item;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = BulkaMotion.duration(context, BulkaMotion.fast);
    final colors = context.bulkaColors;
    final color = selected ? colors.brandBrown : colors.mutedText;
    final badge = Badge(
      isLabelVisible: badgeCount > 0,
      backgroundColor: colors.danger,
      label: Text(badgeCount > 99 ? '99+' : '$badgeCount'),
      child: AnimatedScale(
        scale: selected ? 1.04 : 1,
        duration: duration,
        curve: BulkaMotion.enterCurve,
        child: BulkaNavIcon(
          kind: item.kind,
          active: selected,
          color: color,
          size: 22,
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: item.title,
      child: Tooltip(
        message: item.title,
        excludeFromSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(28),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  item.kind == BulkaNavIconKind.cart
                      ? _cartLanding(context, badge)
                      : badge,
                  if (selected)
                    Flexible(
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 5, right: 3),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              item.title,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: _descriptionFont,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: color,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopNavigation extends StatelessWidget {
  const _DesktopNavigation({
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final cartCount = context.select<CartProvider, int>(
      (cart) => cart.itemCount,
    );
    final items = [
      _NavItem('nav_home'.tr, BulkaNavIconKind.home),
      _NavItem('nav_catalog'.tr, BulkaNavIconKind.catalog),
      _NavItem('nav_cart'.tr, BulkaNavIconKind.cart),
      _NavItem('nav_locations'.tr, BulkaNavIconKind.locations),
      _NavItem('nav_profile'.tr, BulkaNavIconKind.profile),
    ];

    Widget iconFor(_NavItem item, int index, bool active) {
      final icon = BulkaNavIcon(
        kind: item.kind,
        active: active,
        color: active ? colors.brandBrown : colors.mutedText,
        size: 25,
      );
      if (index != 2) return icon;
      final badge = Badge(
        isLabelVisible: cartCount > 0,
        label: Text(cartCount > 99 ? '99+' : '$cartCount'),
        backgroundColor: colors.danger,
        child: icon,
      );
      return active ? badge : _cartLanding(context, badge);
    }

    return SafeArea(
      right: false,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: Container(
          width: 118,
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: colors.cardBorder,
                width: BulkaStrokes.hairline,
              ),
            ),
          ),
          child: NavigationRail(
            selectedIndex: selectedIndex,
            onDestinationSelected: onChanged,
            backgroundColor: Colors.transparent,
            indicatorColor: colors.brandGold,
            labelType: NavigationRailLabelType.all,
            groupAlignment: -0.25,
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(12, 24, 12, 20),
              child: Image.asset(
                'assets/brand/bulka_logo.png',
                width: 86,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ),
            destinations: [
              for (var index = 0; index < items.length; index++)
                NavigationRailDestination(
                  icon: iconFor(items[index], index, false),
                  selectedIcon: iconFor(items[index], index, true),
                  label: Text(
                    items[index].title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 5),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.title, this.kind);

  final String title;
  final BulkaNavIconKind kind;
}

class AccountProfileScreen extends StatelessWidget {
  const AccountProfileScreen({
    required this.onSignIn,
    this.staff,
    this.onOpenStaffPortal,
    this.onStaffLogout,
    super.key,
  });

  final Future<bool> Function() onSignIn;
  final StaffAccountSession? staff;
  final Future<void> Function()? onOpenStaffPortal, onStaffLogout;

  Future<void> _selectLanguage(BuildContext context) async {
    final code = await showLanguageBottomSheet(
      context,
      initialCode: AppLang.current,
    );
    if (code != null) await AppLang.setLanguage(code);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = staff?.isAuthenticated == true;
    final portal = staff?.canOpenPortal == true;
    final colors = context.bulkaColors;
    final theme = Theme.of(context);
    Widget section(String key) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 4),
      child: Text(
        key.tr,
        style: TextStyle(
          color: colors.mutedText,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
    Widget item(
      IconData icon,
      String key,
      VoidCallback open, {
      String? value,
    }) => InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 23, color: colors.brandBrown),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  key.tr,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 6),
                Text(
                  value,
                  style: TextStyle(fontSize: 14, color: colors.mutedText),
                ),
              ],
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.brandBrown.withValues(alpha: .72),
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
    final divider = Divider(height: 1, indent: 37, color: colors.cardBorder);
    return Scaffold(
      backgroundColor: _storefrontBackground,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            24,
            22,
            24,
            BulkaLayout.bottomNavContentInset(context),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ExcludeSemantics(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 29,
                      backgroundColor: colors.brandGold.withValues(alpha: .18),
                      child: Icon(
                        Icons.person_outline_rounded,
                        size: 32,
                        color: colors.brandBrown,
                      ),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.brandGold,
                          border: Border.all(
                            color: theme.colorScheme.surface,
                            width: 2,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            signedIn ? Icons.check_rounded : Icons.add_rounded,
                            size: 17,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              signedIn ? staff!.displayName : 'guest_profile_heading'.tr,
              style: TextStyle(
                fontFamily: _headingFont,
                fontSize: 28,
                height: 1.12,
                letterSpacing: -.9,
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              signedIn
                  ? staffText('Вход выполнен', 'Жүйеге кірдіңіз', 'Signed in')
                  : 'guest_bonus_hint'.tr,
              style: TextStyle(fontSize: 15, color: colors.mutedText),
            ),
            const SizedBox(height: 18),
            if (!signedIn || portal)
              FilledButton(
                onPressed: portal
                    ? onOpenStaffPortal
                    : () => unawaited(onSignIn()),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        portal
                            ? staffText(
                                'Админ панель',
                                'Әкімші панелі',
                                'Admin panel',
                              )
                            : 'guest_sign_in'.tr,
                        textAlign: TextAlign.start,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, size: 21),
                  ],
                ),
              ),
            section('guest_settings_section'),
            item(
              Icons.language_rounded,
              'select_lang_title',
              () => _selectLanguage(context),
              value: AppLang.nameFromCode(AppLang.current),
            ),
            divider,
            item(
              Icons.location_on_outlined,
              'locations_title',
              () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const LocationsScreen()),
              ),
            ),
            section('guest_help_section'),
            item(
              Icons.support_agent_outlined,
              'menu_contact',
              () => unawaited(openBulkaSupportWhatsApp(context)),
            ),
            divider,
            item(
              Icons.description_outlined,
              'legal_documents_title',
              () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const LegalDocumentsScreen()),
              ),
            ),
            if (staff?.isAuthenticated == true) ...[
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: onStaffLogout == null
                    ? null
                    : () async {
                        try {
                          await onStaffLogout!();
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              bulkaSnackBar(content: Text('$error')),
                            );
                          }
                        }
                      },
                icon: const Icon(Icons.logout_rounded),
                label: Text(staffText('Выйти', 'Шығу', 'Sign out')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _flightEase = Cubic(.2, .75, .25, 1);

/// Coordinates are local to the current app frame, including the desktop rail.
class CartFlightScope extends StatefulWidget {
  const CartFlightScope({required this.child, required this.active, super.key});
  final Widget child;
  final bool active;
  @override
  State<CartFlightScope> createState() => _CartFlightScopeState();
}

class _CartFlightScopeState extends State<CartFlightScope>
    with SingleTickerProviderStateMixin {
  final target = GlobalKey();
  final _tokens = <Key, Widget>{};
  late final _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  final _landings = <Timer>{};
  @override
  void initState() {
    super.initState();
    _bounce.value = 0;
  }

  void _clear() {
    for (final timer in _landings) {
      timer.cancel();
    }
    _landings.clear();
    _tokens.clear();
  }

  @override
  void didUpdateWidget(CartFlightScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _clear();
      _bounce.reset();
    }
  }

  @override
  void dispose() {
    _clear();
    _bounce.dispose();
    super.dispose();
  }

  void launch(
    BuildContext tile,
    String url,
    bool reverse, {
    bool fullPhoto = false,
  }) {
    if (!widget.active || BulkaMotion.reduced(context)) return;
    final frame = context.findRenderObject();
    final card = tile.findRenderObject();
    final basket = target.currentContext?.findRenderObject();
    if (frame is! RenderBox ||
        card is! RenderBox ||
        basket is! RenderBox ||
        !frame.hasSize ||
        !card.hasSize ||
        !basket.hasSize ||
        !basket.attached ||
        !card.attached) {
      return;
    }
    final width = card.size.width;
    final photoSize = fullPhoto
        ? card.size
        : Size(width, width / _catalogPhotoRatio);
    final a = card.localToGlobal(
      photoSize.center(Offset.zero),
      ancestor: frame,
    );
    final b = basket.localToGlobal(
      basket.size.center(Offset.zero),
      ancestor: frame,
    );
    if (!a.isFinite || !b.isFinite) return;
    final start = reverse ? b : a, end = reverse ? a : b;
    final side = a.dx < frame.size.width / 2 ? 1.0 : -1.0;
    final id = UniqueKey();
    final token = Positioned(
      key: id,
      left: start.dx - 31,
      top: start.dy - 31,
      width: 62,
      height: 62,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 690),
            curve: const Cubic(.3, 0, .55, 1),
            onEnd: () {
              if (mounted) setState(() => _tokens.remove(id));
            },
            child: _FlyingProduct(url: url, photoSize: photoSize),
            builder: (_, p, child) {
              final lift = sin(pi * p), k = p * p;
              return Transform.translate(
                offset: Offset(
                  (end.dx - start.dx) * p + side * lift * 83,
                  (end.dy - start.dy) * k - lift * 75,
                ),
                child: Transform.rotate(
                  angle: side * p * 32 * pi / 180,
                  child: Transform.scale(
                    scale: (.75 + .49 * lift) * (1 - .54 * k),
                    child: Opacity(
                      opacity: min(1.0, min(9 * p, 10 * (1 - p))),
                      child: child,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    setState(() => _tokens[id] = token);
    late final Timer landing;
    landing = Timer(const Duration(milliseconds: 566), () {
      _landings.remove(landing);
      if (mounted && widget.active && !BulkaMotion.reduced(context)) {
        _bounce.forward(from: 0);
      }
    });
    _landings.add(landing);
  }

  @override
  Widget build(BuildContext context) =>
      Stack(fit: StackFit.expand, children: [widget.child, ..._tokens.values]);
}

class _FlyingProduct extends StatelessWidget {
  const _FlyingProduct({required this.url, required this.photoSize});
  final String url;
  final Size photoSize;
  @override
  Widget build(BuildContext context) {
    const fallback = ColoredBox(
      color: _catalogSun,
      child: Center(
        child: Icon(Icons.shopping_bag_outlined, color: _catalogInk, size: 28),
      ),
    );
    return RepaintBoundary(
      child: DecoratedBox(
        key: const ValueKey('catalog-cart-flight'),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Color(0x3857330c),
              offset: Offset(0, 8),
              blurRadius: 19,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: ClipOval(
            child: url.trim().isEmpty
                ? fallback
                : FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      // Match the source's image cache bucket, even as the token shrinks.
                      width: max(1.0, photoSize.width - 10),
                      height: max(1.0, photoSize.height - 5),
                      child: _NetworkImage(
                        url: url,
                        photo: true,
                        fit: BoxFit.cover,
                        animate: false,
                        loadingPlaceholder: fallback,
                        errorPlaceholder: fallback,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

Widget _cartLanding(BuildContext context, Widget icon) {
  final scope = context.findAncestorStateOfType<_CartFlightScopeState>();
  if (scope == null) return icon;
  return AnimatedBuilder(
    key: scope.target,
    animation: scope._bounce,
    child: icon,
    builder: (_, child) {
      final p = _flightEase.transform(scope._bounce.value) * 3;
      final i = min(2, p.floor());
      double frame(double a, double b, double c, double d) {
        final values = [a, b, c, d];
        return values[i] + (values[i + 1] - values[i]) * (p - i);
      }

      return Transform.translate(
        offset: Offset(0, frame(0, 4, -4, 0)),
        transformHitTests: false,
        child: Transform.rotate(
          angle: frame(0, -7, 5, 0) * pi / 180,
          child: Transform.scale(scale: frame(1, .85, 1.17, 1), child: child),
        ),
      );
    },
  );
}
