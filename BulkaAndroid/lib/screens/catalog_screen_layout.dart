part of '../main.dart';

extension _CatalogScreenLayout on _CatalogScreenState {
  Widget _buildCatalogScreen(BuildContext context, double contentExtent) {
    final scheme = Theme.of(context).colorScheme;
    final products = _filteredProducts;
    final needsBakery = _menuScopeReady && _selectedBakeryId.isEmpty;
    final catalogBackground = needsBakery && _orderType == 'pickup'
        ? const Color(0xfffffcf6)
        : _storefrontBackground;
    final hasSearch = _searchQuery.trim().isNotEmpty;
    final grouped = !hasSearch && !_favoritesOnly;
    final feed = _prepareCatalogFeed(products, contentExtent, grouped: grouped);
    final showCategories =
        !_isLoading &&
        !needsBakery &&
        grouped &&
        feed.categoryOffsets.isNotEmpty;
    final reserveCategories =
        !needsBakery && grouped && (_isLoading || showCategories);
    _catalogHeaderExtent = _catalogToolsHeight(reserveCategories);
    final favoritesEmpty = _favoritesOnly && !hasSearch && !_filterActive;
    final canReset = hasSearch || _favoritesOnly || _filterActive;

    if (_hasMore) _scheduleCatalogScrollSync();
    final catalog = RefreshIndicator(
      color: _bulkaYellow,
      onRefresh: _loadMenu,
      child: CustomScrollView(
        key: const ValueKey('catalog-products-list'),
        controller: _catalogScrollController,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPersistentHeader(
            pinned: true,
            delegate: _CatalogToolsHeaderDelegate(
              backgroundColor: catalogBackground,
              height: _catalogHeaderExtent,
              child: _buildCatalogToolsHeader(
                showCategorySelector: showCategories,
                loadingCategories: reserveCategories && !showCategories,
              ),
            ),
          ),

          if ((hasSearch || _favoritesOnly) &&
              !(hasSearch &&
                  products.isEmpty &&
                  !_isLoading &&
                  _loadError == null &&
                  !needsBakery))
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Semantics(
                  header: true,
                  child: Text(
                    hasSearch
                        ? 'catalog_search_results'.tr
                        : 'catalog_favorites'.tr,
                    style: TextStyle(
                      fontFamily: _descriptionFont,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          if (needsBakery && _orderType == 'pickup')
            SliverLayoutBuilder(
              builder: (context, constraints) {
                final height =
                    constraints.viewportMainAxisExtent -
                    constraints.precedingScrollExtent -
                    _catalogContentBottomInset(context);
                return SliverToBoxAdapter(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: max(0.0, height)),
                    child: _NearbyPickup(
                      key: const ValueKey('catalog-select-bakery-state'),
                      height: height,
                      onSelect: (origin) =>
                          _selectFulfillmentSource(origin: origin),
                    ),
                  ),
                );
              },
            )
          else if (needsBakery)
            SliverToBoxAdapter(
              child: _CatalogMessageState(
                key: const ValueKey('catalog-select-bakery-state'),
                title: 'catalog_select_bakery_title'.tr,
                subtitle: 'catalog_sub'.tr,
                actionLabel: 'catalog_action'.tr,
                actionIcon: Icons.location_on_outlined,
                onAction: _selectFulfillmentSource,
              ),
            )
          else if (_isLoading)
            const SliverToBoxAdapter(child: _CatalogSkeletonCatalog())
          else if (_loadError != null)
            SliverToBoxAdapter(
              child: _CatalogMessageState(
                icon: Icons.cloud_off_rounded,
                title: 'catalog_load_failed'.tr,
                subtitle: 'error_network'.tr,
                actionLabel: 'catalog_retry'.tr,
                onAction: _loadMenu,
              ),
            )
          else if (_needsFullMenu && _hasMore && !_usingCachedMenu)
            const SliverToBoxAdapter(child: SizedBox.shrink())
          else if (products.isEmpty && hasSearch)
            SliverToBoxAdapter(
              child: _CrumbSearch(
                filtered:
                    (_filterActive || _favoritesOnly) &&
                    rankCatalogProducts(_allProducts, _searchQuery).isNotEmpty,
                onReset: () {
                  FocusScope.of(context).unfocus();
                  if ((_filterActive || _favoritesOnly) &&
                      rankCatalogProducts(
                        _allProducts,
                        _searchQuery,
                      ).isNotEmpty) {
                    _resetCatalogFilters(keepQuery: true);
                  } else {
                    _resetCatalogFilters();
                  }
                },
              ),
            )
          else if (products.isEmpty)
            SliverToBoxAdapter(
              child: _CatalogMessageState(
                icon: favoritesEmpty
                    ? Icons.favorite_border_rounded
                    : Icons.search_off_rounded,
                title: favoritesEmpty
                    ? 'catalog_favorites_empty'.tr
                    : 'catalog_empty'.tr,
                subtitle: favoritesEmpty
                    ? 'catalog_favorites_empty_hint'.tr
                    : 'catalog_empty_hint'.tr,
                actionLabel: favoritesEmpty
                    ? 'catalog_browse_menu'.tr
                    : canReset
                    ? 'catalog_reset_filters'.tr
                    : null,
                onAction: canReset ? _resetCatalogFilters : null,
              ),
            )
          else
            _buildCatalogFeed(feed),
          if (_hasMore && !_usingCachedMenu && !needsBakery)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: _catalogContentBottomInset(context),
                ),
                child: Center(
                  child: _pageError == null
                      ? const CupertinoActivityIndicator()
                      : TextButton(
                          onPressed: () {
                            _updateCatalogState(() => _pageError = null);
                            unawaited(_nextPage());
                          },
                          child: Text('catalog_retry'.tr),
                        ),
                ),
              ),
            ),
          if (needsBakery ||
              _isLoading ||
              _loadError != null ||
              products.isEmpty)
            SliverToBoxAdapter(
              child: SizedBox(height: _catalogContentBottomInset(context)),
            ),
        ],
      ),
    );
    return Scaffold(
      key: const ValueKey('catalog-root'),
      backgroundColor: catalogBackground,
      body: ColoredBox(
        color: _catalogSun,
        child: SafeArea(
          top: false,
          bottom: false,

          child: ColoredBox(
            color: catalogBackground,
            child: Stack(
              fit: StackFit.expand,
              children: [
                catalog,
                if (showCategories && _waitingForCategory)
                  Positioned(
                    top: _catalogHeaderExtent,
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ColoredBox(
                      color: catalogBackground,
                      child: const SingleChildScrollView(
                        physics: NeverScrollableScrollPhysics(),
                        child: _CatalogSkeletonCatalog(),
                      ),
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

Future<LatLng?> _pickupOrigin(bool Function() current) async {
  if (!kIsWeb) {
    var permission = await Geolocator.checkPermission();
    if (!current()) return null;
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (!current()) return null;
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
  ).timeout(const Duration(seconds: 13));
  return LatLng(position.latitude, position.longitude);
}

class _NearbyPickup extends StatefulWidget {
  const _NearbyPickup({
    super.key,
    required this.height,
    this.cityList,
    required this.onSelect,
  });
  final double height;
  final Widget? cityList;
  bool get cityMode => cityList != null;
  final Future<void> Function(LatLng?) onSelect;
  @override
  State<_NearbyPickup> createState() => _NearbyPickupState();
}

class _NearbyPickupState extends State<_NearbyPickup>
    with SingleTickerProviderStateMixin {
  static const _ink = Color(0xff492413);
  static const _gold = Color(0xffffc53d);
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  int _attempt = 0;
  bool _busy = false;
  bool _active = false;
  String? _message;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.of(context);
    if (!enabled) {
      _attempt++;
      _busy = false;
      _message = null;
    }
    if (!enabled || BulkaMotion.reduced(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
    _active = enabled;
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _nearest() async {
    if (_busy) return;
    final attempt = ++_attempt;
    bool current() =>
        mounted &&
        attempt == _attempt &&
        _active &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    setState(() {
      _busy = true;
      _message = null;
    });
    LatLng? origin;
    try {
      origin = await _pickupOrigin(current);
    } catch (error) {
      if (current()) {
        _message = error is PermissionDeniedException
            ? 'nearby_pickup_denied'
            : 'geo_failed';
      }
    } finally {
      if (mounted && attempt == _attempt) {
        setState(() => _busy = false);
      }
    }
    if (current() && origin != null) await widget.onSelect(origin);
  }

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      width: double.infinity,
      child: FilledButton(
        style:
            FilledButton.styleFrom(
              visualDensity: VisualDensity.standard,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              backgroundColor: _gold,
              foregroundColor: _ink,
              disabledBackgroundColor: _gold,
              disabledForegroundColor: _ink,
              minimumSize: const Size(0, 54),
              shape: widget.cityMode
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                    )
                  : const StadiumBorder(),
              textStyle: TextStyle(
                fontFamily: _descriptionFont,
                fontSize: widget.cityMode ? 14 : 15,
                fontWeight: FontWeight.w700,
              ),
            ).copyWith(
              backgroundBuilder: (context, states, child) => widget.cityMode
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(17),
                        gradient: const LinearGradient(
                          colors: [Color(0xffffdf86), Color(0xffffbd12)],
                        ),
                      ),
                      child: child,
                    )
                  : child!,
            ),
        onPressed: _busy ? null : _nearest,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                (_busy ? 'nearby_pickup_busy' : 'nearby_pickup_find').tr,
                textAlign: TextAlign.center,
              ),
            ),
            if (widget.cityMode && !_busy) ...[
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 22),
            ],
          ],
        ),
      ),
    );
    if (widget.cityMode) {
      return Column(
        children: [
          AnimatedBuilder(
            animation: _pulse,
            child: Image.asset(
              'assets/order/pickup-customer.webp',
              height: (widget.height - 464).clamp(125.0, 216.0),
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
            builder: (_, child) => Transform.translate(
              offset: Offset(0, 3 * (cos(2 * pi * _pulse.value) - 1)),
              child: child,
            ),
          ),
          Text(
            _st('За выпечкой!', 'Нан алуға барайық!'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontWeight: FontWeight.w700,
              fontSize: 27,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 27),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
              child: Column(
                children: [
                  button,
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(_message!.tr, textAlign: TextAlign.center),
                      ),
                    ),
                  widget.cityList!,
                ],
              ),
            ),
          ),
        ],
      );
    }
    final size = min(
      (widget.height - 246).clamp(110.0, 260.0),
      MediaQuery.sizeOf(context).width * .74,
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: size,
              child: RepaintBoundary(
                child: CustomPaint(painter: _NearbyRadar(_pulse)),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'nearby_pickup_title'.tr,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 26,
                letterSpacing: -1.17,
                fontWeight: FontWeight.w700,
              ),
            ),
            ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 245),
                  child: Text(
                    (_message ?? 'nearby_pickup_text').tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Color(0xff786357),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 26),
            button,
            ...[
              const SizedBox(height: 6),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: _ink,
                  minimumSize: const Size(0, 46),
                  textStyle: const TextStyle(
                    fontFamily: _descriptionFont,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () {
                  _attempt++;
                  setState(() {
                    _busy = false;
                    _message = null;
                  });
                  widget.onSelect(null);
                },
                child: Text('nearby_pickup_manual'.tr),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NearbyRadar extends CustomPainter {
  _NearbyRadar(this.pulse) : super(repaint: pulse);
  final AnimationController pulse;
  // The prototype uses CSS ease-out, from scale(1) to scale(3.4).
  static const _easeOut = Cubic(0, 0, .58, 1);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = size.center(Offset.zero);
    final unit = min(1.0, s / 170);
    final radius = unit * 30;
    final paint = Paint()
      ..shader = const RadialGradient(
        radius: .495,
        colors: [Color(0xfffff2c8), Color(0x00fff2c8)],
      ).createShader(Offset.zero & size);
    canvas.drawCircle(center, s / 2, paint);
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final (r, c) in const [
      (.5, 0xfff6ecdc),
      (.37, 0xfff0dfbf),
      (.24, 0xfff5d180),
    ]) {
      canvas.drawCircle(center, r * s - .5, paint..color = Color(c));
    }
    if (pulse.isAnimating) {
      final t = _easeOut.transform(pulse.value);
      final scale = 1 + 2.4 * t;
      canvas.drawCircle(
        center,
        (radius + .5) * scale,
        paint
          ..strokeWidth = scale
          ..color = const Color(0xffe0a22b).withValues(alpha: .7 * (1 - t)),
      );
    }
    paint.style = PaintingStyle.fill;
    for (final (x, y, d, c) in const [
      (.26, .19, 9, 0xff492413),
      (.86, .33, 13, 0xfff6ae00),
      (.39, .88, 9, 0xff492413),
      (.74, .06, 9, 0xffffcd58),
      (.59, .72, 9, 0xff492413),
    ]) {
      final r = d * unit / 2;
      canvas.drawCircle(
        Offset(s * x + (x == .86 ? -r : r), s * y + (y > .7 ? -r : r)),
        r,
        paint..color = Color(c),
      );
    }
    canvas.drawCircle(center, radius, paint..color = _NearbyPickupState._gold);
    // Same 24-unit path and rounded stroke as the prototype's SVG.
    canvas.save();
    canvas.translate(center.dx - 16.5 * unit, center.dy - 15 * unit);
    canvas.scale(1.25 * unit);
    final arrow = Path()
      ..moveTo(3, 10.6)
      ..lineTo(21, 3)
      ..lineTo(13.4, 21)
      ..lineTo(11.4, 12.6)
      ..close();
    canvas.drawPath(arrow, paint..color = _NearbyPickupState._ink);
    canvas.drawPath(
      arrow,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NearbyRadar old) =>
      old.pulse != pulse || !pulse.isAnimating;
}

class _CrumbSearch extends StatelessWidget {
  const _CrumbSearch({required this.filtered, required this.onReset});
  final bool filtered;
  final VoidCallback onReset;
  @override
  Widget build(BuildContext context) {
    const ink = Color(0xff502610);
    final kk = AppLang.current == 'kk';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 62, 24, 32),
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            duration: BulkaMotion.duration(
              context,
              const Duration(milliseconds: 950),
            ),
            tween: Tween(begin: 0, end: 1),
            builder: (_, t, child) => Transform.translate(
              offset: Offset(0, -5 * sin(t * pi)),
              child: Transform.rotate(angle: .052 * sin(t * pi), child: child),
            ),
            child: const CustomPaint(
              size: Size(156, 112),
              painter: _CrumbPainter(),
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text(
              kk ? 'Ештеңе табылмады' : 'Ничего не нашли',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ink,
                fontFamily: _headingFont,
                fontSize: 26,
                height: 1.18,
                letterSpacing: -.55,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            filtered
                ? (kk
                      ? 'Сүзгілерсіз сәйкес тауарлар бар. Сүзгілерді алып тастаңыз.'
                      : 'Без фильтров есть совпадения. Попробуйте убрать фильтры.')
                : (kk
                      ? 'Жазылуын тексеріңіз немесе басқа атауды енгізіңіз.'
                      : 'Проверьте написание или попробуйте другое название.'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              height: 1.55,
              color: Color(0xff755d50),
            ),
          ),
          const SizedBox(height: 17),
          FilledButton(
            key: const ValueKey('crumb-search-reset'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xffffc734),
              foregroundColor: ink,
              minimumSize: const Size.fromHeight(48),
              shape: const StadiumBorder(),
            ),
            onPressed: onReset,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    filtered
                        ? 'catalog_reset_filters'.tr
                        : (kk ? 'Мәзірді ашу' : 'Открыть меню'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward_rounded, size: 21),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CrumbPainter extends CustomPainter {
  const _CrumbPainter();
  @override
  void paint(Canvas c, Size size) {
    final pen = Paint()
      ..color = const Color(0xff552710)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint();
    c.drawOval(
      Rect.fromCenter(center: const Offset(78, 96), width: 98, height: 10),
      fill..color = const Color(0xfff8e8cb),
    );
    c.drawCircle(
      const Offset(64, 47),
      41,
      fill..color = const Color(0xffffedbd),
    );
    final handle = Path()
      ..moveTo(89, 65)
      ..lineTo(114, 90)
      ..quadraticBezierTo(124, 95, 125, 84)
      ..lineTo(98, 56)
      ..close();
    c.drawPath(handle, fill..color = const Color(0xffffbd16));
    c.drawPath(handle, pen);
    c.drawCircle(const Offset(70, 42), 32, fill..color = Colors.white);
    c.drawCircle(const Offset(70, 42), 32, pen);
    c.drawPath(
      Path()
        ..moveTo(64, 51)
        ..lineTo(69, 45)
        ..lineTo(74, 51)
        ..close()
        ..moveTo(81, 36)
        ..lineTo(83, 35)
        ..moveTo(56, 56)
        ..lineTo(57, 56),
      pen,
    );
    c.drawPath(
      Path()
        ..moveTo(49, 38)
        ..quadraticBezierTo(51, 25, 65, 22),
      pen..color = const Color(0xffffbf26),
    );
    c.drawPath(
      Path()
        ..moveTo(14, 81)
        ..lineTo(18, 77)
        ..lineTo(22, 82)
        ..close()
        ..moveTo(34, 74)
        ..lineTo(35, 72)
        ..moveTo(132, 25)
        ..lineTo(132, 37)
        ..moveTo(126, 31)
        ..lineTo(138, 31),
      pen..color = const Color(0xffe4931e),
    );
  }

  @override
  bool shouldRepaint(_CrumbPainter oldDelegate) => false;
}
