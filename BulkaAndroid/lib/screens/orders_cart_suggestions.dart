part of '../main.dart';

class _CartSuggestion {
  const _CartSuggestion({
    required this.id,
    required this.name,
    required this.price,
    required this.imageUrl,
    this.weightGrams,
    this.quantityStep = 1,
    this.unit = 'шт.',
    this.availableQuantity,
  });

  final String id;
  final String name;
  final int price;
  final String imageUrl;
  final int? weightGrams;
  final num quantityStep;
  final String unit;
  final num? availableQuantity;
  num get increment => quantityStep < 1 ? max<num>(quantityStep, 0.5) : 1;
}

class _CartPopularProductCard extends StatelessWidget {
  const _CartPopularProductCard({
    required this.product,
    required this.onTap,
    this.onAdd,
  });

  final _CartSuggestion product;
  final VoidCallback onTap;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return SizedBox(
      width: 148,
      key: ValueKey('cart-popular-product-${product.id}'),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(BulkaRadii.card),
            border: Border.all(
              color: colors.cardBorder,
              width: BulkaStrokes.hairline,
            ),
            boxShadow: BulkaShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: InkWell(
                  key: ValueKey('cart-popular-photo-${product.id}'),
                  onTap: onTap,
                  child: Semantics(
                    button: true,
                    label: '${product.name}. ${'cart_popular_open'.tr}',
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(BulkaRadii.card),
                      ),
                      child: _NetworkImage(
                        url: product.imageUrl.trim(),
                        errorPlaceholder: ColoredBox(
                          color: colors.goldSoft,
                          child: Image.asset(
                            'assets/brand/launch-brandbook-pattern.webp',
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                            opacity: const AlwaysStoppedAnimation(0.18),
                          ),
                        ),
                        photo: true,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      key: ValueKey('cart-popular-name-${product.id}'),
                      onTap: onTap,
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _textDark,
                          fontSize: BulkaTypeScale.bodySmall,
                          height: 1.18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_formatCartMoney(product.price)} ₸',
                            style: const TextStyle(
                              color: _textDark,
                              fontFamily: _headingFont,
                              fontSize: BulkaTypeScale.bodySmall,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: IconButton(
                            key: ValueKey('cart-popular-add-${product.id}'),
                            tooltip: onAdd == null
                                ? 'cart_popular_open'.tr
                                : 'catalog_add_to_cart'.tr,
                            onPressed: onAdd ?? onTap,
                            style: onAdd == null
                                ? null
                                : IconButton.styleFrom(
                                    backgroundColor: colors.brandGold,
                                    foregroundColor: _textDark,
                                    padding: EdgeInsets.zero,
                                  ),
                            icon: Icon(
                              onAdd == null
                                  ? Icons.arrow_forward_rounded
                                  : Icons.add_rounded,
                              color: _textDark,
                              size: 22,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _newCheckoutId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
