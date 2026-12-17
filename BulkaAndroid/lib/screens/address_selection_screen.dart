part of '../main.dart';

class AddressSelectionScreen extends StatefulWidget {
  const AddressSelectionScreen({this.api, super.key});

  final BulkaApiClient? api;

  @override
  State<AddressSelectionScreen> createState() => _AddressSelectionScreenState();
}

enum _AddressChange { add, edit, remove }

class _AddressSelectionScreenState extends State<AddressSelectionScreen>
    with SingleTickerProviderStateMixin {
  final _list = ScrollController();
  late final AnimationController _stroke;
  String? _moving;
  _AddressChange? _change;
  @override
  void dispose() {
    _stroke.dispose();
    _list.dispose();
    super.dispose();
  }

  Future<void> _animateAddress(
    String id,
    _AddressChange change,
    VoidCallback commit,
  ) async {
    if (!mounted) return;
    final adding = change == _AddressChange.add;
    final editing = change == _AddressChange.edit;
    if (adding && _list.hasClients) _list.jumpTo(0);
    if (BulkaMotion.reduced(context)) {
      setState(commit);
      return;
    }
    _stroke.duration = Duration(milliseconds: editing ? 365 : 660);
    setState(() {
      _moving = id;
      _change = change;
      if (adding) commit();
    });
    try {
      if (!adding) {
        await _stroke.reverse(from: 1).orCancel;
        if (!mounted) return;
        setState(commit);
      }
      if (change != _AddressChange.remove) {
        await _stroke.forward(from: 0).orCancel;
      }
    } on TickerCanceled {
      return;
    } finally {
      if (mounted) {
        setState(() {
          _moving = null;
          _change = null;
        });
      }
    }
  }

  Widget _sweep(String id, Widget tile) {
    if (id != _moving) return tile;
    return AnimatedBuilder(
      animation: _stroke,
      child: tile,
      builder: (context, child) {
        const curve = Cubic(.22, .7, .23, 1);
        final outgoing = _stroke.status == AnimationStatus.reverse;
        final t = outgoing
            ? 1 - curve.transform(1 - _stroke.value)
            : curve.transform(_stroke.value);
        final size = _change == _AddressChange.edit
            ? 1.0
            : Curves.easeInOut.transform(_stroke.value);
        return ClipRect(
          child: Align(
            alignment: Alignment.topLeft,
            heightFactor: size,
            child: Stack(
              children: [
                ClipRect(clipper: _AddressReveal(t), child: child),
                Positioned.fill(
                  child: IgnorePointer(
                    child: Align(
                      alignment: Alignment(t * 2 - 1, 0),
                      child: Container(
                        key: const ValueKey('address-gold-stroke'),
                        width: 5,
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xffffbc15),
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x66ffbd36),
                              blurRadius: 25,
                              spreadRadius: 8,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  late final AddressRepository _repository;
  List<DeliveryAddress> _addresses = const [];
  String? _selectedId;
  String? _busyAddressId;
  bool _loading = true;
  bool _loadFailed = false;
  bool _continuing = false;
  final _navigationGate = _AsyncActionGate();

  @override
  void initState() {
    super.initState();
    _stroke = AnimationController(vsync: this);
    _repository = AddressRepository(api: widget.api);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final results = await Future.wait<Object?>([
        _repository.loadAddresses(),
        _repository.loadSelectedAddressId(),
      ]);
      if (!mounted) return;
      final addresses = results[0] as List<DeliveryAddress>;
      final selectedId = results[1] as String?;
      setState(() {
        _addresses = addresses;
        _selectedId = addresses.any((item) => item.id == selectedId)
            ? selectedId
            : (addresses.isEmpty ? null : addresses.first.id);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _addAddress() async {
    if (_continuing || _moving != null || _busyAddressId != null) return;
    await _navigationGate.run(() async {
      BulkaMotion.lightImpact();
      DeliveryLocation? initialLocation;
      for (final address in _addresses) {
        if (address.id == _selectedId) {
          initialLocation = address.location;
          break;
        }
      }
      if (initialLocation == null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final selectedIds =
              [
                    prefs.getString('selected_bakery_location_id'),
                    prefs.getString('selected_bakery_location_id_delivery'),
                    prefs.getString('selected_bakery_location_id_preorder'),
                    prefs.getString('selected_bakery_location_id_pickup'),
                  ]
                  .whereType<String>()
                  .map((value) => value.trim())
                  .where((value) => value.isNotEmpty);
          final selectedLabels =
              [
                    prefs.getString('selected_bakery_location'),
                    prefs.getString('selected_bakery_location_delivery'),
                    prefs.getString('selected_bakery_location_preorder'),
                    prefs.getString('selected_bakery_location_pickup'),
                  ]
                  .whereType<String>()
                  .map((value) => value.trim())
                  .where((value) => value.isNotEmpty);
          final locations =
              (await (widget.api ?? BulkaApiClient()).getFulfillmentLocations())
                  .where(_isDeliveryAddressBranch)
                  .toList();
          BakeryLocation? selectedBranch;
          for (final id in selectedIds) {
            selectedBranch = locations
                .where((location) => location.id == id)
                .firstOrNull;
            if (selectedBranch != null) break;
          }
          if (selectedBranch == null) {
            for (final label in selectedLabels) {
              selectedBranch = locations
                  .where((location) => location.displayLabel == label)
                  .firstOrNull;
              if (selectedBranch != null) break;
            }
          }
          if (selectedBranch?.latitude != null &&
              selectedBranch?.longitude != null) {
            initialLocation = DeliveryLocation(
              city: selectedBranch!.city,
              address: selectedBranch.address,
              latitude: selectedBranch.latitude!,
              longitude: selectedBranch.longitude!,
            );
          }
        } catch (_) {
          // The map still opens with its safe default if branch lookup fails.
        }
      }
      if (!mounted) return;
      final route = MaterialPageRoute<DeliveryAddress>(
        builder: (_) => AddressMapScreen(
          api: widget.api,
          initialCity: initialLocation?.city,
          initialLatitude: initialLocation?.latitude,
          initialLongitude: initialLocation?.longitude,
        ),
      );
      final address = await Navigator.of(context).push(route);
      if (!mounted || address == null) return;

      try {
        final saved = await _repository.saveAddress(address);
        await route.completed;
        if (!mounted) return;
        await _animateAddress(saved.id, _AddressChange.add, () {
          _addresses = [
            saved,
            ..._addresses.where((item) => item.id != saved.id),
          ];
          _selectedId = saved.id;
        });
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(localizeErrorMessage(error))),
        );
      }
    });
  }

  Future<void> _selectAddress(String id) async {
    if (_continuing || _moving != null || _busyAddressId != null) return;
    BulkaMotion.selection();
    final previous = _selectedId;
    setState(() => _selectedId = id);
    try {
      await _repository.selectAddress(id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _selectedId = previous);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(bulkaSnackBar(content: Text(localizeErrorMessage(error))));
    }
  }

  Future<void> _deleteAddress(DeliveryAddress address) async {
    if (_continuing || _moving != null || _busyAddressId != null) return;
    await _navigationGate.run(() async {
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        sheetAnimationStyle: BulkaMotion.reduced(context)
            ? AnimationStyle.noAnimation
            : null,
        backgroundColor: const Color(0xfffffcf7),
        barrierColor: const Color(0x63321907),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        builder: (_) => _DeleteAddressSheet(address),
      );
      if (confirmed != true || !mounted) return;
      setState(() => _busyAddressId = address.id);
      try {
        await _repository.deleteAddress(address.id);
        if (!mounted) return;
        setState(() => _busyAddressId = null);
        await _animateAddress(address.id, _AddressChange.remove, () {
          _addresses = _addresses
              .where((item) => item.id != address.id)
              .toList();
          if (_selectedId == address.id) {
            _selectedId = _addresses.firstOrNull?.id;
          }
        });
      } catch (error) {
        if (!mounted) return;
        setState(() => _busyAddressId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          bulkaSnackBar(content: Text(localizeErrorMessage(error))),
        );
      }
    });
  }

  Future<void> _editAddress(DeliveryAddress address) async {
    if (_busyAddressId != null || _continuing) return;
    await _navigationGate.run(() async {
      final route = MaterialPageRoute<DeliveryAddress>(
        builder: (_) =>
            AddressMapScreen(api: widget.api, initialAddress: address),
      );
      final edited = await Navigator.of(context).push(route);
      if (!mounted || edited == null) return;
      setState(() => _busyAddressId = address.id);
      try {
        final saved = await _repository.updateAddress(edited);
        await route.completed;
        if (!mounted) return;
        setState(() => _busyAddressId = null);
        await _animateAddress(address.id, _AddressChange.edit, () {
          _addresses = [
            for (final item in _addresses)
              if (item.id == saved.id) saved else item,
          ];
        });
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('address_updated'.tr)));
      } catch (error) {
        if (!mounted) return;
        showApiErrorSnackBar(context, error, fallbackKey: 'error_save');
      } finally {
        if (mounted) setState(() => _busyAddressId = null);
      }
    });
  }

  Future<void> _continue() async {
    if (_continuing || _moving != null || _busyAddressId != null) return;
    DeliveryAddress? selected;
    for (final address in _addresses) {
      if (address.id == _selectedId) {
        selected = address;
        break;
      }
    }
    if (selected == null) return;
    final route = ModalRoute.of(context);
    setState(() => _continuing = true);
    try {
      await _repository.selectAddress(selected.id);
      if (mounted && route?.isCurrent == true) {
        Navigator.of(context).pop(selected);
      }
    } catch (error) {
      if (mounted && route?.isCurrent == true) {
        showApiErrorSnackBar(context, error, fallbackKey: 'error_save');
      }
    } finally {
      if (mounted) setState(() => _continuing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedId != null;
    final temporaryGuest = widget.api?.isAuthenticated != true;
    final colors = context.bulkaColors;
    const ink = Color(0xff502610);
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xffffda75), Color(0xffffbb16)],
              ),
              image: DecorationImage(
                image: AssetImage('assets/brand/launch-brandbook-pattern.webp'),
                fit: BoxFit.cover,
                opacity: .21,
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          tooltip: 'back_tooltip'.tr,
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: ink,
                            size: 22,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'order_delivery'.tr,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _addAddress,
                          tooltip: 'add_address'.tr,
                          icon: const CircleAvatar(
                            radius: 18,
                            backgroundColor: Colors.white,
                            child: Icon(
                              Icons.add_rounded,
                              color: ink,
                              size: 23,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 30,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(30),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                    child: Text(
                      AppLang.current == 'kk'
                          ? 'Қайда жеткізейік?'
                          : 'Куда доставить?',
                      style: const TextStyle(
                        color: ink,
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.85,
                      ),
                    ),
                  ),
                  if (temporaryGuest)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                      child: Text(
                        'guest_address_explanation'.tr,
                        style: TextStyle(
                          color: colors.mutedText,
                          fontSize: BulkaTypeScale.bodySmall,
                        ),
                      ),
                    ),
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _loadFailed
                        ? _AddressState(
                            icon: Icons.cloud_off_rounded,
                            title: 'error_generic'.tr,
                            subtitle: 'error_network'.tr,
                            actionLabel: 'retry_btn'.tr,
                            onAction: _load,
                          )
                        : _addresses.isEmpty
                        ? _AddressState(
                            icon: Icons.location_on_outlined,
                            title: 'no_addresses'.tr,
                            subtitle: 'no_addresses_sub'.tr,
                            actionLabel: 'add_address'.tr,
                            onAction: _addAddress,
                          )
                        : ListView.builder(
                            controller: _list,
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                            itemCount: _addresses.length + 1,

                            itemBuilder: (context, index) {
                              if (index == _addresses.length) {
                                return TextButton.icon(
                                  onPressed: _addAddress,
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xff874315),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 17,
                                    ),
                                  ),
                                  icon: const Icon(Icons.add_rounded, size: 19),
                                  label: Text(
                                    'add_address'.tr,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              }
                              final address = _addresses[index];
                              return _sweep(
                                address.id,
                                _AddressListTile(
                                  address: address,
                                  selected: address.id == _selectedId,
                                  busy: address.id == _busyAddressId,
                                  onTap: () => _selectAddress(address.id),
                                  onEdit: () => _editAddress(address),
                                  onDelete: () => _deleteAddress(address),
                                ),
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 21),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(27),
                        gradient: LinearGradient(
                          colors: selected
                              ? [
                                  const Color(0xffffda76),
                                  const Color(0xffffb815),
                                ]
                              : [
                                  const Color(0xffeee8de),
                                  const Color(0xffeee8de),
                                ],
                        ),
                      ),
                      child: TextButton(
                        onPressed: selected && !_continuing ? _continue : null,
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(53),
                          foregroundColor: ink,
                          shape: const StadiumBorder(),
                        ),
                        child: _continuing
                            ? const SizedBox.square(
                                dimension: 21,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ink,
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'continue_btn'.tr,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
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
      ),
    );
  }
}

class _AddressState extends StatelessWidget {
  const _AddressState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: max(0, constraints.maxHeight - 56),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: _caramel, size: 44),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontFamily: _headingFont,
                  fontSize: BulkaTypeScale.title,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.bulkaColors.mutedText,
                  fontSize: BulkaTypeScale.body,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: GradientButton(
                  onPressed: onAction,
                  child: Text(actionLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddressListTile extends StatelessWidget {
  const _AddressListTile({
    required this.address,
    required this.selected,
    required this.busy,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final DeliveryAddress address;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String get _savedDetails {
    final parts = <String>[
      if (address.house.trim().isNotEmpty)
        '${'house_label'.tr} ${address.house.trim()}',
      if ((address.entrance ?? '').trim().isNotEmpty)
        '${'entrance_label'.tr} ${address.entrance!.trim()}',
      if ((address.floor ?? '').trim().isNotEmpty)
        '${'floor_label'.tr} ${address.floor!.trim()}',
      if ((address.apartment ?? '').trim().isNotEmpty)
        '${'apartment_label'.tr} ${address.apartment!.trim()}',
    ];
    return parts.join(' · ');
  }

  Future<void> _showActions(BuildContext context) async {
    const ink = Color(0xff502610);
    final office = const {
      'работа',
      'офис',
      'жұмыс',
      'кеңсе',
      'work',
      'office',
    }.contains(address.title.trim().toLowerCase());
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: const Color(0xfffffcf6),
      barrierColor: const Color(0x5728140c),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (sheet) {
        Widget action(bool delete) {
          final color = delete ? const Color(0xffb73b27) : ink;
          return InkWell(
            onTap: () => Navigator.pop(sheet, delete ? 'delete' : 'edit'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    delete ? Icons.delete_outline_rounded : Icons.edit_outlined,
                    size: 21,
                    color: color,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      (delete ? 'delete_btn' : 'edit_btn').tr,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: const Color(0xffffedbe),
                      child: CustomPaint(
                        size: const Size.square(24),
                        painter: _PlaceOutline(office ? 1 : 0, ink),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            address.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            address.displayAddress,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xff80695e),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'close_tooltip'.tr,
                      onPressed: () => Navigator.pop(sheet),
                      icon: const CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(0xfff7f1eb),
                        child: Icon(Icons.close_rounded, size: 20, color: ink),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(19),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      action(false),
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xffefe6db),
                      ),
                      action(true),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(sheet),
                  child: Text(
                    'cancel_btn'.tr,
                    style: const TextStyle(
                      color: Color(0xff806557),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!context.mounted) return;
    if (result == 'edit') onEdit();
    if (result == 'delete') onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    final savedDetails = _savedDetails;
    final locationDetails = localDeliveryLine(address.location.fullAddress).trim();
    final courierComment = address.courierComment?.trim() ?? '';
    return Semantics(
      button: true,
      selected: selected,
      label: [
        address.title,
        locationDetails,
        savedDetails,
        courierComment,
      ].where((value) => value.isNotEmpty).join('. '),
      child: Material(
        color: Colors.white,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 19),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xffe6dccc))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        address.title,
                        maxLines: selected ? null : 1,
                        overflow: selected
                            ? TextOverflow.visible
                            : TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: _headingFont,
                          color: selected
                              ? const Color(0xffa35013)
                              : const Color(0xff502610),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (locationDetails.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          locationDetails,
                          style: TextStyle(
                            color: colors.mutedText,
                            fontSize: 12,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (savedDetails.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          savedDetails,
                          maxLines: selected ? null : 2,
                          overflow: selected
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.mutedText,
                            fontSize: 12,
                            height: 1.45,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                      if (selected && courierComment.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${'courier_comment_label'.tr}: $courierComment',
                          style: TextStyle(
                            color: colors.mutedText,
                            fontSize: 12,
                            height: 1.45,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      key: ValueKey('address-selected-indicator-${address.id}'),
                      duration: BulkaMotion.duration(context, BulkaMotion.fast),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? const Color(0xffffc637)
                            : scheme.surface,
                        border: selected
                            ? null
                            : Border.all(
                                color: colors.cardBorder,
                                width: BulkaStrokes.hairline,
                              ),
                      ),
                      child: selected
                          ? Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: colors.brandBrown,
                            )
                          : null,
                    ),
                    const SizedBox(width: 6),
                    if (busy)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        key: ValueKey('address-menu-${address.id}'),
                        tooltip: 'address_actions'.tr,
                        onPressed: () => _showActions(context),
                        icon: const CircleAvatar(
                          radius: 19,
                          backgroundColor: Color(0xfffaf6ee),
                          child: Icon(
                            Icons.more_horiz,
                            color: Color(0xff502610),
                            size: 20,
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
    );
  }
}

class _AddressReveal extends CustomClipper<Rect> {
  const _AddressReveal(this.progress);
  final double progress;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);
  @override
  bool shouldReclip(_AddressReveal oldClipper) =>
      progress != oldClipper.progress;
}

class _DeleteAddressSheet extends StatefulWidget {
  const _DeleteAddressSheet(this.address);
  final DeliveryAddress address;
  @override
  State<_DeleteAddressSheet> createState() => _DeleteAddressSheetState();
}

class _DeleteAddressSheetState extends State<_DeleteAddressSheet> {
  double progress = 0;
  bool dragging = false;
  void finish(bool yes) {
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, yes);
  }

  void reset() => setState(() {
    dragging = false;
    progress = 0;
  });
  @override
  Widget build(BuildContext context) {
    const ink = Color(0xff512710);
    final a = widget.address;
    final office = const {
      'работа',
      'офис',
      'жұмыс',
      'кеңсе',
      'work',
      'office',
    }.contains(a.title.trim().toLowerCase());
    final duration = dragging || BulkaMotion.reduced(context)
        ? Duration.zero
        : const Duration(milliseconds: 250);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'delete_address_title'.tr,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: ink,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => finish(false),
                  icon: const Icon(Icons.close_rounded, color: ink),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xfff6f0e7),
                  ),
                ),
              ],
            ),
            Container(
              margin: const EdgeInsets.symmetric(vertical: 20),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xfff7f0e5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xffffe8aa),
                    child: CustomPaint(
                      size: const Size.square(22),
                      painter: _PlaceOutline(office ? 1 : 0, ink),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.title,
                          style: const TextStyle(
                            color: ink,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          a.displayAddress,
                          style: const TextStyle(
                            color: Color(0xff795847),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            LayoutBuilder(
              builder: (context, c) {
                final travel = c.maxWidth - 58;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: ColoredBox(
                    color: const Color(0xffffebe5),
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(60, 0, 12, 0),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 58),
                            child: Center(
                              child: Text(
                                'slide_delete_address'.tr,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xffa33520),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                        AnimatedPositioned(
                          duration: duration,
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: progress * c.maxWidth,
                          child: const ColoredBox(color: Color(0xffffc5b5)),
                        ),
                        AnimatedPositioned(
                          duration: duration,
                          left: 4 + progress * travel,
                          child: Semantics(
                            button: true,
                            label: 'delete_address_title'.tr,
                            onTap: () => finish(true),
                            child: GestureDetector(
                              key: const ValueKey('delete-slide'),
                              excludeFromSemantics: true,
                              dragStartBehavior: DragStartBehavior.down,
                              onHorizontalDragStart: (_) =>
                                  setState(() => dragging = true),
                              onHorizontalDragUpdate: (d) => setState(
                                () =>
                                    progress = (progress + d.delta.dx / travel)
                                        .clamp(0.0, 1.0)
                                        .toDouble(),
                              ),
                              onHorizontalDragCancel: reset,
                              onHorizontalDragEnd: (_) {
                                if (progress >= .88) {
                                  finish(true);
                                } else {
                                  reset();
                                }
                              },
                              child: const CircleAvatar(
                                radius: 25,
                                backgroundColor: Color(0xffb33721),
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => finish(false),
              child: Text(
                'cancel_btn'.tr,
                style: const TextStyle(color: ink, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
