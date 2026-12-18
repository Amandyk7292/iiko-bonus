import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

String productQuantityText(num value) =>
    value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
num normalizedProductQuantity(num value) => (value * 1000).round() / 1000;

bool _validProductQuantity(num quantity, num step) =>
    quantity.isFinite &&
    step.isFinite &&
    step > 0 &&
    quantity >= step &&
    quantity <= CartProvider.maxItemQuantity &&
    (quantity / step).isFinite &&
    (quantity / step - (quantity / step).round()).abs() < 0.000001;

// Pricing can omit display fields when repeating an order. Never match by
// position or title: variants can be grouped and reordered during repricing.
String repeatProductPhoto(
  Map<String, dynamic> priced,
  Iterable<Map<String, dynamic>> previous,
) {
  String field(Map<String, dynamic> line, String key) =>
      line[key]?.toString().trim() ?? '';
  String photo(Map<String, dynamic> line) {
    final url = field(line, 'imageUrl');
    return url.isNotEmpty ? url : field(line, 'image_url');
  }

  final fresh = photo(priced);
  final id = field(priced, 'id');
  if (fresh.isNotEmpty || id.isEmpty) return fresh;
  for (final line in previous) {
    final lineId = field(line, 'id');
    if ((lineId.isEmpty ? field(line, 'productId') : lineId) != id) continue;
    final url = photo(line);
    if (url.isNotEmpty) return url;
  }
  return '';
}

class CartItem {
  final String id;
  final String cartKey;
  final String name;
  final int price;
  final int basePrice;
  final String imageUrl;
  final int? weightGrams;
  final bool isStopListed;
  final Map<String, dynamic>? configuration;
  final List<Map<String, dynamic>> modifiers;
  num quantity;
  final num quantityStep;
  final String unit;
  num get increment => quantityStep < 1 ? max<num>(quantityStep, 0.5) : 1;
  String get quantityLabel => quantityStep < 1
      ? '${productQuantityText(quantity)} $unit'
      : productQuantityText(quantity);

  CartItem({
    required this.id,
    String? cartKey,
    required this.name,
    required this.price,
    int? basePrice,
    required this.imageUrl,
    this.weightGrams,
    this.isStopListed = false,
    this.configuration,
    this.modifiers = const [],
    this.quantity = 1,
    this.quantityStep = 1,
    this.unit = 'шт.',
  }) : cartKey = cartKey ?? id,
       basePrice = basePrice ?? price;

  int get total => (price * quantity).round();

  Map<String, dynamic> toJson() => {
    'id': id,
    'cartKey': cartKey,
    'name': name,
    'price': price,
    'basePrice': basePrice,
    'imageUrl': imageUrl,
    if (weightGrams != null) 'weightGrams': weightGrams,
    'isStopListed': isStopListed,
    'quantity': quantity,
    'quantityStep': quantityStep,
    'unit': unit,
    'configuration': configuration,
    'modifiers': modifiers,
  };

  Map<String, dynamic> toOrderPayload() => {
    'id': id,
    'quantity': quantity,
    if (configuration != null) 'configuration': configuration,
    if (modifiers.isNotEmpty) 'modifiers': modifiers,
  };

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
    id: json['id']?.toString() ?? '',
    cartKey: json['cartKey']?.toString(),
    name: json['name']?.toString() ?? '',
    price: (json['price'] as num?)?.toInt() ?? 0,
    basePrice: (json['basePrice'] as num?)?.toInt(),
    imageUrl: json['imageUrl']?.toString() ?? '',
    weightGrams: (json['weightGrams'] as num?)?.round(),
    isStopListed: json['isStopListed'] == true,
    configuration: json['configuration'] is Map
        ? Map<String, dynamic>.from(json['configuration'])
        : null,
    modifiers: json['modifiers'] is List
        ? (json['modifiers'] as List)
              .whereType<Map>()
              .map((value) => Map<String, dynamic>.from(value))
              .toList()
        : const [],
    quantity: normalizedProductQuantity(
      ((json['quantity'] as num?) ?? 1).clamp(0.001, 99),
    ),
    quantityStep: json['quantityStep'] as num? ?? 1,
    unit: json['unit']?.toString() ?? 'шт.',
  );
}

