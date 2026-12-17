part of '../main.dart';

bool _isDeliveryAddressBranch(BakeryLocation location) {
  final latitude = location.latitude;
  final longitude = location.longitude;
  return location.active &&
      location.deliveryEnabled &&
      location.city.trim().isNotEmpty &&
      latitude != null &&
      longitude != null &&
      latitude.isFinite &&
      longitude.isFinite &&
      (latitude != 0 || longitude != 0) &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}

class AddressMapScreen extends StatefulWidget {
  const AddressMapScreen({
    this.api,
    this.initialAddress,
    this.initialCity,
    this.initialLatitude,
    this.initialLongitude,
    super.key,
  });

  final BulkaApiClient? api;
  final DeliveryAddress? initialAddress;
  final String? initialCity;
  final double? initialLatitude;
  final double? initialLongitude;

  @override
  State<AddressMapScreen> createState() => _AddressMapScreenState();
}

class _AddressMapScreenState extends State<AddressMapScreen> {
  static const _defaultPoint = LatLng(43.65, 51.16);

  late final BulkaApiClient _api;
  late final _LiveRefresh _live;
  final _formKey = GlobalKey<FormState>();
  final _mapController = YandexMapController();
  final _titleController = TextEditingController();
  final _houseController = TextEditingController();
  final _entranceController = TextEditingController();
  final _floorController = TextEditingController();
  final _apartmentController = TextEditingController();
  final _commentController = TextEditingController();
  final _searchController = TextEditingController();
  late LatLng _point;
  late LatLng _mapCenter;
  double _zoom = 14.5;
  List<BakeryLocation> _locations = const [];
  String _address = '';
  late String _city;
  late bool _hasPreferredCenter;
  bool _addressResolved = false;
  bool _pointOutsideCity = false;
  bool _streetManuallyEdited = false;
  bool _resolving = false;
  bool _locating = false;
  bool _pointSelected = false;
  bool _locationsLoaded = false;
  bool _locationsFailed = false;
  Timer? _searchDebounce;
  Timer? _reverseDebounce;
  int _reverseRevision = 0;
  int _searchRevision = 0;
  bool _searching = false;
  List<Map<String, dynamic>> _searchResults = const [];
  String? _searchError;

