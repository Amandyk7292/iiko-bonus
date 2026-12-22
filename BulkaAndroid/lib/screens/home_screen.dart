part of '../main.dart';

Iterable<PromoStory> storyViewerEligibleStories(Iterable<PromoStory> stories) =>
    stories.where((story) => story.placement.trim().toLowerCase() != 'banner');

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.api,
    required this.customer,
    required this.transactions,
    required this.onHistoryTap,
    required this.onProfileTap,
    required this.onRequireAuth,
    required this.onOpenCatalog,
    this.hasStaffSession = false,
    this.restoringProfile = false,
    this.onOpenNotificationTab,
    this.onOfferProduct,
    this.onOpenOrders,
    this.onRefreshProfile,
    this.activeOrder,
    super.key,
  });

  final BulkaApiClient api;
  final Customer? customer;
  final bool hasStaffSession;
  final bool restoringProfile;
  final List<BonusTransaction> transactions;
  final VoidCallback onHistoryTap;
  final VoidCallback onProfileTap;
  final Future<bool> Function() onRequireAuth;
  final Future<void> Function(String orderType) onOpenCatalog;
  final ValueChanged<int>? onOpenNotificationTab;
  final ValueChanged<String>? onOfferProduct;
  final Future<void> Function(String? orderId)? onOpenOrders;
  final Future<void> Function()? onRefreshProfile;
  final CustomerOrder? activeOrder;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _cardExpanded = ValueNotifier(false);
  List<PromoStory> _stories = const [];
  Set<String> _viewedStoryGroups = const {};
  late final _LiveRefresh _live;
  bool _feedVisible = true;
  bool _offerChecked = false;
  bool _feedLoading = false;
  bool _initialLoading = true;
  bool _storiesLoadFailed = false;
  final _navigationGate = _AsyncActionGate();

  @override
  void initState() {
    super.initState();
    _live = _LiveRefresh(
      widget.api,
      {'content'},
      _loadFeed,
      busy: () => _feedLoading,
      active: () => mounted && _feedVisible,
    );
    unawaited(_initializeFeed());
    unawaited(_loadViewedStoryGroups());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    if (visible && !_feedVisible) _live.request(immediate: true);
    _feedVisible = visible;
    if (!visible) _offerChecked = false;
    if (visible && !_launchPresented && !_offerChecked) {
      _offerChecked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) { if(mounted) unawaited(_checkLaunchOffer()); });
    }
  }

  @override
  void dispose() {
    _cardExpanded.dispose();
    _live.dispose();
    super.dispose();
  }

  void _updateHomeState(VoidCallback update) => setState(update);

  Future<void> _openBakeryLocations(String orderType) async {
    final pageContext = context;
    await _navigationGate.run(() async {
      if (widget.customer == null && !widget.hasStaffSession) {
        final authenticated = await widget.onRequireAuth();
        if (!pageContext.mounted || !authenticated) return;
      }
      final prefs = await SharedPreferences.getInstance();
      if (!pageContext.mounted) return;
      final currentType = prefs.getString('selected_order_type')?.trim() ?? '';
      final cart = pageContext.read<CartProvider>();
      if (currentType.isNotEmpty &&
          currentType != orderType &&
          cart.items.isNotEmpty) {
        final proceed = await showDialog<bool>(
          context: pageContext,
          builder: (dialogContext) => BulkaActionDialog(
            title: Text('cart_change_mode_title'.tr),
            content: Text('cart_change_mode_body'.tr),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text('cancel_btn'.tr),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text('cart_change_mode_action'.tr),
              ),
            ],
          ),
        );
        if (!pageContext.mounted || proceed != true) return;
      }
      if (orderType == 'delivery') {
        final address = await Navigator.of(pageContext).push<DeliveryAddress>(
          MaterialPageRoute(
            builder: (_) => AddressSelectionScreen(api: widget.api),
          ),
        );
        if (!mounted || address == null) return;
        await prefs.setString('selected_order_type', orderType);
        if (!mounted) return;
        await widget.onOpenCatalog(orderType);
        return;
      }
      final location = await Navigator.of(pageContext).push<String>(
        MaterialPageRoute(
          builder: (_) =>
              LocationsScreen(orderType: orderType, api: widget.api),
        ),
      );
      if (!mounted || location == null || location.trim().isEmpty) return;
      await prefs.setString('selected_bakery_location', location);
      await prefs.setString('selected_order_type', orderType);
      if (!mounted) return;
      await widget.onOpenCatalog(orderType);
    });
  }

  Future<void> _openMyAddresses() async {
    await _navigationGate.run(() async {
      await Navigator.of(context).push<DeliveryAddress>(
        MaterialPageRoute(
          builder: (_) => AddressSelectionScreen(api: widget.api),
        ),
      );
    });
  }

  Future<void> _openHomeBanner(String actionUrl) async {
    final uri = Uri.tryParse(actionUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    var opened = false;
    try {
      opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: kIsWeb ? '_blank' : null,
      );
    } catch (_) {
      // Some browsers or devices cannot launch an external handler.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text('error_open_link'.tr)));
    }
  }

  Future<void> _openNotifications() async {
    await _navigationGate.run(() async {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => NotificationsScreen(
            transactions: widget.transactions,
            phone: widget.customer?.phone,
            api: widget.api,
            onRequireAuth: widget.onRequireAuth,
            onOpenTab: widget.onOpenNotificationTab,
            onRefreshProfile: widget.onRefreshProfile,
            onOpenOrders: widget.onOpenOrders,
          ),
        ),
      );
    });
  }

  Future<void> _openQr() async {
    await _navigationGate.run(() async {
      final customer = widget.customer;
      if (customer == null) {
        await widget.onRequireAuth();
        return;
      }
      BulkaMotion.lightImpact();
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea:true,
        isScrollControlled:true,
        backgroundColor: Colors.transparent,
        barrierColor: _cocoa.withValues(alpha:.18),
        sheetAnimationStyle: BulkaMotion.sheetStyle(context),
        builder: (_) => QrDialog(
          transactions: widget.transactions,
          api: widget.api,
          customer: customer,
          heroTag: 'qr-${customer.phone}',
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final customer = widget.customer;
    final now = DateTime.now();
    final visible = _stories.where((story) {
      if (story.placement != 'banner') return story.enabled;
      final start = DateTime.tryParse(story.startsAt ?? '');
      final end = DateTime.tryParse(story.endsAt ?? '');
      return story.enabled &&
          (start == null || !now.isBefore(start)) &&
          (end == null || now.isBefore(end));
    }).toList();
    final storyGroups = _groupStories(
      visible.where((s) => s.placement != 'banner').toList(),
    );
    final banners = visible.where((s) => s.placement == 'banner').toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    return Scaffold(
      backgroundColor: _storefrontBackground,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bottom = MediaQuery.sizeOf(context).width >= 900
                ? BulkaLayout.safeBottomInset(context) + 12
                : BulkaLayout.bottomNavigationExtent(context) + 7;
            final loadingCard = customer == null && widget.restoringProfile && !widget.hasStaffSession;
            final feed = BulkaRefresh(
              onRefresh: _loadFeed,
              child: SingleChildScrollView(
                key: const PageStorageKey('home-scroll'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: customer == null && !loadingCard ? BulkaLayout.bottomNavContentInset(context) : bottom + 142,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                        child: SizedBox(
                          key: const ValueKey('home-header'),

                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: _HomeGreeting(
                                  customer: customer,
                                  onTap: widget.onProfileTap,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Row(
                                children: [
                                  _IconCircleButton(
                                    tooltip: 'my_addresses'.tr,
                                    icon: Icons.location_on_outlined,
                                    onTap: _openMyAddresses,
                                  ),
                                  const SizedBox(width: 4),
                                  _IconCircleButton(
                                    tooltip: 'notifications_tooltip'.tr,
                                    icon: Icons.notifications_none_rounded,
                                    onTap: _openNotifications,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (widget.activeOrder != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: _HomeActiveOrderCard(
                            order: widget.activeOrder!,
                            onTap: () => widget.onOpenOrders?.call(
                              widget.activeOrder!.id,
                            ),
                          ),
                        ),
                      if (_initialLoading ||
                          storyGroups.isNotEmpty ||
                          (_storiesLoadFailed && _stories.isEmpty)) ...[
                        if (_initialLoading)
                          const PromoBannerShimmer()
                        else if (storyGroups.isNotEmpty)
                          PromoBannerSlider(
                            groups: storyGroups,
                            onGroupTap: _openStoryGroup,
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _HomeFeedErrorCard(
                              message: 'home_promos_load_error'.tr,
                              onRetry: _loadFeed,
                            ),
                          ),
                        const SizedBox(height: 18),
                      ],
                      if (banners.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: AspectRatio(
                              aspectRatio: 8 / 3,
                              child: HomeBannerRail(
                                key: ValueKey((banners.map((b) => b.id).join('|'),banners.first.bannerEffect,banners.first.bannerSeconds)),
                                effect: banners.first.bannerEffect,
                                seconds: banners.first.bannerSeconds,
                                urls: [for(final banner in banners) banner.localizedContentUrl],
                                items: [
                                  for (final banner in banners)
                                    Semantics(
                                      button: banner.actionUrl != null,
                                      label: banner.localizedTitle,
                                      child: InkWell(
                                        onTap: banner.actionUrl == null ? null : () => _openHomeBanner(banner.actionUrl!),
                                        child: SushiBanner(
                                          carousel: banners.length > 1,
                                          url: banner.localizedContentUrl,
                                          fallback: Image.network(
                                            banner.localizedContentUrl,
                                            fit: BoxFit.cover,
                                            errorBuilder: (context,error,stackTrace) => const SizedBox.shrink(),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: OrderMotionPair(
                          child: _OrderTypeSection(
                            onDeliveryTap: () => _openBakeryLocations('delivery'),
                            onPickupTap: () => _openBakeryLocations('pickup'),
                          ),
                        ),
                      ),
                      if (!widget.hasStaffSession)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: Row(children:[Expanded(child: _LentaEntryCard(play:true,onTap:()=>_navigationGate.run(()async{if(!widget.api.isAuthenticated && !await widget.onRequireAuth())return;if(!mounted)return;await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>_GameEntry(builder: (show) => PlayView(send:widget.api.play, entering: show, language: AppLang.current))));}))), const SizedBox(width:10), Expanded(child: _LentaEntryCard(
                          onTap: () => _navigationGate.run(() async {
                            if (widget.customer == null && !await widget.onRequireAuth()) return;
                            if (!mounted) return;
                            await Navigator.of(context).push<void>(
                              MaterialPageRoute(builder: (_) => _LentaScreen(widget.api, widget.customer)),
                            );
                            if (mounted) await widget.onRefreshProfile?.call();
                          }),
                          ))]),
                        ),
                      if (customer != null && customer.tier == null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16,24,16,0),
                          child: _PurchaseStamps(widget.transactions),
                        ),
                    ],
                  ),
                ),
              ),
            );
            if (customer == null && !loadingCard) return feed;
            return Stack(
              fit: StackFit.expand,
              children: [
                NotificationListener<ScrollStartNotification>(
                  onNotification: (event) {
                    if (event.depth == 0) _cardExpanded.value = false;
                    return false;
                  },
                  child: feed,
                ),
                Positioned(
                  bottom: bottom, left: 12, right: 12,
                  child: customer == null
                      ? const Center(child: _QrLoadingChip(key: ValueKey('qr-chip-loading')))
                      : _PinnedLoyaltyCard(
                    api: widget.api,
                    customer: customer,
                    expanded: _cardExpanded,
                    open: _openQr,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<StoryGroup> _groupStories(List<PromoStory> stories) {
    if (stories.isEmpty) {
      return const [];
    }

    final byGroup = <String, List<PromoStory>>{};
    for (final story in stories) {
      byGroup.putIfAbsent(story.groupId, () => []).add(story);
    }
    final groups =
        byGroup.entries.map((entry) {
            final items = [...entry.value]
              ..sort((a, b) {
                final byOrder = a.sortOrder.compareTo(b.sortOrder);
                if (byOrder != 0) return byOrder;
                return a.id.compareTo(b.id);
              });
            final first = items.first;
            return StoryGroup(
              id: entry.key,
              title: first.localizedGroupTitle.isNotEmpty
                  ? first.localizedGroupTitle
                  : first.localizedTitle,
              subtitle: first.localizedDescription?.isNotEmpty == true
                  ? first.localizedDescription
                  : first.localizedTitle,
              coverUrl: first.localizedGroupCoverUrl.isNotEmpty
                  ? first.localizedGroupCoverUrl
                  : first.localizedImageUrl,
              stories: items,
              viewed: _viewedStoryGroups.contains(entry.key),
            );
          }).toList()
          ..sort((a, b) => a.stories.first.id.compareTo(b.stories.first.id));
    return groups;
  }

  Future<void> _openStoryGroup(StoryGroup group) async {
    await _navigationGate.run(() async {
      final sequence = _groupStories(
        storyViewerEligibleStories(_stories).toList(growable: false),
      ).expand((item) => item.stories).toList(growable: false);
      if (sequence.isEmpty) return;
      final matchedIndex = sequence.indexWhere(
        (story) => story.id == group.stories.first.id,
      );
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => StoryViewer(
            stories: sequence,
            initialIndex: matchedIndex < 0 ? 0 : matchedIndex,
            heroTag: 'promo-${group.id}',
          ),
        ),
      );
      await _markStoryGroupViewed(group.id);
    });
  }

  Future<void> _markStoryGroupViewed(String groupId) async {
    if (_viewedStoryGroups.contains(groupId)) return;
    final next = {..._viewedStoryGroups, groupId};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('viewed_story_groups', next.toList());
    if (!mounted) return;
    setState(() => _viewedStoryGroups = next);
  }
}

class _HomeActiveOrderCard extends StatelessWidget {
  const _HomeActiveOrderCard({required this.order, required this.onTap});
  final CustomerOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (order.usesDelivery && !order.hasDeliveryResolutionInProgress) {
      return _DeliveryBanner(order: order, onTap: onTap);
    }
    final colors = context.bulkaColors;
    final eta = order.hasDeliveryResolutionInProgress
        ? ''
        : order.etaMinAt != null && order.etaMaxAt != null
        ? '${formatUiTime(context, order.etaMinAt!.toLocal())}–${formatUiTime(context, order.etaMaxAt!.toLocal())}'
        : order.promisedReadyAt != null
        ? formatUiTime(context, order.promisedReadyAt!.toLocal())
        : '';
    final status = customerOrderStatusLabel(order);
    return Semantics(
      button: true,
      label: 'home_active_order_semantics'.trArgs({
        'number': order.number,
        'status': status,
      }),
      child: Material(
        color: colors.brandBrown,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          key: const ValueKey('home-active-order'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: colors.brandGold,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'home_active_order'.trArgs({'number': order.number}),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        eta.isEmpty ? status : '$status · $eta',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFFE7B2),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeFeedErrorCard extends StatelessWidget {
  const _HomeFeedErrorCard({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return Semantics(
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          color: colors.surfaceCream,
          borderRadius: BorderRadius.circular(BulkaRadii.control),
          border: Border.all(
            color: colors.cardBorder,
            width: BulkaStrokes.hairline,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, color: colors.mutedText, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: colors.mutedText,
                  fontSize: BulkaTypeScale.bodySmall,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => unawaited(onRetry()),
              child: Text('retry_btn'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: context.bulkaColors.brandBrown,
        fontFamily: _headingFont,
        fontSize: BulkaTypeScale.title,
        height: 1.15,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

String homeGreetingKey(int hour) => hour >= 5 && hour < 12
    ? 'home_good_morning'
    : hour >= 12 && hour < 18
    ? 'home_good_afternoon'
    : 'home_good_evening';

class _HomeGreeting extends StatelessWidget {
  const _HomeGreeting({required this.customer, required this.onTap});
  final Customer? customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = customer;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            CustomerAvatar(
              avatarKey: current?.avatarKey,
              avatarUrl: current?.avatarUrl,
              size: 48,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    homeGreetingKey(DateTime.now().hour).tr,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.1,
                      color: context.bulkaColors.mutedText,
                    ),
                  ),
                  if (current != null && current.name.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      current.name.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: _headingFont,
                        fontSize: 16,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (current != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${formatMoney(current.balance)} ${'cart_points'.tr}',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconCircleButton extends StatelessWidget {
  const _IconCircleButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BulkaPressScale(
      pressedScale: 0.92,
      pressedOpacity: 0.82,
      child: IconButton(
        onPressed: () {
          BulkaMotion.lightImpact();
          onTap();
        },
        tooltip: tooltip,
        style: IconButton.styleFrom(
          foregroundColor: context.bulkaColors.brandBrown,
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        icon: Icon(icon, size: 28),
      ),
    );
  }
}

class _OrderTypeSection extends StatelessWidget {
  const _OrderTypeSection({
    required this.onDeliveryTap,
    required this.onPickupTap,
  });

  final VoidCallback onDeliveryTap;
  final VoidCallback onPickupTap;

  @override
  Widget build(BuildContext context) {
    final pickup = _OrderTypeCard(
      title: 'order_pickup'.tr,
      illustration: _OrderIllustrationKind.pickup,
      onTap: onPickupTap,
    );
    final delivery = _OrderTypeCard(
      title: 'order_delivery'.tr,
      illustration: _OrderIllustrationKind.delivery,
      onTap: onDeliveryTap,
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [pickup, const SizedBox(height: 12), delivery],
      );
    }
    return Row(
      children: [
        Expanded(child: pickup),
        const SizedBox(width: 12),
        Expanded(child: delivery),
      ],
    );
  }
}

class _OrderTypeCard extends StatelessWidget {
  const _OrderTypeCard({
    required this.title,
    required this.illustration,
    this.onTap,
  });

  final String title;
  final _OrderIllustrationKind illustration;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cardHeight =
        200.0 + max(0.0, MediaQuery.textScalerOf(context).scale(80) - 80);
    return BulkaPressScale(
      enabled: onTap != null,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(BulkaRadii.card),
          boxShadow: BulkaShadows.raisedCard,
        ),
        key: ValueKey('order-card-${illustration.name}'),
        height: cardHeight,
        child: Material(
          key: ValueKey('order-card-clip-${illustration.name}'),
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(BulkaRadii.card),
          clipBehavior: defaultTargetPlatform == TargetPlatform.iOS
              ? Clip.antiAliasWithSaveLayer
              : Clip.antiAlias,
          child: InkWell(
            onTap: onTap == null
                ? null
                : () {
                    BulkaMotion.lightImpact();
                    onTap!();
                  },
            borderRadius: BorderRadius.circular(BulkaRadii.card),
            child: Ink(
              key: ValueKey('order-card-background-${illustration.name}'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(BulkaRadii.card),
                color: _bulkaYellow,
                image: const DecorationImage(
                  image: AssetImage('assets/brand/order_background.png'),
                  fit: BoxFit.cover,
                ),
              ),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(BulkaRadii.card),
                ),
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned(
                      left: 28,
                      top: 40,
                      right: 5,
                      bottom: 8,
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: SizedBox.square(
                          key: ValueKey(
                            'order-illustration-${illustration.name}',
                          ),
                          dimension: 150,
                          child: OrderFigure(
                            pickup: illustration == _OrderIllustrationKind.pickup,
                            fallback: illustration == _OrderIllustrationKind.pickup ? const BeretPickup() : _DeferredOrderIllustration(
                              assetPath: illustration.assetPath,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      top: 12,
                      right: 10,
                      child: _OrderCardTitle(title: title),
                    ),
                    Positioned(
                      left: 12,
                      bottom: 10,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF6D3317),
                          size: 20,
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
    );
  }
}

enum _OrderIllustrationKind {
  pickup('assets/order/pickup-customer.webp'),
  delivery('assets/order/delivery-courier.webp');

  const _OrderIllustrationKind(this.assetPath);

  final String assetPath;
}

class _DeferredOrderIllustration extends StatefulWidget {
  const _DeferredOrderIllustration({
    required this.assetPath,
    required this.fit,
  });

  final String assetPath;
  final BoxFit fit;

  @override
  State<_DeferredOrderIllustration> createState() =>
      _DeferredOrderIllustrationState();
}

class _DeferredOrderIllustrationState
    extends State<_DeferredOrderIllustration> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _ready ? 1 : 0,
      duration: BulkaMotion.duration(context, BulkaMotion.fast),
      curve: BulkaMotion.standardCurve,
      child: _ready
          ? LayoutBuilder(
              builder: (context, constraints) => Image.asset(
                widget.assetPath,
                fit: widget.fit,
                cacheWidth: kIsWeb
                    ? null
                    : _imagePixelBucket(
                        constraints.maxWidth *
                            networkImageDevicePixelRatio(
                              MediaQuery.devicePixelRatioOf(context),
                              isWeb: false,
                            ),
                      ),
                filterQuality: FilterQuality.high,
              ),
            )
          : const SizedBox.expand(),
    );
  }
}

class _OrderCardTitle extends StatelessWidget {
  const _OrderCardTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: Color(0xFF6D3317),
      fontFamily: _descriptionFont,
      fontSize: 17,
      height: 1.15,
      fontWeight: FontWeight.w600,
    );
    return Text(title, style: style);
  }
}
class _LentaEntryCard extends StatelessWidget {
  const _LentaEntryCard({required this.onTap,this.play=false});
  final bool play;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: ValueKey(play?'home-play-card':'home-lenta-card'),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Material(
        color: Colors.white,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 106),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      image: _lentaPrint,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xffffe59c), Color(0xffffbc19)],
                      ),
                    ),
                  ),
                ),
SizedBox(height:106,child:Row(children:[
const SizedBox(width:12),
Expanded(child:FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,child:Text(
play?_st('Bulka\nИгры','Bulka\nОйындар'):'Bulka\nLenta',
style: const TextStyle(fontSize:21,height:1.13,fontWeight:FontWeight.w700,letterSpacing:-.6,color:_bulkaBrown)))),
Expanded(child:Align(alignment:play?Alignment.center:Alignment.bottomRight,child:play?const _HomeBaker():const FittedBox(fit:BoxFit.contain,child:SizedBox(width:123,height:102,child:_FloatingLentaArt()))))
])),
],),),),),),);
}

class _LentaFeedArt extends CustomPainter {
  const _LentaFeedArt();
  @override
  void paint(Canvas c, Size size) {
    void box(
      double x,
      double y,
      double w,
      double h,
      double radius,
      List<Color> colors,
    ) {
      final rect = Rect.fromLTWH(x, y, w, h);
      c.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ).createShader(rect),
      );
    }

    void solid(double x, double y, double w, double h, double r, int color) =>
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          Paint()..color = Color(color),
        );
    c.save();
    c.translate(26, 8);
    c.rotate(.105);
    box(49, 25, 46, 90, 11, const [
      Color(0xff44ef99),
      Color(0xff028a6d),
      Color(0xff154585),
    ]);
    box(73, 26, 21, 86, 10, const [
      Color(0xff57fad7),
      Color(0xff017880),
      Color(0xff152b87),
    ]);
    box(4, 1, 71, 120, 10, const [Color(0xff55db93), Color(0xff016952)]);
    box(0, 0, 72, 120, 9, const [
      Color(0xff64ffc7),
      Color(0xff05d68b),
      Color(0xff009f60),
      Color(0xff03bc77),
    ]);
    for (int i = 0; i < 3; i++) {
      final y = 7.0 + 35 * i;
      solid(4, y + 1, 63, 31, 4, 0x55001c31);
      box(4, y, 63, 30, 4, const [
        Colors.white,
        Color(0xffe7e3ea),
        Color(0xffcdd2d8),
      ]);
      solid(16, y + 5, 45, 2.2, 1, 0xff928e96);
      solid(16, y + 9, 38, 1.9, 1, 0xffb5b1bb);
      solid(16, y + 13, 31, 1.9, 1, 0xffb5b1bb);
      solid(41, y + 21, 22, 5, 2, 0xff08b980);
      c.drawPath(
        Path()
          ..moveTo(8, y + 4)
          ..relativeLineTo(6, 0)
          ..relativeLineTo(0, 8)
          ..relativeLineTo(-3, -3)
          ..relativeLineTo(-3, 3)
          ..close(),
        Paint()..color = Color(i == 0 ? 0xff82bc27 : 0xffc8c5cb),
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_LentaFeedArt old) => false;
}

class _FloatingLentaArt extends StatefulWidget {
  const _FloatingLentaArt();
  @override
  State<_FloatingLentaArt> createState() => _FloatingLentaArtState();
}

class _FloatingLentaArtState extends State<_FloatingLentaArt>
    with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  ScrollableState? viewport;
  ScrollPosition? scroll;
  bool pending = false, enabled = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    scroll?.removeListener(schedule);
    scroll?.isScrollingNotifier.removeListener(schedule);
    enabled = TickerMode.of(context) && !BulkaMotion.reduced(context);
    viewport = Scrollable.maybeOf(context);
    scroll = viewport?.position;
    if (enabled) {
      scroll?.addListener(schedule);
      scroll?.isScrollingNotifier.addListener(schedule);
      schedule();
    } else {
      clock.stop();
    }
  }

  void schedule() {
    if (pending) return;
    WidgetsBinding.instance.ensureVisualUpdate();
    pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      pending = false;
      if (!mounted || !enabled) return;
      final art = context.findRenderObject() as RenderBox?;
      final view = viewport?.context.findRenderObject();
      if (art == null || !art.attached || !art.hasSize) return;
      // Start just before the reactions enter a moving viewport.
      final margin = scroll?.isScrollingNotifier.value == true ? 48.0 : 0.0;
      final visible =
          view is! RenderBox ||
          (art.localToGlobal(Offset.zero, ancestor: view) & art.size).overlaps(
            (Offset.zero & view.size).inflate(margin),
          );
      if (visible && !clock.isAnimating) {
        clock.repeat();
      }
      if (!visible && clock.isAnimating) {
        clock.stop();
      }
    });
  }

  @override
  void dispose() {
    scroll?.removeListener(schedule);
    scroll?.isScrollingNotifier.removeListener(schedule);
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (enabled) schedule();
    return Stack(
      children: [
        const CustomPaint(size: Size(123, 102), painter: _LentaFeedArt()),
        RepaintBoundary(
          key: const ValueKey('lenta-floating-reactions'),
          child: CustomPaint(
            size: const Size(123, 102),
            painter: _FloatingReactions(enabled ? clock : null),
          ),
        ),
      ],
    );
  }
}

