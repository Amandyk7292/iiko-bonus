part of '../main.dart';

const _directoryWeek = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

Uri bakeryDirectionsUri(BakeryLocation branch) {
  const host = '2gis.kz';
  final cityPath = switch (branch.city.trim().toLowerCase()) {
    'актау' || 'ақтау' || 'aktau' || 'aqtau' => '/aktau',
    'астана' || 'astana' || 'нур-султан' || 'нұр-сұлтан' => '/astana',
    'алматы' || 'almaty' => '/almaty',
    _ => '',
  };
  final firm = branch.twoGisId.trim();
  if (RegExp(r'^\d+$').hasMatch(firm)) {
    return Uri.https(host, '$cityPath/firm/$firm');
  }
  final lat = branch.latitude;
  final lon = branch.longitude;
  if (cityPath.isNotEmpty &&
      lat != null &&
      lon != null &&
      lat.isFinite &&
      lon.isFinite &&
      lat.abs() <= 90 &&
      lon.abs() <= 180) {
    return Uri.https(host, '$cityPath/directions/points/|$lon,$lat');
  }
  return Uri.https(
    host,
    '$cityPath/search/Bulka ${branch.city} ${branch.address} ${branch.name}',
  );
}

/// Schedules in the location service use Kazakhstan time (UTC+5).
({String label, bool? open}) bakeryHoursToday(
  BakeryLocation branch,
  DateTime now,
) {
  final local = now.toUtc().add(const Duration(hours: 5));
  final minute = local.hour * 60 + local.minute;
  final previousDay = local.subtract(const Duration(days: 1));
  final previousHours = _bakeryDayHours(
    branch,
    _directoryWeek[previousDay.weekday - 1],
  );
  if (previousHours != null && previousHours['closed'] != true) {
    final previousStart = _bakeryMinute(previousHours['open']);
    final previousEnd = _bakeryMinute(previousHours['close']);
    if (previousStart != null &&
        previousEnd != null &&
        previousEnd < previousStart &&
        minute < previousEnd) {
      return (
        label: '${previousHours['open']} – ${previousHours['close']}',
        open: true,
      );
    }
  }

  final hours = _bakeryDayHours(branch, _directoryWeek[local.weekday - 1]);
  if (hours == null) return (label: 'directory_hours_unknown'.tr, open: null);
  if (hours['closed'] == true) {
    return (label: 'directory_day_off'.tr, open: false);
  }
  final start = _bakeryMinute(hours['open']);
  final end = _bakeryMinute(hours['close']);
  if (start == null || end == null) {
    return (label: 'directory_hours_unknown'.tr, open: null);
  }
  return (
    label: '${hours['open']} – ${hours['close']}',
    open: minute >= start && (end < start || minute < end),
  );
}

List<BakeryLocation> orderBakeryLocationsOpenFirst(
  Iterable<BakeryLocation> branches,
  DateTime now,
) {
  final open = <BakeryLocation>[];
  final other = <BakeryLocation>[];
  for (final branch in branches) {
    (bakeryHoursToday(branch, now).open == true ? open : other).add(branch);
  }
  return [...open, ...other];
}

Map<String, dynamic>? _bakeryDayHours(BakeryLocation branch, String day) {
  final raw = branch.hours[day] ?? branch.hours['daily'];
  return raw is Map ? Map<String, dynamic>.from(raw) : null;
}

int? _bakeryMinute(Object? value) {
  final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch('$value');
  if (match == null) return null;
  final hour = int.parse(match[1]!);
  final minute = int.parse(match[2]!);
  return hour > 24 || minute > 59 || (hour == 24 && minute != 0)
      ? null
      : hour * 60 + minute;
}

class LocationDirectoryScreen extends StatefulWidget {
  const LocationDirectoryScreen({required this.api, super.key});
  final BulkaApiClient api;
  @override
  State<LocationDirectoryScreen> createState() =>
      _LocationDirectoryScreenState();
}

