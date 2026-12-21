part of '../main.dart';

enum _RepeatCartChoice { cancel, merge, replace }

String? _orderDetailKey(BulkaApiClient api, String? phone) {
  final scope = api.sessionCacheScope ?? phone;
  if (!api.isAuthenticated || scope == null || scope == 'session') return null;
  return 'customer_orders_cache_${scope}_detail';
}

class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({
    required this.api,
    this.initialCompleted = false,
    this.onScopeChanged,
    this.cacheScope = 'session',
    this.paymentReturnNotice,
    this.initialOrderId,
    this.initialTracking = false,
    super.key,
  });

  final BulkaApiClient api;
  final bool initialCompleted;
  final ValueChanged<bool>? onScopeChanged;
  final String cacheScope;
  final PaymentReturnNotice? paymentReturnNotice;
  final String? initialOrderId;
  final bool initialTracking;

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  StreamSubscription<Map<String, dynamic>>? _pushOrderSubscription;
  late _LiveRefresh _ordersLive;
  bool _loading = true;
  bool _refreshInFlight = false;
  final Set<String> _repeatInFlight = {};
  String? _error;
  bool _partial = false;
  bool? _closedFilter;
  List<CustomerOrder> _orders = const [];
  CustomerOrder? _activeBefore, _completedBefore;
  bool _moreActive = false, _moreCompleted = false, _loadingMore = false;
  bool _loadedMoreActive = false, _loadedMoreCompleted = false;
  bool _usingOfflineCache = false;
  bool _visible = true;
  int _requestRevision = 0;
  String? _identity;
  PaymentReturnNotice? _paymentReturnNotice;
  String? _pendingInitialOrderId;

  String? get _cacheKey {
    if (!widget.api.isAuthenticated) return null;
    final scope =
        widget.api.sessionCacheScope ??
        (widget.cacheScope == 'session' ? null : widget.cacheScope);
    return scope == null ? null : 'customer_orders_cache_${scope}_all';
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb) clientRouteNotifier.addListener(_restoreDetail);
    _identity = widget.api.sessionCacheScope;
    _paymentReturnNotice = widget.paymentReturnNotice;
    _pendingInitialOrderId = widget.initialOrderId?.trim();
    _listenOrders();
    unawaited(_load());
  }

  void _listenOrders() {
    _pushOrderSubscription = PushNotifications.orderEvents.listen(
      (_) => _ordersLive.request(),
    );
    _ordersLive = _LiveRefresh(
      widget.api,
      {
        'order.created',
        'order.updated',
        'delivery.updated',
        'order.customer_arrived',
        'locations',
        'menu',
      },
      () => _load(silent: true),
      busy: () => _refreshInFlight,
      active: () => mounted && _visible,
      fallbackInterval: const Duration(seconds: 15),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    if (visible && !_visible) _ordersLive.request(immediate: true);
    _visible = visible;
  }

  @override
  void didUpdateWidget(CustomerOrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api ||
        oldWidget.cacheScope != widget.cacheScope ||
        _identity != widget.api.sessionCacheScope) {
      _identity = widget.api.sessionCacheScope;
      _requestRevision++;
      _refreshInFlight = false;
      _loadingMore = false;
      _loading = true;
      _orders = const [];
      _usingOfflineCache = false;
      _activeBefore = _completedBefore = null;
      _moreActive = _moreCompleted = false;
      _loadedMoreActive = _loadedMoreCompleted = false;
      _error = null;
      _paymentReturnNotice = widget.paymentReturnNotice;
      _pendingInitialOrderId = widget.initialOrderId?.trim();
      _ordersLive.dispose();
      unawaited(_pushOrderSubscription?.cancel());
      _listenOrders();
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    if (kIsWeb) clientRouteNotifier.removeListener(_restoreDetail);
    _requestRevision++;
    _pushOrderSubscription?.cancel();
    _ordersLive.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (_refreshInFlight || _loadingMore) return;
    final revision = ++_requestRevision;
    final api = widget.api;
    final identity = api.sessionCacheScope;
    final sessionCache = api._webCustomerDataCache;
    final cacheKey = _cacheKey;
    bool current() =>
        mounted &&
        revision == _requestRevision &&
        api == widget.api &&
        identity == widget.api.sessionCacheScope &&
        (!kIsWeb || identical(sessionCache, api._webCustomerDataCache));
    _refreshInFlight = true;
    if (!silent) {
      setState(() {
        _loading = _orders.isEmpty;
        _error = null;
      });
    }
    final cacheRead = _orders.isEmpty && cacheKey != null
        ? _restoreCache(api, cacheKey, current)
        : Future.value(false);
    try {
      Future<List<CustomerOrder>?> read(bool completed) async {
        for (int attempt = 0; attempt < 2 && current(); attempt++) {
          try {
            return await api.getCustomerOrders(completed: completed);
          } catch (e) {
            if (e is ApiException && [401, 403, 429].contains(e.statusCode)) {
              rethrow;
            }
            if (attempt == 0) {
              await Future<void>.delayed(const Duration(milliseconds: 350));
            }
          }
        }
        return null;
      }

      final pages = await Future.wait([read(false), read(true)]);
      if (!current()) return;
      final partial = pages.contains(null);
      final groups = pages.map((p) => p ?? const <CustomerOrder>[]).toList();
      if (partial && groups.every((p) => p.isEmpty)) {
        throw ApiException('orders_load_error'.tr);
      }
      final byId = <String, CustomerOrder>{
        if (!_usingOfflineCache)
          for (final order in _orders) order.id: order,
        for (final order in groups.expand((group) => group)) order.id: order,
      };
      if (!_loadedMoreActive && pages[0] != null) {
        _activeBefore = groups[0].lastOrNull;
        _moreActive = groups[0].length == 50;
      }
      if (!_loadedMoreCompleted && pages[1] != null) {
        _completedBefore = groups[1].lastOrNull;
        _moreCompleted = groups[1].length == 50;
      }
      final orders = byId.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      setState(() {
        _partial = partial;
        _orders = orders;
        _loading = false;
        _error = null;
        _usingOfflineCache = false;
      });
      _scheduleInitialOrderOpen();
      if (partial) return;
      final prefs = await _CustomerDataCache.open(api);
      if (current() && cacheKey != null) {
        await prefs.setString(
          cacheKey,
          jsonEncode({
            'cachedAt': DateTime.now().toUtc().toIso8601String(),
            'orders': orders.take(200).map((order) => order.toJson()).toList(),
          }),
        );
      }
    } catch (_) {
      if (!current()) return;
      final restored = await cacheRead;
      if (!silent && !restored && _orders.isEmpty && current()) {
        setState(() => _error = 'orders_load_error'.tr);
      }
    } finally {
      if (current()) {
        setState(() {
          _refreshInFlight = false;
          _loading = false;
        });
      }
    }
  }

  Future<bool> _restoreCache(
    BulkaApiClient api,
    String cacheKey,
    bool Function() current,
  ) async {
    try {
      final prefs = await _CustomerDataCache.open(api);
      final raw = prefs.getString(cacheKey);
      if (raw == null) return false;
      final payload = _asMap(jsonDecode(raw));
      final values = payload['orders'] as List? ?? const [];
      final orders = values
          .map((item) => CustomerOrder.fromJson(_asMap(item)))
          .where((order) => order.id.isNotEmpty)
          .toList();
      if (!current() || !_loading || _orders.isNotEmpty || orders.isEmpty) {
        return false;
      }
      setState(() {
        _orders = orders;
        _usingOfflineCache = true;
        _loading = false;
        _error = null;
      });
      _scheduleInitialOrderOpen();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _refreshInFlight) return;
    final api = widget.api;
    final identity = api.sessionCacheScope;
    final revision = _requestRevision;
    bool current() =>
        mounted &&
        api == widget.api &&
        identity == widget.api.sessionCacheScope &&
        revision == _requestRevision;
    setState(() => _loadingMore = true);
    try {
      final loadActive = _moreActive && _activeBefore != null;
      final loadCompleted = _moreCompleted && _completedBefore != null;
      final pages = await Future.wait([
        if (loadActive)
          api.getMoreCustomerOrders(_activeBefore!)
        else
          Future.value(<CustomerOrder>[]),
        if (loadCompleted)
          api.getMoreCustomerOrders(_completedBefore!, completed: true)
        else
          Future.value(<CustomerOrder>[]),
      ]);
      if (!current()) return;
      setState(() {
        if (loadActive) _loadedMoreActive = true;
        if (loadCompleted) _loadedMoreCompleted = true;
        _activeBefore = pages[0].lastOrNull ?? _activeBefore;
        _completedBefore = pages[1].lastOrNull ?? _completedBefore;
        if (loadActive) _moreActive = pages[0].length == 50;
        if (loadCompleted) _moreCompleted = pages[1].length == 50;
        _orders = {
          for (final order in [..._orders, ...pages.expand((page) => page)])
            order.id: order,
        }.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      });
    } catch (error) {
      if (mounted && current()) {
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(localizeErrorMessage(error))),
        );
      }
    } finally {
      if (current()) setState(() => _loadingMore = false);
    }
  }

  bool _detailOpen = false;
  void _restoreDetail() {
    final id = _linkedOrderId(clientRouteNotifier.value);
    if (_detailOpen || id == null) return;
    _pendingInitialOrderId = id;
    _scheduleInitialOrderOpen();
    WidgetsBinding.instance.scheduleFrame();
  }

  void _scheduleInitialOrderOpen() {
    final id = _pendingInitialOrderId;
    if (id == null || id.isEmpty || !mounted) return;
    final api = widget.api;
    final identity = api.sessionCacheScope;
    bool current() =>
        mounted &&
        api == widget.api &&
        identity == widget.api.sessionCacheScope;
    CustomerOrder? match;
    for (final order in _orders) {
      if (order.id == id) {
        match = order;
        break;
      }
    }
    if (match != null) {
      if (match.needsDeliveryDecision) {
        if (!_usingOfflineCache) _pendingInitialOrderId = null;
        return;
      }
      _pendingInitialOrderId = null;
      final refreshOnOpen = _usingOfflineCache;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (current()) {
          unawaited(_openDetails(match!, refreshOnOpen: refreshOnOpen, fromLink: true));
        }
      });
      return;
    }
    _pendingInitialOrderId = null;
    unawaited(
      api
          .getCustomerOrder(id)
          .then((order) {
            if (current() && !order.needsDeliveryDecision) {
              return _openDetails(order, refreshOnOpen: false, fromLink: true);
            }
          })
          .catchError((Object error) {
            if (mounted && current()) {
              ScaffoldMessenger.of(context).showSnackBar(
                bulkaSnackBar(content: Text(localizeErrorMessage(error))),
              );
            }
          }),
    );
  }

  Future<void> _repeatOrder(CustomerOrder order) async {
    if (order.fulfillmentType == 'preorder' ||
        _repeatInFlight.contains(order.id)) {
      return;
    }
    setState(() => _repeatInFlight.add(order.id));
    String? bakery;
    try {
      final cart = context.read<CartProvider>();
      await cart.restored;
      if (!mounted) return;
      final prefs = await SharedPreferences.getInstance();
      final currentType = prefs.getString('selected_order_type')?.trim() ?? '';
      final currentBranchId =
          order.fulfillmentType != 'delivery' &&
              currentType == order.fulfillmentType
          ? (prefs.getString(
                      'selected_bakery_location_id_${order.fulfillmentType}',
                    ) ??
                    prefs.getString('selected_bakery_location_id') ??
                    '')
                .trim()
          : '';
      final branchId = currentBranchId.isNotEmpty
          ? currentBranchId
          : order.branchId?.trim() ?? '';
      if (branchId.isEmpty) throw ApiException('order_repeat_choose_branch'.tr);
      final branches = await widget.api.getFulfillmentLocations();
      final branch = branches
          .where(
            (candidate) =>
                candidate.id == branchId &&
                candidate.active &&
                candidate.supports(order.fulfillmentType),
          )
          .firstOrNull;
      if (branch == null) {
        throw ApiException('order_repeat_branch_unavailable'.tr);
      }
      if (!mounted) return;
      bakery = branch.name.trim();
      final canMerge =
          currentType == order.fulfillmentType && currentBranchId.isNotEmpty;
      var choice = _RepeatCartChoice.replace;
      if (cart.items.isNotEmpty) {
        choice =
            await showDialog<_RepeatCartChoice>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text('order_repeat_cart_title'.tr),
                content: Text(
                  (canMerge
                          ? 'order_repeat_cart_message'
                          : 'order_repeat_replace_only_message')
                      .tr,
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text('cancel_btn'.tr),
                  ),
                  if (canMerge)
                    TextButton(
                      key: const ValueKey('repeat-merge-cart'),
                      onPressed: () =>
                          Navigator.pop(dialogContext, _RepeatCartChoice.merge),
                      child: Text('order_repeat_merge'.tr),
                    ),
                  FilledButton(
                    key: const ValueKey('repeat-replace-cart'),
                    onPressed: () =>
                        Navigator.pop(dialogContext, _RepeatCartChoice.replace),
                    child: Text('order_repeat_replace'.tr),
                  ),
                ],
              ),
            ) ??
            _RepeatCartChoice.cancel;
        if (choice == _RepeatCartChoice.cancel || !mounted) return;
      }
      final items = await widget.api.reorder(order.id, branchId: branchId);
      if (!mounted) return;
      final next = items.map((item) {
        final configuration = item['configuration'] is Map
            ? Map<String, dynamic>.from(item['configuration'])
            : null;
        final modifiers = item['modifiers'] is List
            ? (item['modifiers'] as List)
                  .whereType<Map>()
                  .map((value) => Map<String, dynamic>.from(value))
                  .toList()
            : <Map<String, dynamic>>[];
        final quantity = num.tryParse('${item['quantity']}') ?? 1;
        final quantityStep =
            num.tryParse('${item['quantityStep']}') ??
            (quantity % 1 != 0 ? 0.001 : 1);
        final id = _asString(item['id']);
        return CartItem(
          id: id,
          cartKey: configuration != null || modifiers.isNotEmpty
              ? CartProvider.configuredCartKey(id, configuration, modifiers)
              : id,
          name: _asString(item['name']),
          price: _asInt(item['price']),
          basePrice: _asInt(item['basePrice'] ?? item['price']),
          imageUrl: repeatProductPhoto(item, order.items),
          configuration: configuration,
          modifiers: modifiers,
          quantity: quantity,
          quantityStep: quantityStep,
          unit: _asString(
            item['unit'],
            fallback: quantityStep < 1 ? 'кг' : 'шт.',
          ),
        );
      }).toList();
      if (next.isEmpty ||
          next.any(
            (item) => item.id.isEmpty || item.price <= 0 || item.quantity <= 0,
          )) {
        throw ApiException('order_repeat_empty'.tr);
      }
      await PendingForteOperationStore.prepareNewCheckout(widget.api);
      if (!mounted) return;
      if (choice == _RepeatCartChoice.merge) {
        cart.mergeItems(next, reconcileMenu: false);
      } else {
        cart.replaceWithItems(next, reconcileMenu: false);
      }
      await cart.persisted;
      await Future.wait([
        prefs.setString('selected_order_type', order.fulfillmentType),
        prefs.setString('selected_bakery_location', branch.displayLabel),
        prefs.setString('selected_bakery_location_id', branch.id),
        prefs.setString(
          'selected_bakery_location_${order.fulfillmentType}',
          branch.displayLabel,
        ),
        prefs.setString(
          'selected_bakery_location_id_${order.fulfillmentType}',
          branch.id,
        ),
      ]);
      await prefs.remove(
        customerPreferenceKey(
          'checkout_preorder_fulfillment',
          widget.api.sessionCacheScope,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text('order_added_to_cart'.tr)));
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: _repeatFailure(error, order, bakery)),
      );
    } finally {
      if (mounted) setState(() => _repeatInFlight.remove(order.id));
    }
  }

  Future<void> _openDetails(CustomerOrder order, {bool? refreshOnOpen, bool fromLink = false}) async {
    final api = widget.api;
    final identity = api.sessionCacheScope;
    bool current() =>
        mounted &&
        api == widget.api &&
        identity == widget.api.sessionCacheScope;
    if (_detailOpen) return;
    _detailOpen = true;
    final key = kIsWeb ? null : _orderDetailKey(api, widget.cacheScope);
    if (key != null) {
      unawaited(
        SharedPreferences.getInstance().then((prefs) async {
          if (current() && _detailOpen) await prefs.setString(key, order.id);
        }),
      );
    }
    final startTracking =
        (kIsWeb && isOrderTrackingRoute(clientRouteNotifier.value, order.id)) ||
        (fromLink && widget.initialTracking && widget.initialOrderId == order.id &&
            order.usesDelivery && !order.isClosed && !order.hasDeliveryResolutionInProgress);
    final needsRefresh = refreshOnOpen ?? _usingOfflineCache;
    try {
      await _pushClientPage(
        Navigator.of(context),
        MaterialPageRoute(
          builder: (_) => OrderDetailsScreen(
            api: api,
            initialOrder: order,
            refreshOnOpen: needsRefresh || startTracking,
            startTracking: startTracking,
            onRepeat: _repeatOrder,
            onOrderChanged: (updated) {
              if (!current()) return;
              setState(() {
                _orders = [
                  for (final item in _orders)
                    if (item.id == updated.id) updated else item,
                ];
              });
            },
          ),
        ),
        orderTrackingRoute(order.id, tracking: startTracking),
        matches: (uri) => _linkedOrderId(uri) == order.id,
        parent: Uri(path: '/orders'),
      );
    } finally {
      _detailOpen = false;
      if (key != null && current()) {
        final prefs = await SharedPreferences.getInstance();
        if (current() && !_detailOpen) await prefs.remove(key);
      }
    }
    if (current()) _ordersLive.request(immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    final barHeight = BulkaLayout.appBarHeight(context);
    final cream = context.bulkaColors.surfaceCream;
    const cocoa = Color(0xFF52260F);
    final filters = <bool?, String>{
      null: 'catalog_view_all'.tr,
      false: 'orders_active'.tr,
      true: 'orders_completed'.tr,
    };
    return Scaffold(
      backgroundColor: cream,
      appBar: _ordersBar(context),
      body: Stack(
        children: [
          Positioned(
            top: -(MediaQuery.paddingOf(context).top + barHeight),
            left: 0,
            right: 0,
            height: MediaQuery.paddingOf(context).top + barHeight + 46,
            child: const _AccountPattern(),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              child: ColoredBox(
                color: cream,
                child: Column(
                  children: [
                    if (_orders.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 610),
                          child: Material(
                            color: const Color(0xFFFFFEFA),
                            borderRadius: BorderRadius.circular(19),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final available =
                                      constraints.maxWidth / filters.length - 8;
                                  double size = 13;
                                  for (final label in filters.values) {
                                    final painter = TextPainter(
                                      text: TextSpan(
                                        text: label,
                                        style: _cashStyle(13, cocoa),
                                      ),
                                      textDirection: Directionality.of(context),
                                      textScaler: MediaQuery.textScalerOf(
                                        context,
                                      ),
                                      maxLines: 1,
                                    )..layout();
                                    if (painter.width * size > available * 13)
                                      size = 13 * available / painter.width;
                                    painter.dispose();
                                  }
                                  return Row(
                                    children: [
                                      for (final entry in filters.entries)
                                        Expanded(
                                          child: Semantics(
                                            selected:
                                                _closedFilter == entry.key,
                                            button: true,
                                            child: AnimatedContainer(
                                              duration: BulkaMotion.duration(
                                                context,
                                                BulkaMotion.standard,
                                              ),
                                              curve: Curves.easeOut,
                                              decoration: BoxDecoration(
                                                color:
                                                    _closedFilter == entry.key
                                                    ? const Color(0xFFFFC435)
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(15),
                                              ),
                                              child: Material(
                                                color: Colors.transparent,
                                                child: InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(15),
                                                  onTap: () => setState(
                                                    () => _closedFilter =
                                                        entry.key,
                                                  ),
                                                  child: Container(
                                                    constraints:
                                                        const BoxConstraints(
                                                          minHeight: 44,
                                                        ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 4,
                                                          vertical: 8,
                                                        ),
                                                    alignment: Alignment.center,
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        entry.value,
                                                        style: _cashStyle(
                                                          size,
                                                          cocoa,
                                                          _closedFilter ==
                                                                  entry.key
                                                              ? FontWeight.w700
                                                              : FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_refreshInFlight && !_loading)
                      const BulkaLoading.wide(),
                    if (_usingOfflineCache && !_refreshInFlight)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                        child: _OrderNotice(
                          icon: Icons.wifi_off_rounded,
                          text: 'orders_offline_cache'.tr,
                          color: context.bulkaColors.warning,
                        ),
                      ),
                    if (_paymentReturnNotice == PaymentReturnNotice.cancelled)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                        child: _PaymentCancellationNotice(
                          onDismiss: () =>
                              setState(() => _paymentReturnNotice = null),
                          onBackToCart: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    if (_partial && !_refreshInFlight && _orders.isNotEmpty)
                      TextButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          AppLang.current == 'kk'
                              ? 'Кейбір тапсырыстар жүктелмеді. Қайталау'
                              : 'Часть заказов не загрузилась. Повторить',
                        ),
                      ),
                    Expanded(child: _buildContent()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_loading) {
      return const Center(child: BulkaLoading(color: _bulkaYellow));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 58, color: _almond),
              const SizedBox(height: 16),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              OutlinedButton(onPressed: _load, child: Text('orders_retry'.tr)),
            ],
          ),
        ),
      );
    }
    if (_orders.isEmpty) return const _OrdersEmptyState();
    // Preserve chronological order across active and completed purchases.
    final visible =
        _orders
            .where((o) => _closedFilter == null || o.isClosed == _closedFilter)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final days = [
      for (final order in visible)
        DateUtils.dateOnly(order.createdAt.toLocal()),
    ];
    String label(DateTime date) {
      if (date == today) return 'checkout_today'.tr;
      if (date == yesterday) return staffText('Вчера', 'Кеше', 'Yesterday');
      return _historyDay(date);
    }

    final more =
        (_closedFilter != true && _moreActive) ||
        (_closedFilter != false && _moreCompleted);
    if (visible.isEmpty && !more) {
      return Center(
        child: Text(
          _closedFilter == false
              ? staffText(
                  'Нет активных заказов',
                  'Белсенді тапсырыстар жоқ',
                  'No active orders',
                )
              : staffText(
                  'Пока нет завершённых покупок',
                  'Аяқталған сатып алулар жоқ',
                  'No completed purchases yet',
                ),
          textAlign: TextAlign.center,
          style: _cashStyle(14, context.bulkaColors.mutedText),
        ),
      );
    }
    return BulkaRefresh(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        key: ValueKey(_closedFilter),
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
        itemCount: visible.length + (more ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 9),
        itemBuilder: (_, index) => index == visible.length
            ? OutlinedButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: _loadingMore
                    ? const SizedBox.square(
                        dimension: 20,
                        child: BulkaLoading(),
                      )
                    : Text(
                        staffText('Показать ещё', 'Тағы көрсету', 'Show more'),
                      ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (index == 0 || days[index] != days[index - 1])
                    Padding(
                      padding: const EdgeInsets.fromLTRB(3, 0, 0, 5),
                      child: Semantics(
                        header: true,
                        child: Text(
                          label(days[index]),
                          style: _cashStyle(15, const Color(0xFF52260F)),
                        ),
                      ),
                    ),
                  _CustomerOrderCard(
                    order: visible[index],
                    onRepeat: () => _repeatOrder(visible[index]),
                    onOpen: () => _openDetails(visible[index]),
                    repeatLoading: _repeatInFlight.contains(visible[index].id),
                  ),
                ],
              ),
      ),
    );
  }
}

const _cancelInk = Color(0xFFAD493C);
const _refundInk = Color(0xFF197352);
const _waitingInk = Color(0xFF89510D);

bool _hasRefund(CustomerOrder order) =>
    order.paymentStatus == 'refunded' || order.refundStatus?.isNotEmpty == true;

class _RefundView {
  const _RefundView(this.order);
  final CustomerOrder order;

  String get stage =>
      order.paymentStatus == 'refunded' && order.refundStatus != 'partial'
      ? 'succeeded'
      : (order.refundStatus ?? 'processing');
  bool get sent => stage == 'succeeded' || stage == 'partial';
  bool get card => order.paymentProvider == 'forte';
  bool get account => order.paymentProvider == 'personal_account';
  Color get color => sent
      ? _refundInk
      : stage == 'failed'
      ? _cancelInk
      : _waitingInk;
  IconData get icon => switch (stage) {
    'failed' => Icons.error_outline_rounded,
    'unknown' => Icons.sync_rounded,
    _ => sent ? Icons.check_rounded : Icons.hourglass_top_rounded,
  };
  String get title => switch (stage) {
    'partial' => staffText(
      'Частичный возврат',
      'Ішінара қайтарым',
      'Partial refund',
    ),
    'succeeded' =>
      card
          ? staffText('Возврат на карту', 'Картаға қайтарым', 'Card refund')
          : account
          ? staffText(
              'Возврат на личный счёт',
              'Жеке шотқа қайтарым',
              'Account refund',
            )
          : 'payment_status_refunded'.tr,
    'failed' => 'refund_stage_attention'.tr,
    'unknown' => 'refund_stage_checking'.tr,
    _ => 'refund_stage_processing'.tr,
  };
  String get hint => switch (stage) {
    'failed' => 'refund_stage_attention_hint'.tr,
    'unknown' => 'refund_stage_checking_hint'.tr,
    _ =>
      sent
          ? card
                ? 'orders_card_refund_notice'.tr
                : 'orders_original_payment_refund_notice'.tr
          : 'refund_stage_processing_hint'.tr,
  };
  int? get amount => sent
      ? order.refundAmount ?? (stage == 'succeeded' ? order.amount : null)
      : null;
}

class _RefundLine extends StatelessWidget {
  const _RefundLine(this.order);
  final CustomerOrder order;
  @override
  Widget build(BuildContext context) {
    final view = _RefundView(order);
    final cancelled = order.orderStatus == 'cancelled';
    Widget dot(String label, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: _cashStyle(12, color))),
      ],
    );
    return Wrap(
      spacing: 6,
      runSpacing: 7,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (cancelled) dot('order_status_cancelled'.tr, _cancelInk),
        if (_hasRefund(order))
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cancelled)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: _cancelInk,
                  ),
                ),
              Flexible(child: dot(view.title, view.color)),
            ],
          ),
      ],
    );
  }
}

