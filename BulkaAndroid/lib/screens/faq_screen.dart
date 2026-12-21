part of '../main.dart';

class FaqScreen extends StatefulWidget {
  const FaqScreen({required this.api, this.tier, super.key});
  final BulkaApiClient api;
  final Tier? tier;

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  List<FaqItem> _items = const [];
  final Set<String> _expanded = {};
  bool _loading = true;
  bool _failed = false;
  int _requestRevision = 0;

  @override
  void initState() {
    super.initState();
    appLanguageNotifier.addListener(_onLanguageChanged);
    unawaited(_load());
    unawaited(_loadLevels());
  }

  @override
  void didUpdateWidget(covariant FaqScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api) unawaited(_load());
    if (oldWidget.api != widget.api || oldWidget.tier != widget.tier) {
      _tier = null;
      _levels = const [];
      unawaited(_loadLevels());
    }
  }

  @override
  void dispose() {
    appLanguageNotifier.removeListener(_onLanguageChanged);
    _requestRevision++;
    super.dispose();
  }

  void _onLanguageChanged() {
    _expanded.clear();
    unawaited(_load());
    unawaited(_loadLevels());
  }

  Future<void> _load({bool refresh = false}) async {
    final revision = ++_requestRevision;
    final language = AppLang.current;
    setState(() {
      _loading = true;
      _failed = false;
      _items = const [];
    });
    try {
      final items = await widget.api.getPublicFaq(
        language: language,
        refresh: refresh,
      );
      if (!mounted || revision != _requestRevision) return;
      setState(() {
        _items = items;
        _expanded.removeWhere((id) => !items.any((item) => item.id == id));
        _loading = false;
      });
    } catch (_) {
      if (!mounted || revision != _requestRevision) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Tier? _tier;
  List<TierItem> _levels = const [];
  int _revision = 0;

  Future<void> _loadLevels({bool refresh = false}) async {
    final revision = ++_revision;
    var tier = _tier ?? widget.tier;
    if (refresh && tier != null && widget.api.isAuthenticated) {
      try {
        tier = await widget.api.getCustomerLoyalty() ?? tier;
      } on Exception {
        /* Retain the profile snapshot when offline. */
      }
    }
    var levels = tier?.allTiers ?? const <TierItem>[];
    if (levels.isEmpty) {
      try {
        levels = await widget.api.publicCashbackLevels();
      } on Exception {
        levels = _levels;
      }
    }
    if (!mounted || revision != _revision) return;
    setState(() {
      _tier = tier;
      _levels = levels;
    });
  }

  Future<void> _refresh() async {
    await Future.wait([_load(refresh: true), _loadLevels(refresh: true)]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final tier = _tier ?? widget.tier;
    final levels = _levels.isNotEmpty
        ? _levels
        : tier?.allTiers ?? const <TierItem>[];
    final current = tier == null
        ? -1
        : levels.indexWhere(
            (l) => l.code.isNotEmpty
                ? l.code == tier.code
                : l.localizedName == tier.localizedName,
          );
    return Scaffold(
      key: const ValueKey('faq-screen'),
      backgroundColor: colors.surfaceCream,
      appBar: _cashbackBar(context,refresh:_loading ? null : _refresh),
      body: SafeArea(
        top: false,
        child: BulkaRefresh(
          onRefresh: _refresh,
          child: ListView(
            key: const PageStorageKey('faq-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              Stack(
                children: [
                  Positioned.fill(
                    top:
                        -(MediaQuery.paddingOf(context).top +
                            BulkaLayout.appBarHeight(context)),
                    bottom: 2,
                    child: const IgnorePointer(child: _AccountPattern()),
                  ),
                  Column(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          child: _CashbackProgress(
                            tier: tier,
                            atTop: current >= 0 && current == levels.length - 1,
                          ),
                        ),
                      ),
                      Container(
                        height: 24,
                        decoration: BoxDecoration(
                          color: colors.surfaceCream,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(26),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 640),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (levels.isNotEmpty) ...[
                        Text(
                          'cashback_levels'.tr,
                          style: _cashStyle(18, colors.brandBrown),
                        ),
                        const SizedBox(height: 12),
                        for (var i = 0; i < levels.length; i++)
                          _CashbackRow(
                            item: levels[i],
                            index: i,
                            selected: i == current,
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(2, 4, 2, 22),
                          child: Text(
                            'cashback_spend'.tr,
                            style: _cashStyle(
                              13,
                              const Color(0xFF765342),
                              FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                      Semantics(
                        header: true,
                        child: Text(
                          'faq_title'.tr,
                          style: _cashStyle(18, colors.brandBrown),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_loading)
                        _FaqStatus(message: 'faq_loading'.tr, loading: true)
                      else if (_failed)
                        _FaqStatus(
                          message: 'faq_load_error'.tr,
                          actionLabel: 'faq_retry'.tr,
                          onAction: _refresh,
                        )
                      else if (_items.isEmpty)
                        _FaqStatus(
                          message: 'faq_empty'.tr,
                          actionLabel: 'faq_refresh'.tr,
                          onAction: _refresh,
                        )
                      else
                        for (final item in _items)
                          Padding(
                            key: ValueKey('faq-item-${item.id}'),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(17),
                              clipBehavior: Clip.antiAlias,
                              child: _FaqQuestion(
                                item: item,
                                expanded: _expanded.contains(item.id),
                                onToggle: () => setState(() {
                                  if (!_expanded.add(item.id)) {
                                    _expanded.remove(item.id);
                                  }
                                }),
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
      ),
    );
  }
}

TextStyle _cashStyle(
  double size,
  Color color, [
  FontWeight weight = FontWeight.w700,
]) => TextStyle(
  fontFamily: _descriptionFont,
  fontSize: size,
  fontWeight: weight,
  height: 1.3,
  color: color,
);

String _cashAmount(double value) {
  return "${formatMoney(value).replaceAll('.', ',')} ₸";
}

class _CashbackProgress extends StatelessWidget {
  const _CashbackProgress({required this.tier, required this.atTop});
  final Tier? tier;
  final bool atTop;
  @override
  Widget build(BuildContext context) {
    final current = tier;
    final goal = current?.nextTh?.toDouble() ?? 0.0;
    final left = current?.remaining ?? 0.0;
    final next = current?.localizedNextTier;
    const cocoa = Color(0xFF4C240F);
    const gold = Color(0xFFFFD261);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (current != null)
                    Text('cashback_your'.tr, style: _cashStyle(13, cocoa)),
                  const SizedBox(height: 4),
                  Text(
                    current == null
                        ? 'cashback_intro'.tr
                        : '${current.localizedName} · ${current.percent}%',
                    style: _cashStyle(
                      current == null ? 24 : 28,
                      cocoa,
                      FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'loyalty_bonus_rate'.tr,
                    style: _cashStyle(13, cocoa, FontWeight.w500),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (current == null)
              Image.asset(
                'assets/brand/referral_buns.webp',
                width: 100,
                height: 90,
                fit: BoxFit.contain,
              )
            else
              ExcludeSemantics(
                child: Transform.rotate(
                  angle: 0.16,
                  child: Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: gold, width: 3),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFFFAD00),
                          Color(0xFFFFED9A),
                          Color(0xFFFFB300),
                          Color(0xFFFFDC68),
                        ],
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0xFFBF6304),
                          offset: Offset(4, 6),
                        ),
                      ],
                    ),
                    child: Container(
                      width: 62,
                      height: 62,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFE99A0B),
                          width: 2,
                        ),
                      ),
                      child: Text(
                        _bonusUnit,
                        textScaler: TextScaler.noScaling,
                        style: _cashStyle(
                          38,
                          const Color(0xFFAD5501),
                          FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (goal > 0 && left > 0 && left <= goal && next != null) ...[
          const SizedBox(height: 20),
          LinearProgressIndicator(
            value: (goal - left) / goal,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: cocoa,
            backgroundColor: const Color(0xAAFFFFFF),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(_cashAmount(goal - left), style: _cashStyle(12, cocoa)),
              Text(_cashAmount(goal), style: _cashStyle(12, cocoa)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'cashback_left'.tr
                .replaceAll('{level}', next)
                .replaceAll(
                  '{rate}',
                  current?.nextPercent == null
                      ? ''
                      : ' (${current!.nextPercent}%)',
                )
                .replaceAll('{amount}', _cashAmount(left)),
            style: _cashStyle(14, cocoa, FontWeight.w600),
          ),
        ] else if (atTop && next == null) ...[
          const SizedBox(height: 16),
          Text('cashback_max'.tr, style: _cashStyle(14, cocoa)),
        ],
      ],
    );
  }
}

class _CashbackRow extends StatelessWidget {
  const _CashbackRow({
    required this.item,
    required this.index,
    required this.selected,
  });
  final TierItem item;
  final int index;
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final metal = _WalletMetal.forCode(
      item.code.isEmpty
          ? (index == 0
                ? 'bronze'
                : index == 1
                ? 'silver'
                : 'gold')
          : item.code,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: metal.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          CustomPaint(
            size: const Size.square(24),
            painter: _TierCrown(metal.ink),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(item.localizedName, style: _cashStyle(16, metal.ink)),
                    if (selected)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xBBFFFFFF),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          'cashback_here'.tr,
                          style: _cashStyle(11, metal.ink, FontWeight.w600),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  item.threshold == 0
                      ? 'cashback_first'.tr
                      : 'cashback_from'.tr.replaceAll(
                          '{amount}',
                          _cashAmount(item.threshold),
                        ),
                  style: _cashStyle(12, metal.ink, FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 86),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${item.percent}%',
                style: _cashStyle(24, metal.ink, FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqStatus extends StatelessWidget {
  const _FaqStatus({
    required this.message,
    this.loading = false,
    this.actionLabel,
    this.onAction,
  });
  final String message;
  final bool loading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
    child: Column(
      children: [
        if (loading) ...[
          const SizedBox.square(
            dimension: 28,
            child: BulkaLoading(),
          ),
          const SizedBox(height: 16),
        ],
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.bulkaColors.mutedText,
              fontSize: BulkaTypeScale.body,
              height: 1.5,
            ),
          ),
        ),
        if (onAction != null) ...[
          const SizedBox(height: 16),
          OutlinedButton(
            key: const ValueKey('faq-retry'),
            onPressed: onAction,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(BulkaTouch.minimum, 48),
            ),
            child: Text(actionLabel!),
          ),
        ],
      ],
    ),
  );
}

class _FaqQuestion extends StatelessWidget {
  const _FaqQuestion({
    required this.item,
    required this.expanded,
    required this.onToggle,
  });

  final FaqItem item;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final answer = expanded
        ? Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Text(
              item.answer,
              key: ValueKey('faq-answer-${item.id}'),
              style: TextStyle(
                color: colors.mutedText,
                fontSize: BulkaTypeScale.body,
                height: 1.5,
              ),
            ),
          )
        : const SizedBox(width: double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          key: ValueKey('faq-question-semantics-${item.id}'),
          button: true,
          expanded: expanded,
          label: item.question,
          onTap: onToggle,
          excludeSemantics: true,
          child: InkWell(
            key: ValueKey('faq-question-${item.id}'),
            onTap: onToggle,
            excludeFromSemantics: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 18,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.question,
                        style: TextStyle(
                          color: colors.brandBrown,
                          fontFamily: _headingFont,
                          fontSize: BulkaTypeScale.body,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.brandBrown,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        expanded ? Icons.remove_rounded : Icons.add_rounded,
                        color: colors.brandBrown,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (BulkaMotion.reduced(context))
          answer
        else
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            curve: Curves.easeOutCubic,
            child: answer,
          ),
      ],
    );
  }
}

AppBar _cashbackBar(BuildContext context,{VoidCallback? back,VoidCallback? refresh}){const chocolate=Color(0xff4c240f); return AppBar(leading: back == null ? null : BackButton(onPressed:back),
        backgroundColor: const Color(0xFFFFBC10),
        flexibleSpace: const SizedBox.expand(child: _AccountPattern()),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        foregroundColor: chocolate,
        iconTheme: const IconThemeData(color: chocolate),
        actionsIconTheme: const IconThemeData(color: chocolate),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        toolbarHeight: BulkaLayout.appBarHeight(context),
        centerTitle: true,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('cashback_page'.tr, style: _cashStyle(18, chocolate)),
        ),
        actions: [
          IconButton(
            key: const ValueKey('faq-refresh'),
            tooltip: 'faq_refresh'.tr,
            onPressed: refresh,
            icon: const Icon(Icons.refresh_rounded, color: chocolate),
          ),
          const SizedBox(width: 6),
        ],
       );
}
