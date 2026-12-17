part of '../main.dart';

extension _OrdersCartEmptyView on _OrdersScreenState {
  _LiveRefresh _createPopularRefresh() => _LiveRefresh(
    widget.api,
    {'menu', 'locations', 'favorites', 'customer.updated'},
    _loadPopularProducts,
    active: () =>
        mounted &&
        _popularVisible &&
        !_checkoutOpen &&
        (_cartProvider?.items.isEmpty == true || _usesCartPanel),
    busy: () => _popularLoading,
    acceptEvent: (event) {
      final data = _asMap(event['data']);
      final branch = _asString(data['branchId']);
      return branch.isEmpty || branch == _popularBranchId;
    },
  );

  void _ensurePopularProducts() => _popularLive.request(immediate: true);

  ({String key, String orderType, String branchId}) _popularContext(
    SharedPreferences prefs,
  ) {
    final savedType = prefs.getString('selected_order_type')?.trim() ?? '';
    final orderType = _orderTypeFromWire(widget.orderType).wireValue;
    final branchId =
        prefs.getString('selected_bakery_location_id_$orderType')?.trim() ??
        (savedType == orderType
            ? prefs.getString('selected_bakery_location_id')?.trim()
            : null) ??
        '';
    return (
      key:
          '${AppLang.current}:$orderType:$branchId:${widget.selectionRevision}:${widget.api.sessionCacheScope}',
      orderType: orderType,
      branchId: branchId,
    );
  }

