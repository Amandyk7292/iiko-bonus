part of '../main.dart';

Uri orderTrackingRoute(String id, {bool tracking = true}) => Uri(
  path: '/orders',
  queryParameters: {'id': id, if (tracking) 'track': '1'},
);

bool isOrderTrackingRoute(Uri uri, String id) =>
    _linkedOrderId(uri) == id && uri.queryParameters['track'] == '1';

class OrderDetailsScreen extends StatefulWidget {
  const OrderDetailsScreen({
    required this.api,
    required this.initialOrder,
    required this.onRepeat,
    this.onReview,
    required this.onOrderChanged,
    this.refreshOnOpen = true,
    this.startTracking = false,
    super.key,
  });

  final BulkaApiClient api;
  final CustomerOrder initialOrder;
  final Future<void> Function(CustomerOrder order) onRepeat;
  final Future<void> Function(CustomerOrder order)? onReview;
  final ValueChanged<CustomerOrder> onOrderChanged;
  final bool refreshOnOpen;
  final bool startTracking;

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen>
    with WidgetsBindingObserver {
  late CustomerOrder _order;
  final YandexMapController _mapController = YandexMapController();
  final GlobalKey _trackingMapKey = GlobalKey();
  late final _LiveRefresh _live;
  bool _visible = true;
  bool _refreshing = false;
  Future<void>? _reloadFuture;
  bool _cancellationLoading = false;
  bool _repeatLoading = false;
  late bool _hasFreshSnapshot;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _order = widget.initialOrder;
    if (widget.startTracking && _order.usesDelivery && !_order.isClosed) {
      _trackingOpen = true;
      _updateTrackingClock();
    }
    _hasFreshSnapshot = !widget.refreshOnOpen;
    WidgetsBinding.instance.addObserver(this);
    _live = _LiveRefresh(
      widget.api,
      {
        'order.created',
        'order.updated',
        'delivery.updated',
        'order.customer_arrived',
        'locations',
      },
      _reload,
      busy: () => _refreshing,
      active: () => mounted && _visible,
      fallbackInterval: const Duration(seconds: 15),
    );
    if (widget.refreshOnOpen) unawaited(_reload());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _trackingClock?.cancel();
    _live.dispose();
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    if (visible && !_visible) _live.request(immediate: true);
    _visible = visible;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _live.request(immediate: true);
  }

  Future<void> _reload() =>
      _reloadFuture ??= _fetchOrder().whenComplete(() => _reloadFuture = null);

