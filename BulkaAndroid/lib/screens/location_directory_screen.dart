part of '../main.dart';

const _directoryWeek = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
String _directorySearchKey(String text) => text
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'[^a-zа-яәғқңөұүһі0-9]+'), ' ')
    .trim();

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
  final _list = ScrollController();
  bool _nearby = false;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  List<BakeryLocation> _branches = [];
  String _city = '';
  String _filter = 'all';
  String _query = '';
  bool _loading = true;
  bool _refreshingLocations = false;
  bool _failed = false;
  bool _usingCachedLocations = false;
  DateTime? _locationsCachedAt;
  bool _sheetOpen = false;
  bool _visibleTab = true;

  LatLng _center = const LatLng(43.6532, 51.1975);
  double _zoom = 12;
  LatLng? _viewerLocation;
  bool _locating = false;
  late final _LiveRefresh _live;
  final _selectedCard = GlobalKey();
  String? _selectedBranchId;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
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
    _search.dispose();
    _searchFocus.dispose();
    _list.dispose();
    _map.dispose();
    super.dispose();
  }

  List<String> get _cities =>
      _branches.map((b) => b.city).toSet().toList()..sort();
  List<BakeryLocation> get _visible {
    final terms = _query.isEmpty ? const <String>[] : _query.split(' ');
    final result = orderBakeryLocationsOpenFirst(
      _branches.where((branch) {
        if (branch.city != _city ||
            (_filter != 'all' && !branch.supports(_filter))) {
          return false;
        }
        if (terms.isEmpty) return true;
        final searchable = _directorySearchKey(branch.displayLabel);
        return terms.every(searchable.contains);
      }),
      DateTime.now(),
    );
    if (_nearby) result.sort((a, b) => _meters(a).compareTo(_meters(b)));
    return result;
  }

  void _searchChanged(String value) {
    setState(() => _query = _directorySearchKey(value));
    _resetList();
  }

  void _resetList() {
    if (_list.hasClients) _list.jumpTo(0);
  }

  double _meters(BakeryLocation branch) {
    final here = _viewerLocation;
    if (here == null || branch.latitude == null || branch.longitude == null)
      return double.infinity;
    return Geolocator.distanceBetween(
      here.latitude,
      here.longitude,
      branch.latitude!,
      branch.longitude!,
    );
  }

  String _distanceLabel(double meters) => meters < 1000
      ? '${meters.round()} м'
      : "${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} км";

  void _sort() {
    if (_viewerLocation == null) {
      unawaited(_locateViewer());
    } else {
      setState(() => _nearby = !_nearby);
      _resetList();
    }
  }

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
    _zoom = points.length == 1 ? 15 : 11;
  }

  Future<void> _locateViewer() async {
    if (_locating || !_visibleTab) return;
    _locating = true;
    try {
      if (!kIsWeb) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          throw PermissionDeniedException('Location permission denied');
        }
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted || !_visibleTab) return;
      _searchFocus.unfocus();
      setState(() {
        _nearby = true;
        _viewerLocation = LatLng(position.latitude, position.longitude);
        _center = _viewerLocation!;
        _zoom = 15;
        _selectedBranchId = null;
      });
      _map.move(_center, _zoom);
      _resetList();
    } catch (error) {
      if (!mounted || !_visibleTab) return;
      final message = error is PermissionDeniedException
          ? 'geo_permission'
          : error is TimeoutException
          ? 'geo_timeout'
          : 'geo_failed';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text(message.tr)));
    } finally {
      _locating = false;
    }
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
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          shrinkWrap: true,
          children: [
            Row(
              children: [
                Expanded(child: Text('directory_city'.tr, style: _title(20))),
                IconButton(
                  tooltip: 'close_btn'.tr,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Material(
              color: context.bulkaColors.surfaceCream,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final city in _cities)
                    ListTile(
                      title: Text(localizeCityName(city), style: _body(16)),
                      selected: city == _city,
                      selectedTileColor: _lightCardHighlight,
                      trailing: city == _city
                          ? const Icon(Icons.check, color: _cocoa)
                          : null,
                      onTap: () => Navigator.pop(context, city),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('cancel_btn'.tr, style: _body(14)),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final changed = selected != null && selected != _city;
    setState(() {
      _sheetOpen = false;
      if (changed) {
        _city = selected;
        _search.clear();
        _query = '';
        _filter = 'all';
        _selectedBranchId = null;
        _focusCity();
      }
    });
    if (changed) {
      _resetList();

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('directory_city', selected);
      } catch (_) {
        // The current city is available even if preferences are unavailable.
      }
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
    if (branch.latitude != null && branch.longitude != null) {
      _map.move(_center, _zoom);
    }

    if (fromMap || _list.hasClients) {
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
    final meters = _meters(branch);
    final selected = branch.id == _selectedBranchId;
    final hours = bakeryHoursToday(branch, now);
    final decoration = BoxDecoration(
      color: selected ? _lightCardHighlight : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
    );
    final status = hours.open == null
        ? hours.label
        : [
            (hours.open! ? 'directory_open' : 'directory_closed').tr,
            hours.label,
          ].join(' · ');
    return AnimatedContainer(
      key: ValueKey(branch.id),
      decoration: decoration,
      duration: BulkaMotion.duration(context, BulkaMotion.standard),
      child: Material(
        key: selected ? _selectedCard : null,
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: CircleAvatar(
                radius: 19,
                backgroundColor: Color(0xffffefc6),
                child: Icon(Icons.storefront_outlined, size: 20, color: _cocoa),
              ),
            ),
            Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                child: InkWell(
                  onTap: () => _selectBranch(branch),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 13, 6, 13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(branch.name, style: _title(16)),
                        if (branch.address.isNotEmpty &&
                            branch.address != branch.name)
                          Text(
                            branch.address,
                            style: _body(12, color: colors.mutedText),
                          ),
                        const SizedBox(height: 5),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: hours.open == true
                                  ? const Color(0xff30835a)
                                  : colors.mutedText,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                status,
                                style: _body(
                                  11,
                                  color: hours.open == true
                                      ? const Color(0xff267653)
                                      : colors.mutedText,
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
            ),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Column(
                children: [
                  IconButton(
                    tooltip:
                        (mapUri.path.contains('/directions/')
                                ? 'directory_route'
                                : 'directory_open_2gis')
                            .tr,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xffffca3e),
                      foregroundColor: colors.brandBrown,
                      minimumSize: const Size.square(44),
                    ),
                    onPressed: () => _launch(mapUri),
                    icon: const Icon(Icons.near_me_outlined, size: 20),
                  ),
                  if (meters.isFinite)
                    Text(_distanceLabel(meters), style: _body(10)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchHeader() {
    final colors = context.bulkaColors;
    return Column(
      children: [
        if (!_searchFocus.hasFocus || MediaQuery.sizeOf(context).height > 550)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'directory_find_us'.tr,
                    style: const TextStyle(
                      fontFamily: _headingFont,
                      fontSize: 19,
                      color: _cocoa,
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 135),
                  child: TextButton(
                    onPressed: _cities.isEmpty ? null : _chooseCity,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: _cocoa,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            localizeCityName(_city),
                            overflow: TextOverflow.ellipsis,
                            style: _title(14),
                          ),
                        ),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('directory-search'),
                  controller: _search,
                  focusNode: _searchFocus,
                  onChanged: _searchChanged,
                  onSubmitted: (_) {
                    final result = _visible;
                    if (result.length == 1) _selectBranch(result.single);
                  },
                  textInputAction: TextInputAction.search,
                  style: _body(13),
                  decoration: InputDecoration(
                    hintText: 'directory_search'.tr,
                    hintStyle: _body(13, color: colors.mutedText),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 40,
                    ),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'catalog_clear_search'.tr,
                            onPressed: () {
                              _search.clear();
                              _searchChanged('');
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              IconButton(
                tooltip: 'directory_sort'.tr,
                onPressed: _sort,
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xffffca3e),
                  foregroundColor: _cocoa,
                  minimumSize: const Size.square(44),
                ),
                icon: const Icon(Icons.tune_rounded, size: 20),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 47,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              for (final filter in ['all', 'pickup', 'delivery'])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(
                      (filter == 'all' ? 'directory_all' : 'order_$filter').tr,
                      style: _body(11, color: _cocoa),
                    ),
                    selected: _filter == filter,
                    showCheckmark: false,
                    selectedColor: const Color(0xffffca3e),
                    backgroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    side: BorderSide.none,
                    onSelected: (_) {
                      setState(() => _filter = filter);
                      _resetList();
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _directoryMap(List<BakeryLocation> branches) => YandexMapView(
    key: ValueKey('directory-map-${AppLang.current}'),
    controller: _map,
    center: _center,
    selectedPoint: null,
    zoom: _zoom,
    directoryMode: true,
    cityLabel: null,

    onLocateTap: _locateViewer,
    viewerLocation: _viewerLocation,
    language: AppLang.current,
    interactive: _visibleTab && !_sheetOpen,
    semanticLabel: 'locations_title'.tr,
    unavailableLabel: 'locations_error'.tr,
    onBranchTap: (id) {
      final branch = branches.where((branch) => branch.id == id).firstOrNull;
      if (branch != null) _selectBranch(branch, fromMap: true);
    },
    branches: [
      for (final branch in branches)
        if (branch.latitude != null && branch.longitude != null)
          YandexMapBranch(
            id: branch.id,
            name: branch.name,
            address: branch.address,
            selected: branch.id == _selectedBranchId,
            point: LatLng(branch.latitude!, branch.longitude!),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (_failed || (!_loading && _branches.isEmpty)) {
      return _LocationsState(
        icon: Icons.location_off_outlined,
        title: (_failed ? 'locations_error' : 'locations_empty').tr,
        actionLabel: 'retry_btn'.tr,
        onAction: _load,
      );
    }
    final branches = _visible;
    final now = DateTime.now();
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final colors = context.bulkaColors;
    return ColoredBox(
      color: _storefrontBackground,
      child: SafeArea(
        top: !kIsWeb,
        bottom: false,
        child: Column(
          children: [
            if (_usingCachedLocations)
              LocationCacheNotice(cachedAt: _locationsCachedAt, onRetry: _load),

            _searchHeader(),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxHeight < 330;
                  final height = compact
                      ? 0.0
                      : (_searchFocus.hasFocus
                            ? 156.0
                            : (box.maxHeight * .41).clamp(184.0, 290.0));
                  return Column(
                    children: [
                      if (!compact)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: SizedBox(
                              height: height,
                              width: double.infinity,
                              child: _directoryMap(branches),
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                (_nearby
                                        ? 'directory_near'
                                        : 'directory_bakeries')
                                    .tr,
                                style: _title(16),
                              ),
                            ),
                            TextButton(
                              onPressed: _sort,
                              child: Text(
                                (_nearby
                                        ? 'directory_first_open'
                                        : 'directory_distance')
                                    .tr,
                                style: _body(11, color: colors.mutedText),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: _load,
                          child: SingleChildScrollView(
                            controller: _list,
                            physics: const AlwaysScrollableScrollPhysics(),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: EdgeInsets.fromLTRB(
                              12,
                              0,
                              12,
                              24 + bottomInset,
                            ),
                            child: _loading
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : branches.isEmpty
                                ? Center(
                                    child: Text(
                                      (_query.isEmpty
                                              ? 'directory_filter_empty'
                                              : 'locations_search_empty')
                                          .tr,
                                      style: _body(14),
                                    ),
                                  )
                                : Column(
                                    children: [
                                      for (final (index, branch)
                                          in branches.indexed) ...[
                                        if (index != 0)
                                          Divider(
                                            height: 1,
                                            color: colors.mutedText.withValues(
                                              alpha: .14,
                                            ),
                                          ),
                                        _branchCard(branch, now),
                                      ],
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
