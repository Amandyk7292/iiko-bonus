part of '../main.dart';

extension _CheckoutBottomBar on _CheckoutScreenState {
  Widget _buildCheckoutBottomBar(BuildContext context) {
    final colors = context.bulkaColors;
    final shortfall = _onlineOrderingDisabled ? 0 : _accountShortfallMinor;
    final topupAmount = _shortfallTopupAmount;
    return Container(
      key: const ValueKey('checkout-sticky-action'),
      padding: EdgeInsets.fromLTRB(
        _pickupSheet ? 18 : 24,
        12,
        _pickupSheet ? 18 : 24,
        (_pickupSheet ? 18 : 14) + BulkaLayout.safeBottomInset(context),
      ),
      decoration: _pickupSheet ? const BoxDecoration(color: _pickupCanvas) : BoxDecoration(
        color: _storefrontBackground,
        border: Border(
          top: BorderSide(
            color: colors.cardBorder,
            width: BulkaStrokes.hairline,
          ),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12532814),
            blurRadius: 14,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_quoteError != null) ...[
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: min(120, MediaQuery.sizeOf(context).height * 0.24),
              ),
              child: SingleChildScrollView(
                child: _CheckoutQuoteError(
                  message: _quoteError!,
                  onRetry: _isQuoting ? null : () => _refreshQuote(),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (!widget.closeFlow) ...[
            Row(
              children: [
                if (!_onlineOrderingDisabled) ...[
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _buildPaymentOptions(),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'checkout_total'.tr,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: colors.mutedText,
                          fontSize: BulkaTypeScale.caption,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _quotedTotal == null
                            ? '—'
                            : '${_formatCartMoney(_quotedTotal!)} ₸',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: _textDark,
                          fontFamily: _headingFont,
                          fontSize: BulkaTypeScale.title,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (shortfall > 0)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _accountText(
                      'shortfall',
                    ).replaceFirst('{amount}', _accountMoney(shortfall / 100)),
                    style: TextStyle(
                      color: colors.brandBrown,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (_forteAvailable == true)
                        TextButton(
                          key: const ValueKey('checkout-shortfall-pay-card'),
                          onPressed: _isSubmitting ? null : _selectNewCard,
                          child: Text(_accountText('payByCard')),
                        ),
                      if (topupAmount != null)
                        TextButton(
                          key: const ValueKey('checkout-shortfall-topup'),
                          onPressed: _isSubmitting
                              ? null
                              : () => _topUpShortfall(topupAmount),
                          child: Text(
                            _accountText('topupShortfall').replaceFirst(
                              '{amount}',
                              _accountMoney(topupAmount.toDouble()),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            )
          else if (_pickupSheet)
            _pickupSubmitButton()
          else
            SizedBox(
              width: double.infinity,
              child: GradientButton(
                key: const ValueKey('checkout-submit'),
                onPressed: _canSubmit ? _submit : null,
                loading: _isSubmitting,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _onlineOrderingDisabled
                        ? 'checkout_online_ordering_disabled_button'.tr
                        : widget.closeFlow
                        ? 'checkout_go_to_payment'.tr
                        : 'cart_checkout'.tr,
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: _headingFont,
                      fontSize: BulkaTypeScale.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
