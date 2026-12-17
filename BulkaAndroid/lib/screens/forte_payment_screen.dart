part of '../main.dart';

enum ForteCheckoutReturn { cancelled, completed }

enum FortePaymentOutcome { paid, failed, pending, closed }

@immutable
class FortePaymentResult {
  const FortePaymentResult({
    required this.outcome,
    required this.operationId,
    this.checkoutId,
    this.openOrders = false,
    this.cancelCardSetup = false,
    this.closedCart = false,
    this.topupStatus,
    this.cardStatus,
  });

  final FortePaymentOutcome outcome;
  final String operationId;
  final String? checkoutId;
  final bool openOrders;
  final bool cancelCardSetup;
  final bool closedCart;
  final String? topupStatus;
  final String? cardStatus;

  bool get paid => outcome == FortePaymentOutcome.paid;
}

@immutable
class PendingForteOperation {
  const PendingForteOperation({
    required this.operationId,
    required this.checkoutId,
    required this.createdAt,
    this.cartRevision,
  });

  final String operationId;
  final String checkoutId;
  final DateTime createdAt;
  final String? cartRevision;

  Map<String, dynamic> toJson() => {
    'operationId': operationId,
    'checkoutId': checkoutId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'cartRevision': cartRevision,
  };

  static PendingForteOperation? fromJson(Map<String, dynamic> json) {
    final operationId = _asString(json['operationId']).trim();
    final checkoutId = _asString(json['checkoutId']).trim();
    final createdAt = DateTime.tryParse(_asString(json['createdAt']));
    if (operationId.isEmpty || checkoutId.isEmpty || createdAt == null) {
      return null;
    }
    return PendingForteOperation(
      operationId: operationId,
      checkoutId: checkoutId,
      createdAt: createdAt,
      cartRevision: json['cartRevision'] as String?,
    );
  }
}

