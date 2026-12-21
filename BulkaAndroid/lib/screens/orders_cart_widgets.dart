part of '../main.dart';

String _formatCartMoney(int value) {
  final source = value.toString();
  final result = StringBuffer();
  for (var i = 0; i < source.length; i++) {
    if (i > 0 && (source.length - i) % 3 == 0) result.write(' ');
    result.write(source[i]);
  }
  return result.toString();
}

@immutable
class _CartProductRow extends StatelessWidget {
  const _CartProductRow({
    required this.item,
    required this.unavailable,
    required this.onDecrease,
    required this.onIncrease,
  });

  final CartItem item;
  final bool unavailable;
  final VoidCallback onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    final weight = item.weightGrams;
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.imageUrl.trim().isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: 72,
                  child: ColoredBox(
                    color: colors.disabledSurface,
                    child: ExcludeSemantics(
                      child: _NetworkImage(
                        url: item.imageUrl.trim(),
                        photo: true,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizeCatalogName(item.name),
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: BulkaTypeScale.body,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (weight != null && weight > 0 && item.quantityStep >= 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'catalog_weight_short'.trArgs({'weight': weight}),
                        style: TextStyle(
                          color: colors.mutedText,
                          fontSize: BulkaTypeScale.bodySmall,
                        ),
                      ),
                    ),
                  if (unavailable)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'cart_unavailable'.tr,
                        style: TextStyle(
                          color: colors.danger,
                          fontSize: BulkaTypeScale.bodySmall,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: 8,
                    overflowSpacing: 4,
                    children: [
                      Text(
                        _cartMoney(item.total),
                        style: TextStyle(
                          color: colors.brandBrown,
                          fontSize: BulkaTypeScale.titleSmall,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      _CartQuantityStepper(
                        key: ValueKey(item.cartKey),
                        quantity: item.quantity,
                        unit: item.quantityStep < 1 ? item.unit : '',
                        onDecrease: onDecrease,
                        onIncrease: onIncrease,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartQuantityStepper extends StatelessWidget {
  const _CartQuantityStepper({
    super.key,
    required this.quantity,
    required this.onDecrease,
    required this.onIncrease,
    this.unit = '',
  });

  final num quantity;
  final String unit;
  final VoidCallback onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.bulkaColors.skeletonBase,
        borderRadius: BorderRadius.circular(BulkaRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          QuantityHold(
            value: quantity,
            step: onDecrease,
            builder: (press) => IconButton(
              onPressed: press,
              tooltip: 'cart_decrease'.tr,
              constraints: const BoxConstraints.tightFor(
                width: BulkaTouch.minimum,
                height: BulkaTouch.minimum,
              ),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.remove_rounded, size: 20),
            ),
          ),
          Semantics(
            label: 'cart_quantity'.tr,
            value: '${productQuantityText(quantity)} $unit',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 26),
              child: BulkaValueTransition(
                value: quantity,
                child: Text(
                  '${productQuantityText(quantity)}${unit.isEmpty ? '' : ' $unit'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: _headingFont,
                    color: _textDark,
                    fontSize: BulkaTypeScale.body,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          QuantityHold(
            value: quantity,
            step: onIncrease,
            builder: (press) => IconButton(
              onPressed: press,
              tooltip: 'cart_increase'.tr,
              constraints: const BoxConstraints.tightFor(
                width: BulkaTouch.minimum,
                height: BulkaTouch.minimum,
              ),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.add_rounded, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickupSlot {
  const _PickupSlot({
    required this.label,
    required this.value,
    required this.startsAt,
    required this.endsAt,
    required this.timezoneOffsetMinutes,
    required this.serverNow,
    this.remaining,
  });
  final String label;
  final String value;
  final DateTime startsAt;
  final DateTime endsAt;
  final int timezoneOffsetMinutes;
  final DateTime serverNow;
  final int? remaining;
}

class _CartSummaryRow extends StatelessWidget {
  const _CartSummaryRow({required this.label, required this.amount});

  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            amount,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class _AnimatedCartList extends StatefulWidget {
  const _AnimatedCartList({
    required this.items,
    required this.itemBuilder,
    this.footer,
  });
  final Widget? footer;
  final List<CartItem> items;
  final Widget Function(BuildContext, CartItem) itemBuilder;
  @override
  State<_AnimatedCartList> createState() => _AnimatedCartListState();
}

class _AnimatedCartListState extends State<_AnimatedCartList> {
  final _listKey = GlobalKey<AnimatedListState>();
  late final List<CartItem> _items = [...widget.items];

  @override
  void didUpdateWidget(covariant _AnimatedCartList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wanted = widget.items.map((item) => item.cartKey).toSet();
    final duration = BulkaMotion.duration(
      context,
      const Duration(milliseconds: 200),
    );
    for (var i = _items.length - 1; i >= 0; i--) {
      if (!wanted.contains(_items[i].cartKey)) {
        final wasFirst = i == 0;
        final wasLast = i == _items.length - 1;
        final removed = _items.removeAt(i);
        _listKey.currentState?.removeItem(
          i,
          (context, animation) => ExcludeSemantics(
            child: IgnorePointer(
              child: _row(removed, animation, first: wasFirst, last: wasLast),
            ),
          ),
          duration: duration,
        );
      }
    }
    for (var i = 0; i < widget.items.length; i++) {
      final item = widget.items[i];
      if (i < _items.length && _items[i].cartKey == item.cartKey) {
        _items[i] = item;
        continue;
      }
      final previous = _items.indexWhere((row) => row.cartKey == item.cartKey);
      if (previous >= 0) {
        _items.removeAt(previous);
        _listKey.currentState?.removeItem(
          previous,
          (_, _) => const SizedBox.shrink(),
          duration: Duration.zero,
        );
      }
      _items.insert(i, item);
      _listKey.currentState?.insertItem(
        i,
        duration: previous >= 0 ? Duration.zero : duration,
      );
    }
  }

  Widget _row(
    CartItem item,
    Animation<double> animation, {
    required bool first,
    required bool last,
  }) => SizeTransition(
    sizeFactor: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
    axisAlignment: -1,
    child: FadeTransition(
      opacity: animation,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.vertical(
            top: first
                ? const Radius.circular(BulkaRadii.control)
                : Radius.zero,
            bottom: last
                ? const Radius.circular(BulkaRadii.control)
                : Radius.zero,
          ),
        ),
        child: Column(
          children: [
            widget.itemBuilder(context, item),
            if (!last)
              Divider(
                height: 1,
                thickness: BulkaStrokes.hairline,
                indent: 12,
                endIndent: 12,
                color: context.bulkaColors.cardBorder,
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedList(
    key: _listKey,
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
    initialItemCount: _items.length + 1,
    itemBuilder: (_, index, animation) {
      if (index == _items.length) {
        final footer = widget.footer;
        return footer == null
            ? const SizedBox.shrink()
            : Padding(padding: const EdgeInsets.only(top: 18), child: footer);
      }
      return _row(
        _items[index],
        animation,
        first: index == 0,
        last: index == _items.length - 1,
      );
    },
  );
}
