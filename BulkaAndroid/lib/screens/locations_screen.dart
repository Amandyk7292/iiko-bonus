part of '../main.dart';

const _explicitFulfillmentCityKey = 'selected_fulfillment_city_explicit';
const _confirmedFulfillmentCityKey = 'selected_fulfillment_city_confirmed';

String _explicitFulfillmentCityTypeKey(String orderType) =>
    '${_explicitFulfillmentCityKey}_${_orderTypeFromWire(orderType).wireValue}';

String _confirmedFulfillmentCityTypeKey(String orderType) =>
    'selected_fulfillment_city_confirmed_'
    '${_orderTypeFromWire(orderType).wireValue}';

class LocationsScreen extends StatefulWidget {
  const LocationsScreen({
    this.orderType = 'pickup',
    this.api,
    this.origin,
    super.key,
  });

  final LatLng? origin;
  final String orderType;
  final BulkaApiClient? api;

  @override
  State<LocationsScreen> createState() => _LocationsScreenState();
}

class _LocationsScreenState extends State<LocationsScreen> {
  late final BulkaApiClient _api;
  late final _LiveRefresh _live;
  bool _showCities = true;
  String _selectedCity = '';
  String _searchQuery = '';
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _loadFailed = false;
  bool _usingCachedLocations = false;
  DateTime? _locationsCachedAt;

  Map<String, List<BakeryLocation>> _cityLocations = {};
  late LatLng? _origin = widget.origin;
  bool _finding = false;
  static const _paper = Color(0xfffffcf6);
  static const _brown = Color(0xff502513);
  static const _line = Color(0xffeee3d5);
  double _distance(BakeryLocation loc) {
    final here = _origin;
    if (here == null || loc.latitude == null || loc.longitude == null) {
      return double.infinity;
    }
    return Geolocator.distanceBetween(
      here.latitude,
      here.longitude,
      loc.latitude!,
      loc.longitude!,
    );
  }

