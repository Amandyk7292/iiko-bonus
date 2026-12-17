part of '../main.dart';

extension _CheckoutQuoteState on _CheckoutScreenState {
  bool _reuseCartDeliveryQuote() {
    final quote = widget.initialCartQuote;
    if (quote == null ||
        !_usesDelivery ||
        quote.sessionScope != widget.api.sessionCacheScope ||
        quote.promoCode != _appliedPromoCode ||
        DateTime.now().difference(quote.receivedAt) >=
            const Duration(seconds: 25) ||
        !_sameJsonValue(
          quote.deliveryAddress?.toOrderPayload(),
          _deliveryAddress?.toOrderPayload(),
        ) ||
        _asString(quote.raw['deliveryQuoteToken']).isEmpty)
      return false;
    final expiry = DateTime.tryParse(
      _asString(quote.raw['deliveryQuoteExpiresAt']),
    );
    if (expiry != null &&
        !expiry.isAfter(DateTime.now().add(const Duration(seconds: 10)))) {
      return false;
    }
    _updateCheckoutState(() {
      _discount = quote.discount;
      _bonusAvailable = quote.bonusAvailable;
      _quotedSubtotal = quote.subtotal;
      _quotedDeliveryFee = quote.deliveryFee;
      _bonusMaximum = quote.bonusMaximum;
      _bonusSpent = 0;
      _quotedTotal = quote.total;
      _recalculateBonusSelection();
      _deliveryQuoteToken = _asString(quote.raw['deliveryQuoteToken']);
      _deliveryAvailable = true;
      _deliveryAvailabilityChecked = true;
      _quoteValid = true;
      _lastQuotedKey = _currentQuoteKey;
    });
    _quoteFreshness?.cancel();
    _quoteFreshness = Timer(
      const Duration(seconds: 25) - DateTime.now().difference(quote.receivedAt),
      () {},
    );
    return true;
  }

  bool get _hasUnappliedPromo =>
      _promoController.text.trim() != _appliedPromoCode;

  bool get _hasCurrentQuote =>
      _canQuote &&
      _quoteValid &&
      _quotedTotal != null &&
      _quoteError == null &&
      _lastQuotedKey == _currentQuoteKey;

  bool get _canSubmit =>
      !_isSubmitting &&
      !_isManagingPaymentMethod &&
      !_isManagingPickupPhoto &&
      _selectedPaymentAvailable &&
      !_hasUnappliedPromo &&
      _hasCurrentQuote;

  // Bonus selection does not change merchandise prices or the delivery token.
  // The server still reserves and verifies the exact bonus amount at payment.
  String get _currentQuoteKey => jsonEncode({
    'customer': widget.api.sessionCacheScope,
    'items': widget.cartItems,
    'type': _orderType.wireValue,
    'branch': _usesDelivery ? null : _branch,
    'branchId': _usesDelivery ? null : _branchId,
    'address': _usesDelivery ? _deliveryAddress?.toOrderPayload() : null,
    'scheduledAt': _usesDelivery ? null : _scheduledSlot?.value,
    'promo': _appliedPromoCode,
  });

  void _recalculateBonusSelection() {
    final beforeBonuses = _quotedTotal == null
        ? null
        : _quotedTotal! + _bonusSpent;
    _bonusSpent = _useBonuses ? _bonusMaximum : 0;
    if (beforeBonuses != null) _quotedTotal = beforeBonuses - _bonusSpent;
  }

  void _showPromoFeedback() {
    ScaffoldMessenger.of(context).showSnackBar(
      bulkaSnackBar(
        content: Text(
          _appliedPromoCode.isNotEmpty
              ? 'checkout_promo_applied'.tr
              : 'checkout_price_checked'.tr,
        ),
      ),
    );
  }

  Future<void> _refreshQuote({
    bool showFeedback = false,
    bool allowDuringSubmission = false,
  }) {
    if (!mounted || !_canQuote || (_isSubmitting && !allowDuringSubmission)) {
      return Future<void>.value();
    }
    final key = _currentQuoteKey;
    if (_isQuoting) {
      _quotePending = _quotePending || key != _inflightQuoteKey;
      _quoteFeedbackPending = _quoteFeedbackPending || showFeedback;
      if (showFeedback) _updateCheckoutState(() => _isApplyingPromo = true);
      return _quoteFlight ?? Future<void>.value();
    }
    if (_quoteValid &&
        _lastQuotedKey == key &&
        _quoteFreshness?.isActive == true) {
      if (showFeedback) _showPromoFeedback();
      return Future<void>.value();
    }
    final revision = ++_quoteRevision;
    final flight = _fetchQuote(
      key: key,
      revision: revision,
      showFeedback: showFeedback,
      allowDuringSubmission: allowDuringSubmission,
    );
    _quoteFlight = flight;
    return flight;
  }

