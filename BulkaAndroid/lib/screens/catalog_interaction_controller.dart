part of '../main.dart';

/// Match checkout's nearest branch with an available delivery time. Schedules
/// and capacity come from the server, including overnight and future slots.
Future<BakeryLocation?> resolveCatalogDeliveryBranch(
  BulkaApiClient api,
  DeliveryAddress address, {
  DateTime? now,
}) async {
  final locations = await api.getFulfillmentLocations();
  final candidates = <({BakeryLocation branch, double distance})>[];
  String cityKey(String city) => city
      .trim()
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceFirst(RegExp(r'^(?:город|г)\.?\s*'), '')
      .replaceAll(RegExp(r'[^a-zа-я0-9]'), '');
  final city = cityKey(address.location.city);
  for (final branch in locations) {
    final latitude = branch.latitude;
    final longitude = branch.longitude;
    if (!branch.active ||
        !branch.deliveryEnabled ||
        city.isEmpty ||
        cityKey(branch.city) != city ||
        latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      continue;
    }
    final distance = distanceBetweenCoordinatesKm(
      firstLatitude: latitude,
      firstLongitude: longitude,
      secondLatitude: address.location.latitude,
      secondLongitude: address.location.longitude,
    );
    if (distance.isFinite) candidates.add((branch: branch, distance: distance));
  }
  candidates.sort((left, right) {
    final distance = left.distance.compareTo(right.distance);
    return distance != 0 ? distance : left.branch.id.compareTo(right.branch.id);
  });
  final checkedAt = now ?? DateTime.now();
  BakeryLocation? fallback;
  for (final candidate in candidates) {
    try {
      final slots = await api.getFulfillmentSlots(
        branchId: candidate.branch.id,
        orderType: 'delivery',
        days: 1,
      );
      if (slots.any(
        (slot) =>
            slot.remaining > 0 &&
            !slot.startsAt.isBefore(slot.serverTime ?? checkedAt),
      )) {
        return candidate.branch;
      }
    } on FulfillmentSlotsUnavailable {
      // Try the next serving branch, as checkout does.
    } catch (_) {
      // A transient slot read must not prevent browsing a branch menu.
      if (bakeryHoursToday(candidate.branch, checkedAt).open != false) {
        fallback ??= candidate.branch;
      }
    }
  }
  return fallback ?? candidates.firstOrNull?.branch;
}

extension _CatalogInteractionController on _CatalogScreenState {
  String get _catalogMenuTitle => switch (_orderType) {
    'delivery' => 'order_delivery'.tr,
    _ => 'order_pickup'.tr,
  };

  Future<BakeryLocation?> _resolveDeliveryBranch(DeliveryAddress address) =>
      resolveCatalogDeliveryBranch(_api, address);

  List<CatalogProduct> get _filteredProducts {
    // Reuse products until menu/filter inputs change. Quantities
    // and transitions do not change product ordering or row measurements.
    return memoizedInput<List<CatalogProduct>>(
      this,
      [
        _allProducts,
        _searchQuery,
        _favoritesOnly,
        _favoriteProductIds,
        _sort,
        _onlyInStock,
        _dietaryFilters,
        _excludedAllergens,
        AppLang.current,
      ],
      () => _applyActiveProductFilters(
        _allProducts,
        includeSearch: true,
        includeFavorites: true,
      ),
    );
  }

  bool get _filterActive => _CatalogFilterResult(
    sort: _sort,
    onlyInStock: _onlyInStock,
    dietaryTags: _dietaryFilters,
    excludedAllergens: _excludedAllergens,
  ).isActive;

