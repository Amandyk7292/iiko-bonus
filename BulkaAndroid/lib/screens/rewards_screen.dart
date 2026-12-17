part of '../main.dart';

class _GiftSelection {
  int tab = 0;
  bool buy = false;
}

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({
    required this.api,
    super.key,
    this.selection,
    this.restoring = false,
  });
  final _GiftSelection? selection;
  final bool restoring;

  final BulkaApiClient api;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  static const _introKey = 'gift_cards_intro_seen_v1';
  final _giftController = TextEditingController();
  late final _selection = widget.selection ?? _GiftSelection();
  int get _tab => _selection.tab;
  set _tab(int n) => _selection.tab = n;

  List<Map<String, dynamic>> _receivedGiftCards = const [];
  List<Map<String, dynamic>> _giftPurchaseHistory = const [];
  PendingGiftPurchase? _pendingGiftPurchase;
  _LiveRefresh? _live;
  bool _loading = true;
  bool _checkingPurchase = true;
  bool _buying = false;
  bool _loadFailed = false;
  bool _submitting = false;
  bool get _showPurchaseHistory => _tab == 2;

  @override
  void initState() {
    super.initState();
    if (widget.restoring) {
      return;
    }
    _live = _LiveRefresh(
      widget.api,
      {
        'notification.created',
        'order.updated',
        'rewards',
        'loyalty',
        'customer.updated',
        'loyalty.balance.updated',
      },
      _load,
      busy: () => _loading || _submitting || _buying || _checkingPurchase,
    );
    unawaited(_openGiftCards());
  }

  Future<void> _openGiftCards() async {
    final loading = _load();
    await _purchaseReady;
    unawaited(loading);
    if (!mounted) return;
    if (_selection.buy) {
      _selection.buy = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_purchaseGift());
      });
      WidgetsBinding.instance.scheduleFrame();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        _pendingGiftPurchase != null ||
        prefs.getBool(_introKey) == true) {
      return;
    }
    unawaited(prefs.setBool(_introKey, true));
    await _showIntro();
  }

  Future<void> _showIntro() async {
    final buy = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: BulkaMotion.sheetStyle(context),
      builder: (_) =>
          _GiftInfoSheet(resumePurchase: _pendingGiftPurchase != null),
    );
    if (buy == true && mounted && !_submitting) await _purchaseGift();
  }

  @override
  void dispose() {
    _live?.dispose();
    _giftController.dispose();
    super.dispose();
  }

  Future<T?> _optional<T>(Future<T> operation) async {
    try {
      return await operation;
    } catch (_) {
      return null;
    }
  }

  Future<void>? _purchaseReady;
  Future<void> _load() async {
    if (_purchaseReady != null && _checkingPurchase) return;
    final ready = Completer<void>();
    _purchaseReady = ready.future;
    _checkingPurchase = true;
    try {
      await _loadLists(ready);
    } finally {
      if (!ready.isCompleted) {
        _checkingPurchase = false;
        ready.complete();
      }
    }
  }

  Future<void> _loadLists(Completer<void> ready) async {
    final receivedGiftCardsFuture = _optional(
      widget.api.getReceivedGiftCards(),
    );
    final scope = widget.api.sessionCacheScope;
    final pendingGiftPurchaseFuture = PendingGiftPurchaseStore.load(widget.api);
    var pendingGiftPurchase = await pendingGiftPurchaseFuture;
    _GiftPurchaseResult? recoveredPurchase;
    final pendingPurchaseId = pendingGiftPurchase?.purchaseId;
    if (pendingGiftPurchase != null && pendingPurchaseId?.isNotEmpty == true) {
      try {
        final purchase = await widget.api.getGiftCertificatePurchase(
          pendingPurchaseId!,
        );
        final status = _asString(purchase['status']).trim().toLowerCase();
        if (status == 'active') {
          recoveredPurchase = _GiftPurchaseResult.fromPurchase(
            purchase,
            fallback: pendingGiftPurchase,
          );
          await PendingGiftPurchaseStore.clearMatching(widget.api, pendingGiftPurchase.requestId);
          pendingGiftPurchase = null;
        } else if (const {
          'failed',
          'expired',
          'refunded',
          'cancelled',
          'canceled',
        }.contains(status)) {
          await PendingGiftPurchaseStore.clearMatching(widget.api, pendingGiftPurchase.requestId);
          pendingGiftPurchase = null;
        } else if (pendingGiftPurchase.operationId
            case final String operationId) {
          final payment = await widget.api.checkFortePaymentStatus(operationId);
          final paymentStatus = _asString(
            payment['paymentStatus'] ?? payment['status'],
          );
          if (isTerminalForteFailure(paymentStatus)) {
            await PendingGiftPurchaseStore.clearMatching(widget.api, pendingGiftPurchase.requestId);
            pendingGiftPurchase = null;
          }
        }
      } catch (_) {
        // Keep it visible so the customer can safely retry with the same ID.
      }
    }
    // A different tab may have cancelled while the two status calls were in flight.
    pendingGiftPurchase = await PendingGiftPurchaseStore.load(widget.api);
    if (!mounted || scope != widget.api.sessionCacheScope) return;
    setState(() {
      _checkingPurchase = false;
      _pendingGiftPurchase = pendingGiftPurchase;
    });
    ready.complete();
    if (recoveredPurchase != null)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_finishGiftPurchase(recoveredPurchase!));
      });
    final giftPurchaseHistory = await _optional(
      widget.api.getGiftCertificatePurchases(),
    );
    final receivedGiftCards = await receivedGiftCardsFuture;
    if (!mounted) return;
    setState(() {
      _receivedGiftCards = receivedGiftCards ?? _receivedGiftCards;
      _giftPurchaseHistory = giftPurchaseHistory ?? _giftPurchaseHistory;
      _loadFailed = receivedGiftCards == null || giftPurchaseHistory == null;
      _loading = false;
    });
  }

  void _message(String value) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(bulkaSnackBar(content: Text(value)));
  }

  Future<void> _redeemGift() async {
    if (_giftController.text.trim().isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      final amount = await widget.api.redeemGiftCard(_giftController.text);
      if (!mounted) return;
      unawaited(_load());
      _giftController.clear();
      await _celebrate(amount);
    } catch (error) {
      _message(localizeErrorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _purchaseGift() async {
    if (widget.restoring) {
      setState(() => _selection.buy = true);
      return;
    }
    if (_buying || _submitting) return;
    _buying = true;
    try {
      final scope = widget.api.sessionCacheScope;
      await _purchaseReady;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      var draft = await PendingGiftPurchaseStore.load(widget.api);
      if (!mounted || scope != widget.api.sessionCacheScope) return;
      if (draft != null && giftCloseRequested(draft.operationId)) {
        // A click can beat the return from Forte. Resolve this exact request
        // before allowing another checkout, even in a newly restored tab.
        final result = await _optional(widget.api.cancelGiftCheckout(draft.requestId));
        if (!mounted || scope != widget.api.sessionCacheScope) return;
        if (result != 'cancelled') {
          if (result != 'active') _message('gift_purchase_pending'.tr);
          unawaited(_load());
          return;
        }
        await PendingGiftPurchaseStore.clearMatching(widget.api, draft.requestId);
        draft = await PendingGiftPurchaseStore.load(widget.api);
        if (draft != null) return;
      }
      if (!mounted || scope != widget.api.sessionCacheScope || ModalRoute.of(context)?.isCurrent != true) return;
      setState(() => _pendingGiftPurchase = draft);
      await _openPurchaseSheet();
    } finally {
      _buying = false;
    }
  }

  Future<void> _openPurchaseSheet() async {
    final result = await showModalBottomSheet<_GiftPurchaseResult>(
      backgroundColor: _giftSurface,
      shape: const RoundedRectangleBorder(),
      enableDrag: false,
      isDismissible: false,
      showDragHandle: false,
      context: context,
      sheetAnimationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _GiftCertificatePurchaseSheet(
        api: widget.api,
        initialDraft: _pendingGiftPurchase,
        initialDesign: 'mix1-0-3',
        initialAmount: _GiftAmounts.minimum,
      ),
    );
    if (!mounted) return;
    if (result != null) await _finishGiftPurchase(result);
    if (mounted) unawaited(_load());
  }

  Future<void> _finishGiftPurchase(_GiftPurchaseResult result) async {
    final date = result.deliveryAt;
    final later = date != null && date.isAfter(DateTime.now());
    final detail = later
        ? 'gift_scheduled_success'.trArgs({'date': _giftDate(context, date)})
        : result.recipientRegistered
        ? 'gift_purchase_success_registered'.tr
        : result.code != null
        ? 'gift_purchase_success_share'.tr
        : 'gift_purchase_code_preparing'.tr;
    await _celebrate(result.amount, design: result.design, detail: detail);
  }

  Future<void> _celebrate(
    int amount, {
    String? design,
    String? detail,
    String? receivedDesign,
  }) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final reduced = BulkaMotion.reduced(context);
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (ctx) => Positioned.fill(
        child: AbsorbPointer(
          child: _GiftCelebration(
            receivedDesign: receivedDesign,
            amount: amount,
            design: design,
            detail: detail,
            reduced: reduced,
          ),
        ),
      ),
    );
    overlay.insert(entry);
    try {
      await Future<void>.delayed(
        Duration(milliseconds: design == null ? 2000 : 1900),
      );
    } finally {
      entry.remove();
      entry.dispose();
    }
  }

  Future<void> _showGiftCode(_GiftPurchaseResult result) async {
    final code = result.code;
    if (code == null || !mounted) return;
    await showDialog<void>(
      context: context,
      animationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (dialogContext) => BulkaActionDialog(
        title: Text('gift_code_ready'.tr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              result.recipientRegistered
                  ? 'gift_code_hint_registered'.tr
                  : 'gift_code_hint_unregistered'.tr,
            ),
            const SizedBox(height: 16),
            SelectableText(
              code,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: _headingFont,
                fontSize: BulkaTypeScale.titleLarge,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (!dialogContext.mounted) return;
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                bulkaSnackBar(content: Text('gift_code_copied'.tr)),
              );
            },
            icon: const Icon(Icons.copy_rounded),
            label: Text('gift_copy_code'.tr),
          ),
          FilledButton.icon(
            onPressed: () async {
              final phone = result.phone.replaceAll(RegExp(r'\D'), '');
              final text = 'gift_share_message'.trArgs({
                'amount': _formatCartMoney(result.amount),
                'code': code,
              });
              final opened = await launchUrl(
                Uri.https('wa.me', '/$phone', {'text': text}),
                mode: LaunchMode.externalApplication,
              );
              if (!opened) {
                await Clipboard.setData(ClipboardData(text: text));
              }
            },
            icon: const Icon(Icons.send_rounded),
            label: Text('gift_send_whatsapp'.tr),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kk = AppLang.current == 'kk';
    const yellow = Color(0xffffc332);
    const milk = Color(0xfffffdfa);
    final titles = [
      'gift_cards_title'.tr,
      'gift_my_cards'.tr,
      'gift_order_history'.tr,
      kk ? 'Карта кодын енгізу' : 'Ввести код карты',
    ];
    Widget action(int i, IconData icon) => ListTile(
      onTap: () => setState(() => _tab = i),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minLeadingWidth: 32,
      horizontalTitleGap: 10,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: const Color(0xffffefcb),
        child: Icon(icon, size: 18, color: _textDark),
      ),
      title: Text(
        titles[i],
        style: const TextStyle(
          color: _textDark,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        size: 21,
        color: Color(0xff99562c),
      ),
    );
    return Scaffold(
      backgroundColor: _storefrontBackground,
      appBar: AppBar(
        toolbarHeight: BulkaLayout.appBarHeight(context),
        backgroundColor: yellow,
        foregroundColor: _textDark,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        flexibleSpace: const SizedBox.expand(child: _AccountPattern()),
        leading: _tab != 0
            ? IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => setState(() => _tab = 0),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : widget.restoring
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () =>
                    publishClientRoute(Uri(path: '/profile'), replace: true),
              )
            : null,
        title: _BulkaPageTitle(titles[_tab]),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'gift_info_title'.tr,
            onPressed: _showIntro,
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: _GiftEnter(
        key: ValueKey(_tab),
        child: SingleChildScrollView(
          key: ValueKey(_tab),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LayoutBuilder(
                  builder: (ctx, c) => SizedBox(
                    height: _tab == 0 ? (c.maxWidth - 32) / 3.5 + 36 : 42,
                    child: const _AccountPattern(),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LayoutBuilder(
                  builder: (ctx, c) => Padding(
                    padding: EdgeInsets.only(
                      top: _tab == 0 ? (c.maxWidth - 32) / 3.5 + 12 : 14,
                    ),
                    child: Container(
                      height: 28,
                      decoration: const BoxDecoration(
                        color: _storefrontBackground,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  _tab == 0 ? 12 : 30,
                  16,
                  widget.restoring
                      ? BulkaLayout.bottomNavContentInset(context)
                      : 36,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_tab == 0) ...[
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x19552a13),
                              blurRadius: 17,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: _GoldenGift(
                          child: AspectRatio(
                            aspectRatio: 1.75,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.asset(
                                    'assets/illustrations/gift-card-rose.webp',
                                    fit: BoxFit.cover,
                                    excludeFromSemantics: true,
                                  ),
                                  Positioned(
                                    left: 18,
                                    top: 17,
                                    child: Image.asset(
                                      'assets/brand/launch-brandbook-logo.webp',
                                      width: 56,
                                      semanticLabel: 'Bulka',
                                    ),
                                  ),
                                  Positioned(
                                    left: 18,
                                    bottom: 17,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${_formatCartMoney(_GiftAmounts.minimum)} ₸',
                                          style: const TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w700,
                                            color: _textDark,
                                          ),
                                        ),
                                        Text(
                                          'gift_card_label'.tr,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: _textDark,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        kk ? 'Жақындарға сыйлық' : 'Подарок для близких',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 21,
                          color: _textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        kk
                            ? 'Жылы лебізіңізді жазып, жіберу уақытын таңдаңыз.'
                            : 'Добавьте тёплые слова и выберите время отправки.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: context.bulkaColors.mutedText,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_tab == 0) ...[
                      BulkaPressScale(
                        pressedScale: .955,
                        child: FilledButton.icon(
                          onPressed: _submitting ? null : _purchaseGift,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xffffcb38),
                            foregroundColor: _textDark,
                            minimumSize: const Size.fromHeight(48),
                            textStyle: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          icon: const Icon(Icons.card_giftcard_rounded),
                          label: Text(
                            (_pendingGiftPurchase == null
                                    ? 'gift_buy_card'
                                    : 'gift_pending_continue')
                                .tr,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Material(
                        color: milk,
                        borderRadius: BorderRadius.circular(20),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            action(1, Icons.account_balance_wallet_outlined),
                            const Divider(
                              height: 1,
                              indent: 12,
                              endIndent: 12,
                              color: Color(0xffeee4d8),
                            ),
                            action(2, Icons.history_rounded),
                            const Divider(
                              height: 1,
                              indent: 12,
                              endIndent: 12,
                              color: Color(0xffeee4d8),
                            ),
                            action(3, Icons.card_giftcard_rounded),
                          ],
                        ),
                      ),
                      const SizedBox(height: 32),
                      _GiftQuestions(onShowIntro: _showIntro),
                      const SizedBox(height: 16),
                    ],
                    if (_loading && _tab != 0) const LinearProgressIndicator(),
                    if (_loadFailed)
                      TextButton(
                        onPressed: _load,
                        child: Text('gift_retry_list'.tr),
                      ),
                    if (_pendingGiftPurchase != null) ...[
                      _RewardsCard(
                        icon: Icons.pending_actions_rounded,
                        title: 'gift_pending_title'.tr,
                        description: 'gift_pending_description'.trArgs({
                          'amount': _formatCartMoney(
                            _pendingGiftPurchase!.amount,
                          ),
                          'phone': _pendingGiftPurchase!.recipientPhone,
                        }),
                        child: BulkaPressScale(
                          pressedScale: .955,
                          child: FilledButton.icon(
                            onPressed: _purchaseGift,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text('gift_pending_continue'.tr),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              backgroundColor: _bulkaYellow,
                              foregroundColor: _textDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (!widget.restoring && _tab == 1) ...[
                      if (_receivedGiftCards.isNotEmpty)
                        _GiftWallet(
                          cards: _receivedGiftCards,
                          busy: _submitting,
                          redeem: _redeemReceivedGift,
                        )
                      else if (!_loading && !_loadFailed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 34),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.card_giftcard_rounded,
                                size: 48,
                                color: _textDark,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                kk
                                    ? 'Әзірге карталар жоқ'
                                    : 'Пока нет подарочных карт',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                kk
                                    ? 'Сізге жіберілген карталар осында пайда болады.'
                                    : 'Здесь появятся карты, которые вам подарят.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      Material(
                        color: milk,
                        borderRadius: BorderRadius.circular(19),
                        clipBehavior: Clip.antiAlias,
                        child: action(3, Icons.card_giftcard_rounded),
                      ),
                    ],
                    if (!widget.restoring && _tab == 3)
                      _RewardsCard(
                        icon: Icons.card_giftcard_rounded,
                        title: 'rewards_gift_certificate'.tr,
                        description: 'rewards_gift_description'.tr,
                        child: _RewardsCodeField(
                          controller: _giftController,
                          hintText: 'BLK-XXXX',
                          onApply: _submitting ? null : _redeemGift,
                        ),
                      ),
                    if (_showPurchaseHistory && !_loading)
                      _RewardsCard(
                        icon: Icons.history_rounded,
                        title: 'gift_history_title'.tr,
                        description: 'gift_history_description'.tr,
                        child: _giftPurchaseHistory.isEmpty
                            ? Text('gift_empty_history'.tr)
                            : Column(
                                children: [
                                  for (final purchase in _giftPurchaseHistory)
                                    _GiftPurchaseHistoryTile(
                                      purchase: purchase,
                                      onShare: () {
                                        final result =
                                            _GiftPurchaseResult.fromPurchase(
                                              purchase,
                                            );
                                        if (result.code != null) {
                                          unawaited(_showGiftCode(result));
                                        }
                                      },
                                    ),
                                ],
                              ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _redeemReceivedGift(Map<String, dynamic> card) async {
    final code = _asString(card['code']).trim();
    if (code.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      final amount = await widget.api.redeemGiftCard(code);
      if (!mounted) return;
      await _celebrate(amount, receivedDesign: _asString(card['design']));
      if (mounted) await _load();
    } catch (error) {
      _message(localizeErrorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

ButtonStyle get _giftBuyStyle => FilledButton.styleFrom(
  backgroundColor: const Color(0xFFFFB300),
  foregroundColor: const Color(0xFF422514),
  minimumSize: const Size(0, 48),
  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
);

class _GiftCardShowcase extends StatelessWidget {
  const _GiftCardShowcase({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: AspectRatio(
          aspectRatio: compact ? 2.05 : 1.83,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(.48, -.65),
                  radius: 1.2,
                  colors: [Color(0xFF8C4528), Color(0xFF382016)],
                ),
              ),
              child: LayoutBuilder(
                builder: (context, box) => TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: BulkaMotion.duration(
                    context,
                    const Duration(milliseconds: 820),
                  ),
                  builder: (context, progress, _) {
                    Widget card(
                      String design,
                      double widthFactor,
                      double left,
                      double top,
                      double angle,
                      double delay,
                    ) {
                      final time = Curves.easeOutCubic.transform(
                        ((progress - delay) / (1 - delay)).clamp(0.0, 1.0),
                      );
                      return Positioned(
                        width: box.maxWidth * widthFactor,
                        left: box.maxWidth * left,
                        top: box.maxHeight * top + 38 * (1 - time),
                        child: Opacity(
                          opacity: time,
                          child: Transform.rotate(
                            angle: angle * time,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black38,
                                    blurRadius: 20,
                                    offset: Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: _GiftCardPreview(
                                design: design,
                                compact: true,
                              ),
                            ),
                          ),
                        ),
                      );
                    }

                    return ExcludeSemantics(
                      child: Stack(
                        children: [
                          card('birthday', .56, .33, .09, .13, 0),
                          card('violet', .59, .15, .23, -.13, .12),
                          card('honey', .64, .19, .42, -.025, .24),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GiftQuestions extends StatelessWidget {
  const _GiftQuestions({required this.onShowIntro});

  final VoidCallback onShowIntro;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'gift_faq_title'.tr,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 7),
        for (final topic in const ['about', 'sending', 'using'])
          ExpansionTile(
            key: PageStorageKey('gift_faq_$topic'),
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.symmetric(horizontal: 8),
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 12, 12),
            expandedAlignment: Alignment.centerLeft,
            title: Text('gift_faq_${topic}_question'.tr),
            children: [Text('gift_faq_${topic}_answer'.tr)],
          ),
        TextButton.icon(
          onPressed: onShowIntro,
          icon: const Icon(Icons.info_outline_rounded, size: 18),
          label: Text('gift_info_title'.tr),
        ),
      ],
    );
  }
}

class _GiftInfoSheet extends StatelessWidget {
  const _GiftInfoSheet({required this.resumePurchase});

  final bool resumePurchase;

  @override
  Widget build(BuildContext context) {
    const steps = [
      (Icons.palette_outlined, 'gift_choose_design', 'gift_faq_about_answer'),
      (
        Icons.send_outlined,
        'gift_faq_sending_question',
        'gift_faq_sending_answer',
      ),
      (
        Icons.account_balance_wallet_outlined,
        'gift_faq_using_question',
        'gift_faq_using_answer',
      ),
    ];
    return FractionallySizedBox(
      heightFactor: .92,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                tooltip: 'close_btn'.tr,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _GiftCardShowcase(compact: true),
                    const SizedBox(height: 20),
                    Text(
                      'gift_info_title'.tr,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    for (final (icon, title, body) in steps)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          icon,
                          color: context.bulkaColors.brandBrown,
                        ),
                        title: Text(
                          title.tr,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(body.tr),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: _giftBuyStyle,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                (resumePurchase ? 'gift_pending_continue' : 'gift_buy_card').tr,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GiftCertificatePurchaseSheet extends StatefulWidget {
  const _GiftCertificatePurchaseSheet({
    required this.api,
    this.initialDraft,
    required this.initialDesign,
    required this.initialAmount,
  });
  final String initialDesign;
  final int initialAmount;

  final BulkaApiClient api;
  final PendingGiftPurchase? initialDraft;

  @override
  State<_GiftCertificatePurchaseSheet> createState() =>
      _GiftCertificatePurchaseSheetState();
}

class _GiftPurchaseResult {
  const _GiftPurchaseResult({
    required this.phone,
    required this.amount,
    required this.recipientRegistered,
    required this.design,
    this.code,
    this.deliveryAt,
  });

  final String phone;
  final int amount;
  final bool recipientRegistered;
  final String design;
  final String? code;
  final DateTime? deliveryAt;

  factory _GiftPurchaseResult.fromPurchase(
    Map<String, dynamic> purchase, {
    PendingGiftPurchase? fallback,
  }) {
    final recipient = _asMap(purchase['recipient']);
    final giftCard = _asMap(purchase['giftCard']);
    final deliveryMode = _asString(
      purchase['deliveryMode'] ?? recipient['deliveryMode'],
    ).trim();
    return _GiftPurchaseResult(
      design:
          fallback?.design ??
          _asString(purchase["design"]).trim().nullIfEmpty ??
          "rose",
      phone:
          _asString(recipient['phone']).trim().nullIfEmpty ??
          fallback?.recipientPhone ??
          '',
      amount:
          (purchase['amount'] as num?)?.round() ??
          fallback?.amount ??
          (giftCard['balance'] as num?)?.round() ??
          0,
      recipientRegistered:
          recipient['registered'] == true || deliveryMode == 'in_app',
      code: _asString(giftCard['code']).trim().nullIfEmpty,
      deliveryAt:
          DateTime.tryParse(_asString(purchase['deliveryAt'])) ??
          fallback?.deliveryAt,
    );
  }
}

class _GiftCertificatePurchaseSheetState
    extends State<_GiftCertificatePurchaseSheet> {
  final _phoneController = TextEditingController(text: '+7 ');

  final _nameController = TextEditingController();
  final _messageController = TextEditingController();
  final _amountKey = GlobalKey<_GiftArcState>();
  late int _amount;
  String get _paymentMethod => _draft?.paymentMethod ?? _chosen ?? 'forte';
  PendingGiftPurchase? _draft;
  String _design = 'honey';
  DateTime? _deliveryAt;
  int _step = 0;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _design = widget.initialDesign;
    _amount = widget.initialAmount;
    _draft = widget.initialDraft;
    final draft = _draft;
    if (draft != null) {
      _step = 4;
      _design = draft.design;
      _deliveryAt = draft.deliveryAt?.toUtc();
      _later = _deliveryAt != null;
      if (_later) {
        _day = _deliveryAt!.add(Duration(hours: _zone));
        _time = TimeOfDay.fromDateTime(_day!);
      }
      _amount = draft.amount;
      _phoneController.text = draft.recipientPhone;
      _nameController.text = draft.recipientName ?? '';
      _messageController.text = draft.message ?? '';
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    _senderController.dispose();
    _clockTimer?.cancel();
    _messageController.dispose();
    super.dispose();
  }

  String? get _normalizedPhone => _giftPhone(_phoneController.text);

  Future<void> _submit() async {
    if (_submitting) return;
    final amount = _amount;
    final phone = _normalizedPhone;
    if (phone == null ||
        (_draft == null &&
            (amount < _GiftAmounts.minimum || amount > _GiftAmounts.maximum))) {
      return;
    }
    final recipientName = _nameController.text.trim();
    final message = _greeting;
    var draft = _draft;
    if (draft == null ||
        !draft.matches(
          amount: amount,
          recipientPhone: phone,
          recipientName: recipientName,
          message: message,
          paymentMethod: _paymentMethod,
          design: _design,
          deliveryAt: _deliveryAt,
        )) {
      draft = PendingGiftPurchase(
        requestId: _newCheckoutId(),
        amount: amount,
        recipientPhone: phone,
        recipientName: recipientName.nullIfEmpty,
        message: message.nullIfEmpty,
        paymentMethod: _paymentMethod,
        createdAt: DateTime.now(),
        design: _design,
        deliveryAt: _deliveryAt,
      );
    }
    _draft = draft;
    setState(() => _submitting = true);
    // Reserve the tab in the Pay click. Browsers can block new tabs once
    // draft storage or the bank request has yielded to the event loop.
    BrowserCheckoutTab? checkoutTab;
    try {
      if (_paymentMethod != 'personal_account')
        checkoutTab = BrowserCheckoutTab.open('gift_opening_payment'.tr);
      await PendingGiftPurchaseStore.save(widget.api, draft);
      if (!mounted) return;
      final result = await widget.api.createGiftCertificatePurchase(
        requestId: draft.requestId,
        amount: amount,
        recipientPhone: phone,
        recipientName: recipientName,
        message: message,
        design: draft.design,
        deliveryAt: draft.deliveryAt,
        paymentMethod: _paymentMethod,
      );
      final purchase = _asMap(result['purchase']);
      final payment = _asMap(result['payment']);
      final purchaseStatus = _asString(purchase['status']).trim().toLowerCase();
      final purchaseId = _asString(purchase['id']).trim();
      final operationId = _asString(payment['operationId']).trim();
      draft = draft.withPayment(purchaseId, operationId);
      _draft = draft;
      await PendingGiftPurchaseStore.save(widget.api, draft);
      if (purchaseStatus == 'active') {
        await PendingGiftPurchaseStore.clear(widget.api);
        if (!mounted) return;
        Navigator.of(
          context,
        ).pop(_GiftPurchaseResult.fromPurchase(purchase, fallback: draft));
        return;
      }
      final checkoutUrl = _asString(payment['checkoutUrl']);
      if (operationId.isEmpty) {
        throw ApiException('checkout_operation_missing'.tr);
      }
      if (!mounted) return;
      if (checkoutUrl.isEmpty) {
        throw ApiException('error_forte_payment'.tr);
      }
      if (checkoutTab?.closed == true) {
        await _closeGift();
        return;
      }
      final checkoutUri = Uri.tryParse(checkoutUrl);
      BrowserCheckoutTab? giftTab;
      if (checkoutTab != null) {
        if (checkoutUri == null ||
            !isAllowedForteCheckoutUri(checkoutUri) ||
            !checkoutTab.navigate(checkoutUri)) {
          checkoutTab.close();
        } else {
          giftTab = checkoutTab;
        }
        checkoutTab = null;
      }
      final paymentResult = await Navigator.of(context)
          .push<FortePaymentResult>(
            MaterialPageRoute(
              builder: (_) => FortePaymentScreen(
                api: widget.api,
                operationId: operationId,
                redirectUrl: checkoutUrl,
                checkoutId: _asString(purchase['id']),
                giftCheckout: true,
                giftTab: giftTab,
                keepCheckoutOpenOnWeb: true,
                webReturnHint: 'gift_return_after_payment'.tr,
              ),
            ),
          );
      final paid = paymentResult?.paid == true;
      if (!mounted) return;
      if (paid) {
        final activated = purchaseId.isEmpty
            ? <String, dynamic>{}
            : await _waitForGiftPurchase(purchaseId);
        if (!mounted) return;
        final activationStatus = _asString(
          activated['status'],
        ).trim().toLowerCase();
        if (activationStatus != 'active') {
          ScaffoldMessenger.of(context).showSnackBar(
            bulkaSnackBar(content: Text('gift_purchase_code_preparing'.tr)),
          );
          return;
        }
        await PendingGiftPurchaseStore.clear(widget.api);
        if (!mounted) return;
        Navigator.of(
          context,
        ).pop(_GiftPurchaseResult.fromPurchase(activated, fallback: draft));
      } else if (paymentResult?.outcome == FortePaymentOutcome.failed) {
        await PendingGiftPurchaseStore.clear(widget.api);
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('gift_status_failed'.tr)));
        Navigator.of(context).pop();
      } else {
        await _closeGift();
      }
    } catch (error) {
      if (error is ApiException &&
          const {
            'GIFT_BALANCE_LOW',
            'GIFT_ACCOUNT_BLOCKED',
            'GIFT_METHOD_UNAVAILABLE',
          }.contains(error.code)) {
        await PendingGiftPurchaseStore.clear(widget.api);
        if (!mounted) return;
        setState(() {
          _draft = null;
          _chosen = null;
        });
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            content: Text(error.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(_st('Понятно', 'Түсінікті')),
              ),
            ],
          ),
        );
      } else if (error is ApiException &&
          error.code == 'GIFT_DELIVERY_IN_PAST') {
        await PendingGiftPurchaseStore.clear(widget.api);
        if (!mounted) return;
        setState(() {
          _draft = null;
          _step = 3;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('gift_future_time'.tr)));
      } else if (mounted) {
        showApiErrorSnackBar(
          context,
          error,
          fallbackKey: 'gift_purchase_error',
        );
      }
    } finally {
      checkoutTab?.close();
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<Map<String, dynamic>> _waitForGiftPurchase(String purchaseId) async {
    for (var attempt = 0; attempt < 10; attempt++) {
      try {
        final purchase = await widget.api.getGiftCertificatePurchase(
          purchaseId,
        );
        if (_asString(purchase['status']).trim().toLowerCase() == 'active') {
          return purchase;
        }
      } catch (_) {
        // Payment activation can briefly lag behind the bank status.
      }
      if (attempt < 9) await Future<void>.delayed(const Duration(seconds: 1));
    }
    return const {};
  }

  final _senderController = TextEditingController();
  final _contacts = <_GiftContact>[];
  final _artKey = GlobalKey<_GiftArcState>();
  final _tintKey = GlobalKey<_GiftArcState>();
  bool _expanded = false, _later = false, _backward = false;
  int _zone = 5;
  DateTime? _day;
  TimeOfDay? _time;
  Timer? _clockTimer;
  String? _contactName;

  String get _greeting => [
    _messageController.text.trim(),
    _senderController.text.trim(),
  ].where((s) => s.isNotEmpty).join('\n');
  String get _total => '${_formatCartMoney(_amount)} ₸';
  String get _payLabel => _st('Оплатить', 'Төлеу');
  String get _totalLabel => _st('итого', 'барлығы');
  DateTime get _now => _giftWallNow(_zone);
  DateTime get _date => _day ?? _now;

  void _setSchedule() {
    final t = _time;
    _deliveryAt = (!_later || t == null)
        ? null
        : DateTime.utc(
            _date.year,
            _date.month,
            _date.day,
            t.hour,
            t.minute,
          ).subtract(Duration(hours: _zone));
    _clockTimer?.cancel();
    final at = _deliveryAt;
    if (at != null && at.isAfter(DateTime.now())) {
      _clockTimer = Timer(
        at.difference(DateTime.now()) + const Duration(milliseconds: 60),
        () {
          if (mounted) setState(() {});
        },
      );
    }
  }

  bool get _onTime => !_later || (_deliveryAt?.isAfter(DateTime.now()) == true);
  void _go(int next) {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _backward = next < _step;
      _step = next;
    });
  }

  void _next() {
    // Use the snap destination even while an arc is still coasting.
    if (_step == 0) {
      final art = _artKey.currentState?.settledIndex;
      final tint = _tintKey.currentState?.settledIndex;
      if (art != null && tint != null) _design = 'mix1-${_artOrder[art]}-$tint';
    }
    if (_step == 1) {
      final index = _amountKey.currentState?.settledIndex;
      if (index != null) _amount = _GiftAmounts.amounts[index];
    }
    if (_step == 2 && _normalizedPhone == null) return;
    if (_step == 3 && !_onTime) {
      setState(() {});
      return;
    }
    _go(_step + 1);
  }

  void _setMix({int? art, int? tint}) {
    if (_step != 0) return;
    final old = _giftMixId.firstMatch(_design)!;
    setState(() => _design = 'mix1-${art ?? old[1]}-${tint ?? old[2]}');
  }

  Future<void> _pickRecipient() async {
    FocusScope.of(context).unfocus();
    final contact = await Navigator.of(context).push<_GiftContact>(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => _GiftBook(_contacts),
        transitionDuration: BulkaMotion.duration(
          context,
          BulkaMotion.emphasized,
        ),
        reverseTransitionDuration: BulkaMotion.duration(
          context,
          BulkaMotion.standard,
        ),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
          child: child,
        ),
      ),
    );
    if (contact == null || !mounted) return;
    setState(() {
      if (_nameController.text.isEmpty ||
          _nameController.text == _contactName ||
          contact.$2 != _normalizedPhone) {
        _nameController.text = contact.$1;
      }
      _contactName = contact.$1;
      _phoneController.text = contact.$2;
    });
  }

  Widget _recipient() {
    final phone = _normalizedPhone;
    final name = _contactName ?? '';
    Widget field(
      String title,
      TextEditingController controller,
      int limit, {
      bool multi = false,
    }) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        controller: controller,
        style: _giftBody,
        cursorColor: _giftInk,
        maxLength: limit,
        maxLines: multi ? 4 : 1,
        minLines: 1,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: multi ? TextInputAction.newline : TextInputAction.next,
        decoration: _giftUnderline(title),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _st('укажи данные получателя', 'алушының деректерін көрсетіңіз'),
          style: _giftHeading,
        ),
        if (phone != null && name.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xffffcd40),
                  radius: 16,
                  child: Text(
                    name.characters.first.toUpperCase(),
                    style: _giftBody,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: _giftBody.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: _st('Убрать контакт', 'Контактіні жою'),
                  onPressed: () => setState(() {
                    _phoneController.clear();
                    _contactName = null;
                    _nameController.clear();
                  }),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: _giftInk,
                  ),
                ),
              ],
            ),
          ),
        _GiftLine(
          phone == null
              ? _st('добавьте номер получателя', 'алушының нөмірін қосыңыз')
              : _giftPhoneLabel(phone),
          _pickRecipient,
          placeholder: phone == null,
        ),
        const SizedBox(height: 9),
        Text(
          _st(
            'Получатель получит СМС со ссылкой на карту, даже если пока не зарегистрирован в Bulka.',
            'Алушы Bulka-да тіркелмесе де, карта сілтемесін SMS арқылы алады.',
          ),
          style: _giftCaption,
        ),
        const SizedBox(height: 10),
        AnimatedSize(
          duration: BulkaMotion.duration(context, BulkaMotion.emphasized),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? _GiftLine(
                  _st('добавить поздравление', 'құттықтау қосу'),
                  () => setState(() => _expanded = true),
                  icon: Icons.add_rounded,
                )
              : Column(
                  children: [
                    field(
                      _st('имя получателя', 'алушының аты'),
                      _nameController,
                      160,
                    ),
                    field(
                      _st('текст поздравления', 'құттықтау мәтіні'),
                      _messageController,
                      300,
                      multi: true,
                    ),
                    field(
                      _st('имя отправителя', 'жіберушінің аты'),
                      _senderController,
                      100,
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _pickWheel(bool time) async {
    final now = _now;
    final base = _date;
    final initial =
        _time ?? TimeOfDay.fromDateTime(now.add(const Duration(minutes: 5)));
    final value = DateTime.utc(
      base.year,
      base.month,
      base.day,
      initial.hour,
      initial.minute,
    );
    final result = await _giftPanel<DateTime>(
      context,
      _GiftWheels(value, _zone, time: time),
    );
    if (!mounted || result == null) return;
    setState(() {
      _day = result;
      if (time) _time = TimeOfDay.fromDateTime(result);
      _setSchedule();
    });
  }

  Future<void> _pickZone() async {
    final zone = await _giftPanel<int>(
      context,
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 26, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_st('часовой пояс', 'уақыт белдеуі'), style: _giftHeading),
            for (final item in _giftZones.keys)
              _GiftLine(
                _giftZoneName(item),
                () => Navigator.pop(context, item),
                icon: _zone == item
                    ? Icons.check_rounded
                    : Icons.chevron_right_rounded,
              ),
          ],
        ),
      ),
    );
    if (mounted && zone != null)
      setState(() {
        _zone = zone;
        _setSchedule();
      });
  }

  Widget _schedule() {
    Widget tab(bool later, String text) => Expanded(
      child: Semantics(
        selected: later == _later,
        button: true,
        child: InkWell(
          onTap: () => setState(() {
            _later = later;
            if (later) _day ??= _now.add(const Duration(minutes: 5));
            _setSchedule();
          }),
          child: AnimatedContainer(
            duration: BulkaMotion.duration(context, BulkaMotion.fast),
            alignment: Alignment.center,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: later == _later
                  ? const Color(0xffffefca)
                  : Colors.transparent,
              border: Border.all(
                color: later == _later ? _bulkaYellow : _giftRule,
                width: later == _later ? 2 : 1,
              ),
            ),
            child: Text(
              text.toUpperCase(),
              textAlign: TextAlign.center,
              style: _giftAction,
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            tab(false, _st('Сейчас', 'Қазір')),
            tab(true, _st('Выбрать время', 'Уақытты таңдау')),
          ],
        ),
        const SizedBox(height: 26),
        Text(
          _st('отправим карту получателю', 'картаны алушыға жібереміз'),
          style: _giftBody.copyWith(fontWeight: FontWeight.w700),
        ),
        AnimatedSize(
          duration: BulkaMotion.duration(context, BulkaMotion.emphasized),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _later
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _GiftLine(_giftDay(_date), () => _pickWheel(false)),
                    _GiftLine(_giftZoneName(_zone), _pickZone),
                    _GiftLine(
                      _time == null
                          ? _st('выберите время', 'уақытты таңдаңыз')
                          : _giftClock(_date),
                      () => _pickWheel(true),
                      placeholder: _time == null,
                    ),
                    if (!_onTime && _time != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          'gift_future_time'.tr,
                          style: _giftCaption.copyWith(
                            color: const Color(0xffae3324),
                          ),
                        ),
                      ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _st(
                      'сегодня, ${_giftDay(_now)}, сразу после оплаты',
                      'бүгін, ${_giftDay(_now)}, төлемнен кейін бірден',
                    ),
                    style: _giftBody,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _review() {
    final name = _nameController.text.trim();
    final instant = _deliveryAt?.add(Duration(hours: _zone));
    Widget line(String label, String text, {bool total = false}) => Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _giftBody.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            text,
            style: total ? _giftHeading.copyWith(fontSize: 24) : _giftBody,
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (name.isNotEmpty || _greeting.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Color(0x18532814),
                  blurRadius: 26,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                if (name.isNotEmpty)
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: _giftHeading.copyWith(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                if (_greeting.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: name.isEmpty ? 0 : 10),
                    child: Text(
                      _greeting,
                      textAlign: TextAlign.center,
                      style: _giftBody,
                    ),
                  ),
              ],
            ),
          ),
        line(
          _st('номер телефона', 'телефон нөмірі'),
          _giftPhoneLabel(_normalizedPhone ?? _phoneController.text),
        ),
        line(
          _st('дата и время отправки', 'жіберу күні мен уақыты'),
          instant == null
              ? _st('сразу после оплаты', 'төлемнен кейін бірден')
              : '${_giftDay(instant)}\n${_giftClock(instant)}, ${_giftZoneName(_zone)}',
        ),
        line(_totalLabel, _total, total: true),
      ],
    );
  }

  Future<void> _closeGift() async {
    final draft = _draft;
    if (draft == null) {
      Navigator.of(context).pop();
      return;
    }
    rememberGiftClose(draft.operationId);
    final scope = widget.api.sessionCacheScope;
    setState(() => _submitting = true);
    var status = 'processing';
    try {
      status = await widget.api.cancelGiftCheckout(draft.requestId);
      if (scope != widget.api.sessionCacheScope) return;
      if (status == 'cancelled') {
        final stored = await PendingGiftPurchaseStore.load(widget.api);
        if (scope == widget.api.sessionCacheScope && stored?.requestId == draft.requestId) {
          await PendingGiftPurchaseStore.clear(widget.api);
        }
      }
    } catch (_) {
      status = 'unknown';
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
    if (!mounted || scope != widget.api.sessionCacheScope) return;
    if (status != 'cancelled' && status != 'active') {
      ScaffoldMessenger.of(context).showSnackBar(bulkaSnackBar(content: Text(
        status == 'unknown' ? _st('Не удалось подтвердить отмену. Проверьте статус оплаты.', 'Бас тарту расталмады. Төлем күйін тексеріңіз.') : 'gift_purchase_pending'.tr)));
    }
    Navigator.of(context).pop();
  }

  String? _chosen;
  void _payment() {
    if (!_onTime && _draft == null) {
      _go(3);
      return;
    }
    _giftPanel<void>(
      context,
      _CertificatePayOptions(
        api: widget.api,
        amount: _amount,
        locked: _draft?.paymentMethod,
        selected: _chosen,
        confirm: (value) {
          if (!_onTime && _draft == null) {
            _go(3);
            return;
          }
          _chosen = value;
          unawaited(_submit());
        },
      ),
      rounded: true,
    );
  }

  Widget _stage(double spare) {
    switch (_step) {
      case 0:
        final mix = _giftMixId.firstMatch(_design)!;
        return Column(
          children: [
            _GiftArc(
              key: _tintKey,
              isArt: false,
              initial: int.parse(mix[2]!),
              selected: (n) => _setMix(tint: n),
            ),
            SizedBox(height: spare * .09),
            _GiftArc(
              key: _artKey,
              isArt: true,
              initial: _artOrder.indexOf(int.parse(mix[1]!)),
              selected: (n) => _setMix(art: _artOrder[n]),
            ),
          ],
        );
      case 1:
        return _GiftAmounts(
          arcKey: _amountKey,
          spacing: spare,
          value: _amount,
          onChanged: (n) {
            if (_step == 1) setState(() => _amount = n);
          },
        );
      case 2:
        return _recipient();
      case 3:
        return _schedule();
      default:
        return _review();
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      _st('дизайн', 'дизайн'),
      _st('номинал', 'сома'),
      _st('кому', 'кімге'),
      _st('время отправки', 'жіберу уақыты'),
      _st('оплата', 'төлем'),
    ];
    final review = _step == 4;
    final canBack = _step > 0 && _draft == null;
    final enabled =
        !_submitting &&
        (_step != 2 || _normalizedPhone != null) &&
        (_step != 3 || _onTime);
    return PopScope(
      canPop: !_submitting && !canBack && _draft == null,
      onPopInvokedWithResult: (popped, _) {
        if (popped || _submitting) return;
        if (canBack) { _go(_step - 1); } else { unawaited(_closeGift()); }
      },
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            children: [
              _GiftHeader(
                titles[_step],
                step: _step,
                back: canBack && !_submitting ? () => _go(_step - 1) : null,
                close: _submitting ? null : _closeGift,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (_, size) {
                    final spare = max(
                      0.0,
                      size.maxHeight - 272 - (size.maxWidth - 36) / 1.60,
                    );
                    final gap = switch (_step) {
                      0 => 18.0 + spare * .31,
                      1 => 30.0 + spare * .075,
                      2 => 18.0,
                      3 => 36.0,
                      _ => 32.0,
                    };
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        SingleChildScrollView(
                          key: ValueKey(_step),
                          primary: false,
                          padding: EdgeInsets.fromLTRB(
                            18,
                            size.maxHeight < 500 ? 16 : 32,
                            18,
                            20,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _GiftCardPreview(
                                design: _design,
                                amount: review ? _amount : null,
                              ),
                              SizedBox(height: gap),
                              TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration: BulkaMotion.duration(
                                  context,
                                  BulkaMotion.emphasized,
                                ),
                                curve: Curves.easeOutCubic,
                                builder: (_, v, child) => Transform.translate(
                                  offset: Offset(
                                    (1 - v) * (_backward ? -35 : 35),
                                    0,
                                  ),
                                  child: Opacity(opacity: v, child: child),
                                ),
                                child: _stage(spare),
                              ),
                            ],
                          ),
                        ),
                        if (review &&
                            _draft == null &&
                            !BulkaMotion.reduced(context))
                          const _CheckoutConfetti(),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: Row(
                  children: [
                    if (review)
                      Expanded(
                        flex: 3,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_totalLabel, style: _giftCaption),
                                Text(
                                  _total,
                                  style: _giftBody.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      flex: 7,
                      child: _GiftActionButton(
                        review ? _payLabel : 'gift_next'.tr,
                        enabled ? (review ? _payment : _next) : null,
                        busy: _submitting,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _giftDate(BuildContext context, DateTime date) {
  final local = date.toLocal();
  final labels = MaterialLocalizations.of(context);
  return '${labels.formatShortDate(local)} · ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

// Stable indices shared by the purchase, history and recipient previews.
// Append new entries under a new version instead of reordering issued designs.
const _giftTints = [
  (0xffffd765, 0xffffefd0, 'Мёд', 'Бал'),
  (0xffafce82, 0xffeff6d6, 'Фисташка', 'Пісте'),
  (0xffffa487, 0xffffe4c8, 'Персик', 'Шабдалы'),
  (0xfffcadca, 0xffffe2e2, 'Роза', 'Раушан'),
  (0xffc1a3fe, 0xffe0e9ff, 'Сирень', 'Жұпаргүл'),
  (0xff8ccaf5, 0xffe1f4ff, 'Небо', 'Аспан'),
  (0xff72cfbf, 0xffdef9ea, 'Мята', 'Жалбыз'),
  (0xff931c3c, 0xff520f28, 'Вишня', 'Шие'),
  (0xff3b537c, 0xff18253d, 'Полночь', 'Түн'),
  (0xff915438, 0xff482313, 'Какао', 'Какао'),
];
const _giftArt = [
  ('Торт', 'Торт', 'С днём\nрождения!', 'Туған күнің\nқұтты болсын!'),
  ('Сердце', 'Жүрек', 'С любовью', 'Махаббатпен'),
  ('Подарок', 'Сыйлық', 'Для тебя', 'Саған'),
  ('Круассан', 'Круассан', 'Доброе\nутро!', 'Қайырлы\nтаң!'),
  ('Макароны', 'Макарондар', 'Ты чудо!', 'Сен\nкереметсің!'),
  ('Мороженое', 'Балмұздақ', 'Побалуй\nсебя!', 'Өзіңді\nқуант!'),
  ('Пончик', 'Пончик', 'Улыбнись!', 'Күлімде!'),
  ('Мишка', 'Қонжық', 'Обнимаю!', 'Құшақтадым!'),
  ('Пирожное', 'Тәтті тоқаш', 'Спасибо!', 'Рақмет!'),
];
final _giftMixId = RegExp(r'^mix1-([0-8])-([0-9])$');
LinearGradient _giftGradient(int n) {
  final c = _giftTints[n];
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(c.$1), Color(c.$2)],
  );
}

class _GiftSticker extends StatelessWidget {
  const _GiftSticker(this.index);
  final int index;
  @override
  Widget build(BuildContext context) {
    // The nine images share one decoded texture. Keep the crop inside its cell.
    final col = index % 3, row = index ~/ 3;
    final x = [0.0, 419.0, 836.0][col];
    final y = [0.0, 412.0, 825.0][row];
    final h = [410.0, 412.0, 429.0][row];
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: 418,
        height: h,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -x,
              top: -y,
              width: 1254,
              height: 1254,
              child: Image.asset(
                'assets/illustrations/bulka-dessert-atlas.png',
                excludeFromSemantics: true,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GiftMixPreview extends StatelessWidget {
  const _GiftMixPreview(this.mix, this.amount, {this.mini = false});
  final RegExpMatch mix;
  final int? amount;
  final bool mini;
  @override
  Widget build(BuildContext context) {
    final art = int.parse(mix[1]!), tint = int.parse(mix[2]!);
    final fg = tint >= 7 ? const Color(0xfffff8e5) : const Color(0xff4c2318);
    final item = _giftArt[art];
    final kk = AppLang.current == 'kk';
    final phrase = kk ? item.$4 : item.$3;
    final duration = BulkaMotion.duration(
      context,
      const Duration(milliseconds: 320),
    );
    final total = amount;
    return Semantics(
      image: true,
      label:
          '${kk ? item.$2 : item.$1} · ${kk ? _giftTints[tint].$4 : _giftTints[tint].$3}',
      child: AspectRatio(
        aspectRatio: 1.60,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: _giftGradient(tint),
            borderRadius: BorderRadius.circular(mini ? 10 : 12),
            boxShadow: mini
                ? null
                : [
                    BoxShadow(
                      color: Color(_giftTints[tint].$1).withValues(alpha: .24),
                      blurRadius: 18,
                      offset: const Offset(0, 9),
                      spreadRadius: -4,
                    ),
                  ],
          ),
          child: LayoutBuilder(
            builder: (_, size) {
              final w = size.maxWidth, h = size.maxHeight;
              return Stack(
                children: [
                  Positioned(
                    top: h * .065,
                    right: w * .018,
                    width: w * .54,
                    height: h * .865,
                    child: AnimatedSwitcher(
                      duration: duration,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeOut,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a.drive(
                          Tween(
                            begin: 0.0,
                            end: 1.0,
                          ).chain(CurveTween(curve: const Interval(0, .8))),
                        ),
                        child: ScaleTransition(
                          scale: Tween(begin: .65, end: 1.0).animate(a),
                          child: RotationTransition(
                            turns: Tween(begin: -.027, end: 0.0).animate(a),
                            child: child,
                          ),
                        ),
                      ),
                      child: SizedBox.expand(
                        key: ValueKey(art),
                        child: _GiftSticker(art),
                      ),
                    ),
                  ),
                  Positioned(
                    left: w * .054,
                    top: h * .087,
                    width: w * .38,
                    height: h * .14,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Image.asset(
                        'assets/brand/launch-brandbook-logo.webp',
                        height: h * .14,
                        color: fg,
                        semanticLabel: 'Bulka',
                      ),
                    ),
                  ),
                  Positioned(
                    left: w * .054,
                    top: total == null ? h * .33 : h * .295,
                    width: w * .407,
                    height: h * .31,
                    child: AnimatedSwitcher(
                      duration: duration,
                      child: Align(
                        key: ValueKey(phrase),
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            phrase,
                            style: TextStyle(
                              fontSize: w * .078,
                              fontWeight: FontWeight.w700,
                              color: fg,
                              height: 1.04,
                              letterSpacing: -.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (total != null)
                    Positioned(
                      left: w * .054,
                      bottom: h * .094,
                      width: w * .41,
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${_formatCartMoney(total)} ₸',
                          style: TextStyle(
                            fontSize: w * .078,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: fg,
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
    );
  }
}

const _artOrder = [6, 4, 7, 3, 0, 1, 2, 5, 8];

class _GiftArc extends StatefulWidget {
  const _GiftArc({
    super.key,
    this.amounts,
    required this.isArt,
    required this.initial,
    required this.selected,
  });
  final List<int>? amounts;
  final bool isArt;
  final int initial;
  final ValueChanged<int> selected;
  @override
  State<_GiftArc> createState() => _GiftArcState();
}

class _GiftArcState extends State<_GiftArc>
    with SingleTickerProviderStateMixin {
  late int active = widget.initial;
  double get last =>
      (widget.amounts?.length ??
          (widget.isArt ? _giftArt.length : _giftTints.length)) -
      1.0;
  int? _destination;
  int get settledIndex => _destination ?? active;
  late final AnimationController position = AnimationController.unbounded(
    vsync: this,
    value: widget.initial.toDouble(),
  )..addListener(_tick);
  void _tick() {
    final next = position.value.round();
    if (next != active) {
      active = next;
      widget.selected(next);
    }
  }

  @override
  void dispose() {
    position.dispose();
    super.dispose();
  }

  void snap(int n) {
    final target = n.toDouble().clamp(0.0, last);
    _destination = target.toInt();
    if (BulkaMotion.reduced(context)) {
      position.value = target;
      return;
    }
    position.animateTo(
      target,
      curve: Curves.easeOutCubic,
      duration: Duration(
        milliseconds:
            210 + min(300, ((position.value - target).abs() * 68).round()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final big = widget.isArt;
    final values = widget.amounts;
    final money = values != null;
    final kk = AppLang.current == 'kk';
    final label = big ? (kk ? 'Сурет' : 'Иллюстрация') : (kk ? 'Фон' : 'Фон');
    final h = money
        ? 110.0
        : big
        ? 124.0
        : 86.0;
    return SizedBox(
      height: h,
      child: LayoutBuilder(
        builder: (_, size) {
          final w = size.maxWidth, r = w * (money ? 1.06 : 1.14);
          final pitch = money
              ? w * .199
              : big
              ? w * .249
              : w * .14;
          final diameter = big ? pitch * .92 : pitch * .64;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {
              position.stop();
              _destination = null;
            },
            onHorizontalDragUpdate: (d) => position.value =
                (position.value - d.delta.dx / pitch).clamp(0.0, last),
            onHorizontalDragCancel: () => snap(position.value.round()),
            onHorizontalDragEnd: (d) {
              final velocity = (d.primaryVelocity ?? 0) / pitch;
              final limit = money ? 8.0 : 3.0;
              snap(
                (position.value - (velocity * .14).clamp(-limit, limit))
                    .round(),
              );
            },
            child: AnimatedBuilder(
              animation: position,
              builder: (_, child) {
                final cursor = position.value;
                final items = <Widget>[];
                for (int i = 0; i <= last; i++) {
                  final angle = (i - cursor) * pitch / r;
                  if (angle.abs() > .54) continue;
                  final x = w * .5 + r * sin(angle);
                  final fade =
                      ((w * .5 - (x - w * .5).abs() + diameter * .27) /
                              (diameter * .58))
                          .clamp(0.0, 1.0);
                  if (fade == 0) continue;
                  final y =
                      12 +
                      (money
                          ? 36
                          : big
                          ? 46
                          : 30) +
                      r * (1 - cos(angle));
                  final focus = (1 - (i - cursor).abs()).clamp(0.0, 1.0);
                  if (money) {
                    final amount = _formatCartMoney(values[i]);
                    items.add(
                      Positioned(
                        left: x - pitch * .48,
                        top: y - 24,
                        width: pitch * .96,
                        height: 48,
                        child: Semantics(
                          button: true,
                          selected: active == i,
                          label: '$amount ₸',
                          excludeSemantics: true,
                          onTap: () => snap(i),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => snap(i),
                            child: Transform.rotate(
                              angle: angle,
                              child: Opacity(
                                opacity: fade,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      amount,
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: Color.lerp(
                                          const Color(0xff69564d),
                                          _textDark,
                                          focus,
                                        ),
                                        fontSize: 15 + focus * 2,
                                        fontWeight: active == i
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                    continue;
                  }
                  final text = big
                      ? (kk
                            ? _giftArt[_artOrder[i]].$2
                            : _giftArt[_artOrder[i]].$1)
                      : (kk ? _giftTints[i].$4 : _giftTints[i].$3);
                  final hit = max(44.0, diameter + 6);
                  items.add(
                    Positioned(
                      left: x - hit / 2,
                      top: y - hit / 2,
                      width: hit,
                      height: hit,
                      child: Semantics(
                        button: true,
                        selected: i == active,
                        label: '$label · $text',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => snap(i),
                          child: Center(
                            child: Transform.rotate(
                              angle: angle,
                              child: Opacity(
                                opacity: fade,
                                child: Container(
                                  width: diameter * (.95 + .05 * focus),
                                  height: diameter * (.95 + .05 * focus),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: big ? _milkyBackground : null,
                                    gradient: big ? null : _giftGradient(i),
                                    border: Border.all(
                                      color: Color.lerp(
                                        Colors.transparent,
                                        const Color(0xffffc439),
                                        focus,
                                      )!,
                                      width: 2,
                                    ),
                                  ),
                                  padding: big ? const EdgeInsets.all(6) : null,
                                  child: big
                                      ? _GiftSticker(_artOrder[i])
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }
                return Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _GiftGuide(r, cursor * pitch),
                      ),
                    ),
                    ...items,
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _GiftGuide extends CustomPainter {
  const _GiftGuide(this.radius, this.distance);
  final double radius, distance;
  @override
  void paint(Canvas c, Size size) {
    final cx = size.width / 2, cy = radius + 9;
    final p = Paint()..color = const Color(0xffd9c7b7);
    final band = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: radius + 5));
    c.drawShadow(band, const Color(0x33532814), 6, true);
    c.drawPath(band, Paint()..color = _giftSurface);
    for (
      double k = -size.width * .7 - (distance % 13);
      k < size.width * .7;
      k += 13
    ) {
      final a = k / radius, x = cx + radius * sin(a);
      if ((x - cx).abs() > 6)
        c.drawCircle(Offset(x, cy - radius * cos(a)), 1.05, p);
    }
    c.drawCircle(Offset(cx, 9), 3.15, p..color = _textDark);
  }

  @override
  bool shouldRepaint(_GiftGuide old) =>
      old.radius != radius || old.distance != distance;
}

const _giftDesigns = [
  'honey',
  'birthday',
  'rose',
  'cocoa',
  'violet',
  'blossom',
  'pistachio',
  'midnight',
  'citrus',
  'pearl',
];

class _GiftCardThumbnail extends StatelessWidget {
  const _GiftCardThumbnail({required this.design});

  final String design;

  @override
  Widget build(BuildContext context) {
    final mix = _giftMixId.firstMatch(design);
    if (mix != null)
      return FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 176,
          child: _GiftMixPreview(mix, null, mini: true),
        ),
      );
    final asset = _giftDesigns.contains(design) ? design : 'honey';
    return Image.asset(
      'assets/illustrations/pastry-$asset.webp',
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    );
  }
}

class _GiftCardPreview extends StatelessWidget {
  const _GiftCardPreview({
    required this.design,
    this.amount,
    this.compact = false,
  });

  final String design;
  final int? amount;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final mix = _giftMixId.firstMatch(design);
    if (mix != null) return _GiftMixPreview(mix, amount, mini: compact);
    final style = switch (design) {
      'cocoa' => ('cocoa', const Color(0xFF3A241D), const Color(0xFFFFF4DE)),
      'blossom' => (
        'blossom',
        const Color(0xFFE4ADA1),
        const Color(0xFF4B211A),
      ),
      'birthday' => (
        'birthday',
        const Color(0xFF762D42),
        const Color(0xFFFFF4DE),
      ),
      'rose' => ('rose', const Color(0xFFD698A8), const Color(0xFF47242C)),
      'violet' => ('violet', const Color(0xFFB4A3C9), const Color(0xFF372744)),
      'pistachio' => (
        'pistachio',
        const Color(0xFFC5D09F),
        const Color(0xFF313B25),
      ),
      'midnight' => (
        'midnight',
        const Color(0xFF182A44),
        const Color(0xFFFFF4DE),
      ),
      'citrus' => ('citrus', const Color(0xFFF9B88E), const Color(0xFF482815)),
      'pearl' => ('pearl', const Color(0xFFFAF1E2), const Color(0xFF24564E)),
      _ => ('honey', const Color(0xFFF7BC50), const Color(0xFF422514)),
    };
    return AspectRatio(
      aspectRatio: 1.75,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ColoredBox(
          color: style.$2,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                compact
                    ? 'assets/illustrations/gift-card-${style.$1}.webp'
                    : 'assets/illustrations/pastry-${style.$1}.webp',
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: compact ? 0.56 : 0.44,
                  child: Padding(
                    padding: compact
                        ? const EdgeInsets.fromLTRB(11, 8, 2, 8)
                        : const EdgeInsets.fromLTRB(18, 14, 2, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Image.asset(
                          compact
                              ? 'assets/brand/bulka_logo.png'
                              : 'assets/brand/launch-brandbook-logo.webp',
                          width: compact ? 45 : 56,
                          height: compact ? 26 : 32,
                          fit: BoxFit.contain,
                          color: style.$3,
                          colorBlendMode: BlendMode.srcIn,
                          semanticLabel: 'Bulka',
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!compact)
                              Text(
                                'gift_card_label'.tr,
                                maxLines: 2,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: style.$3,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (amount != null)
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '${_formatCartMoney(amount!)} ₸',
                                  style: TextStyle(
                                    color: style.$3,
                                    fontSize: 25,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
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
}

Widget _wingFlight(
  Widget child,
  double progress,
  int direction, {
  bool exit = false,
}) {
  final t = progress.clamp(0.0, 1.0).toDouble();
  final distance = exit
      ? Curves.easeInCubic.transform(t)
      : 1 - Curves.easeOutCubic.transform(t);
  final d = distance * direction * (exit ? 1 : -1);
  return Opacity(
    opacity: 1 - distance,
    child: FractionalTranslation(
      translation: Offset(d * 1.25, -d * .36 - sin(pi * t) * .08),
      child: Transform.rotate(
        angle: d * .48,
        child: Transform.scale(scale: 1 - .16 * distance, child: child),
      ),
    ),
  );
}

class _GiftWallet extends StatefulWidget {
  const _GiftWallet({
    required this.cards,
    required this.busy,
    required this.redeem,
  });
  final List<Map<String, dynamic>> cards;
  final bool busy;
  final ValueChanged<Map<String, dynamic>> redeem;
  @override
  State<_GiftWallet> createState() => _GiftWalletState();
}

class _GiftWalletState extends State<_GiftWallet> {
  int direction = 1;
  String? selected;
  String identity(Map<String, dynamic> c) =>
      _asString(c['id'] ?? c['code'] ?? c['last4']);
  int amount(Map<String, dynamic> c) => (c['balance'] as num?)?.round() ?? 0;
  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    final n = cards.length;
    final i = cards
        .indexWhere((c) => identity(c) == selected)
        .clamp(0, n - 1)
        .toInt();
    final card = cards[i];
    final sender = _asString(card['senderName']).trim();
    final message = _asString(card['message']).trim();
    final kk = AppLang.current == 'kk';
    final total = cards.fold<int>(0, (v, c) => v + amount(c));
    void move(int d) {
      if (widget.busy || n < 2) return;
      direction = d;
      setState(() => selected = identity(cards[(i + d) % n]));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              kk ? 'Карталардағы сома' : 'Доступно на картах',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              '${_formatCartMoney(total)} ₸',
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: _textDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GestureDetector(
          onHorizontalDragEnd: n < 2
              ? null
              : (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v.abs() > 80) move(v < 0 ? 1 : -1);
                },
          child: TweenAnimationBuilder<double>(
            duration: BulkaMotion.reduced(context)
                ? Duration.zero
                : const Duration(milliseconds: 1250),
            tween: Tween(begin: 0, end: 1),
            builder: (context, t, child) => Stack(
              alignment: Alignment.center,
              children: [
                _wingFlight(child!, ((t - .41) / .59).clamp(0.0, 1.0), 1),
                if (t < .62)
                  Opacity(
                    opacity: min(1.0, (.62 - t) * 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          kk ? 'Сізге сыйлық!' : 'Вам подарок!',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: _textDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          sender.isEmpty
                              ? 'gift_received_from_bulka'.tr
                              : 'gift_received_from'.trArgs({'name': sender}),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                for (int j = n >= 3 ? 2 : n - 1; j > 0; j--)
                  Positioned(
                    top: n >= 3 ? (2 - j) * 16.0 : 0.0,
                    left: j * 15.0,
                    right: j * 15.0,
                    child: ExcludeSemantics(
                      child: _GiftCardPreview(
                        design: _asString(cards[(i + j) % n]['design']),
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(
                    top: n >= 3
                        ? 32.0
                        : n == 2
                        ? 16.0
                        : 0.0,
                  ),
                  child: AnimatedSwitcher(
                    duration: BulkaMotion.reduced(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 460),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.center,
                      children: [if (current != null) current, ...previous],
                    ),
                    transitionBuilder: (child, animation) => AnimatedBuilder(
                      animation: animation,
                      child: child,
                      builder: (_, c) {
                        final exiting =
                            animation.status == AnimationStatus.reverse;
                        return _wingFlight(
                          c!,
                          exiting ? 1 - animation.value : animation.value,
                          direction,
                          exit: exiting,
                        );
                      },
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(identity(card)),
                      child: _GiftCardPreview(
                        design: _asString(card['design']),
                        amount: amount(card),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (n > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: kk ? 'Алдыңғы карта' : 'Предыдущая карта',
                onPressed: widget.busy ? null : () => move(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text('${i + 1} / $n'),
              IconButton(
                tooltip: kk ? 'Келесі карта' : 'Следующая карта',
                onPressed: widget.busy ? null : () => move(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          )
        else
          const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                sender.isEmpty
                    ? 'gift_received_from_bulka'.tr
                    : 'gift_received_from'.trArgs({'name': sender}),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Text('•••• ${_asString(card['last4'])}'),
          ],
        ),
        if (message.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(height: 1.4, color: context.bulkaColors.mutedText),
          ),
        ],
        const SizedBox(height: 18),
        if (_asString(card['code']).trim().isNotEmpty)
          BulkaPressScale(
            pressedScale: .955,
            child: FilledButton(
              onPressed: widget.busy ? null : () => widget.redeem(card),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: _bulkaYellow,
                foregroundColor: _textDark,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                'gift_received_redeem'.tr,
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}

class _GiftPurchaseHistoryTile extends StatelessWidget {
  const _GiftPurchaseHistoryTile({
    required this.purchase,
    required this.onShare,
  });

  final Map<String, dynamic> purchase;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final recipient = _asMap(purchase['recipient']);
    final giftCard = _asMap(purchase['giftCard']);
    final code = _asString(giftCard['code']).trim();
    final status = _asString(purchase['status']).trim().toLowerCase();
    final delivery = DateTime.tryParse(_asString(purchase['deliveryAt']));
    final scheduled =
        status == 'active' &&
        delivery != null &&
        delivery.isAfter(DateTime.now());
    final statusKey = switch (status) {
      'cancelled' => 'order_status_cancelled',
      'active' when scheduled => 'gift_status_scheduled',
      'active' => 'gift_status_active',
      'failed' => 'gift_status_failed',
      'pending_payment' || 'expired'
          when purchase['paymentAttemptDeclined'] == true =>
        'gift_status_attempt_declined',
      'expired' => 'gift_status_expired',
      'refunded' => 'gift_status_refunded',
      _ => 'gift_status_pending',
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _lightCardHighlight,
        borderRadius: BorderRadius.circular(BulkaRadii.control),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 50,
              height: 36,
              child: _GiftCardThumbnail(design: _asString(purchase['design'])),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_formatCartMoney((purchase['amount'] as num?)?.round() ?? 0)} ₸',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  _asString(recipient['phone']),
                  style: TextStyle(color: context.bulkaColors.mutedText),
                ),
                const SizedBox(height: 3),
                Text(
                  scheduled
                      ? '${statusKey.tr} · ${_giftDate(context, delivery)}'
                      : statusKey.tr,
                ),
              ],
            ),
          ),
          if (code.isNotEmpty)
            IconButton(
              onPressed: onShare,
              tooltip: 'gift_share_again'.tr,
              icon: const Icon(Icons.ios_share_rounded),
            ),
        ],
      ),
    );
  }
}

class _RewardsCodeField extends StatelessWidget {
  const _RewardsCodeField({
    required this.controller,
    required this.hintText,
    required this.onApply,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback? onApply;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final vertical = constraints.maxWidth < 340 || textScale > 1.35;
        final field = TextField(
          controller: controller,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(hintText: hintText),
        );
        final action = BulkaPressScale(
          pressedScale: .955,
          child: FilledButton(
            onPressed: onApply,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 52),
              backgroundColor: _bulkaYellow,
              foregroundColor: _textDark,
            ),
            child: Text('apply_btn'.tr),
          ),
        );
        if (vertical) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: action),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 10),
            action,
          ],
        );
      },
    );
  }
}

class _RewardsCard extends StatelessWidget {
  const _RewardsCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(BulkaRadii.card),
        border: Border.all(
          color: context.bulkaColors.cardBorder,
          width: BulkaStrokes.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.bulkaColors.brandBrown, size: 30),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontFamily: _headingFont,
              fontSize: BulkaTypeScale.titleSmall,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            description,
            style: TextStyle(
              color: context.bulkaColors.mutedText,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _GiftAmounts extends StatelessWidget {
  final GlobalKey<_GiftArcState> arcKey;
  const _GiftAmounts({
    required this.arcKey,
    required this.value,
    required this.onChanged,
    required this.spacing,
  });
  final double spacing;
  final int value;
  final ValueChanged<int> onChanged;
  static const minimum = 5000, maximum = 250000;
  static final amounts = <int>[
    for (int n = minimum; n <= 100000; n += 5000) n,
    150000,
    200000,
    maximum,
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        liveRegion: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${_formatCartMoney(value)} ₸',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 34,
              letterSpacing: -.95,
              color: _textDark,
            ),
          ),
        ),
      ),
      SizedBox(height: 36 + spacing * .32),
      _GiftArc(
        key: arcKey,
        isArt: false,
        amounts: amounts,
        initial: max(0, amounts.indexOf(value)),
        selected: (index) => onChanged(amounts[index]),
      ),
    ],
  );
}

class _GiftEnter extends StatelessWidget {
  const _GiftEnter({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (BulkaMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: 1),
      child: child,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: c),
      ),
    );
  }
}

class _GoldenGift extends StatelessWidget {
  const _GoldenGift({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (BulkaMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 1180),
      tween: Tween(begin: 0, end: 1),
      child: child,
      builder: (_, t, c) =>
          CustomPaint(foregroundPainter: _GiftLight(t), child: c),
    );
  }
}

class _GiftLight extends CustomPainter {
  const _GiftLight(this.t, {this.stars = false});
  final double t;
  final bool stars;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint();
    if (!stars) {
      if (t < .15 || t >= 1) return;
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(20)),
      );
      final x = size.width * ((t - .15) / .85 * 1.9 - .45);
      final w = size.width * .26;
      paint.shader = const LinearGradient(
        colors: [
          Color(0x00ffde74),
          Color(0x47ffd875),
          Color(0x86fffef0),
          Color(0x47ffd875),
          Color(0x00ffde74),
        ],
        stops: [0, .36, .5, .64, 1],
      ).createShader(Rect.fromLTRB(-w, 0, w, size.height));
      canvas.translate(x, size.height / 2);
      canvas.rotate(.34);
      canvas.drawRect(Rect.fromLTRB(-w, -size.height, w, size.height), paint);
      canvas.restore();
      return;
    }
    final center = rect.center;
    for (var i = 0; i < 13; i++) {
      final u = ((t - .1 - (i % 5) * .032) / .62).clamp(0.0, 1.0);
      if (u <= 0 || u >= 1) continue;
      final angle = i * 2 * pi / 13;
      final radius = .24 + .23 * Curves.easeOut.transform(u);
      final point =
          center +
          Offset(
            cos(angle) * radius * size.width,
            sin(angle) * radius * size.height,
          );
      final r = (5 + i % 4 * 2) * sin(pi * u);
      paint.color =
          (i.isEven ? const Color(0xffffb000) : const Color(0xffffd65b))
              .withValues(alpha: sin(pi * u));
      final path = Path();
      for (var j = 0; j < 8; j++) {
        final v =
            point +
            Offset.fromDirection(j * pi / 4 + u * .65, j.isEven ? r : r * .27);
        if (j == 0) {
          path.moveTo(v.dx, v.dy);
        } else {
          path.lineTo(v.dx, v.dy);
        }
      }
      canvas.drawPath(path..close(), paint);
    }
  }

  @override
  bool shouldRepaint(_GiftLight old) => old.t != t || old.stars != stars;
}

class _GiftCelebration extends StatelessWidget {
  const _GiftCelebration({
    required this.amount,
    required this.design,
    required this.detail,
    this.receivedDesign,
    required this.reduced,
  });
  final int amount;
  final String? design, detail;
  final String? receivedDesign;
  final bool reduced;
  @override
  Widget build(BuildContext context) {
    final credit = design == null;
    final money = '${_formatCartMoney(amount)} ₸';
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: credit ? 1990 : 1880),
      tween: Tween(begin: 0, end: 1),
      builder: (_, v, c) {
        final t = reduced ? 0.5 : v;
        final opacity = min(1.0, min(t * 10, (1 - t) * 8));
        final scale = Curves.easeOutBack.transform(
          ((t - .1) * 5).clamp(0.0, 1.0),
        );
        return Opacity(
          opacity: opacity,
          child: Material(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -.36),
                  radius: .92,
                  colors: [Color(0xffffe8ab), Color(0xfffffaf2)],
                ),
              ),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 390),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CustomPaint(
                              foregroundPainter: reduced
                                  ? null
                                  : _GiftLight(t, stars: true),
                              child: SizedBox(
                                width: double.infinity,
                                height: credit ? 145 : 236,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (receivedDesign != null &&
                                        !reduced &&
                                        t < .28)
                                      FractionallySizedBox(
                                        widthFactor: .70,
                                        child: _wingFlight(
                                          _GiftCardPreview(
                                            design: receivedDesign!,
                                            amount: amount,
                                          ),
                                          t / .28,
                                          1,
                                          exit: true,
                                        ),
                                      ),
                                    if (!credit)
                                      FractionallySizedBox(
                                        widthFactor: .74,
                                        child: Transform.scale(
                                          scale: .94 + .06 * min(1.0, t * 4),
                                          child: _GoldenGift(
                                            child: _GiftCardPreview(
                                              design: design!,
                                              amount: amount,
                                            ),
                                          ),
                                        ),
                                      ),
                                    Align(
                                      alignment: credit
                                          ? Alignment.center
                                          : const Alignment(0, .92),
                                      child: Transform.scale(
                                        scale: scale,
                                        child: Transform.translate(
                                          offset: credit && !reduced
                                              ? Offset(
                                                  -165 *
                                                      pow(
                                                        1 - min(1.0, t * 3.4),
                                                        3,
                                                      ).toDouble(),
                                                  22 * (1 - min(1.0, t * 3.4)),
                                                )
                                              : Offset.zero,
                                          child: Container(
                                            width: 64,
                                            height: 64,
                                            decoration: BoxDecoration(
                                              color: const Color(0xffffcb39),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 4,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.check_rounded,
                                              size: 34,
                                              color: _textDark,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Text(
                              credit
                                  ? '+$money'
                                  : _st('Подарок оплачен', 'Сыйлық төленді'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: credit ? 32 : 24,
                                fontWeight: FontWeight.w700,
                                color: _textDark,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                10,
                                24,
                                24,
                              ),
                              child: Text(
                                detail ??
                                    _st(
                                      'Зачислено на личный счёт',
                                      'Жеке шотқа түсті',
                                    ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 15,
                                  height: 1.4,
                                  color: _textDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CertificatePayOptions extends StatefulWidget {
  const _CertificatePayOptions({
    required this.api,
    required this.amount,
    this.locked,
    this.selected,
    required this.confirm,
  });
  final BulkaApiClient api;
  final int amount;
  final String? locked, selected;
  final ValueChanged<String> confirm;
  @override
  State<_CertificatePayOptions> createState() => _PayOptionsState();
}

class _PayOptionsState extends State<_CertificatePayOptions> {
  List<Map<String, dynamic>> cards = [];
  Map<String, dynamic>? account;
  bool loading = true, failed = false;
  String? selection;
  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    final session = widget.api.sessionCacheScope;
    final results = await Future.wait<Object?>([
      widget.api
          .getFortePaymentMethods()
          .timeout(const Duration(seconds: 7))
          .then<Object?>((v) => v, onError: (_) => null),
      widget.api
          .getPersonalAccount()
          .timeout(const Duration(seconds: 7))
          .then<Object?>((v) => v, onError: (_) => null),
    ]);
    if (!mounted || session != widget.api.sessionCacheScope) return;
    setState(() {
      failed = results.contains(null);
      cards = (results.first as List<Map<String, dynamic>>? ?? [])
          .where((c) => _asString(c['id']).isNotEmpty)
          .toList();
      account = results.last as Map<String, dynamic>?;
      loading = false;
      final primary = cards.where((c) => c['isDefault'] == true).firstOrNull;
      selection =
          widget.locked ??
          selection ??
          widget.selected ??
          (primary == null ? 'forte' : 'forte:${primary['id']}');
    });
  }

  @override
  Widget build(BuildContext context) {
    final balance = (account?['balance'] as num?) ?? 0;
    final available =
        account?['enabled'] == true && account?['blocked'] != true;
    final canSpend = available && balance >= widget.amount;
    final valid =
        selection == 'forte' ||
        (selection == 'personal_account' &&
            (canSpend || widget.locked != null)) ||
        cards.any((c) => selection == 'forte:${c['id']}');
    Widget row(
      String id,
      String title,
      String subtitle,
      IconData icon, {
      bool enabled = true,
    }) {
      final selected = selection == id;
      final allowed =
          (enabled || widget.locked == id) &&
          (widget.locked == null || widget.locked == id);
      return Semantics(
        button: true,
        selected: selected,
        enabled: allowed,
        child: InkWell(
          onTap: allowed ? () => setState(() => selection = id) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _giftRule)),
            ),
            child: Row(
              children: [
                Container(
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? _textDark : _giftRule,
                      width: 1.5,
                    ),
                  ),
                  padding: const EdgeInsets.all(2.5),
                  child: selected
                      ? const DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _textDark,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: _giftBody.copyWith(
                          fontWeight: FontWeight.w700,
                          color: allowed ? _textDark : _giftHint,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(subtitle, style: _giftCaption),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(icon, color: allowed ? _textDark : _giftHint, size: 22),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 9, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 54,
              height: 4,
              decoration: BoxDecoration(
                color: _giftRule,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            _st('способы оплаты', 'төлем тәсілдері'),
            style: _giftHeading.copyWith(fontSize: 22),
          ),
          const SizedBox(height: 8),
          if (loading)
            const LinearProgressIndicator(color: _bulkaYellow)
          else ...[
            for (final c in cards)
              row(
                'forte:${c['id']}',
                '${c['brand'] ?? 'Карта'}  ••••  ${c['lastFour'] ?? ''}',
                c['isDefault'] == true ? _st('Основная', 'Негізгі') : '',
                Icons.credit_card_rounded,
              ),
            row(
              'personal_account',
              _st('Личный счёт', 'Жеке шот'),
              !available
                  ? _st('Недоступен', 'Қолжетімсіз')
                  : '${_formatCartMoney(balance.floor())} ₸${canSpend ? '' : _st(' · Недостаточно средств', ' · Қаражат жеткіліксіз')}',
              Icons.account_balance_wallet_outlined,
              enabled: canSpend,
            ),
            if (failed)
              TextButton(
                onPressed: () {
                  setState(() => loading = true);
                  _fetch();
                },
                child: Text(
                  _st('Обновить способы оплаты', 'Төлем тәсілдерін жаңарту'),
                ),
              ),
          ],
          row(
            'forte',
            _st('Другая карта', 'Басқа карта'),
            _st(
              'Только для этой покупки, без сохранения',
              'Тек осы сатып алу үшін, сақталмайды',
            ),
            Icons.credit_card_rounded,
          ),
          const SizedBox(height: 20),
          _GiftActionButton(
            "${_st('Оплатить', 'Төлеу')}  ${_formatCartMoney(widget.amount)} ₸",
            valid && !loading
                ? () {
                    if (ModalRoute.of(context)?.isCurrent != true) return;
                    Navigator.pop(context);
                    widget.confirm(selection!);
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