  bool get _deliveryList => widget.orderType == 'delivery';

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? BulkaApiClient();
    _live = _LiveRefresh(
      _api,
      {'locations'},
      () => _loadLocations(silent: true),
      busy: () => _loading,
    );
    _loadLocations();
  }

  Future<void> _loadLocations({bool silent = false}) async {
    if (mounted && !silent) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    try {
      final api = _api;
      final prefs = await SharedPreferences.getInstance();
      final hasConfirmedTypeCity =
          prefs.getBool(_confirmedFulfillmentCityTypeKey(widget.orderType)) ??
          false;
      final hasConfirmedSharedCity =
          prefs.getBool(_confirmedFulfillmentCityKey) ?? false;
      final savedCity = hasConfirmedTypeCity
          ? prefs.getString(
                  _explicitFulfillmentCityTypeKey(widget.orderType),
                ) ??
                ''
          : hasConfirmedSharedCity
          ? prefs.getString(_explicitFulfillmentCityKey) ?? ''
          : '';
      final result = await LocationCacheRepository(api: api).load();
      final locations = result.locations;
      final locs = <String, List<BakeryLocation>>{};
      for (final location in locations) {
        if (!location.active || !location.supports(widget.orderType)) continue;
        if (_deliveryList &&
            (location.latitude == null || location.longitude == null)) {
          continue;
        }
        final city = location.city.trim().isEmpty
            ? 'locations_other_city'.tr
            : location.city.trim();
        locs.putIfAbsent(city, () => []).add(location);
      }
      if (!mounted) return;
      var nearestCity = savedCity;
      if (_origin != null) {
        var best = double.infinity;
        for (final entry in locs.entries) {
          entry.value.sort((a, b) => _distance(a).compareTo(_distance(b)));
          final meters = _distance(entry.value.first);
          if (meters < best) {
            nearestCity = entry.key;
            best = meters;
          }
        }
      }
      setState(() {
        _cityLocations = locs;
        _loadFailed = false;
        _usingCachedLocations = result.fromCache;
        _locationsCachedAt = result.cachedAt;
        final selected = silent ? _selectedCity : nearestCity;
        _selectedCity = _cityLocations.containsKey(selected) ? selected : '';
        if (!silent || _selectedCity.isEmpty) {
          _showCities = !_deliveryList && _selectedCity.isEmpty;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
        _cityLocations = {};
      });
    }
  }

  Future<void> _onCityTapped(String city) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_explicitFulfillmentCityKey, city),
      prefs.setString(_explicitFulfillmentCityTypeKey(widget.orderType), city),
      prefs.setBool(_confirmedFulfillmentCityKey, true),
      prefs.setBool(_confirmedFulfillmentCityTypeKey(widget.orderType), true),
    ]);
    if (!mounted) return;
    setState(() {
      _selectedCity = city;
      _showCities = false;
      _searchQuery = '';
    });
    _searchController.clear();
  }

  void _clearSearch() {
    _searchController.clear();
    if (_searchQuery.isNotEmpty) setState(() => _searchQuery = '');
  }

  void _showCityList() {
    FocusScope.of(context).unfocus();
    _searchController.clear();
    setState(() {
      _showCities = true;
      _searchQuery = '';
    });
  }

  @override
  void dispose() {
    _live.dispose();
    if (widget.api == null) _api.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onLocationTapped(BakeryLocation location) async {
    final prefs = await SharedPreferences.getInstance();
    final city = location.city.trim();
    if (city.isNotEmpty) {
      await Future.wait([
        prefs.setString(_explicitFulfillmentCityKey, city),
        prefs.setString(
          _explicitFulfillmentCityTypeKey(widget.orderType),
          city,
        ),
        prefs.setBool(_confirmedFulfillmentCityKey, true),
        prefs.setBool(_confirmedFulfillmentCityTypeKey(widget.orderType), true),
      ]);
    }
    if (location.id.isEmpty) {
      await prefs.remove('selected_bakery_location_id');
    } else {
      await prefs.setString('selected_bakery_location_id', location.id);
    }
    await prefs.setString('selected_bakery_location', location.displayLabel);
    await prefs.setString(
      'selected_bakery_location_${widget.orderType}',
      location.displayLabel,
    );
    if (location.id.isEmpty) {
      await prefs.remove('selected_bakery_location_id_${widget.orderType}');
    } else {
      await prefs.setString(
        'selected_bakery_location_id_${widget.orderType}',
        location.id,
      );
    }
    if (mounted) Navigator.of(context).pop(location.displayLabel);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    final locations = _deliveryList
        ? _cityLocations.values.expand((locations) => locations).toList()
        : _cityLocations[_selectedCity] ?? [];
    final filteredLocations = locations
        .where(
          (loc) => loc.displayLabel.toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ),
        )
        .toList();

    if (!_deliveryList) return _pickup(filteredLocations);
    return PopScope(
      canPop: _deliveryList || _showCities,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_deliveryList && !_showCities) _showCityList();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          toolbarHeight: BulkaLayout.appBarHeight(context),
          backgroundColor: _storefrontBackground,
          centerTitle: true,
          leading: IconButton(
            onPressed: () {
              FocusScope.of(context).unfocus();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.chevron_left_rounded, size: 34),
            color: colors.mutedText,
            tooltip: 'back_tooltip'.tr,
          ),
          title: _BulkaPageTitle(
            (_deliveryList ? 'delivery_locations_title' : 'locations_title').tr,
            color: scheme.onSurface,
          ),
          actions: const [SizedBox(width: BulkaLayout.appBarSideSlot)],
          elevation: 0,
        ),
        body: SafeArea(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.orange),
                )
              : _loadFailed
              ? _LocationsState(
                  icon: Icons.cloud_off_rounded,
                  title: 'locations_error'.tr,
                  actionLabel: 'retry_btn'.tr,
                  onAction: _loadLocations,
                )
              : Column(
                  children: [
                    if (_usingCachedLocations)
                      LocationCacheNotice(
                        cachedAt: _locationsCachedAt,
                        onRetry: _loadLocations,
                      ),
                    Expanded(child: _buildLocationsList(filteredLocations)),
                  ],
                ),
        ),
      ),
    );
  }

  String _count(int n) {
    if (AppLang.current == 'kk') return '$n наубайхана';
    final word = n % 100 >= 11 && n % 100 <= 14
        ? 'пекарен'
        : switch (n % 10) {
            1 => 'пекарня',
            2 || 3 || 4 => 'пекарни',
            _ => 'пекарен',
          };
    return '$n $word';
  }

  Future<void> _locate({required bool cities}) async {
    if (_finding) return;
    bool active() =>
        mounted &&
        _showCities == cities &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    setState(() => _finding = true);
    try {
      final here = await _pickupOrigin(active);
      if (active() && here != null) _applyOrigin(here, cities);
    } catch (e) {
      if (mounted && active()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              (e is PermissionDeniedException
                      ? 'nearby_pickup_denied'
                      : 'geo_failed')
                  .tr,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  void _applyOrigin(LatLng here, bool cities) {
    var best = double.infinity;
    var city = '';
    _origin = here;
    for (final entry in _cityLocations.entries) {
      entry.value.sort((a, b) => _distance(a).compareTo(_distance(b)));
      final meters = _distance(entry.value.first);
      if (meters < best) {
        best = meters;
        city = entry.key;
      }
    }
    if (city.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('geo_failed'.tr)));
      return;
    }
    setState(() {
      if (cities) {
        _selectedCity = city;
        _showCities = false;
      }
    });
  }

  Widget _pickup(List<BakeryLocation> rows) {
    final cities = _showCities;
    void back() {
      if (cities) {
        Navigator.pop(context);
      } else {
        _showCityList();
      }
    }

    return PopScope(
      canPop: cities,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !cities) _showCityList();
      },
      child: Scaffold(
        backgroundColor: cities ? const Color(0xffffce4a) : _paper,
        appBar: AppBar(
          backgroundColor: cities ? const Color(0xffffce4a) : _paper,
          foregroundColor: _brown,
          surfaceTintColor: Colors.transparent,
          centerTitle: true,
          toolbarHeight: 66,
          leading: IconButton(
            style: cities
                ? IconButton.styleFrom(backgroundColor: Colors.white54)
                : null,
            onPressed: back,
            tooltip: 'back_tooltip'.tr,
            icon: const Icon(Icons.chevron_left_rounded, size: 28),
          ),
          title: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: _descriptionFont,
              color: _brown,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
            child: cities
                ? Text('checkout_pickup'.tr)
                : InkWell(
                    onTap: _showCityList,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: Text(localizeCityName(_selectedCity))),
                        const SizedBox(width: 6),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                      ],
                    ),
                  ),
          ),
          actions: [
            if (!cities)
              IconButton(
                onPressed: () => _loadLocations(silent: true),
                tooltip: 'refresh_btn'.tr,
                icon: const Icon(Icons.refresh_rounded),
              )
            else
              const SizedBox(width: 48),
          ],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _loadFailed || _cityLocations.isEmpty
              ? _LocationsState(
                  icon: Icons.location_off_outlined,
                  title:
                      (_loadFailed ? 'locations_error' : 'locations_empty').tr,
                  actionLabel: 'retry_btn'.tr,
                  onAction: _loadLocations,
                )
              : Column(
                  children: [
                    if (_usingCachedLocations)
                      LocationCacheNotice(
                        cachedAt: _locationsCachedAt,
                        onRetry: _loadLocations,
                      ),
                    Expanded(child: cities ? _cities() : _branches(rows)),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _cities() => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 19, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              _NearbyPickup(
                height: box.maxHeight + 66,

                onSelect: (here) async {
                  if (here != null && _showCities) _applyOrigin(here, true);
                },
                cityList: Column(
                  children: [
                    const SizedBox(height: 19),
                    Text(
                      'pickup_choose_city'.tr,
                      style: const TextStyle(
                        color: Color(0xff786357),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final e in _cityLocations.entries)
                      InkWell(
                        onTap: () => _onCityTapped(e.key),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 72),
                          decoration: const BoxDecoration(
                            border: Border(bottom: BorderSide(color: _line)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  localizeCityName(e.key),
                                  style: const TextStyle(
                                    color: _brown,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                _count(e.value.length),
                                style: const TextStyle(
                                  color: Color(0xff786357),
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: _brown,
                                size: 20,
                              ),
                            ],
                          ),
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
  );
  Widget _branches(List<BakeryLocation> rows) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 21),
    child: Column(
      children: [
        InkWell(
          onTap: _finding ? null : () => _locate(cities: false),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                const Icon(
                  Icons.near_me_rounded,
                  color: Color(0xffffb300),
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    (_finding ? 'nearby_pickup_busy' : 'pickup_sort').tr,
                    style: const TextStyle(
                      color: _brown,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _searchQuery = v.trim()),
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 14, color: _brown),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xfff4efe5),
            hintText: 'pickup_lookup'.tr,
            hintStyle: const TextStyle(color: Color(0xff786357), fontSize: 14),
            prefixIcon: const Icon(Icons.search, color: _brown, size: 21),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    onPressed: _clearSearch,
                    icon: const Icon(Icons.close_rounded),
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: rows.isEmpty
              ? _LocationsState(
                  icon: Icons.search_off_rounded,
                  title: 'locations_search_empty'.tr,
                  actionLabel: 'catalog_clear_search'.tr,
                  onAction: _clearSearch,
                )
              : ListView.separated(
                  key: ValueKey(_origin),
                  itemCount: rows.length,
                  separatorBuilder: (_, i) =>
                      const Divider(height: 1, color: _line),
                  itemBuilder: (_, i) {
                    final loc = rows[i];
                    final m = _distance(loc);
                    return InkWell(
                      onTap: () => _onLocationTapped(loc),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 17),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    loc.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: _brown,
                                      fontSize: 15,
                                    ),
                                  ),
                                  if (loc.address.trim().isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      loc.address.replaceFirst(
                                        'Мангистауская область, Актау, ',
                                        '',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xff786357),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            if (m.isFinite)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xffffedbd),
                                  borderRadius: BorderRadius.circular(22),
                                ),
                                child: Text(
                                  m < 1000
                                      ? '${m.round()} м'
                                      : "${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} км",
                                  style: const TextStyle(
                                    color: _brown,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            else
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: _brown,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
  Widget _buildLocationsList(List<BakeryLocation> locations) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!_deliveryList)
                TextButton.icon(
                  onPressed: _showCityList,
                  icon: Icon(
                    Icons.chevron_left_rounded,
                    color: colors.brandBrown,
                    size: 20,
                  ),
                  label: Text(
                    'all_locations'.tr,
                    style: TextStyle(
                      fontSize: BulkaTypeScale.body,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              IconButton(
                onPressed: _loadLocations,
                tooltip: 'refresh_btn'.tr,
                icon: Icon(Icons.refresh_rounded, color: colors.brandBrown),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _searchQuery = val),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'search_hint'.tr,
              hintStyle: TextStyle(
                color: colors.mutedText,
                fontSize: BulkaTypeScale.body,
              ),
              suffixIcon: _searchQuery.isEmpty
                  ? Icon(Icons.search, color: colors.brandBrown)
                  : IconButton(
                      onPressed: _clearSearch,
                      tooltip: 'catalog_clear_search'.tr,
                      icon: Icon(Icons.close_rounded, color: colors.brandBrown),
                    ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 16,
              ),
            ),
          ),
        ),
        Expanded(
          child: locations.isEmpty
              ? _LocationsState(
                  icon: Icons.search_off_rounded,
                  title: _searchQuery.isEmpty
                      ? (_deliveryList
                                ? 'delivery_locations_empty'
                                : 'locations_empty')
                            .tr
                      : 'locations_search_empty'.tr,
                  actionLabel: _searchQuery.isEmpty
                      ? 'retry_btn'.tr
                      : 'catalog_clear_search'.tr,
                  onAction: _searchQuery.isEmpty
                      ? _loadLocations
                      : _clearSearch,
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  itemCount: locations.length,
                  separatorBuilder: (context, index) =>
                      Divider(height: 1, color: colors.cardBorder),
                  itemBuilder: (context, index) {
                    final location = locations[index];
                    final meters = _distance(location);
                    final label = meters < 1000
                        ? '${meters.round()} м'
                        : "${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} км";
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      minVerticalPadding: 12,
                      title: Text(
                        location.name,
                        style: TextStyle(
                          fontSize: BulkaTypeScale.titleSmall,
                          color: scheme.onSurface,
                        ),
                      ),
                      subtitle: location.address.trim().isEmpty
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                location.address,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.mutedText,
                                  fontSize: BulkaTypeScale.bodySmall,
                                ),
                              ),
                            ),
                      trailing: meters.isFinite
                          ? Text(
                              label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : const Icon(
                              Icons.chevron_right_rounded,
                              color: _almond,
                            ),
                      onTap: () => unawaited(_onLocationTapped(location)),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _LocationsState extends StatelessWidget {
  const _LocationsState({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: _caramel),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontFamily: _headingFont,
                fontSize: BulkaTypeScale.title,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
