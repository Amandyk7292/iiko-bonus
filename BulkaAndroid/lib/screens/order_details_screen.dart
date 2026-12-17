part of '../main.dart';

class OrderDetailsScreen extends StatefulWidget {
  const OrderDetailsScreen({
    required this.api,
    required this.initialOrder,
    required this.onRepeat,
    this.onReview,
    required this.onOrderChanged,
    this.refreshOnOpen = true,
    super.key,
  });

  final BulkaApiClient api;
  final CustomerOrder initialOrder;
  final Future<void> Function(CustomerOrder order) onRepeat;
  final Future<void> Function(CustomerOrder order)? onReview;
  final ValueChanged<CustomerOrder> onOrderChanged;
  final bool refreshOnOpen;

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

  Future<void> _openExternalMap() async {
    final courier = _order.courier;
    if (courier?.latitude == null || courier?.longitude == null) return;
    await launchUrl(
      Uri.parse(
        'https://yandex.kz/maps/?pt=${courier!.longitude},${courier.latitude}&z=16&l=map',
      ),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _openDeliveryTracking() async {
    final mapContext = _trackingMapKey.currentContext;
    if (mapContext == null) return;
    await Scrollable.ensureVisible(
      mapContext,
      alignment: 0.04,
      duration: BulkaMotion.duration(
        context,
        const Duration(milliseconds: 260),
      ),
      curve: Curves.easeOutCubic,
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
    final trackingPoints = orderTrackingPoints(
      _order,
      includeCourier: !trackingInterrupted,
    );
    return _OrderPage(
      order: _order,
      action: IconButton(
        onPressed: _refreshing ? null : _reload,
        tooltip: 'orders_refresh'.tr,
        icon: _refreshing
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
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
      body: RefreshIndicator(
        color: colors.brandGold,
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
                  onPressed: _openDeliveryTracking,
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
                    Text(
                      _order.isClosed
                          ? 'order_tracking_finished'.tr
                          : trackingInterrupted
                          ? 'order_tracking_interrupted'.tr
                          : courier == null
                          ? 'order_tracking_waiting'.tr
                          : !hasCourierPoint
                          ? 'order_tracking_no_gps'.tr
                          : courier.locationUpdatedAt == null ||
                                _now
                                        .difference(courier.locationUpdatedAt!)
                                        .inSeconds >
                                    120
                          ? 'order_tracking_stale'.tr
                          : 'order_tracking_current'.tr,
                    ),
                    if (courier != null && !trackingInterrupted) ...[
                      const SizedBox(height: 8),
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
                          const SizedBox(width: 10),
                          IconButton.outlined(
                            onPressed: hasCourierPoint
                                ? _openExternalMap
                                : null,
                            tooltip: 'orders_courier_map'.tr,
                            icon: const Icon(Icons.open_in_new_rounded),
                          ),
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
                        child: CircularProgressIndicator(strokeWidth: 2),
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
                              child: CircularProgressIndicator(strokeWidth: 2),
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
