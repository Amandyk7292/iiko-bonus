part of '../main.dart';

class _CartCheckoutBar extends StatelessWidget {
  const _CartCheckoutBar({
    required this.total,
    required this.hasUnavailableItems,
    this.availabilityMessage,
    required this.orderType,
    required this.fulfillmentLabel,
    this.returnOrderType,
    this.onReturnToOrderType,
    this.onChooseOrderType,
    required this.onCheckout,
    this.compact = false,
  });

  final int total;
  final bool compact;
  final bool hasUnavailableItems;
  final String? availabilityMessage;
  final String orderType;
  final String fulfillmentLabel;
  final String? returnOrderType;
  final Future<void> Function(String)? onReturnToOrderType;
  final VoidCallback? onChooseOrderType;
  final VoidCallback? onCheckout;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(
            color: colors.cardBorder,
            width: BulkaStrokes.hairline,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_orderTypeFromWire(orderType).label}${fulfillmentLabel.isEmpty ? '' : ' · $fulfillmentLabel'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: BulkaTypeScale.caption,
                  color: colors.mutedText,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (hasUnavailableItems || availabilityMessage != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: context.bulkaColors.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      availabilityMessage ??
                          (returnOrderType != null &&
                                      returnOrderType != orderType &&
                                      onReturnToOrderType != null
                                  ? 'cart_unavailable_return_hint'
                                  : 'cart_unavailable_hint')
                              .tr,
                      style: TextStyle(
                        color: context.bulkaColors.danger,
                        fontSize: BulkaTypeScale.bodySmall,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (hasUnavailableItems &&
                returnOrderType != null &&
                returnOrderType != orderType &&
                onReturnToOrderType != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => onReturnToOrderType!(returnOrderType!),
                  child: Text(
                    'cart_return_to_mode'.trArgs({
                      'type': _orderTypeFromWire(returnOrderType).label,
                    }),
                  ),
                ),
              ),
            if (hasUnavailableItems &&
                (returnOrderType == null ||
                    returnOrderType == orderType ||
                    onReturnToOrderType == null) &&
                onChooseOrderType != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: onChooseOrderType,
                  child: Text('cart_choose_order_type'.tr),
                ),
              ),
            const SizedBox(height: 12),
          ],
          if (!compact && orderType == 'delivery') ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text('cart_delivery_fee_hint'.tr),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            child: GradientButton(
              onPressed: onCheckout,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'cart_checkout'.tr,
                      style: const TextStyle(
                        fontFamily: _headingFont,
                        fontSize: BulkaTypeScale.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  BulkaValueTransition(
                    value: total,
                    child: Text(
                      '${_formatCartMoney(total)} ₸',
                      key: const ValueKey('cart-checkout-total'),
                      style: const TextStyle(
                        fontSize: BulkaTypeScale.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
