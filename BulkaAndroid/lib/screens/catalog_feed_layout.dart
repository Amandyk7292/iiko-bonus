part of '../main.dart';

class _CatalogFeedRow {
  const _CatalogFeedRow({required this.extent, this.category, this.products});
  final double extent;
  final String? category;
  final List<CatalogProduct>? products;
}

// Known row extents let the lazy list jump directly to a distant category.
// Text is measured with the same font, width and text scaling as the cards.
class _CatalogFeedLayout {
  _CatalogFeedLayout({
    required this.products,
    required this.categoryOrder,
    required this.width,
    required this.textScaler,
    required this.direction,
    required this.locale,
    required this.showStock,
    required this.grouped,
    this.manualOrder = true,
    required this.formatPrice,
    required this.cashbackPercent,
  }) {
    columns = textScaler.scale(14) > 20 && width < 620
        ? 1
        : catalogCategoryGridGeometry(width).columns;
    cardWidth = (width - spacing * (columns - 1)) / columns;
    if (grouped) {
      final groups = <String, List<CatalogProduct>>{};
      for (final product in products) {
        groups.putIfAbsent(product.category, () => []).add(product);
      }
      if (manualOrder) {
        for (final items in groups.values) {
          if (!items.any((p) => p.categoryRank != null)) continue;
          final original = {for (var i=0;i<items.length;i++) items[i].id:i};
          items.sort((a,b) {
            final diff=(a.categoryRank ?? 0x7fffffff).compareTo(b.categoryRank ?? 0x7fffffff);
            return diff!=0?diff:original[a.id]!.compareTo(original[b.id]!);
          });
        }
      }
      final popular = products.where((p) => p.popularRank != null).toList()
        ..sort((a,b) => a.popularRank!.compareTo(b.popularRank!));
      final label = locale.toString().startsWith('kk') ? 'Танымал' : 'Популярное';
      final featured = popular.isNotEmpty && !groups.containsKey(label);
      for (final group in [
        if (featured) MapEntry(label, popular),
        ...catalogCategoriesAvailableFirst(groups.entries.toList(), categoryOrder: categoryOrder),
      ]) {
        firstRows[group.key] = rows.length + 1;
        categoryOffsets[group.key] = totalExtent;
        _add(
          _CatalogFeedRow(
            category: group.key,
            extent:
                (rows.isEmpty ? 20 : 28) +
                _textHeight(
                  group.key,
                  const TextStyle(
                    fontSize: 22,
                    letterSpacing: -.75,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                  width,
                  maxLines: 2,
                ),
          ),
        );
        _addProducts(group.value);
        if (identical(group.value,popular)) popularEnd=rows.length;
      }
    } else {
      _addProducts(products);
    }
  }

  int popularEnd=0;
  static const spacing = 12.0;
  final List<CatalogProduct> products;
  final List<String> categoryOrder;
  final double width;
  final TextScaler textScaler;
  final TextDirection direction;
  final String locale;
  final int cashbackPercent;
  final bool showStock;
  final bool grouped;
  final bool manualOrder;
  final String Function(int) formatPrice;
  late final int columns;
  late final double cardWidth;
  final rows = <_CatalogFeedRow>[];
  final rowOffsets = <double>[];
  final firstRows = <String, int>{};
  final categoryOffsets = <String, double>{};
  double totalExtent = 0;

  void _add(_CatalogFeedRow row) {
    rowOffsets.add(totalExtent);
    rows.add(row);
    totalExtent += row.extent;
  }

  void _addProducts(List<CatalogProduct> items) {
    for (var first = 0; first < items.length; first += columns) {
      final row = items.sublist(first, min(first + columns, items.length));
      final height = row.map(_cardHeight).reduce(max);
      _add(_CatalogFeedRow(products: row, extent: height + spacing));
    }
  }

  double _textHeight(
    String value,
    TextStyle style,
    double availableWidth, {
    int? maxLines,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: style.copyWith(fontFamily: _descriptionFont),
      ),
      textDirection: direction,
      textScaler: textScaler,
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    )..layout(maxWidth: max(1, availableWidth));
    final height = painter.height;
    painter.dispose();
    return height;
  }

