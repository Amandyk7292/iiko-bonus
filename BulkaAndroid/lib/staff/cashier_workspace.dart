part of '../main.dart';

/// Branch-scoped cashier workspace. Scope and allowed mutations
/// still come from the server, not from hidden navigation items.
class CashierWorkspace extends StatefulWidget {
  const CashierWorkspace({
    required this.api,
    required this.user,
    required this.onLogout,
    this.kitchenRequest = 0,
    this.nativePushEnabled = true,
    super.key,
  });
  final StaffApiClient api;
  final Map<String, dynamic> user;
  final Future<void> Function() onLogout;
  final int kitchenRequest;
  @visibleForTesting
  final bool nativePushEnabled;

  @override
  State<CashierWorkspace> createState() => _CashierWorkspaceState();
}

class _CashierWorkspaceState extends State<CashierWorkspace> {
  final _photos = ValueNotifier<Map<String, String>>({});
  StaffNativePush? _push;
  int _tab = 0;
  bool _reportsOpened = false;
  bool _loading = true, _signingOut = false;
  String? _error;
  String _branchName = '';
  Map<String, int> _counts = const {};

  void _updateCounts(Map<String, int> counts) {
    if (!mounted ||
        counts.entries.every((entry) => _counts[entry.key] == entry.value)) {
      return;
    }
    setState(() => _counts = counts);
  }

