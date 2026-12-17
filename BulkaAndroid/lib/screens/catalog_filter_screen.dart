part of '../main.dart';

@visibleForTesting
Widget buildCatalogFilterActionsForTest({
  required VoidCallback onApply,
  required VoidCallback onReset,
}) => _CatalogFilterActions(onApply: onApply, onReset: onReset);

class _CatalogFilterActions extends StatelessWidget {
  const _CatalogFilterActions({
    required this.onApply,
    required this.onReset,
    this.count,
  });
  final int? count;

  final VoidCallback onApply;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    const applyStyle = TextStyle(
      fontFamily: _headingFont,
      fontSize: BulkaTypeScale.body,
      fontWeight: FontWeight.w700,
      color: _textDark,
    );
    final resetStyle = TextStyle(
      fontFamily: _headingFont,
      fontSize: BulkaTypeScale.body,
      fontWeight: FontWeight.w600,
      color: colors.brandBrown,
    );
    final show = AppLang.current == 'kk' ? 'Көрсету' : 'Показать';
    final applyLabel = count == null ? 'catalog_apply'.tr : '$show · $count';
    final resetLabel = 'catalog_reset'.tr;
    final applyButton = FilledButton(
      key: const ValueKey('catalog-filter-apply'),
      onPressed: onApply,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        backgroundColor: _catalogSun,
        foregroundColor: _textDark,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      child: Text(applyLabel, textAlign: TextAlign.center, style: applyStyle),
    );
    final resetButton = OutlinedButton(
      key: const ValueKey('catalog-filter-reset'),
      onPressed: onReset,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.transparent,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        side: const BorderSide(color: Color(0xffe9d7bf)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      child: Text(resetLabel, textAlign: TextAlign.center, style: resetStyle),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        double textWidth(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        final available = constraints.maxWidth - 12;
        final stack =
            textWidth(applyLabel, applyStyle) + 22 > available * .6 ||
            textWidth(resetLabel, resetStyle) + 22 > available * .4;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [applyButton, const SizedBox(height: 10), resetButton],
          );
        }
        return Row(
          children: [
            Expanded(flex: 4, child: resetButton),
            const SizedBox(width: 12),
            Expanded(flex: 6, child: applyButton),
          ],
        );
      },
    );
  }
}

class _CatalogFilterScreen extends StatefulWidget {
  const _CatalogFilterScreen({
    required this.initialSort,
    required this.count,
    required this.dietaryTags,
    required this.allergens,
    required this.initialDietaryTags,
    required this.initialExcludedAllergens,
    this.initialOnlyInStock = false,
  });

  final int? Function(_CatalogFilterResult) count;
  final _CatalogSort initialSort;
  final List<String> dietaryTags;
  final List<String> allergens;
  final Set<String> initialDietaryTags;
  final Set<String> initialExcludedAllergens;
  final bool initialOnlyInStock;

  @override
  State<_CatalogFilterScreen> createState() => _CatalogFilterScreenState();
}

class _CatalogFilterScreenState extends State<_CatalogFilterScreen> {
  final Set<String> _expandedSections = {'sort'};
  final Set<String> _selectedFilters = {};
  bool _onlyInStock = false;

  Map<String, List<String>> get _sections => {
    'sort': const ['menu', 'priceLow', 'priceHigh'],
    if (widget.dietaryTags.isNotEmpty)
      'dietary': widget.dietaryTags.map((tag) => 'dietary:$tag').toList(),
    if (widget.allergens.isNotEmpty)
      'allergens': widget.allergens
          .map((allergen) => 'allergen:$allergen')
          .toList(),
  };

  @override
  void initState() {
    super.initState();
    _onlyInStock = widget.initialOnlyInStock;
    _selectedFilters.add(widget.initialSort.name);
    _selectedFilters.addAll(
      widget.initialDietaryTags.map((tag) => 'dietary:$tag'),
    );
    _selectedFilters.addAll(
      widget.initialExcludedAllergens.map((allergen) => 'allergen:$allergen'),
    );
    if (widget.initialDietaryTags.isNotEmpty) _expandedSections.add('dietary');
    if (widget.initialExcludedAllergens.isNotEmpty) {
      _expandedSections.add('allergens');
    }
  }

  void _toggleSection(String title) {
    setState(() {
      if (_expandedSections.contains(title)) {
        _expandedSections.remove(title);
      } else {
        _expandedSections.add(title);
      }
    });
  }

  void _toggleFilter(String option) {
    setState(() {
      if (option.startsWith('dietary:') || option.startsWith('allergen:')) {
        if (_selectedFilters.contains(option)) {
          _selectedFilters.remove(option);
        } else {
          _selectedFilters.add(option);
        }
      } else {
        _selectedFilters.removeAll(
          _CatalogSort.values.map((sort) => sort.name),
        );
        _selectedFilters.add(option);
      }
    });
  }

  String _optionLabel(String option) {
    return switch (option) {
      'priceLow' => 'catalog_sort_price_low'.tr,
      'priceHigh' => 'catalog_sort_price_high'.tr,
      _ when option.startsWith('dietary:') => localizeProductMarkLabel(
        option.substring('dietary:'.length),
      ),
      _ when option.startsWith('allergen:') => localizeAllergenLabel(
        option.substring('allergen:'.length),
      ),
      _ => 'catalog_sort_default'.tr,
    };
  }

