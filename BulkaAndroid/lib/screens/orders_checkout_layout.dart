part of '../main.dart';

extension _CheckoutScreenLayout on _CheckoutScreenState {
  Widget _buildCheckoutScreen(BuildContext context) {
    final fixedBranch = widget.closeFlow && _branch.trim().isNotEmpty;
    final fixedAddress =
        widget.closeFlow && _deliveryAddress?.hasValidCoordinates == true;
    final shortBranch = _selectedBranchLocation?.name.trim();
    final branchLabel = fixedBranch
        ? (shortBranch?.isNotEmpty == true
              ? shortBranch!
              : _branch.split(', ').first.trim())
        : _branch;
    if (_preferencesReady && _pickupSheet) {
      return _buildPickupSheet(context, branchLabel, fixedBranch);
    }
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        toolbarHeight: BulkaLayout.appBarHeight(context),
        centerTitle: true,
        backgroundColor: _storefrontBackground,
        title: widget.closeFlow ? null : _BulkaPageTitle('checkout_title'.tr),
        leading: widget.closeFlow ? const BackButton() : null,
        actions: [
          if (widget.closeFlow)
            IconButton(
              onPressed: _isSubmitting
                  ? null
                  : () => Navigator.pop(context, false),
              tooltip: 'close_tooltip'.tr,
              icon: const Icon(Icons.close_rounded),
            )
          else
            const SizedBox(width: BulkaLayout.appBarSideSlot),
        ],
      ),
      body: !_preferencesReady
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.closeFlow)
                    _CheckoutSteps(
                      addressComplete: _usesDelivery
                          ? _deliveryAddress?.hasValidCoordinates == true
                          : _branch.trim().isNotEmpty,
                      timeComplete: _usesDelivery || _scheduledSlot != null,
                    ),
                  if (_onlineOrderingDisabled) ...[
                    const SizedBox(height: 14),
                    const _OnlineOrderingDisabledNotice(),
                  ],
                  if (_deliveryUnavailable) ...[
                    const SizedBox(height: 10),
                    const _CheckoutDeliveryUnavailable(),
                  ],
                  if (!widget.closeFlow) const SizedBox(height: 28),
                  if (_usesDelivery) ...[
                    _CheckoutLabel(
                      'checkout_delivery_address'.tr,
                      required: true,
                    ),
                    const SizedBox(height: 10),
                    _CheckoutField(
                      label:
                          _deliveryAddress?.displayAddress ??
                          'checkout_select_delivery_address'.tr,
                      icon: Icons.location_on_outlined,
                      onTap: fixedAddress || _isSelectingAddress
                          ? null
                          : _selectDeliveryAddress,
                      loading: _isSelectingAddress,
                      readOnly: fixedAddress,
                    ),
                  ] else ...[
                    _CheckoutLabel('checkout_branch'.tr, required: true),
                    const SizedBox(height: 10),
                    _CheckoutField(
                      label: branchLabel.isEmpty
                          ? 'checkout_select_branch'.tr
                          : branchLabel,
                      icon: Icons.storefront_outlined,
                      onTap:
                          fixedBranch ||
                              _isSelectingBranch ||
                              _isSubmitting ||
                              _pickupPhotoLocked
                          ? null
                          : _selectBranch,
                      loading: _isSelectingBranch,
                      readOnly: fixedBranch,
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (!widget.closeFlow) ..._promoFields(),
                  if (!_usesDelivery) ...[
                    const SizedBox(height: 26),
                    _CheckoutLabel(
                      'checkout_select_pickup_time'.tr,
                      required: true,
                    ),
                    const SizedBox(height: 10),
                      _CheckoutField(
                        label:
                            _scheduledSlot?.label ?? 'checkout_select_time'.tr,
                        icon: Icons.calendar_month_outlined,
                        onTap: _isSelectingTime ? null : _selectScheduledTime,
                        loading: false,
                      ),
                  ],
                  if (widget.closeFlow && !_onlineOrderingDisabled) ...[
                    if (!_usesDelivery) const SizedBox(height: 24),
                    _CheckoutLabel('checkout_payment_title'.tr),
                    const SizedBox(height: 10),
                    _buildPaymentOptions(),
                  ],
                  if (!widget.closeFlow && !_onlineOrderingDisabled) ...[
                    const SizedBox(height: 24),
                    _buildBonusSwitch(),
                  ],
                  if (!_usesDelivery && !_onlineOrderingDisabled) ...[
                    _buildPickupPhotoSection(context),
                  ],
                  const SizedBox(height: 28),
                  _CheckoutLabel('checkout_comment'.tr),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('checkout-comment-input'),
                    controller: _commentController,
                    minLines: widget.closeFlow ? 2 : 4,
                    maxLines: 6,
                    decoration: InputDecoration(
                      hintText: 'checkout_comment_hint'.tr,
                      alignLabelWithHint: true,
                    ),
                  ),
                  if (widget.closeFlow) ...[
                    const SizedBox(height: 20),
                    _buildOrderSummary(),
                  ],
                ],
              ),
            ),
      bottomNavigationBar: !_preferencesReady
          ? null
          : _buildCheckoutBottomBar(context),
    );
  }

  List<Widget> _promoFields() => [
    _CheckoutLabel('checkout_promo'.tr),
    const SizedBox(height: 10),
    SizedBox(
      height: 58,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('checkout-promo-input'),
              controller: _promoController,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(hintText: 'checkout_enter_code'.tr),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 126,
            child: FilledButton(
              key: const ValueKey('checkout-apply-promo'),
              onPressed:
                  (_promoController.text.trim().isEmpty &&
                          !_hasUnappliedPromo) ||
                      _isApplyingPromo ||
                      _isSubmitting
                  ? null
                  : _applyPromo,
              style: FilledButton.styleFrom(
                backgroundColor: _bulkaYellow,
                foregroundColor: _textDark,
                disabledBackgroundColor: _almond.withValues(alpha: 0.5),
              ),
              child: _isApplyingPromo
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('checkout_apply'.tr, maxLines: 1),
                    ),
            ),
          ),
        ],
      ),
    ),
  ];

  Widget _buildOrderSummary() {
    final quoteReady = _hasCurrentQuote;
    String money(int amount) => '${_formatCartMoney(amount)} ₸';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CheckoutLabel('checkout_order_summary'.tr),
        const SizedBox(height: 10),
        _CartSummaryRow(
          label: 'cart_products_subtotal'.tr,
          amount: money(
            quoteReady ? _quotedSubtotal ?? widget.total : widget.total,
          ),
        ),
        if (quoteReady && _discount > 0)
          _CartSummaryRow(
            label: 'checkout_discount'.tr,
            amount: '−${money(_discount)}',
          ),
        if (quoteReady && _bonusSpent > 0)
          _CartSummaryRow(
            label: 'checkout_bonus_spent'.tr,
            amount: '−${money(_bonusSpent)}',
          ),
        if (_usesDelivery)
          _CartSummaryRow(
            label: 'checkout_delivery_fee'.tr,
            amount: quoteReady && _quotedDeliveryFee != null
                ? money(_quotedDeliveryFee!)
                : '—',
          ),
        const Divider(),
        _CartSummaryRow(
          label: 'checkout_total'.tr,
          amount: quoteReady ? money(_quotedTotal!) : '—',
        ),
      ],
    );
  }
}
