part of '../main.dart';

class QrDialog extends StatefulWidget {
  const QrDialog({
    required this.api,
    required this.customer,
    required this.heroTag,
    this.transactions = const [],
    super.key,
  });

  final BulkaApiClient api;
  final Customer customer;
  final Object heroTag;
  final List<BonusTransaction> transactions;

  @override
  State<QrDialog> createState() => _QrDialogState();
}

class _QrDialogState extends State<QrDialog> with WidgetsBindingObserver {
  Timer? _timer;
  int _timeRemaining = 300;
  int? _loadedWindow;
  String? _token;
  bool _failed = false;
  bool _loading = false;
  int? _failedWindow;
  bool _brightnessOverridden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setDisplayActive(true);
    unawaited(_loadExpiry());
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  BonusExpirySummary? _expiry;

  Future<void> _loadExpiry() async {
    if (widget.api.isFamilyChildSession) return;
    final scope = widget.api.sessionCacheScope;
    try {
      final summary = await widget.api.getBonusExpiry(days: 365);
      if (!mounted || scope != widget.api.sessionCacheScope) return;
      if (summary.buckets.isNotEmpty) {
        setState(() => _expiry = summary);
      }
    } on Exception {
      // An unavailable expiry summary must not block the QR code.
    }
  }

  Widget _expiryLine(BonusExpirySummary summary) {
    final days = summary.upcomingDays(DateTime.now());
    if (days.isEmpty) return const SizedBox.shrink();
    final date = MaterialLocalizations.of(
      context,
    ).formatShortDate(days.first.key);
    final amount = formatMoney(days.first.value);
    return TextButton(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        foregroundColor: _ink,
        alignment: Alignment.centerLeft,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: () => _showExpiryDays(context, summary),
      child: Row(
        children: [
          const Icon(Icons.schedule_rounded, size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              _st(
                'Сгорание · $amount Б · $date',
                '$date · $amount Б мерзімі аяқталады',
              ),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 20),
        ],
      ),
    );
  }