  List<CatalogProduct> _applyActiveProductFilters(
    Iterable<CatalogProduct> source, {
    required bool includeSearch,
    required bool includeFavorites,
    _CatalogFilterResult? preview,
  }) {
    final candidates = source.where((p) {
      // Use the same branch availability flag as the product's order button.
      if ((preview?.onlyInStock ?? _onlyInStock) && p.isStopListed)
        return false;
      final matchesFavorite =
          !includeFavorites ||
          !_favoritesOnly ||
          _favoriteProductIds.contains(p.id);
      final normalizedTags = p.dietaryTags.map(normalizeCatalogSearch).toSet();
      final normalizedAllergens = p.allergens
          .map(normalizeCatalogSearch)
          .toSet();
      final matchesDiet = (preview?.dietaryTags ?? _dietaryFilters).every(
        (tag) => normalizedTags.contains(normalizeCatalogSearch(tag)),
      );
      final avoidsAllergens = (preview?.excludedAllergens ?? _excludedAllergens)
          .every(
            (allergen) =>
                !normalizedAllergens.contains(normalizeCatalogSearch(allergen)),
          );
      return matchesFavorite && matchesDiet && avoidsAllergens;
    }).toList();
    final products = !includeSearch || _searchQuery.trim().isEmpty
        ? candidates
        : rankCatalogProducts(candidates, _searchQuery);
    switch (_sort) {
      case _CatalogSort.priceLow:
        products.sort((a, b) {
          final priceComparison = a.price.compareTo(b.price);
          return priceComparison != 0
              ? priceComparison
              : catalogAlphabeticalCompare(a.title, b.title);
        });
        break;
      case _CatalogSort.priceHigh:
        products.sort((a, b) {
          final priceComparison = b.price.compareTo(a.price);
          return priceComparison != 0
              ? priceComparison
              : catalogAlphabeticalCompare(a.title, b.title);
        });
        break;
      case _CatalogSort.menu:
        if (!includeSearch || _searchQuery.trim().isEmpty) {
          products.sort((a, b) => catalogAlphabeticalCompare(a.title, b.title));
        }
        break;
    }
    return catalogProductsWithStopListLast(
      products,
      prioritizeHits:
          _sort == _CatalogSort.menu &&
          (!includeFavorites || !_favoritesOnly) &&
          (!includeSearch || _searchQuery.trim().isEmpty),
    );
  }

  List<String> get _availableDietaryTags =>
      _allProducts
          .expand((product) => product.dietaryTags)
          .where(_isDietaryFilterTag)
          .toSet()
          .toList()
        ..sort();

  List<String> get _availableAllergens =>
      _allProducts.expand((product) => product.allergens).toSet().toList()
        ..sort();