class CartProductSnapshot {
  const CartProductSnapshot({
    required this.id,
    required this.name,
    required this.price,
    required this.imageUrl,
    this.weightGrams,
    required this.isStopListed,
    this.quantityStep = 1,
    this.unit = 'шт.',
  });

  final String id;
  final String name;
  final int price;
  final String imageUrl;
  final int? weightGrams;
  final bool isStopListed;
  final num quantityStep;
  final String unit;
}

class CartProvider extends ChangeNotifier {
  CartProvider() {
    unawaited(_restore());
  }

  static const _storageKey = 'bulka_cart_v1';
  static const _stateKey = 'bulka_cart_v2';
  static String _newRevision() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static const maxItemQuantity = 99;
  final Map<String, CartItem> _items = {};
  final Completer<void> _restoreCompleter = Completer<void>();
  Map<String, CartProductSnapshot>? _latestMenu;
  bool _partialMenu = false;
  bool _restored = false;
  String _checkoutRevision = _newRevision();
  Future<void> _pendingSave = Future<void>.value();

  Map<String, CartItem> get items => {..._items};
  bool get isRestored => _restored;
  Future<void> get restored => _restoreCompleter.future;
  Future<void> get persisted => _pendingSave;
  String get checkoutRevision => _checkoutRevision;

  void _changedByCustomer() {
    _checkoutRevision = _newRevision();
    notifyListeners();
    unawaited(_save());
  }

  int get itemCount => _items.values.fold(
    0,
    (sum, item) => sum + (item.quantityStep < 1 ? 1 : item.quantity.toInt()),
  );

  int get totalAmount => _items.values.fold(0, (sum, item) => sum + item.total);

  static String configuredCartKey(
    String productId,
    Map<String, dynamic>? configuration,
    List<Map<String, dynamic>> modifiers,
  ) {
    final payload = jsonEncode({
      'configuration': configuration,
      'modifiers': modifiers,
    });
    final selection = base64Url.encode(utf8.encode(payload));
    return '$productId::$selection';
  }

  static CartItem copyItem(CartItem item, {num? quantity}) => CartItem(
    id: item.id,
    cartKey: item.cartKey,
    name: item.name,
    price: item.price,
    basePrice: item.basePrice,
    imageUrl: item.imageUrl,
    weightGrams: item.weightGrams,
    isStopListed: item.isStopListed,
    configuration: item.configuration == null
        ? null
        : Map<String, dynamic>.from(item.configuration!),
    modifiers: item.modifiers
        .map((value) => Map<String, dynamic>.from(value))
        .toList(growable: false),
    quantity: quantity ?? item.quantity,
    quantityStep: item.quantityStep,
    unit: item.unit,
  );

  num getQuantity(String productId) {
    return _items.values
        .where((item) => item.id == productId)
        .fold<num>(
          0,
          (sum, item) => normalizedProductQuantity(sum + item.quantity),
        );
  }

  void addConfiguredItem({
    required String productId,
    required String name,
    required int basePrice,
    required int unitPrice,
    required String imageUrl,
    int? weightGrams,
    Map<String, dynamic>? configuration,
    List<Map<String, dynamic>> modifiers = const [],
    num quantity = 1,
    num quantityStep = 1,
    String unit = 'шт.',
  }) {
    if (!quantity.isFinite || !quantityStep.isFinite || quantityStep <= 0) {
      return;
    }
    final requested = normalizedProductQuantity(
      quantity.clamp(quantityStep, maxItemQuantity),
    );
    if (!_validProductQuantity(requested, quantityStep)) return;
    final key = configuredCartKey(productId, configuration, modifiers);
    final current = _items[key];
    if (current != null) {
      if ((current.quantityStep < 1) != (quantityStep < 1)) return;
      current.quantity = normalizedProductQuantity(
        (current.quantity + requested).clamp(quantityStep, maxItemQuantity),
      );
    } else {
      _items[key] = CartItem(
        id: productId,
        cartKey: key,
        name: name,
        price: unitPrice,
        basePrice: basePrice,
        imageUrl: imageUrl,
        weightGrams: weightGrams,
        configuration: configuration,
        modifiers: modifiers,
        quantity: requested,
        quantityStep: quantityStep,
        unit: unit,
      );
    }
    _changedByCustomer();
  }

