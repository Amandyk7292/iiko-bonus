part of '../main.dart';

class _CartQuote {
  _CartQuote(
    Map<String, dynamic> quote,
    int fallbackSubtotal, {
    this.deliveryAddress,
    DateTime? originalTime,
    required this.sessionScope,
  }) : raw = Map<String, dynamic>.of(quote),
       receivedAt = originalTime ?? DateTime.now(),
       subtotal = (quote['subtotal'] as num?)?.round() ?? fallbackSubtotal,
       discount = (quote['discount'] as num?)?.round() ?? 0,
       deliveryFee = (quote['deliveryFee'] as num?)?.round(),
       bonusAvailable = (quote['bonusAvailable'] as num?)?.floor(),
       bonusMaximum = _quoteBonusMaximum(quote, fallbackSubtotal),
       total = (quote['total'] as num).round(),
       promoCode = _normalizeCartPromo(_asString(quote['promoCode']));

  final int subtotal, discount, bonusMaximum, total;
  final int? bonusAvailable, deliveryFee;
  final String promoCode;
  final Map<String, dynamic> raw;
  final DeliveryAddress? deliveryAddress;
  final String? sessionScope;
  final DateTime receivedAt;

  _CartQuote withBalance(int balance) => _CartQuote(
    {...raw, 'bonusMaximum': balance, 'bonusAvailable': balance},
    subtotal,
    sessionScope: sessionScope,
    deliveryAddress: deliveryAddress,
    originalTime: receivedAt,
  );

  int totalWithBonuses(bool enabled) => total - (enabled ? bonusMaximum : 0);
}

int _quoteBonusMaximum(Map<String, dynamic> quote, int fallbackSubtotal) {
  final subtotal = (quote['subtotal'] as num?)?.round() ?? fallbackSubtotal;
  final discount = (quote['discount'] as num?)?.round() ?? 0;
  return max(
    0,
    min(
      (quote['bonusMaximum'] as num?)?.floor() ?? 0,
      min(
        (quote['bonusAvailable'] as num?)?.floor() ?? 0,
        (subtotal - discount) * 30 ~/ 100,
      ),
    ),
  );
}

String _cartMoney(int amount) => '${_formatCartMoney(amount)} ₸';

String _normalizeCartPromo(String code) => code.trim().toUpperCase();

String? _promoRejection(Object? error) {
  if (error is! ApiException) return null;
  final statusKey = switch (error.code) {
    'PROMO_DELIVERY_ONLY' => 'checkout_promo_delivery_only',
    'PROMO_DISABLED' => 'cart_promo_disabled',
    'PROMO_NOT_STARTED' => 'cart_promo_not_started',
    'PROMO_EXPIRED' => 'cart_promo_expired',
    _ => null,
  };
  if (statusKey != null) return statusKey.tr;
  final message = error.message.toLowerCase();
  final minimum = RegExp(
    r'^промокод действует от (?:суммы )?([0-9]+) ₸',
  ).firstMatch(message);
  if (minimum != null) {
    return 'cart_promo_minimum'.trArgs({'amount': minimum.group(1)!});
  }
  final key = switch (message) {
    'промокод не действует в выбранном филиале' => 'cart_promo_branch',
    'этот промокод предназначен другому клиенту' => 'cart_promo_audience',
    'лимит использования промокода исчерпан' => 'cart_promo_limit',
    'вы уже использовали этот промокод' => 'cart_promo_used',
    'промокод настроен некорректно' ||
    'промокод не найден или больше не действует' => 'cart_promo_inactive',
    _ => null,
  };
  return key?.tr;
}

Future<String> _pricingTime(
  BulkaApiClient api,
  String branchId,
  String orderType,
  List<Map<String, dynamic>> items,
) async {
  final slots = await api.getFulfillmentSlots(
    branchId: branchId,
    orderType: orderType,
    days: 1,
    productIds: items.map((item) => _asString(item['id'])).toSet().toList(),
  );
  // This slot prices the basket. Checkout asks for the customer's time.
  final scheduledAt = slots
      .where((slot) => slot.remaining > 0)
      .firstOrNull
      ?.startsAt
      .toIso8601String();
  if (scheduledAt == null) {
    throw ApiException(
      'cart_quote_no_pickup_time'.tr,
      code: 'CART_QUOTE_MISSING_FULFILLMENT',
    );
  }
  return scheduledAt;
}

