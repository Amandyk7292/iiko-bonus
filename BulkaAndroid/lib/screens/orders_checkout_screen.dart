part of '../main.dart';

@visibleForTesting
Widget buildCheckoutScreenForTest({
  required BulkaApiClient api,
  required int total,
  required List<Map<String, dynamic>> cartItems,
  Future<FortePaymentOutcome> Function()? onSubmit,
  Future<XFile?> Function()? capturePickupPhoto,
  ValueChanged<String?>? onPickupPhotoSubmitted,
  bool closeFlow=false,
  String? initialCheckoutId,
}) => _CheckoutScreen(
  closeFlow:closeFlow,
  api: api,
  total: total,
  cartItems: cartItems,
  capturePickupPhoto: capturePickupPhoto,
  initialCheckoutId: initialCheckoutId,
  onSubmit: (details) async {
    onPickupPhotoSubmitted?.call(details.pickupPhotoId);
    return await onSubmit?.call() ?? FortePaymentOutcome.failed;
  },
);

class _CheckoutScreen extends StatefulWidget {
  const _CheckoutScreen({
    required this.api,
    required this.total,
    required this.cartItems,
    required this.onSubmit,
    this.initialCheckoutId,
    this.cartRevision,
    this.capturePickupPhoto,
    this.closeFlow = false,
    this.initialPromoCode,
    this.initialUseBonuses = false,
    this.initialCartQuote,
    this.pickupPreview,
  });

  final BulkaApiClient api;
  final int total;
  final List<Map<String, dynamic>> cartItems;
  final Future<FortePaymentOutcome> Function(_CheckoutDetails details) onSubmit;
  final String? initialCheckoutId;
  final bool closeFlow;
  final String? initialPromoCode;
  final bool initialUseBonuses;
  final _CartQuote? initialCartQuote;
  final _PickupPreview? pickupPreview;
  final String? cartRevision;
  final Future<XFile?> Function()? capturePickupPhoto;

  @override
  State<_CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<_CheckoutScreen> {
  late final _LiveRefresh _live;
  late final StreamSubscription<Map<String, dynamic>> _scheduleEvents;
  final _scheduleOptions = ValueNotifier<List<_PickupSlot>?>(const []);
  bool _scheduleNeedsRefresh = false;
  int _scheduleRevision = 0;
  String? _scheduleError;
  bool _preferencesReady = false;
  final _promoController = TextEditingController();
  final _commentController = TextEditingController();
  _OrderType _orderType = _OrderType.pickup;
  String _branch = '';
  String? _branchId;
  DeliveryAddress? _deliveryAddress;
  _PickupSlot? _scheduledSlot;
  List<BakeryLocation> _locations = const [];
  bool _deliveryAvailable = false;
  bool _deliveryAvailabilityChecked = false;
  bool _isSubmitting = false;
  bool _isManagingPaymentMethod = false;
  bool _isManagingPickupPhoto = false;
  bool _pickupPhotoLocked = false;
  String? _pickupPhotoId;
  bool _isQuoting = false;
  bool _quotePending = false;
  bool _quoteFeedbackPending = false;
  bool _isApplyingPromo = false;
  bool _quoteValid = false;
  String _promoInputText = '';
  String _appliedPromoCode = '';
  String? _inflightQuoteKey;
  String? _lastQuotedKey;
  Timer? _quoteFreshness;
  Future<void>? _quoteFlight;
  Future<void>? _liveCheckoutFlight;
  bool _isSelectingBranch = false;
  bool _isSelectingAddress = false;
  bool _isSelectingTime = false;
  String? _scheduleKey;
  Future<bool>? _scheduleFlight;
  String? _scheduleFlightKey;
  int? _scheduleFlightRevision;
  bool? _forteAvailable;
  bool _usePersonalAccount = false;
  bool _personalAccountAvailable = false;
  double? _personalAccountBalance;
  bool _personalAccountCanTopUp = false;
  int _accountRefreshRevision = 0;
  bool _checkingPaymentAvailability = false;
  bool _onlineOrderingDisabled = false;
  String? _selectedPaymentMethodId;
  bool _savedCardsResolved = false;
  bool _payWithNewCard = false;
  int _discount = 0;
  late bool _useBonuses = widget.initialUseBonuses;
  int? _bonusAvailable;
  int _bonusMaximum = 0;
  int _bonusSpent = 0;
  int? _quotedTotal;
  int? _quotedSubtotal;
  int? _quotedDeliveryFee;
  String? _deliveryQuoteToken;
  String? _quoteError;
  int _branchTimezoneOffsetMinutes = 300;
  int _quoteRevision = 0;
  String _checkoutId = _newCheckoutId();

  bool get _pickupSheet => widget.closeFlow;
  bool get _usesDelivery => _orderType == _OrderType.delivery;
  String _draftKey(String base) =>
      customerPreferenceKey(base, widget.api.sessionCacheScope);
  void _updateCheckoutState(VoidCallback update) => setState(update);

  @override
  void initState() {
    super.initState();
    final initialCheckoutId = widget.initialCheckoutId;
    _pickupPhotoLocked = initialCheckoutId != null;
    if (initialCheckoutId != null &&
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          caseSensitive: false,
        ).hasMatch(initialCheckoutId)) {
      _checkoutId = initialCheckoutId;
    }
    _promoController.addListener(_refreshPromoButton);
    _promoController.addListener(_saveDraft);
    _commentController.addListener(_saveDraft);
    _onlineOrderingDisabled = widget.api.onlineOrderingDisabled;
    unawaited(
      _loadCheckoutPreferences().whenComplete(() {
        if (mounted) setState(() => _preferencesReady = true);
      }),
    );
    _live = _LiveRefresh(
      widget.api,
      {
        'locations',
        'menu',
        'checkout',
        'settings',
        'customer.updated',
        'loyalty',
      },
      _refreshLiveCheckout,
      busy: () =>
          !_preferencesReady ||
          _isSubmitting ||
          _isManagingPaymentMethod ||
          _isQuoting,
      acceptEvent: _matchesCheckoutBranch,
    );
    _scheduleEvents = widget.api.customerEvents.listen((event) {
      if (!_matchesCheckoutBranch(event)) return;
      if (_dataEventMatches(event, {'locations', 'locations.updated'}) ||
          (_dataEventMatches(event, {'menu'}) &&
              _asMap(event['data'])['inventory'] == true)) {
        _scheduleNeedsRefresh = true;
        _live.request(immediate: true);
      }
    });
    unawaited(_loadPaymentAvailability());
  }

