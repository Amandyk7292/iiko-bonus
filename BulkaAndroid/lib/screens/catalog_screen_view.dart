part of '../main.dart';

extension _CatalogScreenView on _CatalogScreenState {
  double get _catalogSearchHeight => max(
    48,
    MediaQuery.textScalerOf(context).scale(BulkaTypeScale.body) * 1.3 + 24,
  );

  double get _catalogCategoryHeight => max(
    48,
    MediaQuery.textScalerOf(context).scale(BulkaTypeScale.bodySmall) * 1.2 + 18,
  );

  double _catalogToolsHeight(bool categories) =>
      _catalogSearchHeight + 8 + (categories ? _catalogCategoryHeight + 8 : 0);

  Widget _buildCatalogToolsHeader({
    required bool showCategorySelector,
    bool loadingCategories = false,
  }) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    final categories = _catalogFeedLayout?.categoryOffsets.keys.toList() ?? [];
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(BulkaRadii.control),
      borderSide: BorderSide(color: colors.cardBorder),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: _catalogSearchHeight,
                  child: TextField(
                    key: const ValueKey('catalog-sticky-search'),
                    controller: _searchController,
                    onChanged: _queueSearch,
                    onSubmitted: _submitSearch,
                    textInputAction: TextInputAction.search,
                    autofillHints: const <String>[],
                    autocorrect: false,
                    enableSuggestions: false,
                    style: TextStyle(
                      fontSize: BulkaTypeScale.body,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          (MediaQuery.textScalerOf(context).scale(1) > 1.3
                                  ? 'search_hint'
                                  : 'catalog_search')
                              .tr,
                      hintMaxLines: 1,
                      hintStyle: TextStyle(color: colors.mutedText),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: colors.brandBrown,
                      ),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              onPressed: _clearSearch,
                              tooltip: 'catalog_clear_search'.tr,
                              icon: const Icon(Icons.close_rounded, size: 20),
                            ),
                      filled: true,
                      fillColor: scheme.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      border: border,
                      enabledBorder: border,
                      focusedBorder: border.copyWith(
                        borderSide: BorderSide(
                          color: colors.brandGold,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                key: const ValueKey('catalog-favorites-toggle'),
                onPressed: () {
                  unawaited(BulkaMotion.selection());
                  _updateCatalogState(() => _favoritesOnly = !_favoritesOnly);
                },
                tooltip: 'catalog_favorites'.tr,
                isSelected: _favoritesOnly,
                style: IconButton.styleFrom(
                  backgroundColor: _favoritesOnly
                      ? colors.brandBrown
                      : scheme.surface,
                  foregroundColor: _favoritesOnly
                      ? Colors.white
                      : colors.brandBrown,
                  fixedSize: Size(48, _catalogSearchHeight),
                  padding: EdgeInsets.zero,
                  side: BorderSide(color: colors.cardBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(BulkaRadii.control),
                  ),
                ),
                icon: Icon(
                  _favoritesOnly
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 25,
                ),
              ),
              const SizedBox(width: 4),
              _buildFilterButton(
                filterActive: _filterActive,
                key: const ValueKey('catalog-results-filter'),
              ),
            ],
          ),
        ),
        if (showCategorySelector)
          SizedBox(
            height: _catalogCategoryHeight + 8,
            child: ValueListenableBuilder<String>(
              valueListenable: _activeCatalogCategory,
              builder: (context, selected, _) => SingleChildScrollView(
                key: const ValueKey('catalog-category-strip'),
                controller: _categoryStripController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(7, 0, 7, 8),
                child: Row(
                  children: [
                    for (final category in [
                      _catalogAllCategoryKey,
                      ...categories,
                    ])
                      Padding(
                        key: _categoryChipKeys.putIfAbsent(
                          category,
                          () => GlobalKey(),
                        ),
                        padding: const EdgeInsets.only(right: 3),
                        child: _CatalogCategoryChip(
                          key: ValueKey('catalog-category-chip-$category'),
                          label: category == _catalogAllCategoryKey
                              ? 'catalog_view_all'.tr
                              : category,
                          height: _catalogCategoryHeight,
                          selected: selected == category,
                          onTap: () => _navigateToCatalogCategory(category),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          )
        else if (loadingCategories)
          ExcludeSemantics(
            child: Padding(
              key: const ValueKey('catalog-category-skeleton-strip'),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SizedBox(
                height: _catalogCategoryHeight,
                child: const Row(
                  children: [
                    _CatalogSkeletonBox(width: 30, height: 10, radius: 4),
                    SizedBox(width: 22),
                    _CatalogSkeletonBox(width: 64, height: 10, radius: 4),
                    SizedBox(width: 22),
                    _CatalogSkeletonBox(width: 47, height: 10, radius: 4),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCatalogFulfillmentSource() {
    final colors = context.bulkaColors;
    final branchName =
        _selectedBakeryLocation?.name.trim() ??
        _selectedBakery.split(',').first.trim();
    final caption = _orderType == 'delivery'
        ? (_selectedDeliveryAddress?.displayAddress ??
              'checkout_select_delivery_address'.tr)
        : (branchName.isEmpty ? 'catalog_action'.tr : branchName);
    final label = '$_catalogMenuTitle · $caption';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Semantics(
        button: true,
        label: label,
        onTap: _selectFulfillmentSource,
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('catalog-fulfillment-banner-$_orderType'),
          onTap: _selectFulfillmentSource,
          borderRadius: BorderRadius.circular(BulkaRadii.control),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  color: colors.mutedText,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Tooltip(
                    message: label,
                    excludeFromSemantics: true,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: _descriptionFont,
                        fontSize: BulkaTypeScale.caption,
                        color: colors.mutedText,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.mutedText,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterButton({required bool filterActive, Key? key}) {
    final colors = context.bulkaColors;
    return IconButton(
      key: key,
      onPressed: _openFilterModal,
      tooltip: 'catalog_filter'.tr,
      style: IconButton.styleFrom(
        backgroundColor: filterActive
            ? _bulkaYellow
            : Theme.of(context).colorScheme.surface,
        foregroundColor: colors.brandBrown,
        fixedSize: Size(48, _catalogSearchHeight),
        padding: EdgeInsets.zero,
        side: BorderSide(
          color: filterActive ? _bulkaYellow : colors.cardBorder,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BulkaRadii.control),
        ),
      ),
      icon: Badge(
        isLabelVisible: filterActive,
        backgroundColor: colors.brandBrown,
        smallSize: 8,
        child: const Icon(Icons.tune_rounded, size: 22),
      ),
    );
  }
}
