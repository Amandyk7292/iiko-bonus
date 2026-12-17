part of '../main.dart';

@visibleForTesting
Widget buildLoyaltyHistoryButtonForTest({required VoidCallback onPressed}) =>
    _LoyaltyHistoryButton(onPressed: onPressed);

class _LoyaltyHistoryButton extends StatelessWidget {
  const _LoyaltyHistoryButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => GradientButton(
    key: const ValueKey('balance-history-button'),
    foregroundColor: _bulkaBrown,
    borderColor: Colors.transparent,
    shadows: BulkaButtonSurface.softShadow,
    onPressed: onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const BulkaNavIcon(
          kind: BulkaNavIconKind.history,
          size: 20,
          color: _bulkaBrown,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'balance_history_btn'.tr,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: _descriptionFont,
              fontSize: BulkaTypeScale.title,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PurchaseStamps extends StatelessWidget {
  const _PurchaseStamps(this.transactions);
  final List<BonusTransaction> transactions;
  @override
  Widget build(BuildContext context) {
    final purchaseCount = _recentPurchaseCount(transactions);
    final firstReward = _RewardState.fromPurchases(purchaseCount, 6);
    final secondReward = _RewardState.fromPurchases(purchaseCount, 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RewardProgress(
          title: 'reward_6_desc'.tr,
          remaining: firstReward.remaining,
          progress: firstReward.progress,
        ),
        const SizedBox(height: 22),
        _RewardProgress(
          title: 'reward_12_desc'.tr,
          remaining: secondReward.remaining,
          progress: secondReward.progress,
        ),
        const SizedBox(height: 24),
        _StampRow(completed: purchaseCount, total: 12),
      ],
    );
  }
}

class _QrLoadingChip extends StatefulWidget {
  const _QrLoadingChip({super.key, this.codeOnly = false});
  final bool codeOnly;
  @override
  State<_QrLoadingChip> createState() => _QrLoadingChipState();
}

class _QrLoadingChipState extends State<_QrLoadingChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BulkaMotion.reduced(context)) {
      shine.stop();
      shine.value = .5;
    } else if (!shine.isAnimating) {
      shine.repeat();
    }
  }

  @override
  void dispose() {
    shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: widget.codeOnly
            ? const Color(0xffffe7ab)
            : const Color(0xcfffffff),
        borderRadius: BorderRadius.circular(widget.codeOnly ? 18 : 12),
      ),
    );
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: shine,
        child: widget.codeOnly
            ? code
            : Container(
                width: 182,
                height: 66,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xffffdf85),
                      Color(0xffffc431),
                      Color(0xffffb409),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(36),
                ),
                child: Row(
                  children: [
                    code,
                    const SizedBox(width: 13),
                    Expanded(
                      child: Container(
                        height: 16,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: const Color(0x91ffffff),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        builder: (context, child) {
          final x = shine.value * 4 - 2;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment(x - .65, -.25),
              end: Alignment(x + .65, .25),
              colors: const [
                Color(0x00ffffff),
                Color(0xafffffff),
                Color(0x00ffffff),
              ],
            ).createShader(rect),
            child: child,
          );
        },
      ),
    );
  }
}