  bool _matchesCheckoutBranch(Map<String, dynamic> event) {
    // Any candidate can become the next available delivery branch.
    if (_usesDelivery) return true;
    final eventBranch = _asMap(event['data'])['branchId'];
    return eventBranch == null ||
        eventBranch == '' ||
        _branchId == null ||
        eventBranch == _branchId;
  }

  bool get _usesNewCard =>
      _payWithNewCard ||
      !widget.api.forteCardSetupAvailable ||
      (_savedCardsResolved && _selectedPaymentMethodId == null);

  int get _accountShortfallMinor {
    final balance = _personalAccountBalance;
    if (!_usePersonalAccount ||
        !_personalAccountAvailable ||
        balance == null ||
        !_hasCurrentQuote) {
      return 0;
    }
    return max(0, _quotedTotal! * 100 - (balance * 100).round());
  }

  int? get _shortfallTopupAmount {
    final shortfall = _accountShortfallMinor;
    if (!_personalAccountCanTopUp || shortfall == 0 || shortfall > 20000000) {
      return null;
    }
    return max(100, (shortfall + 99) ~/ 100);
  }

  bool get _selectedPaymentAvailable =>
      !_onlineOrderingDisabled &&
      (_usePersonalAccount
          ? _personalAccountAvailable && _accountShortfallMinor == 0
          : _forteAvailable == true &&
                (_selectedPaymentMethodId != null || _usesNewCard));

  void _refreshPromoButton() {
    // TextEditingController also notifies about cursor/focus changes.
    final text = _promoController.text.trim();
    if (!mounted || text == _promoInputText) return;
    setState(() => _promoInputText = text);
  }

