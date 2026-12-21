part of '../main.dart';

const _catalogPhotoRatio = 1.26;
const _catalogActionHeight = 44.0;
const _catalogCardPhotoGap = 7.0;
const _catalogCardDetailsPadding = EdgeInsets.fromLTRB(11, 0, 11, 11);
const _catalogProductTitleStyle = TextStyle(
  fontFamily: _descriptionFont,
  fontSize: 13,
  fontWeight: FontWeight.w600,
  height: 1.32,
  letterSpacing: -.27,
  color: _catalogInk,
);
const _catalogPriceStyle = TextStyle(
  fontFamily: _descriptionFont,
  fontSize: 17,
  fontWeight: FontWeight.w700,
  height: 1.2,
  letterSpacing: -.55,
  color: _catalogInk,
  fontFeatures: [FontFeature.tabularFigures()],
);
const _catalogCartConfirmationMotion = Duration(milliseconds: 260);

int? _catalogNet(int price, int percent) {
  if (percent <= 0 || percent > 100 || price <= 0) return null;
  final credit = (price * (percent / 100)).round();
  return credit > 0 ? price - credit : null;
}

double _cashbackHeight(TextScaler scaler) => scaler.scale(12) * 1.3 + 3;

extension _CatalogProductCard on _CatalogScreenState {
  Widget _buildProductCard(
    CatalogProduct product,
    num quantity,
    ValueChanged<bool> confirm,
    Animation<double> pulse,
    bool featured,
  ) {
    final colors = context.bulkaColors;

    final net = _catalogNet(product.price, widget.cashbackPercent);
    final favorite = _favoriteProductIds.contains(product.id);
    final unavailable = product.isStopListed;
    final hasSticker = product.badges.any(ProductPhotoSticker.isSticker);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      enabled: true,
      label: product.title,
      value: [
        '${_CatalogScreenState._formatPrice(context, product.price)} ₸',
        product.isStopListed ? 'catalog_stop_list'.tr : 'catalog_in_stock'.tr,
        if (product.weightGrams != null)
          'catalog_weight_value'.trArgs({'weight': product.weightGrams}),
      ].join('. '),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.none,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                RepaintBoundary(
                  child: Material(
                    color: Colors.transparent,
                    child: Semantics(
                      button: true,
                      enabled: true,
                      label: _catalogOpenProductLabel(product),
                      excludeSemantics: true,
                      child: InkWell(
                        onTap: () => _openProductDetails(product),
                        borderRadius: BorderRadius.circular(20),
                        child: AnimatedBuilder(
                          animation: pulse,
                          builder: (_, child) {
                            final t =
                                1 -
                                (_flightEase.transform(pulse.value) * 2 - 1)
                                    .abs();
                            return Transform.translate(
                              offset: Offset(0, t),
                              child: Transform.scale(
                                scale: 1 - .06 * t,
                                child: child,
                              ),
                            );
                          },
                          child: Opacity(
                            opacity: unavailable ? 0.77 : 1,
                            child: _CatalogProductImage(
                              key: ValueKey(
                                'catalog-product-image-${product.id}',
                              ),
                              url: product.imageUrl,
                              semanticLabel: product.title,
                              heroTag: featured ? null : 'catalog-product-${product.id}',
                              borderRadius: BorderRadius.circular(20),
                              safePadding: const EdgeInsets.fromLTRB(
                                5,
                                5,
                                5,
                                0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 3,
                  right: 3,
                  child: Semantics(
                    button: true,
                    toggled: favorite,
                    label: favorite
                        ? 'catalog_remove_favorite'.tr
                        : 'catalog_add_favorite'.tr,
                    excludeSemantics: true,
                    child: IconButton(
                      key: ValueKey('catalog-favorite-${product.id}'),
                      onPressed: () => unawaited(_toggleFavorite(product)),
                      tooltip: favorite
                          ? 'catalog_remove_favorite'.tr
                          : 'catalog_add_favorite'.tr,
                      style: IconButton.styleFrom(
                        foregroundColor: favorite
                            ? const Color(0xffb93422)
                            : _catalogInk,
                        fixedSize: const Size.square(44),
                        padding: EdgeInsets.zero,
                        minimumSize: const Size.square(44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const CircleBorder(),
                      ),
                      icon: Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: Color(0xf5fffefa),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x184e270b),
                              blurRadius: 7,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                        child: _FlightFavorite(selected: favorite),
                      ),
                    ),
                  ),
                ),
                if (hasSticker)
                  Positioned(
                    right: 8,
                    bottom: 6,
                    width: 46,
                    height: 46,
                    child: ProductPhotoSticker(
                      badges: product.badges,
                      size: 46,
                    ),
                  )
                else if (product.badges.isNotEmpty)
                  Positioned(
                    left: 8,
                    top: 8,
                    right: 56,
                    child: IgnorePointer(
                      child: ProductBadgeChips(badges: product.badges),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: _catalogCardPhotoGap),
            if (hasSticker &&
                product.badges.any(
                  (badge) => !ProductPhotoSticker.isSticker(badge),
                )) ...[
              ProductBadgeChips(badges: product.badges),
              const SizedBox(height: 6),
            ],

            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _openProductDetails(product),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: _catalogCardDetailsPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          product.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _catalogProductTitleStyle,
                        ),
                        if (_selectedBakeryId.isNotEmpty &&
                            !unavailable &&
                            product.inStockCount != null) ...[
                          const SizedBox(height: 8),
                          CatalogStockBadge(
                            quantity: product.inStockCount!,
                            unit: product.unit,
                          ),
                        ],
                        if (product.weightGrams != null) ...[
                          const SizedBox(height: 5),
                          Text(
                            'catalog_weight_short'.trArgs({
                              'weight': product.weightGrams,
                            }),
                            style: TextStyle(
                              fontSize: BulkaTypeScale.caption,
                              fontFamily: _descriptionFont,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: colors.mutedText,
                            ),
                          ),
                        ],

                        const Spacer(),
                        const SizedBox(height: 6),
                        Text(
                          '${_CatalogScreenState._formatPrice(context, product.price)} ₸',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _catalogPriceStyle,
                        ),
                        if (net != null)
                          SizedBox(
                            height: _cashbackHeight(
                              MediaQuery.textScalerOf(context),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: _CashbackSweep(
                                child: Text(
                                  '${_CatalogScreenState._formatPrice(context, net)} ₸ ${AppLang.current == "kk" ? "кешбэкпен" : "с кешбэком"}',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 11),
                        SizedBox(
                          height: _catalogActionHeight,
                          child: AnimatedSwitcher(
                            key: ValueKey('catalog-quantity-${product.id}'),
                            duration: BulkaMotion.duration(
                              context,
                              _catalogCartConfirmationMotion,
                            ),
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              alignment: Alignment.center,
                              children: [
                                for (final child in previous)
                                  ExcludeSemantics(
                                    child: IgnorePointer(child: child),
                                  ),
                                ?current,
                              ],
                            ),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInOutCubic,
                            transitionBuilder: (child, animation) {
                              final fade = FadeTransition(
                                opacity: animation,
                                child: child,
                              );
                              return ScaleTransition(
                                scale: animation.drive(
                                  Tween(begin: 0.92, end: 1.0),
                                ),
                                child: fade,
                              );
                            },
                            child: unavailable
                                ? DecoratedBox(
                                    key: ValueKey(
                                      "catalog-stop-list-${product.id}",
                                    ),
                                    decoration: const ShapeDecoration(
                                      color: _catalogSoft,
                                      shape: StadiumBorder(),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: Center(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            "catalog_stop_list".tr,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xff725747),
                                              fontFamily: _descriptionFont,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                : _CatalogImageQuantityControl(
                                    key: ValueKey((product.id, quantity > 0)),
                                    quantity: quantity,
                                    unit: product.quantityStep < 1
                                        ? product.unit
                                        : '',
                                    stopListed: false,
                                    fullWidth: true,
                                    onAdd: () => _setProductQuantity(
                                      product,
                                      product.increment,
                                      onConfirmed: confirm,
                                    ),
                                    onDecrease: () => _setProductQuantity(
                                      product,
                                      quantity - product.increment,
                                      onConfirmed: confirm,
                                    ),
                                    onIncrease:
                                        quantity >=
                                            _catalogProductQuantityLimit(
                                              product,
                                            )
                                        ? null
                                        : () => _setProductQuantity(
                                            product,
                                            quantity + product.increment,
                                            onConfirmed: confirm,
                                          ),
                                  ),
                          ),
                        ),
                      ],
                    ),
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

class _FlightCard extends StatefulWidget {
  const _FlightCard({
    required super.key,
    required this.builder,
    required this.catalog,
    required this.top,
    required this.height,
    required this.column,
    required this.product,
  });
  final Widget Function(ValueChanged<bool> confirm, Animation<double> pulse)
  builder;
  final _CatalogScreenState catalog;
  final double top, height;
  final int column;
  final CatalogProduct product;
  @override
  State<_FlightCard> createState() => _FlightCardState();
}

class _FlightCardState extends State<_FlightCard>
    with TickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 390),
    value: 1,
  );

  late final AnimationController _rise;
  bool _reverse = false, _visible = false, _down = true, _motion = false;
  double? _last;
  @override
  void initState() {
    super.initState();
    _rise = AnimationController(vsync: this);
    widget.catalog._catalogScrollController.addListener(_track);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = !BulkaMotion.reduced(context) && TickerMode.of(context);
  }

  void _track() {
    final catalog = widget.catalog;
    final scroll = catalog._catalogScrollController;
    if (!mounted || !scroll.hasClients || !scroll.position.hasContentDimensions)
      return;
    final start = catalog._catalogFeedStart;
    if (start == null) return;
    final pos = scroll.position;
    final y = start + widget.top - pos.pixels;
    final shown =
        min(y + widget.height, pos.viewportDimension) -
        max(y, catalog._catalogHeaderExtent);
    final down = _last == null || pos.pixels >= _last!;
    _last = pos.pixels;
    if (shown <= 0) {
      _visible = false;
      if (_rise.value != 0 || _rise.isAnimating) _rise.value = 0;
      return;
    }
    if (_visible || shown < widget.height * .035) return;
    _visible = true;
    if (!_motion ||
        catalog._catalogIsJumping ||
        catalog._pendingCategoryScroll != null ||
        (!catalog._tabMotion.isCompleted && catalog._animateProducts != null)) {
      _rise.value = 1;
      return;
    }
    _down = down;
    _rise.duration = Duration(milliseconds: 420 + widget.column * 60);
    _rise.forward(from: 0);
  }

  @override
  void dispose() {
    widget.catalog._catalogScrollController.removeListener(_track);
    _rise.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _confirm(bool reverse) {
    if (!mounted ||
        widget.product.isStopListed ||
        !TickerMode.of(context) ||
        BulkaMotion.reduced(context)) {
      return;
    }
    _reverse = reverse;
    _pulse.forward(from: 0);
    context.findAncestorStateOfType<_CartFlightScopeState>()?.launch(
      context,
      widget.product.imageUrl,
      reverse,
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder(_confirm, _pulse);

    if (!_motion) return child;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _track();
    });
    return AnimatedBuilder(
      animation: _rise,
      child: child,
      builder: (_, tile) {
        final delay = widget.column * 60;
        final t = const Cubic(.19, .77, .2, 1).transform(
          ((_rise.value * (420 + delay) - delay) / 420).clamp(0.0, 1.0),
        );
        return Opacity(
          key: ValueKey('scroll-rise-${widget.product.id}'),
          opacity: t,
          child: Transform.translate(
            transformHitTests: false,
            offset: Offset(0, (_down ? 36 : -36) * (1 - t)),
            child: tile,
          ),
        );
      },
    );
  }
}

class _FlightFavorite extends StatelessWidget {
  const _FlightFavorite({required this.selected});
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final end = selected ? 1.0 : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: end, end: end),
      duration: BulkaMotion.duration(
        context,
        Duration(milliseconds: selected ? 600 : 260),
      ),
      child: BulkaFavoriteGlyph(selected: selected, size: 18),
      builder: (_, value, icon) {
        final t = _flightEase.transform(selected ? value : 1 - value);
        final p = _flightEase.transform(min(1.0, value * 600 / 520)) * 3;
        final scale = !selected
            ? 0.7 + .3 * t
            : p < 1
            ? 0.6 + .82 * p
            : p < 2
            ? 1.42 - .48 * (p - 1)
            : .94 + .06 * (p - 2);
        return Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Transform.scale(scale: scale, child: icon),
            ),
            if (selected && value > 0 && value < 1)
              Transform.translate(
                offset: Offset(-8 * t, -28 * t),
                child: Transform.rotate(
                  angle: -pi * t / 10,
                  child: Opacity(
                    opacity: 1 - t,
                    child: Center(
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 19 * (1 + .15 * t),
                        color: const Color(0xffbd3e26),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CashbackSweep extends StatefulWidget {
  const _CashbackSweep({required this.child});
  final Widget child;
  @override
  State<_CashbackSweep> createState() => _CashbackSweepState();
}

class _CashbackSweepState extends State<_CashbackSweep>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1440),
  );
  Timer? cycle;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled =
        TickerMode.of(context) && !MediaQuery.disableAnimationsOf(context);
    if (enabled && cycle == null) {
      motion.forward(from: 0);
      // Keep the remaining 52% of the three-second cycle free of frame callbacks.
      cycle = Timer.periodic(
        const Duration(seconds: 3),
        (_) => motion.forward(from: 0),
      );
    } else if (!enabled && cycle != null) {
      cycle?.cancel();
      cycle = null;
      motion.reset();
    }
  }

  @override
  void dispose() {
    cycle?.cancel();
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: motion,
      child: widget.child,
      builder: (_, child) {
        final shift = 1.6 * (1 - Curves.ease.transform(motion.value));
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) =>
              const LinearGradient(
                begin: Alignment(-1, -.5),
                end: Alignment(1, .5),
                colors: [
                  Color(0xff843306),
                  Color(0xffbf5200),
                  Color(0xffffb51e),
                  Color(0xffac4900),
                  Color(0xff843306),
                ],
                stops: [.15, .34, .47, .60, .85],
              ).createShader(
                Rect.fromLTWH(
                  rect.left - shift * rect.width,
                  rect.top,
                  2.6 * rect.width,
                  rect.height,
                ),
              ),
          child: child,
        );
      },
    ),
  );
}
