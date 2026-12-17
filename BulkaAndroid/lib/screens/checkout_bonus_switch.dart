part of '../main.dart';

@visibleForTesting
Widget buildCheckoutBonusSwitchForTest({
  required bool enabled,
  required int? available,
  required int maximum,
  required bool busy,
  required ValueChanged<bool> onChanged,
}) => _CheckoutBonusSwitch(
  enabled: enabled,
  available: available,
  maximum: maximum,
  busy: busy,
  onChanged: onChanged,
);

class _CheckoutBonusSwitch extends StatelessWidget {
  const _CheckoutBonusSwitch({
    this.cart = false,
    this.pending = false,
    required this.enabled,
    required this.available,
    required this.maximum,
    required this.busy,
    required this.onChanged,
  });

  final bool cart, pending;
  final bool enabled;
  final int? available;
  final int maximum;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(
          color: context.bulkaColors.cardBorder,
          width: BulkaStrokes.hairline,
        ),
        borderRadius: BorderRadius.circular(BulkaRadii.control),
      ),
      child: SwitchListTile.adaptive(
        key: ValueKey(cart ? 'cart-use-bonuses' : 'checkout-use-bonuses'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        value: enabled,
        onChanged: busy || (!enabled && !pending && maximum <= 0)
            ? null
            : onChanged,
        activeTrackColor: context.bulkaColors.brandGold,
        title: Text(
          cart ? 'cart_spend_bonuses'.tr : 'checkout_use_bonuses'.tr,
          style: const TextStyle(
            fontFamily: _headingFont,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            cart && enabled
                ? pending
                      ? 'cart_quote_calculating'.tr
                      : "${'cart_bonus_to_spend'.tr} · ${_formatCartMoney(maximum)} ₸"
                : 'checkout_bonus_balance'.trArgs({
                    'amount': available == null
                        ? '—'
                        : _formatCartMoney(available!),
                  }),
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: context.bulkaColors.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}

extension _CheckoutBonusControl on _CheckoutScreenState {
  Widget _buildBonusSwitch() => _CheckoutBonusSwitch(
    enabled: _useBonuses,
    available: _bonusAvailable,
    maximum: _bonusMaximum,
    busy: _isSubmitting,
    pending: _bonusAvailable == null,
    onChanged: (value) {
      _updateCheckoutState(() {
        _useBonuses = value;
        _recalculateBonusSelection();
      });
      if (value && _bonusAvailable == null) {
        _lastQuotedKey = null;
        unawaited(_refreshQuote());
      }
    },
  );
}
