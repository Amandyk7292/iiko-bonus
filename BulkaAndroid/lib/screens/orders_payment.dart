part of '../main.dart';

extension _OrdersPayment on _OrdersScreenState {
  Future<FortePaymentOutcome> _createOrder(
    CartProvider cart,
    _CheckoutDetails details,
    void Function(String?, bool) record,
  ) async {
    if (cart.items.isEmpty) return FortePaymentOutcome.failed;
    final cartRevision = cart.checkoutRevision;
    await cart.persisted;
    final items = cart.items.values
        .map((item) => item.toOrderPayload())
        .toList();
    final result = await widget.api.createFortePayment(
      paymentMethod: details.paymentMethod,
      expectedTotal: details.expectedTotal,
      cartItems: items,
      orderType: details.orderType.wireValue,
      branch: details.branch,
      branchId: details.branchId,
      scheduledAt: details.scheduledAt,
      deliveryAddress: details.deliveryAddress,
      checkoutId: details.checkoutId,
      savedPaymentMethodId: details.savedPaymentMethodId,
      useNewCard: details.useNewCard,
      useBonuses: details.useBonuses,
      expectedBonusSpent: details.bonusSpent,
      deliveryQuoteToken: details.deliveryQuoteToken,
      promoCode: details.promoCode,
      comment: details.comment,
      pickupPhotoId: details.pickupPhotoId,
    );
    final operationId = (result['operationId'] ?? '').toString();
    if (operationId.isEmpty) {
      throw ApiException('checkout_operation_missing'.tr);
    }
    final orderId = result['orderId']?.toString();
    record(orderId, false);
    final status = _asString(result['paymentStatus']).toLowerCase();
    if (status == 'paid') {
      // Clear the purchased cart before retiring its recovery record. A crash
      // between these writes cannot apply this payment to a new cart.
      if (cart.checkoutRevision == cartRevision) await cart.clearAndWait();
      await PendingForteOperationStore.clear(
        widget.api,
        expectedCheckoutId: details.checkoutId,
      );
      return FortePaymentOutcome.paid;
    }
    if (isTerminalForteFailure(status)) {
      await PendingForteOperationStore.clear(
        widget.api,
        expectedCheckoutId: details.checkoutId,
      );
      return FortePaymentOutcome.failed;
    }
    final forteRedirectUrl = (result['redirectUrl'] ?? '').toString();
    if (forteRedirectUrl.isEmpty) {
      throw ApiException('forte_checkout_invalid'.tr);
    }
    // Persist the provider operation before opening the web checkout. If the
    // app is killed or the hosted page is closed, the next attempt can resume
    // this operation instead of creating another order.
    await PendingForteOperationStore.save(
      widget.api,
      operationId: operationId,
      checkoutId: details.checkoutId,
      cartRevision: cartRevision,
    );
    if (!mounted) return FortePaymentOutcome.pending;
    final paymentResult = await Navigator.of(context).push<FortePaymentResult>(
      MaterialPageRoute(
        builder: (_) => FortePaymentScreen(
          api: widget.api,
          operationId: operationId,
          redirectUrl: forteRedirectUrl,
          checkoutId: details.checkoutId,
        ),
      ),
    );
    record(orderId, paymentResult?.closedCart == true);
    if (paymentResult?.paid == true) {
      if (cart.checkoutRevision == cartRevision) await cart.clearAndWait();
      await PendingForteOperationStore.clear(
        widget.api,
        expectedCheckoutId: details.checkoutId,
      );
    }
    return paymentResult?.outcome ?? FortePaymentOutcome.pending;
  }
}

extension _CheckoutPaymentOptions on _CheckoutScreenState {
  Widget _buildPaymentOptions() => _CheckoutSavedCardsPanel(
    compact: true,
    pickupRow: _pickupSheet,
    busy: _isSubmitting,
    onBusyChanged: (busy) {
      if (!mounted || _isManagingPaymentMethod == busy) return;
      _updateCheckoutState(() => _isManagingPaymentMethod = busy);
    },
    active: !_usePersonalAccount,
    api: widget.api,
    available: _forteAvailable,
    selectedMethodId: _selectedPaymentMethodId,
    newCardSelected: _usesNewCard,
    onSelectNewCard: _selectNewCard,
    accountRefreshRevision: _accountRefreshRevision,
    onPersonalAccountChanged: (account) {
      final available =
          account?['enabled'] == true && account?['blocked'] != true;
      final balance = account == null ? null : _asDouble(account['balance']);
      final canTopUp = available && account?['canTopUp'] == true;
      if (_personalAccountAvailable == available &&
          _personalAccountBalance == balance &&
          _personalAccountCanTopUp == canTopUp) {
        return;
      }
      _updateCheckoutState(() {
        _personalAccountAvailable = available;
        _personalAccountBalance = balance;
        _personalAccountCanTopUp = canTopUp;
      });
    },
    onSelectPersonalAccount: () {
      if (_isSubmitting) return;
      _updateCheckoutState(() => _usePersonalAccount = true);
    },
    onDefaultResolved: (methodId) {
      if (_selectedPaymentMethodId == methodId && _savedCardsResolved) return;
      _updateCheckoutState(() {
        _selectedPaymentMethodId = methodId;
        _savedCardsResolved = true;
      });
    },
    onSelect: (methodId) {
      if (_isSubmitting) return;
      _updateCheckoutState(() {
        _selectedPaymentMethodId = methodId;
        _payWithNewCard = false;
        _usePersonalAccount = false;
      });
    },
    onActivate: () {
      _selectNewCard();
    },
    onRetryAvailability: () => unawaited(_loadPaymentAvailability()),
  );

  void _selectNewCard() {
    if (_isSubmitting || _forteAvailable != true) return;
    _updateCheckoutState(() {
      _payWithNewCard = true;
      _usePersonalAccount = false;
    });
  }

  Future<void> _topUpShortfall(int amount) async {
    if (_isSubmitting || amount != _shortfallTopupAmount) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PersonalAccountScreen(
          api: widget.api,
          initialBalance: _personalAccountBalance,
          checkoutTopupAmount: amount,
        ),
      ),
    );
    if (mounted) _updateCheckoutState(() => _accountRefreshRevision++);
  }
}

