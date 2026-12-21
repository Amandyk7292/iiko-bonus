part of '../main.dart';

String _notificationMonthLabel(DateTime date) {
  const months = {
    'ru': [
      'Январь',
      'Февраль',
      'Март',
      'Апрель',
      'Май',
      'Июнь',
      'Июль',
      'Август',
      'Сентябрь',
      'Октябрь',
      'Ноябрь',
      'Декабрь',
    ],
    'kk': [
      'Қаңтар',
      'Ақпан',
      'Наурыз',
      'Сәуір',
      'Мамыр',
      'Маусым',
      'Шілде',
      'Тамыз',
      'Қыркүйек',
      'Қазан',
      'Қараша',
      'Желтоқсан',
    ],
  };
  final language = months.containsKey(AppLang.current) ? AppLang.current : 'ru';
  final month = months[language]![date.month - 1];
  return date.year == DateTime.now().year ? month : '$month ${date.year}';
}

String _notificationDateTimeLabel(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${two(date.year % 100)} '
      '${two(date.hour)}:${two(date.minute)}';
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    required this.api,
    this.transactions = const [],
    this.phone,
    this.onRequireAuth,
    this.onOpenTab,
    this.onOpenOrders,
    this.onRefreshProfile,
    super.key,
  });

  final BulkaApiClient api;
  final List<BonusTransaction> transactions;
  final String? phone;
  final Future<bool> Function()? onRequireAuth;
  final ValueChanged<int>? onOpenTab;
  final Future<void> Function(String? orderId)? onOpenOrders;
  final Future<void> Function()? onRefreshProfile;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final _LiveRefresh _live;
  late final _LiveRefresh _contactsLive;
  late final ContactCenterRepository _contactsRepository;
  Future<List<AppContactCard>>? _contactsFuture;
  Future<List<AppNotification>>? _notificationsFuture;
  Future<void>? _notificationsRefresh;
  List<AppNotification> _notifications = const [];
  bool _hasLoadedNotifications = false;
  int _selectedTab = 0;

  bool get _isAuthenticated => widget.api.isAuthenticated;

  @override
  void initState() {
    super.initState();
    _contactsRepository = ContactCenterRepository(api: widget.api);
    _contactsLive = _LiveRefresh(
      widget.api,
      {'contacts'},
      _reloadContacts,
      active: () => _selectedTab == 1,
      fallbackInterval: null,
    );
    _live = _LiveRefresh(widget.api, {
      'notification.created',
      'notifications',
      'order.updated',
      'transaction.created',
    }, _reloadNotifications);
    if (_isAuthenticated) {
      _notificationsFuture = _fetchNotifications();
    }
  }

  @override
  void dispose() {
    _live.dispose();
    _contactsLive.dispose();
    super.dispose();
  }

  String? _cursor;
  int _revision = 0;
  int _unread = 0;
  bool _loadingMore = false, _pageError = false;
  Future<List<AppNotification>> _fetchNotifications() async {
    final session = widget.api._sessionRevision;
    final revision = ++_revision;
    _loadingMore = false;
    final page = await widget.api.getNotificationPage();
    if (!mounted || session != widget.api._sessionRevision) return const [];
    if (revision != _revision) return _notifications;
    final rows = {for (final n in page.items) n.id: n};
    // Keep the loaded tail only when the refreshed page overlaps it.
    final overlap = _notifications.lastIndexWhere(
      (n) => rows.containsKey(n.id),
    );
    if (page.cursor != null &&
        overlap >= 0 &&
        overlap < _notifications.length - 1) {
      for (final n in _notifications.skip(overlap + 1)) {
        rows.putIfAbsent(n.id, () => n);
      }
    } else {
      _cursor = page.cursor;
    }
    _notifications = rows.values.toList();
    _unread = page.unread ?? _notifications.where((n) => !n.isRead).length;
    _hasLoadedNotifications = true;
    _pageError = false;
    return _notifications;
  }

  Future<void> _moreNotifications() async {
    final cursor = _cursor;
    if (!mounted ||
        _selectedTab != 0 ||
        _loadingMore ||
        cursor == null ||
        _marking)
      return;
    final session = widget.api._sessionRevision;
    final revision = _revision;
    setState(() {
      _loadingMore = true;
      _pageError = false;
    });
    try {
      final page = await widget.api.getNotificationPage(cursor: cursor);
      if (!mounted ||
          session != widget.api._sessionRevision ||
          revision != _revision)
        return;
      final seen = _notifications.map((n) => n.id).toSet();
      _cursor = page.cursor == cursor || page.items.isEmpty
          ? null
          : page.cursor;
      _showNotifications([
        ..._notifications,
        ...page.items.where((n) => seen.add(n.id)),
      ]);
    } catch (_) {
      if (mounted &&
          session == widget.api._sessionRevision &&
          revision == _revision)
        _pageError = true;
    } finally {
      if (mounted && revision == _revision)
        setState(() => _loadingMore = false);
    }
  }

  void _showNotifications(List<AppNotification> items) {
    _notifications = items;
    setState(() {
      _notificationsFuture = SynchronousFuture(items);
    });
  }

  Future<void> _reloadNotifications() {
    if (!mounted || !_isAuthenticated) return Future<void>.value();
    return _notificationsRefresh ??= _refreshNotifications().whenComplete(
      () => _notificationsRefresh = null,
    );
  }

  Future<void> _refreshNotifications() async {
    final session = widget.api._sessionRevision;
    final future = _fetchNotifications();
    if (!_hasLoadedNotifications) {
      setState(() => _notificationsFuture = future);
    }
    try {
      final items = await future;
      if (mounted && session == widget.api._sessionRevision) {
        _showNotifications(items);
      }
    } catch (_) {
      // Keep the last loaded history while the device is offline.
    }
  }

  Future<void> _reloadContacts() async {
    if (!mounted) return;
    final future = _contactsRepository.load();
    setState(() {
      _contactsFuture = future;
    });
    try {
      await future;
    } catch (_) {
      // The contacts tab renders the request error and its retry button.
    }
  }

  Future<void> _requestAuthentication() async {
    final authenticated = await widget.onRequireAuth?.call() ?? false;
    if (!mounted || !authenticated) return;
    setState(() {
      _notifications = const [];
      _hasLoadedNotifications = false;
      _notificationsFuture = _fetchNotifications();
    });
  }

  void _selectTab(int index) {
    if (_selectedTab == index) return;
    BulkaMotion.selection();
    _flight = null;
    setState(() => _selectedTab = index);
    if (index == 1 && _contactsFuture != null) _contactsLive.request();
  }

  final _flightArea = GlobalKey();
  _ReadFlight? _flight;
  bool _marking = false;
  Future<void> _markAllRead(GlobalKey destination, List<GlobalKey> dots) async {
    if (_marking || _selectedTab != 0) return;
    _marking = true;
    if (!BulkaMotion.reduced(context)) {
      final area = _flightArea.currentContext?.findRenderObject() as RenderBox?;
      final button =
          destination.currentContext?.findRenderObject() as RenderBox?;
      if (area != null && button != null) {
        final points = <Offset>[];
        for (final key in dots) {
          final box = key.currentContext?.findRenderObject() as RenderBox?;
          if (box == null || !box.hasSize) continue;
          final point = box.localToGlobal(
            box.size.center(Offset.zero),
            ancestor: area,
          );
          if ((Offset.zero & area.size).contains(point)) points.add(point);
        }
        if (points.isNotEmpty)
          _flight = _ReadFlight(
            points,
            button.localToGlobal(
              Offset(button.size.width - 6, button.size.height / 2),
              ancestor: area,
            ),
          );
      }
    }
    final session = widget.api._sessionRevision;
    final previous = _notifications;
    final previousUnread = _unread;
    _unread = 0;
    _revision++;
    _loadingMore = false;
    final updated = [
      for (final notification in previous) notification.copyWith(isRead: true),
    ];
    _showNotifications(updated);
    try {
      await widget.api.markAllNotificationsRead();
    } catch (error) {
      if (!mounted || session != widget.api._sessionRevision) return;
      setState(() {
        _flight = null;
        _unread = previousUnread;
      });
      if (identical(_notifications, updated)) _showNotifications(previous);
      _live.request();
      _showError(localizeErrorMessage(error));
    } finally {
      _marking = false;
      if (mounted && _cursor != null) setState(() {});
    }
  }

  Future<void> _openNotification(AppNotification notification) async {
    if (!notification.isRead) {
      final session = widget.api._sessionRevision;
      final previous = _notifications;
      if (_unread > 0) _unread--;
      final updated = [
        for (final item in previous)
          item.id == notification.id ? item.copyWith(isRead: true) : item,
      ];
      _showNotifications(updated);
      unawaited(
        widget.api.markNotificationRead(notification.id).catchError((_) {
          if (!mounted || session != widget.api._sessionRevision) return;
          if (_notifications.any((n) => n.id == notification.id && n.isRead)) {
            _unread++;
            _showNotifications([
              for (final n in _notifications)
                if (n.id == notification.id) notification else n,
            ]);
          }
          _live.request();
        }),
      );
    }

    final session = widget.api._sessionRevision;
    var target = resolveNotificationTarget(notification);
    final badge = _notificationBadge(notification);
    final icon = badge.$1;
    final generic =
        target.kind == NotificationTargetKind.none ||
        target.kind == NotificationTargetKind.notifications;
    if (generic && icon == Icons.card_giftcard_rounded)
      target = const NotificationTarget(NotificationTargetKind.giftCards);
    if (generic && icon == Icons.shopping_bag_outlined)
      target = const NotificationTarget(NotificationTargetKind.orders);
    final history = generic && icon == null;
    final expiry =
        generic &&
        icon == Icons.schedule_rounded &&
        !widget.api.isFamilyChildSession;
    final action = switch (target.kind) {
      NotificationTargetKind.order => _st('К заказу', 'Тапсырысқа өту'),
      NotificationTargetKind.orders => _st('Мои покупки', 'Сатып алуларым'),
      NotificationTargetKind.cart when widget.onOpenTab != null => _st(
        'В корзину',
        'Себетке өту',
      ),
      NotificationTargetKind.promos => _st('К акциям', 'Акцияларға өту'),
      NotificationTargetKind.support => _st(
        'Открыть поддержку',
        'Қолдау қызметін ашу',
      ),
      NotificationTargetKind.giftCards => _st(
        'К сертификатам',
        'Сертификаттарға өту',
      ),
      NotificationTargetKind.external => _st('Открыть ссылку', 'Сілтемені ашу'),
      NotificationTargetKind.familyInvitation
          when !widget.api.isFamilyChildSession =>
        _st('К приглашению', 'Шақыруға өту'),
      _ =>
        history
            ? _st('История бонусов', 'Бонус тарихы')
            : expiry
            ? _st('График сгорания', 'Бонустардың жойылу кестесі')
            : null,
    };
    final topic = icon == null
        ? _st('Шагомер', 'Қадам санағыш')
        : icon == Icons.schedule_rounded
        ? _st('Сгорание', 'Жойылу')
        : icon == Icons.card_giftcard_rounded
        ? _st('Подарки', 'Сыйлықтар')
        : icon == Icons.shopping_bag_outlined
        ? _st('Заказы', 'Тапсырыстар')
        : _st('Уведомления', 'Хабарландырулар');
    final date = DateTime.tryParse(notification.createdAt)?.toLocal();
    const ink = Color(0xff51270f);
    final route = _MessageSlideRoute(
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      reduced: MediaQuery.disableAnimationsOf(context),
      builder: (ctx) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(23, 11, 23, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 43,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xffdacdc1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 51,
                    height: 51,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: badge.$2,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: icon == null
                        ? CustomPaint(
                            size: const Size.square(26),
                            painter: _GuestWalkPainter(badge.$3),
                          )
                        : Icon(icon, color: badge.$3),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          topic,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (date != null)
                          Text(
                            _notificationDateTimeLabel(date),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xff796354),
                            ),
                          ),
                      ],
                    ),
                  ),
                  CloseButton(
                    color: ink,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xfffff7e9),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              Text(
                notification.titleFor(AppLang.current),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.8,
                  color: ink,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                notification.bodyFor(AppLang.current),
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: Color(0xff725a4b),
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 20),
                DecoratedBox(
                  decoration: const ShapeDecoration(
                    shape: StadiumBorder(),
                    gradient: LinearGradient(
                      colors: [Color(0xffffdc78), Color(0xffffbd16)],
                    ),
                  ),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 49),
                      foregroundColor: ink,
                      backgroundColor: Colors.transparent,
                    ),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(
                      action,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    final proceed = await Navigator.of(context).push(route);
    if (proceed == true) await route.completed;
    if (!mounted || session != widget.api._sessionRevision || proceed != true)
      return;
    if (history) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => BalanceHistoryScreen(
            api: widget.api,
            transactions: widget.transactions,
            phone: widget.phone,
          ),
        ),
      );
      return;
    }
    if (expiry) {
      BonusExpirySummary? summary;
      try {
        summary = await widget.api.getBonusExpiry(days: 365);
      } catch (_) {
        summary = null;
      }
      if (!mounted || session != widget.api._sessionRevision) return;
      if (summary != null && summary.upcomingDays(DateTime.now()).isNotEmpty) {
        _QrDialogState._showExpiryDays(context, summary);
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            content: Text(
              summary == null
                  ? _st(
                      'Не удалось загрузить график',
                      'Кестені жүктеу мүмкін болмады',
                    )
                  : _st(
                      'Нет ближайших сгораний',
                      'Жақын арада бонустар жойылмайды',
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(_st('Закрыть', 'Жабу')),
              ),
            ],
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    switch (target.kind) {
      case NotificationTargetKind.order:
      case NotificationTargetKind.orders:
        final orderId = target.kind == NotificationTargetKind.order
            ? target.resourceId
            : null;
        if (widget.onOpenOrders != null) {
          Navigator.of(context).pop();
          await widget.onOpenOrders!(orderId);
        } else {
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => CustomerOrdersScreen(
                api: widget.api,
                initialOrderId: orderId,
              ),
            ),
          );
        }
        return;
      case NotificationTargetKind.cart:
        if (widget.onOpenTab != null) {
          Navigator.of(context).pop();
          widget.onOpenTab!(2);
        } else {
          await _reloadNotifications();
        }
        return;
      case NotificationTargetKind.catalogLink:
        Navigator.of(context).pop();
        publishClientRoute(target.uri!);
        return;
      case NotificationTargetKind.promos:
        if (target.resourceId != null) {
          await Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) => PromosScreen(api:widget.api,initialPromoId:target.resourceId)));
          return;
        }
        if (widget.onOpenTab != null) {
          Navigator.of(context).pop();
          widget.onOpenTab!(3);
        } else {
          await Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => PromosScreen(api: widget.api)),
          );
        }
        return;
      case NotificationTargetKind.support:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => OrderSupportScreen(
              api: widget.api,
              initialRequestId: target.resourceId,
            ),
          ),
        );
        if (mounted) await _reloadNotifications();
        return;
      case NotificationTargetKind.giftCards:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => RewardsScreen(api: widget.api)),
        );
        return;
      case NotificationTargetKind.external:
        final uri = target.uri;
        if (uri != null) {
          await _openExternalUrl(context, uri, 'contact_open_error'.tr);
        }
        if (mounted) await _reloadNotifications();
        return;
      case NotificationTargetKind.familyInvitation:
        if (widget.api.isFamilyChildSession) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => FamilyScreen(
              api: widget.api,
              onRefreshProfile: widget.onRefreshProfile ?? () async {},
              invitationTarget: target,
            ),
          ),
        );
        return;
      case NotificationTargetKind.notifications:
        await _reloadNotifications();
        return;
      case NotificationTargetKind.staffKitchen:
      case NotificationTargetKind.none:
        await _reloadNotifications();
        return;
    }
  }

  Future<void> _openContactAction(AppContactAction action) async {
    final uri = contactActionUri(action);
    if (uri == null) {
      _showError('contact_open_error'.tr);
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) _showError('contact_open_error'.tr);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(bulkaSnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: _selectedTab == 1 ? Colors.white : _storefrontBackground,
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            _NotificationCenterHeader(
              selectedTab: _selectedTab,
              onBack: () => Navigator.of(context).maybePop(),
              onSelectTab: _selectTab,
              onRefresh: _selectedTab == 0
                  ? _reloadNotifications
                  : _reloadContacts,
            ),
            Expanded(
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (_) {
                  if (_flight != null) setState(() => _flight = null);
                  return false;
                },
                child: Stack(
                  key: _flightArea,
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: scheme.surface.withValues(alpha: .01),
                      child: AnimatedSwitcher(
                        duration: BulkaMotion.reduced(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 150),
                        transitionBuilder: _tabFade,
                        child: _selectedTab == 0
                            ? _buildNotifications()
                            : _buildContacts(),
                      ),
                    ),

                    if (_flight case final flight?)
                      IgnorePointer(
                        child: RepaintBoundary(
                          child: TweenAnimationBuilder<double>(
                            key: ObjectKey(flight),
                            duration: Duration(milliseconds: flight.duration),
                            tween: Tween(begin: 0.0, end: 1.0),
                            onEnd: () {
                              if (mounted && identical(_flight, flight))
                                setState(() => _flight = null);
                            },
                            builder: (_, value, child) => CustomPaint(
                              key: const ValueKey('read-magnet'),
                              painter: _ReadPainter(flight, value),
                            ),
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

  Widget _buildNotifications() {
    if (!_isAuthenticated) {
      return _NotificationGuestState(
        key: const ValueKey('notification-guest'),
        onSignIn: _requestAuthentication,
      );
    }

    final future = _notificationsFuture ??= _fetchNotifications();
    return FutureBuilder<List<AppNotification>>(
      key: const ValueKey('notification-list'),
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: BulkaLoading());
        }
        if (snapshot.hasError) {
          return _NotificationErrorState(onRetry: _reloadNotifications);
        }
        final items = snapshot.data ?? const <AppNotification>[];
        if (items.isEmpty) {
          return BulkaRefresh(
            onRefresh: _reloadNotifications,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 56, 24, 40),
              children: const [_NotificationEmptyState()],
            ),
          );
        }

        final unreadCount = _unread;
        final hasUnread = unreadCount > 0;
        final destination = GlobalKey();
        final dots = <GlobalKey>[];
        final children = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'notifications_new_count'.trArgs({'count': unreadCount}),
                    key: const ValueKey('notifications-new-count'),
                    style: TextStyle(
                      color: context.bulkaColors.mutedText,
                      fontSize: BulkaTypeScale.bodySmall,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (hasUnread)
                  TextButton(
                    key: const ValueKey('notifications-read-all'),
                    onPressed: () => _markAllRead(destination, dots),
                    style: TextButton.styleFrom(
                      foregroundColor: _bulkaBrown,
                      textStyle: const TextStyle(
                        fontFamily: _descriptionFont,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text('notifications_read_all'.tr, key: destination),
                  )
                else
                  SizedBox(
                    height: 48,
                    child: Center(
                      child: Text(
                        _st('✓ Всё прочитано', '✓ Барлығы оқылды'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff36734d),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ];
        for (var index = 0; index < items.length; index++) {
          final item = items[index];
          final dot = item.isRead ? null : GlobalKey();
          if (dot != null) dots.add(dot);
          final date = DateTime.tryParse(item.createdAt)?.toLocal();
          final previous = index > 0
              ? DateTime.tryParse(items[index - 1].createdAt)?.toLocal()
              : null;
          final newMonth =
              date != null &&
              (previous == null ||
                  date.year != previous.year ||
                  date.month != previous.month);
          if (newMonth) {
            children.add(
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 4 : 20, bottom: 14),
                child: Text(
                  _notificationMonthLabel(date),
                  key: ValueKey(
                    'notification-month-${date.year}-${date.month}',
                  ),
                  textAlign: TextAlign.start,
                  style: const TextStyle(
                    color: _textDark,
                    fontFamily: _headingFont,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _InboxDepth(
                key: ValueKey(item.id),
                child: _NotificationCard(
                  dot: dot,
                  notification: item,
                  onTap: () => _openNotification(item),
                ),
              ),
            ),
          );
        }
        if (_cursor != null)
          children.add(
            Builder(
              builder: (context) {
                if (_pageError)
                  return TextButton(
                    onPressed: _moreNotifications,
                    child: Text(_st('Повторить', 'Қайталау')),
                  );
                if (!_loadingMore && !_marking)
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted && !_pageError)
                      unawaited(_moreNotifications());
                  });
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: BulkaLoading(),
                    ),
                  ),
                );
              },
            ),
          );
        return BulkaRefresh(
          onRefresh: _reloadNotifications,
          child: _CascadeList(
            key: const PageStorageKey('bulka-inbox'),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
            children: children,
          ),
        );
      },
    );
  }

  Widget _buildContacts() {
    return FutureBuilder<List<AppContactCard>>(
      key: const ValueKey('contact-list'),
      future: _contactsFuture ??= _contactsRepository.load(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: BulkaLoading());
        }
        if (snapshot.hasError) {
          return _NotificationErrorState(onRetry: _reloadContacts);
        }
        final cards = snapshot.data ?? const <AppContactCard>[];
        if (cards.isEmpty) {
          return BulkaRefresh(
            onRefresh: _reloadContacts,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 72, 24, 40),
              children: const [_ContactsEmptyState()],
            ),
          );
        }

        final seen = <String>{};
        final actions = [
          for (final card in cards)
            for (final action in card.actions)
              if (seen.add(
                (contactActionUri(action)?.toString() ?? action.target.trim()),
              ))
                action,
        ];
        final name = cards
            .firstWhere((c) => !c.isCompact, orElse: () => cards.first)
            .titleFor(AppLang.current);
        return Material(
          color: Colors.white,
          child: BulkaRefresh(
            onRefresh: _reloadContacts,
            child: _CascadeList(
              key: const PageStorageKey('bulka-contacts'),
              padding: const EdgeInsets.fromLTRB(16, 30, 16, 30),
              children: [
                Text(
                  name.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xff795944),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _st('Мы на связи', 'Біз байланыстамыз'),
                  style: const TextStyle(
                    fontSize: 30,
                    letterSpacing: -1,
                    fontWeight: FontWeight.w700,
                    color: _bulkaBrown,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _st(
                    'Выберите удобный способ связи.',
                    'Ыңғайлы байланыс тәсілін таңдаңыз.',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xff795944),
                  ),
                ),
                const SizedBox(height: 20),
                for (final action in actions) ...[
                  if (action != actions.first)
                    const Divider(height: 1, color: Color(0xffefe5db)),
                  _ContactRow(
                    action: action,
                    onOpen: () => _openContactAction(action),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NotificationCenterHeader extends StatelessWidget {
  const _NotificationCenterHeader({
    required this.selectedTab,
    required this.onBack,
    required this.onSelectTab,
    required this.onRefresh,
  });

  final int selectedTab;
  final VoidCallback onBack;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('notification-center-header'),
      width: double.infinity,

      decoration: const BoxDecoration(
        color: Color(0xffffbe1c),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
        image: DecorationImage(
          image: AssetImage('assets/brand/launch-brandbook-pattern.webp'),
          fit: BoxFit.cover,
          alignment: Alignment.centerRight,
        ),
      ),

      child: Container(
        padding: EdgeInsets.fromLTRB(
          15,
          MediaQuery.paddingOf(context).top + 5,
          15,
          12,
        ),
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
          gradient: LinearGradient(
            colors: [Color(0xffffcf55), Color(0x88ffc935)],
            stops: [.33, 1],
          ),
        ),
        child: Column(
          children: [
            SizedBox(
              height: BulkaLayout.appBarHeight(context),
              child: Row(
                children: [
                  _NotificationHeaderButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    icon: Icons.arrow_back_rounded,
                    onTap: onBack,
                  ),
                  Expanded(
                    child: _BulkaPageTitle(
                      (selectedTab == 0 ? 'notification_tab' : 'contacts_tab')
                          .tr,
                      key: const ValueKey('notification-center-title'),
                      color: _bulkaBrown,
                    ),
                  ),
                  _NotificationHeaderButton(
                    tooltip: 'refresh_btn'.tr,
                    icon: Icons.refresh_rounded,
                    onTap: onRefresh,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xfffffcf6),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, box) => AnimatedAlign(
                        duration: BulkaMotion.duration(
                          context,
                          const Duration(milliseconds: 390),
                        ),
                        curve: _cascadeCurve,
                        alignment: selectedTab == 0
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: Container(
                          key: const ValueKey('inbox-indicator'),
                          width: (box.maxWidth - 12) / 2,
                          height: box.maxHeight,
                          decoration: BoxDecoration(
                            color: const Color(0xff54250d),
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    key: const ValueKey('notification-tab-row'),
                    children: [
                      Expanded(
                        child: _NotificationTab(
                          key: const ValueKey('notification-tab-notifications'),
                          label: 'notification_tab'.tr,
                          selected: selectedTab == 0,
                          onTap: () => onSelectTab(0),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _NotificationTab(
                          key: const ValueKey('notification-tab-contacts'),
                          label: 'contacts_tab'.tr,
                          selected: selectedTab == 1,
                          onTap: () => onSelectTab(1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationHeaderButton extends StatelessWidget {
  const _NotificationHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0x10522811),
        shape: const CircleBorder(),
        elevation: 0,
        shadowColor: const Color(0x26532814),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, color: _bulkaBrown, size: 21),
          ),
        ),
      ),
    );
  }
}

class _NotificationTab extends StatelessWidget {
  const _NotificationTab({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: AnimatedDefaultTextStyle(
              duration: BulkaMotion.duration(context, BulkaMotion.standard),
              style: TextStyle(
                fontFamily: _descriptionFont,
                color: selected ? Colors.white : _bulkaBrown,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
              child: Text(label, textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationEmptyState extends StatelessWidget {
  const _NotificationEmptyState();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          'notifications_empty'.tr,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: _bulkaBrown,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'notifications_empty_body'.tr,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.bulkaColors.mutedText, height: 1.35),
        ),
        const SizedBox(height: 28),
        Image.asset(
          'assets/brand/bulka_notification_envelope.webp',
          width: 270,
          semanticLabel: 'notifications_empty'.tr,
        ),
      ],
    );
  }
}

class _NotificationGuestState extends StatelessWidget {
  const _NotificationGuestState({required this.onSignIn, super.key});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 38, 24, 40),
      children: [
        Image.asset(
          'assets/brand/bulka_notification_envelope.webp',
          height: 210,
          fit: BoxFit.contain,
          semanticLabel: 'notifications_guest_title'.tr,
        ),
        const SizedBox(height: 18),
        Text(
          'notifications_guest_title'.tr,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: _bulkaBrown,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'notifications_guest_body'.tr,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.bulkaColors.mutedText, height: 1.4),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: onSignIn,
          icon: const Icon(Icons.login_rounded),
          label: Text('guest_sign_in'.tr),
        ),
      ],
    );
  }
}

class _NotificationErrorState extends StatelessWidget {
  const _NotificationErrorState({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: _bulkaBrown, size: 52),
            const SizedBox(height: 14),
            Text('error_network'.tr, textAlign: TextAlign.center),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text('common_retry'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactsEmptyState extends StatelessWidget {
  const _ContactsEmptyState();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Image.asset(
          'assets/brand/bulka_logo.png',
          height: 76,
          fit: BoxFit.contain,
        ),
        const SizedBox(height: 20),
        Text(
          'contacts_empty'.tr,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: _bulkaBrown,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'contacts_empty_body'.tr,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.bulkaColors.mutedText, height: 1.4),
        ),
      ],
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final GlobalKey? dot;
  const _NotificationCard({
    this.dot,
    required this.notification,
    required this.onTap,
  });

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final localizedTitle = notification.titleFor(AppLang.current);
    final localizedBody = notification.bodyFor(AppLang.current);
    final date = DateTime.tryParse(notification.createdAt)?.toLocal();
    final badge = _notificationBadge(notification);
    return Semantics(
      button: true,
      label: '$localizedTitle. $localizedBody',
      hint: 'notification_open_hint'.tr,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        elevation: 0,
        shadowColor: const Color(0x20532814),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    color: badge.$2,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: badge.$1 == null
                        ? CustomPaint(
                            size: const Size.square(21),
                            painter: _GuestWalkPainter(badge.$3),
                          )
                        : Icon(badge.$1, color: badge.$3, size: 21),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              date == null
                                  ? ''
                                  : _notificationDateTimeLabel(date),
                              style: TextStyle(
                                color: const Color(0xff705846),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          if (!notification.isRead)
                            Container(
                              key: dot,
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: _bulkaYellow,
                                gradient: _bulkaGlassGradient,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        localizedTitle,
                        style: TextStyle(
                          fontFamily: _headingFont,
                          color: _bulkaBrown,
                          fontWeight: notification.isRead
                              ? FontWeight.w500
                              : FontWeight.w700,
                          fontSize: 14,
                          height: 1.2,
                        ),
                      ),
                      if (localizedBody.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          localizedBody,
                          style: TextStyle(
                            color: const Color(0xff705846),
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.action, required this.onOpen});
  final AppContactAction action;
  final VoidCallback onOpen;
  String get value {
    final uri = contactActionUri(action);
    if (uri == null) return action.target;
    if (uri.scheme == 'tel')
      return uri.path.replaceFirstMapped(
        RegExp(r'^\+7(\d{3})(\d{3})(\d{2})(\d{2})$'),
        (m) => '+7 ${m[1]} ${m[2]} ${m[3]} ${m[4]}',
      );
    if (action.type == 'instagram' &&
        (uri.host == 'www.instagram.com' || uri.host == 'instagram.com') &&
        uri.pathSegments.isNotEmpty &&
        uri.pathSegments.first.isNotEmpty)
      return '@${uri.pathSegments.first}';
    if (action.type == 'website' &&
        (uri.path == '/' || uri.path.isEmpty) &&
        !uri.hasQuery &&
        !uri.hasFragment)
      return uri.host;
    return action.target;
  }

  Widget get badge {
    final colors = switch (action.type) {
      'phone' => (0xffffebba, 0xff924512),
      'instagram' => (0xffffe6dd, 0xffbf4156),
      _ => (0xfff1e9de, 0xff673811),
    };
    return Container(
      key: ValueKey('contact-action-icon-${action.id}'),
      width: 43,
      height: 43,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color(colors.$1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: _ContactActionGlyph(
        action: action,
        color: Color(colors.$2),
        size: 21,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onOpen,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          badge,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  action.type == 'website'
                      ? _st('Сайт', 'Сайт')
                      : action.labelFor(AppLang.current),
                  style: const TextStyle(
                    color: _bulkaBrown,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xff785c47),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Transform.rotate(
            angle: -pi / 4,
            child: const Icon(
              Icons.arrow_forward_rounded,
              size: 19,
              color: _bulkaBrown,
            ),
          ),
        ],
      ),
    ),
  );
}

IconData _contactIcon(AppContactAction action) {
  return switch (action.iconKey) {
    'phone' => Icons.phone_rounded,
    'whatsapp' => Icons.phone_in_talk_rounded,
    'telegram' => Icons.send_rounded,
    'instagram' => Icons.camera_alt_rounded,
    'vk' => Icons.people_alt_rounded,
    'email' => Icons.alternate_email_rounded,
    'website' => Icons.language_rounded,
    'chat' => Icons.forum_rounded,
    _ => Icons.open_in_new_rounded,
  };
}

String? _contactSocialIconAsset(AppContactAction action) {
  const assets = {
    'instagram': 'assets/social/instagram.svg',
    'whatsapp': 'assets/social/whatsapp.svg',
    'telegram': 'assets/social/telegram.svg',
    'vk': 'assets/social/vk.svg',
  };
  return assets[action.iconKey] ?? assets[action.type];
}

class _ContactActionGlyph extends StatelessWidget {
  const _ContactActionGlyph({
    required this.action,
    required this.color,
    required this.size,
  });

  final AppContactAction action;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = _contactSocialIconAsset(action);
    if (asset == null) {
      return Icon(_contactIcon(action), color: color, size: size);
    }
    return SvgPicture.asset(
      asset,
      key: ValueKey('contact-social-icon-${action.type}'),
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}

(IconData?, Color, Color) _notificationBadge(AppNotification notification) {
  final kind = '${notification.type} ${notification.title} ${notification.body}'
      .toLowerCase();
  final badge = RegExp('walk|step|шаг|қадам').hasMatch(kind)
      ? (null, const Color(0xffe1efde), const Color(0xff25704a))
      : RegExp('expir|сгор|сгоран|мерзім').hasMatch(kind)
      ? (
          Icons.schedule_rounded,
          const Color(0xffeee4f9),
          const Color(0xff764692),
        )
      : RegExp('gift|certificate|подар|сертификат|сыйлық').hasMatch(kind)
      ? (
          Icons.card_giftcard_rounded,
          const Color(0xffffebba),
          const Color(0xff924512),
        )
      : RegExp('order|заказ|тапсырыс').hasMatch(kind)
      ? (
          Icons.shopping_bag_outlined,
          const Color(0xfff6e6dd),
          const Color(0xff91481e),
        )
      : (
          Icons.notifications_none_rounded,
          const Color(0xffffebba),
          const Color(0xff924512),
        );
  return badge;
}

class _MessageSlideRoute extends PopupRoute<bool> {
  _MessageSlideRoute({
    required this.builder,
    required this.barrierLabel,
    required this.reduced,
  });
  final WidgetBuilder builder;
  final bool reduced;
  @override
  final String barrierLabel;
  @override
  bool get barrierDismissible => true;
  @override
  Color get barrierColor => const Color(0x6b271406);
  @override
  Duration get transitionDuration =>
      reduced ? Duration.zero : const Duration(milliseconds: 350);
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : const Duration(milliseconds: 273);
  bool dragging = false;
  bool fullyOpened = false;
  static const enter = Cubic(.19, .78, .32, 1);
  @override
  AnimationController createAnimationController() {
    final c = super.createAnimationController();
    c.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        fullyOpened = true;
        dragging = false;
      }
    });
    return c;
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final curve =
                fullyOpened && animation.status == AnimationStatus.reverse
                ? const Cubic(.16, .58, .52, 1)
                : enter;
            final progress = dragging
                ? animation.value
                : curve.transform(animation.value);
            return FractionalTranslation(
              translation: Offset(0, 1 - progress),
              child: child,
            );
          },
          child: BottomSheet(
            animationController: controller,
            onDragStart: (_) {
              if (!fullyOpened && !dragging)
                controller!.value = enter.transform(controller!.value);
              dragging = true;
            },
            onClosing: () {
              if (isCurrent) navigator!.pop();
            },
            showDragHandle: false,
            backgroundColor: Colors.white,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            builder: builder,
          ),
        ),
      ),
    );
  }
}

const _cascadeCurve = Cubic(.22, .8, .24, 1);
Widget _tabFade(Widget child, Animation<double> progress) => AnimatedBuilder(
  animation: progress,
  child: child,
  builder: (context, child) {
    final leaving = progress.status == AnimationStatus.reverse;
    final t = _cascadeCurve.transform(progress.value);
    return IgnorePointer(
      ignoring: leaving,
      child: Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, leaving ? -12 * (1 - t) : 0),
          child: child,
        ),
      ),
    );
  },
);

class _CascadeList extends StatefulWidget {
  const _CascadeList({
    required super.key,
    required this.padding,
    required this.children,
  });
  final EdgeInsets padding;
  final List<Widget> children;
  @override
  State<_CascadeList> createState() => _CascadeListState();
}

class _CascadeListState extends State<_CascadeList>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 417),
  );
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BulkaMotion.reduced(context)) {
      _motion.value = 1;
    } else if (!started) {
      _motion.forward();
    }
    started = true;
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: widget.padding,
      itemCount: widget.children.length,
      itemBuilder: (context, i) {
        final start = i.clamp(0, 6) * .065;
        final progress = _motion.drive(
          CurveTween(curve: Interval(start, start + .61, curve: _cascadeCurve)),
        );
        return AnimatedBuilder(
          animation: progress,
          child: widget.children[i],
          builder: (context, child) {
            final t = progress.value;
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 22 * (1 - t)),
                child: child,
              ),
            );
          },
        );
      },
    );
  }
}