class _RefundProgressCard extends StatelessWidget {
  const _RefundProgressCard({required this.order});
  final CustomerOrder order;

  @override
  Widget build(BuildContext context) {
    final view = _RefundView(order);
    final amount = view.amount;
    final reason = customerOrderCancellationReason(order);
    final refund = _hasRefund(order);
    Widget event({
      required IconData icon,
      required Color color,
      required String label,
      required String hint,
      bool connect = false,
      bool cancellation = false,
    }) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: .11),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                if (connect)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: const Color(0xFFFFCE56),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 2, bottom: connect ? 16 : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(label, style: _cashStyle(14, _detailInk)),
                        ),
                        if (!cancellation && amount != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                '${_formatCartMoney(amount)} ₸',
                                textAlign: TextAlign.right,
                                style: _cashStyle(16, color),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (hint.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          hint,
                          key: cancellation
                              ? const ValueKey('order-cancellation-reason')
                              : null,
                          style: _cashStyle(
                            12,
                            context.bulkaColors.mutedText,
                            FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Semantics(
      container: true,
      liveRegion: true,
      child: _DetailCard(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (order.orderStatus == 'cancelled')
              event(
                icon: Icons.close_rounded,
                color: _cancelInk,
                label: staffText(
                  'Заказ отменён',
                  'Тапсырыс тоқтатылды',
                  'Order cancelled',
                ),
                hint: reason,
                connect: refund,
                cancellation: true,
              ),
            if (refund)
              event(
                icon: view.icon,
                color: view.color,
                label: view.card && view.stage == 'succeeded'
                    ? staffText(
                        'Возврат отправлен на карту',
                        'Қайтарым картаға жіберілді',
                        'Refund sent to card',
                      )
                    : view.title,
                hint: view.card && view.stage == 'succeeded'
                    ? staffText(
                        'Срок зачисления зависит от банка.',
                        'Ақшаның түсу мерзімі банкке байланысты.',
                        'Timing depends on your bank.',
                      )
                    : view.hint,
              ),
          ],
        ),
      ),
    );
  }
}