  _PickupSlot _slotFromDate(
    DateTime date, {
    DateTime? endDate,
    int? remaining,
    _OrderType? orderType,
    int? timezoneOffsetMinutes,
    DateTime? serverNow,
  }) {
    final offset = timezoneOffsetMinutes ?? _branchTimezoneOffsetMinutes;
    final startsAt = date.toUtc();
    final endsAt = (endDate ?? startsAt.add(const Duration(hours: 1))).toUtc();
    final local = branchWallClock(startsAt, offset);
    final end = branchWallClock(endsAt, offset);
    final branchNow = branchWallClock(
      serverNow?.toUtc() ?? DateTime.now().toUtc(),
      offset,
    );
    final today = DateTime(branchNow.year, branchNow.month, branchNow.day);
    final slotDay = DateTime(local.year, local.month, local.day);
    final dayOffset = slotDay.difference(today).inDays;
    final dayLabel = dayOffset == 0
        ? 'checkout_today'.tr
        : dayOffset == 1
        ? 'checkout_tomorrow'.tr
        : formatUiDate(context, local);
    return _PickupSlot(
      label:
          '${dayOffset != 0 ? '$dayLabel, ' : ''}${_clockLabel(local)}–${_clockLabel(end)}',
      value: startsAt.toIso8601String(),
      startsAt: local,
      endsAt: end,
      timezoneOffsetMinutes: offset,
      serverNow: branchNow,
      remaining: remaining,
    );
  }

  _PickupSlot _slotFromFulfillment(
    FulfillmentSlot slot, {
    _OrderType? orderType,
  }) {
    return _slotFromDate(
      slot.startsAt,
      endDate: slot.endsAt,
      remaining: slot.remaining,
      orderType: orderType,
      timezoneOffsetMinutes: slot.timezoneOffsetMinutes,
      serverNow: slot.serverTime,
    );
  }

