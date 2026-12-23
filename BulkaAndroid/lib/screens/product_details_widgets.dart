part of '../main.dart';

class _ProductPhotoHeader extends StatefulWidget {
  const _ProductPhotoHeader({required this.product});

  final CatalogProduct product;

  @override
  State<_ProductPhotoHeader> createState() => _ProductPhotoHeaderState();
}

class _ProductPhotoHeaderState extends State<_ProductPhotoHeader> {
  bool _failed = false;
  CatalogProduct get product => widget.product;

  @override
  void didUpdateWidget(covariant _ProductPhotoHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.product.imageUrl != product.imageUrl) _failed = false;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final reservesPhotoSpace = product.imageUrl.trim().isNotEmpty;
        final hasPhoto = reservesPhotoSpace && !_failed;
        final hasSticker = product.badges.any(ProductPhotoSticker.isSticker);
        const stickerExtent = 72.0;
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Stack(
            key: const ValueKey('product-photo-area'),
            children: [
              if (hasPhoto)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      // Keep the full photo between the toolbar and overlapping details sheet.
                      padding: EdgeInsets.fromLTRB(
                        constraints.maxWidth * .08,
                        MediaQuery.paddingOf(context).top + 62,
                        constraints.maxWidth * .08,
                        48,
                      ),
                      child: _OpeningPhoto(
                        tag: 'catalog-product-${product.id}',
                        child: _NetworkImage(
                          url: product.imageUrl,
                          photo: true,
                          fit: BoxFit.contain,
                          semanticLabel: product.title,
                          errorPlaceholder: const SizedBox.shrink(),
                          onError: () {
                            if (mounted && !_failed) setState(() => _failed = true);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              if (!hasSticker && product.badges.any(ProductBadgeChips.isHit))
                Positioned(
                  left: 16,
                  top: MediaQuery.paddingOf(context).top + 68,
                  right: 60,
                  child: IgnorePointer(
                    child: ProductBadgeChips(
                      badges: product.badges
                          .where(ProductBadgeChips.isHit)
                          .take(1)
                          .toList(),
                    ),
                  ),
                ),
              if (hasSticker)
                Positioned(
                  right: 16,
                  bottom: 52,
                  width: stickerExtent,
                  height: stickerExtent,
                  child: ProductPhotoSticker(
                    badges: product.badges,
                    size: stickerExtent,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ProductPurchaseBar extends StatelessWidget {
  const _ProductPurchaseBar({
    required this.price,
    required this.draft,
    required this.onDraft,
    required this.limit,
    required this.quantity,
    required this.disabled,
    required this.stopListed,
    required this.onAdd,
    required this.onDecrease,
    required this.onIncrease,
    this.unit = '',
  });

  final int price;
  final int? draft;
  final ValueChanged<int> onDraft;
  final num limit;
  final num quantity;
  final String unit;
  final bool disabled;
  final bool stopListed;
  final VoidCallback onAdd;
  final VoidCallback onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    if (draft != null) {
      return Container(
        color: const Color(0xfffffcf7),
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 19),
        child: Row(
          children: [
            Container(
              height: 50,
              decoration: BoxDecoration(
                color: const Color(0xfff4eee6),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                children: [
                  QuantityHold(
                    value: draft!,
                    step: draft! > 1 ? () => onDraft(draft! - 1) : null,
                    builder: (press) => IconButton(
                      onPressed: press,
                      icon: const Icon(Icons.remove_rounded, size: 19),
                    ),
                  ),
                  Text(
                    draft.toString(),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  QuantityHold(
                    value: draft!,
                    step: draft! < limit ? () => onDraft(draft! + 1) : null,
                    builder: (press) => IconButton(
                      onPressed: press,
                      icon: const Icon(Icons.add_rounded, size: 19),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                key: const ValueKey('catalog-image-add'),
                onPressed: disabled ? null : onAdd,
                style: FilledButton.styleFrom(
                  backgroundColor: _catalogSun,
                  disabledBackgroundColor: const Color(0xFFE4E1DD),
                  disabledForegroundColor: colors.mutedText,
                  foregroundColor: _catalogInk,
                  minimumSize: const Size(0, 51),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'catalog_add_to_cart'.tr +
                        '  ·  ' +
                        formatUiInteger(context, price) +
                        ' ₸',
                    style: const TextStyle(
                      fontFamily: _headingFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final priceText = Text(
      '${formatUiInteger(context, price)} ₸${unit.isEmpty ? '' : ' / $unit'}',
      style: const TextStyle(
        fontFamily: _descriptionFont,
        fontSize: BulkaTypeScale.titleSmall,
        fontWeight: FontWeight.w700,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
    final label = Text(
      stopListed ? 'catalog_stop_list'.tr : 'catalog_add_to_cart'.tr,
      style: const TextStyle(
        fontFamily: _headingFont,
        fontSize: BulkaTypeScale.body,
        fontWeight: FontWeight.w800,
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Color(0x0D6D3317),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: quantity > 0 && !stopListed
          ? Container(
              constraints: const BoxConstraints(minHeight: 68),
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
              decoration: BoxDecoration(
                gradient: BulkaButtonSurface.ivoryGradient,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                  color: colors.cardBorder,
                  width: BulkaStrokes.hairline,
                ),
                boxShadow: BulkaButtonSurface.softShadow,
              ),
              child: Row(
                children: [
                  Expanded(child: priceText),
                  _CatalogImageQuantityControl(
                    quantity: quantity,
                    unit: unit,
                    stopListed: disabled,
                    onAdd: onAdd,
                    onDecrease: onDecrease,
                    onIncrease: onIncrease,
                  ),
                ],
              ),
            )
          : FilledButton(
              key: const ValueKey('catalog-image-add'),
              onPressed: disabled ? null : onAdd,
              style: FilledButton.styleFrom(
                backgroundColor: colors.brandGold,
                foregroundColor: colors.brandBrown,
                disabledBackgroundColor: const Color(0xFFE4E1DD),
                disabledForegroundColor: colors.mutedText,
                minimumSize: const Size(double.infinity, 68),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 18,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(32),
                ),
              ),
              child: MediaQuery.textScalerOf(context).scale(1) > 1.3
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        label,
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: priceText,
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: label),
                        const SizedBox(width: 12),
                        priceText,
                      ],
                    ),
            ),
    );
  }
}

class _ProductFactIcon extends StatelessWidget {
  const _ProductFactIcon({required this.value, required this.isAllergen});

  final String value;
  final bool isAllergen;

  double _assetExtent(String assetName) => switch (assetName) {
    // EAC has a much denser silhouette than the circular marks. A smaller
    // optical box keeps all certificates equally weighted in the grid.
    'eac' => 54,
    'under-3' || 'traces-nuts-sesame' => 60,
    _ => 62,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final assetName = isAllergen
        ? _allergenIconName(value)
        : _productMarkIconName(value);
    final label = isAllergen
        ? localizeAllergenLabel(value)
        : localizeProductMarkLabel(value);
    return Semantics(
      label: label,
      image: true,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 72,
              child: Center(
                child: assetName != null
                    ? Image.asset(
                        'assets/product_marks/$assetName.png',
                        width: _assetExtent(assetName),
                        height: _assetExtent(assetName),
                        fit: BoxFit.contain,
                        alignment: Alignment.center,
                        filterQuality: FilterQuality.high,
                        excludeFromSemantics: true,
                      )
                    : Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: colors.brandGold.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colors.cardBorder,
                            width: BulkaStrokes.hairline,
                          ),
                        ),
                        child: Icon(
                          isAllergen
                              ? Icons.warning_amber_rounded
                              : Icons.verified_outlined,
                          color: colors.brandBrown,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Center(
                child: Text(
                  label,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: _descriptionFont,
                    color: colors.brandBrown,
                    fontSize: BulkaTypeScale.caption,
                    height: 1.18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductFactGrid extends StatelessWidget {
  const _ProductFactGrid({required this.values, required this.isAllergen});

  final List<String> values;
  final bool isAllergen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640
            ? 4
            : constraints.maxWidth >= 440
            ? 3
            : 2;
        const spacing = 12.0;
        final cellWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.start,
          spacing: spacing,
          runSpacing: 16,
          children: values
              .map(
                (value) => SizedBox(
                  width: cellWidth,
                  child: _ProductFactIcon(value: value, isAllergen: isAllergen),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _ProductStorageConditions extends StatelessWidget {
  const _ProductStorageConditions({required this.conditions});

  final List<ProductStorageCondition> conditions;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final columns =
            conditions.length > 1 &&
                constraints.maxWidth >= 280 &&
                textScale <= 1.3
            ? 2
            : 1;
        const spacing = 16.0;
        final cellWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: spacing,
          runSpacing: 18,
          children: conditions
              .map(
                (condition) => Semantics(
                  label:
                      '${'catalog_storage_at_temperature'.tr} ${condition.temperature}, ${productStorageDurationLabel(condition)}',
                  child: SizedBox(
                    width: cellWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'catalog_storage_at_temperature'.tr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: _descriptionFont,
                            color: colors.mutedText,
                            fontSize: BulkaTypeScale.bodySmall,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          condition.temperature,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: _descriptionFont,
                            color: colors.brandGold,
                            fontSize: BulkaTypeScale.title,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          productStorageDurationLabel(condition),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: _descriptionFont,
                            color: colors.brandGold,
                            fontSize: BulkaTypeScale.body,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _OpeningPhoto extends StatelessWidget {
  const _OpeningPhoto({required this.tag, required this.child});
  final String tag;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (BulkaMotion.reduced(context)) return child;
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      placeholderBuilder: (_, size, hero) => FadeTransition(
        opacity: ModalRoute.of(
          context,
        )!.animation!.drive(CurveTween(curve: const Interval(.62, .89))),
        child: child,
      ),
      flightShuttleBuilder: (_, animation, direction, from, to) {
        final source = from.widget as Hero;
        final size = (from.findRenderObject() as RenderBox).size;
        return AnimatedBuilder(
          animation: animation,
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(size: size, child: source.child),
          ),
          builder: (_, image) {
            final t = animation.value;
            return Opacity(
              opacity: 1 - const Interval(.72, 1).transform(t),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20 * (1 - t)),
                child: image,
              ),
            );
          },
        );
      },
      child: child,
    );
  }
}
