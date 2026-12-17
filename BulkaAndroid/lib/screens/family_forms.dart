part of '../main.dart';

class FamilyFormScreen extends StatefulWidget {
  const FamilyFormScreen({
    required this.api,
    this.child = false,
    this.member,
    super.key,
  });
  final BulkaApiClient api;
  final bool child;
  final Map<String, dynamic>? member;
  @override
  State<FamilyFormScreen> createState() => _FamilyFormScreenState();
}

class _FamilyFormScreenState extends State<FamilyFormScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _login = TextEditingController();
  final _password = TextEditingController();
  final _limit = TextEditingController(text: '0');
  String _relation = 'wife';
  bool _blocked = false;
  bool _visible = false;
  bool _loading = false;
  String? _error;
  bool _recipientMissing = false;
  bool get _editing => widget.member != null;
  bool get _child =>
      _editing ? widget.member!['isChild'] == true : widget.child;
  static const _adultRoles = [
    'wife',
    'husband',
    'mother',
    'father',
    'sister',
    'brother',
    'grandmother',
    'grandfather',
  ];

  @override
  void initState() {
    super.initState();
    if (_editing) {
      _limit.text = _asInt(widget.member!['dailyLimit']).toString();
      _blocked = widget.member!['blocked'] == true;
    }
  }

  String? _required(String? value) =>
      value?.trim().isNotEmpty == true ? null : _familyText('required');
  String? _passwordError(String? value) {
    final password = value ?? '';
    if (_editing && password.isEmpty) return null;
    if (password.length < 8) return _familyText('passwordShort');
    if (utf8.encode(password).length > 72) return 'auth_password_too_long'.tr;
    final hasLetter = RegExp(r'\p{L}', unicode: true).hasMatch(password);
    final hasDigit = RegExp(r'\p{N}', unicode: true).hasMatch(password);
    if (!hasLetter && !hasDigit) return _familyText('passwordHint');
    if (!hasLetter) return _familyText('passwordLetter');
    if (!hasDigit) return _familyText('passwordDigit');
    return null;
  }

  bool _paymentStep = false;
  bool _manualAmount = false;
  bool get _invite => !_editing && !_child;

  void _continueInvite() {
    if (_recipientMissing || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _paymentStep = true);
  }

  void _previousStep() {
    FocusScope.of(context).unfocus();
    setState(() {
      _paymentStep = false;
      _error = null;
    });
  }

  Widget _inviteSteps() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          for (var index = 0; index < 2; index++) ...[
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  color: index == 0 || _paymentStep
                      ? _gold
                      : const Color(0xFFEEE2CE),
                ),
              ),
            ),
            if (index == 0) const SizedBox(width: 6),
          ],
        ],
      ),
      const SizedBox(height: 17),
      Semantics(
        liveRegion: true,
        child: Text(
          _familyText(_paymentStep ? 'stepTwo' : 'stepOne'),
          style: TextStyle(fontSize: 12, color: context.bulkaColors.mutedText),
        ),
      ),
      const SizedBox(height: 5),
      Text(
        _familyText(_paymentStep ? 'payFromAccount' : 'inviteWhom'),
        style: const TextStyle(
          fontFamily: _headingFont,
          fontSize: 22,
          color: _ink,
        ),
      ),
      const SizedBox(height: 17),
      if (_paymentStep) _inviteBudget() else _inviteRecipient(),
    ],
  );

  Widget _inviteRecipient() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        label: _familyText('phone'),
        child: TextFormField(
          key: const ValueKey('family-invite-phone'),
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: const [_CustomerPhoneInputFormatter()],
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _continueInvite(),
          forceErrorText: _recipientMissing
              ? _familyText('recipientMissing')
              : null,
          onChanged: (_) {
            if (_recipientMissing) setState(() => _recipientMissing = false);
          },
          autovalidateMode: AutovalidateMode.onUnfocus,
          validator: (value) {
            final digits = (value ?? '').onlyDigits.join();
            return digits.length == 10 &&
                    _kazakhstanMobileCodes.contains(digits.substring(0, 3))
                ? null
                : _familyText('invalidPhone');
          },
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(16),
            ),
            hintText: '000 000 0000',
            hintStyle: TextStyle(
              color: context.bulkaColors.mutedText,
              fontWeight: FontWeight.w400,
              fontSize: 17,
            ),
            prefixIconConstraints: const BoxConstraints(),
            prefixIcon: const _KazakhstanPhonePrefix(
              style: TextStyle(
                fontFamily: _headingFont,
                fontSize: 17,
                color: _ink,
              ),
            ),
            errorMaxLines: 4,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 17,
              horizontal: 12,
            ),
          ),
          style: const TextStyle(
            fontSize: 17,
            color: _ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        _familyText('relation'),
        style: const TextStyle(
          fontFamily: _headingFont,
          fontSize: 15,
          color: _ink,
        ),
      ),
      const SizedBox(height: 10),
      LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
          final columns = constraints.maxWidth >= 340 * scale
              ? 4
              : (constraints.maxWidth >= 160 * scale ? 2 : 1);
          final width = (constraints.maxWidth - 6 * (columns - 1)) / columns;
          return Wrap(
            spacing: 6,
            runSpacing: 8,
            children: [
              for (final role in _adultRoles)
                SizedBox(width: width, child: _roleButton(role)),
            ],
          );
        },
      ),
    ],
  );

  Widget _roleButton(String role) {
    final selected = role == _relation;
    return Semantics(
      selected: selected,
      child: TextButton(
        key: ValueKey('family-role-$role'),
        onPressed: () {
          FocusScope.of(context).unfocus();
          setState(() => _relation = role);
        },
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 46),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
          foregroundColor: _ink,
          backgroundColor: selected ? const Color(0xFFFFDF90) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          side: BorderSide(
            color: selected ? _gold : const Color(0xFFEFE3D3),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Text(
          _familyRole(role),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            letterSpacing: -0.25,
            fontFamily: selected ? _headingFont : 'Montserrat',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  void _editAmount() {
    _limit.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _limit.text.length,
    );
    setState(() => _manualAmount = true);
  }

  void _adjustAmount(int delta) {
    setState(() {
      _limit.text = ((int.tryParse(_limit.text) ?? 0) + delta)
          .clamp(0, 200000)
          .toString();
      _error = null;
    });
  }

  Widget _inviteBudget() {
    final amount = int.tryParse(_limit.text) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              if (_manualAmount) ...[
                _limitField(),
                TextButton(
                  onPressed: _loading
                      ? null
                      : () {
                          if (_form.currentState!.validate()) {
                            FocusScope.of(context).unfocus();
                            setState(() => _manualAmount = false);
                          }
                        },
                  child: Text('payment_done'.tr),
                ),
              ] else ...[
                Text(_familyText('dailyLimit'), style: _rowStyle),
                const SizedBox(height: 12),
                Row(
                  children: [
                    IconButton.filled(
                      tooltip: _familyText('decreaseLimit'),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFF5EEE5),
                        foregroundColor: _ink,
                        disabledBackgroundColor: const Color(0xFFF5EEE5),
                      ),
                      onPressed: _loading || amount <= 0
                          ? null
                          : () => _adjustAmount(-500),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: _loading ? null : _editAmount,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${formatMoney(amount.toDouble())} ₸',
                            style: const TextStyle(
                              fontFamily: _headingFont,
                              fontSize: 29,
                              color: _ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: _familyText('increaseLimit'),
                      style: IconButton.styleFrom(
                        backgroundColor: _gold,
                        foregroundColor: _ink,
                      ),
                      onPressed: _loading || amount >= 200000
                          ? null
                          : () => _adjustAmount(500),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: _loading ? null : _editAmount,
                  icon: const Icon(Icons.edit_outlined, size: 16, color: _ink),
                  label: Text(
                    _familyText('enterAmount'),
                    style: const TextStyle(fontSize: 13, color: _ink),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!_manualAmount)
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 8, 5, 0),
            child: Text(
              _familyText(amount == 0 ? 'limitHint' : 'limitHelp'),
              style: TextStyle(
                fontSize: 12,
                color: context.bulkaColors.mutedText,
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _save() async {
    if (_loading || !_form.currentState!.validate()) return;
    final limit = int.tryParse(_limit.text);
    final hiddenError = limit == null || limit < 0 || limit > 200000
        ? _familyText('invalidLimit')
        : _child
        ? _passwordError(_password.text)
        : null;
    if (hiddenError != null) {
      setState(() => _error = hiddenError);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dailyLimit = int.parse(_limit.text);
      if (_editing) {
        await widget.api.updateFamilyMember(_asString(widget.member!['id']), {
          'dailyLimit': dailyLimit,
          'blocked': _blocked,
          if (_password.text.isNotEmpty) 'password': _password.text,
        });
      } else if (_child) {
        await widget.api.createFamilyChild({
          'name': _name.text.trim(),
          'login': _login.text.trim(),
          'password': _password.text,
          'dailyLimit': dailyLimit,
        });
      } else {
        final digits = _phone.text.onlyDigits.join();
        await widget.api.inviteFamily(
          phone: '+7$digits',
          relation: _relation,
          dailyLimit: dailyLimit,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        bulkaSnackBar(
          content: Text(
            _familyText(
              _editing
                  ? 'updated'
                  : _child
                  ? 'childCreated'
                  : 'inviteSent',
            ),
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (error is ApiException && error.code == 'FAMILY_RECIPIENT_MISSING') {
          _recipientMissing = true;
          _paymentStep = false;
        } else {
          _error = _familyError(error, inviting: _invite);
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_familyText('remove')),
        content: Text(_familyText('removeHelp')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel_btn'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_familyText('remove')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.removeFamilyMember(_asString(widget.member!['id']));
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = _familyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [_phone, _name, _login, _password, _limit]) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _passwordField() => TextFormField(
    controller: _password,
    obscureText: !_visible,
    enableSuggestions: false,
    autocorrect: false,
    autofillHints: const [AutofillHints.newPassword],
    decoration: _decoration('password', Icons.lock_outline_rounded).copyWith(
      helperText: _familyText('passwordHint'),
      errorMaxLines: 3,
      helperMaxLines: 2,
      suffixIcon: IconButton(
        onPressed: () => setState(() => _visible = !_visible),
        tooltip: (_visible ? 'auth_hide_password' : 'auth_show_password').tr,
        icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
      ),
    ),
    validator: _passwordError,
    textInputAction: TextInputAction.next,
  );

  Widget _limitField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        controller: _limit,
        autofocus: _invite,
        readOnly: _loading,
        decoration: InputDecoration(
          labelText: _familyText('limit'),
          helperText: _familyText('limitHint'),
          helperMaxLines: 3,
        ),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        validator: (value) {
          final limit = int.tryParse(value ?? '');
          return limit == null || limit < 0 || limit > 200000
              ? _familyText('invalidLimit')
              : null;
        },
      ),
    ],
  );

  static const _ink = Color(0xFF582914);
  static const _gold = Color(0xFFFFB300);
  static const _rowStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: _ink,
  );
  static const _divider = Divider(
    height: 1,
    thickness: 1,
    indent: 15,
    endIndent: 15,
    color: Color(0xFFF1E9DF),
  );

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: _familyText(label),
    prefixIcon: Icon(icon, color: _ink, size: 21),
    filled: true,
    fillColor: Colors.white,
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    ),
    errorMaxLines: 4,
    helperMaxLines: 3,
  );

  Widget _identity() {
    final member = widget.member!;
    final name = _asString(member['name']);
    final role = _familyRole(_asString(member['relation']));
    final login = _asString(member['login']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(7, 0, 6, 24),
      child: Row(
        children: [
          _FamilyPortrait(name: name, child: _child, size: 72),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontFamily: _headingFont,
                    fontSize: 22,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _child && login.isNotEmpty
                      ? '$role · ${_familyText('login')} $login'
                      : role,
                  style: TextStyle(
                    fontSize: 13,
                    color: context.bulkaColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _disclosure({
    required IconData icon,
    required String title,
    required Widget child,
    Widget? value,
  }) => ExpansionTile(
    tilePadding: const EdgeInsets.symmetric(horizontal: 15),
    childrenPadding: EdgeInsets.fromLTRB(
      12,
      MediaQuery.textScalerOf(context).scale(12),
      12,
      16,
    ),
    shape: const Border(),
    collapsedShape: const Border(),
    iconColor: _ink,
    collapsedIconColor: _ink,
    enabled: !_loading,
    minTileHeight: 60,
    title: Row(
      children: [
        Icon(icon, size: 21, color: _ink),
        const SizedBox(width: 11),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(title, style: _rowStyle),
              ?value,
            ],
          ),
        ),
      ],
    ),
    trailing: const Icon(Icons.chevron_right_rounded, size: 21),
    children: [child],
  );

  Widget _settings() => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(19),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        _disclosure(
          icon: Icons.account_balance_wallet_outlined,
          title: _familyText('dailyLimit'),
          value: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _limit,
            builder: (_, value, _) {
              final amount = int.tryParse(value.text);
              return Text(
                amount == null || amount > 200000
                    ? '—'
                    : '${formatMoney(amount.toDouble())} ₸',
                style: const TextStyle(
                  fontFamily: _headingFont,
                  fontSize: 14,
                  color: _ink,
                ),
              );
            },
          ),
          child: _limitField(),
        ),
        if (_editing) ...[
          _divider,
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 15),
            secondary: const Icon(Icons.block_rounded, size: 21, color: _ink),
            title: Text(_familyText('block'), style: _rowStyle),
            value: _blocked,
            inactiveTrackColor: const Color(0xFFE4DED8),
            inactiveThumbColor: Colors.white,
            activeTrackColor: _gold,
            activeThumbColor: Colors.white,
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
            onChanged: _loading
                ? null
                : (value) => setState(() => _blocked = value),
          ),
          if (_child) ...[
            _divider,
            _disclosure(
              icon: Icons.lock_outline_rounded,
              title: _familyText('resetPassword'),
              child: _passwordField(),
            ),
          ],
        ],
      ],
    ),
  );

  Widget _sheet(BuildContext context) {
    final title = _familyText(
      _editing
          ? 'manage'
          : _child
          ? 'addChild'
          : 'invite',
    );
    final firstStep = _invite && !_paymentStep;
    final action = _editing
        ? 'save_btn'.tr
        : _child
        ? title
        : firstStep
        ? 'continue_btn'.tr
        : _familyText('send');
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Material(
          color: _FamilyScreenState._overviewBackground,
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontFamily: _headingFont,
                              fontSize: 18,
                              color: _ink,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _loading
                            ? null
                            : () => Navigator.of(context).pop(),
                        tooltip: 'close_tooltip'.tr,
                        icon: const CircleAvatar(
                          radius: 16,
                          backgroundColor: Color(0xFFF1E8DA),
                          child: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_invite)
                    _inviteSteps()
                  else if (_editing)
                    _identity()
                  else ...[
                    TextFormField(
                      controller: _name,
                      decoration: _decoration(
                        'name',
                        Icons.person_outline_rounded,
                      ).copyWith(counterText: ''),
                      validator: _required,
                      maxLength: 80,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _login,
                      decoration: _decoration(
                        'login',
                        Icons.alternate_email_rounded,
                      ),
                      autocorrect: false,
                      enableSuggestions: false,
                      validator: (value) =>
                          RegExp(
                            r'^[A-Za-z][A-Za-z0-9._-]{2,31}$',
                          ).hasMatch((value ?? '').trim())
                          ? null
                          : _familyText('invalidLogin'),
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    _passwordField(),
                    const SizedBox(height: 20),
                  ],
                  if (!_invite) _settings(),
                  if (!_editing && _child)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 7, 6, 0),
                      child: Text(
                        _familyText('limitHint'),
                        style: TextStyle(
                          fontSize: 12,
                          color: context.bulkaColors.mutedText,
                        ),
                      ),
                    ),
                  if (_error != null) _alert(),
                  const SizedBox(height: 26),
                  FilledButton(
                    onPressed: _loading
                        ? null
                        : firstStep
                        ? _continueInvite
                        : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      shape: const StadiumBorder(),
                      backgroundColor: _gold,
                      foregroundColor: _ink,
                      elevation: 0,
                      backgroundBuilder: (_, _, child) => child!,
                    ),
                    child: _loading
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _ink,
                            ),
                          )
                        : Text(
                            action,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: _headingFont,
                              fontSize: 16,
                            ),
                          ),
                  ),
                  if (_paymentStep) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.transparent,
                      ),
                      onPressed: _loading ? null : _previousStep,
                      child: Text(_familyText('inviteBack'), style: _rowStyle),
                    ),
                  ],
                  if (_editing) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: _loading ? null : _remove,
                      style: TextButton.styleFrom(foregroundColor: _errorRed),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: _errorRed,
                      ),
                      label: Text(
                        _familyText('remove'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: _errorRed),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _alert() => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: _InlineAlert(message: _error!, icon: Icons.info_outline),
  );

  @override
  Widget build(BuildContext context) {
    if (!_invite) return _sheet(context);
    return PopScope<bool>(
      canPop: !_paymentStep && !_loading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _paymentStep && !_loading) _previousStep();
      },
      child: _sheet(context),
    );
  }
}
