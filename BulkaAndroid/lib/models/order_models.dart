part of '../main.dart';

class PickupHandoff {
  const PickupHandoff({
    required this.orderId,
    required this.qrPayload,
    required this.pin,
    required this.expiresAt,
    this.usedAt,
  });

  final String orderId;
  final String qrPayload;
  final String pin;
  final DateTime expiresAt;
  final DateTime? usedAt;

  bool get isUsed => usedAt != null;
  bool get isExpired => !isUsed && expiresAt.isBefore(DateTime.now());

  factory PickupHandoff.fromJson(Map<String, dynamic> json) {
    return PickupHandoff(
      orderId: _asString(json['orderId']),
      qrPayload: _asString(json['qrPayload']),
      pin: _asString(json['pin']),
      expiresAt:
          DateTime.tryParse(_asString(json['expiresAt'])) ?? DateTime.now(),
      usedAt: DateTime.tryParse(_asString(json['usedAt'])),
    );
  }
}

class OrderSubstitution {
  const OrderSubstitution({
    required this.id,
    required this.productName,
    required this.quantity,
    required this.action,
    required this.status,
    this.replacementProductName,
    this.note,
    this.error,
  });

  final String id;
  final String productName;
  final num quantity;
  final String action;
  final String status;
  final String? replacementProductName;
  final String? note;
  final String? error;

  factory OrderSubstitution.fromJson(Map<String, dynamic> json) =>
      OrderSubstitution(
        id: _asString(json['id']),
        productName: _asString(json['productName']),
        quantity: json['quantity'] as num? ?? 1,
        action: _asString(json['action']),
        status: _asString(json['status']),
        replacementProductName: _nullableString(json['replacementProductName']),
        note: _nullableString(json['note']),
        error: _nullableString(json['error']),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'productName': productName,
    'quantity': quantity,
    'action': action,
    'status': status,
    'replacementProductName': replacementProductName,
    'note': note,
    'error': error,
  };
}

class CustomerOrder {
  const CustomerOrder({
    required this.id,
    required this.number,
    required this.paymentStatus,
    required this.orderStatus,
    required this.amount,
    required this.subtotal,
    required this.discount,
    this.bonusSpent = 0,
    required this.branch,
    this.branchId,
    this.branchAddress,
    this.deliveryOrigin,
    this.deliveryAddress,
    required this.items,
    required this.earnedBonus,
    required this.createdAt,
    required this.fulfillmentType,
    required this.deliveryStatus,
    this.preorderFulfillmentType,
    String? effectiveFulfillmentType,
    this.paymentProvider = 'forte',
    this.pickupTime,
    this.comment,
    this.substitutionPreference = 'call_customer',
    this.substitutions = const [],
    this.cancellationReason,
    this.refundStatus,
    this.refundAmount,
    this.refundedAt,
    this.tabletReadyAt,
    this.deliveryConfirmedAt,
    this.estimatedDeliveryAt,
    this.promisedReadyAt,
    this.liveActivityExpiresAt,
    this.etaMinAt,
    this.etaMaxAt,
    this.etaConfidence,
    this.etaUpdatedAt,
    this.routeDistanceKm,
    this.preparationMinutes,
    this.trackingCode,
    this.trackingUrl,
    this.deliveryProvider,
    this.providerDeliveryStatus,
    this.providerDeliveryPrice,
    this.deliveryPin,
    this.customerArrivedAt,
    this.courier,
    this.receiptUrl,
    this.deliveryResolution,
  }) : _effectiveFulfillmentType = effectiveFulfillmentType;

  final String id;
  final int number;
  final String paymentStatus;
  final String paymentProvider;
  final String orderStatus;
  final int amount;
  final int subtotal;
  final int discount;
  final int bonusSpent;
  final String branch;
  final String? branchId;
  final String? branchAddress;
  final DeliveryLocation? deliveryOrigin;
  final DeliveryAddress? deliveryAddress;
  final List<Map<String, dynamic>> items;
  final int earnedBonus;
  final DateTime createdAt;
  final String fulfillmentType;
  final String? preorderFulfillmentType;
  final String? _effectiveFulfillmentType;
  final String deliveryStatus;
  final DateTime? pickupTime;
  final String? comment;
  final String substitutionPreference;
  final List<OrderSubstitution> substitutions;
  final String? cancellationReason;
  final String? refundStatus;
  final int? refundAmount;
  final DateTime? refundedAt;
  final DateTime? tabletReadyAt;
  final DateTime? deliveryConfirmedAt;
  final DateTime? estimatedDeliveryAt;
  final DateTime? promisedReadyAt;
  final DateTime? liveActivityExpiresAt;
  final DateTime? etaMinAt;
  final DateTime? etaMaxAt;
  final String? etaConfidence;
  final DateTime? etaUpdatedAt;
  final double? routeDistanceKm;
  final int? preparationMinutes;
  final String? trackingCode;
  final String? trackingUrl;
  final String? deliveryProvider;
  final String? providerDeliveryStatus;
  final int? providerDeliveryPrice;
  final String? deliveryPin;
  final DateTime? customerArrivedAt;
  final OrderCourier? courier;
  final String? receiptUrl;
  final DeliveryResolution? deliveryResolution;