  String _sectionLabel(String section) => switch (section) {
    'sort' => 'catalog_sort_title'.tr,
    'dietary' => 'catalog_dietary_filters'.tr,
    'allergens' => 'catalog_exclude_allergens'.tr,
    _ => section,
  };

  _CatalogFilterResult get _draft {
    final sort = _selectedFilters.contains('priceLow')
        ? _CatalogSort.priceLow
        : _selectedFilters.contains('priceHigh')
        ? _CatalogSort.priceHigh
        : _CatalogSort.menu;
    return _CatalogFilterResult(
      sort: sort,
      onlyInStock: _onlyInStock,
      dietaryTags: _selectedFilters
          .where((value) => value.startsWith('dietary:'))
          .map((value) => value.substring('dietary:'.length))
          .toSet(),
      excludedAllergens: _selectedFilters
          .where((value) => value.startsWith('allergen:'))
          .map((value) => value.substring('allergen:'.length))
          .toSet(),
    );
  }

  void _reset() {
    setState(() {
      _onlyInStock = false;
      _selectedFilters
        ..clear()
        ..add(_CatalogSort.menu.name);
    });
  }

  static const _title = TextStyle(
    color: _catalogInk,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );
  Widget _option(String key) {
    final active = _selectedFilters.contains(key);
    final sort = _CatalogSort.values.any((value) => value.name == key);
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active ? _catalogSun : Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _toggleFilter(key),
          child: Container(
            constraints: const BoxConstraints(minHeight: 51),
            padding: EdgeInsets.symmetric(
              horizontal: active ? 12 : 6,
              vertical: 6,
            ),
            child: Row(
              children: [
                if (sort) ...[
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xffffedc4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: CustomPaint(
                      size: const Size.square(20),
                      painter: _FilterSortGlyph(key),
                    ),
                  ),
                  const SizedBox(width: 11),
                ],
                Expanded(
                  child: Text(
                    _optionLabel(key),
                    style: _title.copyWith(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: active
                        ? null
                        : Border.all(
                            color: const Color(0xffd9c7b1),
                            width: 1.5,
                          ),
                  ),
                  child: active
                      ? const Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: _catalogInk,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String key, List<String> items) {
    final open = _expandedSections.contains(key);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => _toggleSection(key),
          child: Container(
            constraints: const BoxConstraints(minHeight: 55),
            child: Row(
              children: [
                Expanded(child: Text(_sectionLabel(key), style: _title)),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: BulkaMotion.duration(context, BulkaMotion.fast),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: _catalogInk,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: BulkaMotion.duration(context, BulkaMotion.fast),
          alignment: Alignment.topCenter,
          child: open
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 5,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(19),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: items.map(_option).toList(),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return Material(
      color: const Color(0xfff7f3eb),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffdecebb),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              SizedBox(
                height: 64,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'catalog_filter'.tr,
                        style: _title.copyWith(
                          fontSize: 19,
                          letterSpacing: -.5,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'back_tooltip'.tr,
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xfff3eee6),
                        fixedSize: const Size.square(36),
                        minimumSize: const Size.square(36),
                      ),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: _catalogInk,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(19),
                        clipBehavior: Clip.antiAlias,
                        child: SwitchListTile(
                          key: const ValueKey('catalog-only-in-stock'),
                          title: Text(
                            'catalog_only_in_stock'.tr,
                            style: _title.copyWith(fontWeight: FontWeight.w600),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          activeTrackColor: _catalogSun,
                          inactiveTrackColor: const Color(0xffe8dece),
                          activeThumbColor: Colors.white,
                          inactiveThumbColor: Colors.white,
                          trackOutlineColor: const WidgetStatePropertyAll(
                            Colors.transparent,
                          ),
                          value: _onlyInStock,
                          onChanged: (v) => setState(() => _onlyInStock = v),
                        ),
                      ),
                      for (final entry in _sections.entries)
                        _section(entry.key, entry.value),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _CatalogFilterActions(
                count: widget.count(draft),
                onApply: () => Navigator.pop(context, _draft),
                onReset: _reset,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterSortGlyph extends CustomPainter {
  const _FilterSortGlyph(this.key);
  final String key;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = _catalogInk
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final low = key == 'priceLow';
    final basic = key == 'menu';
    for (int i = 0; i < 3; i++) {
      final y = 5.0 + 5 * i;
      canvas.drawLine(
        Offset(basic ? 3 : 10, y),
        Offset(basic ? 17.0 - i * 4 : 18.0 - (low ? i : 2 - i) * 2.5, y),
        pen,
      );
    }
    if (basic) return;
    canvas.drawLine(const Offset(4, 3), const Offset(4, 17), pen);
    for (final x in [1.0, 7.0]) {
      canvas.drawLine(Offset(x, low ? 14 : 6), Offset(4, low ? 17 : 3), pen);
    }
  }

  @override
  bool shouldRepaint(_FilterSortGlyph old) => old.key != key;
}