  Future<void> _restoreScheduledSlot(DateTime savedScheduledAt) async {
    final location = _effectiveLocation;
    if (location == null) return;
    try {
      final slots = await widget.api.getFulfillmentSlots(
        branchId: location.id,
        orderType: _orderType.wireValue,
        days: 1,
        productIds: widget.cartItems
            .map((item) => _asString(item['id']))
            .toList(),
      );
      FulfillmentSlot? matchingSlot;
      for (final slot in slots) {
        if (slot.startsAt.isAtSameMomentAs(savedScheduledAt.toUtc())) {
          matchingSlot = slot;
          break;
        }
      }
      if (!mounted) return;
      if (matchingSlot == null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_draftKey('checkout_scheduled_at'));
        return;
      }
      final restored = _slotFromFulfillment(
        matchingSlot,
        orderType: _orderType,
      );
      setState(() {
        _branchTimezoneOffsetMinutes = matchingSlot!.timezoneOffsetMinutes;
        _scheduledSlot = restored;
      });
      await _refreshQuote();
    } catch (_) {
      // Keep checkout usable; the customer can select a fresh slot manually.
    }
  }

  String _clockLabel(DateTime value) => formatUiTime(context, value);

  void _saveDraft() {
    if (!_preferencesReady) return;
    unawaited(_persistDraft());
  }

  Future<void> _persistDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString('selected_order_type', _orderType.wireValue),
      prefs.setString(_draftKey('checkout_promo'), _promoController.text),
      prefs.setString(_draftKey('checkout_comment'), _commentController.text),
      if (_scheduledSlot == null)
        prefs.remove(_draftKey('checkout_scheduled_at'))
      else
        prefs.setString(
          _draftKey('checkout_scheduled_at'),
          _scheduledSlot!.value,
        ),
    ]);
  }

  BakeryLocation? get _selectedBranchLocation {
    for (final location in _locations) {
      if ((_branchId != null && location.id == _branchId) ||
          location.displayLabel == _branch ||
          location.name == _branch) {
        return location;
      }
    }
    return null;
  }

  double _distanceToAddressKm(
    BakeryLocation location,
    DeliveryAddress address,
  ) {
    final latitude = location.latitude;
    final longitude = location.longitude;
    if (latitude == null || longitude == null) return double.infinity;
    return distanceBetweenCoordinatesKm(
      firstLatitude: latitude,
      firstLongitude: longitude,
      secondLatitude: address.location.latitude,
      secondLongitude: address.location.longitude,
    );
  }

  BakeryLocation? get _deliveryBranchLocation {
    final address = _deliveryAddress;
    if (address == null) return null;
    final candidates =
        _locations
            .where(
              (location) =>
                  location.active &&
                  location.deliveryEnabled &&
                  location.city.trim().toLowerCase() ==
                      address.location.city.trim().toLowerCase() &&
                  location.latitude != null &&
                  location.longitude != null,
            )
            .toList()
          ..sort(
            (left, right) => _distanceToAddressKm(
              left,
              address,
            ).compareTo(_distanceToAddressKm(right, address)),
          );
    return candidates.isEmpty ? null : candidates.first;
  }

  BakeryLocation? get _effectiveLocation =>
      _usesDelivery ? _deliveryBranchLocation : _selectedBranchLocation;

  @override
  void dispose() {
    _live.dispose();
    unawaited(_scheduleEvents.cancel());
    _scheduleOptions.dispose();
    _quoteFreshness?.cancel();
    _promoController.removeListener(_refreshPromoButton);
    _promoController.removeListener(_saveDraft);
    _commentController.removeListener(_saveDraft);
    _promoController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _selectBranch() async {
    if (_isSelectingBranch || _isSubmitting || _pickupPhotoLocked) return;
    setState(() => _isSelectingBranch = true);
    try {
      final selected = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => LocationsScreen(orderType: _orderType.wireValue),
        ),
      );
      if (!mounted ||
          _isSubmitting ||
          _pickupPhotoLocked ||
          selected == null ||
          selected.trim().isEmpty) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selected_bakery_location', selected);
      if (!mounted) return;
      _quoteRevision++;
      setState(() {
        _branch = selected;
        _branchId = prefs.getString('selected_bakery_location_id');
        _scheduledSlot = null;
        _quoteValid = false;
        _quotedTotal = null;
        _quoteError = null;
      });
      await _persistDraft();
    } finally {
      if (mounted) setState(() => _isSelectingBranch = false);
    }
  }

  Future<void> _selectDeliveryAddress() async {
    if (_isSelectingAddress || _isSubmitting) return;
    setState(() => _isSelectingAddress = true);
    try {
      final selected = await Navigator.of(context).push<DeliveryAddress>(
        MaterialPageRoute(
          builder: (_) => AddressSelectionScreen(api: widget.api),
        ),
      );
      if (!mounted || selected == null) return;
      if (jsonEncode(_deliveryAddress?.toOrderPayload()) ==
          jsonEncode(selected.toOrderPayload())) {
        unawaited(_refreshQuote());
        return;
      }
      _quoteRevision++;
      setState(() {
        _deliveryAddress = selected;
        _scheduledSlot = null;
        _quoteValid = false;
        _quotedTotal = null;
        _quoteError = null;
      });
      await _persistDraft();
      unawaited(_refreshQuote());
    } finally {
      if (mounted) setState(() => _isSelectingAddress = false);
    }
  }

  Future<void> _selectScheduledTime() async {
    if (_isSelectingTime || _isSubmitting) return;
    if (!_usesDelivery && _branch.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('checkout_branch_required'.tr)),
      );
      return;
    }
    if (_usesDelivery && _deliveryAddress == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('checkout_delivery_address_required'.tr)),
      );
      return;
    }
    if (_usesDelivery && _deliveryBranchLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('checkout_delivery_unavailable'.tr)),
      );
      return;
    }
    final location = _effectiveLocation;
    if (location == null) return;
    setState(() => _isSelectingTime = true);
    try {
      // Present the sheet immediately; cached slots stay visible during refresh.
      unawaited(_loadScheduleOptions());
      if (!mounted) return;
      final selected = await showModalBottomSheet<_PickupSlot>(
        context: context,
        sheetAnimationStyle: BulkaMotion.sheetStyle(context),
        isScrollControlled: true,
        backgroundColor: _storefrontBackground,
        builder: (sheetContext) => _liveScheduleSheet(),
      );
      if (mounted && selected != null) {
        final current = _scheduleOptions.value
            ?.where((slot) => slot.value == selected.value)
            .firstOrNull;
        if (current == null) return;
        setState(() {
          _scheduledSlot = current;
          _quoteValid = false;
        });
        await _persistDraft();
        unawaited(_refreshQuote());
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text(localizeErrorMessage(error))));
    } finally {
      if (mounted) setState(() => _isSelectingTime = false);
    }
  }

  bool get _canQuote =>
      !_onlineOrderingDisabled &&
      (_usesDelivery || _scheduledSlot != null) &&
      (_usesDelivery
          ? _deliveryAddress?.hasValidCoordinates == true
          : _branch.trim().isNotEmpty &&
                _effectiveLocation?.active == true &&
                _effectiveLocation?.supports(_orderType.wireValue) == true);

  Future<bool> _revalidateScheduledSlot() async {
    if (_usesDelivery) return true;
    if (_scheduledSlot == null || !await _loadScheduleOptions()) return false;
    return _applyScheduleToSelection();
  }

  Future<void> _submit() async {
    if (_isManagingPaymentMethod || _isManagingPickupPhoto) return;
    if (_onlineOrderingDisabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('checkout_online_ordering_disabled'.tr)),
      );
      return;
    }
    if (!_selectedPaymentAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(
          content: Text(
            _forteAvailable == true && _selectedPaymentMethodId == null
                ? 'payment_methods_empty'.tr
                : 'checkout_forte_unavailable'.tr,
          ),
        ),
      );
      return;
    }
    if (!_usesDelivery && _branch.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('checkout_branch_required'.tr)),
      );
      return;
    }
    if (_usesDelivery &&
        (_deliveryAddress == null || !_deliveryAddress!.hasValidCoordinates)) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('checkout_delivery_address_required'.tr)),
      );
      return;
    }
    if (!_usesDelivery && _scheduledSlot == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text('checkout_time_required'.tr)));
      return;
    }
    if (_isSubmitting) return;
    if (_hasUnappliedPromo) return;
    if (!_hasCurrentQuote) {
      await _refreshQuote();
      return;
    }
    final submittedQuoteKey = _currentQuoteKey;
    final submittedTotal = _quotedTotal;
    final submittedBonusSpent = _bonusSpent;
    final submittedUseBonuses = _useBonuses;
    final submittedUsePersonalAccount = _usePersonalAccount;
    final submittedUseNewCard = !submittedUsePersonalAccount && _usesNewCard;
    final submittedPaymentMethodId =
        submittedUsePersonalAccount || submittedUseNewCard
        ? null
        : _selectedPaymentMethodId;
    final submittedPickupPhotoId = _usesDelivery ? null : _pickupPhotoId;
    setState(() => _isSubmitting = true);
    try {
      // Background refresh keeps the button steady. A tap still waits for the
      // latest server checks before creating a payment, using only this cart.
      await _liveCheckoutFlight;
      await _quoteFlight;
      if (!mounted) return;
      if (!await _revalidateScheduledSlot()) {
        if (mounted) setState(() => _isSubmitting = false);
        return;
      }
      await _refreshQuote(allowDuringSubmission: true);
      if (!mounted) return;
      if (!_hasCurrentQuote ||
          !_selectedPaymentAvailable ||
          _hasUnappliedPromo ||
          _currentQuoteKey != submittedQuoteKey ||
          _quotedTotal != submittedTotal ||
          _bonusSpent != submittedBonusSpent ||
          _useBonuses != submittedUseBonuses ||
          _usePersonalAccount != submittedUsePersonalAccount ||
          (!_usesDelivery && _pickupPhotoId != submittedPickupPhotoId) ||
          (!_usePersonalAccount &&
              (_usesNewCard != submittedUseNewCard ||
                  (!submittedUseNewCard &&
                      _selectedPaymentMethodId != submittedPaymentMethodId)))) {
        setState(() => _isSubmitting = false);
        // A refreshed price requires another explicit tap at the new amount.
        if (_hasCurrentQuote &&
            (_quotedTotal != submittedTotal ||
                _bonusSpent != submittedBonusSpent)) {
          ScaffoldMessenger.of(context).showSnackBar(
            bulkaSnackBar(content: Text('checkout_price_checked'.tr)),
          );
        }
        return;
      }
      // Freeze the validated request before asynchronous draft persistence.
      // Later UI or account updates must not change the amount or card paid.
      final details = _CheckoutDetails(
        checkoutId: _checkoutId,
        paymentMethod: submittedUsePersonalAccount
            ? 'personal_account'
            : 'forte_card',
        expectedTotal: submittedTotal!.toDouble(),
        orderType: _orderType,
        savedPaymentMethodId: submittedPaymentMethodId,
        useNewCard: submittedUseNewCard,
        useBonuses: submittedUseBonuses,
        bonusSpent: submittedBonusSpent,
        deliveryQuoteToken: _deliveryQuoteToken,
        branch: _usesDelivery ? null : _branch,
        branchId: _usesDelivery ? null : _branchId,
        scheduledAt: _usesDelivery ? null : _scheduledSlot!.value,
        deliveryAddress: _usesDelivery ? _deliveryAddress : null,
        promoCode: _appliedPromoCode,
        comment: _commentController.text.trim(),
        pickupPhotoId: submittedPickupPhotoId,
      );
      final prefs = await SharedPreferences.getInstance();
      // Keep the id before the network call. A crash after the order is
      // created but before the response is received must still retry the
      // same idempotent request after restart.
      await Future.wait([
        prefs.setString(_draftKey('checkout_id'), details.checkoutId),
        if (widget.cartRevision != null)
          prefs.setString(
            _draftKey('checkout_cart_revision'),
            widget.cartRevision!,
          ),
        prefs.setString(
          _draftKey('checkout_id_created_at'),
          DateTime.now().toUtc().toIso8601String(),
        ),
      ]);
      // Once a request can reach the server, the optional photo belongs to
      // that same idempotent checkout until payment is terminal.
      setState(() => _pickupPhotoLocked = true);
      final outcome = await widget.onSubmit(details);
      if (!mounted) return;
      if (outcome != FortePaymentOutcome.pending && ModalRoute.of(context)?.isCurrent == true) {
        await _showPaymentDot(context, outcome, details.expectedTotal?.round());
      }
      if (mounted && outcome == FortePaymentOutcome.paid) {
        final prefs = await SharedPreferences.getInstance();
        await Future.wait([
          prefs.remove(_draftKey('checkout_scheduled_at')),
          prefs.remove(_draftKey('checkout_phone')),
          prefs.remove(_draftKey('checkout_promo')),
          prefs.remove(_draftKey('checkout_comment')),
          prefs.remove(_draftKey('checkout_preorder_fulfillment')),
          prefs.remove(_draftKey('checkout_id')),
          prefs.remove(_draftKey('checkout_cart_revision')),
          prefs.remove(_draftKey('checkout_id_created_at')),
          prefs.remove(_draftKey('checkout_pickup_photo')),
        ]);
        if (mounted) Navigator.pop(context, true);
      }
      if (mounted && outcome != FortePaymentOutcome.paid) {
        setState(() {
          _isSubmitting = false;
          _pickupPhotoLocked = outcome == FortePaymentOutcome.pending;
          // Keep the id while Forte is still pending so a retry resumes the
          // same idempotent operation. A terminal failure clears the pending
          // record and is the only safe point to issue a new checkout id.
          if (outcome == FortePaymentOutcome.failed || outcome == FortePaymentOutcome.closed) {
            _checkoutId = _newCheckoutId();
            unawaited(
              Future.wait([
                prefs.remove(_draftKey('checkout_id')),
                prefs.remove(_draftKey('checkout_cart_revision')),
                prefs.remove(_draftKey('checkout_id_created_at')),
              ]),
            );
          }
        });
        if ((outcome == FortePaymentOutcome.closed || outcome == FortePaymentOutcome.pending) &&
            ModalRoute.of(context)?.isCurrent == true && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      }
    } catch (error) {
      if (!mounted) return;
      final stockRejection = _checkoutCartRejection(error);
      if (stockRejection == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(localizeErrorMessage(error))),
        );
      }
      setState(() {
        _isSubmitting = false;
        if (stockRejection != null) {
          _quoteError = stockRejection.message;
          _quoteValid = false;
        }
        if (error is ApiException &&
            error.code == 'PERSONAL_ACCOUNT_INSUFFICIENT') {
          _accountRefreshRevision++;
        }
      });
      if (error is ApiException &&
          const {
            'PAYMENT_SESSION_CLOSED',
            'PERSONAL_ACCOUNT_INSUFFICIENT',
            'PICKUP_PHOTO_EXPIRED',
            'PICKUP_PHOTO_PRINTER_UNAVAILABLE',
            'PICKUP_PHOTO_PICKUP_ONLY',
            'CHECKOUT_QUOTE_CHANGED',
            'CHECKOUT_BONUS_CHANGED',
            'CHECKOUT_BONUS_UNAVAILABLE',
          }.contains(error.code)) {
        setState(() {
          _checkoutId = _newCheckoutId();
          _pickupPhotoLocked = false;
        });
        final prefs = await SharedPreferences.getInstance();
        await Future.wait([
          prefs.remove(_draftKey('checkout_id')),
          prefs.remove(_draftKey('checkout_cart_revision')),
          prefs.remove(_draftKey('checkout_id_created_at')),
        ]);
        if (!mounted) return;
      }
      if (error is ApiException &&
          const {
            'CHECKOUT_QUOTE_CHANGED',
            'CHECKOUT_BONUS_CHANGED',
            'CHECKOUT_BONUS_UNAVAILABLE',
          }.contains(error.code)) {
        _quoteValid = false;
        await _refreshQuote();
      }
    }
  }

  @override
  Widget build(BuildContext context) => _buildCheckoutScreen(context);
}

