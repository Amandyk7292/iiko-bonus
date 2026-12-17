part of '../main.dart';

class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({required this.api, super.key});

  final BulkaApiClient api;

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  List<Map<String, dynamic>> _methods = const [];
  bool _loading = true;
  String? _error;
  final Set<String> _busyMethodIds = {};
  bool _defaultUpdateInFlight = false;
  bool _adding = false;
  bool _returning = false;
  _CardOutcome? _outcome;
  String? _removalId;
  String? _removalLabel;

  void _showOutcome(_CardOutcome result) {
    if (mounted && _liveSession == widget.api.sessionCacheScope) {
      setState(() => _outcome = result);
    }
  }

  void _dismissOutcome() => setState(() {
    _outcome = null;
    _removalId = null;
    _removalLabel = null;
  });

  void _actOnOutcome() {
    final result = _outcome;
    final id = _pendingSetupId;
    final retry = _removalId;
    _dismissOutcome();
    if (result == _CardOutcome.removalError && retry != null) {
      if (_methods.any((m) => m['id'] == retry)) {
        unawaited(_remove(retry));
      } else {
        unawaited(_load());
      }
      return;
    }
    if (result == _CardOutcome.removed) return;
    if (result == _CardOutcome.unavailable && id != null) {
      unawaited(
        _reconcileCardSetupReturn((
          operationId: id,
          outcome: ForteCheckoutReturn.completed,
        )),
      );
    } else if (result == _CardOutcome.declined ||
        result == _CardOutcome.failed) {
      unawaited(_addCard());
    } else if (result != _CardOutcome.saved) {
      unawaited(_load());
    }
  }

  bool _reconcilingReturn = false;
  String? _pendingSetupId;
  int _loadRevision = 0;
  int _mutationRevision = 0;
  bool _reloadAfterMutation = false;
  late _LiveRefresh _live;
  String? _liveSession;

  static const _requestTimeout = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    _bindLive();
    unawaited(_restoreSetup());
  }

  void _bindLive() {
    _liveSession = widget.api.sessionCacheScope;
    _live = _LiveRefresh(
      widget.api,
      {'payment.methods.updated'},
      _load,
      active: () => mounted && _liveSession == widget.api.sessionCacheScope,
      busy: () =>
          _loading ||
          _adding ||
          _busyMethodIds.isNotEmpty ||
          _defaultUpdateInFlight,
    );
  }

  @override
  void didUpdateWidget(covariant PaymentMethodsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api ||
        _liveSession != widget.api.sessionCacheScope) {
      _live.dispose();
      _loadRevision++;
      _outcome = null;
      _removalId = null;
      _removalLabel = null;
      _busyMethodIds.clear();
      _methods = const [];
      _pendingSetupId = null;
      _bindLive();
      unawaited(_restoreSetup());
    }
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  Future<void> _restoreSetup() async {
    final returned = forteCardSetupReturnFromUri(currentClientUri());
    _returning = returned != null;
    String? pending;
    try {
      pending = await PendingCardSetupStore.load(widget.api);
    } catch (_) {}
    if (!mounted) return;
    final id = returned?.operationId ?? pending;
    if (id == null) {
      await _load();
      return;
    }
    _pendingSetupId = id;
    if (returned != null) {
      try {
        await PendingCardSetupStore.save(widget.api, id);
        publishClientRoute(Uri(path: '/profile'), replace: true);
      } catch (_) {
        // A storage failure must not trap the saved-cards screen in loading.
        // Keep the return URL so the operation can still be recovered.
      }
    }
    if (!mounted) return;
    // Returning to the list ends an unfinished form. The server retains any
    // unsettled transaction for reconciliation after acknowledging closure.
    await Future.wait([
      _load(),
      _reconcileCardSetupReturn((
        operationId: id,
        outcome: returned?.outcome ?? ForteCheckoutReturn.cancelled,
      ), notify: returned != null),
    ]);
  }

  Future<void> _reconcileCardSetupReturn(
    ({String operationId, ForteCheckoutReturn outcome}) cardSetupReturn, {
    bool notify = true,
  }) async {
    if (_reconcilingReturn) return;
    _returning = notify;
    final session = widget.api.sessionCacheScope;
    if (mounted) {
      setState(() {
        _reconcilingReturn = true;
        _pendingSetupId = cardSetupReturn.operationId;
      });
    }
    try {
      if (cardSetupReturn.outcome == ForteCheckoutReturn.completed) {
        try {
          final status = await widget.api
              .checkForteCardSetupStatus(cardSetupReturn.operationId)
              .timeout(const Duration(seconds: 2));
          if (!mounted || session != widget.api.sessionCacheScope) return;
          final outcome = _CardOutcome.from(status);
          if (outcome != _CardOutcome.waiting) {
            await PendingCardSetupStore.clear(
              widget.api,
              cardSetupReturn.operationId,
            );
            if (_pendingSetupId == cardSetupReturn.operationId) {
              _pendingSetupId = null;
            }
            if (!mounted || session != widget.api.sessionCacheScope) return;
            if (notify) _showOutcome(outcome);
            unawaited(_load());
            return;
          }
        } catch (_) {
          // No success proof: retire the form without reopening its token.
        }
      }
      final result = await PendingCardSetupStore.cancel(
        widget.api,
        cardSetupReturn.operationId,
      );
      if (!mounted || session != widget.api.sessionCacheScope) return;
      if (_pendingSetupId == cardSetupReturn.operationId) {
        _pendingSetupId = null;
      }
      if (notify) {
        final checking =
            cardSetupReturn.outcome == ForteCheckoutReturn.completed &&
            result['paymentStatus'] == 'pending' &&
            result['cardSaved'] != true;
        _showOutcome(
          checking ? _CardOutcome.waiting : _CardOutcome.from(result),
        );
      }
      unawaited(_load());
    } catch (_) {
      if (notify && session == widget.api.sessionCacheScope) {
        _showOutcome(_CardOutcome.unavailable);
      }
    } finally {
      if (mounted) {
        setState(() {
          _returning = false;
          _reconcilingReturn = false;
        });
      }
    }
  }

  Future<void> _load() async {
    if (_busyMethodIds.isNotEmpty || _defaultUpdateInFlight) {
      _reloadAfterMutation = true;
      return;
    }
    final revision = ++_loadRevision;
    final mutationRevision = _mutationRevision;
    final session = widget.api.sessionCacheScope;
    if (mounted) {
      setState(() {
        _loading = _methods.isEmpty;
        _error = null;
      });
    }
    try {
      final methods = await widget.api.getFortePaymentMethods().timeout(
        _requestTimeout,
      );
      if (!mounted ||
          revision != _loadRevision ||
          session != widget.api.sessionCacheScope) {
        return;
      }
      if (mutationRevision != _mutationRevision) {
        _reloadAfterMutation = true;
        return;
      }
      setState(() => _methods = methods);
    } catch (_) {
      if (mounted &&
          revision == _loadRevision &&
          session == widget.api.sessionCacheScope) {
        setState(() => _error = 'payment_methods_load_error'.tr);
      }
    } finally {
      if (mounted && revision == _loadRevision) {
        setState(() => _loading = false);
      }
      _flushDeferredLoad();
    }
  }

  void _flushDeferredLoad() {
    if (!mounted ||
        !_reloadAfterMutation ||
        _busyMethodIds.isNotEmpty ||
        _defaultUpdateInFlight) {
      return;
    }
    _reloadAfterMutation = false;
    unawaited(_load());
  }

  Future<void> _setDefault(String id) async {
    if (_defaultUpdateInFlight || _busyMethodIds.contains(id)) return;
    final previousDefaultId = _methods
        .where((method) => method['isDefault'] == true)
        .map((method) => (method['id'] ?? '').toString())
        .firstOrNull;
    setState(() {
      _mutationRevision++;
      _defaultUpdateInFlight = true;
      _busyMethodIds.add(id);
      _methods = [
        for (final method in _methods)
          {...method, 'isDefault': (method['id'] ?? '').toString() == id},
      ];
    });
    try {
      await widget.api.setDefaultFortePaymentMethod(id);
      unawaited(widget.api.isFortePaymentAvailable().catchError((_) => false));
    } catch (_) {
      if (mounted) {
        setState(() {
          _methods = [
            for (final method in _methods)
              {
                ...method,
                'isDefault':
                    (method['id'] ?? '').toString() == previousDefaultId,
              },
          ];
        });
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text('payment_methods_update_error'.tr)),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _defaultUpdateInFlight = false;
          _busyMethodIds.remove(id);
        });
        _flushDeferredLoad();
      }
    }
  }

  Future<void> _addCard() async {
    if (_adding) return;
    if (_pendingSetupId == null &&
        _methods.length >= _maximumSavedPaymentMethods) {
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(content: Text('payment_methods_limit_reached'.tr)),
      );
      return;
    }
    setState(() => _adding = true);
    try {
      final session = widget.api.sessionCacheScope;
      final result = await PendingCardSetupStore.createOrResume(widget.api);
      if (!mounted || session != widget.api.sessionCacheScope) return;
      if (_CardOutcome.from(result) == _CardOutcome.saved) {
        _showOutcome(_CardOutcome.saved);
        _pendingSetupId = null;
        await _load();
        return;
      }
      if (isTerminalForteFailure((result['paymentStatus'] ?? '').toString())) {
        _pendingSetupId = null;
        _showOutcome(_CardOutcome.from(result));
        return;
      }
      final operationId = (result['operationId'] ?? '').toString();
      final redirectUrl = (result['redirectUrl'] ?? '').toString();
      if (operationId.isNotEmpty &&
          (result['canResume'] == false || result['cancelled'] == true)) {
        final closed = await PendingCardSetupStore.cancel(
          widget.api,
          operationId,
        );
        if (!mounted || session != widget.api.sessionCacheScope) return;
        _showOutcome(_CardOutcome.from(closed));
        unawaited(_load());
        return;
      }
      if (operationId.isEmpty || redirectUrl.isEmpty) {
        throw ApiException('payment_methods_add_error'.tr);
      }
      _pendingSetupId = operationId;
      if (!mounted) return;
      // A previous error banner must not fly into the bank route.
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      final setupResult = await Navigator.of(context).push<FortePaymentResult>(
        MaterialPageRoute(
          builder: (_) => FortePaymentScreen(
            api: widget.api,
            operationId: operationId,
            redirectUrl: redirectUrl,
            cardSetup: true,
          ),
        ),
      );
      if (!mounted || session != widget.api.sessionCacheScope) return;
      if (setupResult != null &&
          setupResult.outcome != FortePaymentOutcome.pending) {
        await PendingCardSetupStore.clear(widget.api, operationId);
        _pendingSetupId = null;
      }
      if (!mounted || session != widget.api.sessionCacheScope) return;
      if (setupResult == null || setupResult.cancelCardSetup) {
        await _reconcileCardSetupReturn((
          operationId: operationId,
          outcome: ForteCheckoutReturn.cancelled,
        ));
        return;
      }
      _showOutcome(
        setupResult.paid
            ? _CardOutcome.saved
            : setupResult.outcome == FortePaymentOutcome.pending
            ? _CardOutcome.waiting
            : _CardOutcome.from({
                'paymentStatus': setupResult.cardStatus ?? 'failed',
              }),
      );
      if (setupResult.paid) {
        await _load();
        unawaited(
          widget.api.isFortePaymentAvailable().catchError((_) => false),
        );
      }
    } catch (error) {
      if (error is ApiException &&
          error.code == 'CARD_SETUP_CANCEL_UNAVAILABLE' &&
          _pendingSetupId != null) {
        _showOutcome(_CardOutcome.unavailable);
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(_paymentMethodAddErrorMessage(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _remove(String id) async {
    if (_busyMethodIds.isNotEmpty || _adding) return;
    final live = _live;
    bool current() =>
        mounted &&
        identical(live, _live) &&
        _liveSession == widget.api.sessionCacheScope;
    final selected = _methods
        .where((m) => m['id'].toString() == id)
        .firstOrNull;
    if (selected == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => _RemoveCardDialog(
        brand: (selected['brand'] ?? '').toString().trim(),
        digits: (selected['lastFour'] ?? '').toString(),
      ),
    );
    if (confirmed != true || !current()) return;
    final removedIndex = _methods.indexWhere(
      (method) => (method['id'] ?? '').toString() == id,
    );
    if (removedIndex < 0) return;
    final removedMethod = Map<String, dynamic>.from(_methods[removedIndex]);
    setState(() {
      _mutationRevision++;
      _busyMethodIds.add(id);
      _methods = [
        for (final method in _methods)
          if ((method['id'] ?? '').toString() != id) method,
      ];
    });
    try {
      await widget.api.removeFortePaymentMethod(id);
      if (!current()) return;
      _removalLabel = _cardLabel(removedMethod);
      _reloadAfterMutation = true;
      _showOutcome(_CardOutcome.removed);
      unawaited(widget.api.isFortePaymentAvailable().catchError((_) => false));
    } catch (_) {
      if (!current()) return;
      _removalId = id;
      _removalLabel = _cardLabel(removedMethod);
      if (!_methods.any((m) => m['id'] == id)) {
        final restored = [..._methods];
        restored.insert(min(removedIndex, restored.length), removedMethod);
        _methods = restored;
      }
      _reloadAfterMutation = true;
      _showOutcome(_CardOutcome.removalError);
    } finally {
      if (current()) {
        setState(() => _busyMethodIds.remove(id));
        _flushDeferredLoad();
      }
    }
  }

  String _cardLabel(Map<String, dynamic> method) {
    final brand = (method['brand'] ?? 'card').toString().toUpperCase();
    final lastFour = (method['lastFour'] ?? '').toString();
    final label = brand == 'VISA' ? 'Visa' : brand;
    return '$label •••• $lastFour';
  }

  String? _expiryLabel(Map<String, dynamic> method) {
    final month = int.tryParse('${method['expMonth'] ?? ''}');
    final year = int.tryParse('${method['expYear'] ?? ''}');
    if (month == null || year == null) return null;
    return '${month.toString().padLeft(2, '0')}/${(year % 100).toString().padLeft(2, '0')}';
  }

  Widget _menu(Map<String, dynamic> method) {
    final id = (method['id'] ?? '').toString();
    if (_busyMethodIds.contains(id)) {
      return const SizedBox.square(
        dimension: 48,
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return BulkaActionMenu(
      key: ValueKey('saved-card-options-$id'),
      enabled: !_defaultUpdateInFlight && _busyMethodIds.isEmpty,
      onSelected: (action) {
        if (action == 'default') unawaited(_setDefault(id));
        if (action == 'remove') unawaited(_remove(id));
      },
      actions: [
        if (method['isDefault'] != true)
          BulkaMenuAction(
            'default',
            'payment_methods_make_default'.tr,
            Icons.star_outline,
          ),
        BulkaMenuAction(
          'remove',
          'payment_methods_remove'.tr,
          Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
  }

  Widget _heading(String key) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      key.tr,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: _cardInk,
      ),
    ),
  );

  Widget _card(Map<String, dynamic> method, {required bool primary}) {
    final expiry = _expiryLabel(method);
    final date = expiry == null
        ? null
        : Text(
            "${'payment_methods_expiry'.tr} $expiry",
            style: TextStyle(
              fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
              fontSize: 13,
              color: primary ? _cardInk : context.bulkaColors.mutedText,
            ),
          );
    final brand = (method['brand'] ?? '').toString();
    final mark = _PaymentBrandMark(brand: brand, featured: primary);
    final menu = _menu(method);
    if (!primary) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(21),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 19, 6, 19),
            child: Row(
              children: [
                mark,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _cardLabel(method),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _cardInk,
                        ),
                      ),
                      if (date != null) ...[const SizedBox(height: 4), date],
                    ],
                  ),
                ),
                menu,
              ],
            ),
          ),
        ),
      );
    }
    final digits = (method['lastFour'] ?? '').toString();
    return Container(
      key: const ValueKey('saved-card-primary'),
      constraints: const BoxConstraints(minHeight: 196),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFDB79), Color(0xFFFFB300)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2249210F),
            offset: Offset(0, 7),
            blurRadius: 14,
            spreadRadius: -5,
          ),
        ],
      ),
      child: _GoldSheen(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 10, 19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  mark,
                  Flexible(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF9E6),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: _cardInk,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'payment_methods_default'.tr,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _cardInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  menu,
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: CustomPaint(
                  size: Size(64, 29),
                  painter: _SavedCardChip(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 5, bottom: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '••••  ••••  ••••  $digits',
                    semanticsLabel: _cardLabel(method),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 21,
                      letterSpacing: 1,
                      color: _cardInk,
                    ),
                  ),
                ),
              ),
              ?date,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final outcome = _outcome;
    if (outcome != null) {
      final view = _CardResultView(
        outcome,
        _dismissOutcome,
        _actOnOutcome,
        _removalLabel,
      );
      if (outcome.retryable) return view;
      return _TimedResult(
        key: ValueKey(outcome),
        success:
            outcome == _CardOutcome.saved || outcome == _CardOutcome.removed,
        onDone: outcome == _CardOutcome.removed || outcome == _CardOutcome.saved
            ? _dismissOutcome
            : _actOnOutcome,
        child: view,
      );
    }
    if (_returning) {
      return Scaffold(
        backgroundColor: const Color(0xfffffaf3),
        appBar: AppBar(
          backgroundColor: const Color(0xfffffaf3),
          title: _BulkaPageTitle('payment_methods_title'.tr),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final primary = _methods.where((m) => m['isDefault'] == true).firstOrNull;
    final others = _methods.where((m) => m != primary).toList();
    final reachedLimit = _methods.length >= _maximumSavedPaymentMethods;
    final barHeight = BulkaLayout.appBarHeight(context);
    final headerHeight = MediaQuery.paddingOf(context).top + barHeight;
    const paper = Color(0xfffffaf3);
    const cocoa = Color(0xff52260f);
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        toolbarHeight: barHeight,
        centerTitle: true,
        foregroundColor: cocoa,
        backgroundColor: const Color(0xffffbc10),
        flexibleSpace: const SizedBox.expand(child: _AccountPattern()),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'back_tooltip'.tr,
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: _BulkaPageTitle('payment_methods_title'.tr, color: cocoa),
        actions: const [SizedBox(width: BulkaLayout.appBarSideSlot)],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -headerHeight,
            left: 0,
            right: 0,
            height: headerHeight + 48,
            child: const _AccountPattern(),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              child: ColoredBox(
                color: paper,
                child: SafeArea(
                  top: false,
                  child: RefreshIndicator(
                    color: context.bulkaColors.brandGold,
                    onRefresh: _load,
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                            children: [
                              if (_error != null)
                                _PaymentMethodsEmpty(
                                  icon: Icons.error_outline_rounded,
                                  title: _error!,
                                )
                              else if (_methods.isEmpty)
                                _PaymentMethodsEmpty(
                                  icon: Icons.credit_card_outlined,
                                  title: 'payment_methods_empty'.tr,
                                )
                              else ...[
                                if (primary != null) ...[
                                  _heading('payment_methods_primary_title'),
                                  _SavedCardDeck(
                                    primaryId: primary['id'].toString(),
                                    primary: _card(primary, primary: true),
                                    otherHeading: others.isEmpty
                                        ? null
                                        : _heading(
                                            others.length == 1
                                                ? 'payment_methods_other'
                                                : 'payment_methods_others',
                                          ),
                                    rows: {
                                      for (final m in others)
                                        m['id'].toString(): _card(
                                          m,
                                          primary: false,
                                        ),
                                    },
                                  ),
                                ] else
                                  for (final m in others)
                                    _card(m, primary: false),
                                if (primary != null)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      4,
                                      4,
                                      4,
                                      16,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.info_outline_rounded,
                                          color: context.bulkaColors.mutedText,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Text(
                                            'payment_methods_primary_hint'.tr,
                                            style: TextStyle(
                                              fontSize: 12,
                                              height: 1.5,
                                              color:
                                                  context.bulkaColors.mutedText,
                                            ),
                                          ),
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
          ),
        ],
      ),
      bottomNavigationBar: _loading
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
                child: _adding
                    ? const SizedBox(
                        height: 52,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _AccountButton(
                        label: 'payment_methods_add'.tr,
                        onTap: reachedLimit || _busyMethodIds.isNotEmpty
                            ? null
                            : _addCard,
                      ),
              ),
            ),
    );
  }
}

const _cardInk = Color(0xFF49210F);

class _RemoveCardDialog extends StatelessWidget {
  const _RemoveCardDialog({required this.brand, required this.digits});
  final String brand, digits;
  static const _paper = Color(0xFFFFFAF3);
  static const _ink = Color(0xFF502511);
  static const _red = Color(0xFFB73429);

  @override
  Widget build(BuildContext context) {
    final valid = RegExp(r'^\d{4}$').hasMatch(digits);
    final name = switch (brand.toLowerCase()) {
      'visa' => 'Visa',
      'mastercard' => 'Mastercard',
      'card' || '' => '',
      _ => brand,
    };
    final title = valid
        ? 'payment_methods_remove_named'.tr.replaceAll(
            '{card}',
            '$name •• $digits'.trim(),
          )
        : 'payment_methods_remove_title'.tr;
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      constraints: const BoxConstraints(maxWidth: 352),
      child: SingleChildScrollView(
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 54),
              padding: const EdgeInsets.fromLTRB(18, 62, 18, 14),
              decoration: BoxDecoration(
                color: _paper,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    namesRoute: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'payment_methods_remove_message'.tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Color(0xFF755648),
                    ),
                  ),
                  const SizedBox(height: 21),
                  for (final remove in [false, true])
                    TextButton(
                      autofocus: !remove,
                      style: TextButton.styleFrom(
                        backgroundColor: remove
                            ? Colors.transparent
                            : const Color(0xFFFFB300),
                        foregroundColor: remove ? _red : _ink,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        textStyle: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      onPressed: () => Navigator.of(context).pop(remove),
                      child: Text((remove ? 'delete_btn' : 'cancel_btn').tr),
                    ),
                ],
              ),
            ),
            ExcludeSemantics(
              child: SizedBox(
                width: 176,
                height: 108,
                child: Stack(
                  children: [
                    Positioned(
                      left: 16,
                      top: 11,
                      child: Transform.rotate(
                        angle: -.12,
                        child: Container(
                          width: 144,
                          height: 86,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFDA73), Color(0xFFFFB300)],
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x3581430A),
                                blurRadius: 12,
                                offset: Offset(0, 7),
                              ),
                            ],
                          ),
                          child: Stack(
                            children: [
                              const Positioned.fill(
                                child: FittedBox(
                                  fit: BoxFit.fill,
                                  child: CustomPaint(
                                    size: Size(344, 171),
                                    painter: _GoldenCardPattern(),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 10,
                                top: 8,
                                child: SizedBox(
                                  width: 51,
                                  height: 20,
                                  child: FittedBox(
                                    alignment: Alignment.centerLeft,
                                    child: _PaymentBrandMark(
                                      brand: brand,
                                      featured: true,
                                    ),
                                  ),
                                ),
                              ),
                              const Positioned(
                                left: 12,
                                top: 36,
                                child: SizedBox(
                                  width: 32,
                                  height: 15,
                                  child: FittedBox(
                                    child: CustomPaint(
                                      size: Size(64, 29),
                                      painter: _SavedCardChip(),
                                    ),
                                  ),
                                ),
                              ),
                              if (valid)
                                Positioned(
                                  left: 12,
                                  bottom: 9,
                                  child: Text(
                                    '••••  $digits',
                                    textScaler: TextScaler.noScaling,
                                    style: const TextStyle(
                                      color: _ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 3,
                      bottom: 8,
                      child: Container(
                        width: 39,
                        height: 39,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _red,
                          border: Border.all(color: _paper, width: 3),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoldenCardPattern extends CustomPainter {
  const _GoldenCardPattern();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x3BFFFFFF)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;
    final center = Offset(size.width * .95, size.height * .96);
    for (var i = 0; i < 22; i++) {
      canvas.drawCircle(center, 36 + i * 7.0, paint);
    }
  }

  @override
  bool shouldRepaint(_GoldenCardPattern oldDelegate) => false;
}

class _SavedCardChip extends CustomPainter {
  const _SavedCardChip();
  @override
  void paint(Canvas canvas, Size size) {
    const rect = Rect.fromLTWH(0, 0, 38, 29);
    final chip = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    final lines = Paint()
      ..color = const Color(0x88855524)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85;
    canvas.drawRRect(
      chip,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFD49B49),
            Color(0xFFFFF1BF),
            Color(0xFFE5AE54),
            Color(0xFFFFF2C4),
          ],
        ).createShader(rect),
    );
    canvas.drawRRect(chip, lines);
    canvas.drawRRect(
      RRect.fromLTRBR(10, 6, 28, 23, const Radius.circular(4)),
      lines,
    );
    for (final y in [10.0, 19.0]) {
      canvas.drawLine(Offset(0, y), Offset(10, y), lines);
      canvas.drawLine(Offset(28, y), Offset(38, y), lines);
    }
    canvas.drawLine(const Offset(19, 0), const Offset(19, 6), lines);
    canvas.drawLine(const Offset(19, 23), const Offset(19, 29), lines);
    lines
      ..color = _cardInk
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    for (var i = 0; i < 4; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(44, 14.5), radius: 5 + i * 4.0),
        -.56,
        1.12,
        false,
        lines,
      );
    }
  }

  @override
  bool shouldRepaint(_SavedCardChip oldDelegate) => false;
}

class _PaymentBrandMark extends StatelessWidget {
  const _PaymentBrandMark({required this.brand, this.featured = false});
  final bool featured;

  final String brand;

  String get _normalized =>
      brand.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final value = _normalized;
    final Widget mark;
    if (value.contains('visa')) {
      mark = Text(
        'VISA',
        key: const ValueKey('payment-brand-visa'),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          height: 1,
          color: featured ? _cardInk : Colors.white,
          fontSize: featured ? 25 : 12,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          letterSpacing: featured ? -1.2 : -0.8,
        ),
      );
      if (featured) return mark;
    } else if (value.contains('mastercard') || value == 'mc') {
      mark = const _OverlappingCardCircles(
        key: ValueKey('payment-brand-mastercard'),
        left: Color(0xFFEB001B),
        right: Color(0xFFF79E1B),
      );
    } else if (value.contains('maestro')) {
      mark = const _OverlappingCardCircles(
        key: ValueKey('payment-brand-maestro'),
        left: Color(0xFF0099DF),
        right: Color(0xFFED1C24),
      );
    } else if (value.contains('unionpay')) {
      mark = const _PaymentBrandWordmark(
        key: ValueKey('payment-brand-unionpay'),
        label: 'UP',
        background: Color(0xFF0066B3),
        foreground: Colors.white,
      );
    } else if (value.contains('amex') || value.contains('americanexpress')) {
      mark = const _PaymentBrandWordmark(
        key: ValueKey('payment-brand-amex'),
        label: 'AMEX',
        background: Color(0xFF006FCF),
        foreground: Colors.white,
      );
    } else if (value == 'mir') {
      mark = const _PaymentBrandWordmark(
        key: ValueKey('payment-brand-mir'),
        label: 'MIR',
        background: Color(0xFF128F55),
        foreground: Colors.white,
      );
    } else {
      mark = Icon(
        Icons.credit_card_rounded,
        key: const ValueKey('payment-brand-generic'),
        color: featured ? colors.brandBrown : Colors.white,
        size: 24,
      );
    }
    if (!featured) {
      return ExcludeSemantics(
        child: Container(
          key: const ValueKey('saved-card-thumbnail'),
          width: 59,
          height: 41,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment(-1, -.58),
              end: Alignment(1, .58),
              colors: [Color(0xFF74371A), Color(0xFF361608)],
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Stack(
            children: [
              const Positioned.fill(
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: CustomPaint(
                    size: Size(324, 194),
                    painter: _GoldenCardPattern(),
                  ),
                ),
              ),
              const Positioned(
                top: 9,
                left: 7,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(2)),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFFFDD88),
                        Color(0xFFFFF3C4),
                        Color(0xFFEBAF4B),
                      ],
                    ),
                  ),
                  child: SizedBox(width: 10, height: 8),
                ),
              ),
              Positioned(
                bottom: 6,
                right: 6,
                child: SizedBox(
                  width: 34,
                  height: 15,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomRight,
                    child: mark,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Semantics(
      label: brand.trim().isEmpty ? 'payment_methods_card'.tr : brand,
      image: true,
      child: Container(
        key: const ValueKey('payment-brand-mark'),
        width: 42,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: colors.cardBorder,
            width: BulkaStrokes.hairline,
          ),
        ),
        child: mark,
      ),
    );
  }
}