  @override
  void initState() {
    super.initState();
    _tab = widget.kitchenRequest > 0 ? 1 : 0;
    if (widget.user['role'] != 'cashier') return;
    unawaited(_loadScope());
    if (!kIsWeb && widget.nativePushEnabled) {
      _push = StaffNativePush(widget.api);
      unawaited(_enrollPush());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) PushNotifications.listenForeground(context);
      });
    }
  }

  Future<void> _enrollPush() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || prefs.getBool('staffPushSetupCompleted') == true) return;
    // One-time enrollment on entering the cashier account. OS permission is
    // requested only if undecided; a later explicit mute remains respected.
    // Persist the intended enrollment before contacting Firebase/server, so a
    // first-login outage can recover silently. Explicit disable clears it.
    await StaffPushEnrollmentStore.write(true);
    await prefs.setBool('staffPushSetupCompleted', true);
    if (mounted) await _push?.synchronize(user: true);
  }

  @override
  void didUpdateWidget(covariant CashierWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kitchenRequest != widget.kitchenRequest) _tab = 1;
  }

  Future<void> _loadScope() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.request('/scope');
      if (!mounted) return;
      final locations = (result['locations'] as List? ?? const [])
          .whereType<Map>()
          .where((row) => '${row['id'] ?? ''}'.isNotEmpty)
          .toList();
      if (locations.isEmpty) {
        throw StateError(
          staffText(
            'Филиал не назначен. Обратитесь к администратору.',
            'Филиал тағайындалмаған. Әкімшіге хабарласыңыз.',
            'No branch assigned. Contact the administrator.',
          ),
        );
      }
      final selected = '${result['selectedBranchId'] ?? ''}';
      final branch =
          locations.where((row) => '${row['id']}' == selected).firstOrNull ??
          locations.first;
      widget.api.branchId = '${branch['id']}';
      widget.api.branchIds = [];
      _branchName = '${branch['name'] ?? branch['title'] ?? ''}';
    } catch (error) {
      if (mounted) _error = '$error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.onLogout();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _showPush() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: SingleChildScrollView(child: StaffPushPanel(push: _push!)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final orders = staffText('Заказы', 'Тапсырыстар', 'Orders');
    final kitchen = staffText('Кухня', 'Асүй', 'Kitchen');
    final catalog = staffText('Стоп-лист', 'Стоп-тізім', 'Stop list');
    final reports = staffText('Отчёты', 'Есептер', 'Reports');
    if (widget.user['role'] != 'cashier') return const SizedBox.shrink();
    final base = staffTheme();
    final motion = !BulkaMotion.reduced(context);
    return _CashierScope(
      photos: _photos,
      child: Theme(
        data: base.copyWith(
          textTheme: Theme.of(
            context,
          ).textTheme.apply(bodyColor: _deskInk, displayColor: _deskInk),
          scaffoldBackgroundColor: _deskBg,
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(
              foregroundColor: _deskInk,
              backgroundColor: const Color(0x99FFFFFF),
              iconSize: 21,
            ),
          ),
          cardTheme: base.cardTheme.copyWith(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          navigationBarTheme: base.navigationBarTheme.copyWith(
            labelTextStyle: WidgetStateProperty.resolveWith(
              (states) => TextStyle(
                fontSize: 11,
                fontWeight: states.contains(WidgetState.selected)
                    ? FontWeight.w700
                    : FontWeight.w600,
                color: states.contains(WidgetState.selected)
                    ? _deskInk
                    : const Color(0xff77665b),
              ),
            ),
            iconTheme: WidgetStateProperty.resolveWith(
              (states) => IconThemeData(
                size: 22,
                color: states.contains(WidgetState.selected)
                    ? _deskInk
                    : const Color(0xff77665b),
              ),
            ),
          ),
          inputDecorationTheme: base.inputDecorationTheme.copyWith(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: _deskGold,
              foregroundColor: _deskInk,
              minimumSize: const Size(44, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontFamily: _descriptionFont,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        child: Scaffold(
          backgroundColor: _deskGold,
          appBar: AppBar(
            backgroundColor: _deskGold,
            foregroundColor: _deskInk,
            toolbarHeight: MediaQuery.textScalerOf(context).scale(22) > 29
                ? 98
                : 80,
            titleSpacing: 16,
            flexibleSpace: const DecoratedBox(
              child: SizedBox.expand(),
              decoration: BoxDecoration(
                image: DecorationImage(
                  image: AssetImage(
                    'assets/brand/launch-brandbook-pattern.webp',
                  ),
                  fit: BoxFit.cover,
                  opacity: .31,
                ),
              ),
            ),
            automaticallyImplyLeading: false,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: Duration(milliseconds: motion ? 240 : 0),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, ?current],
                  ),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, .16),
                        end: Offset.zero,
                      ).animate(a),
                      child: child,
                    ),
                  ),
                  child: Text(
                    [orders, kitchen, catalog, reports][_tab],
                    key: ValueKey(_tab),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.8,
                      color: _deskInk,
                    ),
                  ),
                ),
                if (_branchName.isNotEmpty)
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 15,
                        color: _deskInk,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          _branchName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _deskInk,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: staffText(
                  'Кассы филиала',
                  'Филиал кассалары',
                  'Branch registers',
                ),
                onPressed: _loading || _error != null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Theme(
                            data: staffTheme(),
                            child: CashierPosDevicesScreen(
                              api: widget.api,
                              branchName: _branchName,
                            ),
                          ),
                        ),
                      ),
                icon: const Icon(Icons.point_of_sale_outlined),
              ),
              if (_push != null)
                ListenableBuilder(
                  listenable: _push!,
                  builder: (_, _) => IconButton(
                    tooltip: staffText(
                      'Уведомления',
                      'Хабарландырулар',
                      'Notifications',
                    ),
                    onPressed: _showPush,
                    icon: Icon(
                      _push!.enabled
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_off_outlined,
                    ),
                  ),
                ),
              IconButton(
                tooltip: staffText('Выйти', 'Шығу', 'Sign out'),
                onPressed: _signingOut ? null : _logout,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
          body: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(23)),
            child: ColoredBox(
              color: _deskBg,
              child: SizedBox.expand(
                child: _loading
                    ? const Center(child: BulkaLoading())
                    : _error != null
                    ? _StaffError(message: _error!, onRetry: _loadScope)
                    : _PersistentTabSwitcher(
                        index: _tab,
                        shortSlide: true,
                        initiallyMountedSlots: const {0, 1, 2},
                        alwaysTickingSlots: const {1},
                        children: [
                          StaffOrders(
                            key: ValueKey(
                              'cashier-orders:${widget.api.scopeKey}',
                            ),
                            api: widget.api,
                            role: 'cashier',
                          ),
                          // Keep the kitchen mounted while viewing orders so its live feed
                          // and foreground alarm continue until paid orders are accepted.
                          StaffKitchen(
                            key: ValueKey(
                              'cashier-kitchen:${widget.api.scopeKey}',
                            ),
                            api: widget.api,
                            canEdit: true,
                            onCounters: _updateCounts,
                          ),
                          CashierCatalog(
                            key: ValueKey(
                              'cashier-catalog:${widget.api.scopeKey}',
                            ),
                            api: widget.api,
                          ),
                          if (_reportsOpened)
                            CashierReports(
                              key: ValueKey(
                                'cashier-reports:${widget.api.scopeKey}',
                              ),
                              api: widget.api,
                            )
                          else
                            const SizedBox.shrink(),
                        ],
                      ),
              ),
            ),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFECE6DF))),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedAlign(
                        key: const ValueKey('cashier-tab-highlight'),
                        duration: Duration(milliseconds: motion ? 390 : 0),
                        curve: const Cubic(.2, .85, .22, 1.08),
                        alignment: Alignment(-1 + 2 * _tab / 3, 0),
                        child: FractionallySizedBox(
                          widthFactor: .25,
                          child: Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: _deskGold,
                              borderRadius: BorderRadius.circular(17),
                            ),
                          ),
                        ),
                      ),
                    ),
                    NavigationBar(
                      height: 72,
                      backgroundColor: Colors.transparent,
                      indicatorColor: Colors.transparent,
                      animationDuration: Duration(
                        milliseconds: motion ? 250 : 0,
                      ),
                      selectedIndex: _tab,
                      onDestinationSelected: (index) {
                        if (index == _tab) return;
                        setState(() {
                          _tab = index;
                          if (index == 3) _reportsOpened = true;
                        });
                      },
                      destinations: [
                        NavigationDestination(
                          icon: StaffCountBadge(
                            key: const ValueKey('cashier-orders-count'),
                            count: _counts['newOrders'] ?? 0,
                            label: staffText(
                              'Непринятые заказы',
                              'Қабылданбаған тапсырыстар',
                              'Unaccepted orders',
                            ),
                            child: const Icon(Icons.receipt_long_outlined),
                          ),
                          label: orders,
                        ),
                        NavigationDestination(
                          icon: StaffCountBadge(
                            key: const ValueKey('cashier-kitchen-count'),
                            count: _counts['preparing'] ?? 0,
                            label: staffText(
                              'Ещё не готовы',
                              'Әлі дайын емес',
                              'Not ready yet',
                            ),
                            child: const Icon(Icons.soup_kitchen_outlined),
                          ),
                          label: kitchen,
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: catalog,
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.assessment_outlined),
                          label: reports,
                        ),
                      ],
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

  @override
  void dispose() {
    _photos.dispose();
    _push?.dispose();
    super.dispose();
  }
}