  bool get needsDeliveryDecision =>
      !isClosed &&
      paymentStatus == 'paid' &&
      deliveryResolution?.status == 'pending';

  bool get hasDeliveryResolutionInProgress => const {
    'pending',
    'pickup_cancelling',
    'cancel_cancelling',
    'pickup_pending_approval',
    'pickup_accepting',
    'pickup_rejecting',
    'cancel_refunding',
  }.contains(deliveryResolution?.status);

  factory CustomerOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return CustomerOrder(
      id: _asString(json['id']),
      number: _asInt(json['number']),
      paymentStatus: _asString(json['paymentStatus']),
      paymentProvider: _asString(json['paymentProvider'], fallback: 'forte'),
      orderStatus: _asString(json['orderStatus']),
      amount: _asDouble(json['amount']).round(),
      subtotal: _asDouble(json['subtotal']).round(),
      discount: _asDouble(json['discount']).round(),
      bonusSpent: _asInt(json['bonusSpent']),
      branch: _asString(json['branch']),
      branchId: _nullableString(json['branchId']),
      branchAddress: _nullableString(json['branchAddress']),
      deliveryOrigin:
          _asMap(json['deliveryOrigin'])['latitude'] == null ||
              _asMap(json['deliveryOrigin'])['longitude'] == null
          ? null
          : DeliveryLocation(
              city: _asString(_asMap(json['deliveryOrigin'])['city']),
              address: _asString(_asMap(json['deliveryOrigin'])['address']),
              latitude: _asDouble(_asMap(json['deliveryOrigin'])['latitude']),
              longitude: _asDouble(_asMap(json['deliveryOrigin'])['longitude']),
            ),
      deliveryAddress: _asMap(json['deliveryAddress']).isEmpty
          ? null
          : DeliveryAddress.fromJson(_asMap(json['deliveryAddress'])),
      items: rawItems is List
          ? rawItems.map((item) => _asMap(item)).toList()
          : const [],
      earnedBonus: _asDouble(json['earnedBonus']).round(),
      createdAt:
          DateTime.tryParse(_asString(json['createdAt'])) ?? DateTime.now(),
      fulfillmentType: _asString(
        json['fulfillmentType'] ?? json['orderType'],
        fallback: 'pickup',
      ),
      preorderFulfillmentType:
          (json['fulfillmentType'] ?? json['orderType']) == 'preorder'
          ? 'pickup'
          : _nullableString(json['preorderFulfillmentType']),
      effectiveFulfillmentType: _nullableString(
        json['effectiveFulfillmentType'],
      ),
      deliveryStatus: _asString(json['deliveryStatus'], fallback: 'unassigned'),
      pickupTime: DateTime.tryParse(_asString(json['pickupTime'])),
      comment: _nullableString(json['comment']),
      substitutionPreference: _asString(
        json['substitutionPreference'],
        fallback: 'call_customer',
      ),
      substitutions: (json['substitutions'] as List? ?? const [])
          .map((item) => OrderSubstitution.fromJson(_asMap(item)))
          .where((item) => item.id.isNotEmpty)
          .toList(),
      cancellationReason: _nullableString(json['cancellationReason']),
      refundStatus: _nullableString(json['refundStatus']),
      refundAmount: _nullableInt(json['refundAmount']),
      refundedAt: DateTime.tryParse(_asString(json['refundedAt'])),
      tabletReadyAt: DateTime.tryParse(_asString(json['tabletReadyAt'])),
      deliveryConfirmedAt: DateTime.tryParse(
        _asString(json['deliveryConfirmedAt']),
      ),
      estimatedDeliveryAt: DateTime.tryParse(
        _asString(json['estimatedDeliveryAt']),
      ),
      promisedReadyAt: DateTime.tryParse(_asString(json['promisedReadyAt'])),
      liveActivityExpiresAt: DateTime.tryParse(
        _asString(json['liveActivityExpiresAt']),
      ),
      etaMinAt: DateTime.tryParse(_asString(json['etaMinAt'])),
      etaMaxAt: DateTime.tryParse(_asString(json['etaMaxAt'])),
      etaConfidence: _nullableString(json['etaConfidence']),
      etaUpdatedAt: DateTime.tryParse(_asString(json['etaUpdatedAt'])),
      routeDistanceKm: json['routeDistanceKm'] == null
          ? null
          : _asDouble(json['routeDistanceKm']),
      preparationMinutes: _nullableInt(json['preparationMinutes']),
      trackingCode: _nullableString(json['trackingCode']),
      trackingUrl: _nullableString(json['trackingUrl']),
      deliveryProvider: _nullableString(json['deliveryProvider']),
      providerDeliveryStatus: _nullableString(json['providerDeliveryStatus']),
      providerDeliveryPrice: _nullableInt(json['providerDeliveryPrice']),
      deliveryPin: _nullableString(json['deliveryPin']),
      customerArrivedAt: DateTime.tryParse(
        _asString(json['customerArrivedAt']),
      ),
      receiptUrl: _nullableString(json['receiptUrl']),
      deliveryResolution: _asMap(json['deliveryResolution']).isEmpty
          ? null
          : DeliveryResolution.fromJson(_asMap(json['deliveryResolution'])),
      courier: _asMap(json['courier']).isEmpty
          ? null
          : OrderCourier.fromJson(_asMap(json['courier'])),
    );
  }

  String get effectiveFulfillmentType {
    if (fulfillmentType == 'preorder') return 'pickup';
    final fromApi = _effectiveFulfillmentType;
    if (fromApi == 'pickup' || fromApi == 'delivery') return fromApi!;
    return fulfillmentType == 'delivery' ? 'delivery' : 'pickup';
  }

  // Older checkouts saved the location displayLabel (name, address).
  String get purchaseBranchName {
    final label = branch.trim();
    final address = branchAddress?.trim() ?? '';
    if (address.isEmpty) return label;
    final lower = label.toLowerCase();
    if (lower == address.toLowerCase()) return '';
    for (final separator in [', ', ' · ', '\n']) {
      final suffix = '$separator$address';
      if (lower.endsWith(suffix.toLowerCase())) {
        return label.substring(0, label.length - suffix.length).trim();
      }
    }
    return label;
  }

  bool get usesDelivery => effectiveFulfillmentType == 'delivery';

  DateTime? get eta => usesDelivery
      ? estimatedDeliveryAt ?? promisedReadyAt
      : promisedReadyAt ?? pickupTime;

  bool get isClosed =>
      orderStatus == 'completed' ||
      orderStatus == 'cancelled' ||
      deliveryStatus == 'delivered';

  bool get canCancel =>
      paymentStatus == 'paid' &&
      orderStatus == 'new' &&
      !hasDeliveryResolutionInProgress &&
      (refundStatus == null || refundStatus!.isEmpty);

  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'paymentStatus': paymentStatus,
    'paymentProvider': paymentProvider,
    'orderStatus': orderStatus,
    'amount': amount,
    'subtotal': subtotal,
    'discount': discount,
    'bonusSpent': bonusSpent,
    'branch': branch,
    'branchId': branchId,
    'branchAddress': branchAddress,
    'deliveryOrigin': deliveryOrigin == null
        ? null
        : {
            'city': deliveryOrigin!.city,
            'address': deliveryOrigin!.address,
            'latitude': deliveryOrigin!.latitude,
            'longitude': deliveryOrigin!.longitude,
          },
    'deliveryAddress': deliveryAddress?.toOrderPayload(),
    'items': items,
    'earnedBonus': earnedBonus,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'fulfillmentType': fulfillmentType,
    'preorderFulfillmentType': preorderFulfillmentType,
    'effectiveFulfillmentType': effectiveFulfillmentType,
    'deliveryStatus': deliveryStatus,
    'pickupTime': pickupTime?.toUtc().toIso8601String(),
    'comment': comment,
    'substitutionPreference': substitutionPreference,
    'substitutions': substitutions.map((item) => item.toJson()).toList(),
    'cancellationReason': cancellationReason,
    'refundStatus': refundStatus,
    'refundAmount': refundAmount,
    'refundedAt': refundedAt?.toUtc().toIso8601String(),
    'tabletReadyAt': tabletReadyAt?.toUtc().toIso8601String(),
    'deliveryConfirmedAt': deliveryConfirmedAt?.toUtc().toIso8601String(),
    'estimatedDeliveryAt': estimatedDeliveryAt?.toUtc().toIso8601String(),
    'promisedReadyAt': promisedReadyAt?.toUtc().toIso8601String(),
    'liveActivityExpiresAt': liveActivityExpiresAt?.toUtc().toIso8601String(),
    'etaMinAt': etaMinAt?.toUtc().toIso8601String(),
    'etaMaxAt': etaMaxAt?.toUtc().toIso8601String(),
    'etaConfidence': etaConfidence,
    'etaUpdatedAt': etaUpdatedAt?.toUtc().toIso8601String(),
    'routeDistanceKm': routeDistanceKm,
    'preparationMinutes': preparationMinutes,
    'trackingCode': trackingCode,
    'trackingUrl': trackingUrl,
    'deliveryProvider': deliveryProvider,
    'providerDeliveryStatus': providerDeliveryStatus,
    'providerDeliveryPrice': providerDeliveryPrice,
    'deliveryPin': deliveryPin,
    'customerArrivedAt': customerArrivedAt?.toUtc().toIso8601String(),
    'receiptUrl': receiptUrl,
    'deliveryResolution': deliveryResolution?.toJson(),
    'courier': courier?.toJson(),
  };
}
