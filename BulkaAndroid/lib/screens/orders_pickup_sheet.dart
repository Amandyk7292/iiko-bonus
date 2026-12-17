part of '../main.dart';

const _pickupCanvas = Color(0xFFF4EFE7);
const _pickupTint = Color(0xFFF6F2EB);
const _pickupMuted = Color(0xFF806C5C);
const _pickupDivider = Divider(
  height: 1,
  thickness: 1,
  color: Color(0xFFEADDCF),
);
const _pickupBold = TextStyle(
  fontFamily: _headingFont,
  color: _textDark,
  fontSize: 14,
  fontWeight: FontWeight.w700,
  height: 1.35,
);
const _pickupCaption = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w500,
  color: _pickupMuted,
  height: 1.4,
);

// Snapshot UI text separately from the signed checkout payload.
class _PickupPreview {
  _PickupPreview.fromCart(CartProvider cart)
    : count = cart.itemCount,
      image = cart.items.values.first.imageUrl.trim(),
      names = cart.items.values
          .map((item) => item.name)
          .toList(growable: false);

  final int count;
  final String image;
  final List<String> names;

  String get caption {
    final key = switch (count % 100) {
      >= 11 && <= 14 => 'pickup_item_many',
      _ when count % 10 == 1 => 'pickup_item_one',
      _ when count % 10 >= 2 && count % 10 <= 4 => 'pickup_item_few',
      _ => 'pickup_item_many',
    };
    return "${_formatCartMoney(count)} ${key.tr} · ${'checkout_pickup'.tr}";
  }
}

class _PickupChoice extends StatelessWidget {
  const _PickupChoice({
    super.key,
    this.actionKey,
    required this.title,
    required this.value,
    required this.icon,
    required this.onTap,
    this.loading = false,
  });