const _deskInk = Color(0xff422510);
const _deskGold = Color(0xffffc337);
const _deskBg = Color(0xfff8f5f0);
const _deskGreen = Color(0xff197451);

class _CashierScope
    extends InheritedNotifier<ValueNotifier<Map<String, String>>> {
  const _CashierScope({
    required ValueNotifier<Map<String, String>> photos,
    required super.child,
  }) : super(notifier: photos);
  static bool active(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_CashierScope>() != null;
}

class _DeskPhoto extends StatelessWidget {
  const _DeskPhoto(this.id, {this.url = '', this.size = 54});
  final String id, url;
  final double size;
  @override
  Widget build(BuildContext context) {
    final photos = context
        .dependOnInheritedWidgetOfExactType<_CashierScope>()
        ?.notifier
        ?.value;
    final src = url.trim().isNotEmpty ? url.trim() : photos?[id] ?? '';
    if (src.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: SizedBox.square(
          dimension: size,
          child: _NetworkImage(
            url: src,
            fit: BoxFit.contain,
            photo: true,
            errorPlaceholder: const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class _DeskTabs extends StatelessWidget {
  const _DeskTabs(this.labels, this.current, this.select);
  final List<String> labels;
  final int current;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xffeeeae3),
      borderRadius: BorderRadius.circular(15),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == current,
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => select(i),
                  child: AnimatedContainer(
                    duration: Duration(
                      milliseconds: BulkaMotion.reduced(context) ? 0 : 190,
                    ),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 6,
                    ),
                    constraints: const BoxConstraints(minHeight: 36),
                    decoration: BoxDecoration(
                      color: i == current ? _deskInk : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: i == current
                            ? Colors.white
                            : const Color(0xff68594e),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

Widget _deskStatus(String label, String code) {
  final tone = switch (code) {
    'new' || 'queued' => const Color(0xff2864af),
    'ready' || 'completed' || 'handed_over' => _deskGreen,
    'cancelled' || 'failed' => const Color(0xffb43827),
    _ => const Color(0xff965211),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: tone.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Text(
      '• $label',
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tone),
    ),
  );
}