abstract final class PendingForteOperationStore {
  static String _key(BulkaApiClient api) {
    final scope = (api.sessionCacheScope ?? 'session').replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );
    return 'pending_forte_operation_v1_$scope';
  }

  static Future<PendingForteOperation?> load(BulkaApiClient api) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(api));
    if (raw == null || raw.isEmpty) return null;
    try {
      final value = PendingForteOperation.fromJson(_asMap(jsonDecode(raw)));
      // Age does not resolve a payment: the bank may have charged the customer
      // while the application was offline. Retain its id until reconciliation.
      if (value == null) {
        await clear(api);
        return null;
      }
      return value;
    } catch (_) {
      await clear(api);
      return null;
    }
  }

  static Future<void> save(
    BulkaApiClient api, {
    required String operationId,
    required String checkoutId,
    String? cartRevision,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(api),
      jsonEncode(
        PendingForteOperation(
          operationId: operationId,
          checkoutId: checkoutId,
          createdAt: DateTime.now(),
          cartRevision: cartRevision,
        ).toJson(),
      ),
    );
  }

  static Future<PendingForteOperation?> resolveForCheckout(
    BulkaApiClient api, {
    String? cartRevision,
  }) async {
    final pending = await load(api);
    final prefs = await SharedPreferences.getInstance();
    final checkoutId =
        pending?.checkoutId ??
        prefs.getString(
          customerPreferenceKey('checkout_id', api.sessionCacheScope),
        );
    if (checkoutId == null) return null;
    final savedRevision =
        pending?.cartRevision ??
        prefs.getString(
          customerPreferenceKey(
            'checkout_cart_revision',
            api.sessionCacheScope,
          ),
        );
    final sameCart = cartRevision == null || savedRevision == cartRevision;
    Map<String, dynamic> result;
    try {
      result = pending != null
          ? await api.checkFortePaymentStatus(pending.operationId)
          : await api.checkForteCheckoutStatus(checkoutId);
    } catch (error) {
      if (error is ApiException &&
          error.statusCode == 404 &&
          error.code == 'PAYMENT_CHECKOUT_NOT_FOUND' &&
          pending == null) {
        await clear(api, expectedCheckoutId: checkoutId);
        return null;
      }
      // An unknown result must never start a second payment or apply an old
      // payment to changed cart contents.
      if (!sameCart) {
        throw ApiException('forte_payment_pending_hint'.tr);
      }
      return pending ??
          PendingForteOperation(
            operationId: checkoutId,
            checkoutId: checkoutId,
            createdAt: DateTime.now(),
            cartRevision: savedRevision,
          );
    }
    final status = _asString(
      result['paymentStatus'] ?? result['status'],
    ).toLowerCase();
    if (isTerminalForteFailure(status) || (status == 'paid' && !sameCart)) {
      await clear(api, expectedCheckoutId: checkoutId);
      return null;
    }
    if (!sameCart) {
      throw ApiException('forte_payment_pending_hint'.tr);
    }
    return pending ??
        PendingForteOperation(
          operationId: _asString(result['operationId'], fallback: checkoutId),
          checkoutId: checkoutId,
          createdAt: DateTime.now(),
          cartRevision: savedRevision,
        );
  }

  // Reordering is an explicit new purchase. A normal checkout retry above
  // still keeps a paid operation so it can finish without a second charge.
  static Future<void> prepareNewCheckout(BulkaApiClient api) async {
    final pending = await load(api);
    final prefs = await SharedPreferences.getInstance();
    final checkoutKey = customerPreferenceKey(
      'checkout_id',
      api.sessionCacheScope,
    );
    final savedCheckoutId = prefs.getString(checkoutKey);
    if (pending != null || savedCheckoutId != null) {
      Map<String, dynamic> result;
      try {
        result = pending != null
            ? await api.checkFortePaymentStatus(pending.operationId)
            : await api.checkForteCheckoutStatus(savedCheckoutId!);
      } catch (_) {
        throw ApiException('forte_payment_pending_hint'.tr);
      }
      final status = _asString(
        result['paymentStatus'] ?? result['status'],
      ).toLowerCase();
      final current = await load(api);
      if ((status != 'paid' && !isTerminalForteFailure(status)) ||
          current?.checkoutId != pending?.checkoutId ||
          prefs.getString(checkoutKey) != savedCheckoutId) {
        throw ApiException('forte_payment_pending_hint'.tr);
      }
    }
    await clear(api);
    await Future.wait([
      for (final key in [
        'checkout_scheduled_at',
        'checkout_promo',
        'checkout_comment',
      ])
        prefs.remove(customerPreferenceKey(key, api.sessionCacheScope)),
    ]);
  }

  static Future<void> clear(
    BulkaApiClient api, {
    String? expectedCheckoutId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (expectedCheckoutId != null) {
      final raw = prefs.getString(_key(api));
      PendingForteOperation? current;
      if (raw != null) {
        try {
          current = PendingForteOperation.fromJson(_asMap(jsonDecode(raw)));
        } catch (_) {
          return;
        }
      }
      final saved = prefs.getString(
        customerPreferenceKey('checkout_id', api.sessionCacheScope),
      );
      if ((current != null && current.checkoutId != expectedCheckoutId) ||
          (saved != null && saved != expectedCheckoutId)) {
        return;
      }
    }
    await Future.wait([
      prefs.remove(_key(api)),
      // The checkout id is only valid for the pending operation. Clearing the
      // operation after a paid/terminal result must also prevent a later cart
      // from reusing that id.
      prefs.remove(customerPreferenceKey('checkout_id', api.sessionCacheScope)),
      prefs.remove(
        customerPreferenceKey('checkout_cart_revision', api.sessionCacheScope),
      ),
      prefs.remove(
        customerPreferenceKey('checkout_id_created_at', api.sessionCacheScope),
      ),
    ]);
  }
}

@visibleForTesting
bool isTerminalForteFailure(String status) => const {
  'failed',
  'expired',
  'cancelled',
  'canceled',
  'declined',
  'voided',
  'refunded',
}.contains(status.toLowerCase());