class _ReadFlight {
  _ReadFlight(this.points, this.target);
  final List<Offset> points;
  final Offset target;
  int delay(int i) => points.length < 2
      ? 0
      : (i * 95).clamp(0, (390 * i / (points.length - 1)).round()).toInt();
  int get duration => 470 + delay(points.length - 1);
}

class _ReadPainter extends CustomPainter {
  _ReadPainter(this.flight, this.value);
  final _ReadFlight flight;
  final double value;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 0; i < flight.points.length; i++) {
      final t = ((value * flight.duration - flight.delay(i)) / 470).clamp(
        0.0,
        1.0,
      );
      if (t >= 1) continue;
      final f = const Cubic(.48, 0, .72, 1).transform(t);
      final start = flight.points[i], end = flight.target;
      final position =
          Offset.lerp(start, end, f)! +
          Offset(-4 * f * (1 - f) * (38 + 8 * i), 0);
      paint.color = const Color(
        0xffffad0a,
      ).withValues(alpha: (1 - f).clamp(0.0, .45) / .45);
      canvas.drawCircle(position, 4 + 6 * f * (1 - f), paint);
    }
  }

  @override
  bool shouldRepaint(_ReadPainter old) =>
      old.value != value || old.flight != flight;
}

// ListView builds cached rows before they enter the viewport. Start the
// animation on crossing the visible edge, not when the row is built.
class _InboxDepth extends StatefulWidget {
  const _InboxDepth({required super.key, required this.child});
  final Widget child;
  @override
  State<_InboxDepth> createState() => _InboxDepthState();
}

