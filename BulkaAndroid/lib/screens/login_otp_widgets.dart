part of '../main.dart';

extension _LoginOtpWidgets on _LoginScreenState {
  Widget _minimalSms(BuildContext context) {
    const paper = Color(0xfffffdfa), sand = Color(0xfff8f2e9);
    final wait = _otpRetrySeconds > 0;
    final time =
        '${_otpRetrySeconds ~/ 60}:${(_otpRetrySeconds % 60).toString().padLeft(2, '0')}';
    final number = _fullPhone.replaceFirstMapped(
      RegExp(r'^(\+7)(\d{3})(\d{3})(\d{2})(\d{2})$'),
      (m) => [for (int i = 1; i <= 5; i++) m[i]].join(' '),
    );
    final style = IconButton.styleFrom(
      backgroundColor: const Color(0xfffff7e8),
      foregroundColor: _bulkaBrown,
      minimumSize: const Size.square(44),
    );
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxHeight < 590;
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                key: const ValueKey('otp-change-phone'),
                                style: style,
                                onPressed: _loading ? null : _changeOtpPhone,
                                tooltip: 'change_phone_btn'.tr,
                                icon: const Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  size: 18,
                                ),
                              ),
                              Image.asset(
                                'assets/brand/launch-brandbook-logo.webp',
                                width: 79,
                                semanticLabel: 'Bulka',
                              ),
                              if (widget.onClose != null)
                                IconButton(
                                  style: style,
                                  onPressed: _loading ? null : widget.onClose,
                                  tooltip: 'close_tooltip'.tr,
                                  icon: const Icon(Icons.close_rounded),
                                )
                              else
                                const SizedBox(width: 48),
                            ],
                          ),
                          const SizedBox(height: 20),
                          const Divider(height: 1, color: Color(0xffefe0d2)),
                          SizedBox(
                            height: compact
                                ? 20
                                : min(100.0, box.maxHeight * .12),
                          ),
                          Text(
                            'sms_minimal_title'.tr,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              fontFamily: _headingFont,
                              letterSpacing: -1,
                              color: _bulkaBrown,
                            ),
                          ),
                          const SizedBox(height: 13),
                          Text(
                            'sms_minimal_sent'.trArgs({
                              'count': '$_otpCodeLength',
                            }),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _loginMuted,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            number,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: _bulkaBrown,
                            ),
                          ),
                          SizedBox(height: compact ? 14 : 39),
                          _otpInput(registration: true),
                          const SizedBox(height: 12),
                          if (_loading)
                            const SizedBox(
                              width: 72,
                              child: LinearProgressIndicator(
                                color: _bulkaYellow,
                              ),
                            )
                          else if (_error != null)
                            _LoginAlert(
                              message: _error!,
                              icon: Icons.error_rounded,
                            )
                          else
                            const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: _loading ? null : _changeOtpPhone,
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            label: Text('change_phone_btn'.tr),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xff8b421c),
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],
                      ),
                      FilledButton.icon(
                        key: const ValueKey('otp-resend-button'),
                        onPressed: _loading || wait
                            ? null
                            : _startPhoneConfirmation,
                        icon: const Icon(Icons.schedule_rounded, size: 20),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          backgroundColor: _bulkaYellow,
                          foregroundColor: _bulkaBrown,
                          disabledBackgroundColor: sand,
                          disabledForegroundColor: _loginMuted,
                        ),
                        label: Text(
                          wait
                              ? 'sms_minimal_wait'.trArgs({'time': time})
                              : 'otp_resend'.tr,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _registrationOtpStep() => Column(
    children: [
      Text(
        'auth_sms_code_notice'.tr,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: _descriptionFont,
          fontSize: 14,
          color: _loginMuted,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        '+7 ${_phoneController.text}',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: _headingFont,
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: _loginText,
        ),
      ),
      const SizedBox(height: 24),
      _otpInput(registration: true),
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SizedBox(
          width: 64,
          height: 2,
          child: _loading
              ? const LinearProgressIndicator(color: _loginText)
              : null,
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 10),
        _LoginAlert(message: _error!, icon: Icons.error_rounded),
      ],
    ],
  );

  Widget _resendOtpButton() => TextButton(
    key: const ValueKey('otp-resend-button'),
    onPressed: _loading || _otpRetrySeconds > 0
        ? null
        : _startPhoneConfirmation,
    child: Text(
      _otpRetrySeconds > 0
          ? 'otp_resend_countdown'.trArgs({'seconds': '$_otpRetrySeconds'})
          : 'otp_resend'.tr,
      textAlign: TextAlign.center,
    ),
  );

  Widget _otpInput({bool registration = false}) => Directionality(
    textDirection: TextDirection.ltr,
    child: LayoutBuilder(
      builder: (context, constraints) {
        const gap = 7.0;
        final minimal = _useBrandedLogin && registration && _otpChannel == 'sms';
        BoxDecoration line(Color color) => BoxDecoration(
          border: Border(bottom: BorderSide(color: color, width: 2.5)),
        );
        final size =
            ((constraints.maxWidth - gap * (_otpCodeLength - 1)) /
                    _otpCodeLength)
                .clamp(
                  22.0,
                  minimal
                      ? 52.0
                      : registration
                      ? 46.0
                      : 64.0,
                );
        final pinTheme = PinTheme(
          width: size,
          height: minimal ? 60 : size,
          textStyle: TextStyle(
            fontFamily: _headingFont,
            fontSize: minimal
                ? min(33.0, size * .7)
                : min(BulkaTypeScale.pageTitle, size * 0.48),
            fontWeight: FontWeight.w700,
            color: _loginText,
          ),
          decoration: minimal
              ? line(const Color(0xffe9dbcd))
              : BoxDecoration(
                  color: _authControlBackground,
                  borderRadius: BorderRadius.circular(registration ? 11 : 16),
                  border: Border.all(
                    color: _bulkaBrown.withValues(alpha: 0.25),
                  ),
                ),
        );
        return Semantics(
          label: 'auth_automatic_verify_title'.tr,
          child: Pinput(
            key: const ValueKey('auth-otp-field'),
            enabled: registration || !_loading,
            readOnly: registration && _loading,
            closeKeyboardWhenCompleted: !registration,
            autofocus: registration && !_useBrandedLogin,
            showCursor: minimal || !registration,
            length: _otpCodeLength,
            controller: _otpController,
            separatorBuilder: (_) => const SizedBox(width: gap),
            hapticFeedbackType: HapticFeedbackType.lightImpact,
            onChanged: (_) => _update(() => _error = null),
            onCompleted: registration ? (_) => _verifyRegistration() : null,
            defaultPinTheme: pinTheme,
            focusedPinTheme: minimal
                ? pinTheme.copyWith(decoration: line(const Color(0xfff7b411)))
                : pinTheme.copyDecorationWith(
                    border: Border.all(color: _loginText, width: 1.5),
                  ),
            errorPinTheme: minimal
                ? pinTheme.copyWith(decoration: line(_authErrorRed))
                : pinTheme.copyDecorationWith(
                    border: Border.all(color: _authErrorRed, width: 1.5),
                  ),
            forceErrorState: _error != null,
          ),
        );
      },
    ),
  );

  List<Widget> _otpCodeStep(BuildContext context) {
    final phone = '+7 ${_phoneController.text}';
    return [
      _AuthStepHeader(
        step: 'auth_recovery_verify_badge'.tr,
        title: _otpIsAutomatic
            ? 'auth_automatic_verify_title'.tr
            : 'auth_recovery_verify_title'.tr,
        subtitle: _otpIsAutomatic
            ? (_otpChannel == 'sms'
                  ? 'code_sent_sms'.tr
                  : _otpChannel == 'telegram'
                  ? 'code_sent_telegram'.tr
                  : 'code_sent_whatsapp'.tr)
            : _otpDeliveryHasLink
            ? 'code_sent_whatsapp'.tr
            : (_otpDeliveryPhone ?? '').isNotEmpty
            ? 'whatsapp_phone_instruction'.trArgs({'phone': _otpDeliveryPhone})
            : 'whatsapp_fallback_instruction'.tr,
      ),
      if (_otpWhatsappUri != null) ...[
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: () => _openExternalUrl(
            context,
            _otpWhatsappUri!,
            'error_open_whatsapp'.tr,
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: Text('open_whatsapp'.tr),
        ),
      ],
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _almond.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(BulkaRadii.control),
          border: Border.all(color: _almond.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: _cocoa,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${'code_for'.tr}$phone',
                    style: TextStyle(
                      fontFamily: _headingFont,
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: BulkaTypeScale.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'enter_code_digits'.trArgs({'count': '$_otpCodeLength'}),
                    style: TextStyle(
                      color: context.bulkaColors.mutedText,
                      fontSize: BulkaTypeScale.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      _otpInput(),
      const SizedBox(height: 8),
      Text(
        _otpIsAutomatic ? 'otp_valid_five_minutes'.tr : 'valid_few_mins'.tr,
        style: TextStyle(
          color: context.bulkaColors.mutedText,
          fontSize: BulkaTypeScale.caption,
        ),
        textAlign: TextAlign.center,
      ),
      if (_otpIsAutomatic) _resendOtpButton(),
      const SizedBox(height: 20),
      _buildPasswordField(
        controller: _passwordController,
        label: 'auth_new_password'.tr,
        confirm: false,
        newPassword: true,
      ),
      const SizedBox(height: 14),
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
      if (_error != null) ...[
        const SizedBox(height: 10),
        _LoginAlert(message: _error!, icon: Icons.error_rounded),
      ],
      const SizedBox(height: 26),
      _AuthSubmitButton(
        text: 'auth_save_new_password'.tr,
        loading: _loading,
        onPressed: _otpController.text.length == _otpCodeLength
            ? _completePasswordReset
            : null,
      ),
      const SizedBox(height: 14),
      TextButton(
        onPressed: _loading && _flow == _CustomerAuthFlow.passwordReset
            ? null
            : _changeOtpPhone,
        child: Text(
          'change_phone_btn'.tr,
          style: const TextStyle(color: _bulkaBrown),
        ),
      ),
    ];
  }
}