@visibleForTesting
({String operationId, ForteCheckoutReturn outcome})?
forteCardSetupReturnFromUri(Uri uri) {
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  if (path != '/profile') return null;
  final outcome = forteCheckoutReturnFromUri(uri);
  if (outcome == null) return null;
  final operationId = uri.queryParameters.entries
      .where((entry) => entry.key.toLowerCase() == 'setup')
      .map((entry) => entry.value)
      .firstOrNull;
  if (operationId == null ||
      !RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        caseSensitive: false,
      ).hasMatch(operationId)) {
    return null;
  }
  return (operationId: operationId, outcome: outcome);
}

@visibleForTesting
bool supportsEmbeddedForteCheckout({
  required bool isWeb,
  required TargetPlatform platform,
}) {
  return !isWeb &&
      (platform == TargetPlatform.android || platform == TargetPlatform.iOS);
}

@visibleForTesting
ForteCheckoutReturn? forteCheckoutReturnFromUri(Uri uri) {
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  if (uri.scheme.toLowerCase() != 'https' ||
      uri.host.toLowerCase() != 'bulka.com.kz' ||
      !const {'/orders', '/profile'}.contains(path)) {
    return null;
  }

  String? queryValue(String key) {
    for (final entry in uri.queryParameters.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
    }
    return null;
  }

  if ((queryValue('payment') ?? '').toLowerCase() != 'forte') return null;
  final orderId =
      (path == '/profile'
          ? queryValue('setup') ?? queryValue('topup')
          : queryValue('order')) ??
      '';
  if (!RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  ).hasMatch(orderId)) {
    return null;
  }

  final status = (queryValue('status') ?? '').toLowerCase().replaceAll(
    RegExp('[^a-z]'),
    '',
  );
  if (const {
    'cancelled',
    'canceled',
    'cancelledbyuser',
    'canceledbyuser',
  }.contains(status)) {
    return ForteCheckoutReturn.cancelled;
  }
  return ForteCheckoutReturn.completed;
}

@visibleForTesting
String forteCheckoutAcceptLanguage(String languageCode) {
  return switch (languageCode.toLowerCase()) {
    'kk' => 'kk-KZ,kk;q=1.0,ru;q=0.8',
    _ => 'ru-RU,ru;q=1.0',
  };
}

@visibleForTesting
bool isAllowedForteCheckoutUri(Uri uri) {
  if (uri.scheme.toLowerCase() != 'https' ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443)) {
    return false;
  }
  final host = uri.host.toLowerCase();
  if (host == 'ecom.fortebank.com') {
    return uri.path == '/flex/' && uri.fragment.isEmpty;
  }
  if (host == 'bulka.com.kz') {
    return uri.path == '/payments/forte-widget' &&
        uri.query.isEmpty &&
        uri.fragment.isNotEmpty;
  }
  return false;
}

@visibleForTesting
Uri forteEmbeddedCheckoutUri(Uri uri) {
  if (uri.host.toLowerCase() != 'bulka.com.kz') return uri;
  return uri.replace(
    queryParameters: {...uri.queryParameters, 'embedded': 'app'},
  );
}

class FortePaymentScreen extends StatefulWidget {
  const FortePaymentScreen({
    required this.api,
    required this.operationId,
    required this.redirectUrl,
    this.checkoutId,
    this.cardSetup = false,
    this.personalAccountTopup = false,
    this.giftCheckout = false,
    this.giftTab,
    this.keepCheckoutOpenOnWeb = false,
    this.webReturnHint,
    this.statusTimeout = const Duration(minutes: 30),
    this.checkoutViewBuilder,
    super.key,
  });

  final BulkaApiClient api;
  final String operationId;
  final String redirectUrl;
  final String? checkoutId;
  final bool cardSetup;
  final bool personalAccountTopup;
  final bool giftCheckout;
  final BrowserCheckoutTab? giftTab;
  final bool keepCheckoutOpenOnWeb;
  final String? webReturnHint;
  @visibleForTesting
  final Duration statusTimeout;
  @visibleForTesting
  final Widget Function(ValueChanged<Uri> onReturn)? checkoutViewBuilder;

