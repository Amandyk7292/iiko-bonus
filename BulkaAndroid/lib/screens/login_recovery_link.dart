part of '../main.dart';

extension _LoginRecoveryLink on _LoginScreenState {
  static const _retryKey = 'password_reset_retry_until_v1';

  int get _recoveryRetrySeconds {
    final deadline = _recoveryRetryUntil[_fullPhone];
    if (deadline == null) return 0;
    final millis =
        deadline - widget.passwordResetClock().millisecondsSinceEpoch;
    return ((millis + 999) ~/ 1000).clamp(0, 86400);
  }

  String get _recoveryRetryLabel {
    final seconds = _recoveryRetrySeconds;
    if (seconds <= 60) {
      return 'otp_resend_countdown'.trArgs({'seconds': seconds});
    }
    final minutes = (seconds + 59) ~/ 60;
    return minutes >= 60
        ? 'auth_recovery_retry_hours'.trArgs({
            'hours': minutes ~/ 60,
            'minutes': minutes % 60,
          })
        : 'auth_recovery_retry_minutes'.trArgs({'minutes': minutes});
  }

  Map<String, int> _readRecoveryRetry(SharedPreferences prefs) {
    final raw = prefs.getString(_retryKey);
    if (raw == null) return {};
    final now = widget.passwordResetClock().millisecondsSinceEpoch;
    final stored = _asMap(jsonDecode(raw));
    return {
      for (final entry in stored.entries)
        if (RegExp(r'^\+7\d{10}$').hasMatch(entry.key) &&
            entry.value is num &&
            (entry.value as num).isFinite &&
            (entry.value as num) > now)
          entry.key: (entry.value as num).toInt(),
    };
  }

