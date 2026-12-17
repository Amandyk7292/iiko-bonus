part of '../main.dart';

typedef CustomerAvatarSavedCallback =
    Future<void> Function({
      required String customerId,
      required String phone,
      required String avatarKey,
      required String? avatarUrl,
    });

class PersonalDataScreen extends StatefulWidget {
  const PersonalDataScreen({
    required this.api,
    required this.customer,
    required this.onBack,
    required this.onLogout,
    required this.onProfileUpdated,
    this.onAvatarSaved,
    super.key,
  });

  final BulkaApiClient api;
  final Customer customer;
  final VoidCallback onBack;
  final Future<void> Function() onLogout;
  final Future<void> Function() onProfileUpdated;
  final CustomerAvatarSavedCallback? onAvatarSaved;

  @override
  State<PersonalDataScreen> createState() => _PersonalDataScreenState();
}

class _PersonalDataScreenState extends State<PersonalDataScreen> {
  late TextEditingController _nameController;
  late TextEditingController _lastNameController;
  late TextEditingController _birthDateController;

  String? _selectedGender;
  String? _selectedCity;
  String? _birthDate;
  String? _selectedAvatarKey;
  String? _selectedAvatarUrl;
  bool _isLoading = false;
  bool _isAvatarSaving = false;
  bool _citiesLoading = true;
  bool _citiesFailed = false;
  List<City> _cities = [];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: isGuestName(widget.customer.name) ? '' : widget.customer.name,
    );
    _lastNameController = TextEditingController(
      text: widget.customer.lastName ?? '',
    );
    _selectedCity = widget.customer.region;
    _selectedAvatarKey = widget.customer.avatarKey;
    _selectedAvatarUrl = widget.customer.avatarUrl;

    _selectedGender = widget.customer.gender;
    _birthDate = widget.customer.birthDate;

    // Convert stored date (YYYY-MM-DD) to display format (DD.MM.YYYY)
    _birthDateController = TextEditingController(
      text: _formatDateForDisplay(_birthDate),
    );

    _loadCities();
  }

  Future<void> _loadCities() async {
    if (mounted) {
      setState(() {
        _citiesLoading = true;
        _citiesFailed = false;
      });
    }
    try {
      final cities = await widget.api.getCities();
      if (mounted) {
        setState(() {
          _cities = cities;
          _citiesLoading = false;
          // Validate selected city
          if (_selectedCity != null &&
              _selectedCity!.isNotEmpty &&
              !_cities.any((c) => c.name == _selectedCity)) {
            // Keep it if it's custom, or we can clear it. Better to keep it so data is not lost.
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _citiesLoading = false;
          _citiesFailed = true;
        });
      }
      debugPrint('Failed to load cities: $e');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _lastNameController.dispose();
    _birthDateController.dispose();
    super.dispose();
  }

  void _showInfoMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      bulkaSnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade800 : Colors.green.shade800,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BulkaRadii.control),
        ),
      ),
    );
  }

  Future<void> _saveProfile() async {
    if (_isLoading || _isAvatarSaving) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showInfoMessage('reg_err_name'.tr, isError: true);
      return;
    }
    final dateInput = _birthDateController.text.trim();
    if (dateInput.isNotEmpty && _parseDateForApi(dateInput) == null) {
      _showInfoMessage('invalid_date'.tr, isError: true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      await widget.api.updateProfile(
        phone: widget.customer.phone,
        name: name,
        lastName: _lastNameController.text.trim(),
        gender: _selectedGender,
        birthDate: _birthDate,
        region: _selectedCity ?? widget.customer.region ?? '',
        avatarKey: _selectedAvatarKey == 'custom' ? null : _selectedAvatarKey,
      );

      if (!mounted) return;
      _showInfoMessage('profile_saved'.tr);
      widget.onBack();
      unawaited(_refreshProfileInBackground());
    } catch (e) {
      _showInfoMessage(
        localizeErrorMessage(e, fallbackKey: 'error_save'),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _refreshProfileInBackground() async {
    try {
      await widget.onProfileUpdated();
    } catch (_) {
      // The profile is already saved; the parent can refresh on the next open.
    }
  }

  Future<void> _chooseAvatar() async {
    if (_isLoading || _isAvatarSaving) return;
    final selected = await showCustomerAvatarPicker(
      context,
      selectedKey: _selectedAvatarKey,
    );
    if (!mounted || selected == null) return;
    if (selected == _selectedAvatarKey) return;
    final previous = _selectedAvatarKey;
    final previousUrl = _selectedAvatarUrl;
    final customerId = widget.customer.id;
    final phone = widget.customer.phone;
    final onAvatarSaved = widget.onAvatarSaved;
    setState(() {
      _selectedAvatarKey = selected;
      _selectedAvatarUrl = null;
      _isAvatarSaving = true;
    });

    try {
      await widget.api.updateProfile(phone: phone, avatarKey: selected);
    } catch (error) {
      if (mounted) {
        setState(() {
          _selectedAvatarKey = previous;
          _selectedAvatarUrl = previousUrl;
          _isAvatarSaving = false;
        });
      }
      _showInfoMessage(
        localizeErrorMessage(error, fallbackKey: 'avatar_save_error'),
        isError: true,
      );
      return;
    }

    try {
      await onAvatarSaved?.call(
        customerId: customerId,
        phone: phone,
        avatarKey: selected,
        avatarUrl: null,
      );
    } catch (error, stackTrace) {
      debugPrint('Failed to propagate the saved customer avatar: $error');
      debugPrintStack(stackTrace: stackTrace);
      unawaited(_refreshProfileInBackground());
    }
    _showInfoMessage('avatar_saved'.tr);
    if (mounted) {
      setState(() => _isAvatarSaving = false);
    }
  }

  void _handleBack() {
    if (!_isLoading && !_isAvatarSaving) {
      widget.onBack();
    }
  }

  Future<void> _deleteAccount() async {
    if (_isLoading || _isAvatarSaving) return;
    final confirm = await showDialog<bool>(
      context: context,
      animationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => const _DeleteAccountDialog(),
    );

    if (confirm == true) {
      setState(() => _isLoading = true);
      try {
        await widget.api.deleteAccount(widget.customer.phone);
        if (mounted) {
          Navigator.pop(context); // Close dialog or screen
          await widget.onLogout();
        }
      } catch (e) {
        _showInfoMessage(
          localizeErrorMessage(e, fallbackKey: 'error_delete_account'),
          isError: true,
        );
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  // Convert YYYY-MM-DD to DD.MM.YYYY for display
  String _formatDateForDisplay(String? dateString) {
    if (dateString == null || dateString.isEmpty) return '';
    try {
      final parts = dateString.split('T')[0].split('-');
      if (parts.length == 3) {
        return '${parts[2]}.${parts[1]}.${parts[0]}';
      }
    } catch (_) {}
    return dateString;
  }

  // Convert DD.MM.YYYY to YYYY-MM-DD for API
  String? _parseDateForApi(String displayDate) {
    if (displayDate.isEmpty) return null;
    final parts = displayDate.split('.');
    if (parts.length == 3 &&
        parts[0].length == 2 &&
        parts[1].length == 2 &&
        parts[2].length == 4) {
      final day = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final year = int.tryParse(parts[2]);
      if (day == null || month == null || year == null) return null;
      final date = DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
      final today = DateTime.now();
      if (date == null ||
          date.isBefore(DateTime(today.year - 100, today.month, today.day)) ||
          date.day != day ||
          date.month != month ||
          date.year != year ||
          date.isAfter(DateTime.now())) {
        return null;
      }
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    }
    return null;
  }

  // Auto-format date input: insert dots after DD and MM
  void _onBirthDateChanged(String value) {
    // Remove all non-digits
    String digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 8) digits = digits.substring(0, 8);

    String formatted = '';
    for (int i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) formatted += '.';
      formatted += digits[i];
    }

    if (formatted != value) {
      _birthDateController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }

    // Update _birthDate if we have a complete date
    _birthDate = _parseDateForApi(formatted);
  }

  Future<void> _pickBirthDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final current = DateTime.tryParse(
      _parseDateForApi(_birthDateController.text) ?? '',
    );
    final minimum = DateTime(today.year - 100, today.month, today.day);
    final selected = await showDatePicker(
      context: context,
      firstDate: minimum,
      lastDate: today,
      initialDate: current != null && !current.isBefore(minimum)
          ? current
          : today,
    );
    if (!mounted || selected == null) return;
    final value = _formatDateForDisplay(
      selected.toIso8601String().split('T').first,
    );
    _birthDateController.text = value;
    _onBirthDateChanged(value);
  }

  Future<void> _chooseCity() async {
    FocusScope.of(context).unfocus();
    final names = <String>{
      if (_selectedCity?.isNotEmpty == true &&
          !_cities.any((city) => city.name == _selectedCity))
        _selectedCity!,
      for (final city in _cities)
        if (city.name.trim().isNotEmpty) city.name,
    };
    final result = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: BulkaMotion.sheetStyle(context),
      backgroundColor: const Color(0xfffffdfa),
      barrierColor: const Color(0x66401e10),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      builder: (sheet) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffe6d8ca),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'select_city'.tr,
                      style: _cashStyle(19, const Color(0xff54270f)),
                    ),
                  ),
                  IconButton(
                    tooltip: 'close_tooltip'.tr,
                    onPressed: () => Navigator.pop(sheet),
                    icon: const CircleAvatar(
                      radius: 17,
                      backgroundColor: Color(0xfff6f1ea),
                      child: Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: Color(0xff54270f),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final name in names) _cityChoice(sheet, name),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && result != null && result != _selectedCity)
      setState(() => _selectedCity = result);
  }

  Widget _cityChoice(BuildContext sheet, String name) {
    final selected = name == _selectedCity;
    const cocoa = Color(0xff54270f);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: selected ? const Color(0xffffedb5) : const Color(0xfff8f4ee),
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: () => Navigator.pop(sheet, name),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: selected
                        ? const Color(0xffffcb37)
                        : Colors.white,
                    child: const Icon(
                      Icons.location_on_outlined,
                      color: cocoa,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      name,
                      style: _cashStyle(
                        15,
                        cocoa,
                        selected ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (selected)
                    const Icon(Icons.check_rounded, size: 23, color: cocoa),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCityDropdown() {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'city_label'.tr,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: colors.cardBorder),
            ),
            child: Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _isLoading || _citiesLoading || _cities.isEmpty
                    ? null
                    : _chooseCity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selectedCity?.isNotEmpty == true
                              ? _selectedCity!
                              : 'select_city'.tr,
                          style: _cashStyle(
                            14,
                            _selectedCity?.isNotEmpty == true
                                ? scheme.onSurface
                                : colors.mutedText,
                            FontWeight.w500,
                          ),
                        ),
                      ),
                      if (_citiesLoading)
                        const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Color(0xff54270f),
                          size: 22,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_citiesFailed) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'error_load_cities'.tr,
                    style: const TextStyle(color: _errorRed, fontSize: 12),
                  ),
                ),
                TextButton(onPressed: _loadCities, child: Text('retry_btn'.tr)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDateField() {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'birthdate_label'.tr,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        TextField(
          controller: _birthDateController,
          enabled: !_isLoading,
          keyboardType: TextInputType.number,
          onChanged: _onBirthDateChanged,
          style: TextStyle(fontSize: 14, color: scheme.onSurface),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.cardBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.brandGold, width: 1.5),
            ),
            hintText: 'date_hint'.tr,
            suffixIcon: IconButton(
              icon: const Icon(Icons.calendar_today_rounded, size: 18),
              tooltip: 'birthdate_label'.tr,
              onPressed: _isLoading ? null : _pickBirthDate,
            ),
            hintStyle: TextStyle(color: colors.mutedText),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildTextField(String label, TextEditingController controller) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          enabled: !_isLoading,
          style: TextStyle(fontSize: 14, color: scheme.onSurface),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.cardBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.brandGold, width: 1.5),
            ),
            hintText: label,
            hintStyle: TextStyle(color: colors.mutedText),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
          ),
        ),
        const SizedBox(height: 15),
      ],
    );
  }

  Widget _buildGenderOption(String title, String value) {
    final isSelected = _selectedGender == value;
    return Semantics(
      button: true,
      enabled: !_isLoading,
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      label: title,
      child: InkWell(
        onTap: _isLoading
            ? null
            : () => setState(() => _selectedGender = value),
        borderRadius: BorderRadius.circular(BulkaRadii.control),
        child: Ink(
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xffffe59d)
                : const Color(0xfff2ece4),
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? Colors.transparent
                      : Theme.of(context).colorScheme.surface,
                  border: Border.all(
                    color: isSelected
                        ? context.bulkaColors.brandBrown
                        : context.bulkaColors.cardBorder,
                    width: isSelected ? 2 : 1.5,
                  ),
                ),
                child: isSelected
                    ? Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: context.bulkaColors.brandBrown,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: ExcludeSemantics(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF6D3317),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final scheme = Theme.of(context).colorScheme;
    const paper = Color(0xfffffdfa);
    final scaffold = Scaffold(
      backgroundColor: paper,
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                const Positioned.fill(child: _AccountPattern()),
                SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      // Top Bar
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              key: const ValueKey('personal-data-back'),
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0x99ffffff),
                                minimumSize: const Size.square(36),
                              ),
                              icon: Icon(
                                Icons.arrow_back_rounded,
                                color: _isLoading || _isAvatarSaving
                                    ? scheme.onSurface.withValues(alpha: 0.38)
                                    : colors.brandBrown,
                                size: 22,
                              ),
                              onPressed: _isLoading || _isAvatarSaving
                                  ? null
                                  : _handleBack,
                              tooltip: 'back_tooltip'.tr,
                            ),
                            Expanded(
                              child: Center(
                                child: _BulkaPageTitle(
                                  'personal_title'.tr,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 48), // Balance for centering
                          ],
                        ),
                      ),

                      // Avatar
                      Center(
                        child: Semantics(
                          key: const ValueKey(
                            'customer-avatar-action-semantics',
                          ),
                          button: true,
                          enabled: !_isLoading && !_isAvatarSaving,
                          label: _isAvatarSaving
                              ? 'avatar_saving'.tr
                              : 'avatar_choose'.tr,
                          child: InkWell(
                            key: const ValueKey('choose-customer-avatar'),
                            onTap: _isLoading || _isAvatarSaving
                                ? null
                                : _chooseAvatar,
                            customBorder: const CircleBorder(),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                DecoratedBox(
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: CustomerAvatar(
                                      avatarKey: _selectedAvatarKey,
                                      avatarUrl: _selectedAvatarUrl,
                                      size: 87,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: -2,
                                  bottom: 1,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: colors.brandGold,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: scheme.surface,
                                        width: 3,
                                      ),
                                      boxShadow: BulkaShadows.floatingAction,
                                    ),
                                    alignment: Alignment.center,
                                    child: _isAvatarSaving
                                        ? Semantics(
                                            label: 'avatar_saving'.tr,
                                            liveRegion: true,
                                            child: SizedBox(
                                              key: const ValueKey(
                                                'customer-avatar-saving',
                                              ),
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.4,
                                                color: colors.brandBrown,
                                              ),
                                            ),
                                          )
                                        : Icon(
                                            Icons.edit_rounded,
                                            color: colors.brandBrown,
                                            size: 18,
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Center(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: colors.brandBrown,
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: _isLoading || _isAvatarSaving
                              ? null
                              : _chooseAvatar,
                          child: Text(
                            _isAvatarSaving
                                ? 'avatar_saving'.tr
                                : 'avatar_choose'.tr,
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),

                      const SizedBox(height: 26),
                    ],
                  ),
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: paper,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                    ),
                    child: SizedBox(height: 26),
                  ),
                ),
              ],
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(19, 0, 19, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Name and Last Name
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final name = _buildTextField(
                          'name_label'.tr,
                          _nameController,
                        );
                        final surname = _buildTextField(
                          'surname_label'.tr,
                          _lastNameController,
                        );
                        if (constraints.maxWidth < 278 ||
                            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [name, surname],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: name),
                            const SizedBox(width: 10),
                            Expanded(child: surname),
                          ],
                        );
                      },
                    ),

                    // Gender Selection
                    Text(
                      'gender_label'.tr,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 7),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final male = _buildGenderOption(
                          'gender_male'.tr,
                          'male',
                        );
                        final female = _buildGenderOption(
                          'gender_female'.tr,
                          'female',
                        );
                        if (constraints.maxWidth < 278 ||
                            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [male, const SizedBox(height: 8), female],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: male),
                            const SizedBox(width: 10),
                            Expanded(child: female),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 15),

                    _buildDateField(), _buildCityDropdown(),
                    // Save Button
                    Padding(
                      padding: EdgeInsets.zero,
                      child: GradientButton(
                        onPressed: _isAvatarSaving ? null : _saveProfile,
                        loading: _isLoading,
                        child: Text(
                          'save_btn'.tr,
                          style: const TextStyle(
                            fontFamily: _headingFont,
                            fontSize: BulkaTypeScale.body,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 5),

                    // Delete Account Button
                    Center(
                      child: TextButton(
                        key: const ValueKey('personal-data-delete-account'),
                        onPressed: _isLoading || _isAvatarSaving
                            ? null
                            : _deleteAccount,
                        child: Text(
                          'delete_account'.tr,
                          style: TextStyle(
                            color: _isLoading || _isAvatarSaving
                                ? scheme.onSurface.withValues(alpha: 0.38)
                                : const Color(0xFFA14E41),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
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
    return PopScope<void>(
      key: const ValueKey('personal-data-pop-scope'),
      canPop: !_isLoading && !_isAvatarSaving,
      child: scaffold,
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  static const _delaySeconds = 10;
  int _secondsLeft = _delaySeconds;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final remaining = _delaySeconds - timer.tick;
      if (remaining <= 0) timer.cancel();
      setState(() => _secondsLeft = remaining);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canDelete = _secondsLeft <= 0;
    return BulkaActionDialog(
      title: Text(
        'delete_account_title'.tr,
        style: const TextStyle(fontFamily: _headingFont),
      ),
      content: Text('delete_account_message'.tr),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BulkaRadii.control),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('cancel_btn'.tr),
        ),
        TextButton(
          onPressed: canDelete ? () => Navigator.pop(context, true) : null,
          child: Text(
            canDelete
                ? 'delete_btn'.tr
                : 'delete_account_countdown'.trArgs({'seconds': _secondsLeft}),
            style: TextStyle(
              color: canDelete ? Theme.of(context).colorScheme.error : null,
              fontFamily: _headingFont,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