  @override
  State<FortePaymentScreen> createState() => _FortePaymentScreenState();
}

class _FortePaymentScreenState extends State<FortePaymentScreen> {
  Timer? _timer;
  Timer? _tabMonitor;
  BrowserCheckoutTab? _giftTab;
  late DateTime _deadline;
  String _paymentStatus = 'pending';
  String? _checkoutError;
  String? _statusError;
  bool _checking = false;
  bool _opening = false;
  bool _embeddedCheckoutVisible = false;
  bool _checkoutReturned = false;
  String? _topupReturnStatus;
  bool _closeConfirmationPending = false;
  bool _finished = false;
  bool _cardSaved = false;
  String? _refundStatus;
  late final String? _session;

  bool get _paid => _paymentStatus == 'paid';
  bool get _terminalFailure => isTerminalForteFailure(_paymentStatus);

  Uri? get _checkoutUri {
    final uri = Uri.tryParse(widget.redirectUrl);
    return uri != null && isAllowedForteCheckoutUri(uri) ? uri : null;
  }

  Uri? get _embeddedCheckoutUri {
    final uri = _checkoutUri;
    return uri == null ? null : forteEmbeddedCheckoutUri(uri);
  }

  bool get _supportsEmbeddedCheckout => !widget.keepCheckoutOpenOnWeb &&
      !_productCheckout && !widget.giftCheckout && supportsEmbeddedForteCheckout(
    isWeb: kIsWeb,
    platform: defaultTargetPlatform,
  );

