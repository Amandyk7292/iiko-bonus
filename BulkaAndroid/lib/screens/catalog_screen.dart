part of '../main.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({
    required this.api,
    this.staff,
    this.cashbackPercent = 0,
    this.orderType = 'pickup',
    this.hasSelectedOrderType = false,
    this.selectionRevision = 0,
    this.onRequestOrderType,
    this.onConfirmOrderType,
    this.onRequireAuth,
    this.onOpenCart,
    this.initialClientUri,
    super.key,
  });

  final int cashbackPercent;
  final VoidCallback? onOpenCart;
  final BulkaApiClient api;
  final StaffAccountSession? staff;
  final String orderType;
  final bool hasSelectedOrderType;
  final int selectionRevision;
  final VoidCallback? onRequestOrderType;
  final VoidCallback? onConfirmOrderType;
  final Future<bool> Function()? onRequireAuth;
  final Uri? initialClientUri;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController _tabMotion;
  Rect? _tabStart;
  Rect? _tabCurrent;
  String? _animateProducts;
  void _moveTab(String category, {bool tapped = false}) {
    if (category == _activeCatalogCategory.value) return;
    _tabStart = _tabCurrent;
    _animateProducts = tapped ? category : null;
    _activeCatalogCategory.value = category;
    if (_tabStart == null || BulkaMotion.reduced(context)) {
      _tabMotion.value = 1;
      return;
    }
    _tabMotion.forward(from: 0);
  }

  static const _menuRefreshInterval = Duration(seconds: 60);
  static const _menuRetryInterval = Duration(seconds: 15);
  bool _menuScopeReady = false;
  bool _wasActive = false;
  StreamSubscription<void>? _networkRecoverySubscription;

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  final _catalogScrollController = ScrollController();
  final _categoryStripController = ScrollController();
  final _catalogFeedKey = GlobalKey();
  final _activeCatalogCategory = ValueNotifier(_catalogAllCategoryKey);
  final _categoryChipKeys = <String, GlobalKey>{};
  _CatalogFeedLayout? _catalogFeedLayout;
  double _catalogHeaderExtent = 0;
  String? _pendingCategoryScroll;
  bool get _waitingForCategory {
    final target = _pendingCategoryScroll;
    return _hasMore &&
        !_usingCachedMenu &&
        _pageError == null &&
        target != null &&
        target != _catalogAllCategoryKey &&
        !_allProducts.any((p) => p.category == target);
  }

  bool _catalogSyncScheduled = false;
  int _catalogJumpRevision = 0;
  bool _catalogIsJumping = false;
  ({String category, double offset})? _catalogClampedSelection;
  final ValueNotifier<Map<String, CatalogProduct>> _liveProducts =
      ValueNotifier(const {});
  String _selectedBakery = '';
  String _selectedBakeryId = '';
  BakeryLocation? _selectedBakeryLocation;
  DeliveryAddress? _selectedDeliveryAddress;
  String _searchQuery = '';
  _CatalogSort _sort = _CatalogSort.menu;
  bool _onlyInStock = false;
  Set<String> _dietaryFilters = const {};
  Set<String> _excludedAllergens = const {};
  Set<String> _favoriteProductIds = const {};
  Set<String> _configurableProductIds = const {};
  Set<String> _resolvedProductOptionIds = const {};
  bool _favoritesOnly = false;
  String? _openedCategory;
  double _catalogContentExtent = 0;
  bool _orderTypeDialogOpen = false;
  String? _productPendingFulfillment;
  final _navigationGate = _AsyncActionGate();
  Uri? _pendingClientUri;
  bool _productRouteOpen = false;
  Future<bool>? _routeBranchFlight;

  List<String> _categories = const [_catalogAllCategoryKey];
  List<CatalogProduct> _allProducts = const [];
  bool _isLoading = true;
  bool _usingCachedMenu = false;
  String? _loadError;
  String _trackedCatalogKey = '';
  int _menuLoadRevision = 0;
  String _menuProfileKey = '';
  String? _lastLiveMenuScope;
  Map<String, dynamic>? _lastLiveMenu;
  DateTime? _lastMenuCacheWrite;
  int _productOptionsRevision = 0;
  DateTime? _lastProductOptionsRefresh;
  Future<void>? _silentRefreshRequest;
  int _activeMenuLoads = 0;
  int _menuTotal = 0;
  String _pageToken = '';
  String? _pageError;
  Future<void>? _pageFlight;
  String? _initialScope;
  Future<void>? _initialFlight;
  DateTime? _menuReceived;
  bool get _hasMore =>
      _allProducts.length < _menuTotal && _pageToken.isNotEmpty;
  bool get _needsFullMenu =>
      _searchQuery.trim().isNotEmpty || _filterActive || _favoritesOnly;

  // Авто-обновление меню каждую минуту
  Timer? _autoRefreshTimer;
  late final _LiveRefresh _menuLive;
  late final _LiveRefresh _branchLive;

  BulkaApiClient get _api => widget.api;

  String get _orderType => _orderTypeFromWire(widget.orderType).wireValue;

  bool get _hasFulfillmentSelection =>
      widget.hasSelectedOrderType ||
      (_orderType == 'delivery'
          ? _selectedDeliveryAddress != null
          : _selectedBakeryId.isNotEmpty);

  String get _menuEndpoint {
    final query = <String, String>{'orderType': _orderType};
    if (_selectedBakeryId.isNotEmpty) {
      query['branchId'] = _selectedBakeryId;
    }
    return Uri(path: '/api/guest/menu', queryParameters: query).toString();
  }

  String get _menuCacheKey =>
      'catalog_cache_${AppLang.current}_${_orderType}_${_selectedBakeryId.isEmpty ? 'all' : _selectedBakeryId}';

  @override
  void initState() {
    super.initState();
    _tabMotion = AnimationController(
      vsync: this,
      value: 1,
      duration: const Duration(milliseconds: 490),
    );

    _catalogScrollController.addListener(_syncCatalogActiveCategory);
    WidgetsBinding.instance.addObserver(this);
    appLanguageNotifier.addListener(_onLanguageChanged);
    _pendingClientUri = widget.initialClientUri;
    unawaited(
      _loadSelectedBakery().then((_) async {
        if (!mounted) return;
        _menuScopeReady = true;
        await _loadMenu();
      }),
    );
    unawaited(_loadFavorites());
    _menuLive = _LiveRefresh(
      _api,
      {'menu', 'locations', 'menu.updated'},
      _silentRefresh,
      busy: () => !_menuScopeReady || _activeMenuLoads > 0,
      active: () => mounted && (_wasActive || _productRouteOpen),
      acceptEvent: (event) {
        if (!_matchesCatalogBranch(event)) return false;
        _lastProductOptionsRefresh = null;
        return true;
      },
      // The retry timer already handles the healthy/offline intervals.
      fallbackInterval: null,
    );
    _branchLive = _LiveRefresh(
      _api,
      {'locations'},
      _refreshBranchLabel,
      busy: () => !_menuScopeReady,
      active: () => mounted && (_wasActive || _productRouteOpen),
    );
    _networkRecoverySubscription = networkRecoveryEvents().listen(
      (_) => _refreshIfActive(),
    );
    _scheduleMenuRefresh();
  }

  void _scheduleMenuRefresh() {
    _autoRefreshTimer?.cancel();
    if (!mounted) return;
    final interval = _usingCachedMenu || _loadError != null
        ? _menuRetryInterval
        : _menuRefreshInterval;
    _autoRefreshTimer = Timer(interval, () {
      _refreshIfActive();
      // Keep polling after a hidden tab skips a refresh. Completed requests
      // restart this one timer with the latest healthy/offline interval.
      _scheduleMenuRefresh();
    });
  }

  void _refreshIfActive() {
    if (_lastLiveMenuScope == _menuCacheKey &&
        _menuReceived != null &&
        !_usingCachedMenu &&
        DateTime.now().difference(_menuReceived!) < _menuRefreshInterval) {
      return;
    }
    if (!mounted || !_menuScopeReady || !TickerMode.of(context)) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    unawaited(_silentRefresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.of(context);
    if (active && !_wasActive && _menuScopeReady) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshIfActive());
    }
    _wasActive = active;
  }

  static Uri _categoryClientUri(String category) {
    return Uri(pathSegments: ['', 'catalog', 'category', category]);
  }

  static Uri _productClientUri(CatalogProduct product) {
    return productClientUri(product.id);
  }

  static String _formatPrice(BuildContext context, int price) =>
      formatUiInteger(context, price);

  void _updateCatalogState(VoidCallback update) {
    final previous = (
      _searchQuery,
      _favoritesOnly,
      _sort,
      _dietaryFilters,
      _excludedAllergens,
    );
    setState(update);
    if (previous !=
        (
          _searchQuery,
          _favoritesOnly,
          _sort,
          _dietaryFilters,
          _excludedAllergens,
        )) {
      _pendingCategoryScroll = _catalogAllCategoryKey;
    }
  }

  void _queueSearch(String value) {
    _searchDebounce?.cancel();
    if (value.isEmpty) {
      _updateCatalogState(() => _searchQuery = '');
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted) _updateCatalogState(() => _searchQuery = value);
    });
  }

  void _submitSearch(String value) {
    _searchDebounce?.cancel();
    _updateCatalogState(() => _searchQuery = value);
  }

  void _onLanguageChanged() {
    _loadMenu();
  }

  @override
  void didUpdateWidget(covariant CatalogScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousType = _orderTypeFromWire(oldWidget.orderType).wireValue;
    if (previousType == _orderType &&
        oldWidget.selectionRevision == widget.selectionRevision) {
      return;
    }
    _searchDebounce?.cancel();
    setState(() {
      _menuScopeReady = false;
      _menuLoadRevision++;
      _menuTotal = 0;
      _pageToken = '';
      _pageError = null;
      _productOptionsRevision++;
      _resolvedProductOptionIds = const {};
      _configurableProductIds = const {};
      _openedCategory = null;
      _pendingCategoryScroll = _catalogAllCategoryKey;
      _categories = const [_catalogAllCategoryKey];
      _allProducts = const [];
      _isLoading = true;
      _usingCachedMenu = false;
      _loadError = null;
      _trackedCatalogKey = '';
    });
    unawaited(
      _loadSelectedBakery().then((_) async {
        if (!mounted) return;
        _menuScopeReady = true;
        await _loadMenu();
      }),
    );
  }

  @override
  void dispose() {
    appLanguageNotifier.removeListener(_onLanguageChanged);
    _autoRefreshTimer?.cancel();
    _networkRecoverySubscription?.cancel();
    _menuLive.dispose();
    _branchLive.dispose();
    _searchDebounce?.cancel();
    _catalogScrollController.dispose();
    _tabMotion.dispose();
    _categoryStripController.dispose();
    _activeCatalogCategory.dispose();
    _searchController.dispose();
    _liveProducts.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Обновить меню когда приложение возвращается из фона
    if (state == AppLifecycleState.resumed) {
      _refreshIfActive();
    }
  }

  /// Тихое обновление — без спиннера, данные просто подменяются

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _catalogContentExtent = max(0.0, constraints.maxWidth - 32);
      return _buildCatalogScreen(context, _catalogContentExtent);
    },
  );
}
