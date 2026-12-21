part of '../main.dart';

final _incomingGift = ValueNotifier<String?>(null);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.api,
    required this.customer,
    required this.transactions,
    required this.onBack,
    required this.onLogout,
    this.onPasswordChanged,
    required this.onRefreshProfile,
    required this.onOpenOrders,
    this.profileNeedsRecovery = false,
    this.onAvatarSaved,
    this.onOpenFaq,
    super.key,
  });

  final BulkaApiClient api;
  final Customer? customer;
  final bool profileNeedsRecovery;
  final List<BonusTransaction> transactions;
  final VoidCallback onBack;
  final Future<void> Function() onLogout;
  final Future<void> Function()? onPasswordChanged;
  final Future<void> Function() onRefreshProfile;
  final Future<void> Function() onOpenOrders;
  final CustomerAvatarSavedCallback? onAvatarSaved;
  final Future<void> Function()? onOpenFaq;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );
  bool _balanceUnavailable = false;

  void _syncShimmer() {
    final loading = widget.customer == null
        ? !widget.profileNeedsRecovery
        : _personalAccountBalance == null && !_balanceUnavailable;
    if (!loading || BulkaMotion.reduced(context)) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat(count: 8);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncShimmer();
  }

  @override
  void dispose() {
    if (kIsWeb) clientRouteNotifier.removeListener(_onSectionRoute);
    _incomingGift.removeListener(_checkGift);
    _shimmer.dispose();
    super.dispose();
  }

  final _navigationGate = _AsyncActionGate();
  double? _personalAccountBalance;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) clientRouteNotifier.addListener(_onSectionRoute);
    _incomingGift.addListener(_checkGift);
    _initialSection = kIsWeb ? _section : null;
    _startProfile();
  }

  @override
  void didUpdateWidget(ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customer?.id != widget.customer?.id ||
        oldWidget.api != widget.api) {
      _personalAccountBalance = null;
      _balanceUnavailable = false;
      _startProfile();
    }
    _syncShimmer();
  }

  void _checkGift() {
    if (_incomingGift.value == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.customer == null || !widget.api.isAuthenticated) return;
      final token = _incomingGift.value;
      if (token == null) return;
      _incomingGift.value = null;
      unawaited(_openGift(token));
    });
  }

  void _startProfile() {
    _checkGift();
    final customer = widget.customer;
    if (customer == null) return;
    if (kIsWeb) {
      final token = gift_contacts.takeGift();
      if (token != null)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_openGift(token));
        });
      _restoreSection();
    }
    unawaited(_loadPersonalAccountBalance());
  }

  Future<void> _openGift(String token) async {
    final owner = widget.customer?.id;
    String details = '';
    if (!kIsWeb) {
      try {
        final info = await widget.api.previewGiftLink(token);
        details = [
          "${_formatCartMoney((info['amount'] as num).round())} ₸",
          if (info['sender'] != null) info['sender'].toString(),
          if (info['message'] != null) info['message'].toString(),
          '',
        ].join('\n');
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(bulkaSnackBar(
          content: Text(_st('Не удалось открыть подарок. Повторите переход из СМС.', 'Сыйлық ашылмады. SMS сілтемесін қайта ашыңыз.')),
        ));
        return;
      }
    }
    if (!mounted || widget.customer?.id != owner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_st('Подарочная карта', 'Сыйлық картасы')),
        scrollable: true,
        content: Text(
          details + _st(
            'Зачислить подарок на личный счёт этого аккаунта?',
            'Сыйлықты осы аккаунттың жеке шотына қосу керек пе?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(_st('Отмена', 'Бас тарту')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(_st('Зачислить', 'Шотқа қосу')),
          ),
        ],
      ),
    );
    if (!mounted || widget.customer?.id != owner || ok != true) return;
    try {
      final amount = await widget.api.redeemGiftLink(token);
      if (!mounted) return;
      unawaited(_loadPersonalAccountBalance());
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(
          content: Text(
            "${_st('Зачислено на личный счёт', 'Жеке шотқа қосылды')} · ${_formatCartMoney(amount)} ₸",
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final mismatch = e is ApiException && e.code == 'GIFT_PHONE_MISMATCH';
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(
            mismatch
                ? _st(
                    'Номер аккаунта не совпадает. Войдите с номером, на который пришло СМС, и снова откройте ссылку.',
                    'Нөмір сәйкес емес. SMS келген нөмірмен кіріп, сілтемені қайта ашыңыз.',
                  )
                : e is ApiException
                ? e.message
                : 'error_save'.tr,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(_st('Понятно', 'Түсінікті')),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _confirmLogout() async {
    await _navigationGate.run(() async {
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.34),
        sheetAnimationStyle: BulkaMotion.sheetStyle(context),
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (_) => const _LogoutConfirmationSheet(),
      );

      if (confirmed == true) {
        try {
          await widget.onLogout();
        } catch (error) {
          if (!mounted) return;
          showApiErrorSnackBar(
            context,
            error,
            fallbackKey: 'logout_failed_retry',
          );
        }
      }
    });
  }

  // A placeholder belongs only to cold starts. The browser can deliver
  // popstate after Navigator has already removed the child route.
  _GiftSelection? _initialGift;
  String? _initialSection;
  String? _activeSection;

  void _onSectionRoute() {
    if (!mounted) return;
    if (_initialSection != null && _initialSection != _section) {
      setState(() {
        _initialSection = null;
        _initialGift = null;
      });
    }
    _restoreSection();
  }

  String? get _section {
    final uri = clientRouteNotifier.value;
    if (uri.path != '/profile' || isProfileBankReturn(uri)) return null;
    final key = uri.queryParameters['section'];
    return _sectionTitles.containsKey(key) ? key : null;
  }

  void _restoreSection() {
    final key = _section;
    if (key == null || widget.customer == null || _activeSection == key) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.customer != null &&
          _section == key &&
          _activeSection == null) {
        unawaited(_openPage(key));
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _openPage(String key) async {
    await _navigationGate.run(() async {
      if (!mounted) return;
      final initialGift = key == 'gifts' ? _initialGift : null;
      _initialGift = null;
      final WidgetBuilder builder = switch (key) {
        'personal' => (pageContext) => PersonalDataScreen(
          api: widget.api,
          customer: widget.customer!,
          onBack: () => Navigator.pop(pageContext),
          onLogout: widget.onLogout,
          onProfileUpdated: widget.onRefreshProfile,
          onAvatarSaved:
              widget.onAvatarSaved ??
              ({
                required customerId,
                required phone,
                required avatarKey,
                required avatarUrl,
              }) => widget.onRefreshProfile(),
        ),
        'account' => (_) => PersonalAccountScreen(
          api: widget.api,
          initialBalance: _personalAccountBalance,
        ),
        'settings' => (_) => _Settings07(
          api: widget.api,
          onChanged: widget.onPasswordChanged ?? widget.onLogout,
        ),
        'cards' => (_) => PaymentMethodsScreen(api: widget.api),
        'gifts' => (_) => RewardsScreen(
          api: widget.api,
          selection: initialGift,
        ),
        'family' => (_) => FamilyScreen(
          api: widget.api,
          onRefreshProfile: widget.onRefreshProfile,
        ),
        'invite' => (_) => ReferralScreen(api: widget.api),
        'documents' => (_) => const LegalDocumentsScreen(),
        _ => (_) => FaqScreen(api: widget.api, tier: widget.customer?.tier),
      };
      _activeSection = key;
      if (_initialSection != null) setState(() => _initialSection = null);
      final direct = kIsWeb && _section == key;
      try {
        await _pushClientPage(
          Navigator.of(context),
          direct
              ? PageRouteBuilder<void>(
                  transitionDuration: Duration.zero,
                  pageBuilder: (ctx, _, __) => builder(ctx),
                )
              : key == 'settings'
                  ? _settingsRoute<void>(context, builder: builder)
                  : MaterialPageRoute<void>(builder: builder),
          Uri(path: '/profile', queryParameters: {'section': key}),
          parent: Uri(path: '/profile'),
        );
      } finally {
        _activeSection = null;
        if (mounted) setState(() {});
      }
      if (mounted && (key == 'account' || key == 'gifts'))
        await _loadPersonalAccountBalance();
    });
  }

  Future<void> _loadPersonalAccountBalance() async {
    if (!mounted || widget.customer == null) return;
    final id = widget.customer!.id;
    final api = widget.api;
    final scope = api.sessionCacheScope;
    bool current() =>
        mounted &&
        widget.customer?.id == id &&
        widget.api == api &&
        api.sessionCacheScope == scope;
    final cacheKey = customerPreferenceKey('personal_account_balance', scope);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!current()) return;
      final cached = prefs.getDouble(cacheKey);
      if (cached != null) {
        setState(() => _personalAccountBalance = cached);
        _syncShimmer();
      }
      final account = await api.getPersonalAccount();
      if (!current()) return;
      final balance = _asDouble(account['balance']);
      setState(() {
        _personalAccountBalance = balance;
        _balanceUnavailable = false;
      });
      await prefs.setDouble(cacheKey, balance);
    } catch (_) {
      if (current() && _personalAccountBalance == null) {
        setState(() => _balanceUnavailable = true);
      }
    } finally {
      if (current()) _syncShimmer();
    }
  }

  Future<void> _openPersonalAccount() => _openPage('account');
  Future<void> _openPersonalData() => _openPage('personal');

  Future<void> _openOrders() async {
    await _navigationGate.run(widget.onOpenOrders);
  }

  @override
  Widget build(BuildContext context) {
    final customer = widget.customer;
    final colors = context.bulkaColors;
    if (kIsWeb &&
        _initialSection != null &&
        _initialSection == _section &&
        !widget.profileNeedsRecovery) {
      if (_section == 'settings') {
        return _Settings07(
          api: widget.api,
          onChanged: widget.onPasswordChanged ?? widget.onLogout,
          restoreBack: () => publishClientRoute(Uri(path: '/profile'), replace: true),
        );
      }
      if (_section == 'gifts') {
        return RewardsScreen(
          api: widget.api,
          restoring: true,
          selection: _initialGift ??= _GiftSelection(),
        );
      }
      return _linkedPageFrame(
        context, _section!,
        onBack: () => publishClientRoute(Uri(path: '/profile'), replace: true),
      );
    }
    return Scaffold(
      backgroundColor: _storefrontBackground,
      body: SafeArea(
        // The scroll padding already reserves the overlaid navigation bar.
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            BulkaLayout.bottomNavContentInset(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    key: const ValueKey('profile-settings'),
                    tooltip: _st('Настройки', 'Баптаулар'),
                    onPressed: () => _openPage('settings'),
                    icon: Icon(
                      Icons.settings_outlined,
                      size: 26,
                      color: colors.brandBrown,
                    ),
                  ),
                  if (customer != null)
                    _LogoutSplitButton(onLogout: _confirmLogout),
                ],
              ),
              const SizedBox(height: 12),

              // User Profile Card
              InkWell(
                onTap: customer == null ? null : _openPersonalData,
                borderRadius: BorderRadius.circular(BulkaRadii.card),
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceCream,
                    borderRadius: BorderRadius.circular(BulkaRadii.card),
                    border: Border.all(
                      color: colors.cardBorder,
                      width: BulkaStrokes.hairline,
                    ),
                    boxShadow: BulkaButtonSurface.softShadow,
                  ),
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      if (customer == null && !widget.profileNeedsRecovery)
                        _ProfilePlaceholder(
                          key: const ValueKey('profile-avatar-loading'),
                          animation: _shimmer,
                          width: 64,
                          height: 64,
                          radius: 32,
                        )
                      else
                        CustomerAvatar(
                          avatarKey: customer?.avatarKey,
                          avatarUrl: customer?.avatarUrl,
                          size: 64,
                        ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children:
                              customer == null && !widget.profileNeedsRecovery
                              ? [
                                  _ProfilePlaceholder(
                                    key: const ValueKey('profile-name-loading'),
                                    animation: _shimmer,
                                    width: 112,
                                    height: 16,
                                  ),
                                  const SizedBox(height: 10),
                                  _ProfilePlaceholder(
                                    animation: _shimmer,
                                    width: 148,
                                    height: 12,
                                  ),
                                ]
                              : [
                                  Text(
                                    customer == null
                                        ? 'profile_title'.tr
                                        : isGuestName(customer.name)
                                        ? 'guest_name'.tr
                                        : customer.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: _headingFont,
                                      color: colors.brandBrown,
                                      fontSize: BulkaTypeScale.body,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  if (customer == null &&
                                      widget.profileNeedsRecovery)
                                    TextButton(
                                      onPressed: widget.onRefreshProfile,
                                      child: Text('retry'.tr),
                                    )
                                  else
                                    Text(
                                      customer!.phone,
                                      style: TextStyle(
                                        color: colors.mutedText,
                                        fontSize: BulkaTypeScale.bodySmall,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (customer != null)
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF8F5EE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFF6D3317),
                            size: 20,
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Loyalty Status Progress Card
              _buildLoyaltyProgressCard(),
              if (customer != null)
                WalkingRewardsCard(
                  api: widget.api,
                  onReward: widget.onRefreshProfile,
                ),

              const SizedBox(height: 20),

              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _ProfileMenuItem(
                        icon: Icons.shopping_bag_outlined,
                        tile: true,
                        title: 'menu_orders'.tr,
                        onTap: customer == null ? null : _openOrders,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ProfileMenuItem(
                        icon: Icons.credit_card_rounded,
                        tile: true,
                        title: 'payment_methods_title'.tr,
                        onTap: customer == null
                            ? null
                            : () => _openPage('cards'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _ProfileMenuItem(
                        icon: Icons.card_giftcard_rounded,
                        tile: true,
                        title: 'gift_cards_title'.tr,
                        onTap: customer == null
                            ? null
                            : () => _openPage('gifts'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ProfileMenuItem.custom(
                        leading: BulkaNavIcon(
                          kind: BulkaNavIconKind.family,
                          color: context.bulkaColors.brandBrown,
                        ),
                        tile: true,
                        title: _familyText('title'),
                        onTap: customer == null
                            ? null
                            : () => _openPage('family'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 13),
              Material(
                color: const Color(0xfffffdfa),
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _ProfileMenuItem(
                      icon: Icons.support_agent_outlined,
                      title: 'support_title'.tr,
                      onTap: () => unawaited(openBulkaSupportWhatsApp(context)),
                    ),
                    const Divider(
                      height: 1,
                      indent: 64,
                      endIndent: 16,
                      color: Color(0xfff0e8dd),
                    ),
                    _ProfileMenuItem(
                      icon: Icons.person_add_alt_1_rounded,
                      title: 'rewards_invite_friend'.tr,
                      onTap: customer == null
                          ? null
                          : () => _openPage('invite'),
                    ),
                    const Divider(
                      height: 1,
                      indent: 64,
                      endIndent: 16,
                      color: Color(0xfff0e8dd),
                    ),
                    _ProfileMenuItem(
                      icon: Icons.description_outlined,
                      title: 'legal_documents_title'.tr,
                      onTap: () => _openPage('documents'),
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

  Widget _buildLoyaltyProgressCard() => LoyaltyTierCard(
    tier: widget.customer?.tier,
    cashbackPercent: widget.customer?.cashbackPercent ?? 0,
    bonusBalance: widget.customer?.balance,
    personalAccountBalance: _personalAccountBalance,
    loadingAnimation: _shimmer,
    balanceUnavailable: _balanceUnavailable,
    onPersonalAccountTap: widget.customer == null ? null : _openPersonalAccount,
    onLearnMoreTap: () =>
        unawaited(widget.onOpenFaq?.call() ?? _openPage('cashback')),
  );
}

class _ProfileMenuItem extends StatelessWidget {
  const _ProfileMenuItem({
    required this.icon,
    this.tile = false,
    required this.title,
    required this.onTap,
  }) : leading = null;

  const _ProfileMenuItem.custom({
    required Widget this.leading,
    this.tile = false,
    required this.title,
    required this.onTap,
  }) : icon = null;

  final IconData? icon;
  final Widget? leading;
  final String title;
  final VoidCallback? onTap;

  final bool tile;
  @override
  Widget build(BuildContext context) {
    const brown = Color(0xff562812);
    final badge = Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xfffff1ce),
        borderRadius: BorderRadius.circular(13),
      ),
      child: SizedBox.square(
        dimension: 21,
        child: leading ?? Icon(icon, color: brown, size: 21),
      ),
    );
    final label = Text(
      title,
      style: TextStyle(
        color: brown,
        fontSize: tile ? 14 : 15,
        fontWeight: tile ? FontWeight.w600 : FontWeight.w500,
        height: 1.25,
      ),
    );
    final arrow = Icon(
      Icons.chevron_right_rounded,
      color: tile ? brown : const Color(0xffae8b73),
      size: 19,
    );
    return Material(
      color: tile ? const Color(0xfffffdfa) : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        highlightColor: tile ? const Color(0x99ffce49) : null,
        splashFactory: tile ? NoSplash.splashFactory : null,
        hoverColor: tile ? const Color(0x22ffce49) : null,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tile ? 100 : 60),
          child: Padding(
            padding: tile
                ? const EdgeInsets.all(14)
                : const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            child: tile
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [badge, arrow],
                      ),
                      const SizedBox(height: 10),
                      label,
                    ],
                  )
                : Row(
                    children: [
                      badge,
                      const SizedBox(width: 13),
                      Expanded(child: label),
                      arrow,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _LogoutSplitButton extends StatelessWidget {
  const _LogoutSplitButton({required this.onLogout});

  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return IconButton(
      onPressed: onLogout,
      tooltip: 'logout_confirm_yes'.tr,
      icon: Icon(Icons.logout_rounded, color: colors.brandBrown, size: 26),
    );
  }
}

class _EntranceVectorIcon extends StatelessWidget {
  final double size;
  const _EntranceVectorIcon({this.size = 26});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _EntranceVectorPainter(),
    );
  }
}

class _EntranceVectorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint p = Paint()
      ..color = const Color(0xFF6D3317)
      ..style = PaintingStyle.fill;

    final double w = size.width;
    final double h = size.height;

    final Path door = Path()
      ..moveTo(w * 0.55, h * 0.1)
      ..lineTo(w * 0.88, h * 0.1)
      ..lineTo(w * 0.88, h * 0.9)
      ..lineTo(w * 0.55, h * 0.9)
      ..lineTo(w * 0.55, h * 0.78)
      ..lineTo(w * 0.78, h * 0.78)
      ..lineTo(w * 0.78, h * 0.22)
      ..lineTo(w * 0.55, h * 0.22)
      ..close();

    final Path arrow = Path()
      ..moveTo(w * 0.12, h * 0.43)
      ..lineTo(w * 0.52, h * 0.43)
      ..lineTo(w * 0.52, h * 0.28)
      ..lineTo(w * 0.74, h * 0.50)
      ..lineTo(w * 0.52, h * 0.72)
      ..lineTo(w * 0.52, h * 0.57)
      ..lineTo(w * 0.12, h * 0.57)
      ..close();

    canvas.drawPath(door, p);
    canvas.drawPath(arrow, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LogoutConfirmationSheet extends StatelessWidget {
  const _LogoutConfirmationSheet();

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    final buttonStyle = FilledButton.styleFrom(
      foregroundColor: colors.brandBrown,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      textStyle: const TextStyle(
        fontFamily: _headingFont,
        fontWeight: FontWeight.w600,
        fontSize: BulkaTypeScale.body,
      ),
    );
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.brandBrown,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(24, 22, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'logout_confirm_title'.tr,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFFFF6E3),
                        fontFamily: _headingFont,
                        fontSize: 24,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 34),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              style: buttonStyle.copyWith(
                                backgroundColor: WidgetStatePropertyAll(
                                  scheme.surface,
                                ),
                              ),
                              onPressed: () => Navigator.of(context).pop(false),
                              child: Text('logout_confirm_no'.tr),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FilledButton(
                              style: buttonStyle.copyWith(
                                backgroundColor: WidgetStatePropertyAll(
                                  colors.brandGold,
                                ),
                              ),
                              onPressed: () => Navigator.of(context).pop(true),
                              child: Text('logout_confirm_agree'.tr),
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
        ],
      ),
    );
  }
}

Map<String, String> get _sectionTitles => {
  'settings': _st('Настройки', 'Баптаулар'),
  'account': _accountText('title'),
  'personal': _st('Личные данные', 'Жеке деректер'),
  'cards': 'payment_methods_title'.tr,
  'gifts': 'gift_cards_title'.tr,
  'family': _familyText('title'),
  'invite': 'rewards_invite_friend'.tr,
  'documents': 'legal_documents_title'.tr,
  'cashback': _st('Кешбэк Bulka', 'Bulka кешбэгі'),
};

Widget _linkedPageFrame(BuildContext context,String key,{required VoidCallback onBack}){
 const loader=Center(child:BulkaLoading());
 if(key=='invite')return Scaffold(backgroundColor:_inviteMilk,body:SafeArea(top:false,child:Column(children:[_InviteHeader(back:onBack),const Expanded(child:loader)])));
 if(key=='personal')return Scaffold(backgroundColor:const Color(0xfffffdfa),body:Column(children:[
 Stack(children:[const Positioned.fill(child:_AccountPattern()),SafeArea(bottom:false,child:Column(children:[_personalHeader(context,onBack),const SizedBox(height:130)]))]),const Expanded(child:loader)]));
 final (color,bar)=switch(key){
 'family'=>(_FamilyScreenState._overviewBackground,_familyBar(context,back:onBack)),
 'documents'=>(Theme.of(context).scaffoldBackgroundColor,_documentsBar(context,back:onBack)),
 'cards'=>(const Color(0xfffffaf3),_cardsBar(context,back:onBack)),
 'account'=>(const Color(0xfffff9f1),_accountBar(context,back:onBack)),
 'cashback'=>(context.bulkaColors.surfaceCream,_cashbackBar(context,back:onBack)),
 'orders'=>(context.bulkaColors.surfaceCream,_ordersBar(context,back:onBack)),
 _=>throw ArgumentError.value(key),
 };
 return Scaffold(backgroundColor:color,appBar:bar,body:loader);
}