  List<String> get _deliveryCities =>
      _locations
          .map((location) => location.city.trim())
          .where((city) => city.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  @override
  void initState() {
    super.initState();
    _streetFocus.addListener(_refreshSearchFocus);
    _api = widget.api ?? BulkaApiClient();
    _live = _LiveRefresh(
      _api,
      {'locations'},
      _loadLocations,
      busy: () => !_locationsLoaded,
    );
    final initialAddress = widget.initialAddress;
    _details = _openedPlaces = initialAddress != null;
    final latitude =
        initialAddress?.location.latitude ?? widget.initialLatitude;
    final longitude =
        initialAddress?.location.longitude ?? widget.initialLongitude;
    _hasPreferredCenter =
        latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite &&
        (latitude != 0 || longitude != 0) &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;
    _point = _hasPreferredCenter
        ? LatLng(latitude!, longitude!)
        : _defaultPoint;
    _mapCenter = _point;
    final initialCity =
        initialAddress?.location.city.trim() ??
        widget.initialCity?.trim() ??
        '';
    _city = initialCity.isEmpty ? 'Актау' : initialCity;
    // A new address starts empty. "Дом" is a hint, not customer data that
    // must be selected and deleted before typing a custom address name.
    _titleController.text = initialAddress?.title ?? '';
    _houseController.text = initialAddress?.house ?? '';
    _entranceController.text = initialAddress?.entrance ?? '';
    _floorController.text = initialAddress?.floor ?? '';
    _apartmentController.text = initialAddress?.apartment ?? '';
    _commentController.text = initialAddress?.courierComment ?? '';
    _address = initialAddress?.location.address ?? 'map_select_point'.tr;
    _searchController.text = initialAddress?.location.address ?? '';
    _addressResolved = initialAddress != null && _hasPreferredCenter;
    _pointSelected = initialAddress != null && _hasPreferredCenter;
    unawaited(_loadLocations());
  }

  Future<void> _loadLocations() async {
    try {
      final locations = (await _api.getFulfillmentLocations())
          .where(_isDeliveryAddressBranch)
          .toList();
      if (mounted) {
        final preferred = locations
            .where(
              (location) =>
                  location.city.trim().toLowerCase() ==
                  _city.trim().toLowerCase(),
            )
            .firstOrNull;
        final center = preferred ?? locations.firstOrNull;
        setState(() {
          _locations = locations;
          _locationsLoaded = true;
          _locationsFailed = false;
          if (!_hasPreferredCenter && !_pointSelected && center != null) {
            _city = center.city.trim();
            _point = LatLng(center.latitude!, center.longitude!);
            _mapCenter = _point;
          }
        });
        if (!_hasPreferredCenter && !_pointSelected && center != null) {
          _mapController.move(_point, _zoom);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _locationsLoaded = true;
          _locationsFailed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _live.dispose();
    if (widget.api == null) _api.dispose();
    _searchDebounce?.cancel();
    _reverseDebounce?.cancel();
    _reverseRevision++;
    _mapController.dispose();
    _nameFocus.dispose();
    _titleController.dispose();
    _houseController.dispose();
    _entranceController.dispose();
    _floorController.dispose();
    _apartmentController.dispose();
    _commentController.dispose();
    _streetFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _goToMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      if (!kIsWeb) {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled()
            .timeout(const Duration(seconds: 3), onTimeout: () => false);
        if (!serviceEnabled) {
          _showLocationError('geo_disabled'.tr);
          return;
        }

        var permission = await Geolocator.checkPermission().timeout(
          const Duration(seconds: 3),
          onTimeout: () => LocationPermission.denied,
        );
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission().timeout(
            const Duration(seconds: 8),
            onTimeout: () => LocationPermission.denied,
          );
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          _showLocationError('geo_permission'.tr);
          return;
        }
      }

      final locationSettings = kIsWeb
          ? WebSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              maximumAge: Duration.zero,
              timeLimit: const Duration(seconds: 15),
            )
          : const LocationSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              timeLimit: Duration(seconds: 15),
            );
      final position = await Geolocator.getCurrentPosition(
        locationSettings: locationSettings,
      ).timeout(const Duration(seconds: 16));
      if (!mounted) return;
      _applyPosition(position);
    } on PermissionDeniedException {
      _showLocationError('geo_permission'.tr);
    } on TimeoutException {
      _showLocationError('geo_timeout'.tr);
    } catch (_) {
      _showLocationError('geo_failed'.tr);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _applyPosition(Position position) {
    final point = LatLng(position.latitude, position.longitude);
    _moveMap(point, 16);
    _setPoint(point);
    if (position.accuracy > 250) {
      _showLocationError(
        'geo_low_accuracy'.trArgs({'meters': position.accuracy.round()}),
      );
    }
  }

  void _showLocationError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      bulkaSnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin:
            widget.initialAddress == null &&
                MediaQuery.sizeOf(context).height -
                        MediaQuery.viewInsetsOf(context).bottom >
                    390
            ? const EdgeInsets.fromLTRB(16, 0, 16, 90)
            : null,
      ),
    );
  }

  void _searchAddress(String query) {
    _searchDebounce?.cancel();
    final revision = ++_searchRevision;
    final normalized = query.trim();
    setState(() {
      _streetManuallyEdited = normalized.isNotEmpty;
      _searchResults = const [];
      _searchError = null;
      _searching = normalized.length >= 3;
    });
    if (normalized.length < 3) return;
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final results = await _api.searchDeliveryAddress(
          normalized,
          city: _city,
        );
        if (!mounted || revision != _searchRevision) return;
        setState(() {
          _searchResults = results;
          _searching = false;
          if (results.isEmpty) _searchError = 'map_search_not_found'.tr;
        });
      } catch (_) {
        if (!mounted || revision != _searchRevision) return;
        setState(() {
          _searching = false;
          _searchError = 'map_search_failed'.tr;
        });
      }
    });
  }

  void _selectSearchResult(Map<String, dynamic> result) {
    final latitude = _asDouble(result['latitude']);
    final longitude = _asDouble(result['longitude']);
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180 ||
        (latitude == 0 && longitude == 0)) {
      return;
    }
    _searchDebounce?.cancel();
    _searchRevision++;
    _searchController.clear();
    setState(() {
      _streetManuallyEdited = false;
      _searchResults = const [];
      _searchError = null;
      _searching = false;
    });
    final point = LatLng(latitude, longitude);
    _moveMap(point, 16);
    _setPoint(
      point,
      knownAddress: _asString(result['address'] ?? result['displayName']),
      knownCity: _asString(result['city']),
    );
  }

  void _selectDeliveryCity(String city) {
    if (city == _city) return;
    final branch = _locations
        .where(
          (location) =>
              location.city.trim().toLowerCase() == city.trim().toLowerCase(),
        )
        .firstOrNull;
    if (branch == null) return;
    _searchDebounce?.cancel();
    _searchRevision++;
    _reverseDebounce?.cancel();
    _reverseRevision++;
    _searchController.clear();
    setState(() {
      _city = city;
      _pointSelected = false;
      _addressResolved = false;
      _pointOutsideCity = false;
      _streetManuallyEdited = false;
      _resolving = false;
      _address = 'map_select_point'.tr;
      _searchResults = const [];
      _searchError = null;
      _searching = false;
    });
    _moveMap(LatLng(branch.latitude!, branch.longitude!), 14.5);
  }

  void _moveMap(LatLng point, double zoom) {
    if (!mounted) return;
    setState(() {
      _point = point;
      _mapCenter = point;
      _zoom = zoom;
    });
    _mapController.move(point, zoom, selected: _pointSelected ? point : null);
  }

  void _zoomBy(double delta) {
    final nextZoom = (_zoom + delta).clamp(11.0, 18.0);
    setState(() => _zoom = nextZoom);
    _mapController.zoomBy(delta);
  }

  Future<void> _reverseGeocode(LatLng point, int revision) async {
    try {
      final result = await _api
          .reverseDeliveryAddress(
            latitude: point.latitude,
            longitude: point.longitude,
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted || revision != _reverseRevision) return;
      final nextAddress = _cleanAddress(
        _asString(result['address'] ?? result['displayName']).trim(),
      );
      final resolvedCity = _asString(result['city']).trim();
      final outsideCity =
          resolvedCity.isNotEmpty &&
          resolvedCity.toLowerCase() != _city.trim().toLowerCase();
      setState(() {
        _address = nextAddress.isEmpty ? 'map_selected_point'.tr : nextAddress;
        _addressResolved = nextAddress.isNotEmpty && !outsideCity;
        _pointOutsideCity = outsideCity;
        if (!_streetManuallyEdited && _addressResolved) {
          _searchController.text = nextAddress;
        }
      });
      if (outsideCity) {
        _showLocationError('map_delivery_unavailable'.tr);
      }
    } catch (_) {
      if (!mounted || revision != _reverseRevision) return;
      setState(() {
        _address = 'map_selected_point'.tr;
        _addressResolved = false;
      });
    } finally {
      if (mounted && revision == _reverseRevision) {
        setState(() => _resolving = false);
      }
    }
  }

  void _setPoint(LatLng point, {String? knownAddress, String? knownCity}) {
    if (!_validPoint(point)) return;
    _reverseDebounce?.cancel();
    final revision = ++_reverseRevision;
    final address = knownAddress?.trim() ?? '';
    final city = knownCity?.trim() ?? '';
    final outsideCity =
        city.isNotEmpty && city.toLowerCase() != _city.trim().toLowerCase();
    setState(() {
      _point = point;
      _mapCenter = point;
      _address = address.isEmpty ? 'map_resolving'.tr : _cleanAddress(address);
      _addressResolved = address.isNotEmpty && !outsideCity;
      _pointSelected = true;
      _pointOutsideCity = outsideCity;
      _resolving = address.isEmpty;
      if (!_streetManuallyEdited) {
        _searchController.text = _addressResolved ? _address : '';
      }
    });
    _mapController.move(point, _zoom, selected: point);
    if (address.isNotEmpty) {
      if (outsideCity) _showLocationError('map_delivery_unavailable'.tr);
      return;
    }
    _reverseDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_reverseGeocode(point, revision));
    });
  }

  bool _validPoint(LatLng point) =>
      point.latitude.isFinite &&
      point.longitude.isFinite &&
      point.latitude >= -90 &&
      point.latitude <= 90 &&
      point.longitude >= -180 &&
      point.longitude <= 180 &&
      (point.latitude != 0 || point.longitude != 0);

  String get _manualStreet =>
      _streetManuallyEdited ? _searchController.text.trim() : '';

  DeliveryLocation _selectedLocation() {
    return DeliveryLocation(
      city: _city,
      address: _manualStreet.isNotEmpty ? _manualStreet : _address,
      latitude: _point.latitude,
      longitude: _point.longitude,
    );
  }

  String? _requiredField(String? value) {
    if ((value ?? '').trim().isEmpty) return 'required_field'.tr;
    return null;
  }

  String? _emptyToNull(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _saveAddress() {
    // Let missing house/name fields show their normal errors while the optional
    // address lookup is still running for a genuinely chosen delivery point.
    if (_canSavePoint && !validateBulkaForm(_formKey)) return;
    if (!_canConfirm) {
      final message = !_pointSelected || !_validPoint(_point)
          ? 'map_select_point'.tr
          : !_locationsLoaded
          ? 'map_delivery_checking'.tr
          : _locationsFailed
          ? 'map_delivery_check_failed'.tr
          : _pointOutsideCity || _deliveryMatch == null
          ? 'map_delivery_unavailable'.tr
          : 'map_search_not_found'.tr;
      _showLocationError(message);
      return;
    }
    Navigator.of(context).pop(
      DeliveryAddress(
        id:
            widget.initialAddress?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        title: _titleController.text.trim(),
        location: _selectedLocation(),
        house: _houseController.text.trim(),
        entrance: _emptyToNull(_entranceController.text),
        floor: _emptyToNull(_floorController.text),
        apartment: _emptyToNull(_apartmentController.text),
        courierComment: _emptyToNull(_commentController.text),
        isDefault: widget.initialAddress?.isDefault ?? false,
      ),
    );
  }

  ({BakeryLocation branch, double distanceKm})? get _deliveryMatch {
    if (!_pointSelected || !_locationsLoaded || _locationsFailed) return null;
    final matches = <({BakeryLocation branch, double distanceKm})>[];
    for (final location in _locations) {
      final latitude = location.latitude;
      final longitude = location.longitude;
      if (!location.active ||
          !location.deliveryEnabled ||
          location.city.trim().toLowerCase() != _city.trim().toLowerCase() ||
          latitude == null ||
          longitude == null) {
        continue;
      }
      final distance = distanceBetweenCoordinatesKm(
        firstLatitude: latitude,
        firstLongitude: longitude,
        secondLatitude: _point.latitude,
        secondLongitude: _point.longitude,
      );
      matches.add((branch: location, distanceKm: distance));
    }
    matches.sort(
      (first, second) => first.distanceKm.compareTo(second.distanceKm),
    );
    return matches.isEmpty ? null : matches.first;
  }

  bool get _canSavePoint =>
      _pointSelected &&
      _validPoint(_point) &&
      !_pointOutsideCity &&
      _locationsLoaded &&
      !_locationsFailed &&
      _deliveryMatch != null;

  bool get _canConfirm =>
      _canSavePoint &&
      _searchController.text.trim().length >= 3 &&
      (_streetManuallyEdited || (_addressResolved && !_resolving));

  void _refreshSearchFocus() {
    if (mounted) setState(() {});
  }

  bool _details = false;
  final _streetFocus = FocusNode();
  bool _openedPlaces = false;
  final _nameFocus = FocusNode();
  Widget _tags(bool kk) {
    final titles = kk ? ['Үй', 'Жұмыс', 'Басқа'] : ['Дом', 'Работа', 'Другое'];
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _titleController,
      builder: (_, value, child) {
        final active = titles.take(2).toList().indexOf(value.text.trim());
        return Row(
          children: List.generate(3, (i) {
            final selected = i == (active < 0 ? 2 : active);
            final color = selected ? Colors.white : const Color(0xff502610);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == 2 ? 0 : 6),
                child: Semantics(
                  selected: selected,
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(27),
                    onTap: () {
                      if (i == 2) {
                        if (active >= 0) _titleController.clear();
                        _nameFocus.requestFocus();
                      } else {
                        _nameFocus.unfocus();
                        _titleController.text = titles[i];
                      }
                    },
                    child: AnimatedContainer(
                      duration: BulkaMotion.duration(
                        context,
                        const Duration(milliseconds: 200),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xff522710)
                            : const Color(0xfff8f4ed),
                        borderRadius: BorderRadius.circular(27),
                      ),
                      child: Column(
                        children: [
                          if (i == 2)
                            Icon(
                              Icons.location_on_outlined,
                              size: 24,
                              color: color,
                            )
                          else
                            CustomPaint(
                              size: const Size.square(24),
                              painter: _PlaceOutline(i, color),
                            ),
                          const SizedBox(height: 7),
                          Text(
                            titles[i],
                            style: TextStyle(
                              fontSize: 12,
                              color: color,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }

  List<Widget> _addressFields(bool compact, {Widget? place}) => [
    _BulkaTextField(
      soft: place != null,
      label: 'address_title_label'.tr,
      controller: _titleController,
      focus: place == null ? null : _nameFocus,
      validator: _requiredField,
      hintText: 'house_label'.tr,
    ),
    SizedBox(height: compact ? 8 : 10),
    if (place != null) ...[place, const SizedBox(height: 14)],
    LayoutBuilder(
      builder: (context, fieldConstraints) {
        final twoColumns =
            place != null || MediaQuery.textScalerOf(context).scale(1) > 1.15;
        final width = twoColumns
            ? (fieldConstraints.maxWidth - 8) / 2
            : (fieldConstraints.maxWidth - 24) / 4;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: width,
              child: _BulkaTextField(
                soft: place != null,
                label: 'house_label'.tr,
                controller: _houseController,
                validator: _requiredField,
                compact: true,
                hintText: '—',
              ),
            ),
            SizedBox(
              width: width,
              child: _BulkaTextField(
                soft: place != null,
                label: 'entrance_label'.tr,
                controller: _entranceController,
                keyboardType: TextInputType.number,
                compact: true,
                hintText: '—',
              ),
            ),
            SizedBox(
              width: width,
              child: _BulkaTextField(
                soft: place != null,
                label: 'floor_label'.tr,
                controller: _floorController,
                keyboardType: TextInputType.number,
                compact: true,
                hintText: '—',
              ),
            ),
            SizedBox(
              width: width,
              child: _BulkaTextField(
                soft: place != null,
                label: 'apartment_label'.tr,
                controller: _apartmentController,
                compact: true,
                hintText: '—',
              ),
            ),
          ],
        );
      },
    ),
    SizedBox(height: compact ? 8 : 10),
    _BulkaTextField(
      soft: place != null,
      label: 'courier_comment_label'.tr,
      controller: _commentController,
      minLines: place != null
          ? 2
          : compact
          ? 1
          : 2,
      maxLines: 2,
    ),
  ];
  void _toggleDetails(bool value) {
    FocusScope.of(context).unfocus();
    if (value && !_openedPlaces) {
      _openedPlaces = true;
      if (_titleController.text.isEmpty) {
        _titleController.text = AppLang.current == 'kk' ? 'Үй' : 'Дом';
      }
    }
    setState(() => _details = value);
  }

  Widget _addressEditor(BuildContext context) {
    const ink = Color(0xff502610);
    final kk = AppLang.current == 'kk';
    final showResults =
        !_details &&
        _streetFocus.hasFocus &&
        (_searching || _searchError != null || _searchResults.isNotEmpty);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    );
    final action = kk ? 'Мекенжайды нақтылау' : 'Уточнить адрес';
    final caption = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _searchController,
      builder: (_, v, child) => Text(
        v.text.trim().isEmpty ? _address : v.text.trim(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
    );
    Widget button(String label, VoidCallback callback) => Padding(
      padding: const EdgeInsets.fromLTRB(17, 10, 17, 18),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xffffda76), Color(0xffffb917)],
          ),
          borderRadius: BorderRadius.circular(28),
        ),
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: ink,
            minimumSize: const Size.fromHeight(53),
            shape: const StadiumBorder(),
          ),
          onPressed: callback,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.arrow_forward_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_details,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _details) _toggleDetails(false);
      },
      child: Scaffold(
        backgroundColor: _details ? const Color(0xff9e9e9e) : Colors.white,
        body: SafeArea(
          child: ColoredBox(
            color: Colors.white,
            child: LayoutBuilder(
              builder: (context, size) {
                final short =
                    size.maxHeight < 440 ||
                    MediaQuery.viewInsetsOf(context).bottom > 0;
                return Stack(
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: short ? 0 : 9,
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'back_tooltip'.tr,
                                onPressed: () => Navigator.pop(context),
                                icon: const CircleAvatar(
                                  backgroundColor: Color(0xfffffaf0),
                                  radius: 18,
                                  child: Icon(
                                    Icons.arrow_back_rounded,
                                    color: ink,
                                    size: 20,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  (widget.initialAddress == null
                                          ? 'delivery_address_title'
                                          : 'edit_address_title')
                                      .tr,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'close_tooltip'.tr,
                                onPressed: () => Navigator.pop(context),
                                icon: const CircleAvatar(
                                  backgroundColor: Color(0xfffffaf0),
                                  radius: 18,
                                  child: Icon(
                                    Icons.close_rounded,
                                    color: ink,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              LayoutBuilder(
                                builder: (context, bounds) => Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    YandexMapView(
                                      controller: _mapController,
                                      interactive: !_details && !showResults,
                                      center: _mapCenter,
                                      selectedPoint: _pointSelected
                                          ? _point
                                          : null,
                                      zoom: _zoom,
                                      branches: const [],
                                      semanticLabel: 'map_select_point'.tr,
                                      unavailableLabel: 'map_unavailable'.tr,
                                      onCameraChanged: (center, zoom) {
                                        if (_validPoint(center)) {
                                          _mapCenter = center;
                                        }
                                        if (zoom.isFinite) _zoom = zoom;
                                      },
                                      onTap: _setPoint,
                                    ),

                                    if (!kIsWeb &&
                                        bounds.maxHeight > 200 &&
                                        !showResults)
                                      Positioned(
                                        right: 16,
                                        bottom: bounds.maxHeight >= 310 ? 76 : 12,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _MapRoundButton(
                                              icon: Icons.add_rounded,
                                              tooltip: 'map_zoom_in'.tr,
                                              onTap: () => _zoomBy(1),
                                            ),
                                            const SizedBox(height: 9),
                                            _MapRoundButton(
                                              icon: Icons.remove_rounded,
                                              tooltip: 'map_zoom_out'.tr,
                                              onTap: () => _zoomBy(-1),
                                            ),
                                            const SizedBox(height: 9),
                                            _MapRoundButton(
                                              icon: Icons.near_me_outlined,
                                              tooltip: 'map_my_location'.tr,
                                              filled: true,
                                              loading: _locating,
                                              onTap: _goToMyLocation,
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      12,
                                      14,
                                      8,
                                    ),
                                    child: Stack(
                                      children: [
                                        if (kIsWeb)
                                          Positioned.fill(
                                            child: IgnorePointer(
                                              child:
                                                  HtmlElementView.fromTagName(
                                                    tagName: 'div',
                                                    isVisible: false,
                                                  ),
                                            ),
                                          ),
                                        Row(
                                          children: [
                                            SizedBox(
                                              width: min(
                                                114.0,
                                                size.maxWidth * .32,
                                              ),
                                              child: Semantics(
                                                label: 'delivery_city_label'.tr,
                                                child: DropdownButtonFormField<String>(
                                                  key: const ValueKey(
                                                    'delivery-address-city',
                                                  ),
                                                  isExpanded: true,
                                                  style: const TextStyle(
                                                    fontFamily: 'Montserrat',
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14,
                                                    color: ink,
                                                  ),
                                                  initialValue:
                                                      _deliveryCities.contains(
                                                        _city,
                                                      )
                                                      ? _city
                                                      : null,
                                                  decoration: InputDecoration(
                                                    filled: true,
                                                    fillColor: Colors.white,
                                                    contentPadding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 11,
                                                        ),
                                                    border: border,
                                                    enabledBorder: border,
                                                  ),
                                                  items: _deliveryCities
                                                      .map(
                                                        (city) =>
                                                            DropdownMenuItem(
                                                              value: city,
                                                              child: Text(city),
                                                            ),
                                                      )
                                                      .toList(),
                                                  onChanged:
                                                      _deliveryCities.isNotEmpty
                                                      ? (city) {
                                                          if (city != null) {
                                                            _selectDeliveryCity(
                                                              city,
                                                            );
                                                          }
                                                        }
                                                      : null,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: TextField(
                                                key: const ValueKey(
                                                  'delivery-address-search',
                                                ),
                                                controller: _searchController,
                                                focusNode: _streetFocus,
                                                onChanged: _searchAddress,
                                                textInputAction:
                                                    TextInputAction.search,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: ink,
                                                ),
                                                decoration: InputDecoration(
                                                  hintText:
                                                      'delivery_street_search'
                                                          .tr,
                                                  hintStyle: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                  prefixIcon: const Icon(
                                                    Icons.search_rounded,
                                                    size: 20,
                                                    color: ink,
                                                  ),
                                                  prefixIconConstraints:
                                                      const BoxConstraints(
                                                        minWidth: 34,
                                                      ),
                                                  filled: true,
                                                  fillColor: Colors.white,
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 15,
                                                        horizontal: 6,
                                                      ),
                                                  enabledBorder: border,
                                                  focusedBorder: border,
                                                  border: border,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (showResults)
                                    Expanded(
                                      child: Material(
                                        color: Colors.white,
                                        child: ListView(
                                          padding: EdgeInsets.zero,
                                          children: [
                                            if (_searching)
                                              const LinearProgressIndicator(),
                                            if (_searchError != null)
                                              ListTile(
                                                title: Text(_searchError!),
                                              ),
                                            for (final result in _searchResults)
                                              ListTile(
                                                key: ValueKey(
                                                  'delivery-search-result-${result['latitude']}-${result['longitude']}',
                                                ),
                                                leading: const Icon(
                                                  Icons.location_on_outlined,
                                                ),
                                                title: Text(
                                                  _asString(
                                                    result['displayName'] ??
                                                        result['address'],
                                                  ),
                                                ),
                                                onTap: () {
                                                  _streetFocus.unfocus();
                                                  _selectSearchResult(result);
                                                },
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (!short && !showResults) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                            child: InkWell(
                              onTap: () => _streetFocus.requestFocus(),
                              child: Row(
                                children: [
                                  const CircleAvatar(
                                    radius: 18,
                                    backgroundColor: Color(0xfffff0c6),
                                    child: Icon(
                                      Icons.location_on_outlined,
                                      color: ink,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _city,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xff866855),
                                          ),
                                        ),
                                        caption,
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: const Color(0xfff8f4ee),
                                foregroundColor: ink,
                                minimumSize: const Size.fromHeight(46),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () => _toggleDetails(true),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      kk
                                          ? 'Пәтер және жеткізу мәліметтері'
                                          : 'Квартира и детали доставки',
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (!short ||
                            (!_streetFocus.hasFocus && size.maxHeight > 250))
                          button(action, () => _toggleDetails(true)),
                      ],
                    ),
                    if (_details)
                      Positioned.fill(
                        child: Material(
                          color: Colors.black38,
                          child: Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              Positioned.fill(
                                child: GestureDetector(
                                  onTap: () => _toggleDetails(false),
                                ),
                              ),
                              TweenAnimationBuilder<double>(
                                tween: Tween(begin: 1, end: 0),
                                duration: BulkaMotion.duration(
                                  context,
                                  const Duration(milliseconds: 280),
                                ),
                                curve: Curves.easeOutCubic,
                                builder: (_, v, child) => FractionalTranslation(
                                  translation: Offset(0, v),
                                  child: child,
                                ),
                                child: Material(
                                  color: const Color(0xfffffcf7),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(26),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: size.maxHeight * .98,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            18,
                                            6,
                                            6,
                                            0,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  kk
                                                      ? 'Менің орындарым'
                                                      : 'Мои места',
                                                  style: const TextStyle(
                                                    fontSize: 19,
                                                    fontWeight: FontWeight.w700,
                                                    color: ink,
                                                  ),
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'close_tooltip'.tr,
                                                onPressed: () =>
                                                    _toggleDetails(false),
                                                icon: const Icon(
                                                  Icons.close_rounded,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Flexible(
                                          child: Form(
                                            key: _formKey,
                                            child: SingleChildScrollView(
                                              key: const ValueKey(
                                                'delivery-address-form',
                                              ),
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    18,
                                                    6,
                                                    18,
                                                    10,
                                                  ),
                                              child: Column(
                                                children: [
                                                  _tags(kk),
                                                  const SizedBox(height: 14),
                                                  ..._addressFields(
                                                    short,
                                                    place: InkWell(
                                                      onTap: () =>
                                                          _toggleDetails(false),
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              vertical: 14,
                                                            ),
                                                        decoration:
                                                            const BoxDecoration(
                                                              border: Border(
                                                                bottom: BorderSide(
                                                                  color: Color(
                                                                    0xffebdecb,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                        child: Row(
                                                          children: [
                                                            const Icon(
                                                              Icons
                                                                  .location_on_outlined,
                                                              size: 20,
                                                            ),
                                                            const SizedBox(
                                                              width: 8,
                                                            ),
                                                            Expanded(
                                                              child: Text(
                                                                localDeliveryLine(_searchController.text.trim().isEmpty ? _address : _searchController.text).isEmpty
 ? _st('Точка на карте', 'Картадағы нүкте')
 : localDeliveryLine(_searchController.text.trim().isEmpty ? _address : _searchController.text),
 maxLines: 2,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: const TextStyle(
                                                                  fontSize: 13,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: ink,
                                                                ),
                                                              ),
                                                            ),
                                                            const Icon(
                                                              Icons
                                                                  .arrow_forward_rounded,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        button(
                                          (widget.initialAddress != null
                                                  ? 'update_address_btn'
                                                  : _api.isAuthenticated
                                                  ? 'save_address_btn'
                                                  : 'guest_address_use_action')
                                              .tr,
                                          _saveAddress,
                                        ),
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
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _addressEditor(context);
}

class _PlaceOutline extends CustomPainter {
  const _PlaceOutline(this.index, this.color);
  final int index;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (index == 0) {
      path
        ..moveTo(3, 10)
        ..lineTo(12, 3)
        ..lineTo(21, 10)
        ..lineTo(21, 21)
        ..lineTo(15, 21)
        ..lineTo(15, 14)
        ..lineTo(9, 14)
        ..lineTo(9, 21)
        ..lineTo(3, 21)
        ..close();
    } else {
      path
        ..moveTo(2, 21)
        ..lineTo(22, 21)
        ..moveTo(5, 21)
        ..lineTo(5, 3)
        ..lineTo(15, 3)
        ..lineTo(15, 21)
        ..moveTo(15, 9)
        ..lineTo(20, 9)
        ..lineTo(20, 21)
        ..moveTo(9, 7)
        ..lineTo(11, 7)
        ..moveTo(9, 11)
        ..lineTo(11, 11);
    }
    canvas.drawPath(path, pen);
  }

  @override
  bool shouldRepaint(_PlaceOutline oldDelegate) =>
      index != oldDelegate.index || color != oldDelegate.color;
}

class _MapRoundButton extends StatelessWidget {
  const _MapRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    const brown = Color(0xFF532814);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: filled ? brown : Colors.white,
        shape: const CircleBorder(),
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.16),
        child: InkWell(
          onTap: loading
              ? null
              : () {
                  BulkaMotion.selection();
                  onTap();
                },
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: filled ? 58 : 50,
            height: filled ? 58 : 50,
            child: loading
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: filled ? Colors.white : brown,
                    ),
                  )
                : Icon(
                    icon,
                    color: filled ? Colors.white : brown,
                    size: 25,
                  ),
          ),
        ),
      ),
    );
  }
}

class _BulkaTextField extends StatelessWidget {
  const _BulkaTextField({
    required this.label,
    required this.controller,
    this.validator,
    this.keyboardType,
    this.minLines = 1,
    this.maxLines = 1,
    this.compact = false,
    this.soft = false,
    this.focus,
    this.hintText,
  });

  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final int minLines;
  final int maxLines;
  final bool compact, soft;
  final FocusNode? focus;
  final String? hintText;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 2,
          softWrap: true,
          overflow: TextOverflow.visible,
          style: TextStyle(
            color: scheme.onSurface,
            fontFamily: _headingFont,
            fontSize: soft
                ? 12
                : compact
                ? 12.5
                : 16,
            height: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          focusNode: focus,
          controller: controller,
          validator: validator,
          keyboardType: keyboardType,
          minLines: minLines,
          maxLines: maxLines,
          textInputAction: maxLines > 1
              ? TextInputAction.newline
              : TextInputAction.next,
          scrollPadding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom + 120,
          ),
          style: const TextStyle(
            fontSize: BulkaTypeScale.body,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hintText ?? 'input_hint'.tr,
            hintStyle: TextStyle(
              color: colors.mutedText,
              fontSize: compact ? 13 : 15,
              fontWeight: FontWeight.w500,
            ),
            filled: true,
            fillColor: soft ? const Color(0xfff8f4ed) : Colors.white,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: soft
                  ? 14
                  : compact
                  ? 8
                  : 16,
              vertical: compact ? 12 : (maxLines > 1 ? 13 : 15),
            ),
            errorMaxLines: 3,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(BulkaRadii.control),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(BulkaRadii.control),
              borderSide: BorderSide(
                color: soft ? Colors.transparent : colors.cardBorder,
                width: BulkaStrokes.hairline,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(BulkaRadii.control),
              borderSide: BorderSide(color: colors.brandGold, width: 1.2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(BulkaRadii.control),
              borderSide: const BorderSide(color: _errorRed),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(BulkaRadii.control),
              borderSide: const BorderSide(color: _errorRed, width: 1.2),
            ),
          ),
        ),
      ],
    );
  }
}

String _cleanAddress(String value) {
  final parts = value
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  return parts.join(', ');
}