class _OverlappingCardCircles extends StatelessWidget {
  const _OverlappingCardCircles({
    required this.left,
    required this.right,
    super.key,
  });

  final Color left;
  final Color right;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 28,
    height: 18,
    child: Stack(
      children: [
        Positioned(left: 1, child: _CardCircle(color: left)),
        Positioned(right: 1, child: _CardCircle(color: right)),
      ],
    ),
  );
}

class _CardCircle extends StatelessWidget {
  const _CardCircle({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _PaymentBrandWordmark extends StatelessWidget {
  const _PaymentBrandWordmark({
    required this.label,
    required this.background,
    required this.foreground,
    super.key,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 28),
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: foreground,
        fontSize: label.length > 2 ? 8 : 10,
        fontWeight: FontWeight.w900,
        height: 1,
      ),
    ),
  );
}

class _PaymentMethodsEmpty extends StatelessWidget {
  const _PaymentMethodsEmpty({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      decoration: BoxDecoration(
        color: colors.surfaceCream,
        borderRadius: BorderRadius.circular(BulkaRadii.card),
        border: Border.all(
          color: colors.cardBorder,
          width: BulkaStrokes.hairline,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 54, color: colors.mutedText),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.mutedText, height: 1.4),
          ),
        ],
      ),
    );
  }
}

