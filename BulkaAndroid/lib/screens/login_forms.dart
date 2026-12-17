part of '../main.dart';

extension _LoginScreenForms on _LoginScreenState {
  Widget _buildRegistrationScreen(BuildContext context) {
    if (_useBrandedLogin) return _webRegistration(context);
    const sideWidth = 56.0;
    return Scaffold(
      backgroundColor: _storefrontBackground,
      appBar: AppBar(
        toolbarHeight: BulkaLayout.appBarHeight(context),
        backgroundColor: _storefrontBackground,
        elevation: 0,
        leadingWidth: sideWidth,
        leading: Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: context.bulkaColors.brandBrown,
            ),
            onPressed: _loading
                ? null
                : () {
                    _update(() {
                      _registerStep = false;
                      _cashierInviteChecking = false;
                      _error = null;
                    });
                  },
            tooltip: 'back_tooltip'.tr,
          ),
        ),
        title: _BulkaPageTitle(
          'reg_title'.tr,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        centerTitle: true,
        actions: [
          SizedBox(
            width: sideWidth,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (widget.onClose != null)
                  IconButton(
                    onPressed: _loading ? null : widget.onClose,
                    tooltip: 'close_tooltip'.tr,
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: _buildLanguageBadge(),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF6F2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFDEC588),
                        width: 2,
                      ),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Image.asset('assets/brand/bulka_logo.png'),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'reg_gender_label'.tr,
                  style: TextStyle(
                    fontFamily: _headingFont,
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: BulkaTypeScale.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _buildGenderOption('m', 'reg_male'.tr)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildGenderOption('f', 'reg_female'.tr)),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale = MediaQuery.textScalerOf(context).scale(1);
                    final stackFields =
                        constraints.maxWidth < 360 || textScale > 1.2;
                    final nameField = _buildRegTextField(
                      controller: _nameController,
                      label: 'reg_name_hint'.tr,
                      errorText: _error == 'reg_err_name'.tr ? _error : null,
                      autofillHints: const [AutofillHints.givenName],
                      textInputAction: TextInputAction.next,
                    );
                    final surnameField = _buildRegTextField(
                      controller: _surnameController,
                      label: 'reg_surname_hint'.tr,
                      autofillHints: const [AutofillHints.familyName],
                      textInputAction: TextInputAction.next,
                    );
                    if (stackFields) {
                      return Column(
                        children: [
                          nameField,
                          const SizedBox(height: 12),
                          surnameField,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: nameField),
                        const SizedBox(width: 12),
                        Expanded(child: surnameField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                _buildDateField(context),
                const SizedBox(height: 12),
                _buildReadOnlyPhoneField(),
                const SizedBox(height: 12),
                const _ReferralRegistrationField(),
                const SizedBox(height: 12),
                _CashierRegistrationField(
                  enabled: !_loading,
                  onLookup: widget.onLookupCashierInvite,
                  onScan: widget.onScanCashierInvite,
                  onChanged: (token) => _cashierInviteToken = token,
                  onBusyChanged: (busy) {
                    if (mounted) _update(() => _cashierInviteChecking = busy);
                  },
                ),
                const SizedBox(height: 20),
                _buildRegistrationConsent(context),
                if (_error != null && _error != _dateProblem) ...[
                  const SizedBox(height: 16),
                  _LoginAlert(message: _error!, icon: Icons.info_rounded),
                ],
                const SizedBox(height: 24),
                _AuthSubmitButton(
                  text: 'reg_next_btn'.tr,
                  loading: _loading,
                  onPressed: _loading || _cashierInviteChecking
                      ? null
                      : _submitRegister,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bonusCard(String caption, {bool phoneLabel = false}) =>
      Transform.rotate(
        angle: -.085,
        child: Container(
          width: 299,
          height: 156,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xffffb400),
            borderRadius: BorderRadius.circular(21),
            boxShadow: const [
              BoxShadow(
                color: Color(0x22794007),
                offset: Offset(0, 9),
                blurRadius: 19,
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/brand/launch-brandbook-pattern.webp',
                scale: 2.5,
                repeat: ImageRepeat.repeat,
                fit: BoxFit.none,
              ),
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xffffce4b),
                      Color(0xffffce4b),
                      Color(0xbbffbf15),
                      Color(0x78ffbf15),
                    ],
                    stops: [0, .3, .68, 1],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(19),
                  child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Image.asset(
                          'assets/brand/launch-brandbook-logo.webp',
                          width: 77,
                          semanticLabel: 'Bulka',
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'reg_bonus_card'.tr,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: _bulkaBrown,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircleAvatar(
                              radius: 9,
                              backgroundColor: Color(0xfffff7dc),
                              child: Icon(
                                Icons.check_rounded,
                                size: 15,
                                color: _bulkaBrown,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              caption,
                              semanticsLabel: phoneLabel
                                  ? "${'reg_phone_label'.tr} $caption"
                                  : caption,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _bulkaBrown,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  Widget _webNewPassword(BuildContext context) {
    final password = _passwordController.text;
    final count = [
      password.length >= 8,
      RegExp(r'[\p{L}]', unicode: true).hasMatch(password),
      RegExp(r'[0-9]').hasMatch(password),
    ].where((ok) => ok).length;
    final tooLong = utf8.encode(password).length > 72;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    const paper = Color(0xfffffdfa);
    return Scaffold(
      backgroundColor: const Color(0xfffbefda),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final hero = keyboard
                ? 70.0
                : box.maxHeight < 710
                ? 205.0
                : 237.0;
            return SingleChildScrollView(
              key: const ValueKey('new-password-scroll'),
              child: Column(
                children: [
                  SizedBox(
                    height: hero,
                    child: Stack(
                      children: [
                        if (!keyboard)
                          Positioned.fill(
                            top: 54,
                            bottom: 13,
                            left: 25,
                            right: 25,
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _bonusCard('reg_number_verified'.tr),
                              ),
                            ),
                          ),
                        if (widget.onClose != null)
                          Positioned(
                            top: 10,
                            right: 14,
                            child: IconButton.filledTonal(
                              style: IconButton.styleFrom(
                                backgroundColor: paper,
                                foregroundColor: _bulkaBrown,
                                minimumSize: const Size.square(44),
                              ),
                              tooltip: 'close_tooltip'.tr,
                              onPressed: _loading ? null : widget.onClose,
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      minHeight: max(0.0, box.maxHeight - hero),
                    ),
                    decoration: const BoxDecoration(
                      color: paper,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(29),
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      23,
                      keyboard ? 16 : 32,
                      23,
                      20,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'auth_new_password'.tr,
                          style: const TextStyle(
                            fontFamily: _headingFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 28,
                            letterSpacing: -.9,
                            color: _bulkaBrown,
                          ),
                        ),
                        const SizedBox(height: 24),
                        _buildPasswordField(
                          controller: _passwordController,
                          label: 'auth_new_password'.tr,
                          confirm: false,
                          newPassword: true,
                        ),
                        const SizedBox(height: 13),
                        _buildPasswordField(
                          controller: _confirmPasswordController,
                          label: 'reg_repeat_password'.tr,
                          confirm: true,
                          newPassword: true,
                        ),
                        const SizedBox(height: 16),
                        Semantics(
                          label: 'reg_password_progress'.trArgs({
                            'count': '$count',
                          }),
                          child: Row(
                            children: [
                              for (int n = 0; n < 3; n++) ...[
                                if (n > 0) const SizedBox(width: 5),
                                Expanded(
                                  child: AnimatedContainer(
                                    duration: BulkaMotion.reduced(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 180),
                                    height: 5,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(4),
                                      color: tooLong
                                          ? _authErrorRed
                                          : n < count
                                          ? _bulkaYellow
                                          : const Color(0xffede4d9),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'auth_password_rules'.tr,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: tooLong || _error == 'auth_password_rules'.tr
                                ? _authErrorRed
                                : _loginMuted,
                          ),
                        ),
                        if (_error != null &&
                            _error != 'auth_password_rules'.tr) ...[
                          const SizedBox(height: 12),
                          _LoginAlert(
                            message: _error!,
                            icon: Icons.info_rounded,
                          ),
                        ],
                        SizedBox(height: _error == null ? 40 : 16),
                        _AuthSubmitButton(
                          text: 'continue_btn'.tr,
                          loading: _loading,
                          prominent: true,
                          patterned: true,
                          onPressed: _loading
                              ? null
                              : _completePhoneRegistrationPassword,
                        ),
                        const SizedBox(height: 9),
                        TextButton(
                          onPressed: _loading ? null : _changeOtpPhone,
                          style: TextButton.styleFrom(
                            foregroundColor: _bulkaBrown,
                          ),
                          child: Text('auth_back_to_login'.tr),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _webRegistration(BuildContext context) {
    const paper = Color(0xfffffdfa), cream = Color(0xfffbefda);
    final phone = _fullPhone.replaceFirstMapped(
      RegExp(r'^(\+7)(\d{3})(\d{3})(\d{2})(\d{2})$'),
      (m) => [for (int i = 1; i <= 5; i++) m[i]].join(' '),
    );
    final card = _bonusCard(phone, phoneLabel: true);
    final name = _buildRegTextField(
      controller: _nameController,
      label: "${'reg_name_hint'.tr} *",
      autofillHints: const [AutofillHints.givenName],
      textInputAction: TextInputAction.next,
      errorText: _error == 'reg_err_name'.tr ? _error : null,
    );
    final surname = _buildRegTextField(
      controller: _surnameController,
      label: 'reg_surname_hint'.tr,
      autofillHints: const [AutofillHints.familyName],
      textInputAction: TextInputAction.next,
    );
    const gap = SizedBox(height: 11);
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final narrow =
                viewport.maxWidth < 350 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.15;
            final hero = viewport.maxHeight < 750 ? 211.0 : 228.0;
            return SingleChildScrollView(
              key: const ValueKey('reg-card-scroll'),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                children: [
                  SizedBox(
                    height: hero,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          top: 55,
                          bottom: 9,
                          left: 25,
                          right: 25,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: card,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 7, 12, 0),
                          child: Row(
                            children: [
                              IconButton.filledTonal(
                                style: IconButton.styleFrom(
                                  backgroundColor: paper,
                                  foregroundColor: _bulkaBrown,
                                ),
                                tooltip: 'back_tooltip'.tr,
                                icon: const Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  size: 18,
                                ),
                                onPressed: _loading
                                    ? null
                                    : () => _update(() {
                                        _registerStep = false;
                                        _cashierInviteChecking = false;
                                        _error = null;
                                      }),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  backgroundColor: paper,
                                  foregroundColor: _bulkaBrown,
                                ),
                                onPressed: _showLanguageBottomSheet,
                                icon: const Icon(
                                  Icons.language_rounded,
                                  size: 18,
                                ),
                                label: Text(_langCode),
                              ),
                              if (widget.onClose != null)
                                IconButton.filledTonal(
                                  style: IconButton.styleFrom(
                                    backgroundColor: paper,
                                    foregroundColor: _bulkaBrown,
                                  ),
                                  tooltip: 'close_tooltip'.tr,
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: _loading ? null : widget.onClose,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    constraints: BoxConstraints(
                      minHeight: max(0.0, viewport.maxHeight - hero),
                    ),
                    decoration: const BoxDecoration(
                      color: paper,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(29),
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      viewport.maxWidth < 350 ? 16 : 23,
                      24,
                      viewport.maxWidth < 350 ? 16 : 23,
                      21,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'reg_finish_card'.tr,
                              style: const TextStyle(
                                fontFamily: _headingFont,
                                fontWeight: FontWeight.w700,
                                fontSize: 23,
                                letterSpacing: -.8,
                                color: _bulkaBrown,
                              ),
                            ),
                            const SizedBox(height: 19),
                            if (narrow) ...[
                              name,
                              gap,
                              surname,
                            ] else
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: name),
                                  const SizedBox(width: 10),
                                  Expanded(child: surname),
                                ],
                              ),
                            gap,
                            Row(
                              children: [
                                Expanded(
                                  child: _buildGenderOption('m', 'reg_male'.tr),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _buildGenderOption(
                                    'f',
                                    'reg_female'.tr,
                                  ),
                                ),
                              ],
                            ),
                            gap,
                            _buildDateField(context),
                            gap,
                            _RegistrationFold(
                              label: 'reg_invite_toggle'.tr,
                              icon: Icons.local_offer_outlined,
                              child: const _ReferralRegistrationField(),
                            ),
                            gap,
                            _RegistrationFold(
                              label: 'cashier_helped_me'.tr,
                              icon: Icons.qr_code_scanner_rounded,
                              cashier: true,
                              child: _CashierRegistrationField(
                                enabled: !_loading,
                                onLookup: widget.onLookupCashierInvite,
                                onScan: widget.onScanCashierInvite,
                                onChanged: (token) =>
                                    _cashierInviteToken = token,
                                onBusyChanged: (busy) {
                                  if (mounted)
                                    _update(
                                      () => _cashierInviteChecking = busy,
                                    );
                                },
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            gap,
                            _buildRegistrationConsent(context),
                            if (_error != null && _error != _dateProblem) ...[
                              gap,
                              _LoginAlert(
                                message: _error!,
                                icon: Icons.info_rounded,
                              ),
                            ],
                            gap,
                            _AuthSubmitButton(
                              prominent: true,
                              patterned: true,
                              text: 'auth_create_account'.tr,
                              loading: _loading,
                              onPressed: _loading || _cashierInviteChecking
                                  ? null
                                  : _submitRegister,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  InputDecoration _cardDecoration(
    String label, {
    IconData? icon,
    String? error,
  }) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide(color: c),
    );
    return InputDecoration(
      labelText: label,
      errorText: error,
      filled: true,
      fillColor: Colors.white,
      prefixIcon: icon == null
          ? null
          : Icon(icon, size: 20, color: const Color(0xff90542d)),
      labelStyle: const TextStyle(fontSize: 15, color: _loginMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: border(const Color(0xffebdbc9)),
      focusedBorder: border(const Color(0xffd88700)),
      border: border(const Color(0xffebdbc9)),
    );
  }

  Widget _buildRegistrationConsent(BuildContext context) {
    return Row(
      children: [
        Semantics(
          label: 'reg_terms_compact'.tr,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Checkbox(
              key: const ValueKey('registration-consent'),
              value: _termsAccepted,
              onChanged: _loading
                  ? null
                  : (value) => _update(() => _termsAccepted = value ?? false),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextButton(
            key: const ValueKey('registration-conditions'),
            onPressed: () => _showRegistrationConditions(context),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              alignment: Alignment.centerLeft,
              minimumSize: const Size(44, 44),
              padding: EdgeInsets.zero,
              textStyle: const TextStyle(
                fontFamily: _descriptionFont,
                fontSize: BulkaTypeScale.bodySmall,
                fontWeight: FontWeight.w500,
                height: 1.3,
                decoration: TextDecoration.underline,
              ),
            ),
            child: Text('reg_terms_compact'.tr),
          ),
        ),
      ],
    );
  }

  Future<void> _showRegistrationConditions(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        sheetAnimationStyle: BulkaMotion.sheetStyle(context),
        backgroundColor: _storefrontBackground,
        barrierLabel: 'close_tooltip'.tr,
        builder: (context) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('registration-legal-documents'),
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'reg_legal_documents'.tr,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('registration-legal-close'),
                      tooltip: 'close_tooltip'.tr,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                for (final document in const [
                  (page: 'public-offer', label: 'reg_offer_short'),
                  (page: 'terms', label: 'reg_terms_short'),
                  (page: 'privacy', label: 'reg_privacy_short'),
                ])
                  TextButton(
                    key: ValueKey('registration-legal-${document.page}'),
                    onPressed: () => launchUrl(
                      bulkaLegalPageUri(document.page),
                      mode: LaunchMode.platformDefault,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                      minimumSize: const Size(44, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(
                        fontFamily: _descriptionFont,
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(document.label.tr)),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right_rounded, size: 20),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Widget _buildGenderOption(String value, String label) {
    final selected = _selectedGender == value;
    if (_useBrandedLogin)
      return Semantics(
        selected: selected,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            foregroundColor: _bulkaBrown,
            backgroundColor: selected
                ? const Color(0xffffe59b)
                : const Color(0xfff8f3ec),
          ),
          onPressed: _loading
              ? null
              : () => _update(() => _selectedGender = selected ? null : value),
          icon: Icon(
            selected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 18,
          ),
          label: Text(label, style: const TextStyle(fontSize: 14)),
        ),
      );

    final colors = context.bulkaColors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(BulkaRadii.control),
        child: InkWell(
          onTap: () => _update(() => _selectedGender = value),
          borderRadius: BorderRadius.circular(BulkaRadii.control),
          child: BulkaButtonSurface(
            ink: true,
            tone: selected ? BulkaButtonTone.choice : BulkaButtonTone.secondary,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected ? Colors.white : colors.brandBrown,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: selected ? Colors.white : colors.brandBrown,
                        fontSize: BulkaTypeScale.bodySmall,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegTextField({
    required TextEditingController controller,
    required String label,
    String? errorText,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
    TextInputAction? textInputAction,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      autocorrect: keyboardType != TextInputType.emailAddress,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: BulkaTypeScale.body,
      ),
      decoration: _useBrandedLogin
          ? _cardDecoration(
              label,
              icon: Icons.person_outline_rounded,
              error: errorText,
            )
          : _authInputDecoration(
              context: context,
              label: label,
              error: errorText,
            ).copyWith(errorText: errorText),
    );
  }

  Widget _buildDateField(BuildContext context) {
    return TextFormField(
      initialValue: _birthdate,
      keyboardType: TextInputType.number,
      inputFormatters: [
        TextInputFormatter.withFunction((oldValue, newValue) {
          var text = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
          if (text.length > 8) text = text.substring(0, 8);
          var formatted = '';
          for (int i = 0; i < text.length; i++) {
            if (i == 2 || i == 4) formatted += '.';
            formatted += text[i];
          }
          return TextEditingValue(
            text: formatted,
            selection: TextSelection.collapsed(offset: formatted.length),
          );
        }),
      ],
      onChanged: (val) => _update(() {
        if (_error == _dateProblem) _error = null;
        _birthdate = val;
      }),
      autovalidateMode: AutovalidateMode.always,
      validator: (val) =>
          (val?.length == 10 || _error == _dateProblem) ? _dateProblem : null,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: BulkaTypeScale.body,
      ),
      decoration: _useBrandedLogin
          ? _cardDecoration('reg_dob_hint'.tr).copyWith(
              errorMaxLines: 3,
              suffixIcon: const Icon(
                Icons.calendar_today_rounded,
                size: 20,
                color: _bulkaBrown,
              ),
            )
          : _authInputDecoration(
              context: context,
              label: 'reg_dob_hint'.tr,
            ).copyWith(
              suffixIcon: const Icon(Icons.calendar_today_rounded, size: 20),
            ),
    );
  }

  Widget _buildReadOnlyPhoneField() {
    final phoneText = _fullPhone;
    return Semantics(
      readOnly: true,
      textField: true,
      label: 'reg_phone_label'.tr,
      value: phoneText,
      child: InputDecorator(
        decoration:
            _authInputDecoration(
              context: context,
              label: 'reg_phone_label'.tr,
            ).copyWith(
              suffixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
            ),
        child: Text(
          phoneText,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: BulkaTypeScale.body,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageBadge() {
    final colors = context.bulkaColors;
    return Tooltip(
      message: 'language_tooltip'.tr,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(BulkaRadii.control),
        child: InkWell(
          onTap: _showLanguageBottomSheet,
          borderRadius: BorderRadius.circular(BulkaRadii.control),
          child: BulkaButtonSurface(
            ink: true,
            tone: BulkaButtonTone.secondary,
            shadows: BulkaButtonSurface.softShadow,
            child: Container(
              constraints: const BoxConstraints(minHeight: BulkaTouch.minimum),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.language_rounded,
                    color: colors.brandBrown,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _langCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: _headingFont,
                        color: colors.brandBrown,
                        fontSize: BulkaTypeScale.bodySmall,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _phoneStep(BuildContext context) {
    final isLogin = _flow == _CustomerAuthFlow.login;
    final isRegistration = _flow == _CustomerAuthFlow.registration;
    final needsPhoneCheck = _needsPhoneCheck;
    final patterned = isLogin && _useBrandedLogin;
    final invalidCodeError = _hasInvalidPhoneCode
        ? 'auth_invalid_mobile_code'.tr
        : null;
    final phoneStyle = TextStyle(
      fontFamily: _headingFont,
      color: Theme.of(context).colorScheme.onSurface,
      fontSize: BulkaTypeScale.titleSmall,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
      height: 1.25,
    );
    return [
      if (!isLogin) ...[
        _AuthStepHeader(
          step: isRegistration
              ? 'auth_registration_badge'.tr
              : 'auth_recovery_badge'.tr,
          title: isRegistration
              ? 'auth_registration_title'.tr
              : 'auth_recovery_title'.tr,
          subtitle: isRegistration
              ? 'auth_registration_subtitle'.tr
              : 'auth_recovery_subtitle'.tr,
        ),
        const SizedBox(height: 22),
      ],
      Semantics(
        label: 'phone_label'.tr,
        child: TextField(
          key: const ValueKey('auth-phone-field'),
          controller: _phoneController,
          enabled: !_loading,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: const [_CustomerPhoneInputFormatter()],
          textInputAction:
              needsPhoneCheck || _flow == _CustomerAuthFlow.passwordReset
              ? TextInputAction.done
              : TextInputAction.next,
          onSubmitted: (_) {
            if (needsPhoneCheck) _startPhoneConfirmation();
          },
          style: phoneStyle,
          onChanged: (_) {
            if (_phonePasswordReady) {
              _phonePasswordReady = false;
              _passwordController.clear();
              _passwordVisible = false;
            }
            _update(() => _error = null);
            _syncRecoveryRetry();
          },
          decoration:
              _authInputDecoration(
                context: context,
                label: '000 000 0000',
                outlined: true,
                error:
                    const [
                      'auth_password_required',
                      'auth_password_rules',
                      'auth_password_too_long',
                      'auth_passwords_mismatch',
                    ].any((key) => _error == key.tr)
                    ? null
                    : _error,
              ).copyWith(
                fillColor: Colors.white,
                hoverColor: Colors.transparent,
                prefixIconConstraints: BoxConstraints(
                  minHeight: patterned ? 56 : 48,
                ),
                prefixIcon: _KazakhstanPhonePrefix(style: phoneStyle),
                floatingLabelBehavior: FloatingLabelBehavior.never,
                errorText: invalidCodeError,
                errorMaxLines: 2,
              ),
        ),
      ),
      if (_flow != _CustomerAuthFlow.passwordReset && !needsPhoneCheck) ...[
        if (isLogin)
          TweenAnimationBuilder<double>(
            key: const ValueKey('password-layers'),
            duration: BulkaMotion.duration(
              context,
              const Duration(milliseconds: 625),
            ),
            tween: Tween(begin: 0.0, end: 1.0),
            builder: (context, t, _) {
              final ms = BulkaMotion.reduced(context) ? 625.0 : t * 625;
              return ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: _loginProgress(ms, 0, 420),
                  child: Opacity(
                    opacity: _loginProgress(ms, 0, 450),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: _buildPasswordField(
                        controller: _passwordController,
                        label: 'auth_password_label'.tr,
                        confirm: false,
                        newPassword: false,
                        elapsed: ms,
                      ),
                    ),
                  ),
                ),
              );
            },
          )
        else ...[
          const SizedBox(height: 10),
          _buildPasswordField(
            controller: _passwordController,
            label: 'auth_password_label'.tr,
            confirm: false,
            newPassword: isRegistration,
          ),
        ],
      ],
      if (isRegistration) ...[
        const SizedBox(height: 10),
        _buildPasswordField(
          controller: _confirmPasswordController,
          label: 'auth_password_confirm'.tr,
          confirm: true,
          newPassword: true,
        ),
        const SizedBox(height: 8),
        Text(
          'auth_password_rules'.tr,
          style: TextStyle(
            color: context.bulkaColors.mutedText,
            fontSize: BulkaTypeScale.caption,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(
              Icons.phone_outlined,
              size: 18,
              color: context.bulkaColors.mutedText,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'otp_sms_delivery_note'.tr,
                style: TextStyle(
                  color: context.bulkaColors.mutedText,
                  fontSize: BulkaTypeScale.caption,
                ),
              ),
            ),
          ],
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 10),
        _LoginAlert(message: _error!, icon: Icons.info_rounded),
      ],
      SizedBox(
        height: patterned
            ? 14
            : isLogin
            ? 18
            : 26,
      ),
      TweenAnimationBuilder<double>(
        key: ValueKey('login-shake-$_passwordRejections'),
        duration: BulkaMotion.duration(
          context,
          const Duration(milliseconds: 360),
        ),
        tween: Tween(
          begin:
              isLogin && _error == 'error_login'.tr && _passwordRejections > 0
              ? 0.0
              : 1.0,
          end: 1.0,
        ),
        builder: (context, t, child) {
          const x = [0.0, 4.0, -4.0, 3.0, 0.0];
          final i = min(3, (t * 4).floor());
          final phase = Curves.easeInOut.transform(t * 4 - i);
          return Transform.translate(
            key: const ValueKey('login-offset'),
            offset: Offset(x[i] + (x[i + 1] - x[i]) * phase, 0),
            child: child,
          );
        },
        child: _AuthSubmitButton(
          prominent: isLogin,
          patterned: patterned,
          text: needsPhoneCheck
              ? 'continue_btn'.tr
              : isLogin
              ? 'auth_login_button'.tr
              : isRegistration
              ? 'auth_confirm_whatsapp'.tr
              : _recoveryRetrySeconds > 0
              ? _recoveryRetryLabel
              : 'auth_recovery_button'.tr,
          loading: _loading,
          onPressed:
              _hasValidPhone &&
                  (_flow != _CustomerAuthFlow.passwordReset ||
                      (_recoveryRetryLoaded && _recoveryRetrySeconds == 0))
              ? isLogin && !needsPhoneCheck
                    ? _login
                    : _startPhoneConfirmation
              : null,
        ),
      ),
      if (!isLogin) ...[
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: () => _selectFlow(_CustomerAuthFlow.login),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: Text('auth_back_to_login'.tr),
        ),
      ],
    ];
  }

  List<Widget> _registrationPasswordStep() => [
    _AuthStepHeader(title: 'auth_new_password'.tr),
    const SizedBox(height: 18),
    _buildPasswordField(
      controller: _passwordController,
      label: 'auth_new_password'.tr,
      confirm: false,
      newPassword: true,
    ),
    const SizedBox(height: 10),
    _buildPasswordField(
      controller: _confirmPasswordController,
      label: 'auth_password_confirm'.tr,
      confirm: true,
      newPassword: true,
    ),
    const SizedBox(height: 8),
    Text('auth_password_rules'.tr, style: const TextStyle(color: _loginMuted)),
    if (_error != null) ...[
      const SizedBox(height: 10),
      _LoginAlert(message: _error!, icon: Icons.info_rounded),
    ],
    const SizedBox(height: 18),
    _AuthSubmitButton(
      text: 'continue_btn'.tr,
      loading: _loading,
      onPressed: _loading ? null : _completePhoneRegistrationPassword,
    ),
    TextButton(
      onPressed: _loading ? null : _changeOtpPhone,
      child: Text('auth_back_to_login'.tr),
    ),
  ];

  Widget _buildAccountLinks() {
    final linkStyle = TextButton.styleFrom(
      foregroundColor: _loginMuted,
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
      textStyle: const TextStyle(
        fontFamily: _descriptionFont,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
    if (_adminLogin) {
      return Center(
        child: TextButton(
          key: const ValueKey('auth-method-phone'),
          onPressed: _loading ? null : () => _selectAdminLogin(false),
          style: linkStyle,
          child: Text('auth_back_to_login'.tr),
        ),
      );
    }
    return Column(
      children: [
        if (!_usesPhoneFirst)
          TextButton(
            key: const ValueKey('create-account-button'),
            onPressed: _loading
                ? null
                : () => _selectFlow(_CustomerAuthFlow.registration),
            style: linkStyle.copyWith(
              foregroundColor: const WidgetStatePropertyAll(_loginText),
            ),
            child: Text('auth_create_account'.tr),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              key: const ValueKey('forgot-password-button'),
              onPressed: _loading
                  ? null
                  : () => _selectFlow(_CustomerAuthFlow.passwordReset),
              style: linkStyle,
              child: Text('auth_forgot_password'.tr),
            ),
            TextButton(
              key: const ValueKey('auth-method-password'),
              onPressed: _loading ? null : () => _selectAdminLogin(true),
              style: linkStyle,
              child: Text('auth_sign_in_by_login'.tr),
            ),
            if (widget.onChildLogin != null)
              TextButton(
                key: const ValueKey('family-child-login-link'),
                onPressed: _loading
                    ? null
                    : () => _update(() => _childLogin = true),
                style: linkStyle,
                child: Text('auth_sign_in_for_children'.tr),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required String label,
    required bool confirm,
    required bool newPassword,
    double? elapsed,
  }) {
    Widget layer(int index, Widget child) {
      if (elapsed == null) return child;
      final t = _loginProgress(elapsed, 130 + index * 65, 300);
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      );
    }

    final visible = confirm ? _confirmPasswordVisible : _passwordVisible;
    return TextField(
      key: ValueKey(
        confirm ? 'auth-confirm-password-field' : 'auth-password-field',
      ),
      controller: controller,
      enabled: !_loading,
      obscureText: !visible,
      enableSuggestions: false,
      autocorrect: false,
      autofillHints: [
        newPassword ? AutofillHints.newPassword : AutofillHints.password,
      ],
      textInputAction: confirm ? TextInputAction.done : TextInputAction.next,
      onChanged: (_) => _update(() => _error = null),
      onSubmitted: (_) {
        if (_flow == _CustomerAuthFlow.login) _login();
        if (_flow == _CustomerAuthFlow.registration && confirm) {
          if (_newPasswordStep) {
            _completePhoneRegistrationPassword();
          } else {
            _startPhoneConfirmation();
          }
        }
      },
      decoration:
          (_useBrandedLogin && _newPasswordStep
                  ? _cardDecoration(
                      label,
                      icon: Icons.lock_outline_rounded,
                    ).copyWith(
                      enabledBorder:
                          _error != null &&
                              confirm ==
                                  (_error == 'auth_passwords_mismatch'.tr)
                          ? OutlineInputBorder(
                              borderRadius: BorderRadius.circular(28),
                              borderSide: const BorderSide(
                                color: _authErrorRed,
                              ),
                            )
                          : null,
                    )
                  : _authInputDecoration(
                      context: context,
                      label: label,
                      outlined: true,
                      animatedLabel: elapsed == null
                          ? null
                          : layer(1, Text(label)),
                      error: _error == 'auth_passwords_mismatch'.tr
                          ? (confirm ? _error : null)
                          : (confirm ? null : _error),
                      icon: Icons.lock_outline_rounded,
                    ))
              .copyWith(
                fillColor: Colors.white,
                hoverColor: Colors.transparent,
                prefixIcon: elapsed == null
                    ? null
                    : layer(
                        0,
                        const Icon(Icons.lock_outline_rounded, size: 18),
                      ),
                suffixIcon: layer(
                  3,
                  IconButton(
                    tooltip: visible
                        ? 'auth_hide_password'.tr
                        : 'auth_show_password'.tr,
                    onPressed: () {
                      _update(() {
                        if (confirm) {
                          _confirmPasswordVisible = !visible;
                        } else {
                          _passwordVisible = !visible;
                        }
                      });
                    },
                    icon: Icon(
                      visible
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                    ),
                  ),
                ),
              ),
    );
  }
}

class _KazakhstanPhonePrefix extends StatelessWidget {
  const _KazakhstanPhonePrefix({required this.style});

  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 14, end: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SvgPicture.asset(
              'assets/brand/kazakhstan-flag.svg',
              key: const ValueKey('auth-kazakhstan-flag'),
              width: 38,
              height: 19,
              excludeFromSemantics: true,
            ),
          ),
          const SizedBox(width: 8),
          Text('+7', style: style),
        ],
      ),
    );
  }
}

class _CustomerPhoneInputFormatter extends TextInputFormatter {
  const _CustomerPhoneInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;

    var text = newValue.text;
    var selection = newValue.selection;
    final editOffset = selection.extentOffset;
    if (selection.isCollapsed &&
        oldValue.selection.isCollapsed &&
        editOffset > 0 &&
        editOffset < text.length &&
        oldValue.text.length == text.length + 1 &&
        oldValue.text[editOffset] == ' ' &&
        oldValue.text.replaceRange(editOffset, editOffset + 1, '') == text) {
      // Delete a digit when Backspace or Delete lands on a generated space.
      final backwards = oldValue.selection.extentOffset > editOffset;
      final digitOffset = backwards ? editOffset - 1 : editOffset;
      text = text.replaceRange(digitOffset, digitOffset + 1, '');
      selection = TextSelection.collapsed(offset: digitOffset);
    }

    final digits = text.onlyDigits.join();
    final oldDigitCount = oldValue.text.onlyDigits.length;
    final hasCountryPrefix =
        digits.length == 11 &&
        (text.trimLeft().startsWith('+') ||
            digits.length - oldDigitCount > 1 ||
            oldValue.selection.end - oldValue.selection.start ==
                oldValue.text.length) &&
        (digits.startsWith('7') || digits.startsWith('8'));
    final prefixLength = hasCountryPrefix ? 1 : 0;
    final national = digits.substring(
      prefixLength,
      min(digits.length, prefixLength + 10),
    );
    final formatted = [
      national.substring(0, min(3, national.length)),
      if (national.length > 3) national.substring(3, min(6, national.length)),
      if (national.length > 6) national.substring(6),
    ].join(' ');
    if (formatted == newValue.text) return newValue;

    int formattedOffset(int offset) {
      final digitsBefore = text
          .substring(0, offset.clamp(0, text.length))
          .onlyDigits
          .length;
      final nationalOffset = (digitsBefore - prefixLength).clamp(
        0,
        national.length,
      );
      return nationalOffset +
          (nationalOffset > 3 ? 1 : 0) +
          (nationalOffset > 6 ? 1 : 0);
    }

    return TextEditingValue(
      text: formatted,
      selection: selection.isValid
          ? TextSelection(
              baseOffset: formattedOffset(selection.baseOffset),
              extentOffset: formattedOffset(selection.extentOffset),
              affinity: selection.affinity,
              isDirectional: selection.isDirectional,
            )
          : TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class _RegistrationFold extends StatefulWidget {
  const _RegistrationFold({
    required this.label,
    required this.icon,
    required this.child,
    this.cashier = false,
  });
  final String label;
  final IconData icon;
  final Widget child;
  final bool cashier;
  @override
  State<_RegistrationFold> createState() => _RegistrationFoldState();
}

class _RegistrationFoldState extends State<_RegistrationFold> {
  bool open = false;
  @override
  void initState() {
    super.initState();
    if (widget.cashier) {
      open = PendingCashierInvite.tokenNotifier.value != null;
      PendingCashierInvite.tokenNotifier.addListener(_onInvite);
    } else {
      PendingReferral.read().then((code) {
        if (mounted && code != null && code.isNotEmpty)
          setState(() => open = true);
      });
    }
  }

  void _onInvite() {
    if (mounted && PendingCashierInvite.tokenNotifier.value != null)
      setState(() => open = true);
  }

  @override
  void dispose() {
    if (widget.cashier)
      PendingCashierInvite.tokenNotifier.removeListener(_onInvite);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = BulkaMotion.reduced(context)
        ? Duration.zero
        : const Duration(milliseconds: 190);
    return Material(
      color: const Color(0xfff8f3ec),
      borderRadius: BorderRadius.circular(17),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Semantics(
            expanded: open,
            child: InkWell(
              onTap: () {
                FocusScope.of(context).unfocus();
                setState(() => open = !open);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(widget.icon, color: const Color(0xff90542d), size: 20),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        widget.label,
                        style: const TextStyle(
                          color: _bulkaBrown,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: duration,
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: _bulkaBrown,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: duration,
            alignment: Alignment.topCenter,
            child: Visibility(
              visible: open,
              maintainState: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

double _loginProgress(double ms, int start, int duration) => const Cubic(
  .2,
  .76,
  .23,
  1,
).transform(((ms - start) / duration).clamp(0.0, 1.0));
