part of '../main.dart';

enum _OrderType { pickup, delivery }

extension on _OrderType {
  String get wireValue => switch (this) {
    _OrderType.pickup => 'pickup',
    _OrderType.delivery => 'delivery',
  };

  String get label => switch (this) {
    _OrderType.pickup => 'order_pickup'.tr,
    _OrderType.delivery => 'order_delivery'.tr,
  };
}

_OrderType _orderTypeFromWire(String? value) => switch (value) {
  'delivery' => _OrderType.delivery,
  _ => _OrderType.pickup,
};

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({
    required this.api,
    required this.customer,
    this.orderType = 'pickup',
    this.selectionRevision = 0,
    this.returnOrderType,
    this.onReturnToOrderType,
    this.onChooseOrderType,
    this.transactions = const [],
    this.onExplore,
    this.onOpenProduct,
    this.onRequireAuth,
    this.onOpenOrders,
    this.restoreCheckout = true,
    this.onClose,
    super.key,
  });

  final BulkaApiClient api;
  final Customer? customer;
  final String orderType;
  final int selectionRevision;
  final String? returnOrderType;
  final Future<void> Function(String)? onReturnToOrderType;
  final VoidCallback? onChooseOrderType;
  final List<BonusTransaction> transactions;
  final VoidCallback? onExplore;
  final ValueChanged<String>? onOpenProduct;
  final Future<bool> Function()? onRequireAuth;
  final Future<void> Function()? onOpenOrders;
  final bool restoreCheckout;
  final VoidCallback? onClose;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  CartProvider? _cartProvider;
  bool _restoreCheckoutPending = false;
  bool _checkoutOpen = false;
  Timer? _reserveTimer;
  PendingForteOperation? _reserve;
  bool _checkingReserve = false;
  bool _reserveError = false;

  Future<void> _checkReserve({bool resume = false, bool cancel = false}) async {
    final cart = _cartProvider;
    if (!_popularVisible ||
        _checkoutOpen ||
        _checkingReserve ||
        cart == null ||
        widget.customer == null ||
        !widget.api.isAuthenticated)
      return;
    final api = widget.api;
    final scope = api.sessionCacheScope;
    final customer = widget.customer?.id;
    bool current() =>
        mounted &&
        identical(api, widget.api) &&
        customer == widget.customer?.id &&
        api.sessionCacheScope == scope &&
        identical(cart, _cartProvider) &&
        !_checkoutOpen;
    _reserveTimer?.cancel();
    _checkingReserve = true;
    try {
      await cart.restored;
      if (!current()) return;
      final p = await PendingForteOperationStore.load(api);
      if (!current()) return;
      if (p == null ||
          p.cartRevision != cart.checkoutRevision ||
          cart.items.isEmpty) {
        if (_reserve != null) {
          setState(() => _reserve = null);
          _queueCartQuote(force: true);
        }
        return;
      }
      setState(() {
        _reserve = p;
        _reserveError = false;
      });
      var result = cancel
          ? await api.cancelCartPayment(p.operationId)
          : resume
          ? await api.resumeCartPayment(p.operationId)
          : await api.checkFortePaymentStatus(p.operationId);
      if (!current()) return;
      final url = _asString(result['redirectUrl']);
      if (resume &&
          url.isNotEmpty &&
          _popularVisible &&
          p.cartRevision == cart.checkoutRevision &&
          result['status'] == 'pending' &&
          ModalRoute.of(context)?.isCurrent == true) {
        await Navigator.of(context).push<FortePaymentResult>(
          MaterialPageRoute(
            builder: (_) => FortePaymentScreen(
              api: api,
              operationId: p.operationId,
              checkoutId: p.checkoutId,
              redirectUrl: url,
            ),
          ),
        );
        if (!current()) return;
        result = await api.checkFortePaymentStatus(p.operationId);
      }
      if (!current()) return;
      final latest = await PendingForteOperationStore.load(api);
      if (!current() ||
          latest?.operationId != p.operationId ||
          latest?.checkoutId != p.checkoutId)
        return;
      final status = _asString(
        result['paymentStatus'] ?? result['status'],
      ).toLowerCase();
      final paid = status == 'paid';
      if (!paid && !isTerminalForteFailure(status)) {
        if (resume && url.isEmpty) _reserveError = true;
        return;
      }
      if (paid && cart.checkoutRevision == p.cartRevision)
        await cart.clearAndWait();
      if (!current()) return;
      await PendingForteOperationStore.clear(
        api,
        expectedCheckoutId: p.checkoutId,
      );
      if (!current()) return;
      setState(() => _reserve = null);
      if (!paid && _popularVisible) {
        try {
          await _loadPopularProducts();
        } catch (_) {}
      }
      if (current()) _queueCartQuote(force: true);
    } catch (_) {
      if (current()) _reserveError = true;
    } finally {
      _checkingReserve = false;
      if (mounted && _reserve != null) {
        setState(() {});
        if (_popularVisible)
          _reserveTimer = Timer(
            const Duration(seconds: 12),
            () => _checkReserve(),
          );
      }
    }
  }

  Widget _reservedCart(CartProvider cart) {
    final kk = AppLang.current == 'kk';
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.schedule_rounded, size: 44),
        const SizedBox(height: 16),
        Text(
          kk ? 'Тауарлар сізге сақталған' : 'Товары в резерве за вами',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        for (final item in cart.items.values)
          Text('${item.name} × ${item.quantity}'),
        const SizedBox(height: 16),
        Text(
          _reserveError
              ? (kk
                    ? 'Төлем күйін тексеру мүмкін болмады.'
                    : 'Не удалось проверить статус оплаты.')
              : kk
              ? 'Банктің жауабын күтеміз. Төлем жойылса, себет автоматты түрде жаңарады.'
              : 'Ждём ответа банка. Если платёж отменится, корзина обновится автоматически.',
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _checkingReserve
              ? null
              : () => _checkReserve(resume: true),
          child: Text('gift_pending_continue'.tr),
        ),
        TextButton(
          onPressed: _checkingReserve ? null : () => _checkReserve(),
          child: Text('forte_payment_check_status'.tr),
        ),
        TextButton(
          onPressed: _checkingReserve
              ? null
              : () => _checkReserve(cancel: true),
          child: Text(kk ? 'Төлемнен бас тарту' : 'Отменить оплату'),
        ),
      ],
    );
  }

  String _cartPromoCode = '';
  int _bonusVersion = 0;
  int? _requestedBalance;
  bool _cartUseBonuses = false;
  _CartQuote? _cartQuote;
  String? _cartPromoError;
  String? _cartQuoteError;
  _CartStockRejection? _cartStockRejection;
  Object? _cartQuoteKey;
  int _cartQuoteRevision = 0;
  bool _cartQuoteLoading = false;
  bool _cartQuoteNeedsFulfillment = false;

  bool get _usesCartPanel => widget.onClose != null;
  late _LiveRefresh _popularLive;
  bool _popularVisible = false;
  bool _showSuggestions = false;
  bool _popularLoading = false;
  String? _popularScope;
  String _popularBranchId = '';
  List<_CartSuggestion> _popularProducts = const [];
  String _fulfillmentLabel = '';
  int _fulfillmentLoadRevision = 0;

  Future<void> _loadFulfillmentLabel() async {
    if (_usesCartPanel) return;
    final revision = ++_fulfillmentLoadRevision;
    String label = '';
    if (widget.orderType == 'delivery') {
      try {
        label =
            (await AddressRepository(
              api: widget.api,
            ).loadSelectedAddress())?.displayAddress ??
            '';
      } catch (_) {
        label = '';
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      label =
          prefs.getString('selected_bakery_location_${widget.orderType}') ??
          prefs.getString('selected_bakery_location') ??
          '';
    }
    if (mounted && revision == _fulfillmentLoadRevision) {
      setState(() => _fulfillmentLabel = label);
    }
  }

  void _updateOrdersState(VoidCallback update) => setState(update);

  @override
  void initState() {
    super.initState();
    _popularLive = _createPopularRefresh();
    appLanguageNotifier.addListener(_ensurePopularProducts);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_prepareCheckoutRestore());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<CartProvider>();
    final wasVisible = _popularVisible;
    _popularVisible = TickerMode.of(context);
    if (!_popularVisible) _showSuggestions = false;
    if (!wasVisible && _popularVisible) unawaited(_loadFulfillmentLabel());
    final changed = !identical(next, _cartProvider);
    if (changed) {
      _cartProvider?.removeListener(_restoreCheckoutIfReady);
      _cartProvider = next..addListener(_restoreCheckoutIfReady);
    }
    _queueCartQuote();
    if (changed || !wasVisible) unawaited(_checkReserve());
    if ((changed || !wasVisible) &&
        _popularVisible &&
        (next.items.isEmpty || _usesCartPanel)) {
      _ensurePopularProducts();
    }
  }

  @override
  void didUpdateWidget(covariant OrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderType != widget.orderType ||
        oldWidget.selectionRevision != widget.selectionRevision ||
        oldWidget.customer != widget.customer) {
      unawaited(_loadFulfillmentLabel());
      if (_popularVisible) _ensurePopularProducts();
    }
    if (oldWidget.customer != null &&
        oldWidget.customer?.id != widget.customer?.id) {
      _reserve = null;
      _resetCartOptions();
    }
    if (!identical(oldWidget.api, widget.api)) {
      _popularLive.dispose();
      _popularLive = _createPopularRefresh();
      _popularScope = null;
      _popularProducts = const [];
      if (_cartProvider?.items.isEmpty == true && TickerMode.of(context)) {
        _ensurePopularProducts();
      }
    }
    _queueCartQuote();
  }

  @override
  void dispose() {
    _popularLive.dispose();
    appLanguageNotifier.removeListener(_ensurePopularProducts);
    _cartProvider?.removeListener(_restoreCheckoutIfReady);
    _reserveTimer?.cancel();
    super.dispose();
  }

  Future<void> _prepareCheckoutRestore() async {
    if (!widget.restoreCheckout) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || prefs.getString('lastAppScreen') != 'checkout') return;
    _restoreCheckoutPending = true;
    _restoreCheckoutIfReady();
  }

  Future<void> _markMainScreen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastAppScreen', 'main');
  }

  void _restoreCheckoutIfReady() {
    final cart = _cartProvider;
    _queueCartQuote();
    if (mounted && cart?.items.isEmpty == true && TickerMode.of(context)) {
      _ensurePopularProducts();
    }
    if (!mounted ||
        !_restoreCheckoutPending ||
        _checkoutOpen ||
        cart == null ||
        !cart.isRestored) {
      return;
    }
    _restoreCheckoutPending = false;
    if (cart.items.isEmpty) {
      unawaited(_markMainScreen());
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openCheckout(context, cart));
    });
  }

  List<Map<String, dynamic>> _paymentItems(CartProvider cart) =>
      cart.items.values.map((item) => item.toOrderPayload()).toList();

  Future<void> _openCheckout(BuildContext context, CartProvider cart) async {
    if (cart.items.isEmpty || _checkoutOpen) return;
    FocusScope.of(context).unfocus();
    if (widget.customer == null || !widget.api.isAuthenticated) {
      final authenticated = await widget.onRequireAuth?.call() ?? false;
      if (!mounted || !authenticated) return;
      await Future<void>.delayed(Duration.zero);
      if (widget.customer == null || !widget.api.isAuthenticated) return;
    }
    _checkoutOpen = true;
    final checkoutCartRevision = cart.checkoutRevision;
    widget.api.trackEvent(
      'checkout_started',
      properties: {'items': cart.itemCount, 'total': cart.totalAmount},
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastAppScreen', 'checkout');
    bool? completed;
    String? paidOrderId;
    final scope = widget.api.sessionCacheScope;
    try {
      if (!context.mounted) return;
      final pending = await PendingForteOperationStore.resolveForCheckout(
        widget.api,
        cartRevision: checkoutCartRevision,
      );
      if (!context.mounted) return;
      if (cart.checkoutRevision != checkoutCartRevision) {
        throw ApiException('checkout_cart_changed'.tr);
      }
      final checkout = _CheckoutScreen(
        api: widget.api,
        total: cart.totalAmount,
        cartItems: _paymentItems(cart),
        pickupPreview: _usesCartPanel ? _PickupPreview.fromCart(cart) : null,
        cartRevision: checkoutCartRevision,
        initialCheckoutId: pending?.checkoutId,
        closeFlow: _usesCartPanel,
        initialPromoCode: pending == null && _usesCartPanel
            ? _cartPromoCode
            : null,
        initialUseBonuses: pending == null && _cartUseBonuses,
        initialCartQuote: pending != null
            ? null
            : _cartUseBonuses && _requestedBalance != null
            ? _cartQuote?.withBalance(_requestedBalance!)
            : _cartQuote,
        onSubmit: (details) async {
          if (cart.checkoutRevision != checkoutCartRevision) {
            throw ApiException('checkout_cart_changed'.tr);
          }
          var closed = false;
          final outcome = await _createOrder(cart, details, (id, wasClosed) {
            paidOrderId = id;
            closed = wasClosed;
          });
          if (!mounted || scope != widget.api.sessionCacheScope)
            return FortePaymentOutcome.pending;
          if (outcome == FortePaymentOutcome.failed && closed)
            return FortePaymentOutcome.closed;
          return outcome;
        },
      );
      completed = _usesCartPanel
          ? await showModalBottomSheet<bool>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: false,
              backgroundColor: _storefrontBackground,
              constraints: BoxConstraints(
                maxHeight:
                    MediaQuery.sizeOf(context).height -
                    max(
                      MediaQuery.viewPaddingOf(context).top + 12,
                      (MediaQuery.sizeOf(context).height * 0.08).clamp(
                        38.0,
                        72.0,
                      ),
                    ),
              ),
              routeSettings: const RouteSettings(name: 'checkout'),
              builder: (_) => checkout,
            )
          : await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                settings: const RouteSettings(name: 'checkout'),
                builder: (_) => checkout,
              ),
            );
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(localizeErrorMessage(error))),
        );
      }
    } finally {
      _checkoutOpen = false;
      if (mounted) unawaited(_checkReserve());
      await prefs.setString('lastAppScreen', 'main');
    }
    if (!context.mounted) return;
    if (completed == false) widget.onClose?.call();
    if (completed != true) {
      if (_popularVisible && cart.items.values.any((i) => i.isStopListed)) {
        try {
          await _loadPopularProducts();
        } catch (_) {}
        if (!mounted) return;
      }
      _queueCartQuote(force: true);
      return;
    }
    setState(_resetCartOptions);
    if (scope != widget.api.sessionCacheScope) return;
    widget.onClose?.call();
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CustomerOrdersScreen(api: widget.api, initialOrderId: paidOrderId),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, CartProvider cart) async {
    final shouldClear = await showDialog<bool>(
      context: context,
      animationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (dialogContext) => Dialog(
        backgroundColor: _storefrontBackground,
        insetPadding: const EdgeInsets.symmetric(horizontal: 38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BulkaRadii.control),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'cart_clear_title'.tr,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: _headingFont,
                  color: _textDark,
                  fontSize: BulkaTypeScale.title,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _bulkaYellow,
                        gradient: _bulkaGlassGradient,
                        borderRadius: BorderRadius.circular(BulkaRadii.card),
                      ),
                      child: TextButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              BulkaRadii.card,
                            ),
                          ),
                        ),
                        child: Text(
                          'cart_clear'.tr,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontFamily: _headingFont,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      style: TextButton.styleFrom(
                        foregroundColor: _textDark,
                        backgroundColor: const Color(0xFFF1F1F1),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(BulkaRadii.card),
                        ),
                      ),
                      child: Text(
                        'cancel_btn'.tr,
                        style: const TextStyle(
                          fontFamily: _headingFont,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (shouldClear == true) {
      cart.clear();
      if (mounted) {
        setState(_resetCartOptions);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final isEmpty = cart.items.isEmpty;
    if (_usesCartPanel &&
        isEmpty &&
        (!_showSuggestions || _popularProducts.isEmpty)) {
      return _compactEmptyCart(context);
    }

    return Scaffold(
      backgroundColor: _storefrontBackground,
      appBar: _usesCartPanel
          ? AppBar(
              primary: false,
              automaticallyImplyLeading: false,
              centerTitle: false,
              titleSpacing: 8,
              title: isEmpty
                  ? null
                  : TextButton(
                      onPressed: () => _confirmClear(context, cart),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'cart_clear'.tr,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
              actions: [
                IconButton(
                  onPressed: widget.onClose,
                  tooltip: 'close_tooltip'.tr,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: BulkaMotionSwitcher(
          duration: const Duration(milliseconds: 200),
          scale: 1,
          offset: Offset.zero,
          child: Semantics(
            container: true,
            label: 'basket_label'.tr,
            key: ValueKey(isEmpty ? 'cart-empty-body' : 'cart-items-body'),
            child: isEmpty
                ? _buildEmptyState(context)
                : _reserve?.cartRevision == cart.checkoutRevision
                ? _reservedCart(cart)
                : _buildCartItems(context, cart),
          ),
        ),
      ),
    );
  }

  void _resetCartOptions() {
    _showSuggestions = false;
    _cartPromoCode = '';
    _bonusVersion++;
    _requestedBalance = null;
    _cartUseBonuses = false;
    _queueCartQuote();
  }

  Widget _buildCartExtras(BuildContext context, CartProvider cart) {
    final productIds = cart.items.values.map((item) => item.id).toSet();
    final suggestions = _popularProducts
        .where((item) => !productIds.contains(item.id))
        .take(4)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (suggestions.isNotEmpty) ...[
          _CheckoutLabel('cart_add_to_order'.tr),
          const SizedBox(height: 10),
          SizedBox(
            height: 206,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: suggestions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final product = suggestions[index];
                return _CartPopularProductCard(
                  product: product,
                  onAdd: () => _addSuggestedProduct(product),
                  onTap: () => widget.onOpenProduct?.call(product.id),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
        ],
        _buildCartPromo(context),
        _buildCartQuoteFeedback(context),
        const SizedBox(height: 16),
        _CartSummaryRow(
          label: 'cart_products_subtotal'.tr,
          amount: _cartMoney(_cartQuote?.subtotal ?? cart.totalAmount),
        ),
        if ((_cartQuote?.discount ?? 0) > 0)
          _CartSummaryRow(
            label: 'checkout_discount'.tr,
            amount: '−${_cartMoney(_cartQuote!.discount)}',
          ),
        if (_cartUseBonuses && _requestedBalance != null)
          _CartSummaryRow(
            label: 'cart_bonus_to_spend'.tr,
            amount: _selectedBonus > 0
                ? '−${_cartMoney(_selectedBonus)}'
                : _cartMoney(0),
          ),
        if (widget.orderType == 'delivery' &&
            _cartStockRejection == null &&
            cart.items.values.every((item) => !item.isStopListed))
          _CartSummaryRow(
            label: 'checkout_delivery_fee'.tr,
            amount: _cartQuote?.deliveryFee == null
                ? widget.customer != null && widget.api.isAuthenticated
                      ? 'cart_quote_calculating'.tr
                      : 'cart_delivery_at_checkout'.tr
                : _cartQuote!.deliveryFee == 0
                ? 'checkout_delivery_free'.tr
                : _cartMoney(_cartQuote!.deliveryFee!),
          ),
      ],
    );
  }

  Widget _buildCartItems(BuildContext context, CartProvider cart) {
    final items = cart.items.values.toList();
    final rejected = _cartStockRejection;
    final rejectedId = rejected?.productIdIn(items);
    final unavailableNames = items
        .where((item) => item.isStopListed)
        .map((item) => item.name)
        .toSet();
    final unavailableName = unavailableNames.singleOrNull;
    final availabilityMessage =
        rejected?.message ??
        (unavailableName == null
            ? null
            : _CartStockRejection(productName: unavailableName).message);

    return Column(
      children: [
        if (!_usesCartPanel)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: IconButton(
              onPressed: () => _confirmClear(context, cart),
              tooltip: 'cart_clear'.tr,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ),
        Expanded(
          child: _AnimatedCartList(
            items: items,
            footer: _usesCartPanel ? _buildCartExtras(context, cart) : null,
            itemBuilder: (context, item) {
              final rejectedItem = item.id == rejectedId;
              final unavailable =
                  item.isStopListed || (rejectedItem && rejected!.outOfStock);
              return _CartProductRow(
                item: item,
                unavailable: unavailable,
                onDecrease: () => cart.setQuantity(
                  item.cartKey,
                  item.quantity - item.increment,
                ),
                onIncrease: unavailable || rejectedItem
                    ? null
                    : () => cart.setQuantity(
                        item.cartKey,
                        item.quantity + item.increment,
                      ),
              );
            },
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            bottom: _usesCartPanel
                ? BulkaLayout.safeBottomInset(context)
                : BulkaLayout.bottomNavigationExtent(context),
          ),
          child: _CartCheckoutBar(
            total: (_cartQuote?.total ?? cart.totalAmount) - _selectedBonus,
            compact: _usesCartPanel,
            hasUnavailableItems: unavailableNames.isNotEmpty,
            availabilityMessage: availabilityMessage,
            orderType: widget.orderType,
            fulfillmentLabel: _fulfillmentLabel,
            returnOrderType: widget.returnOrderType,
            onReturnToOrderType: widget.onReturnToOrderType,
            onChooseOrderType: widget.onChooseOrderType,
            onCheckout:
                unavailableNames.isNotEmpty ||
                    rejected != null ||
                    _cartPromoError != null ||
                    (_cartUseBonuses &&
                        (_requestedBalance == null ||
                            (_cartQuote == null &&
                                !_cartQuoteNeedsFulfillment))) ||
                    (_usesCartPanel &&
                        widget.orderType == 'delivery' &&
                        widget.customer != null &&
                        widget.api.isAuthenticated &&
                        (_cartQuoteLoading ||
                            _cartQuote?.deliveryFee == null &&
                                !_cartQuoteNeedsFulfillment))
                ? null
                : () => _openCheckout(context, cart),
          ),
        ),
      ],
    );
  }
}