class _FloatingReactions extends CustomPainter {
  final Animation<double>? phase;
  _FloatingReactions(this.phase) : super(repaint: phase);
  @override
  void paint(Canvas c, Size size) {
    final t = phase?.value ?? 0.0;
    final a = 2 * pi * t;
    void floatAt(double x, double y, int i) {
      c.save();
      if (phase == null) return;
      final q = a + i * 2.1;
      c.translate(x + 7 * sin(q), y + 8 * sin(2 * q));
      c.rotate(pi / 18 * cos(q));
      c.translate(-x, -y);
    }

    void gloss(Path path, List<Color> colors) {
      final bounds = path.getBounds();
      c.drawShadow(path, const Color(0x99572924), 4, false);
      c.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.46, -.55),
            radius: .91,
            colors: colors,
          ).createShader(bounds),
      );
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xbaffffff), Color(0x00ffffff), Color(0x83ffffff)],
          ).createShader(bounds),
      );
    }

    floatAt(22, 73, 0);
    gloss(
      Path()
        ..moveTo(12, 92)
        ..lineTo(12, 85)
        ..cubicTo(-2, 73, 10, 55, 23, 58)
        ..cubicTo(43, 61, 42, 88, 23, 88)
        ..lineTo(18, 87)
        ..close(),
      const [
        Color(0xffafeaff),
        Color(0xff45baff),
        Color(0xff1678dd),
        Color(0xff86d6ff),
      ],
    );
    for (int i = 0; i < 3; i++) {
      final u = (t - .09 * i + 1) % 1;
      final pulse = phase == null || u >= .28
          ? 0.0
          : pow(sin(pi * u / .28), 2).toDouble();
      c.drawCircle(
        Offset(15.0 + 7 * i, 73 - 2 * pulse),
        2.1 + .5 * pulse,
        Paint()..color = Colors.white,
      );
    }
    c.restore();
    floatAt(27, 33, 1);
    final flick = sin(5 * a) + .4 * sin(9 * a);
    gloss(
      Path()
        ..moveTo(25, 44)
        ..cubicTo(11, 41, 23, 28, 24 + 2 * flick, 20 - 2 * flick)
        ..quadraticBezierTo(24, 27, 30, 31)
        ..lineTo(32, 26 + flick)
        ..cubicTo(43, 39, 34, 47, 25, 44)
        ..close(),
      const [
        Color(0xffffdb58),
        Color(0xffff6815),
        Color(0xffed1400),
        Color(0xffff8347),
      ],
    );
    c.restore();
    floatAt(90, 66, 2);
    gloss(
      Path()
        ..moveTo(78, 88)
        ..cubicTo(76, 78, 58, 56, 72, 47)
        ..cubicTo(81, 41, 91, 45, 93, 57)
        ..cubicTo(111, 48, 122, 68, 109, 78)
        ..quadraticBezierTo(101, 84, 78, 88)
        ..close(),
      const [
        Color(0xffffb6ce),
        Color(0xffff598c),
        Color(0xfff5265b),
        Color(0xffed1948),
        Color(0xffff97ba),
      ],
    );
    c.drawArc(
      const Rect.fromLTWH(69, 47, 19, 20),
      3.5,
      1.25,
      false,
      Paint()
        ..color = const Color(0x80ffffff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_FloatingReactions old) => phase != old.phase;
}