  final Key? actionKey;
  final String title;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: actionKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: _pickupTint,
              child: Icon(icon, color: _textDark, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _pickupCaption),
                  const SizedBox(height: 3),
                  Text(value, style: _pickupBold),
                ],
              ),
            ),
            if (loading)
              const SizedBox.square(
                dimension: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                color: _textDark,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

extension _PickupSheetLayout on _CheckoutScreenState {
  Widget _card(Widget child, {EdgeInsets padding = const EdgeInsets.all(16)}) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: Padding(padding: padding, child: child),
    );
  }

  Widget _pickupSummary(_PickupPreview preview) {
    final ready = _hasCurrentQuote;
    // The cart already priced this basket. Only a fresh checkout quote can enable payment.
    final cart = widget.initialCartQuote;
    final initial =
        cart != null &&
            cart.sessionScope == widget.api.sessionCacheScope &&
            cart.deliveryAddress == null &&
            cart.promoCode == _appliedPromoCode &&
            _quoteError == null
        ? cart
        : null;
    final total = ready
        ? _quotedTotal!
        : initial?.totalWithBonuses(_useBonuses) ?? widget.total;
    final subtotal =
        (ready ? _quotedSubtotal : initial?.subtotal) ?? widget.total;
    final discount = ready ? _discount : initial?.discount ?? 0;
    final spent = ready
        ? _bonusSpent
        : _useBonuses
        ? initial?.bonusMaximum ?? 0
        : 0;
    final details = discount > 0 || spent > 0;
    const fallback = ColoredBox(
      color: _pickupTint,
      child: Center(
        child: Icon(
          Icons.bakery_dining_outlined,
          size: 38,
          color: _pickupMuted,
        ),
      ),
    );
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: MediaQuery.sizeOf(context).width < 360 ? 80 : 106,
                  child: preview.image.isEmpty
                      ? fallback
                      : ExcludeSemantics(
                          child: _NetworkImage(
                            url: preview.image,
                            photo: true,
                            fit: BoxFit.cover,
                            errorPlaceholder: fallback,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(preview.caption, style: _pickupCaption),
                    const SizedBox(height: 5),
                    Text(
                      preview.names
                          .map((name) => localizeCatalogName(name))
                          .join(', '),
                      style: _pickupBold,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${_formatCartMoney(total)} ₸',
                      style: _pickupBold.copyWith(
                        fontSize: 19,
                        letterSpacing: -.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (details) ...[
            const SizedBox(height: 12),
            _pickupDivider,
            const SizedBox(height: 6),
            _CheckoutTotalRow(
              label: 'cart_products_subtotal'.tr,
              value: '${_formatCartMoney(subtotal)} ₸',
            ),
            if (discount > 0)
              _CheckoutTotalRow(
                label: 'checkout_discount'.tr,
                value: '-${_formatCartMoney(discount)} ₸',
              ),
            if (spent > 0)
              _CheckoutTotalRow(
                label: 'checkout_bonus_spent'.tr,
                value: '-${_formatCartMoney(spent)} ₸',
              ),
          ],
        ],
      ),
      padding: const EdgeInsets.all(13),
    );
  }

  Widget _buildPickupSheet(
    BuildContext context,
    String branchLabel,
    bool fixedBranch,
  ) {
    final address = _selectedBranchLocation?.address.trim() ?? '';
    return Scaffold(
      backgroundColor: _pickupCanvas,
      appBar: AppBar(
        backgroundColor: _pickupCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 63,
        centerTitle: true,
        title: _BulkaPageTitle('pickup_sheet_title'.tr),
        leading: const BackButton(),
        actions: [
          IconButton(
            tooltip: 'close_tooltip'.tr,
            onPressed: _isSubmitting
                ? null
                : () => Navigator.pop(context, false),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      body: !_preferencesReady
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 11, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_onlineOrderingDisabled) ...[
                    const _OnlineOrderingDisabledNotice(),
                    const SizedBox(height: 14),
                  ],
                  if (_deliveryUnavailable) ...[
                    const _CheckoutDeliveryUnavailable(),
                    const SizedBox(height: 14),
                  ],
                  if (!_usesDelivery && widget.pickupPreview != null) ...[
                    _pickupSummary(widget.pickupPreview!),
                    const SizedBox(height: 14),
                  ],
                  _card(
                    Column(
                      children: [
                        if (_usesDelivery)
                          _PickupChoice(
                            title: 'checkout_delivery_address'.tr,
                            value:
                                _deliveryAddress?.displayAddress ??
                                'checkout_select_delivery_address'.tr,
                            icon: Icons.location_on_outlined,
                            loading: _isSelectingAddress,
                            onTap:
                                _isSubmitting ||
                                    _isSelectingAddress ||
                                    _deliveryAddress?.hasValidCoordinates ==
                                        true
                                ? null
                                : _selectDeliveryAddress,
                          )
                        else ...[
                          _PickupChoice(
                            title: 'checkout_branch'.tr,
                            value: branchLabel.isEmpty
                                ? 'checkout_select_branch'.tr
                                : branchLabel,
                            icon: Icons.storefront_outlined,
                            loading: _isSelectingBranch,
                            onTap:
                                _isSelectingBranch ||
                                    _isSubmitting ||
                                    _pickupPhotoLocked
                                ? null
                                : !fixedBranch
                                ? _selectBranch
                                : address.isEmpty
                                ? null
                                : () =>
                                      _showPickupAddress(branchLabel, address),
                          ),
                          _pickupDivider,
                          _PickupChoice(
                            title: 'pickup_sheet_time'.tr,
                            value:
                                _scheduledSlot?.label ??
                                'checkout_select_time'.tr,
                            icon: Icons.schedule_rounded,
                            onTap: _isSelectingTime || _isSubmitting
                                ? null
                                : _selectScheduledTime,
                          ),
                        ],
                        if (!_onlineOrderingDisabled) ...[
                          _pickupDivider,
                          _buildPaymentOptions(),
                        ],
                      ],
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 2,
                    ),
                  ),
                  if (!_usesDelivery && !_onlineOrderingDisabled)
                    _buildPickupPhotoSection(context),
                  const SizedBox(height: 14),
                  _card(
                    Column(
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.chat_outlined,
                              size: 19,
                              color: _textDark,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'checkout_comment'.tr,
                                style: _pickupBold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 11),
                        TextField(
                          key: const ValueKey('checkout-comment-input'),
                          controller: _commentController,
                          minLines: 2,
                          maxLines: 6,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: _textDark,
                          ),
                          decoration: InputDecoration(
                            hintText: 'pickup_sheet_note'.tr,
                            hintStyle: _pickupCaption.copyWith(fontSize: 13),
                            contentPadding: const EdgeInsets.all(13),
                            filled: true,
                            fillColor: _pickupTint,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: _bulkaYellow),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_usesDelivery) ...[
                    const SizedBox(height: 14),
                    _card(_buildOrderSummary()),
                  ],
                ],
              ),
            ),
      bottomNavigationBar: _preferencesReady
          ? _buildCheckoutBottomBar(context)
          : null,
    );
  }

  void _showPickupAddress(String name, String address) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _pickupCanvas,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 16, 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: _pickupBold.copyWith(fontSize: 18)),
                    const SizedBox(height: 8),
                    Text(address),
                  ],
                ),
              ),
              CloseButton(onPressed: () => Navigator.pop(ctx)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pickupSubmitButton() {
    final enabled = _canSubmit;
    final color = enabled ? _textDark : const Color(0xFF816957);
    return GradientButton(
      key: const ValueKey('checkout-submit'),
      onPressed: enabled ? _submit : null,
      loading: _isSubmitting,
      height: 54,
      borderRadius: 28,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      gradient: const LinearGradient(
        colors: [Color(0xFFFFC638), Color(0xFFFFC638)],
      ),
      borderColor: Colors.transparent,
      shadows: const [],
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _onlineOrderingDisabled
                      ? 'checkout_online_ordering_disabled_button'.tr
                      : 'checkout_go_to_payment'.tr,
                  maxLines: 1,
                  style: _pickupBold.copyWith(fontSize: 15, color: color),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Icon(Icons.arrow_forward_rounded, color: color, size: 21),
        ],
      ),
    );
  }
}