class _PaymentCancellationNotice extends StatelessWidget {
  const _PaymentCancellationNotice({
    required this.onDismiss,
    required this.onBackToCart,
  });

  final VoidCallback onDismiss;
  final VoidCallback onBackToCart;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final title = 'payment_cancelled_title'.tr;
    final description = 'payment_cancelled_explanation'.tr;
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title. $description',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
        decoration: BoxDecoration(
          color: colors.warning.withValues(alpha: .11),
          borderRadius: BorderRadius.circular(BulkaRadii.control),
          border: Border.all(color: colors.warning.withValues(alpha: .55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.warning.withValues(alpha: .18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.info_outline_rounded,
                    color: colors.warning,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontFamily: _headingFont,
                            fontSize: BulkaTypeScale.titleSmall,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: TextStyle(
                            color: colors.mutedText,
                            fontSize: BulkaTypeScale.bodySmall,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('payment-cancel-notice-dismiss'),
                  onPressed: onDismiss,
                  tooltip: 'payment_cancelled_dismiss'.tr,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 52, top: 8, right: 8),
              child: TextButton.icon(
                onPressed: onBackToCart,
                icon: const Icon(Icons.shopping_bag_outlined),
                label: Text('payment_back_cart'.tr),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrdersEmptyState extends StatelessWidget {
  const _OrdersEmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 142,
              height: 142,
              decoration: const BoxDecoration(
                color: _lightCardHighlight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                size: 68,
                color: _almond,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'orders_empty_title'.tr,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: _headingFont,
                fontSize: BulkaTypeScale.titleLarge,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'orders_empty_sub'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.bulkaColors.mutedText,
                fontSize: BulkaTypeScale.body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerOrderCard extends StatelessWidget {
  const _CustomerOrderCard({
    required this.order,
    required this.onRepeat,
    required this.onOpen,
    required this.repeatLoading,
  });
  final CustomerOrder order;
  final VoidCallback onRepeat;
  final VoidCallback onOpen;
  final bool repeatLoading;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    const cocoa = Color(0xFF52260F);
    final active = !order.isClosed;
    final type = order.fulfillmentType;
    final location = order.purchaseBranchName;
    final image = order.items
        .map((item) => _asString(item['imageUrl'] ?? item['image_url']))
        .where((s) => s.isNotEmpty)
        .firstOrNull;
    final date = order.createdAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final time = '${two(date.hour)}:${two(date.minute)}';
    final muted = _cashStyle(12, colors.mutedText, FontWeight.w500);
    final number = order.number > 0
        ? Text(
            '№${order.number}',
            key: ValueKey('customer-order-number-${order.id}'),
            semanticsLabel: 'order_details_title'.trArgs({
              'number': order.number,
            }),
            style: _cashStyle(14, cocoa),
          )
        : const SizedBox.shrink();
    final amount = Text(
      '${_formatCartMoney(order.amount)} ₸',
      style: _cashStyle(17, cocoa),
    );
    final paymentIssue = order.paymentStatus != 'paid';
    final stage = switch (order.orderStatus) {
      'accepted' => 1,
      'preparing' => 2,
      'ready' => 3,
      _ => 0,
    };
    final track =
        active &&
        !paymentIssue &&
        stage > 0 &&
        !order.hasDeliveryResolutionInProgress &&
        !const {'picked_up', 'en_route'}.contains(order.deliveryStatus);
    final preparing = track && stage == 2;
    final label = preparing
        ? staffText('Готовим заказ', 'Дайындалуда', 'Preparing your order')
        : customerOrderStatusLabel(order);
    return Material(
      key: ValueKey('customer-order-${order.id}'),
      color: const Color(0xFFFFFEFA),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: active
            ? const BorderSide(color: Color(0xFFF4D689))
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 12, 12, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (active) ...[
                Row(
                  children: [
                    Expanded(child: Text(label, style: _cashStyle(18, cocoa))),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 105),
                      child: number,
                    ),
                  ],
                ),
                if (track)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, text) in [
                          'order_status_accepted'.tr,
                          staffText('Готовим', 'Дайындау', 'Preparing'),
                          'order_status_ready'.tr,
                        ].indexed)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: i < stage
                                          ? const Color(0xFFFFBC10)
                                          : const Color(0xFFF3EBDE),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    text,
                                    textAlign: TextAlign.center,
                                    style: _cashStyle(
                                      11,
                                      i == stage - 1 ? cocoa : colors.mutedText,
                                      i == stage - 1
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                const Divider(height: 24, color: Color(0xFFF2E8DE)),
              ] else ...[
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox.square(
                        dimension: 52,
                        child: ColoredBox(
                          color: const Color(0xFFFFF0CE),
                          child: image == null
                              ? const Icon(
                                  Icons.shopping_bag_outlined,
                                  color: cocoa,
                                )
                              : _NetworkImage(
                                  url: image,
                                  photo: true,
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (order.number > 0) number,
                          const SizedBox(height: 4),
                          Text(time, style: muted),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(fit: BoxFit.scaleDown, child: amount),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (active)
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: cocoa,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  location.isEmpty
                                      ? 'orders_branch_unknown'.tr
                                      : location,
                                  style: _cashStyle(13, cocoa, FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                        if (active) const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 3,
                          children: [
                            Text('order_$type'.tr, style: muted),
                            Text('·', style: muted),
                            Text(
                              active
                                  ? '${_formatCartMoney(order.amount)} ₸'
                                  : location.isEmpty
                                  ? 'orders_branch_unknown'.tr
                                  : location,
                              style: muted,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!active && type != 'preorder')
                    IconButton(
                      tooltip: 'order_repeat'.tr,
                      onPressed: repeatLoading ? null : onRepeat,
                      icon: CircleAvatar(
                        radius: 17,
                        backgroundColor: const Color(0xFFFFEDBE),
                        child: repeatLoading
                            ? const SizedBox.square(
                                dimension: 16,
                                child: BulkaLoading(),
                              )
                            : const Icon(
                                Icons.replay_rounded,
                                size: 19,
                                color: cocoa,
                              ),
                      ),
                    ),
                  if (active)
                    const Icon(Icons.chevron_right_rounded, color: cocoa),
                ],
              ),
              if (order.orderStatus == 'cancelled' || _hasRefund(order))
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: _RefundLine(order),
                ),
              if ((paymentIssue && order.paymentStatus != 'refunded') ||
                  (active &&
                      order.usesDelivery &&
                      !order.hasDeliveryResolutionInProgress)) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (order.usesDelivery &&
                        !order.isClosed &&
                        !order.hasDeliveryResolutionInProgress)
                      _OrderStateChip(
                        icon: Icons.delivery_dining_outlined,
                        label: 'delivery_status_${order.deliveryStatus}'.tr,
                        color: colors.brandBrown,
                      ),
                    if (paymentIssue && order.paymentStatus != 'refunded')
                      _OrderStateChip(
                        icon: Icons.payments_outlined,
                        label: 'payment_status_${order.paymentStatus}'.tr,
                        color: _errorRed,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderStateChip extends StatelessWidget {
  const _OrderStateChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 36),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(BulkaRadii.control),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: _headingFont,
              color: color,
              fontSize: BulkaTypeScale.caption,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class _OrderInfoRow extends StatelessWidget {
  const _OrderInfoRow({
    required this.label,
    required this.value,
    this.strong = false,
  });
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _repeatFailure(Object error, CustomerOrder order, String? branch) {
  final raw = error is ApiException ? error.message.trim() : '';
  for (final key in [
    'order_repeat_choose_branch',
    'order_repeat_branch_unavailable',
    'order_repeat_empty',
    'forte_payment_pending_hint',
    'error_network',
  ]) {
    if (raw == key.tr) return Text(key.tr);
  }
  if (raw == 'Филиал больше недоступен')
    return Text('order_repeat_branch_unavailable'.tr);
  if (raw == 'Заказ не найден')
    return Text(
      staffText(
        'Заказ не найден. Обновите список покупок.',
        'Тапсырыс табылмады. Сатып алу тізімін жаңартыңыз.',
        'Order not found. Refresh your purchases.',
      ),
    );
  if (raw == 'В заказе нет доступных позиций')
    return Text('order_repeat_empty'.tr);
  final unavailable = RegExp(
    r'^«(.{1,160})» сейчас недоступен$',
  ).firstMatch(raw);
  final stock = RegExp(
    r'^Недостаточно товара «(.{1,160})»\. Доступно: (\d+(?:\.\d+)?)$',
  ).firstMatch(raw);
  if (unavailable != null ||
      stock != null ||
      raw == 'Товар недоступен в выбранной точке' ||
      raw.startsWith('Один из товаров больше недоступен')) {
    final product = unavailable?.group(1) ?? stock?.group(1);
    final item =
        order.items.where((it) => it['name'] == product).firstOrNull ??
        (order.items.length == 1 ? order.items.first : null);
    final name = item == null
        ? product
        : localizedOrderItemName(item).split('\n').first;
    final label = name == null || name.isEmpty
        ? staffText('Одного из товаров', 'Тауарлардың бірі', 'An item')
        : '«$name»';
    final place = branch == null || branch.isEmpty
        ? staffText(
            'В выбранной пекарне',
            'Таңдалған наубайханада',
            'At this bakery',
          )
        : '«$branch»';
    if (stock != null && double.parse(stock.group(2)!) > 0) {
      final count = stock.group(2);
      return Text(
        staffText(
          '$label — доступно только $count. Выберите меньшее количество в меню.',
          '$label — тек $count бар. Мәзірден азырақ таңдаңыз.',
          'Only $count available for $label. Select a smaller quantity.',
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          staffText(
            '$label сейчас нет в продаже',
            '$label қазір қолжетімсіз',
            '$label is unavailable',
          ),
        ),
        const SizedBox(height: 4),
        Text(
          staffText(
            '$place. Выберите другой товар или смените пекарню.',
            '$place. Басқа тауарды немесе наубайхананы таңдаңыз.',
            '$place. Choose another item or bakery.',
          ),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Color(0xFF725544),
          ),
        ),
      ],
    );
  }
  final localized = localizeErrorMessage(error);
  if (localized != 'error_generic'.tr) return Text(localized);
  return Text(
    staffText(
      'Не удалось повторить заказ. Проверьте состав и цены в меню.',
      'Тапсырысты қайталау мүмкін болмады. Мәзірден құрамы мен бағасын тексеріңіз.',
      'Could not repeat this order. Check items and prices in the menu.',
    ),
  );
}

AppBar _ordersBar(BuildContext context,{VoidCallback? back}){const cocoa=Color(0xff52260f);final barHeight=BulkaLayout.appBarHeight(context); return AppBar(leading: back == null ? null : BackButton(onPressed:back),
        toolbarHeight: barHeight,
        centerTitle: true,
        foregroundColor: cocoa,
        backgroundColor: const Color(0xFFFFBC10),
        flexibleSpace: const SizedBox.expand(child: _AccountPattern()),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: _BulkaPageTitle('orders_title'.tr, color: cocoa),
        actions: const [SizedBox(width: BulkaLayout.appBarSideSlot)],
       );
}