  void addItem({
    required String productId,
    required String name,
    required int price,
    required String imageUrl,
    int? weightGrams,
    bool isStopListed = false,
    num quantityStep = 1,
    String unit = 'шт.',
    num? quantity,
  }) {
    if (isStopListed) return;
    if (!quantityStep.isFinite ||
        quantityStep <= 0 ||
        (quantity != null && !quantity.isFinite)) {
      return;
    }
    final increment = quantityStep < 1 ? max<num>(quantityStep, 0.5) : 1;
    final requested = normalizedProductQuantity(quantity ?? increment);
    if (!_validProductQuantity(requested, quantityStep)) return;
    if (_items.containsKey(productId)) {
      if ((_items[productId]!.quantityStep < 1) != (quantityStep < 1)) return;
      _items[productId]!.quantity = normalizedProductQuantity(
        (_items[productId]!.quantity + requested).clamp(
          quantityStep,
          maxItemQuantity,
        ),
      );
    } else {
      _items[productId] = CartItem(
        id: productId,
        name: name,
        price: price,
        imageUrl: imageUrl,
        weightGrams: weightGrams,
        isStopListed: isStopListed,
        quantity: requested.clamp(quantityStep, maxItemQuantity),
        quantityStep: quantityStep,
        unit: unit,
      );
    }
    _changedByCustomer();
  }

  void setQuantity(String productId, num quantity) {
    final item = _items[productId];
    if (item == null) return;
    if (!quantity.isFinite) return;
    if (item.isStopListed && quantity > item.quantity) return;
    if (quantity <= 0) {
      _items.remove(productId);
    } else {
      final next = normalizedProductQuantity(
        quantity.clamp(item.quantityStep, maxItemQuantity),
      );
      if (!_validProductQuantity(next, item.quantityStep)) return;
      _items[productId]!.quantity = next;
    }
    _changedByCustomer();
  }

  void removeItem(String productId) {
    _items.remove(productId);
    _changedByCustomer();
  }

  void clear() {
    _items.clear();
    _changedByCustomer();
  }

  Future<void> clearAndWait() async {
    _items.clear();
    _checkoutRevision = _newRevision();
    notifyListeners();
    await _save();
  }

  void replaceWithItems(Iterable<CartItem> items, {bool reconcileMenu = true}) {
    final next = <String, CartItem>{};
    for (final item in items) {
      if (item.id.trim().isEmpty ||
          !_validProductQuantity(item.quantity, item.quantityStep)) {
        continue;
      }
      final copy = copyItem(
        item,
        quantity: item.quantity.clamp(item.quantityStep, maxItemQuantity),
      );
      next[copy.cartKey] = copy;
    }
    _items
      ..clear()
      ..addAll(next);
    if (reconcileMenu) _applyLatestMenu();
    _changedByCustomer();
  }

  void mergeItems(Iterable<CartItem> items, {bool reconcileMenu = true}) {
    final next = {
      for (final entry in _items.entries) entry.key: copyItem(entry.value),
    };
    for (final item in items) {
      if (item.id.trim().isEmpty ||
          !_validProductQuantity(item.quantity, item.quantityStep)) {
        continue;
      }
      final current = next[item.cartKey];
      if (current != null &&
          (current.quantityStep < 1) != (item.quantityStep < 1)) {
        continue;
      }
      if (current == null) {
        next[item.cartKey] = copyItem(
          item,
          quantity: item.quantity.clamp(item.quantityStep, maxItemQuantity),
        );
      } else {
        next[item.cartKey] = copyItem(
          item,
          quantity: normalizedProductQuantity(
            (current.quantity + item.quantity).clamp(
              item.quantityStep,
              maxItemQuantity,
            ),
          ),
        );
      }
    }
    _items
      ..clear()
      ..addAll(next);
    if (reconcileMenu) _applyLatestMenu();
    _changedByCustomer();
  }