  Future<void> _restoreRecoveryRetry() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      for (final entry in _readRecoveryRetry(prefs).entries) {
        _recoveryRetryUntil[entry.key] = max(
          _recoveryRetryUntil[entry.key] ?? 0,
          entry.value,
        );
      }
    } catch (_) {
      // The server still enforces the limit when local storage is unavailable.
    } finally {
      if (mounted) {
        _update(() => _recoveryRetryLoaded = true);
        _syncRecoveryRetry();
      }
    }
  }

  void _rememberRecoveryRetry(String phone, int seconds) {
    if (seconds <= 0) return;
    final deadline = widget
        .passwordResetClock()
        .add(Duration(seconds: seconds.clamp(1, 86400)))
        .millisecondsSinceEpoch;
    _recoveryRetryUntil[phone] = max(_recoveryRetryUntil[phone] ?? 0, deadline);
    unawaited(_persistRecoveryRetry());
    _syncRecoveryRetry();
  }

  Future<void> _persistRecoveryRetry() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      Map<String, int> saved;
      try {
        saved = _readRecoveryRetry(prefs);
      } catch (_) {
        saved = {};
      }
      final now = widget.passwordResetClock().millisecondsSinceEpoch;
      for (final entry in _recoveryRetryUntil.entries) {
        if (entry.value > now) {
          saved[entry.key] = max(saved[entry.key] ?? 0, entry.value);
        }
      }
      await prefs.setString(_retryKey, jsonEncode(saved));
    } catch (_) {
      // Retain the server deadline in memory if persistence temporarily fails.
    }
  }

  void _syncRecoveryRetry() {
    _recoveryRetryTimer?.cancel();
    if (!mounted || _flow != _CustomerAuthFlow.passwordReset) return;
    final seconds = _recoveryRetrySeconds;
    if (seconds == 0) return;
    final nextTick = seconds > 60 ? (seconds - 1) % 60 + 1 : 1;
    _recoveryRetryTimer = Timer(Duration(seconds: nextTick), () {
      if (!mounted) return;
      _update(() {});
      _syncRecoveryRetry();
    });
  }

  Future<void> _requestRecoveryLink() async {
    if (_loading ||
        !_recoveryRetryLoaded ||
        _recoveryRetrySeconds > 0 ||
        !_hasValidPhone) {
      return;
    }
    final revision = ++_authRequestRevision;
    final phone = _fullPhone;
    _update(() {
      _loading = true;
      _error = null;
    });
    OtpRequestResult result;
    try {
      result = await widget.onStartPasswordReset(phone, _newRequestToken());
    } catch (error) {
      final limited =
          error is ApiException &&
          error.statusCode == 429 &&
          error.code == 'PASSWORD_RESET_RATE_LIMITED';
      result = OtpRequestResult(
        error: limited
            ? 'auth_recovery_limit'.tr
            : localizeErrorMessage(error, fallbackKey: 'error_recovery_link'),
        errorCode: limited ? error.code : null,
        retryAfterSeconds: limited ? error.retryAfterSeconds ?? 0 : 0,
      );
    }
    final accepted = result.isSuccess && result.isSmsLink;
    if (accepted || result.isPasswordResetRateLimited) {
      _rememberRecoveryRetry(phone, result.retryAfterSeconds);
    }
    if (!mounted ||
        revision != _authRequestRevision ||
        _flow != _CustomerAuthFlow.passwordReset) {
      return;
    }
    _update(() {
      _loading = false;
      _error = accepted
          ? null
          : result.isPasswordResetRateLimited
          ? 'auth_recovery_limit'.tr
          : result.error ?? 'error_recovery_link'.tr;
      if (accepted) _recoveryLinkSent = true;
    });
  }

  Widget _webRecovery(BuildContext context) {
    const paper = Color(0xfffffdfa),
        sand = Color(0xfff8f1e8),
        gold = Color(0xffffce53);
    const body = TextStyle(color: _loginMuted, fontSize: 16, height: 1.45);
    const title = TextStyle(
      fontFamily: _headingFont,
      fontSize: 28,
      color: _bulkaBrown,
      letterSpacing: -1,
      fontWeight: FontWeight.w700,
    );
    final sent = _recoveryLinkSent;
    final waiting = _recoveryRetrySeconds > 0;
    final ready =
        !_loading && _recoveryRetryLoaded && !waiting && _hasValidPhone;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final steps = [
      'recovery_step_number'.tr,
      'SMS',
      'recovery_step_password'.tr,
    ];
    final number = _fullPhone.replaceFirstMapped(
      RegExp(r'^(\+7)(\d{3})(\d{3})(\d{2})(\d{2})$'),
      (m) => [for (int i = 1; i <= 5; i++) m[i]].join(' '),
    );
    void login() => _selectFlow(_CustomerAuthFlow.login);
    void request() {
      if (!ready) return;
      FocusScope.of(context).unfocus();
      unawaited(_requestRecoveryLink());
    }

    final iconStyle = IconButton.styleFrom(
      backgroundColor: const Color(0xfffff5dd),
      foregroundColor: _bulkaBrown,
      minimumSize: const Size.square(44),
    );
    final expiry = Container(
      padding: EdgeInsets.symmetric(vertical: sent ? 12 : 0, horizontal: 4),
      decoration: BoxDecoration(
        color: sent ? const Color(0xfffff3d7) : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.schedule_rounded, size: 18, color: _loginMuted),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              'recovery_expiry_short'.tr,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _loginMuted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
    final action = FilledButton(
      key: ValueKey(
        sent ? 'recovery-link-resend-button' : 'recovery-link-request-button',
      ),
      onPressed: ready ? request : null,
      style:
          FilledButton.styleFrom(
            minimumSize: const Size(0, 53),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            backgroundColor: _bulkaYellow,
            foregroundColor: _bulkaBrown,
            disabledBackgroundColor: sent || waiting
                ? sand
                : const Color(0xffffe19a),
            disabledForegroundColor: _loginMuted,
            textStyle: const TextStyle(
              fontFamily: _headingFont,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ).copyWith(
            backgroundBuilder: ready
                ? _bulkaPrimaryButtonBackground
                : (context, states, child) => child!,
          ),
      child: _loading
          ? const SizedBox.square(
              dimension: 19,
              child: CircularProgressIndicator(
                color: _bulkaBrown,
                strokeWidth: 2,
              ),
            )
          : Text(
              waiting
                  ? _recoveryRetryLabel
                  : sent
                  ? 'auth_recovery_link_resend'.tr
                  : 'auth_recovery_button'.tr,
              textAlign: TextAlign.center,
            ),
    );
    return Scaffold(
      backgroundColor: sand,
      body: SingleChildScrollView(
        key: const ValueKey('web-recovery-scroll'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          children: [
            ColoredBox(
              color: gold,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    15,
                    keyboard ? 4 : 14,
                    15,
                    keyboard ? 38 : 64,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            style: iconStyle,
                            onPressed: sent ? _changeOtpPhone : login,
                            tooltip: 'back_tooltip'.tr,
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 18,
                            ),
                          ),
                          if (widget.onClose != null)
                            IconButton(
                              style: iconStyle,
                              onPressed: widget.onClose,
                              tooltip: 'close_tooltip'.tr,
                              icon: const Icon(Icons.close_rounded),
                            ),
                        ],
                      ),
                      SizedBox(height: keyboard ? 4 : 24),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (int n = 0; n < 3; n++) ...[
                              if (n > 0)
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                  ),
                                  width: 15,
                                  height: 1,
                                  color: const Color(0xffc6913a),
                                ),
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: n <= (sent ? 1 : 0)
                                    ? _bulkaBrown
                                    : const Color(0xfffff6de),
                                child: Text(
                                  '${n + 1}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: n <= (sent ? 1 : 0)
                                        ? Colors.white
                                        : _bulkaBrown,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Semantics(
                                selected: n == (sent ? 1 : 0),
                                child: Text(
                                  steps[n],
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: _bulkaBrown,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -31),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                constraints: const BoxConstraints(maxWidth: 420),
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 32, 18, 20),
                decoration: BoxDecoration(
                  color: paper,
                  borderRadius: BorderRadius.circular(29),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0b6d320c),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!sent) ...[
                      Text('recovery_number_heading'.tr, style: title),
                      const SizedBox(height: 13),
                      Text('recovery_steps_intro'.tr, style: body),
                      const SizedBox(height: 27),
                      Text(
                        'phone_label'.tr,
                        style: const TextStyle(
                          color: _loginMuted,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('auth-phone-field'),
                        controller: _phoneController,
                        enabled: !_loading,
                        textAlignVertical: TextAlignVertical.center,
                        keyboardType: TextInputType.phone,
                        autofillHints: const [
                          AutofillHints.telephoneNumberNational,
                        ],
                        inputFormatters: const [_CustomerPhoneInputFormatter()],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => request(),
                        onChanged: (_) {
                          _update(() => _error = null);
                          _syncRecoveryRetry();
                        },
                        style: const TextStyle(
                          fontSize: 17,
                          height: 1.2,
                          color: _bulkaBrown,
                        ),
                        decoration: InputDecoration(
                          prefixIcon: const _KazakhstanPhonePrefix(
                            style: TextStyle(
                              fontSize: 17,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: _bulkaBrown,
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minHeight: 56,
                          ),
                          hintText: '000 000 0000',
                          hintStyle: const TextStyle(
                            color: _loginMuted,
                            fontSize: 17,
                            height: 1.2,
                          ),
                          filled: true,
                          fillColor: const Color(0xfff8f4ee),
                          errorText: _hasInvalidPhoneCode
                              ? 'auth_invalid_mobile_code'.tr
                              : null,
                          errorMaxLines: 3,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: Color(0xffe8d8c8),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: Color(0xffdf920a),
                            ),
                          ),
                          contentPadding: const EdgeInsets.only(right: 8),
                        ),
                      ),
                    ] else ...[
                      Text(
                        'auth_recovery_link_title'.tr,
                        style: title,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        number,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: _bulkaBrown,
                        ),
                      ),
                      const SizedBox(height: 13),
                      Text(
                        'auth_recovery_link_sent'.tr,
                        style: body.copyWith(fontSize: 15),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 17),
                      expiry,
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      _LoginAlert(message: _error!, icon: Icons.info_rounded),
                    ],
                    const SizedBox(height: 23),
                    action,
                    if (sent) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        key: const ValueKey('recovery-link-change-phone'),
                        onPressed: _changeOtpPhone,
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: Text('change_phone_btn'.tr),
                      ),
                    ] else ...[
                      const SizedBox(height: 17),
                      expiry,
                    ],
                    const SizedBox(height: 18),
                    TextButton(
                      key: const ValueKey('recovery-link-back'),
                      onPressed: login,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xff7c3519),
                      ),
                      child: Text('auth_back_to_login'.tr),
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

  List<Widget> _recoveryLinkStep(BuildContext context) => [
    _AuthStepHeader(
      step: 'auth_recovery_badge'.tr,
      title: 'auth_recovery_link_title'.tr,
      subtitle: 'auth_recovery_link_sent'.tr,
    ),
    const SizedBox(height: 20),
    Text(
      '+7 ${_phoneController.text}',
      style: TextStyle(
        fontFamily: _headingFont,
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: BulkaTypeScale.body,
        fontWeight: FontWeight.w700,
      ),
    ),
    const SizedBox(height: 12),
    Text(
      'auth_recovery_link_expiry'.tr,
      style: TextStyle(
        color: context.bulkaColors.mutedText,
        fontSize: BulkaTypeScale.bodySmall,
        height: 1.4,
      ),
    ),
    if (_error != null) ...[
      const SizedBox(height: 14),
      _LoginAlert(message: _error!, icon: Icons.info_outline_rounded),
    ],
    const SizedBox(height: 22),
    TextButton(
      key: const ValueKey('recovery-link-resend-button'),
      onPressed: _loading || !_recoveryRetryLoaded || _recoveryRetrySeconds > 0
          ? null
          : _requestRecoveryLink,
      child: Text(
        _recoveryRetrySeconds > 0
            ? _recoveryRetryLabel
            : 'auth_recovery_link_resend'.tr,
        textAlign: TextAlign.center,
      ),
    ),
    TextButton(
      key: const ValueKey('recovery-link-change-phone'),
      onPressed: _changeOtpPhone,
      child: Text('change_phone_btn'.tr),
    ),
    TextButton(
      key: const ValueKey('recovery-link-back'),
      onPressed: () => _selectFlow(_CustomerAuthFlow.login),
      child: Text('auth_back_to_login'.tr),
    ),
  ];
}
