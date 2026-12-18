part of '../main.dart';

List<YandexTrackingPoint> orderTrackingPoints(
  CustomerOrder order, {
  bool includeCourier = true,
}) {
  bool valid(double? latitude, double? longitude) =>
      latitude != null &&
      longitude != null &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      !(latitude == 0 && longitude == 0);
  final origin = order.deliveryOrigin;
  final address = order.deliveryAddress;
  final courier = order.courier;
  return [
    if (valid(origin?.latitude, origin?.longitude))
      YandexTrackingPoint(
        kind: 'pickup',
        point: LatLng(origin!.latitude, origin.longitude),
        label: 'order_map_sender'.tr,
        address: [
          order.branch,
          origin.address,
        ].where((part) => part.isNotEmpty).toSet().join('\n'),
      ),
    if (address != null && address.hasValidCoordinates)
      YandexTrackingPoint(
        kind: 'recipient',
        point: LatLng(address.location.latitude, address.location.longitude),
        label: 'order_map_recipient'.tr,
        address: [
          if (address.title.isNotEmpty) address.title,
          localDeliveryLine(address.location.fullAddress),
          if (address.house.isNotEmpty) '${'house_label'.tr} ${address.house}',
          if ((address.entrance ?? '').isNotEmpty)
            '${'entrance_label'.tr} ${address.entrance}',
          if ((address.floor ?? '').isNotEmpty)
            '${'floor_label'.tr} ${address.floor}',
          if ((address.apartment ?? '').isNotEmpty)
            '${'apartment_label'.tr} ${address.apartment}',
        ].join(' · '),
      ),
    if (includeCourier && valid(courier?.latitude, courier?.longitude))
      YandexTrackingPoint(
        kind: 'courier',
        point: LatLng(courier!.latitude!, courier.longitude!),
        label: 'order_map_courier'.tr,
        address: [
          courier.name,
          courier.vehicle ?? '',
        ].where((part) => part.isNotEmpty).join(' · '),
      ),
  ];
}

class OrderTrackingMap extends StatelessWidget {
  const OrderTrackingMap({
    required this.points,
    required this.controller,
    this.expanded = false,
    super.key,
  });
  final bool expanded;
  final List<YandexTrackingPoint> points;
  final YandexMapController controller;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    final map = YandexMapView(
      controller: controller,
      center: points.first.point,
      selectedPoint: null,
      trackingPoints: points,
      overlayControls: expanded,
      zoom: 15,
      branches: const [],
      semanticLabel: 'order_courier_live'.tr,
      unavailableLabel: 'map_unavailable'.tr,
      interactive: true,
      language: appLanguageNotifier.value,
    );
    if (expanded) return SizedBox.expand(child: map);
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(BulkaRadii.control),
          child: SizedBox(height: 280, child: map),
        ),
        _TrackingPointLegend(points: points, controller: controller),
      ],
    );
  }
}

class _TrackingPointLegend extends StatelessWidget {
  const _TrackingPointLegend({required this.points, required this.controller});
  final List<YandexTrackingPoint> points;
  final YandexMapController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final point in points)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: switch (point.kind) {
                    'courier' => const Color(0xFF1565C0),
                    'recipient' => const Color(0xFFFFBC08),
                    _ => const Color(0xFF633317),
                  },
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  switch (point.kind) {
                    'courier' => Icons.directions_car_rounded,
                    'recipient' => Icons.home_rounded,
                    _ => Icons.storefront_rounded,
                  },
                  color: point.kind == 'recipient'
                      ? const Color(0xFF51290F)
                      : Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      point.label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      point.address,
                      style: TextStyle(
                        color: context.bulkaColors.mutedText,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: controller.fitTrackingPoints,
        icon: const Icon(Icons.center_focus_strong_rounded),
        label: Text('order_map_show_all'.tr),
      ),
    ],
  );
}

const _deliveryInk = Color(0xff51270e);

String _deliveryHeadline(CustomerOrder order) =>
    const {'picked_up', 'en_route', 'in_transit'}.contains(order.deliveryStatus)
    ? 'order_timeline_en_route'.tr
    : customerOrderStatusLabel(order);

String _deliveryMinutes(CustomerOrder order, DateTime now) {
  final end = order.etaMaxAt ?? order.estimatedDeliveryAt;
  if (end == null || !end.isAfter(now)) return '';
  int minutes(DateTime time) =>
      max(1, (time.difference(now).inSeconds / 60).ceil());
  final high = minutes(end);
  if (high > 180) return '';
  final low = order.etaMinAt == null ? high : minutes(order.etaMinAt!);
  final range = low < high ? '$low–$high' : '$high';
  return staffText('$range мин', '$range мин', '$range min');
}

class _DeliveryBanner extends StatefulWidget {
  const _DeliveryBanner({required this.order, required this.onTap});
  final CustomerOrder order;
  final VoidCallback onTap;
  @override
  State<_DeliveryBanner> createState() => _DeliveryBannerState();
}

class _DeliveryBannerState extends State<_DeliveryBanner> {
  Timer? _clock;
  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final now = DateTime.now();
    final end = order.etaMaxAt ?? order.estimatedDeliveryAt;
    final number = 'review_order_number'.trArgs({
      'number': order.number.toString(),
    });
    final minutes = _deliveryMinutes(order, now);
    final time = end != null && end.isAfter(now)
        ? formatUiTime(context, end.toLocal())
        : '';
    final hint = time.isEmpty
        ? number
        : staffText(
            'Прибытие к $time',
            'Келу уақыты $time',
            'Arrival by $time',
          );
    final status = _deliveryHeadline(order);
    final radius = BorderRadius.circular(24);
    return Semantics(
      button: true,
      label: number,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xffffe28b), Color(0xffffba11)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: InkWell(
            key: const ValueKey('home-active-order'),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 17, 18, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              status,
                              style: const TextStyle(
                                color: _deliveryInk,
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              hint,
                              style: const TextStyle(
                                color: _deliveryInk,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (minutes.isNotEmpty)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .38,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              minutes,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: _deliveryInk,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.storefront_outlined,
                        color: _deliveryInk,
                        size: 23,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey(order.id),
                            tween: Tween(
                              begin: 0.0,
                              end: OrderLiveStatus._progress(order),
                            ),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 850),
                            curve: Curves.easeOutCubic,
                            child: Image.asset(
                              'assets/order/delivery-courier.webp',
                              width: 46,
                              height: 46,
                              excludeFromSemantics: true,
                            ),
                            builder: (context, value, rider) => SizedBox(
                              height: 48,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: const Color(0x44ffffff),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: value,
                                      child: Container(
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: _deliveryInk,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment(value * 2 - 1, -.9),
                                    child: rider,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.home_rounded,
                        color: _deliveryInk,
                        size: 23,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackingControl extends StatelessWidget {
  const _TrackingControl(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (kIsWeb)
        Positioned.fill(
          child: IgnorePointer(
            child: HtmlElementView.fromTagName(
              tagName: 'div',
              isVisible: false,
            ),
          ),
        ),
      Material(
        color: Colors.white,
        shape: const StadiumBorder(),
        elevation: 3,
        shadowColor: const Color(0x4451270e),
        child: IconTheme(
          data: const IconThemeData(color: _deliveryInk),
          child: child,
        ),
      ),
    ],
  );
}