// Keep result timing independent of animation speed and live data rebuilds.
class _TimedResult extends StatefulWidget {
  const _TimedResult({
    super.key,
    required this.child,
    required this.success,
    required this.onDone,
  });
  final Widget child;
  final bool success;
  final VoidCallback onDone;
  @override
  State<_TimedResult> createState() => _TimedResultState();
}

class _TimedResultState extends State<_TimedResult> {
  Timer? _timer;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer(Duration(seconds: widget.success ? 2 : 4), () {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) {
        widget.onDone();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

enum _CardOutcome {
  removed,
  removalError,
  saved,
  declined,
  failed,
  closed,
  waiting,
  unavailable;

  bool get retryable => switch (this) {
    declined || failed || removalError || unavailable => true,
    _ => false,
  };
  static _CardOutcome from(Map<String, dynamic> data) {
    final status = (data['paymentStatus'] ?? data['status'] ?? '')
        .toString()
        .toLowerCase();
    if (data['cardSaved'] == true || status == 'paid') return saved;
    if (status == 'declined') return declined;
    if (status == 'cancelled' || status == 'canceled') return closed;
    if (isTerminalForteFailure(status)) return failed;
    return data['cancelled'] == true ? closed : waiting;
  }
}

class _CardResultView extends StatelessWidget {
  const _CardResultView(
    this.result,
    this.dismiss,
    this.action,
    this.removalLabel,
  );
  final String? removalLabel;
  final _CardOutcome result;
  final VoidCallback dismiss, action;

  @override
  Widget build(BuildContext context) {
    final kk = AppLang.current == 'kk';
    final (title, detail, ink, tint) = switch (result) {
      _CardOutcome.removed => (
        kk ? 'Карта жойылды' : 'Карта удалена',
        kk
            ? '$removalLabel сақталған карталар тізімінен жойылды.'
            : '$removalLabel больше нет в списке сохранённых карт.',
        0xff087653,
        0xffddf5e9,
      ),
      _CardOutcome.removalError => (
        kk ? 'Жою расталмады' : 'Удаление не подтверждено',
        kk
            ? '$removalLabel картасының күйін тексеріп, қайталап көріңіз.'
            : 'Проверьте, осталась ли $removalLabel в списке карт.',
        0xffbf402e,
        0xffffe3dc,
      ),
      _CardOutcome.saved => (
        kk ? 'Карта сақталды' : 'Карта сохранена',
        kk
            ? 'Енді тапсырыс бергенде осы картаны таңдай аласыз.'
            : 'Теперь её можно выбрать при оформлении заказа.',
        0xff087653,
        0xffddf5e9,
      ),
      _CardOutcome.declined => (
        kk ? 'Карта қосылмады' : 'Карта не добавлена',
        kk
            ? 'Банк картаны қосудан бас тартты. Басқа картаны қолданып көріңіз.'
            : 'Банк отклонил привязку. Попробуйте другую карту.',
        0xffbf402e,
        0xffffe3dc,
      ),
      _CardOutcome.failed => (
        kk ? 'Карта қосылмады' : 'Карта не добавлена',
        kk
            ? 'Картаны қайта қосып көріңіз.'
            : 'Попробуйте добавить карту ещё раз.',
        0xffbf402e,
        0xffffe3dc,
      ),
      _CardOutcome.closed => (
        kk ? 'Терезені жаптыңыз' : 'Вы закрыли окно',
        kk ? 'Карта қосу тоқтатылды.' : 'Добавление карты отменено.',
        0xff855436,
        0xfff5e8d8,
      ),
      _CardOutcome.waiting => (
        kk ? 'Банк жауабын күтеміз' : 'Ждём ответ банка',
        kk
            ? 'Банк картаны тексеріп жатыр. Карталар тізіміне орала аласыз.'
            : 'Банк ещё проверяет карту. Можно вернуться к списку карт.',
        0xff9c5903,
        0xffffefc9,
      ),
      _CardOutcome.unavailable => (
        kk ? 'Мәртебе белгісіз' : 'Статус неизвестен',
        kk
            ? 'Картаның сақталғанын тексере алмадық. Байланысты тексеріп, қайталаңыз.'
            : 'Не удалось проверить, сохранилась ли карта. Проверьте связь и повторите.',
        0xffa44d22,
        0xffffe8d6,
      ),
    };
    final label = switch (result) {
      _CardOutcome.declined =>
        kk ? 'Басқа картаны қосу' : 'Добавить другую карту',
      _CardOutcome.removalError => kk ? 'Қайталау' : 'Повторить',
      _CardOutcome.failed => kk ? 'Қайталау' : 'Попробовать снова',
      _CardOutcome.unavailable => kk ? 'Қайта тексеру' : 'Проверить ещё раз',
      _ => null,
    };
    const brown = Color(0xff4a210f);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) dismiss();
      },
      child: Scaffold(
        backgroundColor: const Color(0xfffffaf3),
        appBar: AppBar(
          backgroundColor: const Color(0xfffffaf3),
          leading: BackButton(onPressed: dismiss),
          title: _BulkaPageTitle('payment_methods_title'.tr),
        ),
        body: SafeArea(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: reduced
                ? Duration.zero
                : Duration(milliseconds: removalLabel == null ? 1250 : 1450),
            builder: (context, t, _) {
              Widget reveal(double start, Widget child) {
                final p = Curves.easeOutCubic.transform(
                  ((t - start - (removalLabel == null ? 0 : .24)) / .36).clamp(
                    0.0,
                    1.0,
                  ),
                );
                return Opacity(
                  opacity: p,
                  child: Transform.translate(
                    offset: Offset(0, 16 * (1 - p)),
                    child: child,
                  ),
                );
              }

              return CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      child: Column(
                        children: [
                          const Spacer(flex: 2),
                          SizedBox.square(
                            dimension: 240,
                            child: CustomPaint(
                              painter: removalLabel != null
                                  ? _RemovalSparks(
                                      t,
                                      result == _CardOutcome.removed,
                                      removalLabel!,
                                    )
                                  : _CardStroke(
                                      t,
                                      result,
                                      Color(ink),
                                      Color(tint),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 25),
                          reveal(
                            .25,
                            Semantics(
                              liveRegion: true,
                              header: true,
                              child: Text(
                                title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w700,
                                  color: brown,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          reveal(
                            .32,
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 294),
                              child: Text(
                                detail,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.55,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xff805b48),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 32),
                          const Spacer(flex: 3),
                          if (label != null)
                            reveal(
                              .4,
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xffffb300),
                                    foregroundColor: brown,
                                    minimumSize: const Size(0, 54),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  onPressed: action,
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CardStroke extends CustomPainter {
  const _CardStroke(this.t, this.state, this.ink, this.tint);
  final double t;
  final _CardOutcome state;
  final Color ink, tint;
  @override
  void paint(Canvas canvas, Size size) {
    double step(double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
    final p = Curves.easeOutCubic.transform(step(0, .7));
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(.85 + .15 * p);
    final brush = Paint()..color = tint;
    canvas.drawCircle(Offset.zero, 68, brush);
    brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final circle = Rect.fromCircle(center: Offset.zero, radius: 84);
    canvas.drawCircle(Offset.zero, 84, brush);
    brush.color = ink;
    canvas.drawArc(circle, -pi / 2, 2 * pi * p, false, brush);
    final card = Curves.easeOutCubic.transform(step(.24, .69));
    if (card < 1) {
      canvas.save();
      canvas.translate(0, card * 30);
      canvas.rotate(.35 * (1 - p));
      canvas.scale(p * (1 - card));
      final cardPaint = Paint()..color = const Color(0xffffb300);
      canvas.drawRRect(
        RRect.fromLTRBR(-56, -35, 56, 35, const Radius.circular(10)),
        cardPaint,
      );
      canvas.drawRect(
        const Rect.fromLTWH(-56, -20, 112, 10),
        cardPaint..color = const Color(0xff56290f),
      );
      canvas.drawRRect(
        RRect.fromLTRBR(-44, 9, -20, 21, const Radius.circular(3)),
        cardPaint..color = Colors.white,
      );
      canvas.restore();
    }
    if (state == _CardOutcome.saved) {
      for (var i = 0; i < 7; i++) {
        final f = step(.36 + i * .03, .94 + i * .03);
        if (f <= 0 || f >= 1) continue;
        canvas.save();
        canvas.rotate(i * 2.4);
        canvas.translate(87 + 26 * f, 0);
        canvas.rotate(-i * 2.4);
        canvas.scale(sin(pi * f));
        canvas.drawPath(
          Path()
            ..moveTo(-9, 0)
            ..quadraticBezierTo(0, 0, 0, -9)
            ..quadraticBezierTo(0, 0, 9, 0)
            ..quadraticBezierTo(0, 0, 0, 9)
            ..quadraticBezierTo(0, 0, -9, 0),
          Paint()..color = const Color(0xffffb300),
        );
        canvas.restore();
      }
    }
    final f = step(.26, .69);
    if (f == 0) return;
    canvas.scale(Curves.easeOutBack.transform(step(.22, .59)));
    brush.strokeWidth = 11;
    final path = Path();
    switch (state) {
      case _CardOutcome.saved:
        path
          ..moveTo(-32, 0)
          ..lineTo(-11, 23)
          ..lineTo(35, -25);
      case _CardOutcome.waiting:
        brush.strokeWidth = 7;
        canvas.drawCircle(Offset.zero, 37, brush);
        path
          ..moveTo(0, -23)
          ..lineTo(0, 0)
          ..lineTo(19, 10);
      case _CardOutcome.unavailable:
        path
          ..moveTo(0, -31)
          ..lineTo(0, 7);
        canvas.drawCircle(const Offset(0, 29), 7 * f, Paint()..color = ink);
      default:
        path
          ..moveTo(-25, -25)
          ..lineTo(25, 25)
          ..moveTo(25, -25)
          ..lineTo(-25, 25);
    }
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * f), brush);
    }
  }

  @override
  bool shouldRepaint(_CardStroke old) => t != old.t || state != old.state;
}

class _RemovalSparks extends CustomPainter {
  const _RemovalSparks(this.t, this.success, this.label);
  final double t;
  final bool success;
  final String label;
  @override
  void paint(Canvas canvas, Size size) {
    double step(double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
    final u = step(.09, .61);
    final progress = Curves.easeInOut.transform(u);
    final brush = Paint();
    canvas.translate(size.width / 2, size.height / 2);
    final halo = Rect.fromCircle(center: Offset.zero, radius: 119);
    canvas.drawOval(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [
            success ? const Color(0xffffdf91) : const Color(0xffffdfd5),
            const Color(0x00fffaf3),
          ],
        ).createShader(halo),
    );
    if (!success || progress < 1) {
      canvas.save();
      if (success) {
        canvas.clipRect(Rect.fromLTRB(-104 + 208 * progress, -90, 120, 90));
      } else {
        canvas.translate(6 * sin(u * pi) * sin(t * 54), 0);
      }
      canvas.translate(-92, -57);
      const bounds = Rect.fromLTWH(0, 0, 184, 114);
      final body = RRect.fromRectAndRadius(bounds, const Radius.circular(15));
      canvas.drawShadow(
        Path()..addRRect(body),
        const Color(0x665a2800),
        6,
        false,
      );
      canvas.clipRRect(body);
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xffffe390), Color(0xffffc438), Color(0xffffad00)],
          ).createShader(bounds),
      );
      canvas.save();
      canvas.scale(.55);
      const _GoldenCardPattern().paint(canvas, const Size(334, 207));
      canvas.restore();
      canvas.save();
      canvas.translate(17, 45);
      canvas.scale(.71);
      const _SavedCardChip().paint(canvas, const Size(38, 29));
      canvas.restore();
      void drawLabel(String value, double y, double fontSize) {
        final painter = TextPainter(
          text: TextSpan(
            text: value,
            style: TextStyle(
              fontFamily: 'Montserrat',
              fontWeight: FontWeight.w700,
              fontSize: fontSize,
              color: const Color(0xff4a210f),
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: 148);
        painter.paint(canvas, Offset(17, y));
        painter.dispose();
      }

      drawLabel(label.split(' ••••').first.toUpperCase(), 12, 15);
      drawLabel('••••  ••••  ••••  ${label.split(' ').last}', 81, 13);
      canvas.restore();
    }
    if (success) {
      const colors = [Color(0xffffb300), Color(0xffffcc51), Color(0xffb3611c)];
      final star = Path()
        ..moveTo(-9, 0)
        ..quadraticBezierTo(0, 0, 0, -9)
        ..quadraticBezierTo(0, 0, 9, 0)
        ..quadraticBezierTo(0, 0, 0, 9)
        ..quadraticBezierTo(0, 0, -9, 0);
      final square = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-4, -4, 8, 8),
        const Radius.circular(2),
      );
      for (var i = 0; i < 85; i++) {
        final a = (i * 23 % 85) / 85, b = (i * 41 % 87) / 87;
        final start = .07 + .46 * Curves.easeInOut.transform(a);
        final k = step(start, start + .40);
        if (k == 0 || k == 1) continue;
        canvas.save();
        canvas.translate(
          -92 + 184 * a + 36 * k * cos(i * 37),
          -54 + 108 * b - 73 * k * k,
        );
        canvas.scale(sin(pi * k));
        canvas.rotate(k * 7);
        brush.color = colors[i % 3];
        if (i % 4 == 0) {
          canvas.drawPath(star, brush);
        } else {
          canvas.drawRRect(square, brush);
        }
        canvas.restore();
      }
    }
    final f = step(.52, .87);
    if (f <= 0) return;
    if (!success) {
      canvas.translate(76, 40);
      canvas.scale(.48);
    }
    canvas.scale(Curves.easeOutBack.transform(f));
    canvas.drawCircle(Offset.zero, 67, brush..color = const Color(0xfffffaf3));
    canvas.drawCircle(
      Offset.zero,
      63,
      brush
        ..color = success ? const Color(0xff087653) : const Color(0xffbf402e),
    );
    final symbol = success
        ? (Path()
            ..moveTo(-25, 0)
            ..lineTo(-9, 17)
            ..lineTo(27, -20))
        : (Path()
            ..moveTo(-23, -23)
            ..lineTo(23, 23)
            ..moveTo(23, -23)
            ..lineTo(-23, 23));
    brush
      ..color = Colors.white
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final m in symbol.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * step(.59, .86)), brush);
    }
  }

  @override
  bool shouldRepaint(_RemovalSparks old) =>
      old.t != t || old.success != success || old.label != label;
}