  double _cardHeight(CatalogProduct product) {
    final textWidth = cardWidth - _catalogCardDetailsPadding.horizontal;
    var height =
        cardWidth / _catalogPhotoRatio +
        _catalogCardPhotoGap +
        _catalogCardDetailsPadding.vertical;
    if (product.badges.any(ProductPhotoSticker.isSticker)) {
      final badgeHeight = _textBadgeHeight(product.badges);
      if (badgeHeight > 0) height += badgeHeight + 6;
    }
    if (_catalogNet(product.price, cashbackPercent) != null)
      height += _cashbackHeight(textScaler);
    height += _textHeight(
      '${formatPrice(product.price)} ₸',
      _catalogPriceStyle,
      textWidth,
      maxLines: 1,
    );
    height +=
        6 +
        11 +
        _catalogActionHeight +
        _textHeight(
          product.title,
          _catalogProductTitleStyle,
          textWidth,
          maxLines: 2,
        );
    if (showStock && !product.isStopListed && product.inStockCount != null) {
      final pieces = product.unit == 'шт.' || product.unit == 'шт';
      final label =
          (pieces ? 'catalog_remaining_pieces' : 'catalog_remaining_weight')
              .trArgs({
                'count': productQuantityText(product.inStockCount!),
                'unit': product.unit,
              });
      height +=
          8 +
          12 +
          _textHeight(
            label,
            const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
            textWidth - 18,
          );
    }
    if (product.weightGrams != null) {
      height +=
          5 +
          _textHeight(
            'catalog_weight_short'.trArgs({'weight': product.weightGrams}),
            const TextStyle(
              fontSize: BulkaTypeScale.caption,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
            textWidth,
          );
    }
    return height.ceilToDouble() + 1;
  }

  double _textBadgeHeight(List<Map<String, dynamic>> badges) {
    var rowsHeight = 0.0, rowWidth = 0.0, rowHeight = 0.0;
    for (final badge
        in badges.where((b) => !ProductPhotoSticker.isSticker(b)).take(3)) {
      const nonTextWidth = 2 * ProductBadgeChips.horizontalPadding;
      final painter = TextPainter(
        text: TextSpan(
          text: '${badge['label'] ?? ''}',
          style: ProductBadgeChips.textStyle,
        ),
        textDirection: direction,
        textScaler: textScaler,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(1, cardWidth - nonTextWidth));
      final chipWidth = min(cardWidth, painter.width + nonTextWidth);
      final chipHeight = painter.height + 8;
      painter.dispose();
      if (rowWidth > 0 && rowWidth + 4 + chipWidth > cardWidth) {
        rowsHeight += rowHeight + 4;
        rowWidth = 0;
        rowHeight = 0;
      }
      rowWidth += (rowWidth > 0 ? 4 : 0) + chipWidth;
      rowHeight = max(rowHeight, chipHeight);
    }
    return rowsHeight + rowHeight;
  }
}

extension _CatalogFeedView on _CatalogScreenState {
  _CatalogFeedLayout _prepareCatalogFeed(
    List<CatalogProduct> products,
    double width, {
    required bool grouped,
  }) {
    final scale = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final cached = _catalogFeedLayout;
    if (cached == null ||
        cached.cashbackPercent != widget.cashbackPercent ||
        cached.width != width ||
        !listEquals(cached.categoryOrder, _categories) ||
        cached.textScaler != scale ||
        cached.direction != direction ||
        cached.locale != AppLang.current ||
        cached.showStock != _selectedBakeryId.isNotEmpty ||
        cached.grouped != grouped ||
        cached.manualOrder != (_sort == _CatalogSort.menu) ||
        !listEquals(cached.products, products)) {
      _catalogClampedSelection = null;
      _catalogFeedLayout = _CatalogFeedLayout(
        products: products,
        cashbackPercent: widget.cashbackPercent,
        categoryOrder: _categories,
        width: width,
        textScaler: scale,
        direction: direction,
        locale: AppLang.current,
        formatPrice: (price) => formatUiInteger(context, price),
        showStock: _selectedBakeryId.isNotEmpty,
        grouped: grouped,
        manualOrder: _sort == _CatalogSort.menu,
      );
    }
    _scheduleCatalogScrollSync();
    return _catalogFeedLayout!;
  }

  Widget _buildCatalogFeed(_CatalogFeedLayout feed) {
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        16,
        feed.grouped ? 12 : 0,
        16,
        _hasMore && !_usingCachedMenu ? 0 : _catalogContentBottomInset(context),
      ),
      sliver: SliverVariedExtentList.builder(
        key: _catalogFeedKey,
        itemCount: feed.rows.length,
        itemExtentBuilder: (index, _) =>
            index < feed.rows.length ? feed.rows[index].extent : null,
        itemBuilder: (context, index) {
          final row = feed.rows[index];
          if (row.category != null) {
            return Padding(
              padding: EdgeInsets.only(top: index == 0 ? 8 : 16, bottom: 12),
              child: Semantics(
                header: true,
                child: Text(
                  row.category!,
                  key: ValueKey('catalog-section-${row.category}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: _descriptionFont,
                    fontSize: 22,
                    letterSpacing: -.75,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: _catalogInk,
                  ),
                ),
              ),
            );
          }
          final products = row.products!;
          return Padding(
            padding: const EdgeInsets.only(bottom: _CatalogFeedLayout.spacing),
            child: Align(
              alignment: Alignment.topCenter,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var column = 0; column < feed.columns; column++) ...[
                    if (column > 0)
                      const SizedBox(width: _CatalogFeedLayout.spacing),
                    Expanded(
                      child: column < products.length
                          ? Builder(
                              builder: (context) {
                                final quantity = context
                                    .select<CartProvider, num>(
                                      (cart) =>
                                          cart.getQuantity(products[column].id),
                                    );
                                final product = products[column];
                                return AnimatedBuilder(
                                  animation: _tabMotion,
                                  builder: (context, child) {
                                    final target = _animateProducts;
                                    final active =
                                        !_tabMotion.isCompleted &&
                                        (target == _catalogAllCategoryKey ||
                                            target == product.category);
                                    final start =
                                        target == _catalogAllCategoryKey
                                        ? 1
                                        : feed.firstRows[target] ?? 0;
                                    final slot =
                                        ((index - start) * feed.columns +
                                                column)
                                            .clamp(0, 5);
                                    final t = !active
                                        ? 1.0
                                        : const Cubic(
                                            .18,
                                            .75,
                                            .25,
                                            1,
                                          ).transform(
                                            ((_tabMotion.value * 490 -
                                                        slot * 19) /
                                                    372)
                                                .clamp(0.0, 1.0),
                                          );
                                    return Opacity(
                                      opacity: t,
                                      child: Transform.scale(
                                        scale: .45 + .55 * t,
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: _FlightCard(
                                    key: ValueKey(product.id),
                                    catalog: this,
                                    top: feed.rowOffsets[index],
                                    height:
                                        row.extent - _CatalogFeedLayout.spacing,
                                    column: column,
                                    product: product,
                                    builder: (confirm, pulse) =>
                                        _buildProductCard(
                                          product,
                                          quantity,
                                          confirm,
                                          pulse,
                                          index < feed.popularEnd,
                                        ),
                                  ),
                                );
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
