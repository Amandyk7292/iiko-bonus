part of '../main.dart';

bool get _useBrandedLogin =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

enum _WebLoginMethod { phone, staff, child }

enum _CustomerAuthFlow { login, registration, passwordReset }

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.onLogin,
    required this.onStartRegistration,
    required this.onVerifyRegistration,
    this.onStartPhoneAuthentication,
    this.onSetRegistrationPassword,
    required this.onStartPasswordReset,
    required this.onResetPassword,
    this.onRegister,
    this.onChildLogin,
    this.onClose,
    this.onAdminLogin = loginAdminPortal,
    this.onOpenAdminPortal,
    this.onLookupCashierInvite,
    this.onScanCashierInvite,
    this.startRegistration = false,
    this.passwordResetClock = DateTime.now,
    super.key,
  });

  final Future<String?> Function(String phone, String password) onLogin;
  final Future<String?> Function(String login, String password)? onChildLogin;
  final Future<OtpRequestResult> Function(
    String phone,
    String password,
    String token,
  )
  onStartRegistration;
  final Future<String?> Function(String phone, String code)
  onVerifyRegistration;
  final Future<OtpRequestResult> Function(String phone, String token)?
  onStartPhoneAuthentication;
  final Future<String?> Function(String password)? onSetRegistrationPassword;
  final Future<OtpRequestResult> Function(String phone, String token)
  onStartPasswordReset;
  final Future<String?> Function(String phone, String code, String password)
  onResetPassword;
  final Future<String?> Function({
    required String phone,
    required String name,
    String? surname,
    String? gender,
    String? birthdate,
    String? email,
    String? cashierInviteToken,
  })?
  onRegister;
  final VoidCallback? onClose;
  final Future<void> Function(String username, String password, String code)
  onAdminLogin;
  final Future<void> Function(BuildContext context)? onOpenAdminPortal;
  final Future<CashierInviteDetails> Function(String token)?
  onLookupCashierInvite;
  final Future<String?> Function()? onScanCashierInvite;
  final bool startRegistration;
  final DateTime Function() passwordResetClock;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with WidgetsBindingObserver {
  int _passwordRejections = 0;
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _nameController = TextEditingController();
  final _surnameController = TextEditingController();

  _CustomerAuthFlow _flow = _CustomerAuthFlow.login;
  bool _otpStep = false;
  bool _phonePasswordReady = false;
  bool _phoneFirstRegistration = false;
  bool _newPasswordStep = false;

  bool get _usesPhoneFirst =>
      widget.onStartPhoneAuthentication != null &&
      widget.onSetRegistrationPassword != null;

  bool get _needsPhoneCheck =>
      _usesPhoneFirst &&
      _flow == _CustomerAuthFlow.login &&
      !_phonePasswordReady;
  bool _recoveryLinkSent = false;
  bool _registerStep = false;
  bool _loading = false;
  int _authRequestRevision = 0;
  bool _adminLogin = false;
  bool _childLogin = false;
  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;
  String? _error;
  String? _selectedGender;
  String? _birthdate;
  String? _cashierInviteToken;
  bool _cashierInviteChecking = false;
  bool _termsAccepted = false;
  String? _otpDeliveryPhone;
  bool _otpDeliveryHasLink = false;
  Uri? _otpWhatsappUri;
  bool _otpIsAutomatic = false;
  String _otpChannel = 'sms';
  int _otpCodeLength = 4;
  int _otpRetrySeconds = 0;
  Timer? _otpRetryTimer;
  final Map<String, int> _recoveryRetryUntil = {};
  bool _recoveryRetryLoaded = false;
  Timer? _recoveryRetryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final file in ['login_brioche', 'referral_gift']) {
          unawaited(
            precacheImage(AssetImage('assets/brand/$file.webp'), context),
          );
        }
      });
    unawaited(_restoreRecoveryRetry());
    if (widget.startRegistration) _flow = _CustomerAuthFlow.registration;
  }

  void _update(VoidCallback callback) {
    final previousError = _error;
    setState(callback);
    if (_error != null && _error != previousError) {
      unawaited(BulkaMotion.error());
    }
  }

  void _selectFlow(_CustomerAuthFlow flow) {
    _authRequestRevision++;
    _otpRetryTimer?.cancel();
    _update(() {
      _flow = flow;
      _phonePasswordReady = false;
      _phoneFirstRegistration = false;
      _newPasswordStep = false;
      _passwordVisible = false;
      _confirmPasswordVisible = false;
      _otpStep = false;
      _recoveryLinkSent = false;
      _registerStep = false;
      _cashierInviteToken = null;
      _cashierInviteChecking = false;
      _loading = false;
      _error = null;
      _otpController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
      _otpWhatsappUri = null;
      _otpDeliveryPhone = null;
      _otpDeliveryHasLink = false;
      _otpIsAutomatic = false;
      _otpChannel = 'sms';
      _otpCodeLength = 4;
      _otpRetrySeconds = 0;
    });
    _syncRecoveryRetry();
  }

  void _changeOtpPhone() {
    if (_phoneFirstRegistration) {
      _selectFlow(_CustomerAuthFlow.login);
      return;
    }
    _authRequestRevision++;
    _otpRetryTimer?.cancel();
    _update(() {
      _loading = false;
      _otpStep = false;
      _recoveryLinkSent = false;
      _otpRetrySeconds = 0;
      _error = null;
      _otpController.clear();
      if (_flow == _CustomerAuthFlow.passwordReset) {
        _passwordController.clear();
        _confirmPasswordController.clear();
      }
    });
    _syncRecoveryRetry();
  }

  String get _phoneDigits => _phoneController.text.onlyDigits.join();

  bool get _hasInvalidPhoneCode {
    final digits = _phoneDigits;
    return digits.length >= 3 &&
        !_kazakhstanMobileCodes.contains(digits.substring(0, 3));
  }

  bool get _hasValidPhone => _phoneDigits.length == 10 && !_hasInvalidPhoneCode;

  String get _fullPhone => '+7$_phoneDigits';
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncRecoveryRetry();
      if (_flow == _CustomerAuthFlow.passwordReset) setState(() {});
    }
  }

  String get _langCode {
    return AppLang.shortLabel(AppLang.current);
  }

  Future<void> _showLanguageBottomSheet() async {
    final code = await showLanguageBottomSheet(
      context,
      initialCode: AppLang.current,
    );
    if (code == null) return;
    await AppLang.setLanguage(code);
    if (!mounted) return;
    setState(() => _error = null);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recoveryRetryTimer?.cancel();
    _otpRetryTimer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nameController.dispose();
    _surnameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_childLogin && widget.onChildLogin != null) {
      return FamilyChildLoginScreen(
        onLogin: widget.onChildLogin!,
        onBack: () => setState(() => _childLogin = false),
        onClose: widget.onClose,
      );
    }
    if (_useBrandedLogin &&
        _flow == _CustomerAuthFlow.passwordReset &&
        !_otpStep)
      return _webRecovery(context);
    if (_registerStep) return _buildRegistrationScreen(context);
    if (_useBrandedLogin && _newPasswordStep) return _webNewPassword(context);

    return _buildLoginPage(context);
  }

  _WebLoginMethod _webMethod = _WebLoginMethod.phone;
  void _chooseWebMethod(_WebLoginMethod method) {
    if (_loading || _webMethod == method) return;
    FocusScope.of(context).unfocus();
    _update(() {
      _webMethod = method;
      _error = null;
      _passwordVisible = false;
      _passwordController.clear();
    });
  }

  void _methodLoading(bool busy) {
    if (mounted) setState(() => _loading = busy);
  }

  Widget _methodPicker() {
    final choices = [
      (
        method: _WebLoginMethod.phone,
        key: 'auth-method-phone',
        text: 'pattern_phone',
        icon: Icons.phone_outlined,
      ),
      (
        method: _WebLoginMethod.staff,
        key: 'auth-method-password',
        text: 'pattern_login',
        icon: Icons.person_outline_rounded,
      ),
      if (widget.onChildLogin != null)
        (
          method: _WebLoginMethod.child,
          key: 'family-child-login-link',
          text: 'pattern_child',
          icon: Icons.face_rounded,
        ),
    ];
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, bounds) => Row(
            children: [
              const Expanded(child: Divider(color: Color(0xFFEADBBE))),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bounds.maxWidth * .86),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'login_method_caption'.tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: _loginMuted),
                  ),
                ),
              ),
              const Expanded(child: Divider(color: Color(0xFFEADBBE))),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final c in choices)
              Expanded(
                child: Semantics(
                  selected: c.method == _webMethod,
                  button: true,
                  child: InkWell(
                    key: ValueKey(c.key),
                    borderRadius: BorderRadius.circular(18),
                    onTap: _loading ? null : () => _chooseWebMethod(c.method),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.method == _webMethod
                                  ? const Color(0xFFFFCB54)
                                  : _storefrontBackground,
                            ),
                            child: Icon(c.icon, color: _bulkaBrown, size: 23),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c.text.tr,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              letterSpacing: -.25,
                              fontWeight: c.method == _webMethod
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _bulkaBrown,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _patternLogin(BuildContext context) {
    const paper = Color(0xFFFFFDFA);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final title = switch (_webMethod) {
      _WebLoginMethod.phone => 'login_phone_heading',
      _WebLoginMethod.staff => 'auth_sign_in_by_login',
      _WebLoginMethod.child => 'login_child_heading',
    };
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        systemNavigationBarColor: paper,
      ),
      child: Scaffold(
        backgroundColor: paper,
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, viewport) {
              // Extend the pattern under the safe area while keeping the controls inset.
              final safeTop = MediaQuery.paddingOf(context).top;
              final compact = viewport.maxHeight - safeTop < 755;
              final hero =
                  safeTop +
                  (keyboard
                      ? 82.0
                      : ((viewport.maxHeight - safeTop) *
                                (compact ? .19 : .225))
                            .clamp(112.0, 200.0));
              final inset = viewport.maxWidth < 360 ? 16.0 : 24.0;
              return Stack(
                fit: StackFit.expand,
                children: [
                  SingleChildScrollView(
                    child: Stack(
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: hero + 36,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFB709),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Opacity(
                                  opacity: .32,
                                  child: Image.asset(
                                    'assets/brand/launch-brandbook-pattern.webp',
                                    scale: 2.1,
                                    repeat: ImageRepeat.repeat,
                                    fit: BoxFit.none,
                                    excludeFromSemantics: true,
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.only(
                                    top: safeTop,
                                    bottom: 36,
                                  ),
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      gradient: RadialGradient(
                                        colors: [
                                          Color(0xFFFFBF20),
                                          Color(0x00FFBF20),
                                        ],
                                        stops: [.4, 1],
                                        radius: .72,
                                      ),
                                    ),
                                    child: Center(
                                      child: Image.asset(
                                        'assets/brand/launch-brandbook-logo.webp',
                                        key: const ValueKey('auth-brand-logo'),
                                        width: keyboard ? 96 : 155,
                                        semanticLabel: 'Bulka',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.only(top: hero),
                          child: Container(
                            width: double.infinity,
                            constraints: BoxConstraints(
                              minHeight: max(0.0, viewport.maxHeight - hero),
                            ),
                            decoration: const BoxDecoration(
                              color: paper,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(32),
                              ),
                            ),
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: 440,
                                minHeight: max(0.0, viewport.maxHeight - hero),
                              ),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  inset,
                                  keyboard || compact ? 16 : 30,
                                  inset,
                                  10,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          title.tr,
                                          style: const TextStyle(
                                            fontFamily: _headingFont,
                                            fontSize: 24,
                                            letterSpacing: -.8,
                                            fontWeight: FontWeight.w700,
                                            color: _bulkaBrown,
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        ConstrainedBox(
                                          constraints: BoxConstraints(
                                            minHeight: keyboard
                                                ? 0
                                                : compact
                                                ? 232
                                                : 244,
                                          ),
                                          child: TweenAnimationBuilder<double>(
                                            key: ValueKey(_webMethod),
                                            tween: Tween(begin: 0.0, end: 1.0),
                                            duration:
                                                BulkaMotion.reduced(context)
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 380,
                                                  ),
                                            curve: Curves.easeOutBack,
                                            builder: (_, t, child) =>
                                                Transform.translate(
                                                  offset: Offset(
                                                    0,
                                                    14 * (1 - t),
                                                  ),
                                                  child: child,
                                                ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                if (_webMethod ==
                                                    _WebLoginMethod.staff)
                                                  _AdminPasswordLoginForm(
                                                    key: const ValueKey(
                                                      'admin-login',
                                                    ),
                                                    inline: true,
                                                    onLogin:
                                                        widget.onAdminLogin,
                                                    onAuthenticated: () =>
                                                        (widget
                                                            .onOpenAdminPortal ??
                                                        openAdminPortal)(
                                                          context,
                                                        ),
                                                    onLoadingChanged:
                                                        _methodLoading,
                                                  )
                                                else if (_webMethod ==
                                                        _WebLoginMethod.child &&
                                                    widget.onChildLogin != null)
                                                  FamilyChildLoginScreen(
                                                    onLogin:
                                                        widget.onChildLogin!,
                                                    onBack: () =>
                                                        _chooseWebMethod(
                                                          _WebLoginMethod.phone,
                                                        ),
                                                    onInlineLoading:
                                                        _methodLoading,
                                                  )
                                                else ...[
                                                  ExcludeSemantics(
                                                    child: Text(
                                                      'phone_label'.tr,
                                                      style: const TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: _loginMuted,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 9),
                                                  ..._phoneStep(context),
                                                  if (!_usesPhoneFirst)
                                                    TextButton(
                                                      key: const ValueKey(
                                                        'create-account-button',
                                                      ),
                                                      onPressed: _loading
                                                          ? null
                                                          : () => _selectFlow(
                                                              _CustomerAuthFlow
                                                                  .registration,
                                                            ),
                                                      child: Text(
                                                        'auth_create_account'
                                                            .tr,
                                                      ),
                                                    ),
                                                  Center(
                                                    child: TextButton(
                                                      key: const ValueKey(
                                                        'forgot-password-button',
                                                      ),
                                                      style:
                                                          TextButton.styleFrom(
                                                            foregroundColor:
                                                                _loginText,
                                                            minimumSize:
                                                                const Size(
                                                                  44,
                                                                  48,
                                                                ),
                                                            textStyle:
                                                                const TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w500,
                                                                  fontSize: 14,
                                                                ),
                                                          ),
                                                      onPressed: _loading
                                                          ? null
                                                          : () => _selectFlow(
                                                              _CustomerAuthFlow
                                                                  .passwordReset,
                                                            ),
                                                      child: Text(
                                                        'auth_forgot_password'
                                                            .tr,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        _methodPicker(),
                                      ],
                                    ),
                                    if (!keyboard)
                                      _LoginLegalFooter(compact: compact),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onClose != null)
                    Positioned(
                      right: 14,
                      top: safeTop + 12,
                      child: IconButton(
                        onPressed: widget.onClose,
                        tooltip: 'close_tooltip'.tr,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          backgroundColor: const Color(0xB3FFF8E0),
                          foregroundColor: _loginText,
                        ),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildLoginPage(BuildContext context) {
    final isSignIn = _flow == _CustomerAuthFlow.login && !_otpStep;
    final customerSignIn = isSignIn && !_adminLogin;
    if (_useBrandedLogin && customerSignIn) return _patternLogin(context);
    final registrationOtp = _otpStep && _flow == _CustomerAuthFlow.registration;
    if (_useBrandedLogin && registrationOtp && _otpChannel == 'sms')
      return _minimalSms(context);
    final topAligned = customerSignIn || registrationOtp;
    final showLegal =
        customerSignIn && MediaQuery.viewInsetsOf(context).bottom == 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        systemNavigationBarColor: _loginBackground,
      ),
      child: Scaffold(
        backgroundColor: _loginBackground,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0.78, -0.92),
              radius: 1.16,
              colors: [Color(0xFFFFE6B6), _loginBackground],
            ),
          ),
          child: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                LayoutBuilder(
                  builder: (context, viewport) {
                    final top = topAligned
                        ? (viewport.maxHeight * 0.19).clamp(62.0, 168.0)
                        : 68.0;
                    final bottom = topAligned ? 12.0 : 22.0;
                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(24, top, 24, bottom),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: 390,
                            minHeight: (viewport.maxHeight - top - bottom)
                                .clamp(0.0, double.infinity),
                          ),
                          child: Column(
                            mainAxisAlignment: registrationOtp
                                ? MainAxisAlignment.start
                                : customerSignIn
                                ? MainAxisAlignment.spaceBetween
                                : MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (registrationOtp)
                                _registrationOtpStep()
                              else
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Center(
                                      child: _BrandHeader(
                                        large: customerSignIn,
                                      ),
                                    ),
                                    const SizedBox(height: 25),
                                    if (_adminLogin && isSignIn) ...[
                                      Text(
                                        'auth_sign_in_by_login'.tr,
                                        key: const ValueKey('admin-auth-title'),
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall
                                            ?.copyWith(color: _loginText),
                                      ),
                                      const SizedBox(height: 22),
                                    ],
                                    BulkaMotionSwitcher(
                                      duration: BulkaMotion.standard,
                                      offset: const Offset(0.035, 0),
                                      scale: 0.995,
                                      child: _adminLogin && isSignIn
                                          ? _AdminPasswordLoginForm(
                                              key: const ValueKey(
                                                'admin-login',
                                              ),
                                              onLogin: widget.onAdminLogin,
                                              onAuthenticated: () =>
                                                  (widget.onOpenAdminPortal ??
                                                  openAdminPortal)(context),
                                              onLoadingChanged: (loading) {
                                                if (mounted) {
                                                  setState(
                                                    () => _loading = loading,
                                                  );
                                                }
                                              },
                                            )
                                          : Column(
                                              key: ValueKey(
                                                _recoveryLinkSent
                                                    ? 'recovery-link'
                                                    : _otpStep
                                                    ? 'otp'
                                                    : _newPasswordStep
                                                    ? 'new-password'
                                                    : _flow,
                                              ),
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: _recoveryLinkSent
                                                  ? _recoveryLinkStep(context)
                                                  : _otpStep
                                                  ? _otpCodeStep(context)
                                                  : _newPasswordStep
                                                  ? _registrationPasswordStep()
                                                  : _phoneStep(context),
                                            ),
                                    ),
                                    if (isSignIn) ...[
                                      const SizedBox(height: 12),
                                      _buildAccountLinks(),
                                    ],
                                  ],
                                ),
                              if (showLegal) const _LoginLegalFooter(),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (registrationOtp)
                  Positioned(
                    top: 10,
                    left: 16,
                    child: IconButton(
                      key: const ValueKey('otp-change-phone'),
                      onPressed: _changeOtpPhone,
                      tooltip: 'change_phone_btn'.tr,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: const Color(0x14782B0E),
                        foregroundColor: _loginText,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                if (widget.onClose != null)
                  Positioned(
                    top: 10,
                    right: 16,
                    child: IconButton(
                      onPressed: widget.onClose,
                      tooltip: 'close_tooltip'.tr,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: const Color(0x14782B0E),
                        foregroundColor: _loginText,
                      ),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _selectAdminLogin(bool admin) {
    FocusScope.of(context).unfocus();
    _update(() {
      _adminLogin = admin;
      _error = null;
      _passwordVisible = false;
      _passwordController.clear();
    });
  }
}

const _loginBackground = Color(0xFFFAF1E2);
const _loginText = Color(0xFF782B0E);
const _loginMuted = Color(0xFF6E6259);

class _LoginLegalFooter extends StatelessWidget {
  const _LoginLegalFooter({this.compact = false});
  final bool compact;

  static const _textStyle = TextStyle(
    color: _loginMuted,
    fontFamily: _descriptionFont,
    fontSize: 11.5,
    height: 1.45,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: compact ? 12 : 28),
    child: Column(
      children: [
        Text(
          'auth_legal_notice'.tr,
          textAlign: TextAlign.center,
          style: _textStyle,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (final document in const [
              (page: 'terms', label: 'reg_terms_short'),
              (page: 'privacy', label: 'reg_privacy_short'),
            ])
              TextButton(
                onPressed: () => launchUrl(
                  bulkaLegalPageUri(document.page),
                  mode: LaunchMode.platformDefault,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _loginText,
                  minimumSize: const Size(44, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: _textStyle.copyWith(
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                ),
                child: Text(document.label.tr, textAlign: TextAlign.center),
              ),
          ],
        ),
      ],
    ),
  );
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.large});

  final bool large;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('auth-brand-logo'),
      width: large ? 168 : 80,
      height: large ? 90 : 44,
      child: FittedBox(
        child: ClipRect(
          child: Align(
            // The lower line in the shared logo begins below this crop.
            alignment: const Alignment(0, -0.1),
            widthFactor: 0.41,
            heightFactor: 192 / 350,
            child: Image.asset(
              'assets/brand/bulka_logo.png',
              width: 1000,
              height: 350,
              filterQuality: FilterQuality.high,
              color: _loginText,
              colorBlendMode: BlendMode.srcIn,
              semanticLabel: 'Bulka',
            ),
          ),
        ),
      ),
    );
  }
}

/// Turns the storefront out and the sign-in page in on the same vertical axis.
class _BulkaLoginRoute extends MaterialPageRoute<bool> {
  _BulkaLoginRoute({
    required super.builder,
    required this.reduceMotion,
    super.settings,
  });

  final bool reduceMotion;

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : BulkaMotion.navigation;

  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      (context, animation, secondaryAnimation, allowSnapshotting, child) {
        return _turnPage(
          context,
          secondaryAnimation,
          entering: false,
          child: child!,
        );
      };

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _turnPage(context, animation, entering: true, child: child);

  Widget _turnPage(
    BuildContext context,
    Animation<double> animation, {
    required bool entering,
    required Widget child,
  }) {
    if (reduceMotion || BulkaMotion.reduced(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = Curves.easeInOutCubic.transform(animation.value);
        final turning = !animation.isCompleted && !animation.isDismissed;
        final visible = entering ? progress >= 0.5 : progress < 0.5;
        final angle = (entering ? progress - 1 : progress) * -pi;
        final plane = Matrix4.identity()
          ..setEntry(3, 2, 0.0011)
          ..rotateY(angle);
        return ColoredBox(
          color: !entering && !animation.isDismissed
              ? _loginBackground
              : Colors.transparent,
          child: Offstage(
            offstage: !visible,
            child: IgnorePointer(
              ignoring: turning,
              child: ClipRect(
                child: Transform(
                  alignment: Alignment.center,
                  transform: plane,
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String text;
  final bool loading;
  final Color color;
  final Color textColor;
  final IconData? icon;

  const _PrimaryButton({
    required this.onPressed,
    required this.text,
    this.loading = false,
    this.color = _bulkaYellow,
    this.textColor = _textDark,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GradientButton(
      onPressed: onPressed,
      loading: loading,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 24, color: Colors.white),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: _headingFont),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginAlert extends StatelessWidget {
  const _LoginAlert({required this.message, required this.icon});
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(message),
    tween: Tween(begin: 0.0, end: 1.0),
    duration: BulkaMotion.reduced(context)
        ? Duration.zero
        : const Duration(milliseconds: 380),
    builder: (_, t, child) => Transform.translate(
      offset: Offset(7 * sin(5 * pi * t) * (1 - t), 0),
      child: child,
    ),
    child: _InlineAlert(message: message, icon: icon),
  );
}

Future<void> _showLoginResult(
  NavigatorState navigator, {
  required bool created,
  required VoidCallback reveal,
}) async {
  final reduced = BulkaMotion.reduced(navigator.context);
  FocusManager.instance.primaryFocus?.unfocus();
  final entry = OverlayEntry(
    builder: (context) => _LoginResult(created: created, reduced: reduced),
  );
  navigator.overlay!.insert(entry);
  try {
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(Duration(milliseconds: reduced ? 400 : 1240));
    reveal();
    await Future<void>.delayed(Duration(milliseconds: reduced ? 280 : 760));
  } finally {
    entry.remove();
    entry.dispose();
  }
}

class _LoginResult extends StatelessWidget {
  const _LoginResult({required this.created, required this.reduced});
  final bool created, reduced;
  @override
  Widget build(BuildContext context) {
    final title = (created ? 'login_new_heading' : 'login_ok_heading').tr;
    final body = (created ? 'login_new_body' : 'login_ok_body').tr;
    final asset = created ? 'referral_gift' : 'login_brioche';
    return AbsorbPointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: reduced ? Duration.zero : const Duration(seconds: 2),
        builder: (_, t, child) {
          final u = reduced ? 1.0 : (t * 3.4).clamp(0.0, 1.0);
          final pop = Curves.easeOutBack.transform(u);
          final alpha = reduced ? 1.0 : min(t * 9, (1 - t) * 5).clamp(0.0, 1.0);
          return Opacity(
            opacity: alpha,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -.15),
                  radius: 1.05,
                  colors: [Color(0xFFFFE8AD), Color(0xFFFFFAF3)],
                ),
              ),
              child: Center(
                child: SingleChildScrollView(
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: pop,
                          child: Transform.rotate(
                            angle: (pop - 1) * .28,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox.square(
                                  dimension: min(
                                    162.0,
                                    MediaQuery.sizeOf(context).width * .42,
                                  ),
                                  child: Image.asset(
                                    'assets/brand/$asset.webp',
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) =>
                                        const SizedBox.shrink(),
                                  ),
                                ),
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Transform.scale(
                                    scale: reduced
                                        ? 1
                                        : Curves.easeOutBack.transform(
                                            ((t - .18) * 6).clamp(0.0, 1.0),
                                          ),
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _bulkaYellow,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 4,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.check_rounded,
                                        color: _bulkaBrown,
                                        size: 28,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Opacity(
                          opacity: reduced
                              ? 1
                              : ((t - .12) * 6).clamp(0.0, 1.0),
                          child: child,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: _headingFont,
            color: _bulkaBrown,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
          child: Column(
            children: [
              Text(title, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _loginMuted,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
