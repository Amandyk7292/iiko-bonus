part of '../main.dart';

class ProductDetailsScreen extends StatefulWidget {
  const ProductDetailsScreen({
    super.key,
    required this.api,
    required this.product,
    required this.liveProducts,
    required this.initialQuantity,
    required this.onQuantityChanged,
    this.staff,
    this.branchId,
    this.initialFavorite = false,
    this.onToggleFavorite,
    this.onRequireAuth,
    this.onOpenCart,
    this.orderType = 'pickup',
    this.hasSelectedOrderType = true,
    this.onEnsureOrderTypeSelected,
    this.onOpenRelatedProduct,
    this.onClose,
  });

  final String? branchId;
  final VoidCallback? onOpenCart;
  final BulkaApiClient api;
  final StaffAccountSession? staff;
  final CatalogProduct product;
  final ValueListenable<Map<String, CatalogProduct>> liveProducts;
  final num initialQuantity;
  final FutureOr<void> Function(CatalogProduct product, num quantity)
  onQuantityChanged;
  final bool initialFavorite;
  final Future<bool> Function()? onToggleFavorite;
  final Future<bool> Function()? onRequireAuth;
  final String orderType;
  final bool hasSelectedOrderType;
  final Future<bool> Function()? onEnsureOrderTypeSelected;
  final ValueChanged<CatalogProduct>? onOpenRelatedProduct;
  final VoidCallback? onClose;

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  final _flightScope = GlobalKey<_CartFlightScopeState>();
  final _flightPhoto = GlobalKey();

  void _flyToBag(CatalogProduct product) {
    final photo = _flightPhoto.currentContext;
    if (photo == null || ModalRoute.isCurrentOf(context) == false) return;
    _flightScope.currentState?.launch(
      photo,
      product.imageUrl,
      false,
      fullPhoto: true,
    );
  }

  late final _LiveRefresh _live;
  late final _LiveRefresh _recommendationsLive;
  bool _loadingRecommendations = false;
  late num _quantity;
  int _draft = 1;
  final _scroll = ScrollController();
  late bool _isFavorite;
  Map<String, dynamic> _options = const {};
  final Map<String, Set<String>> _selectedModifiers = {};
  final TextEditingController _inscriptionController = TextEditingController();
  String? _weight;
  String? _filling;
  String? _design;
  int _candles = 0;
  String? _referenceUrl;
  bool _uploadingReference = false;
  bool _loadingOptions = true;
  bool _optionsFailed = false;
  bool _variantBusy = false;
  List<Map<String, dynamic>> _savedVariants = const [];
  String? _variantError;
  final _sheetGate = _AsyncActionGate();
  List<String> _boughtTogetherIds = const [];