  Future<void> _fetchQuote({
    required String key,
    required int revision,
    required bool showFeedback,
    required bool allowDuringSubmission,
  }) async {
    _inflightQuoteKey = key;
    _updateCheckoutState(() {
      _isQuoting = true;
      _isApplyingPromo = showFeedback;
      _quoteError = null;
      if (_lastQuotedKey != key) _quoteValid = false;
    });
    try {
      final quote = await widget.api.quoteForteOrder(
        cartItems: widget.cartItems,
        useBonuses: _useBonuses,
        orderType: _orderType.wireValue,
        branch: _usesDelivery ? null : _branch,
        branchId: _usesDelivery ? null : _branchId,
        scheduledAt: _usesDelivery ? null : _scheduledSlot?.value,
        deliveryAddress: _usesDelivery ? _deliveryAddress : null,
        promoCode: _appliedPromoCode,
      );
      if (!mounted || revision != _quoteRevision || key != _currentQuoteKey) {
        return;
      }
      _updateCheckoutState(() {
        _discount = (quote['discount'] as num?)?.round() ?? 0;
        _bonusAvailable = (quote['bonusAvailable'] as num?)?.floor();
        final subtotal = (quote['subtotal'] as num?)?.round() ?? widget.total;
        _quotedSubtotal = subtotal;
        _quotedDeliveryFee = (quote['deliveryFee'] as num?)?.round();
        _bonusMaximum = _quoteBonusMaximum(quote, widget.total);
        _bonusSpent = (quote['bonusSpent'] as num?)?.floor() ?? 0;
        _quotedTotal = (quote['total'] as num?)?.round();
        _recalculateBonusSelection();
        _deliveryQuoteToken = quote['deliveryQuoteToken'] as String?;
        if (_usesDelivery) {
          _deliveryAvailable = true;
          _deliveryAvailabilityChecked = true;
        }
        _quoteValid = _quotedTotal != null;
        _lastQuotedKey = key;
      });
      _quoteFreshness?.cancel();
      _quoteFreshness = Timer(const Duration(seconds: 30), () {});
      if (showFeedback || (_quoteFeedbackPending && !_quotePending)) {
        _showPromoFeedback();
      }
    } catch (error) {
      if (mounted && revision == _quoteRevision && key == _currentQuoteKey) {
        _updateCheckoutState(() {
          _quoteError =
              _promoRejection(error) ??
              _checkoutCartRejection(error)?.message ??
              localizeErrorMessage(
                error,
                fallbackKey: _usesDelivery
                    ? 'checkout_delivery_estimate_unavailable'
                    : 'cart_quote_failed',
              );
          _quoteValid = false;
        });
      }
    } finally {
      if (mounted) {
        final repeat = _quotePending;
        final feedback = _quoteFeedbackPending;
        _quotePending = false;
        _quoteFeedbackPending = false;
        _inflightQuoteKey = null;
        _quoteFlight = null;
        _updateCheckoutState(() {
          _isQuoting = false;
          _isApplyingPromo = false;
        });
        if (repeat) {
          await _refreshQuote(
            showFeedback: feedback,
            allowDuringSubmission: allowDuringSubmission || _isSubmitting,
          );
        }
      }
    }
  }

  Future<void> _applyPromo() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    if (!_canQuote) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text('checkout_time_required'.tr)));
      return;
    }
    final code = _promoController.text.trim();
    if (code != _appliedPromoCode) {
      _updateCheckoutState(() {
        _appliedPromoCode = code;
        _quoteValid = false;
        _quoteRevision++;
      });
    }
    await _refreshQuote(showFeedback: true);
  }
}

class _CartStockRejection {
  const _CartStockRejection({this.productName, this.quantity});

  final String? productName;
  final String? quantity;

  bool get outOfStock => quantity == null || num.tryParse(quantity!) == 0;

  String get message {
    final name = productName;
    if (name == null) return 'checkout_cart_product_removed'.tr;
    final product = localizeCatalogName(name);
    final available = quantity;
    return available == null
        ? 'checkout_cart_product_unavailable'.trArgs({'product': product})
        : 'checkout_cart_product_quantity'.trArgs({
            'product': product,
            'quantity': available,
          });
  }

  String? productIdIn(Iterable<CartItem> items) {
    final name = productName;
    if (name == null) return null;
    String key(String value) =>
        _catalogCopyKey(_catalogCopies[_catalogCopyKey(value)]?['ru'] ?? value);
    final rejected = key(name);
    return items
        .where((item) => key(item.name) == rejected)
        .map((item) => item.id)
        .toSet()
        .singleOrNull;
  }
}

_CartStockRejection? _checkoutCartRejection(Object error) {
  if (error is! ApiException ||
      (error.statusCode != null && error.statusCode != 400)) {
    return null;
  }
  final message = error.message.trim();
  if (message == 'Один из товаров больше недоступен. Обновите корзину.') {
    return const _CartStockRejection();
  }
  final unavailable = RegExp(
    r'^«(.+)» сейчас недоступен\.?$',
  ).firstMatch(message);
  if (unavailable != null) {
    return _CartStockRejection(productName: unavailable[1]);
  }
  final stock = RegExp(
    r'^Недостаточно товара «(.+)»\. Доступно: (\d+(?:\.\d+)?)\.?$',
  ).firstMatch(message);
  if (stock != null) {
    return _CartStockRejection(productName: stock[1], quantity: stock[2]);
  }
  return null;
}