  void reconcileMenu(
    Iterable<CartProductSnapshot> products, {
    bool partial = false,
  }) {
    _partialMenu = partial;
    _latestMenu = {for (final product in products) product.id: product};
    if (!_applyLatestMenu()) return;
    notifyListeners();
    unawaited(_save());
  }

  bool _applyLatestMenu() {
    final menu = _latestMenu;
    if (menu == null || _items.isEmpty) return false;
    var changed = false;
    for (final entry in _items.entries.toList()) {
      final current = entry.value;
      final latest = menu[current.id];
      if (latest == null && _partialMenu) continue;
      if (latest != null &&
          ((current.quantityStep < 1) != (latest.quantityStep < 1) ||
              !_validProductQuantity(current.quantity, latest.quantityStep))) {
        // Weight and piece quantities cannot be converted without a new
        // customer selection. Preserve all unrelated cart lines.
        _items.remove(entry.key);
        changed = true;
        continue;
      }
      final next = latest == null
          ? CartItem(
              id: current.id,
              cartKey: current.cartKey,
              name: current.name,
              price: current.price,
              basePrice: current.basePrice,
              imageUrl: current.imageUrl,
              weightGrams: current.weightGrams,
              isStopListed: true,
              quantity: current.quantity,
              quantityStep: current.quantityStep,
              unit: current.unit,
              configuration: current.configuration,
              modifiers: current.modifiers,
            )
          : CartItem(
              id: current.id,
              cartKey: current.cartKey,
              name: latest.name,
              price: latest.price + (current.price - current.basePrice),
              basePrice: latest.price,
              imageUrl: latest.imageUrl,
              weightGrams: latest.weightGrams,
              isStopListed: latest.isStopListed,
              quantity: current.quantity,
              quantityStep: latest.quantityStep,
              unit: latest.unit,
              configuration: current.configuration,
              modifiers: current.modifiers,
            );
      if (current.name != next.name ||
          current.price != next.price ||
          current.imageUrl != next.imageUrl ||
          current.weightGrams != next.weightGrams ||
          current.isStopListed != next.isStopListed ||
          current.quantityStep != next.quantityStep ||
          current.unit != next.unit) {
        _items[entry.key] = next;
        changed = true;
      }
    }
    return changed;
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_stateKey) ?? prefs.getString(_storageKey);
    try {
      if (raw == null || _items.isNotEmpty) return;
      final state = jsonDecode(raw);
      final decoded = state is Map ? state['items'] : state;
      if (decoded is! List) return;
      if (state is Map && state['revision'] is String) {
        _checkoutRevision = state['revision'] as String;
      }
      for (final value in decoded) {
        if (value is! Map) continue;
        final item = CartItem.fromJson(Map<String, dynamic>.from(value));
        if (item.id.isNotEmpty &&
            item.price > 0 &&
            _validProductQuantity(item.quantity, item.quantityStep)) {
          _items[item.cartKey] = item;
        }
      }
      _applyLatestMenu();
    } catch (_) {
      await prefs.remove(_storageKey);
      await prefs.remove(_stateKey);
    } finally {
      _restored = true;
      if (!_restoreCompleter.isCompleted) _restoreCompleter.complete();
      notifyListeners();
    }
  }

  Future<void> _save() {
    final items = _items.values.map((item) => item.toJson()).toList();
    final state = jsonEncode({'revision': _checkoutRevision, 'items': items});
    final legacy = jsonEncode(items);
    // Keep the cart and its purchase identity in one record. Serialize writes
    // so an older add/clear cannot restore a completed purchase after reload.
    _pendingSave = _pendingSave.catchError((Object _) {}).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_stateKey, state);
      await prefs.setString(_storageKey, legacy);
    });
    return _pendingSave;
  }
}