  @override
  void initState() {
    super.initState();
    _quantity = widget.initialQuantity;
    _isFavorite = widget.initialFavorite;
    _live = _LiveRefresh(
      widget.api,
      {'menu', 'menu.updated'},
      () => _loadOptions(preserveSelection: true),
      busy: () => _loadingOptions,
    );
    unawaited(_loadOptions());
    if (widget.api.isAuthenticated) unawaited(_loadSavedVariants());
    unawaited(widget.api.recordProductView(widget.product.id));
    _recommendationsLive = _LiveRefresh(
      widget.api,
      {'menu', 'order.updated', 'order.created'},
      _loadBoughtTogether,
      busy: () => _loadingRecommendations,
      fallbackInterval: const Duration(minutes: 5),
    );
    _recommendationsLive.request(immediate: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _live.dispose();
    _recommendationsLive.dispose();
    updateDocumentTitle('Bulka');
    _inscriptionController.dispose();
    super.dispose();
  }

  void _updateVariantState(VoidCallback update) => setState(update);

  Future<void> _loadBoughtTogether() async {
    if (_loadingRecommendations) return;
    _loadingRecommendations = true;
    try {
      final ids = await widget.api.getBoughtTogetherProductIds(
        widget.product.id,
        branchId: widget.branchId,
        isActive: () => mounted,
      );
      if (mounted) setState(() => _boughtTogetherIds = ids);
    } finally {
      _loadingRecommendations = false;
    }
  }

  Widget _buildBoughtTogether(CatalogProduct current) {
    final onOpen = widget.onOpenRelatedProduct;
    if (onOpen == null || _boughtTogetherIds.isEmpty) {
      return const SizedBox.shrink();
    }
    final available = {
      for (final product in widget.liveProducts.value.values)
        product.id.toLowerCase(): product,
    };
    final seen = <String>{current.id.toLowerCase()};
    final candidates = _boughtTogetherIds
        .map((id) => available[id.toLowerCase()])
        .whereType<CatalogProduct>()
        .where(
          (p) =>
              p.catalogAvailable != false &&
              p.price > 0 &&
              seen.add(p.id.toLowerCase()),
        )
        .toList();
    final orderable = candidates
        .where((product) => !product.isStopListed)
        .toList();
    final products = (orderable.isNotEmpty ? orderable : candidates)
        .take(6)
        .toList();
    if (products.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Padding(
      key: const ValueKey('product-bought-together'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'product_bought_together'.tr,
            style: const TextStyle(
              fontFamily: _headingFont,
              fontSize: BulkaTypeScale.titleSmall,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 206 + max(0, scale - 1) * 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: products.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = products[index];
                return _CartPopularProductCard(
                  product: _CartSuggestion(
                    id: item.id,
                    name: item.title,
                    price: item.price,
                    imageUrl: item.imageUrl,
                  ),
                  onTap: () => onOpen(item),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadOptions({bool preserveSelection = false}) async {
    if (preserveSelection) {
      widget.api.invalidateProductOptions(widget.product.id);
    }
    if (mounted) setState(() => _loadingOptions = true);
    try {
      final options = await widget.api.getProductOptions(widget.product.id);
      final configuration = _asMap(options['configuration']);
      final groups = options['modifierGroups'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _options = options;
        _optionsFailed = false;
        _weight =
            preserveSelection &&
                _containsOption(configuration['weightOptions'], _weight)
            ? _weight
            : _defaultOptionCode(configuration['weightOptions']);
        _filling =
            preserveSelection &&
                _containsOption(configuration['fillingOptions'], _filling)
            ? _filling
            : _defaultOptionCode(configuration['fillingOptions']);
        _design =
            preserveSelection &&
                _containsOption(configuration['designOptions'], _design)
            ? _design
            : _defaultOptionCode(configuration['designOptions']);
        final previous = preserveSelection
            ? Map<String, Set<String>>.from(_selectedModifiers)
            : <String, Set<String>>{};
        _selectedModifiers.clear();
        for (final raw in groups) {
          final group = _asMap(raw);
          final defaults = (group['options'] as List? ?? const [])
              .where((item) => _asMap(item)['isDefault'] == true)
              .map((item) => _asString(_asMap(item)['id']))
              .where((value) => value.isNotEmpty)
              .toSet();
          final id = _asString(group['id']);
          final allowed = (group['options'] as List? ?? const [])
              .map((item) => _asString(_asMap(item)['id']))
              .toSet();
          _selectedModifiers[id] = previous.containsKey(id)
              ? previous[id]!.intersection(allowed)
              : defaults;
        }
        _loadingOptions = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingOptions = false;
          _optionsFailed = true;
        });
      }
      if (preserveSelection) rethrow;
    }
  }

  bool _containsOption(dynamic raw, String? code) =>
      raw is List &&
      code != null &&
      raw.any(
        (item) => _asString(_asMap(item)['code'] ?? _asMap(item)['id']) == code,
      );

  String? _defaultOptionCode(dynamic raw) {
    final list = raw is List ? raw : const [];
    if (list.isEmpty) return null;
    final first = _asMap(list.first);
    return _asString(first['code'] ?? first['id']);
  }

  bool get _hasCustomOptions {
    final configuration = _asMap(_options['configuration']);
    return (configuration['enabled'] == true &&
            _asString(configuration['productKind']) != 'standard') ||
        (_options['modifierGroups'] as List? ?? const []).isNotEmpty;
  }

  int _optionDelta(dynamic raw, String? selected) {
    if (raw is! List || selected == null) return 0;
    for (final item in raw) {
      final value = _asMap(item);
      if (_asString(value['code'] ?? value['id']) == selected) {
        return (value['priceDelta'] as num?)?.round() ?? 0;
      }
    }
    return 0;
  }

  int get _configuredPrice {
    final config = _asMap(_options['configuration']);
    var total =
        (widget.liveProducts.value[widget.product.id] ?? widget.product).price;
    total += _optionDelta(config['weightOptions'], _weight);
    total += _optionDelta(config['fillingOptions'], _filling);
    total += _optionDelta(config['designOptions'], _design);
    for (final rawGroup in _options['modifierGroups'] as List? ?? const []) {
      final group = _asMap(rawGroup);
      final selected = _selectedModifiers[_asString(group['id'])] ?? const {};
      for (final rawOption in group['options'] as List? ?? const []) {
        final option = _asMap(rawOption);
        if (selected.contains(_asString(option['id']))) {
          total += (option['priceDelta'] as num?)?.round() ?? 0;
        }
      }
    }
    return total;
  }

  String _optionTitle(Map<String, dynamic> value) {
    final title = _asMap(value['title']);
    final fallback = _asString(title['ru'] ?? value['name'] ?? value['code']);
    final translated = _asString(title[AppLang.current]);
    if (translated.isEmpty ||
        (AppLang.current != 'ru' &&
            translated.trim().toLowerCase() == fallback.trim().toLowerCase())) {
      return localizeCatalogOptionLabel(fallback);
    }
    return translated;
  }

  Future<void> _pickReference() async {
    if (!widget.api.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('catalog_upload_login_required'.tr)),
      );
      return;
    }
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (file == null || !mounted) return;
    setState(() => _uploadingReference = true);
    try {
      final url = await widget.api.uploadCakeReference(
        bytes: await file.readAsBytes(),
        fileName: file.name,
      );
      if (mounted) setState(() => _referenceUrl = url);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(localizeErrorMessage(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingReference = false);
    }
  }

  Future<bool> _ensureOrderTypeSelected() async {
    if (widget.hasSelectedOrderType) return true;
    return await widget.onEnsureOrderTypeSelected?.call() ?? false;
  }

  Future<bool> _ensureCartAccess() async {
    if (widget.api.isAuthenticated || widget.staff?.canOpenPortal == true) {
      return true;
    }
    final signedIn =
        await (widget.onRequireAuth?.call() ?? Future.value(false));
    return mounted && signedIn && widget.api.isAuthenticated;
  }

  Future<void> _updateQuantity(CatalogProduct product, num newQty) async {
    if (product.isStopListed) return;
    if (newQty > _quantity && !await _ensureCartAccess()) return;
    if (newQty > _quantity && !await _ensureOrderTypeSelected()) return;
    if (!mounted) return;
    final next = newQty.clamp(0, _catalogProductQuantityLimit(product));
    final cart = context.read<CartProvider>();
    setState(() {
      _quantity = next;
    });
    final previous = cart.getQuantity(product.id);
    await widget.onQuantityChanged(product, next);
    if (mounted) {
      if (cart.getQuantity(product.id) > previous) _flyToBag(product);
      setState(() {
        _quantity = cart.getQuantity(product.id);
        _draft = 1;
      });
    }
  }

  Widget _choiceSection({
    required String title,
    required dynamic rawOptions,
    required String? selected,
    required ValueChanged<String> onSelected,
  }) {
    final options = rawOptions is List ? rawOptions : const [];
    if (options.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: _headingFont,
              fontSize: BulkaTypeScale.body,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.map<Widget>((raw) {
              final option = _asMap(raw);
              final code = _asString(option['code'] ?? option['id']);
              final delta = (option['priceDelta'] as num?)?.round() ?? 0;
              return ChoiceChip(
                selected: selected == code,
                onSelected: (_) => onSelected(code),
                label: Text.rich(
                  TextSpan(
                    text: _optionTitle(option),
                    children: [
                      if (delta > 0)
                        TextSpan(
                          text:
                              '  +${_CatalogScreenState._formatPrice(context, delta)} ₸',
                          style: const TextStyle(
                            fontFamily: _descriptionFont,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
                selectedColor: _bulkaYellow.withValues(alpha: 0.24),
                backgroundColor: _storefrontBackground,
                side: BorderSide(
                  color: selected == code
                      ? _bulkaYellow
                      : const Color(0xFFE4D8CB),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(BulkaRadii.control),
                ),
                labelStyle: const TextStyle(
                  color: _textDark,
                  fontWeight: FontWeight.w600,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _modifierSections() {
    final groups = _options['modifierGroups'] as List? ?? const [];
    return Column(
      children: groups.map<Widget>((raw) {
        final group = _asMap(raw);
        final groupId = _asString(group['id']);
        final selected = _selectedModifiers[groupId] ?? <String>{};
        final multiple = group['selectionType'] == 'multiple';
        final required = group['required'] == true;
        final maxSelected = (group['maxSelected'] as num?)?.toInt() ?? 1;
        return Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: _optionTitle(group),
                  children: [
                    if (required)
                      const TextSpan(
                        text: ' *',
                        style: TextStyle(
                          color: _errorRed,
                          fontFamily: _descriptionFont,
                        ),
                      ),
                  ],
                ),
                style: const TextStyle(
                  fontFamily: _headingFont,
                  fontSize: BulkaTypeScale.body,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
              const SizedBox(height: 10),
              ...((group['options'] as List? ?? const []).map((rawOption) {
                final option = _asMap(rawOption);
                final optionId = _asString(option['id']);
                final active = selected.contains(optionId);
                final delta = (option['priceDelta'] as num?)?.round() ?? 0;
                return Semantics(
                  button: true,
                  checked: active,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: active
                          ? _bulkaYellow.withValues(alpha: 0.15)
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(BulkaRadii.control),
                        side: BorderSide(
                          color: active
                              ? _bulkaYellow
                              : const Color(0xFFE6DDD4),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            final next = {...selected};
                            if (multiple) {
                              if (active) {
                                next.remove(optionId);
                              } else if (next.length < maxSelected) {
                                next.add(optionId);
                              }
                            } else {
                              next
                                ..clear()
                                ..add(optionId);
                            }
                            _selectedModifiers[groupId] = next;
                          });
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                multiple
                                    ? active
                                          ? Icons.check_box_rounded
                                          : Icons
                                                .check_box_outline_blank_rounded
                                    : active
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                color: active
                                    ? _textDark
                                    : const Color(0xFF9A8D84),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _optionTitle(option),
                                  style: const TextStyle(
                                    fontSize: BulkaTypeScale.body,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (delta > 0)
                                Text(
                                  '+${_CatalogScreenState._formatPrice(context, delta)} ₸',
                                  style: const TextStyle(
                                    fontFamily: _descriptionFont,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              })),
            ],
          ),
        );
      }).toList(),
    );
  }

  bool _validateConfiguredSelection() {
    for (final raw in _options['modifierGroups'] as List? ?? const []) {
      final group = _asMap(raw);
      final count =
          (_selectedModifiers[_asString(group['id'])] ?? const {}).length;
      final minimum = max(
        group['required'] == true ? 1 : 0,
        (group['minSelected'] as num?)?.toInt() ?? 0,
      );
      if (count < minimum) {
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(
            content: Text(
              'catalog_select_option'.trArgs({'option': _optionTitle(group)}),
            ),
          ),
        );
        return false;
      }
    }
    return true;
  }

  Future<void> _addConfiguredProduct(CatalogProduct product) async {
    if (!await _ensureCartAccess()) return;
    if (!await _ensureOrderTypeSelected()) return;
    if (!mounted) return;
    if (_loadingOptions || _optionsFailed || !_validateConfiguredSelection()) {
      return;
    }
    product = widget.liveProducts.value[product.id] ?? product;
    final cart = context.read<CartProvider>();
    final previous = cart.getQuantity(product.id);
    if (product.isStopListed ||
        previous + product.increment > _catalogProductQuantityLimit(product)) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('catalog_quantity_limit_reached'.tr)),
      );
      return;
    }
    cart.addConfiguredItem(
      productId: product.id,
      name: product.title,
      basePrice: product.price,
      unitPrice: _configuredPrice,
      quantity: product.increment,
      quantityStep: product.quantityStep,
      unit: product.unit,
      imageUrl: product.imageUrl,
      weightGrams: product.weightGrams,
      configuration: _selectedVariantConfiguration(),
      modifiers: _selectedVariantModifiers(),
    );
    if (cart.getQuantity(product.id) > previous) _flyToBag(product);
    BulkaMotion.lightImpact();
  }

  String _factNumber(double? value) {
    if (value == null) return '—';
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1);
  }

  Widget _nutritionMetric(
    String label,
    double? value,
    String unit, {
    required double width,
  }) {
    final colors = context.bulkaColors;
    return SizedBox(
      width: width,
      child: Column(
        children: [
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _descriptionFont,
              color: colors.mutedText,
              fontSize: BulkaTypeScale.caption,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            value == null ? '—' : '${_factNumber(value)} $unit',
            maxLines: 2,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: _descriptionFont,
              fontSize: BulkaTypeScale.bodySmall,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _nutritionGrid(CatalogProduct product) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final columns = constraints.maxWidth >= 430 && textScale <= 1.15
            ? 4
            : 2;
        const spacing = 12.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: 16,
          alignment: WrapAlignment.center,
          children: [
            if (product.caloriesKcal != null)
              _nutritionMetric(
                'catalog_calories'.tr,
                product.caloriesKcal,
                'catalog_kcal'.tr,
                width: width,
              ),
            if (product.proteinGrams != null)
              _nutritionMetric(
                'catalog_protein'.tr,
                product.proteinGrams,
                'catalog_grams'.tr,
                width: width,
              ),
            if (product.fatGrams != null)
              _nutritionMetric(
                'catalog_fat'.tr,
                product.fatGrams,
                'catalog_grams'.tr,
                width: width,
              ),
            if (product.carbsGrams != null)
              _nutritionMetric(
                'catalog_carbs'.tr,
                product.carbsGrams,
                'catalog_grams'.tr,
                width: width,
              ),
          ],
        );
      },
    );
  }

  double? _pullStartY;
  double _pullDistance = 0;
  bool _closingProduct = false;

  void _closeProduct() {
    if (!mounted || _closingProduct) return;
    final navigator = Navigator.of(context);
    if (widget.onClose == null && !navigator.canPop()) return;
    _closingProduct = true;
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      navigator.pop();
    }
  }

  bool _trackProductPull(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _pullDistance = 0;
      _pullStartY =
          notification.metrics.pixels <=
              notification.metrics.minScrollExtent + 1
          ? notification.dragDetails?.globalPosition.dy
          : null;
    }
    final drag = notification is ScrollUpdateNotification
        ? notification.dragDetails
        : notification is OverscrollNotification
        ? notification.dragDetails
        : null;
    if (drag != null && _pullStartY != null) {
      if (notification.metrics.pixels >
          notification.metrics.minScrollExtent + 1) {
        _pullStartY = null;
        _pullDistance = 0;
      } else {
        _pullDistance = max(0, drag.globalPosition.dy - _pullStartY!);
      }
    }
    return false;
  }

  void _finishProductPull() {
    final close = _pullDistance >= 100;
    _pullStartY = null;
    _pullDistance = 0;
    if (close) _closeProduct();
  }

  Future<void> _toggleProductFavorite() async {
    final callback = widget.onToggleFavorite;
    if (callback == null) return;
    final next = await callback();
    if (mounted) setState(() => _isFavorite = next);
  }

  Future<void> _shareProduct(CatalogProduct product) async {
    await Clipboard.setData(
      ClipboardData(text: catalogProductShareText(product)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      bulkaSnackBar(content: Text('catalog_product_link_copied'.tr)),
    );
  }

  Future<void> _showAllergensSheet(CatalogProduct product) async {
    final colors = context.bulkaColors;
    await _sheetGate.run(() async {
      await showModalBottomSheet<void>(
        context: context,
        sheetAnimationStyle: BulkaMotion.sheetStyle(context),
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: _storefrontBackground,
        barrierColor: Colors.black.withValues(alpha: 0.34),
        builder: (sheetContext) => FractionallySizedBox(
          heightFactor: 0.88,
          child: Material(
            color: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(BulkaRadii.sheet),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
                  child: Row(
                    children: [
                      const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          'catalog_about_product'.tr,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: _headingFont,
                            fontSize: BulkaTypeScale.title,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('product-allergens-close'),
                        onPressed: () => Navigator.pop(sheetContext),
                        tooltip: 'close_tooltip'.tr,
                        style: IconButton.styleFrom(
                          backgroundColor: _storefrontBackground,
                          foregroundColor: colors.brandBrown,
                          minimumSize: const Size(48, 48),
                          side: BorderSide(
                            color: colors.cardBorder,
                            width: BulkaStrokes.hairline,
                          ),
                        ),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: colors.cardBorder),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 28, 28, 48),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (product.allergens.isNotEmpty) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(
                                BulkaRadii.control,
                              ),
                              border: Border.all(
                                color: colors.cardBorder,
                                width: BulkaStrokes.hairline,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'catalog_allergens'.tr,
                                  style: const TextStyle(
                                    fontFamily: _headingFont,
                                    fontSize: BulkaTypeScale.titleSmall,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _ProductFactGrid(
                                  values: product.allergens,
                                  isAllergen: true,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, CatalogProduct>>(
      valueListenable: widget.liveProducts,
      builder: (context, products, _) {
        final product = products[widget.product.id] ?? widget.product;
        return Title(
          title: productPageTitle(product.title),
          color: Colors.white,
          child: _buildContent(context, product),
        );
      },
    );
  }

  Widget _buildPhotoActions(CatalogProduct product) {
    final colors = context.bulkaColors;
    Widget action(String name, String label, Widget icon, VoidCallback? tap) =>
        IconButton(
          key: ValueKey(name),
          tooltip: label,
          onPressed: tap,
          icon: icon,
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xf4fffdf8),
            foregroundColor: colors.brandBrown,
            minimumSize: const Size.square(40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          action(
            'product-close',
            'close_tooltip'.tr,
            const Icon(Icons.chevron_left_rounded),
            _closeProduct,
          ),
          const Spacer(),
          action(
            'product-share',
            'catalog_share_product'.tr,
            const Icon(Icons.ios_share_rounded, size: 20),
            () => _shareProduct(product),
          ),
          const SizedBox(width: 7),
          action(
            'product-favorite',
            'catalog_favorites'.tr,
            BulkaFavoriteGlyph(selected: _isFavorite, size: 21),
            widget.onToggleFavorite == null ? null : _toggleProductFavorite,
          ),
          if (widget.onOpenCart != null) ...[
            const SizedBox(width: 7),
            Builder(
              builder: (ctx) {
                final n = ctx.select<CartProvider, int>(
                  (cart) => cart.itemCount,
                );
                return _cartLanding(
                  ctx,
                  action(
                    'product-bag',
                    'nav_cart'.tr,
                    Badge.count(
                      count: n,
                      isLabelVisible: n > 0,
                      child: const Icon(Icons.shopping_bag_outlined, size: 21),
                    ),
                    widget.onOpenCart,
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, CatalogProduct product) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;

    final cover = product.imageUrl.trim().isEmpty
        ? (product.badges.any(ProductPhotoSticker.isSticker) ? 184.0 : 88.0)
        : (MediaQuery.sizeOf(context).height * .62 - 36).clamp(265.0, 540.0);
    final amount = _hasCustomOptions ? _configuredPrice : product.price;
    final canChoose =
        !_hasCustomOptions &&
        product.quantityStep == 1 &&
        product.increment == 1 &&
        _quantity == 0 &&
        !product.isStopListed;
    final draft = canChoose
        ? min(_draft, max(1, _catalogProductQuantityLimit(product).floor()))
        : 1;
    return Scaffold(
      backgroundColor: _storefrontBackground,
      body: CartFlightScope(
        key: _flightScope,
        active: widget.onOpenCart != null,
        child: SafeArea(
          top: false,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: Align(
              alignment: Alignment.topCenter,
              child: Material(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: cover + 36,
                            child: KeyedSubtree(
                              key: _flightPhoto,
                              child: _ProductPhotoHeader(product: product),
                            ),
                          ),
                          NotificationListener<ScrollNotification>(
                            onNotification: _trackProductPull,
                            child: Listener(
                              onPointerUp: (_) => _finishProductPull(),
                              onPointerCancel: (_) {
                                _pullStartY = null;
                                _pullDistance = 0;
                              },
                              child: SingleChildScrollView(
                                key: const ValueKey('product-content-scroll'),
                                controller: _scroll,
                                physics: const BouncingScrollPhysics(
                                  parent: AlwaysScrollableScrollPhysics(),
                                ),
                                clipBehavior: Clip.hardEdge,
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      height: cover,
                                      child: product.imageUrl.trim().isEmpty
                                          ? null
                                          : GestureDetector(
                                              onTap: () => showDialog<void>(
                                                context: context,
                                                builder: (ctx) => Dialog.fullscreen(
                                                  backgroundColor: Colors.black,
                                                  child: Stack(
                                                    children: [
                                                      Positioned.fill(
                                                        child: InteractiveViewer(
                                                          maxScale: 4,
                                                          child: _NetworkImage(
                                                            url: product
                                                                .imageUrl,
                                                            fit: BoxFit.contain,
                                                            photo: true,
                                                          ),
                                                        ),
                                                      ),
                                                      SafeArea(
                                                        child: CloseButton(
                                                            key:const ValueKey('product-photo-close'),
                                                            color: const Color(0xff51270f),
                                                            style: IconButton.styleFrom(
                                                              backgroundColor:const Color(0xfffffcf6),
                                                              shape:const CircleBorder(side:BorderSide(color:Color(0xffeedbc3))),
                                                              minimumSize:const Size.square(46),
                                                            ),
                                                            onPressed: () =>
                                                              Navigator.pop(
                                                                ctx,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              child: Align(
                                                alignment:
                                                    product.badges.any(
                                                      ProductPhotoSticker
                                                          .isSticker,
                                                    )
                                                    ? Alignment.bottomLeft
                                                    : Alignment.bottomRight,
                                                child: const Padding(
                                                  padding: EdgeInsets.all(22),
                                                  child: CircleAvatar(
                                                    radius: 17,
                                                    backgroundColor: Color(
                                                      0xf4fffdf8,
                                                    ),
                                                    child: Icon(
                                                      Icons.search_rounded,
                                                      size: 21,
                                                      color: _catalogInk,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                    ),

                                    _ProductEntrance(
                                      delay: 115,
                                      offset: 76,
                                      child: Container(
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          color: const Color(0xfffffcf7),
                                          boxShadow: const [
                                            BoxShadow(
                                              blurRadius: 28,
                                              color: Color(0x10432200),
                                              offset: Offset(0, -8),
                                            ),
                                          ],
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(34),
                                              ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    24,
                                                    0,
                                                    24,
                                                    8,
                                                  ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onTap: () {
                                                      if (!_scroll.hasClients)
                                                        return;
                                                      final target =
                                                          _scroll.offset > 60
                                                          ? 0.0
                                                          : min(
                                                              cover - 70,
                                                              _scroll
                                                                  .position
                                                                  .maxScrollExtent,
                                                            );
                                                      if (BulkaMotion.reduced(
                                                        context,
                                                      )) {
                                                        _scroll.jumpTo(target);
                                                      } else {
                                                        _scroll.animateTo(
                                                          target,
                                                          duration:
                                                              const Duration(
                                                                milliseconds:
                                                                    350,
                                                              ),
                                                          curve: Curves
                                                              .easeOutCubic,
                                                        );
                                                      }
                                                    },
                                                    child: Center(
                                                      child: SizedBox(
                                                        height: 38,
                                                        width: 120,
                                                        child: Center(
                                                          child: Container(
                                                            width: 46,
                                                            height: 4,
                                                            decoration: BoxDecoration(
                                                              color:
                                                                  const Color(
                                                                    0xffd9cbbb,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    4,
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          product.title,
                                                          key: const ValueKey(
                                                            'product-photo-title',
                                                          ),
                                                          style: const TextStyle(
                                                            fontFamily:
                                                                _headingFont,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            letterSpacing: -.85,
                                                            height: 1.1,
                                                            fontSize: 24,
                                                            color: _catalogInk,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      ConstrainedBox(
                                                        constraints: BoxConstraints(
                                                          maxWidth:
                                                              MediaQuery.sizeOf(
                                                                context,
                                                              ).width *
                                                              .37,
                                                        ),
                                                        child: DecoratedBox(
                                                          decoration: BoxDecoration(
                                                            color: const Color(
                                                              0xffffecb1,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  24,
                                                                ),
                                                          ),
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      13,
                                                                  vertical: 8,
                                                                ),
                                                            child: FittedBox(
                                                              fit: BoxFit
                                                                  .scaleDown,
                                                              child: Text(
                                                                formatUiInteger(
                                                                      context,
                                                                      amount,
                                                                    ) +
                                                                    ' ₸',
                                                                style: const TextStyle(
                                                                  fontFamily:
                                                                      _headingFont,
                                                                  fontSize: 17,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color:
                                                                      _catalogInk,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 14),
                                                  if (product.weightGrams !=
                                                      null) ...[
                                                    const SizedBox(height: 12),
                                                    Center(
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 16,
                                                              vertical: 8,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: colors
                                                              .brandGold
                                                              .withValues(
                                                                alpha: 0.15,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                BulkaRadii.pill,
                                                              ),
                                                          border: Border.all(
                                                            color: colors
                                                                .brandGold
                                                                .withValues(
                                                                  alpha: 0.48,
                                                                ),
                                                          ),
                                                        ),
                                                        child: Text(
                                                          'catalog_weight_short'
                                                              .trArgs({
                                                                'weight': product
                                                                    .weightGrams,
                                                              }),
                                                          style: TextStyle(
                                                            fontFamily:
                                                                _headingFont,
                                                            color: colors
                                                                .brandBrown,
                                                            fontSize:
                                                                BulkaTypeScale
                                                                    .bodySmall,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                  if (product.description
                                                      .trim()
                                                      .isNotEmpty)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 0,
                                                            vertical: 6,
                                                          ),
                                                      child: Text(
                                                        product.description
                                                            .trim(),
                                                        textAlign:
                                                            TextAlign.start,
                                                        style: TextStyle(
                                                          fontFamily:
                                                              _descriptionFont,
                                                          fontSize:
                                                              BulkaTypeScale
                                                                  .body,
                                                          color:
                                                              scheme.onSurface,
                                                          height: 1.5,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                      ),
                                                    ),
                                                  if (product.hasNutrition ||
                                                      product.hasAllergens) ...[
                                                    if (product.description
                                                        .trim()
                                                        .isNotEmpty)
                                                      const SizedBox(
                                                        height: 14,
                                                      ),
                                                    Container(
                                                      width: double.infinity,
                                                      padding:
                                                          const EdgeInsets.fromLTRB(
                                                            14,
                                                            20,
                                                            14,
                                                            18,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              BulkaRadii.card,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              colors.cardBorder,
                                                        ),
                                                      ),
                                                      child: Column(
                                                        children: [
                                                          if (product
                                                              .hasNutrition) ...[
                                                            Text(
                                                              'catalog_product_information'
                                                                  .tr,
                                                              textAlign:
                                                                  TextAlign
                                                                      .center,
                                                              style: const TextStyle(
                                                                fontFamily:
                                                                    _headingFont,
                                                                fontSize:
                                                                    BulkaTypeScale
                                                                        .title,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              height: 5,
                                                            ),
                                                            Text(
                                                              'catalog_nutrition_whole_product'
                                                                  .tr,
                                                              style: TextStyle(
                                                                fontFamily:
                                                                    _descriptionFont,
                                                                color: colors
                                                                    .mutedText,
                                                                fontSize:
                                                                    BulkaTypeScale
                                                                        .bodySmall,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w500,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              height: 18,
                                                            ),
                                                            _nutritionGrid(
                                                              product,
                                                            ),
                                                          ],
                                                          if (product
                                                                  .hasNutrition &&
                                                              product
                                                                  .hasAllergens)
                                                            const SizedBox(
                                                              height: 18,
                                                            ),
                                                          if (product
                                                              .hasAllergens)
                                                            SizedBox(
                                                              width: double
                                                                  .infinity,
                                                              child: OutlinedButton(
                                                                key: const ValueKey(
                                                                  'product-show-allergens',
                                                                ),
                                                                onPressed: () =>
                                                                    _showAllergensSheet(
                                                                      product,
                                                                    ),
                                                                style: OutlinedButton.styleFrom(
                                                                  backgroundColor:
                                                                      colors
                                                                          .surfaceCream,
                                                                  foregroundColor:
                                                                      colors
                                                                          .brandBrown,
                                                                  side: BorderSide(
                                                                    color: colors
                                                                        .cardBorder,
                                                                  ),
                                                                  minimumSize:
                                                                      const Size.fromHeight(
                                                                        52,
                                                                      ),
                                                                  shape:
                                                                      const StadiumBorder(),
                                                                ),
                                                                child: Text(
                                                                  'catalog_allergens'
                                                                      .tr,
                                                                  style: const TextStyle(
                                                                    fontFamily:
                                                                        _headingFont,
                                                                    fontSize:
                                                                        BulkaTypeScale
                                                                            .body,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                  if (product
                                                      .storageConditions
                                                      .isNotEmpty) ...[
                                                    if (product.description
                                                            .trim()
                                                            .isNotEmpty ||
                                                        product.hasNutrition ||
                                                        product.hasAllergens)
                                                      const SizedBox(
                                                        height: 14,
                                                      ),
                                                    Container(
                                                      width: double.infinity,
                                                      padding:
                                                          const EdgeInsets.all(
                                                            20,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              BulkaRadii.card,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              colors.cardBorder,
                                                        ),
                                                      ),
                                                      child: Column(
                                                        children: [
                                                          Text(
                                                            'catalog_storage_conditions'
                                                                .tr,
                                                            textAlign: TextAlign
                                                                .center,
                                                            style: const TextStyle(
                                                              fontFamily:
                                                                  _headingFont,
                                                              fontSize:
                                                                  BulkaTypeScale
                                                                      .title,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            height: 18,
                                                          ),
                                                          _ProductStorageConditions(
                                                            conditions: product
                                                                .storageConditions,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                  if (product
                                                      .dietaryTags
                                                      .isNotEmpty) ...[
                                                    if (product.description
                                                            .trim()
                                                            .isNotEmpty ||
                                                        product.hasNutrition ||
                                                        product.hasAllergens ||
                                                        product
                                                            .storageConditions
                                                            .isNotEmpty)
                                                      const SizedBox(
                                                        height: 14,
                                                      ),
                                                    Container(
                                                      width: double.infinity,
                                                      padding:
                                                          const EdgeInsets.all(
                                                            20,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              BulkaRadii.card,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              colors.cardBorder,
                                                        ),
                                                      ),
                                                      child: Column(
                                                        children: [
                                                          Text(
                                                            'catalog_certificates'
                                                                .tr,
                                                            style: const TextStyle(
                                                              fontFamily:
                                                                  _headingFont,
                                                              fontSize:
                                                                  BulkaTypeScale
                                                                      .title,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            height: 14,
                                                          ),
                                                          _ProductFactGrid(
                                                            values: product
                                                                .dietaryTags,
                                                            isAllergen: false,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                  if (!_loadingOptions &&
                                                      _optionsFailed) ...[
                                                    const SizedBox(height: 16),
                                                    Text(
                                                      'catalog_options_load_error'
                                                          .tr,
                                                    ),
                                                    TextButton(
                                                      key: const ValueKey(
                                                        'product-options-retry',
                                                      ),
                                                      onPressed: () =>
                                                          _live.request(
                                                            immediate: true,
                                                          ),
                                                      child: Text(
                                                        'retry_btn'.tr,
                                                      ),
                                                    ),
                                                  ] else if (!_loadingOptions &&
                                                      _hasCustomOptions) ...[
                                                    _buildSavedVariants(
                                                      product,
                                                    ),
                                                    Builder(
                                                      builder: (context) {
                                                        final configuration =
                                                            _asMap(
                                                              _options['configuration'],
                                                            );
                                                        return Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            _choiceSection(
                                                              title:
                                                                  'catalog_weight'
                                                                      .tr,
                                                              rawOptions:
                                                                  configuration['weightOptions'],
                                                              selected: _weight,
                                                              onSelected:
                                                                  (
                                                                    value,
                                                                  ) => setState(
                                                                    () => _weight =
                                                                        value,
                                                                  ),
                                                            ),
                                                            _choiceSection(
                                                              title:
                                                                  'catalog_builder_filling'
                                                                      .tr,
                                                              rawOptions:
                                                                  configuration['fillingOptions'],
                                                              selected:
                                                                  _filling,
                                                              onSelected:
                                                                  (
                                                                    value,
                                                                  ) => setState(
                                                                    () => _filling =
                                                                        value,
                                                                  ),
                                                            ),
                                                            _choiceSection(
                                                              title:
                                                                  'catalog_builder_design'
                                                                      .tr,
                                                              rawOptions:
                                                                  configuration['designOptions'],
                                                              selected: _design,
                                                              onSelected:
                                                                  (
                                                                    value,
                                                                  ) => setState(
                                                                    () => _design =
                                                                        value,
                                                                  ),
                                                            ),
                                                            _modifierSections(),
                                                            if (configuration['allowInscription'] ==
                                                                true) ...[
                                                              const SizedBox(
                                                                height: 22,
                                                              ),
                                                              Text(
                                                                'catalog_inscription'
                                                                    .tr,
                                                                style: TextStyle(
                                                                  fontFamily:
                                                                      _headingFont,
                                                                  fontSize:
                                                                      BulkaTypeScale
                                                                          .body,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color: scheme
                                                                      .onSurface,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                height: 10,
                                                              ),
                                                              TextField(
                                                                controller:
                                                                    _inscriptionController,
                                                                maxLength:
                                                                    (configuration['inscriptionMaxLength']
                                                                            as num?)
                                                                        ?.toInt() ??
                                                                    80,
                                                                decoration: InputDecoration(
                                                                  hintText:
                                                                      'catalog_inscription_hint'
                                                                          .tr,
                                                                  filled: true,
                                                                  fillColor:
                                                                      Colors
                                                                          .white,
                                                                  border: OutlineInputBorder(
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                          16,
                                                                        ),
                                                                    borderSide:
                                                                        BorderSide
                                                                            .none,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                            if (configuration['allowCandles'] ==
                                                                true) ...[
                                                              const SizedBox(
                                                                height: 16,
                                                              ),
                                                              Row(
                                                                children: [
                                                                  Expanded(
                                                                    child: Text(
                                                                      'catalog_candles'
                                                                          .tr,
                                                                      style: const TextStyle(
                                                                        fontFamily:
                                                                            _headingFont,
                                                                        fontSize:
                                                                            BulkaTypeScale.body,
                                                                        fontWeight:
                                                                            FontWeight.w700,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  Semantics(
                                                                    button:
                                                                        true,
                                                                    enabled:
                                                                        _candles >
                                                                        0,
                                                                    label:
                                                                        'catalog_decrease_quantity'
                                                                            .tr,
                                                                    child: ExcludeSemantics(
                                                                      child: IconButton(
                                                                        onPressed:
                                                                            _candles >
                                                                                0
                                                                            ? () => setState(
                                                                                () => _candles--,
                                                                              )
                                                                            : null,
                                                                        tooltip:
                                                                            'catalog_decrease_quantity'.tr,
                                                                        icon: const Icon(
                                                                          Icons
                                                                              .remove_rounded,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  SizedBox(
                                                                    width: 36,
                                                                    child: Text(
                                                                      '$_candles',
                                                                      textAlign:
                                                                          TextAlign
                                                                              .center,
                                                                      style: const TextStyle(
                                                                        fontFamily:
                                                                            _headingFont,
                                                                        fontSize:
                                                                            BulkaTypeScale.body,
                                                                        fontWeight:
                                                                            FontWeight.w700,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  Semantics(
                                                                    button:
                                                                        true,
                                                                    enabled:
                                                                        _candles <
                                                                        99,
                                                                    label:
                                                                        'catalog_increase_quantity'
                                                                            .tr,
                                                                    child: ExcludeSemantics(
                                                                      child: IconButton(
                                                                        onPressed:
                                                                            _candles <
                                                                                99
                                                                            ? () => setState(
                                                                                () => _candles++,
                                                                              )
                                                                            : null,
                                                                        tooltip:
                                                                            'catalog_increase_quantity'.tr,
                                                                        icon: const Icon(
                                                                          Icons
                                                                              .add_rounded,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ],
                                                            if (configuration['allowReferenceUpload'] ==
                                                                true) ...[
                                                              const SizedBox(
                                                                height: 16,
                                                              ),
                                                              OutlinedButton.icon(
                                                                onPressed:
                                                                    _uploadingReference
                                                                    ? null
                                                                    : _pickReference,
                                                                icon: Icon(
                                                                  _referenceUrl ==
                                                                          null
                                                                      ? Icons
                                                                            .add_photo_alternate_outlined
                                                                      : Icons
                                                                            .check_circle_outline_rounded,
                                                                ),
                                                                label: Text(
                                                                  _uploadingReference
                                                                      ? 'catalog_uploading'
                                                                            .tr
                                                                      : _referenceUrl ==
                                                                            null
                                                                      ? 'catalog_upload_reference'
                                                                            .tr
                                                                      : 'catalog_reference_uploaded'
                                                                            .tr,
                                                                ),
                                                                style: OutlinedButton.styleFrom(
                                                                  minimumSize:
                                                                      const Size(
                                                                        double
                                                                            .infinity,
                                                                        52,
                                                                      ),
                                                                  foregroundColor:
                                                                      colors
                                                                          .brandBrown,
                                                                  side: BorderSide(
                                                                    color: colors
                                                                        .cardBorder,
                                                                  ),
                                                                  shape: RoundedRectangleBorder(
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                          16,
                                                                        ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                            const SizedBox(
                                                              height: 12,
                                                            ),
                                                            OutlinedButton.icon(
                                                              key: const ValueKey(
                                                                'save-product-variant',
                                                              ),
                                                              onPressed:
                                                                  _variantBusy ||
                                                                      product
                                                                          .isStopListed
                                                                  ? null
                                                                  : () => _saveCurrentVariant(
                                                                      product,
                                                                    ),
                                                              icon: const Icon(
                                                                Icons
                                                                    .favorite_rounded,
                                                              ),
                                                              label: Text(
                                                                'variant_save'
                                                                    .tr,
                                                              ),
                                                            ),
                                                          ],
                                                        );
                                                      },
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            _buildBoughtTogether(product),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: SafeArea(
                              bottom: false,
                              child: _ProductEntrance(
                                delay: 145,
                                offset: -24,
                                child: _buildPhotoActions(product),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _ProductEntrance(
                      delay: 180,
                      offset: 84,
                      child: _ProductPurchaseBar(
                        price: amount * draft,
                        draft: canChoose ? draft : null,
                        onDraft: (v) => setState(() => _draft = v),
                        limit: _catalogProductQuantityLimit(product),
                        quantity: _hasCustomOptions ? 0 : _quantity,
                        unit: product.quantityStep < 1 ? product.unit : '',
                        disabled:
                            product.isStopListed ||
                            _loadingOptions ||
                            _optionsFailed,
                        stopListed: product.isStopListed,
                        onAdd: () => _hasCustomOptions
                            ? _addConfiguredProduct(product)
                            : _updateQuantity(
                                product,
                                product.increment * draft,
                              ),
                        onDecrease: () => _updateQuantity(
                          product,
                          _quantity - product.increment,
                        ),
                        onIncrease:
                            _quantity >= _catalogProductQuantityLimit(product)
                            ? null
                            : () => _updateQuantity(
                                product,
                                _quantity + product.increment,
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
    );
  }
}

class _ProductEntrance extends StatelessWidget {
  const _ProductEntrance({
    required this.child,
    required this.delay,
    required this.offset,
  });
  final Widget child;
  final int delay;
  final double offset;
  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is! _ProductOpenRoute ||
        route.reduceMotion ||
        BulkaMotion.reduced(context))
      return child;
    return AnimatedBuilder(
      animation: route.animation!,
      child: child,
      builder: (_, body) {
        final a = route.animation!;
        final p = a.status == AnimationStatus.forward
            ? const Cubic(.22, .72, .22, 1).transform(
                ((a.value * 550 - delay) / (550 - delay)).clamp(0.0, 1.0),
              )
            : 1.0;
        return Transform.translate(
          offset: Offset(0, offset * (1 - p)),
          child: Opacity(opacity: .2 + .8 * p, child: body),
        );
      },
    );
  }
}