class _PinnedLoyaltyCard extends StatelessWidget {
  const _PinnedLoyaltyCard({
    required this.api,
    required this.customer,
    required this.expanded,
    required this.open,
  });
  final BulkaApiClient api;
  final Customer customer;
  final ValueNotifier<bool> expanded;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final balance = "${formatMoney(customer.balance)} Б";
    final percent = customer.tier?.percent;
    final detail = percent != null && percent > 0
        ? 'pinned_qr_reward'.tr.replaceAll('{rate}', '$percent')
        : balance;
    return Center(
      child: TapRegion(
        onTapOutside: (_) => expanded.value = false,
        child: ValueListenableBuilder<bool>(
          valueListenable: expanded,
          child: BulkaHero(
            tag: 'qr-${customer.phone}',
            child: FittedBox(
              child: _InlineQrPreview(
                key: ValueKey(customer.phone),
                api: api,
                customer: customer,
              ),
            ),
          ),
          builder: (context, big, preview) {
            return Semantics(
              button: true,
              expanded: big,
              label: big ? 'open_qr_btn'.tr : 'pinned_guest_card'.tr,
              child: GestureDetector(
                key: const ValueKey('qr-preview-button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (big) {
                    open();
                  } else {
                    expanded.value = true;
                  }
                },
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    return TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        begin: big ? 1.0 : 0.0,
                        end: big ? 1.0 : 0.0,
                      ),
                      duration: BulkaMotion.duration(
                        context,
                        const Duration(milliseconds: 600),
                      ),
                      builder: (context, t, _) {
                        final u = 1 - t;
                        final spring = 1 - cos(8 * t) * u * u * u;
                        final smooth = t * t * (3 - 2 * t);
                        final wide = min(400.0, bounds.maxWidth);
                        final compact = min(182.0, wide);
                        return Container(
                          width: compact + (wide - compact) * spring,
                          height: 66 + 46 * spring,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFFFFDF85),
                                Color(0xFFFFC431),
                                Color(0xFFFFB409),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(
                              36 - 12 * smooth,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x36875004),
                                blurRadius: 22,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final side = min(
                                min(box.maxHeight, 50 + 38 * smooth),
                                min(88.0, box.maxWidth * .34),
                              );
                              return Row(
                                children: [
                                  SizedBox.square(
                                    dimension: side,
                                    child: preview,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Opacity(
                                      opacity: ((t - .5).abs() * 3).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                      child: DefaultTextStyle(
                                        style: const TextStyle(
                                          fontFamily: _descriptionFont,
                                          color: Color(0xff51270f),
                                          fontWeight: FontWeight.w600,
                                        ),
                                        child: t >= .5
                                            ? FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      'pinned_guest_card'.tr,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 5),
                                                    Text(
                                                      'pinned_show_qr'.tr,
                                                      style: const TextStyle(
                                                        fontSize: 17,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 5),
                                                    Text(
                                                      detail,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            : FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  balance,
                                                  style: const TextStyle(
                                                    fontSize: 19,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                  if (t > .78)
                                    const Align(
                                      alignment: Alignment.topRight,
                                      child: Padding(
                                        padding: EdgeInsets.only(top: 5),
                                        child: CustomPaint(
                                          size: Size.square(16),
                                          painter: _ExpandQrPainter(),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _InlineQrPreview extends StatefulWidget {
  const _InlineQrPreview({
    super.key,
    required this.api,
    required this.customer,
  });

  final BulkaApiClient api;
  final Customer customer;

  @override
  State<_InlineQrPreview> createState() => _InlineQrPreviewState();
}

class _InlineQrPreviewState extends State<_InlineQrPreview> {
  Timer? _timer;
  int? _loadedWindow;
  String? _token;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _refreshForCurrentWindow();
  }

  @override
  void didUpdateWidget(covariant _InlineQrPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customer.phone != widget.customer.phone) {
      _loadedWindow = null;
      _refreshForCurrentWindow();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshForCurrentWindow() async {
    if (!mounted) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final window = now ~/ 300000;
    if (_loadedWindow == window && _token != null) {
      _scheduleNextWindowRefresh();
      return;
    }
    setState(() => _loading = true);
    try {
      final token = await widget.api.getQrToken(widget.customer.phone);
      if (!mounted) return;
      setState(() {
        _token = token;
        _loadedWindow = window;
        _loading = false;
        _failed = false;
      });
      _scheduleNextWindowRefresh();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _token = null;
        _loading = false;
        _failed = true;
      });
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 20), _refreshForCurrentWindow);
    }
  }

  void _scheduleNextWindowRefresh() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final msUntilNextWindow = 300000 - (now % 300000) + 250;
    _timer?.cancel();
    _timer = Timer(
      Duration(milliseconds: msUntilNextWindow),
      _refreshForCurrentWindow,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: _failed,
      label: _failed ? 'qr_retry'.tr : 'my_qr'.tr,
      child: Container(
        width: 116,
        height: 116,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: BulkaButtonSurface.ivoryGradient,
          borderRadius: BorderRadius.circular(BulkaRadii.card),
          border: Border.all(
            color: const Color(0xFFE2C995),
            width: BulkaStrokes.hairline,
          ),
          boxShadow: BulkaButtonSurface.softShadow,
        ),
        child: _loading
            ? const _QrLoadingChip(codeOnly: true)
            : _token == null
            ? IconButton(
                onPressed: _refreshForCurrentWindow,
                tooltip: 'qr_retry'.tr,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: _bulkaBrown,
                  size: 42,
                ),
              )
            : Stack(
                alignment: Alignment.center,
                children: [
                  QrImageView(
                    data: _token!,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.H,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF4E2C1E),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.circle,
                      color: Color(0xFF4E2C1E),
                    ),
                  ),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/brand/qr_logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _RewardProgress extends StatelessWidget {
  const _RewardProgress({
    required this.title,
    required this.remaining,
    required this.progress,
  });

  final String title;
  final int remaining;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Colors.black,
            fontFamily: _headingFont,
            fontSize: BulkaTypeScale.titleSmall,
            height: 1.2,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 14),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(end: progress.clamp(0, 1)),
          duration: BulkaMotion.duration(context, BulkaMotion.emphasized),
          curve: BulkaMotion.enterCurve,
          builder: (context, animatedProgress, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                height: 8,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F0EE),
                  borderRadius: BorderRadius.circular(BulkaRadii.pill),
                ),
              ),
              FractionallySizedBox(
                widthFactor: animatedProgress,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: _bulkaYellow,
                    gradient: _bulkaGlassGradient,
                    borderRadius: BorderRadius.circular(BulkaRadii.pill),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: -12,
                child: Align(
                  alignment: FractionalOffset(animatedProgress, 0.5),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8D7DD),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      color: Color(0xFFB86A7B),
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '${'remaining_purchases'.tr}: $remaining',
          style: const TextStyle(
            color: Colors.black,
            fontSize: BulkaTypeScale.title,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _StampRow extends StatelessWidget {
  const _StampRow({required this.completed, required this.total});

  final int completed;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var row = 0; row < 2; row++) ...[
          Row(
            children: [
              for (var i = 0; i < 6; i++)
                Expanded(
                  child: Center(
                    child: _StampDot(
                      filled: row * 6 + i < min(completed, total),
                    ),
                  ),
                ),
            ],
          ),
          if (row == 0) const SizedBox(height: 14),
        ],
      ],
    );
  }
}

class _StampDot extends StatelessWidget {
  const _StampDot({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: BulkaMotion.duration(context, BulkaMotion.fast),
      curve: BulkaMotion.standardCurve,
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: filled ? _bulkaYellow : Colors.white,
        gradient: filled ? _bulkaGlassGradient : null,
        shape: BoxShape.circle,
        border: Border.all(
          color: filled ? const Color(0xFFD0AA5A) : const Color(0xFFF0EFED),
          width: 1.4,
        ),
      ),
      child: Icon(
        Icons.bakery_dining_outlined,
        color: filled
            ? _bulkaBrown
            : const Color(0xFFE5E2DD).withValues(alpha: 0.78),
        size: 22,
      ),
    );
  }
}

class _RewardState {
  const _RewardState({required this.remaining, required this.progress});

  final int remaining;
  final double progress;

  factory _RewardState.fromPurchases(int purchases, int target) {
    final safeTarget = max(target, 1);
    final capped = purchases.clamp(0, safeTarget);
    return _RewardState(
      remaining: max(safeTarget - purchases, 0),
      progress: capped / safeTarget,
    );
  }
}

int _recentPurchaseCount(List<BonusTransaction> transactions) {
  final threshold = DateTime.now().subtract(const Duration(days: 30));
  final orderKeys = <String>{};
  for (final tx in transactions) {
    if (!tx.isEarning && (tx.orderTotal ?? 0) <= 0) continue;
    final parsed = DateTime.tryParse(tx.timestamp);
    if (parsed == null || !parsed.toLocal().isAfter(threshold)) continue;
    final key = (tx.orderId ?? '').isEmpty ? tx.id : tx.orderId!;
    orderKeys.add(key);
  }
  return orderKeys.length;
}

class _ExpandQrPainter extends CustomPainter {
  const _ExpandQrPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(9, 2)
      ..lineTo(14, 2)
      ..lineTo(14, 7)
      ..moveTo(14, 2)
      ..lineTo(2, 14)
      ..moveTo(2, 9)
      ..lineTo(2, 14)
      ..lineTo(7, 14);
    canvas.drawPath(
      path,
      Paint()
        ..color = _bulkaBrown
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ExpandQrPainter oldDelegate) => false;
}