  static void _showExpiryDays(BuildContext context, BonusExpirySummary summary) {
    final days = summary.upcomingDays(DateTime.now());
    if (days.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .86,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffdfcdb9),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _st(
                          'Сгорание бонусов',
                          'Бонустардың жарамдылық мерзімі',
                        ),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                    ),
                    CloseButton(
                      color: _ink,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xfff7f5f4),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                  itemCount: days.length,
                  itemBuilder: (context, i) {
                    final day = days[i];
                    final date = MaterialLocalizations.of(
                      context,
                    ).formatShortDate(day.key);
                    if (i == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(21),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xffffdf85), Color(0xffffba11)],
                              ),
                            ),
                            child: Stack(
                              children: [
                                const Positioned(
                                  right: -54,
                                  top: -34,
                                  width: 175,
                                  height: 175,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(
                                        radius: 0.063,
                                        tileMode: TileMode.repeated,
                                        colors: [
                                          Colors.transparent,
                                          Colors.transparent,
                                          Color(0x99ffffff),
                                        ],
                                        stops: [0, .89, 1],
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _st(
                                          'Ближайшее сгорание',
                                          'Ең жақын мерзім',
                                        ),
                                        style: const TextStyle(
                                          color: _ink,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        '${formatMoney(day.value)} Б',
                                        style: const TextStyle(
                                          fontSize: 28,
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                          letterSpacing: -1,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        date,
                                        style: const TextStyle(
                                          color: _ink,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (days.length > 1) ...[
                            const SizedBox(height: 10),
                            Text(
                              _st('Следующие даты', 'Келесі күндер'),
                              style: const TextStyle(
                                color: _ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 17,
                              ),
                            ),
                          ],
                        ],
                      );
                    }
                    return Container(
                      constraints: const BoxConstraints(minHeight: 53),
                      decoration: BoxDecoration(
                        border: i == days.length - 1
                            ? null
                            : const Border(
                                bottom: BorderSide(color: Color(0xfff1eae5)),
                              ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              date,
                              style: const TextStyle(color: _ink, fontSize: 13),
                            ),
                          ),
                          Text(
                            '${formatMoney(day.value)} Б',
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _supportsNativeBrightness =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  // A quick close or reopen must not let an older brightness write finish last.
  static Future<void> _displayQueue = Future<void>.value();
  bool _displayActive = false;

  void _setDisplayActive(bool active) {
    if (_displayActive == active) return;
    _displayActive = active;
    _displayQueue = _displayQueue.then((_) async {
      if (!active) {
        await _restoreQrDisplay();
      } else if (mounted && _displayActive) {
        await _activateQrDisplay();
      }
    });
  }

  Future<void> _activateQrDisplay() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    if (!_displayActive || !_supportsNativeBrightness || _brightnessOverridden)
      return;
    try {
      await ScreenBrightness.instance.setAutoReset(true);
      await ScreenBrightness.instance.setAnimate(true);
      if (!_displayActive) return;
      await ScreenBrightness.instance.setApplicationScreenBrightness(1);
      _brightnessOverridden = true;
    } catch (_) {
      _brightnessOverridden = false;
    }
  }

  Future<void> _restoreQrDisplay() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {}
    if (!_supportsNativeBrightness || !_brightnessOverridden) return;
    _brightnessOverridden = false;
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _setDisplayActive(true);
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _setDisplayActive(false);
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _setDisplayActive(false);
    super.dispose();
  }

  Future<void> _tick() async {
    if (!mounted) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final window = now ~/ 300000;
    setState(() => _timeRemaining = 300 - ((now % 300000) ~/ 1000));
    if (_loadedWindow == window && _token != null) return;
    if (_loadedWindow != window && _token != null) {
      setState(() => _token = null);
    }
    if (_loading || _failedWindow == window) return;
    _loading = true;
    setState(() => _failed = false);
    try {
      final token = await widget.api.getQrToken(widget.customer.phone);
      if (!mounted) return;
      if (DateTime.now().millisecondsSinceEpoch ~/ 300000 != window) return;
      setState(() {
        _token = token;
        _loadedWindow = window;
        _failed = false;
        _failedWindow = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _token = null;
        _failedWindow = window;
      });
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final minutes = (_timeRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_timeRemaining % 60).toString().padLeft(2, '0');
    final rate =
        widget.customer.tier?.percent ?? widget.customer.cashbackPercent;
    final platform = defaultTargetPlatform;
    final walletLabel = switch (platform) {
      TargetPlatform.iOS => 'add_apple_wallet'.tr,
      TargetPlatform.android => 'add_google_wallet'.tr,
      _ => 'guest_wallet'.tr,
    };
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xffffe69e), Color(0xffffca42), Color(0xffffb403)],
          ),
        ),
        child: SafeArea(
          top: false,
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: _descriptionFont,
              color: _ink,
              fontSize: 14,
            ),
            child: Column(
              children: [
                const SizedBox(height: 9),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0x35532108),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 14, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'pinned_guest_card'.tr,
                              style: const TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white70,
                        ),
                        tooltip: 'close_tooltip'.tr,
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.close_rounded, color: _ink),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(
                        context,
                      ).copyWith(overscroll: false),
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: 1 + _history.length + (_hasMore ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (i > _history.length) return _pageFooter();
                          if (i > 0)
                            return _operation(
                              _history[i - 1],
                              i == _history.length && !_hasMore,
                            );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(26),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 18,
                                ),
                                child: Column(
                                  children: [
                                    LayoutBuilder(
                                      builder: (context, box) {
                                        final qrSize = min(
                                          box.maxWidth,
                                          _large
                                              ? 360.0
                                              : max(
                                                  200.0,
                                                  min(
                                                    248.0,
                                                    box.maxWidth * .68,
                                                  ),
                                                ),
                                        );
                                        return GestureDetector(
                                          onTap: _token == null
                                              ? null
                                              : () => setState(
                                                  () => _large = !_large,
                                                ),
                                          child: Semantics(
                                            image: true,
                                            label:
                                                '${'my_qr'.tr}. ${'qr_update_in'.tr} $minutes:$seconds',
                                            child: ExcludeSemantics(
                                              child: BulkaHero(
                                                tag: widget.heroTag,
                                                child: Container(
                                                  key: const ValueKey(
                                                    'customer-qr-code',
                                                  ),
                                                  width: qrSize,
                                                  height: qrSize,
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          BulkaRadii.card,
                                                        ),
                                                    border: Border.all(
                                                      color: _almond.withValues(
                                                        alpha: 0.45,
                                                      ),
                                                    ),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: _cocoa
                                                            .withValues(
                                                              alpha: 0.12,
                                                            ),
                                                        blurRadius: 22,
                                                        offset: const Offset(
                                                          0,
                                                          12,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  alignment: Alignment.center,
                                                  child:
                                                      _token == null && !_failed
                                                      ? const CircularProgressIndicator(
                                                          color: _bulkaYellow,
                                                        )
                                                      : _failed
                                                      ? SingleChildScrollView(
                                                          child: Column(
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              const Icon(
                                                                Icons
                                                                    .qr_code_2_rounded,
                                                                color: _caramel,
                                                                size: 64,
                                                              ),
                                                              const SizedBox(
                                                                height: 8,
                                                              ),
                                                              Text(
                                                                'qr_unavailable'
                                                                    .tr,
                                                                textAlign:
                                                                    TextAlign
                                                                        .center,
                                                                style: const TextStyle(
                                                                  color:
                                                                      _errorRed,
                                                                  fontSize:
                                                                      BulkaTypeScale
                                                                          .caption,
                                                                ),
                                                              ),
                                                              TextButton(
                                                                onPressed: () {
                                                                  _failedWindow =
                                                                      null;
                                                                  _failed =
                                                                      false;
                                                                  unawaited(
                                                                    _tick(),
                                                                  );
                                                                },
                                                                child: Text(
                                                                  'retry_btn'
                                                                      .tr,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        )
                                                      : Stack(
                                                          alignment:
                                                              Alignment.center,
                                                          children: [
                                                            QrImageView(
                                                              data: _token!,
                                                              size: qrSize - 24,
                                                              backgroundColor:
                                                                  Colors.white,
                                                              errorCorrectionLevel:
                                                                  QrErrorCorrectLevel
                                                                      .H,
                                                              eyeStyle: const QrEyeStyle(
                                                                eyeShape:
                                                                    QrEyeShape
                                                                        .square,
                                                                color: Color(
                                                                  0xFF4E2C1E,
                                                                ),
                                                              ),
                                                              dataModuleStyle: const QrDataModuleStyle(
                                                                dataModuleShape:
                                                                    QrDataModuleShape
                                                                        .circle,
                                                                color: Color(
                                                                  0xFF4E2C1E,
                                                                ),
                                                              ),
                                                            ),
                                                            Container(
                                                              width:
                                                                  qrSize *
                                                                  38 /
                                                                  216,
                                                              height:
                                                                  qrSize *
                                                                  38 /
                                                                  216,
                                                              decoration: BoxDecoration(
                                                                color: Colors
                                                                    .white,
                                                                shape: BoxShape
                                                                    .circle,
                                                                border: Border.all(
                                                                  color: Colors
                                                                      .white,
                                                                  width: 3,
                                                                ),
                                                              ),
                                                              child: ClipOval(
                                                                child: Image.asset(
                                                                  'assets/brand/qr_logo.png',
                                                                  fit: BoxFit
                                                                      .cover,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      'pinned_show_qr'.tr,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "${'qr_update_in'.tr} $minutes:$seconds",
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'guest_balance'.tr,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                      Text(
                                        '${formatMoney(widget.customer.balance)} Б',
                                        style: const TextStyle(
                                          fontSize: 29,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (rate > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white54,
                                        borderRadius: BorderRadius.circular(26),
                                      ),
                                      child: Text(
                                        'pinned_qr_reward'.trArgs({
                                          'rate': '$rate',
                                        }),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (_expiry != null) _expiryLine(_expiry!),
                              const SizedBox(height: 16),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 54,
                                ),
                                child: TextButton.icon(
                                  onPressed: () => _openWallet(platform),
                                  style: TextButton.styleFrom(
                                    backgroundColor: _paper,
                                    foregroundColor: _ink,
                                    iconColor: _ink,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 20,
                                  ),
                                  label: Text(
                                    walletLabel,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  17,
                                  18,
                                  17,
                                  12,
                                ),
                                decoration: BoxDecoration(
                                  color: _paper,
                                  borderRadius: BorderRadius.vertical(
                                    top: const Radius.circular(24),
                                    bottom: Radius.circular(
                                      _history.isEmpty ? 24 : 0,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'guest_history'.tr,
                                      style: const TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (_history.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 14,
                                        ),
                                        child: Text('balance_history_empty'.tr),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _ink = Color(0xff51270f), _paper = Color(0xfffffcf6);
  bool _large = false;
  // Keep the server order, including the UUID tie-breaker for equal timestamps.
  late final _history = List<BonusTransaction>.of(widget.transactions);
  late bool _hasMore =
      _history.length >= 20 && !widget.api.isFamilyChildSession;
  bool _fetching = false;
  bool _pageError = false;

  Future<void> _nextPage() async {
    if (!mounted || _fetching || !_hasMore || _pageError) return;
    _fetching = true;
    final scope = widget.api.sessionCacheScope;
    try {
      final page = await widget.api.getOlderBonuses(_history.last);
      if (!mounted || scope != widget.api.sessionCacheScope) return;
      final seen = _history.map((tx) => tx.id).toSet();
      final fresh = page.items.where((tx) => seen.add(tx.id)).toList();
      setState(() {
        _history.addAll(fresh);
        _hasMore = page.hasMore && fresh.isNotEmpty;
      });
    } catch (_) {
      if (mounted) setState(() => _pageError = true);
    } finally {
      _fetching = false;
    }
  }

  Widget _pageFooter() {
    if (!_fetching && !_pageError) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _nextPage());
    }
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: _pageError
          ? TextButton(
              onPressed: () => setState(() => _pageError = false),
              child: Text('retry_btn'.tr),
            )
          : const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: _ink),
            ),
    );
  }

  Widget _operation(BonusTransaction tx, bool last) {
    // A walking reward can be synced days later. Its day is a calendar date.
    final date = tx.walkingDate == null
        ? DateTime.tryParse(tx.timestamp)?.toLocal()
        : DateTime.tryParse(tx.walkingDate!);
    final kind = tx.type.toLowerCase();
    final (icon, color, title) = switch (kind) {
      _ when tx.isLentaLike => (
        Icons.favorite_rounded,
        const Color(0xffdc493f),
        tx.label,
      ),
      _ when tx.isLentaPost => (
        Icons.chat_bubble_outline,
        const Color(0xffaa6200),
        tx.label,
      ),
      _ when tx.isWalkingReward => (
        Icons.schedule,
        const Color(0xff35743f),
        tx.label,
      ),
      _ when (tx.orderId ?? '').startsWith('REFERRAL-') && tx.isEarning => (
        Icons.person_add_alt,
        const Color(0xff7354a3),
        'guest_referral'.tr,
      ),
      'earning' || 'deposit' => (
        Icons.shopping_bag_outlined,
        const Color(0xff875514),
        'guest_purchase'.tr,
      ),
      'manual_deposit' => (
        Icons.card_giftcard_rounded,
        const Color(0xff7354a3),
        tx.label,
      ),
      'expiration' => (
        Icons.schedule_rounded,
        const Color(0xff73594b),
        tx.label,
      ),
      'refund_reversal' || 'cancelled_deposit' => (
        Icons.refresh_rounded,
        const Color(0xff356582),
        tx.label,
      ),
      _ => (
        Icons.account_balance_wallet_outlined,
        const Color(0xff9b4629),
        tx.label,
      ),
    };
    return Material(
      color: _paper,
      borderRadius: BorderRadius.vertical(
        bottom: Radius.circular(last ? 24 : 0),
      ),
      child: InkWell(
        onTap: tx.items?.isNotEmpty == true
            ? () =>
                  TransactionCard(transaction: tx)._showReceiptDetails(context)
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xffeee4d5))),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: color.withValues(alpha: .12),
                  child: tx.isWalkingReward
                      ? CustomPaint(
                          key: const ValueKey("guest-walking-icon"),
                          size: const Size.square(21),
                          painter: _GuestWalkPainter(color),
                        )
                      : Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (date != null)
                        Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(date),
                          style: const TextStyle(
                            color: Color(0xff755039),
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 104),
                    child: Text(
                      "${tx.isEarning ? '+' : '−'}${formatMoney(tx.amount.abs())} Б",
                      style: TextStyle(
                        color: tx.isEarning ? const Color(0xff247654) : _ink,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openWallet(TargetPlatform platform) async {
    try {
      final uri = Uri.parse(
        await widget.api.createWalletUrl(
          widget.customer.phone,
          platform: platform,
        ),
      );
      if (!mounted) return;
      await _openExternalUrl(
        context,
        uri,
        'error_open_wallet'.tr,
        sameWindowOnWeb: true,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text('wallet_unavailable'.tr)));
    }
  }
}

class _GuestWalkPainter extends CustomPainter {
  const _GuestWalkPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.9;
    canvas.drawCircle(const Offset(13, 4), 2, pen);
    canvas.drawPath(
      Path()
        ..moveTo(5, 13)
        ..lineTo(7, 9)
        ..lineTo(11, 8)
        ..lineTo(14, 12)
        ..lineTo(19, 13)
        ..moveTo(12, 9)
        ..lineTo(10, 15)
        ..lineTo(14, 17)
        ..lineTo(15, 22)
        ..moveTo(10, 15)
        ..lineTo(8, 19)
        ..lineTo(4, 21),
      pen,
    );
  }

  @override
  bool shouldRepaint(_GuestWalkPainter oldDelegate) =>
      oldDelegate.color != color;
}
