part of '../main.dart';

const _catalogSun = Color(0xffffc83c);
const _catalogInk = Color(0xff502610);
const _catalogSoft = Color(0xfff2ede4);

extension _CatalogScreenView on _CatalogScreenState {
  double get _catalogSourceHeight =>
      max(46, MediaQuery.textScalerOf(context).scale(24) * 1.25 + 6);
  double get _catalogSearchHeight =>
      max(46, MediaQuery.textScalerOf(context).scale(16) * 1.3 + 16);
  double get _catalogCategoryHeight =>
      max(44, MediaQuery.textScalerOf(context).scale(13) * 1.2 + 16);
  double _catalogToolsHeight(bool categories) =>
      MediaQuery.paddingOf(context).top +
      12 +
      _catalogSourceHeight +
      9 +
      _catalogSearchHeight +
      (categories ? _catalogCategoryHeight + 12 : 0) +
      15;

  Widget _buildCatalogToolsHeader({
    required bool showCategorySelector,
    bool loadingCategories = false,
  }) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    final categories = _hasMore && !_filterActive
        ? _categories.skip(1).toSet().toList()
        : _catalogFeedLayout?.categoryOffsets.keys.toList() ?? [];
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide.none,
    );
    ButtonStyle actionStyle(bool active) => IconButton.styleFrom(
      backgroundColor: active ? _catalogInk : const Color(0xb3fff9e5),
      foregroundColor: active ? Colors.white : _catalogInk,
      fixedSize: const Size.square(46),
      minimumSize: const Size.square(46),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
      shape: const CircleBorder(),
    );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: _catalogSun),
          Opacity(
            opacity: .65,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                image: DecorationImage(
                  image: AssetImage(
                    'assets/brand/launch-brandbook-pattern.webp',
                  ),
                  alignment: Alignment.centerRight,
                  fit: BoxFit.cover,
                ),
              ),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xffffd45b), Color(0x0fffcb38)],
                    stops: [.12, 1],
                  ),
                ),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12 + MediaQuery.paddingOf(context).top,
                    16,
                    9,
                  ),
                  child: SizedBox(
                    height: _catalogSourceHeight,
                    child: Row(
                      children: [
                        Expanded(child: _buildCatalogFulfillmentSource()),
                        const SizedBox(width: 8),
                        IconButton(
                          key: const ValueKey('catalog-favorites-toggle'),
                          onPressed: () {
                            unawaited(BulkaMotion.selection());
                            _updateCatalogState(
                              () => _favoritesOnly = !_favoritesOnly,
                            );
                          },
                          tooltip: 'catalog_favorites'.tr,
                          isSelected: _favoritesOnly,
                          style: actionStyle(_favoritesOnly),
                          icon: Icon(
                            _favoritesOnly
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          key: const ValueKey('catalog-results-filter'),
                          onPressed: _openFilterModal,
                          tooltip: 'catalog_filter'.tr,
                          style: actionStyle(_filterActive),
                          icon: const Icon(Icons.tune_rounded, size: 20),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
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
                        hintStyle: TextStyle(
                          color: colors.mutedText,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: _catalogInk,
                          size: 20,
                        ),
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                onPressed: _clearSearch,
                                tooltip: 'catalog_clear_search'.tr,
                                icon: const Icon(Icons.close_rounded, size: 20),
                              ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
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
                if (showCategorySelector || loadingCategories)
                  SizedBox(
                    height: _catalogCategoryHeight + 12,
                    child: TweenAnimationBuilder<double>(
                      duration: BulkaMotion.duration(
                        context,
                        const Duration(milliseconds: 230),
                      ),
                      curve: Curves.easeOutCubic,
                      tween: Tween(end: showCategorySelector ? 1.0 : 0.0),
                      builder: (context, value, child) => Stack(
                        fit: StackFit.expand,
                        children: [
                          if (value < 1)
                            IgnorePointer(
                              child: ExcludeSemantics(
                                child: Opacity(
                                  opacity: 1 - value,
                                  child: Padding(
                                    key: const ValueKey(
                                      'catalog-category-skeleton-strip',
                                    ),
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      16,
                                      0,
                                    ),
                                    child: _TabSkeleton(
                                      height: _catalogCategoryHeight,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (child != null)
                            Opacity(opacity: value, child: child),
                        ],
                      ),
                      child: !showCategorySelector
                          ? null
                          : ValueListenableBuilder<String>(
                              valueListenable: _activeCatalogCategory,
                              builder: (context, selected, _) =>
                                  SingleChildScrollView(
                                    key: const ValueKey(
                                      'catalog-category-strip',
                                    ),
                                    controller: _categoryStripController,
                                    scrollDirection: Axis.horizontal,
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      16,
                                      0,
                                    ),
                                    child: CustomPaint(
                                      painter: _CategoryInk(this, selected),
                                      child: Row(
                                        children: [
                                          for (final category in [
                                            _catalogAllCategoryKey,
                                            ...categories,
                                          ])
                                            Padding(
                                              key: _categoryChipKeys
                                                  .putIfAbsent(
                                                    category,
                                                    () => GlobalKey(),
                                                  ),
                                              padding: const EdgeInsets.only(
                                                right: 4,
                                              ),
                                              child: _CatalogCategoryChip(
                                                key: ValueKey(
                                                  'catalog-category-chip-$category',
                                                ),
                                                label:
                                                    category ==
                                                        _catalogAllCategoryKey
                                                    ? 'catalog_view_all'.tr
                                                    : category,
                                                height: _catalogCategoryHeight,
                                                selected: selected == category,
                                                onTap: () =>
                                                    _navigateToCatalogCategory(
                                                      category,
                                                    ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogFulfillmentSource() {
    final branchName =
        _selectedBakeryLocation?.name.trim() ??
        _selectedBakery.split(',').first.trim();
    final caption = _orderType == 'delivery'
        ? (_selectedDeliveryAddress?.displayAddress ??
              'checkout_select_delivery_address'.tr)
        : (branchName.isEmpty ? 'catalog_action'.tr : branchName);
    final label = '$_catalogMenuTitle · $caption';

    return Semantics(
      button: true,
      label: label,
      onTap: _selectFulfillmentSource,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('catalog-fulfillment-banner-$_orderType'),
        onTap: _selectFulfillmentSource,
        borderRadius: BorderRadius.circular(16),
        child: Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              color: _catalogInk,
              size: 17,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _catalogMenuTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: _descriptionFont,
                      fontSize: 11,
                      height: 1.2,
                      color: _catalogInk,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Tooltip(
                    message: caption,
                    excludeFromSemantics: true,
                    child: Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: _descriptionFont,
                        fontSize: 13,
                        height: 1.2,
                        color: _catalogInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: _catalogInk,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
}