extension _OrdersCartQuote on _OrdersScreenState {
  int get _selectedBonus {
    if (!_cartUseBonuses || _requestedBalance == null) return 0;
    final subtotal = _cartQuote?.subtotal ?? _cartProvider?.totalAmount ?? 0;
    final discount = _cartQuote?.discount ?? 0;
    return min(_requestedBalance!, max(0, (subtotal - discount) * 30 ~/ 100));
  }

  Future<void> _toggleCartBonus(bool enabled) async {
    final version = ++_bonusVersion;
    final api = widget.api;
    final session = api.sessionCacheScope;
    final customer = widget.customer?.id;
    _updateOrdersState(() {
      _cartUseBonuses = enabled;
      _requestedBalance = null;
    });
    if (!enabled) return;
    bool current() =>
        mounted &&
        version == _bonusVersion &&
        identical(api, widget.api) &&
        api.sessionCacheScope == session &&
        widget.customer?.id == customer;
    try {
      final available = await api.checkoutBonusBalance();
      if (current()) _updateOrdersState(() => _requestedBalance = available);
    } catch (error) {
      if (!current()) return;
      _updateOrdersState(() => _cartUseBonuses = false);
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('cart_quote_failed'.tr)));
    }
  }

  Future<String?> _queueCartQuote({
    bool force = false,
    String? newPromo,
  }) async {
    if (!mounted || !_usesCartPanel) return null;
    final cart = _cartProvider;
    final api = widget.api;
    final orderType = widget.orderType;
    final code = _normalizeCartPromo(newPromo ?? _cartPromoCode);
    final applyingPromo = newPromo != null;
    final canQuote =
        _popularVisible &&
        !_checkoutOpen &&
        widget.customer != null &&
        api.isAuthenticated &&
        cart?.items.isNotEmpty == true &&
        cart!.items.values.every((item) => !item.isStopListed);
    final scope = (
      api: api,
      customer: widget.customer?.id,
      session: api.sessionCacheScope,
      type: orderType,
      selection: widget.selectionRevision,
      cart: cart?.checkoutRevision,
      contents: jsonEncode(
        cart?.items.values
            .map(
              (item) => {
                'item': item.toOrderPayload(),
                'price': item.price,
                'unavailable': item.isStopListed,
              },
            )
            .toList(),
      ),
      active: canQuote,
    );
    final key = (scope: scope, code: _cartPromoCode);
    final sameQuote = key == _cartQuoteKey;
    if (applyingPromo &&
        sameQuote &&
        canQuote &&
        _cartQuote?.promoCode == code) {
      return null;
    }
    if (!force && key == _cartQuoteKey) return null;
    // Background refreshes compare the committed code until an apply succeeds.
    final revision = ++_cartQuoteRevision;
    _updateOrdersState(() {
      if (!applyingPromo || !sameQuote) _cartQuote = null;
      if (!canQuote && applyingPromo) _cartPromoCode = code;
      _cartQuoteKey = (scope: scope, code: _cartPromoCode);
      _cartPromoError = null;
      _cartQuoteError = null;
      _cartStockRejection = null;
      _cartQuoteNeedsFulfillment = false;
      _cartQuoteLoading = canQuote;
    });
    if (!canQuote) return null;
    final items = _paymentItems(cart);
    final subtotal = cart.totalAmount;
    await Future<void>.delayed(Duration.zero);
    if (!mounted || revision != _cartQuoteRevision) {
      return applyingPromo ? 'checkout_cart_changed'.tr : null;
    }
    return _loadCartQuote(
      api,
      orderType,
      code,
      items,
      subtotal,
      revision,
      scope: scope,
      applyingPromo: applyingPromo,
    );
  }

  Future<String?> _loadCartQuote(
    BulkaApiClient api,
    String orderType,
    String code,
    List<Map<String, dynamic>> items,
    int subtotal,
    int revision, {
    required Object scope,
    required bool applyingPromo,
  }) async {
    final session = api.sessionCacheScope;
    bool isCurrent() =>
        mounted &&
        identical(api, widget.api) &&
        revision == _cartQuoteRevision &&
        session == widget.api.sessionCacheScope;
    String? promoError;
    _CartQuote? quote;
    String? quoteError;
    _CartStockRejection? stockRejection;
    bool needsFulfillment = false;
    Future<_CartQuote> Function()? deliveryQuote;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!isCurrent())
        return applyingPromo ? 'checkout_cart_changed'.tr : null;
      final delivery = orderType == 'delivery';
      String? branchId;
      String? branch;
      String? scheduledAt;
      DeliveryAddress? address;
      if (delivery) {
        address = await AddressRepository(
          api: api,
        ).loadSelectedAddress(preferCached: true);
        if (address?.hasValidCoordinates != true) {
          throw ApiException(
            'cart_quote_choose_address'.tr,
            code: 'CART_QUOTE_MISSING_FULFILLMENT',
          );
        }
      } else {
        branchId = prefs
            .getString('selected_bakery_location_id_pickup')
            ?.trim();
        branch = prefs.getString('selected_bakery_location_pickup')?.trim();
        if (prefs.getString('selected_order_type') == 'pickup') {
          if (branchId?.isNotEmpty != true) {
            branchId = prefs.getString('selected_bakery_location_id')?.trim();
          }
          if (branch?.isNotEmpty != true) {
            branch = prefs.getString('selected_bakery_location')?.trim();
          }
        }
        if (branchId?.isNotEmpty != true && branch?.isNotEmpty == true) {
          final locations = await api.getFulfillmentLocations();
          branchId = locations
              .where(
                (location) =>
                    location.pickupEnabled && location.displayLabel == branch,
              )
              .firstOrNull
              ?.id;
        }
        if (branchId?.isNotEmpty != true) {
          throw ApiException(
            'cart_quote_choose_branch'.tr,
            code: 'CART_QUOTE_MISSING_FULFILLMENT',
          );
        }
        if (!isCurrent())
          return applyingPromo ? 'checkout_cart_changed'.tr : null;
        scheduledAt = await _pricingTime(api, branchId!, orderType, items);
      }
      if (!isCurrent())
        return applyingPromo ? 'checkout_cart_changed'.tr : null;
      Future<_CartQuote> fetch(String promo, {bool preview = true}) async =>
          _CartQuote(
            await api.quoteForteOrder(
              cartItems: items,
              orderType: orderType,
              branch: branch,
              branchId: branchId,
              scheduledAt: scheduledAt,
              deliveryAddress: address,
              promoCode: promo,
              promotionPreview: preview && (!delivery || promo.isNotEmpty),
            ),
            subtotal,
            deliveryAddress: address,
            sessionScope: session,
          );
      try {
        quote = await fetch(code);
        if (code.isNotEmpty && quote.promoCode.isEmpty) {
          promoError = 'cart_promo_inactive'.tr;
        }
      } catch (error) {
        if (!isCurrent())
          return applyingPromo ? 'checkout_cart_changed'.tr : null;
        promoError = code.isEmpty ? null : _promoRejection(error);
        if (promoError == null) rethrow;
        if (!applyingPromo) quote = await fetch('');
      }
      if (delivery &&
          code.isNotEmpty &&
          quote != null &&
          quote.deliveryFee == null) {
        final applied = quote.promoCode;
        deliveryQuote = () => fetch(applied, preview: false);
      }
    } catch (error) {
      stockRejection = _checkoutCartRejection(error);
      needsFulfillment =
          error is ApiException &&
          error.code == 'CART_QUOTE_MISSING_FULFILLMENT';
      quoteError =
          error is ApiException &&
              error.code == 'CART_QUOTE_MISSING_FULFILLMENT'
          ? error.message
          : stockRejection?.message ??
                localizeErrorMessage(error, fallbackKey: 'cart_quote_failed');
    }
    if (!isCurrent()) return applyingPromo ? 'checkout_cart_changed'.tr : null;
    final failure = promoError ?? quoteError;
    if (applyingPromo && failure != null && stockRejection == null) {
      _updateOrdersState(() => _cartQuoteLoading = false);
      if (_cartQuote == null) unawaited(_queueCartQuote(force: true));
      return failure;
    }
    _updateOrdersState(() {
      _cartQuote = quote;
      if ((applyingPromo && failure == null) || promoError != null) {
        _cartPromoCode = quote?.promoCode ?? '';
      }
      _cartQuoteKey = (scope: scope, code: _cartPromoCode);
      _cartPromoError = promoError;
      _cartQuoteError = quoteError;
      _cartStockRejection = stockRejection;
      _cartQuoteNeedsFulfillment = needsFulfillment;
      _cartQuoteLoading = false;
    });
    if (stockRejection != null) _ensurePopularProducts();
    if (deliveryQuote != null) {
      unawaited(() async {
        try {
          final completed = await deliveryQuote!();
          if (!isCurrent()) return;
          _updateOrdersState(() {
            _cartQuote = completed;
            _cartQuoteError = null;
          });
        } catch (error) {
          if (!isCurrent()) return;
          final stockRejection = _checkoutCartRejection(error);
          _updateOrdersState(() {
            _cartStockRejection = stockRejection;
            if (stockRejection != null) _cartQuote = null;
            _cartQuoteError =
                stockRejection?.message ??
                localizeErrorMessage(error, fallbackKey: 'cart_quote_failed');
          });
          if (stockRejection != null) _ensurePopularProducts();
        }
      }());
    }
    return failure;
  }

  Widget _buildCartPromo(BuildContext context) {
    final code = _cartQuote?.promoCode ?? '';
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(BulkaRadii.control),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Image.asset(
                'assets/illustrations/cart-discount-percent.webp',
                width: 64,
                height: 64,
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _openCartPromo,
                    style: TextButton.styleFrom(
                      backgroundColor: const Color(0xFFF2F3F5),
                      foregroundColor: scheme.onSurface,
                      minimumSize: const Size(0, BulkaTouch.button),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontFamily: _headingFont,
                        fontSize: BulkaTypeScale.body,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(
                      code.isEmpty
                          ? 'cart_promo_apply'.tr
                          : 'cart_promo_confirmed'.trArgs({'code': code}),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                if (_cartPromoCode.isNotEmpty)
                  IconButton(
                    tooltip: 'cart_remove_promo'.tr,
                    onPressed: () {
                      _cartPromoCode = '';
                      unawaited(_queueCartQuote());
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCartPromo() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    sheetAnimationStyle: BulkaMotion.reduced(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (context) => _CartPromoSheet(
      initialCode: _cartPromoCode,
      onApply: (code) => _queueCartQuote(force: true, newPromo: code),
    ),
  );

  Widget _buildCartQuoteFeedback(BuildContext context) {
    final bonusMaximum = _selectedBonus;
    final customer = widget.customer;
    final signedIn = customer != null && widget.api.isAuthenticated;
    final hasPromo = _cartPromoCode.isNotEmpty;
    final promoMessage =
        _cartPromoError ??
        (hasPromo && _cartQuoteLoading
            ? 'cart_promo_checking'.tr
            : hasPromo && !signedIn
            ? 'cart_promo_sign_in'.tr
            : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (promoMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                promoMessage,
                style: TextStyle(
                  color: _cartPromoError == null
                      ? context.bulkaColors.mutedText
                      : context.bulkaColors.danger,
                  fontSize: BulkaTypeScale.bodySmall,
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _CheckoutBonusSwitch(
            cart: true,
            enabled: signedIn && _cartUseBonuses,
            available: signedIn
                ? _requestedBalance ?? customer.balance.floor()
                : null,
            maximum: bonusMaximum,
            busy: !signedIn,
            pending: !_cartUseBonuses || _requestedBalance == null,
            onChanged: _toggleCartBonus,
          ),
        ),
        if (_cartQuoteError case final error? when _cartStockRejection == null)
          Row(
            children: [
              Expanded(child: Text(error)),
              IconButton(
                tooltip: 'cart_quote_retry'.tr,
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => _queueCartQuote(force: true),
              ),
            ],
          ),
      ],
    );
  }
}

class _CartPromoSheet extends StatefulWidget {
  const _CartPromoSheet({required this.initialCode, required this.onApply});

  final String initialCode;
  final Future<String?> Function(String) onApply;

  @override
  State<_CartPromoSheet> createState() => _CartPromoSheetState();
}

class _CartPromoSheetState extends State<_CartPromoSheet> {
  late final _controller = TextEditingController(text: widget.initialCode);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final code = _controller.text.trim();
    if (_busy || code.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onApply(code);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _CheckoutLabel('cart_promo_enter'.tr)),
              IconButton(
                tooltip: 'close_tooltip'.tr,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('cart-promo-input'),
            controller: _controller,
            autofocus: true,
            readOnly: _busy,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _apply(),
            decoration: InputDecoration(
              labelText: 'checkout_promo'.tr,
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          GradientButton(
            onPressed: _busy || _controller.text.trim().isEmpty ? null : _apply,
            child: Text(
              _busy ? 'cart_promo_checking'.tr : 'cart_promo_apply'.tr,
            ),
          ),
        ],
      ),
    ),
  );
}