  Future<void> _fetchOrder() async {
    final api = widget.api;
    final identity = api.sessionCacheScope;
    _refreshing = true;
    try {
      final updated = await api.getCustomerOrder(_order.id);
      if (mounted &&
          api == widget.api &&
          identity == widget.api.sessionCacheScope) {
        setState(() {
          _order = updated;
          _hasFreshSnapshot = true;
          _now = DateTime.now();
        });
        widget.onOrderChanged(updated);
        unawaited(OrderLiveStatus.sync(updated));
      }
    } catch (_) {
      // Keep the last realtime snapshot visible while the connection recovers.
    } finally {
      _refreshing = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _callCourier() async {
    final phone = _order.courier?.phone.trim() ?? '';
    if (phone.isEmpty) return;
    final opened = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text('order_call_unavailable'.tr)));
    }
  }

  Future<void> _openSupport() =>
      openBulkaSupportWhatsApp(context, orderNumber: _order.number);

  Future<void> _copyTrackingLink() async {
    final url = Uri.https(
      'bulka.com.kz',
      '/',
    ).resolveUri(orderTrackingRoute(_order.id));
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: url.toString()));
      message = staffText(
        'Ссылка скопирована. Откройте её в своём аккаунте Bulka.',
        'Сілтеме көшірілді. Оны өз Bulka аккаунтыңызда ашыңыз.',
        'Link copied. Open it in your Bulka account.',
      );
    } catch (_) {
      message = staffText(
        'Не удалось скопировать ссылку',
        'Сілтемені көшіру мүмкін болмады',
        'Could not copy link',
      );
    }
    if (mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text(message)));
  }

  bool _trackingOpen = false;
  Timer? _trackingClock;
  void _setTracking(bool show) {
    setState(() {
      _trackingOpen = show;
      _now = DateTime.now();
    });
    _updateTrackingClock();
    if (kIsWeb && _linkedOrderId(clientRouteNotifier.value) == _order.id) {
      publishClientRoute(
        orderTrackingRoute(_order.id, tracking: show),
        replace: true,
      );
    }
    if (show && widget.refreshOnOpen) unawaited(_reload());
  }

  void _updateTrackingClock() {
    _trackingClock?.cancel();
    if (_trackingOpen) {
      _trackingClock = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted && _visible) setState(() => _now = DateTime.now());
      });
    }
  }

  Widget _trackingScreen(List<YandexTrackingPoint> points) {
    final courier = _order.courier;
    final updated = courier?.locationUpdatedAt;
    final hasGps = points.any((p) => p.kind == 'courier');
    final fresh =
        hasGps && updated != null && _now.difference(updated).inSeconds <= 120;
    final moving = const {
      'picked_up',
      'en_route',
      'in_transit',
    }.contains(_order.deliveryStatus);
    final destination = _order.deliveryAddress;
    final minutes = _deliveryMinutes(_order, _now);
    final eta = minutes.isNotEmpty
        ? minutes
        : _order.etaMaxAt != null || _order.estimatedDeliveryAt != null
        ? _etaText.split(' · ').first
        : 'order_eta_calculating'.tr;
    final status = courier == null
        ? 'order_tracking_waiting'.tr
        : !hasGps
        ? 'order_tracking_no_gps'.tr
        : !fresh
        ? 'order_tracking_stale'.tr
        : 'order_location_updated'.trArgs({'time': _clockLabel(updated)});
    final mapPoints = points
        .map(
          (p) => YandexTrackingPoint(
            kind: p.kind,
            point: p.point,
            label: p.label,
            address: p.address,
            showRoute: p.kind == 'courier' && fresh && moving,
          ),
        )
        .toList();
    const ink = Color(0xff51270e),
        gold = Color(0xffffca3e),
        paper = Color(0xfffffdf9);
    final height = MediaQuery.sizeOf(context).height;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _setTracking(false);
      },
      child: Scaffold(
        backgroundColor: const Color(0xffeee9df),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) => Stack(
                    fit: StackFit.expand,
                    children: [
                      OrderTrackingMap(
                        points: mapPoints,
                        controller: _mapController,
                        expanded: true,
                      ),
                      Positioned(
                        top: 12,
                        left: 12,
                        right: 12,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _TrackingControl(
                              BackButton(onPressed: () => _setTracking(false)),
                            ),
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: _TrackingControl(
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 11,
                                    ),
                                    child: Text(
                                      'review_order_number'.trArgs({
                                        'number': _order.number.toString(),
                                      }),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _cashStyle(16, ink),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            _TrackingControl(
                              IconButton(
                                onPressed: _copyTrackingLink,
                                icon: const Icon(Icons.copy_rounded),
                                tooltip: staffText(
                                  'Скопировать ссылку на карту',
                                  'Карта сілтемесін көшіру',
                                  'Copy tracking link',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (bounds.maxHeight > 130)
                        Positioned(
                          bottom: 16,
                          right: 12,
                          child: Column(
                            children: [
                              if (bounds.maxHeight > 240) ...[
                                _TrackingControl(
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: staffText(
                                          'Приблизить',
                                          'Жақындату',
                                          'Zoom in',
                                        ),
                                        icon: const Icon(Icons.add_rounded),
                                        onPressed: () =>
                                            _mapController.zoomBy(1),
                                      ),
                                      IconButton(
                                        tooltip: staffText(
                                          'Отдалить',
                                          'Алыстату',
                                          'Zoom out',
                                        ),
                                        icon: const Icon(Icons.remove_rounded),
                                        onPressed: () =>
                                            _mapController.zoomBy(-1),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                              _TrackingControl(
                                IconButton(
                                  tooltip: 'order_map_show_all'.tr,
                                  onPressed: _mapController.fitTrackingPoints,
                                  icon: const Icon(
                                    Icons.center_focus_strong_rounded,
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
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: paper,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(color: Color(0x14000000), blurRadius: 16),
                  ],
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: height * .46),
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: const Color(0xffe8dfd5),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Text(
                                _deliveryHeadline(_order),
                                style: _cashStyle(19, ink),
                              ),
                              Text(
                                eta,
                                style: _cashStyle(
                                  minutes.isEmpty ? 16 : 24,
                                  ink,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0.0,
                              end: OrderLiveStatus._progress(_order) * 7,
                            ),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 750),
                            curve: Curves.easeOutCubic,
                            builder: (context, stage, _) => Row(
                              children: [
                                for (var i = 0; i < 7; i++)
                                  Expanded(
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: Color.lerp(
                                          const Color(0xffeee8df),
                                          gold,
                                          (stage - i).clamp(0.0, 1.0),
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (!fresh) ...[
                            const SizedBox(height: 10),
                            Text(
                              status,
                              style: const TextStyle(
                                color: Color(0xff735844),
                                fontSize: 13,
                              ),
                            ),
                          ],
                          if (courier != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: ColoredBox(
                                      color: const Color(0xffffedc3),
                                      child: Image.asset(
                                        'assets/order/delivery-courier.webp',
                                        width: 50,
                                        height: 50,
                                        excludeFromSemantics: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          courier.name,
                                          style: _cashStyle(16, ink),
                                        ),
                                        if (courier.vehicle?.isNotEmpty == true)
                                          Text(
                                            courier.vehicle!,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: ink,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (courier.phone.trim().isNotEmpty)
                                    IconButton.filled(
                                      tooltip: 'order_call_courier'.tr,
                                      onPressed: _callCourier,
                                      style: IconButton.styleFrom(
                                        backgroundColor: gold,
                                        foregroundColor: ink,
                                        minimumSize: const Size(48, 48),
                                        shape: const CircleBorder(),
                                      ),
                                      icon: const Icon(Icons.phone_outlined),
                                    ),
                                ],
                              ),
                            ),
                          if (destination != null) ...[
                            const Divider(height: 26),
                            InkWell(
                              onTap: () {
                                for (final p in points) {
                                  if (p.kind == 'recipient') {
                                    _mapController.move(p.point, 17);
                                    return;
                                  }
                                }
                                _mapController.fitTrackingPoints();
                              },
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    color: ink,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          destination.title.isEmpty
                                              ? 'order_map_recipient'.tr
                                              : destination.title,
                                          style: _cashStyle(15, ink),
                                        ),
                                        Text(
                                          [
                                            localDeliveryLine(
                                              destination.location.fullAddress,
                                            ),
                                            if (destination.house.isNotEmpty)
                                              '${'house_label'.tr} ${destination.house}',
                                            if ((destination.entrance ?? '')
                                                .isNotEmpty)
                                              '${'entrance_label'.tr} ${destination.entrance}',
                                          ].where((e) => e.isNotEmpty).join(' · '),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: ink,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _cancelOrder() async {
    if (_cancellationLoading || !_hasFreshSnapshot || !_order.canCancel) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (dialogContext) => BulkaActionDialog(
        title: Text('order_cancel_title'.tr),
        content: Text('order_cancel_body'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('cancel_btn'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: _errorRed),
            child: Text('order_cancel_confirm'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _cancellationLoading = true);
    try {
      final updated = await widget.api.cancelCustomerOrder(_order.id);
      if (!mounted) return;
      setState(() => _order = updated);
      widget.onOrderChanged(updated);
      unawaited(OrderLiveStatus.sync(updated));
      await BulkaMotion.confirm();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('order_cancel_success'.tr)));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(
          content: Text(
            localizeErrorMessage(error, fallbackKey: 'order_cancel_error'),
          ),
        ),
      );
      await _reload();
    } finally {
      if (mounted) setState(() => _cancellationLoading = false);
    }
  }

  Future<void> _repeatOrder() async {
    if (_repeatLoading) return;
    setState(() => _repeatLoading = true);
    try {
      await widget.onRepeat(_order);
    } finally {
      if (mounted) setState(() => _repeatLoading = false);
    }
  }

  String _formatDateTime(DateTime value) {
    return formatUiDateTime(context, value);
  }

  String _clockLabel(DateTime value) {
    return formatUiTime(context, value);
  }

  String get _etaConfidenceText {
    if (_order.hasDeliveryResolutionInProgress) return '';
    final confidence = _order.etaConfidence;
    if (!const {'low', 'medium', 'high'}.contains(confidence)) return '';
    return 'order_eta_confidence_$confidence'.tr;
  }

  String get _etaText {
    if (_order.hasDeliveryResolutionInProgress) return '';
    final readyForPickup =
        !_order.usesDelivery && _order.orderStatus == 'ready';
    final minimum = _order.etaMinAt?.toLocal();
    final maximum = _order.etaMaxAt?.toLocal();
    if (minimum != null && maximum != null) {
      final maximumDifference = maximum.difference(_now);
      if (maximumDifference.isNegative) {
        return readyForPickup
            ? 'order_eta_ready'.tr
            : 'order_eta_clarifying'.tr;
      }
      final minimumMinutes = max(1, minimum.difference(_now).inMinutes);
      final maximumMinutes = max(minimumMinutes, maximumDifference.inMinutes);
      final remaining = maximumMinutes <= 180
          ? 'order_eta_range_minutes'.trArgs({
              'min': minimumMinutes,
              'max': maximumMinutes,
            })
          : 'order_eta_window'.trArgs({
              'min': _formatDateTime(minimum),
              'max': _formatDateTime(maximum),
            });
      if (maximumMinutes > 180) return remaining;
      return '$remaining · ${_clockLabel(minimum)}–${_clockLabel(maximum)}';
    }
    final eta = _order.eta;
    if (eta == null) {
      final minutes = _order.preparationMinutes;
      return minutes == null
          ? 'order_eta_calculating'.tr
          : 'order_eta_minutes'.trArgs({'minutes': minutes});
    }
    final difference = eta.toLocal().difference(_now);
    if (difference.isNegative) {
      return readyForPickup ? 'order_eta_ready'.tr : 'order_eta_clarifying'.tr;
    }
    final totalMinutes = max(1, difference.inMinutes);
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    final remaining = hours > 0
        ? 'order_eta_hours_minutes'.trArgs({'hours': hours, 'minutes': minutes})
        : 'order_eta_minutes'.trArgs({'minutes': minutes});
    return '$remaining · ${_formatDateTime(eta)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    if (_order.isClosed) {
      return _PurchaseSummary(
        api: widget.api,
        order: _order,
        onRepeat: _repeatOrder,
        repeatLoading: _repeatLoading,
        onSupport: () => unawaited(_openSupport()),
      );
    }
    final courier = _order.courier;
    final providerStatus = _order.providerDeliveryStatus ?? '';
    final trackingInterrupted =
        providerStatus.startsWith('cancelled') ||
        const [
          'failed',
          'estimating_failed',
          'performer_not_found',
          'returned',
          'returned_finish',
        ].contains(providerStatus);
    final hasCourierPoint =
        courier?.latitude != null && courier?.longitude != null;
    final updatedAt = courier?.locationUpdatedAt;
    final trackingMessage = _order.isClosed
        ? 'order_tracking_finished'.tr
        : trackingInterrupted
        ? 'order_tracking_interrupted'.tr
        : courier == null
        ? 'order_tracking_waiting'.tr
        : !hasCourierPoint
        ? 'order_tracking_no_gps'.tr
        : updatedAt == null || _now.difference(updatedAt).inSeconds > 120
        ? 'order_tracking_stale'.tr
        : null;
    final trackingPoints = orderTrackingPoints(
      _order,
      includeCourier: !trackingInterrupted,
    );
    if (_trackingOpen &&
        !trackingInterrupted &&
        !_order.hasDeliveryResolutionInProgress &&
        trackingPoints.isNotEmpty) {
      return _trackingScreen(trackingPoints);
    }
    return _OrderPage(
      order: _order,
      action: IconButton(
        onPressed: _refreshing ? null : _reload,
        tooltip: 'orders_refresh'.tr,
        icon: _refreshing
            ? const SizedBox.square(dimension: 20, child: BulkaLoading())
            : const Icon(Icons.refresh_rounded),
      ),
      bottom: FilledButton.icon(
        onPressed: () => unawaited(_openSupport()),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: _detailInk,
          backgroundColor: const Color(0xFFFFF0C9),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(Icons.support_agent_rounded),
        label: Text('order_support'.tr, style: _cashStyle(15, _detailInk)),
      ),
      body: BulkaRefresh(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 15, 14, 16),
          children: [
            Semantics(
              liveRegion: true,
              label: [
                '${'order_current_status'.tr}: ${customerOrderStatusLabel(_order)}',
                if (_etaText.isNotEmpty) '${'orders_eta'.tr}: $_etaText',
                if (_etaConfidenceText.isNotEmpty) _etaConfidenceText,
              ].join('. '),
              child: _OrderTimeline(
                order: _order,
                eta: _etaText,
                confidence: _etaConfidenceText,
              ),
            ),
            _OrderBranchCard(_order),
            if (_order.refundStatus?.isNotEmpty == true ||
                _order.paymentStatus == 'refunded') ...[
              const SizedBox(height: 16),
              _RefundProgressCard(order: _order),
            ],
            if (_order.usesDelivery &&
                trackingPoints.isNotEmpty &&
                !trackingInterrupted &&
                !_order.hasDeliveryResolutionInProgress) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _setTracking(true),
                  icon: const Icon(Icons.delivery_dining_rounded),
                  label: Text('orders_track_courier'.tr),
                ),
              ),
            ],
            if (_order.usesDelivery &&
                !_order.hasDeliveryResolutionInProgress) ...[
              const SizedBox(height: 16),
              _OrderSection(
                title: 'order_courier_live'.tr,
                child: Column(
                  children: [
                    if (trackingMessage != null) Text(trackingMessage),
                    if (courier != null && !trackingInterrupted) ...[
                      if (trackingMessage != null) const SizedBox(height: 8),
                      Text(courier.name),
                      if (courier.vehicle?.isNotEmpty == true)
                        Text(courier.vehicle!),
                    ],
                    const SizedBox(height: 12),
                    if (trackingPoints.isNotEmpty)
                      OrderTrackingMap(
                        key: _trackingMapKey,
                        points: trackingPoints,
                        controller: _mapController,
                      ),
                    const SizedBox(height: 12),
                    if (courier != null &&
                        !_order.isClosed &&
                        !trackingInterrupted)
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: courier.phone.trim().isEmpty
                                  ? null
                                  : _callCourier,
                              icon: const Icon(Icons.call_rounded),
                              label: Text('order_call_courier'.tr),
                            ),
                          ),
                          if (trackingPoints.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            IconButton.outlined(
                              onPressed: () => _setTracking(true),
                              tooltip: 'orders_courier_map'.tr,
                              icon: const Icon(Icons.map_outlined),
                            ),
                          ],
                        ],
                      ),
                    if (courier?.locationUpdatedAt != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'order_location_updated'.trArgs({
                            'time': _formatDateTime(
                              courier!.locationUpdatedAt!,
                            ),
                          }),
                          style: TextStyle(
                            color: colors.mutedText,
                            fontSize: BulkaTypeScale.caption,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            _OrderItemsCard(_order),
            const SizedBox(height: 12),
            if (_order.canCancel) ...[
              OutlinedButton.icon(
                onPressed: _cancellationLoading || !_hasFreshSnapshot
                    ? null
                    : _cancelOrder,
                icon: _cancellationLoading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: BulkaLoading(),
                      )
                    : const Icon(Icons.cancel_outlined),
                label: Text('order_cancel_action'.tr),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: _errorRed,
                  side: const BorderSide(color: _errorRed),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_order.receiptUrl?.isNotEmpty == true)
              _OrderActions(order: _order, api: widget.api),
            if (_order.fulfillmentType != 'preorder') ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _repeatLoading ? null : _repeatOrder,
                      icon: _repeatLoading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: BulkaLoading(),
                            )
                          : const Icon(Icons.replay_rounded),
                      label: Text('order_repeat'.tr),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OrderSection extends StatelessWidget {
  const _OrderSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(BulkaRadii.card),
        border: Border.all(
          color: colors.cardBorder,
          width: BulkaStrokes.hairline,
        ),
      ),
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
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _OrderNotice extends StatelessWidget {
  const _OrderNotice({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: text,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(BulkaRadii.control),
        border: Border.all(color: color.withValues(alpha: .42)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: _headingFont,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _OrderTimeline extends StatelessWidget {
  const _OrderTimeline({
    required this.order,
    this.eta = '',
    this.confidence = '',
  });
  final CustomerOrder order;
  final String eta, confidence;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    if (order.orderStatus == 'cancelled')
      return _OrderNotice(
        icon: Icons.cancel_outlined,
        text: customerOrderStatusLabel(order),
        color: colors.danger,
      );
    if (order.hasDeliveryResolutionInProgress)
      return _OrderNotice(
        icon: Icons.pending_actions_rounded,
        text: customerOrderStatusLabel(order),
        color: colors.brandBrown,
      );
    final closed = order.isClosed;
    final moving =
        order.usesDelivery &&
        const {'picked_up', 'en_route'}.contains(order.deliveryStatus);
    final ready = order.orderStatus == 'ready' || moving || closed;
    final pending = order.orderStatus == 'new' && !ready;
    final steps = <({String label, DateTime? at, bool done})>[
      (
        label: staffText(
          'Заказ оформлен',
          'Тапсырыс рәсімделді',
          'Order placed',
        ),
        at: order.createdAt,
        done: true,
      ),
      if (!closed && !ready && !pending)
        (label: customerOrderStatusLabel(order), at: null, done: true),
      (
        label:
            (order.usesDelivery
                    ? 'order_timeline_delivery_ready'
                    : 'order_timeline_ready')
                .tr,
        at: ready ? order.tabletReadyAt : null,
        done: ready,
      ),
      if (order.usesDelivery && !closed)
        (label: 'order_timeline_en_route'.tr, at: null, done: moving),
      (
        label: order.usesDelivery
            ? staffText('Заказ доставлен', 'Тапсырыс жеткізілді', 'Delivered')
            : staffText('Заказ выдан', 'Тапсырыс берілді', 'Collected'),
        at: closed && order.usesDelivery ? order.deliveryConfirmedAt : null,
        done: closed,
      ),
    ];
    final current = steps.lastIndexWhere((s) => s.done);
    final muted = _cashStyle(12, colors.mutedText, FontWeight.w500);
    return _DetailCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, step) in steps.indexed)
            Semantics(
              value: !closed && current == i
                  ? 'order_timeline_current'.tr
                  : step.done
                  ? 'order_timeline_done'.tr
                  : 'order_timeline_waiting'.tr,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        AnimatedContainer(
                          duration: BulkaMotion.duration(
                            context,
                            BulkaMotion.fast,
                          ),
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: step.done
                                ? _detailYellow
                                : const Color(0xFFEFE6DC),
                          ),
                          child: step.done
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: _detailInk,
                                )
                              : null,
                        ),
                        if (i < steps.length - 1)
                          Expanded(
                            child: Container(
                              width: 2,
                              color: steps[i + 1].done
                                  ? const Color(0xFFFFDC83)
                                  : const Color(0xFFEFE6DC),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          bottom: i == steps.length - 1 ? 0 : 14,
                        ),
                        child: Text(
                          step.label,
                          style: _cashStyle(
                            13,
                            step.done ? _detailInk : colors.mutedText,
                            step.done ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (step.at != null)
                      Text(
                        formatUiTime(context, step.at!.toLocal()),
                        style: muted,
                      )
                    else if (!closed && current == i)
                      ExcludeSemantics(
                        child: Text('order_timeline_current'.tr, style: muted),
                      ),
                  ],
                ),
              ),
            ),
          if (eta.isNotEmpty || confidence.isNotEmpty) ...[
            const Divider(height: 22, color: Color(0xFFEFE3D7)),
            if (eta.isNotEmpty)
              ExcludeSemantics(
                child: Text(eta, style: _cashStyle(14, _detailInk)),
              ),
            if (confidence.isNotEmpty)
              ExcludeSemantics(child: Text(confidence, style: muted)),
          ],
        ],
      ),
    );
  }
}