  Future<void> _openFilterModal() async {
    // Filter options must include tags from off-screen categories.
    while (mounted && _hasMore && !_usingCachedMenu && _activeMenuLoads == 0) {
      final count = _allProducts.length;
      await _nextPage();
      if (!mounted || count >= _allProducts.length) break;
    }
    if (!mounted || !_wasActive) return;
    await _navigationGate.run(() async {
      final result = await showModalBottomSheet<_CatalogFilterResult>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        sheetAnimationStyle: BulkaMotion.sheetStyle(context),
        builder: (sheetContext) => _CatalogFilterScreen(
          count: (draft) => _hasMore
              ? null
              : _applyActiveProductFilters(
                  _allProducts,
                  includeSearch: true,
                  includeFavorites: true,
                  preview: draft,
                ).length,
          initialSort: _sort,
          initialOnlyInStock: _onlyInStock,
          dietaryTags: _availableDietaryTags,
          allergens: _availableAllergens,
          initialDietaryTags: _dietaryFilters,
          initialExcludedAllergens: _excludedAllergens,
        ),
      );
      if (!mounted || result == null) return;
      _updateCatalogState(() {
        _sort = result.sort;
        _onlyInStock = result.onlyInStock;
        _dietaryFilters = result.dietaryTags;
        _excludedAllergens = result.excludedAllergens;
      });
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    _updateCatalogState(() => _searchQuery = '');
  }

  void _resetCatalogFilters({bool keepQuery = false}) {
    _searchDebounce?.cancel();
    if (!keepQuery) _searchController.clear();
    _updateCatalogState(() {
      if (!keepQuery) _searchQuery = '';
      _sort = _CatalogSort.menu;
      _onlyInStock = false;
      _dietaryFilters = const {};
      _excludedAllergens = const {};
      _favoritesOnly = false;
    });
  }

  bool closeCategoryPage() {
    if (_openedCategory == null) return false;
    _updateCatalogState(() {
      _openedCategory = null;
    });
    _pendingCategoryScroll = _catalogAllCategoryKey;
    _scheduleCatalogScrollSync();
    _pendingClientUri = Uri(path: '/catalog');
    publishClientRoute(_pendingClientUri!, replace: true);
    return true;
  }

  void _navigateToCatalogCategory(String category) {
    if (category.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    BulkaMotion.selection();
    _updateCatalogState(() {
      _openedCategory = category == _catalogAllCategoryKey ? null : category;
    });
    _pendingCategoryScroll = category;
    _moveTab(category, tapped: true);
    _revealActiveCategoryChip(category);
    _checkNextPage();
    _scheduleCatalogScrollSync();
    _pendingClientUri = _openedCategory == null
        ? Uri(path: '/catalog')
        : _CatalogScreenState._categoryClientUri(category);
    publishClientRoute(_pendingClientUri!);
  }

  Future<bool> _ensureOrderTypeSelected(CatalogProduct product) async {
    if (_hasFulfillmentSelection) return true;
    if (_orderTypeDialogOpen || !mounted) return false;
    _orderTypeDialogOpen = true;
    final chooseOrderType = await showDialog<bool>(
      context: context,
      animationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (dialogContext) => BulkaActionDialog(
        scrollable: true,
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton(
                key: const ValueKey('catalog-order-type-required-cancel'),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: _bulkaBrown, width: 1.5),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(
                  'catalog_continue_browsing'.tr,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('catalog-order-type-required-ok'),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(
                  'catalog_select_order_type_ok'.tr,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    _orderTypeDialogOpen = false;
    if (chooseOrderType == true && mounted) {
      _productPendingFulfillment = product.id;
      if (_productRouteOpen) Navigator.of(context).pop();
      closeCategoryPage();
      widget.onRequestOrderType?.call();
    }
    return false;
  }

  void _resumeProductAfterFulfillment() {
    final productId = _productPendingFulfillment;
    if (productId == null ||
        !_hasFulfillmentSelection ||
        _selectedBakeryId.isEmpty) {
      return;
    }
    // Resume only after a fresh branch menu arrives; never add an item using
    // availability or prices from the city-wide preview.
    _productPendingFulfillment = null;
    CatalogProduct? product;
    for (final candidate in _allProducts) {
      if (candidate.id == productId) {
        product = candidate;
        break;
      }
    }
    if (product == null || product.isStopListed) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('catalog_selected_product_unavailable'.tr)),
      );
      return;
    }
    _pendingClientUri = _CatalogScreenState._productClientUri(product);
    publishClientRoute(_pendingClientUri!);
  }

  Future<void> _setProductQuantity(
    CatalogProduct product,
    num quantity, {
    ValueChanged<bool>? onConfirmed,
  }) async {
    if (product.isStopListed) return;
    final menuScope = _menuEndpoint;
    final cart = context.read<CartProvider>();
    final previous = cart.getQuantity(product.id);
    var requested = quantity;
    if (requested > previous &&
        !_api.isAuthenticated &&
        widget.staff?.canOpenPortal != true) {
      final signedIn =
          await (widget.onRequireAuth?.call() ?? Future.value(false));
      if (!mounted ||
          !signedIn ||
          !_api.isAuthenticated ||
          _menuEndpoint != menuScope) {
        return;
      }
    }
    if (requested != previous && await _productRequiresDetails(product)) {
      if (mounted && _menuEndpoint == menuScope) {
        await _openProductDetails(product);
      }
      return;
    }
    if (!mounted || _menuEndpoint != menuScope) return;
    if (requested > previous && !await _ensureOrderTypeSelected(product)) {
      return;
    }
    if (!mounted || _menuEndpoint != menuScope) return;
    if (requested > previous && !await _ensureSelectedBranchOpen()) return;
    if (!mounted || _menuEndpoint != menuScope) return;
    if (previous == 0 && requested > 0 && product.quantityStep < 1) {
      final selectedWeight = await showCatalogWeightPicker(
        context,
        product: product,
      );
      if (!mounted || _menuEndpoint != menuScope || selectedWeight == null) {
        return;
      }
      requested = selectedWeight;
    }
    final next = requested.clamp(0, _catalogProductQuantityLimit(product));
    if (next <= 0) {
      cart.removeItem(product.id);
      if (previous > 0) {
        _api.trackEvent(
          'remove_from_cart',
          productId: product.id,
          branchId: _selectedBakeryId,
        );
      }
    } else {
      if (previous == 0) {
        final wasInCart = cart.getQuantity(product.id) > 0;
        cart.addItem(
          productId: product.id,
          name: product.title,
          price: product.price,
          imageUrl: product.imageUrl,
          weightGrams: product.weightGrams,
          isStopListed: product.isStopListed,
          quantityStep: product.quantityStep,
          unit: product.unit,
          quantity: next,
        );
        final added = !wasInCart && cart.getQuantity(product.id) > 0;
        if (added) {
          _api.trackEvent(
            'add_to_cart',
            productId: product.id,
            branchId: _selectedBakeryId,
            properties: {'price': product.price},
          );
        }
      }
      if (previous > 0) cart.setQuantity(product.id, next);
    }
    if (!_productRouteOpen && TickerMode.of(context)) {
      final actual = cart.getQuantity(product.id);
      if (actual != previous) {
        onConfirmed?.call(actual < previous);
      }
    }
    unawaited(
      next > previous && previous == 0
          ? BulkaMotion.lightImpact()
          : BulkaMotion.selection(),
    );
  }

  double _catalogContentBottomInset(BuildContext context) =>
      BulkaLayout.bottomNavContentInset(context);
}
