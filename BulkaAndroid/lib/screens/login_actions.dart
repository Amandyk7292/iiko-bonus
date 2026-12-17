part of '../main.dart';

extension _LoginScreenActions on _LoginScreenState {
  String _newRequestToken() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final rng = Random.secure();
    return List.generate(16, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  String? _passwordValidationError({bool confirm = false}) {
    final password = _passwordController.text;
    if (password.length < 8 ||
        !RegExp(r'[\p{L}]', unicode: true).hasMatch(password) ||
        !RegExp(r'[0-9]').hasMatch(password)) {
      return 'auth_password_rules'.tr;
    }
    if (utf8.encode(password).length > 72) return 'auth_password_too_long'.tr;
    if (confirm && password != _confirmPasswordController.text) {
      return 'auth_passwords_mismatch'.tr;
    }
    return null;
  }

  Future<void> _login() async {
    if (!_hasValidPhone || _loading || _needsPhoneCheck) return;
    if (_passwordController.text.isEmpty) {
      _update(() => _error = 'auth_password_required'.tr);
      return;
    }
    _update(() {
      _loading = true;
      _error = null;
    });
    final error = await widget.onLogin(_fullPhone, _passwordController.text);
    if (!mounted) return;
    _update(() {
      _loading = false;
      _error = error;
      if (error == 'error_login'.tr) _passwordRejections++;
    });
  }

  Future<void> _startPhoneConfirmation() async {
    if (!_hasValidPhone || _loading) return;
    if (_needsPhoneCheck || _phoneFirstRegistration) {
      await _continuePhoneAuthentication();
      return;
    }
    if (_flow == _CustomerAuthFlow.passwordReset) {
      await _requestRecoveryLink();
      return;
    }
    if (_flow == _CustomerAuthFlow.registration) {
      final passwordError = _passwordValidationError(confirm: true);
      if (passwordError != null) {
        _update(() => _error = passwordError);
        return;
      }
    }
    final revision = ++_authRequestRevision;
    final flow = _flow;
    final phone = _fullPhone;
    _update(() {
      _loading = true;
      _error = null;
    });
    final token = _newRequestToken();

    final password = _passwordController.text;
    final result = flow == _CustomerAuthFlow.registration
        ? await widget.onStartRegistration(phone, password, token)
        : await widget.onStartPasswordReset(phone, token);
    if (!mounted || revision != _authRequestRevision || flow != _flow) return;
    _update(() => _loading = false);
    if (flow == _CustomerAuthFlow.registration &&
        result.isSuccess &&
        (!result.isAutomatic ||
            result.channel != 'sms' ||
            result.codeLength != 6)) {
      _changeOtpPhone();
      _update(() => _error = 'error_send_code'.tr);
      return;
    }
    if (result.isSuccess) {
      final phoneHint = flow == _CustomerAuthFlow.registration
          ? null
          : result.whatsappPhone?.trim();
      _update(() {
        _otpStep = true;
        _otpController.clear();
        _otpDeliveryPhone = phoneHint;
        _otpDeliveryHasLink = false;
        _otpWhatsappUri = null;
        _otpIsAutomatic = result.isAutomatic;
        _otpChannel = result.channel ?? 'sms';
        _otpCodeLength = result.codeLength == 6 ? 6 : 4;
      });
      _scheduleOtpRetry(result.isAutomatic ? result.retryAfterSeconds : 0);
      final rawUrl =
          flow == _CustomerAuthFlow.registration || result.isAutomatic
          ? null
          : result.whatsappUrl?.trim();
      final uri = rawUrl == null || rawUrl.isEmpty
          ? null
          : Uri.tryParse(rawUrl);
      if (uri != null &&
          uri.scheme == 'https' &&
          uri.host == 'wa.me' &&
          mounted) {
        _update(() {
          _otpDeliveryHasLink = true;
          _otpWhatsappUri = uri;
        });
        if (!kIsWeb) {
          _openExternalUrl(context, uri, 'error_open_whatsapp'.tr).ignore();
        }
      }
    } else {
      _update(() => _error = result.error ?? 'error_send_code'.tr);
    }
  }

  Future<void> _continuePhoneAuthentication() async {
    final revision = ++_authRequestRevision;
    final isResend = _phoneFirstRegistration;
    FocusManager.instance.primaryFocus?.unfocus();
    _update(() {
      _loading = true;
      _error = null;
    });
    final result = await widget.onStartPhoneAuthentication!(
      _fullPhone,
      _newRequestToken(),
    );
    if (!mounted || revision != _authRequestRevision) return;
    _update(() => _loading = false);
    if (!result.isSuccess) {
      _update(() => _error = result.error ?? 'error_send_code'.tr);
      return;
    }
    switch (result.nextStep) {
      case 'password':
        if (isResend) _selectFlow(_CustomerAuthFlow.login);
        _update(() => _phonePasswordReady = true);
        return;
      case 'password_setup':
        _selectFlow(_CustomerAuthFlow.passwordReset);
        return;
    }
    if (!result.isAutomatic ||
        result.channel != 'sms' ||
        result.codeLength != 6) {
      _update(() => _error = 'error_send_code'.tr);
      return;
    }
    _update(() {
      _flow = _CustomerAuthFlow.registration;
      _phoneFirstRegistration = true;
      _otpStep = true;
      _otpController.clear();
      _otpIsAutomatic = true;
      _otpChannel = 'sms';
      _otpCodeLength = 6;
    });
    _scheduleOtpRetry(result.retryAfterSeconds);
  }

  Future<void> _completePhoneRegistrationPassword() async {
    if (_loading || !_newPasswordStep) return;
    final validationError = _passwordValidationError(confirm: true);
    if (validationError != null) {
      _update(() => _error = validationError);
      return;
    }
    final revision = ++_authRequestRevision;
    _update(() {
      _loading = true;
      _error = null;
    });
    final error = await widget.onSetRegistrationPassword!(
      _passwordController.text,
    );
    if (!mounted || revision != _authRequestRevision) return;
    _update(() {
      _loading = false;
      _error = error;
      _registerStep = error == null;
    });
  }

  void _scheduleOtpRetry(int seconds) {
    _otpRetryTimer?.cancel();
    _update(() => _otpRetrySeconds = seconds.clamp(0, 86400));
    if (_otpRetrySeconds == 0) return;
    _otpRetryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _otpRetrySeconds <= 1) timer.cancel();
      if (mounted) {
        _update(() => _otpRetrySeconds = max(0, _otpRetrySeconds - 1));
      }
    });
  }

  Future<void> _verifyRegistration() async {
    if (_otpController.text.length != _otpCodeLength || _loading) return;
    final revision = ++_authRequestRevision;
    _update(() {
      _loading = true;
      _error = null;
    });
    final error = await widget.onVerifyRegistration(
      _fullPhone,
      _otpController.text,
    );
    if (!mounted || revision != _authRequestRevision) return;
    if (error == null) {
      FocusManager.instance.primaryFocus?.unfocus();
      _otpRetryTimer?.cancel();
      _update(() {
        _loading = false;
        _error = null;
        if (_phoneFirstRegistration) {
          _otpStep = false;
          _newPasswordStep = true;
        } else {
          _registerStep = true;
        }
      });
      return;
    }
    _update(() {
      _otpController.clear();
      _loading = false;
      _error = error;
    });
  }

  Future<void> _completePasswordReset() async {
    if (_otpController.text.length != _otpCodeLength || _loading) return;
    final passwordError = _passwordValidationError(confirm: true);
    if (passwordError != null) {
      _update(() => _error = passwordError);
      return;
    }
    final revision = ++_authRequestRevision;
    _update(() {
      _loading = true;
      _error = null;
    });
    final error = await widget.onResetPassword(
      _fullPhone,
      _otpController.text,
      _passwordController.text,
    );
    if (!mounted || revision != _authRequestRevision) return;
    _update(() {
      _loading = false;
      _error = error;
    });
  }

  Future<void> _submitRegister() async {
    if (_loading || _cashierInviteChecking) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _update(() => _error = 'reg_err_name'.tr);
      return;
    }
    if (_dateProblem != null) {
      _update(() => _error = _dateProblem);
      return;
    }
    if (!_termsAccepted) {
      _update(() => _error = 'reg_err_terms'.tr);
      return;
    }
    _update(() {
      _loading = true;
      _error = null;
    });

    final registerFn = widget.onRegister;
    String? error;
    if (registerFn != null) {
      error = await registerFn(
        phone: _fullPhone,
        name: name,
        surname: _surnameController.text.trim(),
        gender: _selectedGender,
        birthdate: _birthdateForApi,
        cashierInviteToken: _cashierInviteToken,
      );
    } else {
      error = 'registration_unavailable'.tr;
    }

    if (!mounted) return;
    _update(() {
      _loading = false;
      _error = error;
    });
  }

  String? get _dateProblem {
    final value = _birthdate;
    if (value == null || value.isEmpty) return null;
    final bad = 'reg_date_invalid'.tr;
    if (!RegExp(r'^\d{2}\.\d{2}\.\d{4}$').hasMatch(value)) return bad;
    final parts = value.split('.').map(int.parse).toList();
    final day = parts[0], month = parts[1], year = parts[2];
    final now = DateTime.now().toUtc().add(const Duration(hours: 5));
    final date = DateTime.utc(year, month, day);
    if (year < now.year - 100 || date.isAfter(now)) {
      return 'reg_date_range'.tr.replaceAll(
        '{year}',
        (now.year - 100).toString(),
      );
    }
    if (date.day != day || date.month != month) return bad;
    return null;
  }

  String? get _birthdateForApi {
    final value = _birthdate;
    if (value == null || value.isEmpty) return null;
    final parts = value.split('.');
    if (parts.length != 3) return value;
    return '${parts[2]}-${parts[1]}-${parts[0]}';
  }
}