  Future<void> _loadPopularProducts() async {
    _popularLoading = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final scope = _popularContext(prefs);
      final api = widget.api;
      bool isCurrent() =>
          mounted &&
          _popularVisible &&
          !_checkoutOpen &&
          identical(api, widget.api) &&
          scope.key == _popularContext(prefs).key;
      if (_popularScope != scope.key) {
        _updateOrdersState(() {
          _popularScope = scope.key;
          _popularBranchId = scope.branchId;
          _popularProducts = const [];
        });
      }
      var branchId = scope.branchId;
      if (scope.orderType == 'delivery') {
        final address = await AddressRepository(
          api: api,
        ).loadSelectedAddress(preferCached: true);
        branchId = address == null
            ? ''
            : (await resolveCatalogDeliveryBranch(api, address))?.id ?? '';
      }

      if (!isCurrent()) return;
      // A city-wide menu has no branch stock and cannot supply addable items.
      if (branchId.isEmpty) {
        _updateOrdersState(() => _popularProducts = const []);
        return;
      }

      final endpoint = Uri(
        path: '/api/guest/menu',
        queryParameters: {'orderType': scope.orderType, 'branchId': branchId},
      ).toString();
      final recommendations = _loadRecommendationIds();
      final Map<String, dynamic> payload;
      final List products;
      try {
        payload = await api._get(endpoint);
        final rows = payload['products'];
        if (payload['success'] != true || rows is! List) {
          throw ApiException(_messageFrom(payload, 'error_network'.tr));
        }
        products = rows;
      } catch (_) {
        if (isCurrent()) _updateOrdersState(() => _popularProducts = const []);
        rethrow;
      }
      if (!isCurrent()) return;
      _popularBranchId = branchId;
      // For delivery, a menu lookup may pick a different branch from pricing.
      if (!PendingChatGptCartLink.isPending &&
          (scope.orderType != 'delivery' ||
              _cartQuote?.raw['branchId'] == branchId)) {
        _cartProvider?.reconcileMenu(
          products.map((value) {
            final raw = _asMap(value);
            final available = raw['availableQuantity'] ?? raw['inStockCount'];
            final stock = available is num
                ? available
                : num.tryParse('$available');
            return CartProductSnapshot(
              id: _asString(raw['id']),
              name: _asString(raw['name']),
              price: (raw['price'] as num?)?.round() ?? 0,
              imageUrl: _asString(raw['imageUrl']),
              weightGrams: (raw['weightGrams'] as num?)?.round(),
              isStopListed:
                  raw['catalogAvailable'] == false ||
                  raw['onlineOrderable'] == false ||
                  raw['inStopList'] == true ||
                  (stock != null && stock <= 0),
              quantityStep: raw['quantityStep'] as num? ?? 1,
              unit: _asString(raw['unit'], fallback: 'шт.'),
            );
          }),
        );
      }
      final recommendationIds = await recommendations;
      if (!isCurrent()) return;
      final suggestions = _suggestionsFromMenu(payload, recommendationIds);
      _updateOrdersState(() => _popularProducts = suggestions);
    } finally {
      _popularLoading = false;
    }
  }

  Future<List<String>> _loadRecommendationIds() async {
    if (!widget.api.isAuthenticated) return const [];
    try {
      return await widget.api.getRecommendationProductIds();
    } catch (_) {
      return const [];
    }
  }

  List<_CartSuggestion> _suggestionsFromMenu(
    Map<String, dynamic>? payload,
    List<String> recommendationIds,
  ) {
    if (payload == null) return const [];
    final ranking = {
      for (var index = 0; index < recommendationIds.length; index++)
        recommendationIds[index]: index,
    };
    final indexed = <({int index, _CartSuggestion product})>[];
    final seen = <String>{};
    final products = payload['products'] as List? ?? const [];
    for (var index = 0; index < products.length; index++) {
      final raw = _asMap(products[index]);
      final id = _asString(raw['id']).trim();
      final nameValue = raw['name'];
      final names = _asMap(nameValue);
      final name = _catalogDisplayName(
        names.isEmpty
            ? nameValue
            : names[AppLang.current] ?? names['ru'] ?? names['kk'] ?? '',
      );
      final price = (raw['price'] as num?)?.round() ?? 0;
      final available = raw['availableQuantity'] ?? raw['inStockCount'];
      final availableCount = available is num
          ? available
          : num.tryParse('$available');
      final step = raw['quantityStep'] as num? ?? 1;
      final increment = step < 1 ? max<num>(step, 0.5) : 1;
      if (id.isEmpty ||
          name.isEmpty ||
          price <= 0 ||
          !seen.add(id) ||
          raw['catalogAvailable'] == false ||
          raw['onlineOrderable'] == false ||
          raw['inStopList'] == true ||
          !step.isFinite ||
          step <= 0 ||
          (availableCount != null &&
              (!availableCount.isFinite || availableCount < increment))) {
        continue;
      }
      indexed.add((
        index: index,
        product: _CartSuggestion(
          id: id,
          name: name,
          price: price,
          imageUrl: _asString(raw['imageUrl']),
          weightGrams: (raw['weightGrams'] as num?)?.round(),
          quantityStep: step,
          unit: _asString(raw['unit']).isEmpty ? 'шт.' : _asString(raw['unit']),
          availableQuantity: availableCount,
        ),
      ));
    }
    indexed.sort((a, b) {
      final aRank = ranking[a.product.id];
      final bRank = ranking[b.product.id];
      if (aRank != null || bRank != null) {
        return (aRank ?? 100000).compareTo(bRank ?? 100000);
      }
      return a.index.compareTo(b.index);
    });
    return indexed
        .take(_usesCartPanel && _cartProvider?.items.isNotEmpty == true ? 8 : 3)
        .map((entry) => entry.product)
        .toList();
  }

  void _addSuggestedProduct(_CartSuggestion product) {
    final cart = context.read<CartProvider>();
    final previous = cart.getQuantity(product.id);
    if (previous + product.increment >
        (product.availableQuantity ?? CartProvider.maxItemQuantity)) {
      _ensurePopularProducts();
      return;
    }
    cart.addItem(
      productId: product.id,
      name: product.name,
      price: product.price,
      imageUrl: product.imageUrl,
      weightGrams: product.weightGrams,
      quantityStep: product.quantityStep,
      unit: product.unit,
    );
    if (cart.getQuantity(product.id) > previous) {
      BulkaMotion.lightImpact();
      widget.api.trackEvent(
        'add_to_cart',
        productId: product.id,
        branchId: _popularBranchId,
        properties: {'price': product.price},
      );
    }
  }

  void _openCatalog() {
    final callback = widget.onExplore;
    if (callback != null) {
      callback();
      return;
    }
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const LocationsScreen()));
  }

  Widget _compactEmptyCart(BuildContext context) {
    final colors = context.bulkaColors;
    final close = widget.onClose!;
    final canExpand = _popularProducts.isNotEmpty;
    void expand() {
      if (canExpand) setState(() => _showSuggestions = true);
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        key: const ValueKey('compact-empty-cart'),
        color: _storefrontBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragEnd: (event) {
                  final speed = event.primaryVelocity ?? 0;
                  if (speed > 150) close();
                  if (speed < -150) expand();
                },
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: Semantics(
                        button: canExpand,
                        label: canExpand ? 'cart_popular_title'.tr : null,
                        child: GestureDetector(
                          key: const ValueKey('empty-cart-handle'),
                          behavior: HitTestBehavior.opaque,
                          onTap: canExpand ? expand : null,
                          child: Center(
                            child: Container(
                              width: 38,
                              height: 4,
                              decoration: BoxDecoration(
                                color: const Color(0xffd5c6b9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      child: IconButton(
                        onPressed: close,
                        tooltip: 'close_tooltip'.tr,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: colors.brandBrown,
                          minimumSize: const Size.square(34),
                        ),
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  2,
                  18,
                  18 + BulkaLayout.safeBottomInset(context),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Image.asset(
                          'assets/brand/cart_empty_basket.webp',
                          width: 76,
                          height: 80,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'cart_empty_title'.tr,
                                style: TextStyle(
                                  fontFamily: _headingFont,
                                  fontSize: 17,
                                  color: colors.brandBrown,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'cart_empty_choice'.tr,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: colors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    GradientButton(
                      onPressed: _openCatalog,
                      height: 48,
                      borderRadius: 16,
                      child: Text(
                        'cart_action'.tr,
                        style: const TextStyle(
                          fontFamily: _headingFont,
                          fontSize: 14,
                        ),
                      ),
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

  Widget _buildEmptyState(BuildContext context) {
    final colors = context.bulkaColors;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        18,
        16,
        _usesCartPanel
            ? BulkaLayout.safeBottomInset(context) + 16
            : BulkaLayout.bottomNavContentInset(context),
      ),
      children: [
        Padding(
          key: const ValueKey('cart-empty-state'),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            children: [
              Image.asset(
                'assets/brand/cart_empty_basket.webp',
                width: 92,
                height: 92,
                excludeFromSemantics: true,
              ),
              const SizedBox(height: 16),
              Text(
                'cart_empty_title'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.brandBrown,
                  fontFamily: _headingFont,
                  fontSize: BulkaTypeScale.pageTitle,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'cart_empty_sub'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.mutedText,
                  fontSize: BulkaTypeScale.body,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: GradientButton(
                  onPressed: _openCatalog,
                  child: Text(
                    'cart_action'.tr,
                    style: const TextStyle(
                      fontFamily: _headingFont,
                      fontSize: BulkaTypeScale.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_popularProducts.isNotEmpty) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'cart_popular_title'.tr,
                  style: const TextStyle(
                    fontFamily: _headingFont,
                    color: _textDark,
                    fontSize: BulkaTypeScale.titleSmall,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: _openCatalog,
                child: Text('cart_action'.tr),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            key: const ValueKey('cart-popular-products'),
            height: 206,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _popularProducts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) => _CartPopularProductCard(
                product: _popularProducts[index],
                onAdd: () => _addSuggestedProduct(_popularProducts[index]),
                onTap: () {
                  final productId = _popularProducts[index].id;
                  final callback = widget.onOpenProduct;
                  if (callback != null) {
                    callback(productId);
                  } else {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => CatalogScreen(
                          cashbackPercent:
                              widget.customer?.tier?.percent ??
                              widget.customer?.cashbackPercent ??
                              0,
                          api: widget.api,
                          initialClientUri: productClientUri(productId),
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}