class _HomeBaker extends StatefulWidget {
  const _HomeBaker();
  @override
  State<_HomeBaker> createState() => _HomeBakerState();
}

class _HomeBakerState extends State<_HomeBaker>
    with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4800),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      clock.stop();
      clock.value = 2.2 / 4.8;
    } else if (!clock.isAnimating) {
      clock.repeat();
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AspectRatio(
      aspectRatio: 1,
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, child) {
          final t = clock.value;
          final jump = pow(max(0.0, sin(4 * pi * t)), 2).toDouble();
          final heart = ((t - .48) * 3).clamp(0.0, 1.0);
          return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Positioned(bottom: 1, child: Transform.scale(scaleX: 1 - .32 * jump,
              child: Container(width: 46, height: 5, decoration: BoxDecoration(
                color: const Color(0x2461370c), borderRadius: BorderRadius.circular(20))))),
            Positioned.fill(child: Transform.translate(offset: Offset(-2, 2 - 7 * jump),
              child: Transform.rotate(angle: .07 * sin(4 * pi * t), child: _DancingBaker(4*pi*t)))),
            Positioned(right: 6, top: 12 - 19 * heart,
              child: Transform.scale(scale: sin(pi * heart),
                child: const Icon(Icons.favorite_rounded, color: Color(0xffff5065), size: 16))),
          ]);
        },
      ),
    ),
  );
}