  @override
  void initState() {
    super.initState();
    _session = widget.api.sessionCacheScope;
    if ((widget.giftCheckout || _productCheckout) && kIsWeb) {
      _giftTab = widget.giftTab;
      _tabMonitor = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if ((_productCheckout ? _giftTab?.orderClosed : _giftTab?.closed) == true && !_finished && mounted &&
            ModalRoute.of(context)?.isCurrent == true) {
          if (_productCheckout) { unawaited(_cancelCart()); } else { _finish(); }
        }
      });
    }
    _deadline = DateTime.now().add(widget.statusTimeout);
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_checkStatus()),
    );
    unawaited(_checkStatus());
    // Opening a fresh browser tab requires a user gesture.
    if (!widget.keepCheckoutOpenOnWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_startCheckout());
      });
    }
  }

  Future<void> _checkStatus({bool manual = false}) async {
    if (_checking ||
        !mounted ||
        _paid ||
        _terminalFailure ||
        _session != widget.api.sessionCacheScope) {
      return;
    }
    if (manual) {
      _deadline = DateTime.now().add(widget.statusTimeout);
      _timer?.cancel();
      _timer = Timer.periodic(
        const Duration(seconds: 3),
        (_) => unawaited(_checkStatus()),
      );
    }
    if (DateTime.now().isAfter(_deadline)) {
      _timer?.cancel();
      setState(() => _statusError = 'payment_timeout'.tr);
      return;
    }
    setState(() => _checking = true);
    try {
      final result = widget.personalAccountTopup
          ? await widget.api.checkPersonalAccountTopup(widget.operationId)
          : widget.cardSetup
          ? await widget.api
                .checkForteCardSetupStatus(widget.operationId)
                .timeout(const Duration(seconds: 8))
          : await widget.api.checkFortePaymentStatus(widget.operationId);
      if (!mounted || _cancellingCart || _session != widget.api.sessionCacheScope) return;
      final providerStatus =
          (result['paymentStatus'] ?? result['status'] ?? 'pending')
              .toString()
              .toLowerCase();
      final cardSaved = widget.cardSetup && result['cardSaved'] == true;
      final status = cardSaved ? 'paid' : providerStatus;
      setState(() {
        _paymentStatus = status;
        _cardSaved = cardSaved;
        _refundStatus = result['refundStatus']?.toString().toLowerCase();
        _statusError = null;
      });
      if (_paid || _terminalFailure) {
        _timer?.cancel();
        if ((_productCheckout || widget.cardSetup || widget.personalAccountTopup) &&
            !_closeConfirmationPending) {
          _finish();
        }
        if (!widget.cardSetup &&
            !widget.personalAccountTopup &&
            _terminalFailure) {
          unawaited(
            PendingForteOperationStore.clear(
              widget.api,
              expectedCheckoutId: widget.checkoutId,
            ),
          );
        }
      }
    } catch (_) {
      // Temporary network failures are retried until the deadline.
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _startCheckout() async {
    if (_paid || _terminalFailure) return;
    final uri = _checkoutUri;
    if (uri == null) {
      setState(() => _checkoutError = 'forte_checkout_invalid'.tr);
      return;
    }
    if (_supportsEmbeddedCheckout) {
      setState(() {
        _checkoutError = null;
        _embeddedCheckoutVisible = true;
        _opening = true;
      });
      return;
    }
    await _openHostedCheckout();
  }

  Future<void> _openHostedCheckout() async {
    if (_opening) return;
    final uri = _checkoutUri;
    if (uri == null) {
      setState(() => _checkoutError = 'forte_checkout_invalid'.tr);
      return;
    }
    setState(() {
      _opening = true;
      _checkoutError = null;
    });
    try {
      if ((widget.giftCheckout || _productCheckout) && kIsWeb) {
        if (_giftTab?.closed == false) return;
        final tab = BrowserCheckoutTab.open('gift_opening_payment'.tr);
        final random=Random.secure();
        final nonce=List.generate(16,(_)=>random.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
        if (tab != null && (_productCheckout?tab.navigateOrder(uri,nonce):tab.navigate(uri))) {
          _giftTab?.clearSignal();
          _giftTab = tab;
        } else {
          tab?.clearSignal();tab?.close();
          setState(() => _checkoutError = 'forte_payment_open_failed'.tr);
        }
        return;
      }
      final opened = await launchUrl(
        uri,
        mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.inAppBrowserView,
        browserConfiguration: const BrowserConfiguration(showTitle: false),
        webOnlyWindowName: !kIsWeb
            ? null
            : widget.keepCheckoutOpenOnWeb
            ? '_blank'
            : '_self',
      );
      if (!opened && mounted) {
        setState(() => _checkoutError = 'forte_payment_open_failed'.tr);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _checkoutError = 'forte_payment_open_failed'.tr);
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<bool> _openExternalCheckoutUri(Uri uri) async {
    final blockedSchemes = {'javascript', 'file', 'data', 'blob', 'about'};
    if (uri.scheme.isEmpty ||
        blockedSchemes.contains(uri.scheme.toLowerCase())) {
      return false;
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  void _handleCheckoutReturn(Uri uri) {
    if (_checkoutReturned) return;
    final result = forteCheckoutReturnFromUri(uri);
    if (result == null) return;
    if (_productCheckout && result == ForteCheckoutReturn.cancelled) {
      unawaited(_cancelCart());
      return;
    }
    if (widget.giftCheckout && result == ForteCheckoutReturn.cancelled) {
      _finish();
      return;
    }
    if (widget.personalAccountTopup) {
      if (uri.queryParameters['topup'] != widget.operationId ||
          _closeConfirmationPending) {
        return;
      }
      _checkoutReturned = true;
      _topupReturnStatus = uri.queryParameters['status'] ?? 'returned';
      _finish();
      return;
    }
    if (widget.cardSetup) {
      if (forteCardSetupReturnFromUri(uri)?.operationId != widget.operationId) {
        return;
      }
      if (result == ForteCheckoutReturn.cancelled) {
        unawaited(_cancelAndCloseCardSetup());
      } else {
        unawaited(_completeAndCloseCardSetup());
      }
      return;
    }
    setState(() {
      _checkoutReturned = true;
      _embeddedCheckoutVisible = false;
      _opening = false;
      _checkoutError = null;
    });
    unawaited(_checkStatus());
  }

  FortePaymentResult _result({
    required FortePaymentOutcome outcome,
    bool openOrders = false,
    bool cancelCardSetup = false,
  }) => FortePaymentResult(
    outcome: outcome,
    cardStatus: widget.cardSetup ? _paymentStatus : null,
    topupStatus: widget.personalAccountTopup
        ? (outcome == FortePaymentOutcome.pending
              ? _topupReturnStatus
              : _paymentStatus)
        : null,
    operationId: widget.operationId,
    checkoutId: widget.checkoutId,
    openOrders: openOrders,
    closedCart: _cancellingCart,
    cancelCardSetup: cancelCardSetup,
  );

  void _finish({bool openOrders = false, bool cancelCardSetup = false}) {
    if (!mounted || _finished) return;
    _finished = true;
    final outcome = _paid
        ? FortePaymentOutcome.paid
        : _terminalFailure
        ? FortePaymentOutcome.failed
        : FortePaymentOutcome.pending;
    Navigator.of(context).pop(
      _result(
        outcome: outcome,
        openOrders: openOrders,
        cancelCardSetup:
            cancelCardSetup && outcome == FortePaymentOutcome.pending,
      ),
    );
  }

  Future<void> _cancelAndCloseCardSetup() async {
    if (_finished || _closeConfirmationPending || !mounted) return;
    if (_paid || _terminalFailure) {
      _finish();
      return;
    }
    _closeConfirmationPending = true;
    _checkoutReturned = true;
    _timer?.cancel();
    try {
      await PendingCardSetupStore.markCancellationRequested(
        widget.api,
        widget.operationId,
      ).timeout(const Duration(seconds: 1));
    } catch (_) {
      // The owner repeats durable cancellation before a fresh card request.
    }
    if (mounted) _finish(cancelCardSetup: true);
  }

  Future<void> _completeAndCloseCardSetup() async {
    if (_finished || _closeConfirmationPending || !mounted) return;
    _checkoutReturned = true;
    _timer?.cancel();
    // The return URL is not proof of payment. One short authoritative read
    // catches success before the periodic poll without replacing the bank
    // form with an indefinite verification screen. Explicit Close still exits.
    try {
      final result = await widget.api
          .checkForteCardSetupStatus(widget.operationId)
          .timeout(const Duration(seconds: 2));
      if (_finished || !mounted || _session != widget.api.sessionCacheScope) {
        return;
      }
      final status = result['cardSaved'] == true
          ? 'paid'
          : (result['paymentStatus'] ?? result['status'] ?? 'pending')
                .toString()
                .toLowerCase();
      if (status == 'paid' || isTerminalForteFailure(status)) {
        setState(() => _paymentStatus = status);
        _finish();
        return;
      }
    } catch (_) {
      // Unknown bank results are reconciled by the durable cancellation API.
    }
    if (!_finished && mounted) await _cancelAndCloseCardSetup();
  }

  bool get _productCheckout => !widget.giftCheckout && !widget.personalAccountTopup &&
      !widget.cardSetup && widget.checkoutId != null;
  bool _cancellingCart = false;
  Future<void> _cancelCart() async {
    if (!mounted || _finished || _cancellingCart || _session != widget.api.sessionCacheScope) return;
    if (_paid || _terminalFailure) { _finish(); return; }
    _cancellingCart = true;
    _timer?.cancel();
    _giftTab?.close();
    setState(() {
      _checkoutReturned = true;
      _embeddedCheckoutVisible = false;
      _opening = false;
    });
    try {
      final reply = await widget.api.cancelCartPayment(widget.operationId).timeout(const Duration(seconds:10));
      if (!mounted || _finished || _session != widget.api.sessionCacheScope) return;
      _paymentStatus = _asString(reply['paymentStatus'] ?? reply['status']);
      if (_terminalFailure) await PendingForteOperationStore.clear(widget.api, expectedCheckoutId: widget.checkoutId);
    } catch (_) {
      // An unconfirmed cancellation stays recoverable in the cart.
    }
    if (mounted) _finish();
  }

  Future<void> _requestClose() async {
    if (_productCheckout) return _cancelCart();
    if (widget.giftCheckout) {
      _giftTab?.close();
      _finish();
      return;
    }
    if (widget.cardSetup) return _cancelAndCloseCardSetup();
    if (_closeConfirmationPending) return;
    if (_paid || _terminalFailure) {
      _finish();
      return;
    }
    _closeConfirmationPending = true;
    var shouldClose = false;
    try {
      shouldClose =
          await showDialog<bool>(
            context: context,
            animationStyle: BulkaMotion.reduced(context)
                ? AnimationStyle.noAnimation
                : null,
            builder: (dialogContext) => BulkaActionDialog(
              title: Text('forte_payment_close_confirm_title'.tr),
              content: Text('forte_payment_close_confirm_hint'.tr),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text('cancel_btn'.tr),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text('close_tooltip'.tr),
                ),
              ],
            ),
          ) ??
          false;
    } finally {
      _closeConfirmationPending = false;
    }
    if (!mounted) return;
    if (widget.personalAccountTopup &&
        (shouldClose || _paid || _terminalFailure)) {
      _topupReturnStatus = 'closed';
      _finish();
      return;
    }
    if (!shouldClose) return;
    setState(() {
      _checkoutReturned = true;
      _embeddedCheckoutVisible = false;
      _opening = false;
    });
    if (!widget.cardSetup) await _checkStatus(manual: true);
    if (mounted) _finish();
  }

  void _handleEmbeddedReady() {
    if (!mounted) return;
    setState(() {
      _opening = false;
    });
  }

  void _handleEmbeddedUnavailable() {
    if (!mounted || _checkoutReturned) return;
    if (widget.cardSetup) {
      unawaited(_cancelAndCloseCardSetup());
      return;
    }
    setState(() {
      _embeddedCheckoutVisible = false;
      _opening = false;
      _checkoutError = 'forte_payment_embed_failed'.tr;
    });
  }

  void _showExternalOpenError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      bulkaSnackBar(content: Text('forte_external_app_failed'.tr)),
    );
  }

  @override
  void dispose() {
    _tabMonitor?.cancel();_giftTab?.clearSignal();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_cancellingCart) {
      return const PopScope(canPop: false, child: _PaymentDot());
    }
    final paid = _paid;
    final refunded = _paymentStatus == 'refunded';
    final terminalFailure = _terminalFailure;
    final verifying =
        (_checkoutReturned || _statusError != null) &&
        !paid &&
        !terminalFailure;
    final refundComplete = const {
      'succeeded',
      'not_required',
    }.contains(_refundStatus);
    final showEmbeddedCheckout =
        _embeddedCheckoutVisible && !paid && !terminalFailure;
    final title = widget.cardSetup
        ? paid
              ? 'card_setup_success'.tr
              : terminalFailure
              ? 'card_setup_failed'.tr
              : verifying
              ? 'card_setup_verifying'.tr
              : 'card_setup_confirm'.tr
        : paid
        ? 'payment_received'.tr
        : refunded
        ? 'payment_status_refunded'.tr
        : terminalFailure
        ? 'payment_failed'.tr
        : verifying
        ? 'forte_payment_pending_title'.tr
        : 'payment_confirm'.tr;
    final String? message = widget.personalAccountTopup && paid
        ? _accountText('credited')
        : widget.cardSetup
        ? paid
              ? _cardSaved && !refundComplete
                    ? 'card_setup_saved_refund_pending'.tr
                    : null
              : terminalFailure
              ? 'card_setup_failed_hint'.tr
              : null
        : paid
        ? 'payment_saved'.tr
        : refunded
        ? 'payment_refunded_hint'.tr
        : terminalFailure
        ? 'payment_not_charged'.tr
        : verifying
        ? 'forte_payment_pending_hint'.tr
        : kIsWeb && widget.keepCheckoutOpenOnWeb
        ? widget.webReturnHint ?? _accountText('checkoutTopupWebHint')
        : 'forte_payment_hint'.tr;

    return PopScope(
      canPop: paid || terminalFailure,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_requestClose());
      },
      child: Scaffold(
        backgroundColor: _storefrontBackground,
        appBar: AppBar(
          toolbarHeight: BulkaLayout.appBarHeight(context),
          leading: IconButton(
            tooltip: 'close_tooltip'.tr,
            icon: const Icon(Icons.close_rounded),
            onPressed: _requestClose,
          ),
        ),
        body: showEmbeddedCheckout
            ? SafeArea(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child:
                          widget.checkoutViewBuilder?.call(
                            _handleCheckoutReturn,
                          ) ??
                          ForteCheckoutWebView(
                            key: ValueKey(
                              'forte-webview-${widget.operationId}',
                            ),
                            initialUri: _embeddedCheckoutUri!,
                            onProgress: (_) {},
                            acceptLanguage: forteCheckoutAcceptLanguage(
                              AppLang.current,
                            ),
                            semanticLabel: 'forte_secure_page'.tr,
                            isReturnUri: (uri) =>
                                forteCheckoutReturnFromUri(uri) != null,
                            onReturn: _handleCheckoutReturn,
                            onReady: _handleEmbeddedReady,
                            onUnavailable: _handleEmbeddedUnavailable,
                            openExternalUri: _openExternalCheckoutUri,
                            onExternalOpenFailed: _showExternalOpenError,
                          ),
                    ),
                  ],
                ),
              )
            : SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          container: true,
                          liveRegion: true,
                          label: message == null ? title : '$title. $message',
                          excludeSemantics: true,
                          child: Column(
                            children: [
                              Icon(
                                paid
                                    ? Icons.check_circle_rounded
                                    : terminalFailure
                                    ? Icons.error_outline_rounded
                                    : Icons.credit_card_rounded,
                                color: paid
                                    ? _successGreen
                                    : terminalFailure
                                    ? _errorRed
                                    : _bulkaYellow,
                                size: 88,
                              ),
                              const SizedBox(height: 24),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: _headingFont,
                                  fontSize: BulkaTypeScale.titleLarge,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (message != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  message,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: BulkaTypeScale.body,
                                    height: 1.4,
                                    color: _textDark.withValues(alpha: 0.72),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!paid && !terminalFailure) ...[
                          const SizedBox(height: 28),
                          if (_checking && !verifying)
                            const CircularProgressIndicator(
                              color: _bulkaYellow,
                            ),
                          if (!verifying) ...[
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              child: GradientButton(
                                onPressed: _opening ? null : _startCheckout,
                                loading: _opening,
                                child: Text('forte_payment_open'.tr),
                              ),
                            ),
                          ],
                          if (verifying) ...[
                            SizedBox(
                              width: double.infinity,
                              child: GradientButton(
                                onPressed: _checking
                                    ? null
                                    : () =>
                                          unawaited(_checkStatus(manual: true)),
                                loading: _checking,
                                child: Text('forte_payment_check_status'.tr),
                              ),
                            ),
                            if (!widget.cardSetup &&
                                !widget.personalAccountTopup) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton(
                                  onPressed: () => _finish(openOrders: true),
                                  child: Text('forte_payment_my_orders'.tr),
                                ),
                              ),
                            ],
                          ],
                        ],
                        if ((_checkoutError ?? _statusError) != null) ...[
                          const SizedBox(height: 18),
                          Semantics(
                            liveRegion: true,
                            label: (_checkoutError ?? _statusError)!,
                            excludeSemantics: true,
                            child: Text(
                              (_checkoutError ?? _statusError)!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: _errorRed),
                            ),
                          ),
                        ],
                        if (_checkoutError != null &&
                            _supportsEmbeddedCheckout) ...[
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: _opening ? null : _openHostedCheckout,
                            child: Text('forte_payment_open_external'.tr),
                          ),
                        ],
                        if (paid || terminalFailure) ...[
                          const SizedBox(height: 28),
                          SizedBox(
                            width: double.infinity,
                            child: GradientButton(
                              onPressed: _finish,
                              child: Text(
                                paid
                                    ? 'payment_done'.tr
                                    : 'payment_back_cart'.tr,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