class _InboxDepthState extends State<_InboxDepth>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
    value: 1,
  );
  static const curve = Cubic(.18, .76, .27, 1);
  late final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: .79, end: 1.018), weight: 74),
    TweenSequenceItem(tween: Tween(begin: 1.018, end: 1.0), weight: 26),
  ]).animate(_motion.drive(CurveTween(curve: curve)));
  late final _opacity = _motion.drive(
    CurveTween(curve: const Interval(0, .74, curve: curve)),
  );
  ScrollPosition? _position;
  bool _queued = false;
  bool _visible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = BulkaMotion.reduced(context)
        ? null
        : Scrollable.of(context).position;
    if (position == null) {
      _motion.value = 1;
      _visible = true;
    }
    if (identical(position, _position)) return;
    _position?.removeListener(_schedule);
    _position = position;
    if (position != null) {
      position.addListener(_schedule);
      if (position.isScrollingNotifier.value) {
        _visible = false;
        _motion.value = 0;
      }
      _schedule();
    }
  }

  void _schedule() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted || _position == null) return;
      final row = context.findRenderObject() as RenderBox?;
      final viewport = context.findAncestorRenderObjectOfType<RenderViewport>();
      if (row == null ||
          !row.attached ||
          !row.hasSize ||
          viewport == null ||
          !viewport.hasSize)
        return;
      final y = row.localToGlobal(Offset.zero, ancestor: viewport).dy;
      final visible = y < viewport.size.height && y + row.size.height > 0;
      if (visible == _visible) return;
      _visible = visible;
      if (visible) {
        _motion.forward(from: 0);
      } else {
        _motion.value = 0;
      }
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_schedule);
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: ScaleTransition(
      key: const ValueKey('inbox-depth'),
      scale: _scale,
      child: widget.child,
    ),
  );
}