// Joint pivots and silhouette masks in the chef artwork's 1254px coordinate space.
const _chefParts = <List<int>>[[791, 604, 767, 544, 795, 690, 838, 660, 918, 492, 1041, 432, 1050, 170, 800, 205, 798, 458], [532, 990, 464, 986, 508, 1000, 614, 1010, 554, 1254, 309, 1254, 335, 1090], [795, 950, 724, 977, 778, 930, 824, 882, 861, 880, 892, 891, 1040, 805, 1070, 1100, 831, 1132], [627, 627, 187, 0, 790, 0, 775, 270, 724, 316, 780, 537, 810, 678, 846, 798, 893, 890, 855, 895, 826, 913, 788, 955, 745, 988, 661, 1030, 590, 1026, 521, 1018, 463, 1003, 375, 976, 460, 796, 481, 757, 493, 746, 498, 711, 486, 686, 466, 661, 390, 394, 186, 375], [478, 711, 56, 384, 399, 396, 424, 646, 470, 666, 496, 675, 511, 700, 510, 734, 499, 756, 473, 771, 157, 790]];

class _BakerMask extends CustomClipper<Path> {
  final List<int> part;
  const _BakerMask(this.part);
  @override
  Path getClip(Size size) {
    final scale = size.width / 1254;
    final path = Path()..moveTo(part[2]*scale, part[3]*scale);
    for (int i=4; i<part.length; i+=2) {
      path.lineTo(part[i]*scale, part[i+1]*scale);
    }
    return path..close();
  }
  @override
  bool shouldReclip(_BakerMask old) => part != old.part;
}