class _LocationDirectoryScreenState extends State<LocationDirectoryScreen> {
  final _map = YandexMapController();
  List<BakeryLocation> _branches = [];
  String _city = '';
  String _filter = 'all';
  bool _loading = true;
  bool _refreshingLocations = false;
  bool _failed = false;
  bool _usingCachedLocations = false;
  DateTime? _locationsCachedAt;
  bool _sheetOpen = false;
  bool _visibleTab = true;
  LatLng _center = const LatLng(43.6532, 51.1975);
  double _zoom = 12;
  late final _LiveRefresh _live;
  final _selectedCard = GlobalKey();
  String? _selectedBranchId;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _live = _LiveRefresh(
      widget.api,
      {'locations'},
      () => _load(silent: true),
      busy: () => _refreshingLocations,
      active: () => mounted && (_visibleTab || _sheetOpen),
    );
    unawaited(_load());
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && (_visibleTab || _sheetOpen)) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    if (visible && !_visibleTab) _live.request(immediate: true);
    _visibleTab = visible;
  }

  @override
  void dispose() {
    _live.dispose();
    _clock?.cancel();
    _map.dispose();
    super.dispose();
  }

  List<String> get _cities =>
      _branches.map((b) => b.city).toSet().toList()..sort();
  List<BakeryLocation> get _visible => orderBakeryLocationsOpenFirst(
    _branches.where(
      (b) => b.city == _city && (_filter == 'all' || b.supports(_filter)),
    ),
    DateTime.now(),
  );

  Future<void> _load({bool silent = false}) async {
    if (_refreshingLocations) return;
    _refreshingLocations = true;
    final api = widget.api;
    if (!silent) {
      setState(() {
        _loading = _branches.isEmpty;
        _failed = false;
      });
    }
    try {
      SharedPreferences? prefs;
      try {
        prefs = await SharedPreferences.getInstance();
      } catch (_) {
        // Saved city/cache is optional; the directory still loads from the API.
      }
      final result = await LocationCacheRepository(api: api).load(
        onCached: _branches.isEmpty
            ? (cached) {
                if (mounted && identical(api, widget.api)) {
                  _adoptLocations(cached, prefs, silent: false, preview: true);
                }
              }
            : null,
      );
      if (!mounted || !identical(api, widget.api)) return;
      _adoptLocations(result, prefs, silent: silent || _branches.isNotEmpty);
    } catch (_) {
      if (mounted && identical(api, widget.api) && !silent) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    } finally {
      _refreshingLocations = false;
    }
  }

  void _adoptLocations(
    CachedLocations result,
    SharedPreferences? prefs, {
    required bool silent,
    bool preview = false,
  }) {
    setState(() {
      _branches = result.locations.where((b) => b.active).toList();
      final storedCity = prefs?.get('directory_city');
      final saved = _city.isNotEmpty
          ? _city
          : storedCity is String
          ? storedCity
          : null;
      _city = _cities.contains(saved) ? saved! : _cities.firstOrNull ?? '';
      _loading = false;
      _failed = false;
      _usingCachedLocations = result.fromCache && !preview;
      _locationsCachedAt = result.cachedAt;
      if (!_branches.any(
        (branch) => branch.id == _selectedBranchId && branch.city == _city,
      )) {
        _selectedBranchId = null;
      }
      if (_selectedBranchId == null && (!silent || saved != _city)) {
        _focusCity();
      }
    });
  }

  void _focusCity() {
    final points = _branches
        .where(
          (b) => b.city == _city && b.latitude != null && b.longitude != null,
        )
        .toList();
    if (points.isEmpty) return;
    _center = LatLng(
      points.map((b) => b.latitude!).reduce((a, b) => a + b) / points.length,
      points.map((b) => b.longitude!).reduce((a, b) => a + b) / points.length,
    );
    _zoom = points.length == 1 ? 15 : 12;
  }

  TextStyle _title(double size) => TextStyle(
    fontFamily: _descriptionFont,
    fontWeight: FontWeight.w600,
    fontSize: size,
    color: _cocoa,
    height: 1.25,
  );
  TextStyle _body(double size, {Color? color}) => TextStyle(
    fontFamily: _descriptionFont,
    fontWeight: FontWeight.w500,
    fontSize: size,
    color: color ?? _cocoa,
    height: 1.35,
  );

  Future<void> _chooseCity() async {
    FocusScope.of(context).unfocus();
    setState(() => _sheetOpen = true);
    final selected = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: BulkaMotion.sheetStyle(context),
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => SafeArea(
        child: Semantics(
          container: true,
          label: 'directory_city'.tr,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            shrinkWrap: true,
            children: [
              for (final city in _cities)
                ListTile(
                  title: Text(localizeCityName(city), style: _body(17)),
                  selected: city == _city,
                  trailing: city == _city
                      ? const Icon(Icons.check, color: _cocoa)
                      : null,
                  onTap: () => Navigator.pop(context, city),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _sheetOpen = false;
      if (selected != null) {
        _city = selected;
        _selectedBranchId = null;
        _focusCity();
      }
    });
    if (selected != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('directory_city', selected);
    }
  }

  Future<void> _launch(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Report the failure when no URL handler is installed.
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text('contact_open_error'.tr)));
    }
  }

  void _selectBranch(BakeryLocation branch, {bool fromMap = false}) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedBranchId = branch.id;
      if (branch.latitude != null && branch.longitude != null) {
        _center = LatLng(branch.latitude!, branch.longitude!);
        _zoom = 15;
      }
    });
    if (fromMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final card = _selectedCard.currentContext;
        if (!mounted || _selectedBranchId != branch.id || card == null) return;
        unawaited(
          Scrollable.ensureVisible(
            card,
            alignment: .08,
            duration: BulkaMotion.duration(context, BulkaMotion.standard),
          ),
        );
      });
    }
  }

  Widget _branchCard(BakeryLocation branch, DateTime now) {
    final colors = context.bulkaColors;
    final mapUri = bakeryDirectionsUri(branch);
    final selected = branch.id == _selectedBranchId;
    final hours = bakeryHoursToday(branch, now);
    final border = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(BulkaRadii.control),
      side: selected
          ? BorderSide(color: colors.brandBrown, width: 1.5)
          : BorderSide.none,
    );
    final status = hours.open == null
        ? hours.label
        : [
            (hours.open! ? 'directory_open' : 'directory_closed').tr,
            hours.label,
          ].join(' · ');
    return Padding(
      key: selected ? _selectedCard : ValueKey(branch.id),
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surfaceCream,
        shape: border,
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                child: InkWell(
                  onTap: () => _selectBranch(branch),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(branch.name, style: _title(16)),
                        if (branch.address.isNotEmpty &&
                            branch.address != branch.name)
                          Text(
                            branch.address,
                            style: _body(13, color: colors.mutedText),
                          ),
                        const SizedBox(height: 2),
                        Text(status, style: _body(12, color: colors.mutedText)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: IconButton(
                tooltip:
                    (mapUri.path.contains('/directions/')
                            ? 'directory_route'
                            : 'directory_open_2gis')
                        .tr,
                style: IconButton.styleFrom(
                  backgroundColor: colors.brandBrown,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.square(44),
                ),
                onPressed: () => _launch(mapUri),
                icon: const Icon(Icons.near_me_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed || _branches.isEmpty) {
      return _LocationsState(
        icon: Icons.location_off_outlined,
        title: (_failed ? 'locations_error' : 'locations_empty').tr,
        actionLabel: 'retry_btn'.tr,
        onAction: _load,
      );
    }
    final branches = _visible;
    final now = DateTime.now();
    return ColoredBox(
      color: _storefrontBackground,
      child: SafeArea(
        top: !kIsWeb,
        bottom: true,
        child: Column(
          children: [
            if (_usingCachedLocations)
              LocationCacheNotice(cachedAt: _locationsCachedAt, onRetry: _load),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  children: [
                    SizedBox(
                      height: max(100.0, constraints.maxHeight * .32) + 64,
                      child: YandexMapView(
                        key: ValueKey('directory-map-${AppLang.current}'),
                        controller: _map,
                        center: _center,
                        selectedPoint: null,
                        zoom: _zoom,
                        directoryMode: true,
                        cityLabel: localizeCityName(_city),
                        onCityTap: _chooseCity,
                        language: AppLang.current,
                        interactive: !_sheetOpen,
                        semanticLabel: 'locations_title'.tr,
                        unavailableLabel: 'locations_error'.tr,
                        onCameraChanged: (center, zoom) {
                          _center = center;
                          _zoom = zoom;
                        },
                        onBranchTap: (id) {
                          final branch = branches
                              .where((b) => b.id == id)
                              .firstOrNull;
                          if (branch != null) {
                            _selectBranch(branch, fromMap: true);
                          }
                        },
                        branches: [
                          for (final branch in branches)
                            if (branch.latitude != null &&
                                branch.longitude != null)
                              YandexMapBranch(
                                id: branch.id,
                                name: branch.name,
                                address: branch.address,
                                selected: branch.id == _selectedBranchId,
                                point: LatLng(
                                  branch.latitude!,
                                  branch.longitude!,
                                ),
                              ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Container(
                        decoration: const BoxDecoration(
                          color: _storefrontBackground,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 44,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                children: [
                                  for (final filter in [
                                    'all',
                                    'pickup',
                                    'delivery',
                                    'preorder',
                                  ])
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ChoiceChip(
                                        label: Text(
                                          (filter == 'all'
                                                  ? 'directory_all'
                                                  : 'order_$filter')
                                              .tr,
                                          style: _body(12),
                                        ),
                                        selected: _filter == filter,
                                        showCheckmark: false,
                                        selectedColor: _lightCardHighlight,
                                        backgroundColor: Colors.white,
                                        side: BorderSide.none,
                                        onSelected: (_) =>
                                            setState(() => _filter = filter),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: branches.isEmpty
                                  ? Center(
                                      child: Text(
                                        'directory_filter_empty'.tr,
                                        style: _body(15),
                                      ),
                                    )
                                  : RefreshIndicator(
                                      onRefresh: _load,
                                      child: SingleChildScrollView(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          18,
                                          8,
                                          18,
                                          24,
                                        ),
                                        child: Column(
                                          children: [
                                            for (final branch in branches)
                                              _branchCard(branch, now),
                                          ],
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
            ),
          ],
        ),
      ),
    );
  }
}