class _DancingBaker extends StatelessWidget {
  final double phase;
  const _DancingBaker(this.phase);
  @override
  Widget build(BuildContext context) {
    final stride = sin(phase);
    final angles = [.29*sin(phase*2), -.32*stride, .36*stride, 0.0, .17*sin(phase+.55)];
    return Stack(fit:StackFit.expand,clipBehavior:Clip.none,children:[
      for (var i=0;i<_chefParts.length;i++)
        Transform.rotate(angle:angles[i],
          alignment:Alignment(_chefParts[i][0]/627-1,_chefParts[i][1]/627-1),
          child:ClipPath(clipper:_BakerMask(_chefParts[i]),
            child:Image.asset('assets/brand/welcome-chef.png',fit:BoxFit.fill,excludeFromSemantics:true))),
    ]);
  }
}

class _GameEntry extends StatefulWidget {
  const _GameEntry({required this.builder});
  final Widget Function(bool) builder;
  @override
  State<_GameEntry> createState() => _GameEntryState();
}

class _GameEntryState extends State<_GameEntry> {
  bool entering = true;
  @override
  Widget build(BuildContext context) {
    final show = entering && !MediaQuery.disableAnimationsOf(context);
    return Material(
      color: const Color(0xffffb315),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(ignoring: show, child: widget.builder(show)),
          if (show)
            _BrandEntry(
              game: true,
              onDone: () {
                if (mounted) setState(() => entering = false);
              },
            ),
        ],
      ),
    );
  }
}

