part of '../main.dart';

String _st(String ru, String kk) => AppLang.current == 'kk' ? kk : ru;
bool get _mobileLock => !kIsWeb && (io.Platform.isIOS || io.Platform.isAndroid);
String get _bioLabel => !kIsWeb && io.Platform.isAndroid
    ? _st('Биометрия', 'Биометрия')
    : 'Face ID';
String get _deviceOnly =>
    _st('В приложении для iOS и Android', 'iOS және Android қолданбасында');

class _PhoneLock {
  _PhoneLock(String identity)
    : key =
          'bulka_lock_v1_${digests.sha256.convert(utf8.encode(identity.replaceAll(RegExp(r'[^0-9]'), '')))}';
  final String key;
  static const storage = vault.FlutterSecureStorage();
  Map<String, dynamic> data = {};
  bool get setup => data['setup'] == true;
  bool get hasPin => data['hash'] != null;
  bool get face => data['face'] == true;
  int get wait => max(
    0,
    ((data['until'] as int? ?? 0) -
            DateTime.now().millisecondsSinceEpoch +
            999) ~/
        1000,
  );
  Future<void> load() async {
    final value = await storage.read(key: key);
    if (value != null) {
      data = jsonDecode(value) as Map<String, dynamic>;
      if (!setup && (!hasPin || data['salt'] == null))
        throw const FormatException();
    }
  }

  Future<void> save(Map<String, dynamic> next) async {
    if (next.isEmpty) {
      await storage.delete(key: key);
    } else {
      await storage.write(key: key, value: jsonEncode(next));
    }
    data = next;
  }

  Future<List<int>> derive(String pin, List<int> salt) async {
    final k = await crypt.Pbkdf2(
      macAlgorithm: crypt.Hmac.sha256(),
      iterations: 100000,
      bits: 256,
    ).deriveKeyFromPassword(password: pin, nonce: salt);
    return k.extractBytes();
  }

  Future<void> setPin(String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) throw const FormatException();
    final random = Random.secure();
    final salt = List.generate(16, (_) => random.nextInt(256));
    await save({
      'hash': base64Encode(await derive(pin, salt)),
      'salt': base64Encode(salt),
      'face': face,
    });
  }

  Future<bool> verify(String pin) async {
    if (!hasPin || wait > 0) return false;
    final actual = await derive(pin, base64Decode(data['salt'] as String));
    final expected = base64Decode(data['hash'] as String);
    int diff = actual.length ^ expected.length;
    for (int j = 0; j < min(actual.length, expected.length); j++) {
      diff |= actual[j] ^ expected[j];
    }
    final count = diff == 0 ? 0 : (data['count'] as int? ?? 0) + 1;
    await save({
      ...data,
      'count': count,
      'until': count < 5
          ? 0
          : DateTime.now().millisecondsSinceEpoch +
                30000 * (1 << min(count - 5, 5)),
    });
    return diff == 0;
  }

  Future<bool> authenticate() async {
    final auth = biometric.LocalAuthentication();
    final types = await auth.getAvailableBiometrics();
    if (types.isEmpty ||
        (io.Platform.isIOS && !types.contains(biometric.BiometricType.face)))
      return false;
    return auth.authenticate(
      localizedReason: _st('Разблокируйте Bulka', 'Bulka құлпын ашыңыз'),
      biometricOnly: true,
    );
  }
}

class _AppLockGate extends StatefulWidget {
  const _AppLockGate({
    required this.identity,
    required this.login,
    this.avatarKey,
    this.avatarUrl,
    required this.logout,
    required this.child,
  });
  final String? identity;
  final String? avatarKey, avatarUrl;
  final Future<void> Function() login;
  final Future<void> Function() logout;
  final Widget child;
  @override
  State<_AppLockGate> createState() => _GateState();
}

class _GateState extends State<_AppLockGate> with WidgetsBindingObserver {
  _PhoneLock? lock;
  bool loading = false,
      locked = false,
      busy = false,
      broken = false,
      background = false;
  String? error;
  final field = TextEditingController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bind();
  }

  @override
  void didUpdateWidget(_AppLockGate old) {
    super.didUpdateWidget(old);
    if (widget.identity != old.identity) _bind();
  }

  void _bind() {
    attempt++;
    confirming = false;
    first = null;
    field.clear();
    error = null;
    lock = null;
    loading = locked = busy = broken = false;
    if (!_mobileLock || widget.identity == null || widget.identity!.isEmpty)
      return;
    final l = _PhoneLock(widget.identity!);
    lock = l;
    loading = true;
    unawaited(_load(l));
  }

  Future<void> _load(_PhoneLock l) async {
    try {
      await l.load();
    } catch (_) {
      if (mounted && lock == l)
        setState(() {
          loading = false;
          broken = locked = true;
        });
      return;
    }
    if (!mounted || lock != l) return;
    setState(() {
      loading = false;
      locked = l.hasPin || l.setup;
    });
    _prompt();
  }

  void _prompt() {
    if (!confirming && locked && lock?.face == true && !busy && !background) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && locked && !busy && !background) unawaited(_unlock(true));
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      background = true;
      if (lock?.hasPin == true || lock?.setup == true) {
        if (!busy) attempt++;
        first = null;
        field.clear();
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => locked = true);
      }
    } else if (state == AppLifecycleState.resumed && background) {
      background = false;
      _prompt();
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  Future<void> _unlock(bool bio) async {
    final l = lock;
    if (l == null ||
        busy ||
        broken ||
        confirming ||
        l.setup ||
        (bio && !l.face))
      return;
    final revision = attempt;
    final pin = field.text;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final ok = bio ? await l.authenticate() : await l.verify(pin);
      if (!mounted || lock != l) return;
      if (ok && !background && revision == attempt) {
        locked = false;
      } else {
        error = l.wait > 0
            ? _st('Повторите через ${l.wait} с', '${l.wait} с кейін қайталаңыз')
            : bio
            ? _st('Введите код-пароль', 'Құпия кодты енгізіңіз')
            : _st('Неверный код', 'Код қате');
      }
    } catch (_) {
      error = _st('Не удалось разблокировать', 'Құлып ашылмады');
    } finally {
      if (mounted && lock == l)
        setState(() {
          field.clear();
          busy = false;
        });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    field.dispose();
    super.dispose();
  }

  bool confirming = false;
  String? first;
  int attempt = 0;

  void askExit() {
    if (busy) return;
    setState(() {
      field.clear();
      first = null;
      error = null;
      confirming = true;
    });
  }

  Future<void> exitAccount() async {
    final device = lock;
    if (device == null || busy || !confirming) return;
    final login = widget.login;
    setState(() {
      busy = true;
      confirming = false;
    });
    try {
      await widget.logout();
      // Never discard a working PIN while the original session is still active.
      await device.save({'setup': true});
      if (mounted) await login();
    } catch (_) {
      if (mounted && device == lock) {
        setState(
          () => error = _st(
            'Не удалось выйти. Повторите попытку.',
            'Шығу мүмкін болмады. Қайталаңыз.',
          ),
        );
      }
    } finally {
      if (mounted && device == lock) setState(() => busy = false);
    }
  }

  void keyPress(String digit) {
    final device = lock;
    if (busy || broken || device == null || confirming || background) return;
    setState(() {
      error = null;
      if (digit == 'erase') {
        if (field.text.isNotEmpty)
          field.text = field.text.substring(0, field.text.length - 1);
      } else if (field.text.length < 4) {
        field.text += digit;
      }
    });
    if (field.text.length != 4) return;
    if (!device.setup) {
      unawaited(_unlock(false));
      return;
    }
    final value = field.text;
    field.clear();
    if (first == null) {
      setState(() => first = value);
      return;
    }
    if (first != value) {
      setState(
        () => error = _st(
          'Коды не совпадают. Повторите ввод.',
          'Кодтар сәйкес келмеді. Қайталаңыз.',
        ),
      );
      return;
    }
    first = null;
    unawaited(_setNew(device, value));
  }

  Future<void> _setNew(_PhoneLock device, String code) async {
    final revision = attempt;
    setState(() => busy = true);
    try {
      await device.setPin(code);
      if (mounted && device == lock && revision == attempt && !background)
        locked = false;
    } catch (_) {
      if (mounted && device == lock)
        error = _st('Не удалось сохранить код', 'Код сақталмады');
    } finally {
      if (mounted && device == lock) setState(() => busy = false);
    }
  }

  static const ink = Color(0xff542610);
  static const milk = Color(0xfffff9ee);
  Widget glyph(String path) => SvgPicture.string(
    '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="$path" stroke="#612d12" stroke-width="1.75" stroke-linejoin="round" stroke-linecap="round" fill="none"/></svg>',
    width: 26,
    height: 26,
  );
  Widget door() =>
      glyph('M12 3H4v17l8 2V3zm-3 9h.2M15 12h7m-3.5-3.5L22 12l-3.5 3.5');

  Widget exitSheet() => Stack(
    fit: StackFit.expand,
    children: [
      ModalBarrier(
        color: const Color(0x690f0904),
        dismissible: true,
        onDismiss: () => setState(() => confirming = false),
        semanticsLabel: _st('Отмена', 'Бас тарту'),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: const Color(0xfffffdfa),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 31,
                    backgroundColor: const Color(0xffffe39c),
                    child: door(),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _st('Выйти из аккаунта?', 'Аккаунттан шығасыз ба?'),
                    style: const TextStyle(
                      color: ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _st(
                      'Код-пароль и вход по биометрии на этом устройстве отключатся. После входа в этот аккаунт создайте новый код.',
                      'Осы құрылғыда құпия код пен биометрия өшеді. Осы аккаунтқа қайта кіргенде жаңа код орнатыңыз.',
                    ),
                    style: const TextStyle(
                      color: Color(0xff795743),
                      height: 1.45,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const ValueKey('pin-logout-confirm'),
                    onPressed: exitAccount,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 54),
                      backgroundColor: const Color(0xffffca43),
                      foregroundColor: ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                    child: Text(_st('Выйти из аккаунта', 'Аккаунттан шығу')),
                  ),
                  TextButton(
                    key: const ValueKey('pin-stay'),
                    onPressed: () => setState(() => confirming = false),
                    child: Text(
                      _st('Остаться', 'Қалу'),
                      style: const TextStyle(color: ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget padKey(String value, double size) {
    final face = value == 'face',
        erase = value == 'erase',
        digit = !face && !erase;
    if (face && lock?.face != true) return SizedBox.square(dimension: size);
    return SizedBox.square(
      dimension: size,
      child: Material(
        color: digit ? const Color(0xfffffdfa) : Colors.transparent,
        shape: CircleBorder(
          side: digit
              ? const BorderSide(color: Color(0xffeddbc2))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('unlock-$value'),
          customBorder: const CircleBorder(),
          highlightColor: const Color(0xffffdd85),
          onTap: busy
              ? null
              : face
              ? () => _unlock(true)
              : () => keyPress(value),
          child: Center(
            child: digit
                ? Text(
                    value,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 27,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                : Semantics(
                    label: face
                        ? _bioLabel
                        : _st('Стереть цифру', 'Санды өшіру'),
                    button: true,
                    child: glyph(
                      face
                          ? 'M3 8V5q0-2 2-2h3m8 0h3q2 0 2 2v3m0 8v3q0 2-2 2h-3M8 21H5q-2 0-2-2v-3M8 8v2m8-2v2m-4-1v4h-1m-3 2q4 4 8 0'
                          : 'M9 5h13v14H9l-7-7zM12 9l6 6m0-6-6 6',
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget panel() {
    final setup = lock?.setup == true;
    final title = broken
        ? _st('Защита недоступна', 'Қорғаныс қолжетімсіз')
        : setup
        ? (first == null
              ? _st('Создайте код-пароль', 'Құпия код жасаңыз')
              : _st('Повторите код', 'Кодты қайталаңыз'))
        : _st('С возвращением!', 'Қош келдіңіз!');
    return Material(
      color: milk,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xffffe9bc), milk],
            stops: [0, .44],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              excluding: confirming,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final size = min(
                      74.0,
                      min(
                        box.maxWidth * .203,
                        max(49.0, (box.maxHeight - 353) / 4.7),
                      ),
                    );
                    final tight = box.maxHeight < 685;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: box.maxHeight,
                              ),
                              child: Center(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    16,
                                    tight ? 36 : 58,
                                    16,
                                    14,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      DecoratedBox(
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Color(0x11532200),
                                              blurRadius: 18,
                                              offset: Offset(0, 5),
                                            ),
                                          ],
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: CustomerAvatar(
                                            avatarKey: widget.avatarKey,
                                            avatarUrl: widget.avatarUrl,
                                            size: tight ? 58 : 78,
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: tight ? 10 : 16),
                                      Text(
                                        title,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 23,
                                          fontWeight: FontWeight.w700,
                                          color: ink,
                                          letterSpacing: -.6,
                                        ),
                                      ),
                                      if (!broken) ...[
                                        const SizedBox(height: 7),
                                        Text(
                                          setup
                                              ? _st(
                                                  '4 цифры для входа',
                                                  'Кіруге арналған 4 сан',
                                                )
                                              : _st(
                                                  'Введите код-пароль',
                                                  'Құпия кодты енгізіңіз',
                                                ),
                                          style: const TextStyle(
                                            color: Color(0xff795743),
                                            fontSize: 15,
                                          ),
                                        ),
                                        const SizedBox(height: 19),
                                        Semantics(
                                          label: _st(
                                            'Введено цифр: ${field.text.length} из 4',
                                            '4 санның ${field.text.length} енгізілді',
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: List.generate(
                                              4,
                                              (n) => AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 130,
                                                ),
                                                margin:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 9,
                                                    ),
                                                width: 16,
                                                height: 16,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: n < field.text.length
                                                      ? const Color(0xffffae00)
                                                      : const Color(0xffeddfcf),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minHeight: tight ? 33 : 45,
                                        ),
                                        child: Center(
                                          child: busy
                                              ? const SizedBox.square(
                                                  dimension: 18,
                                                  child:
                                                      BulkaLoading(color: ink),
                                                )
                                              : Text(
                                                  error ?? '',
                                                  semanticsLabel: error,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: Color(0xff9b351b),
                                                  ),
                                                ),
                                        ),
                                      ),
                                      if (!broken)
                                        for (final row in const [
                                          ['1', '2', '3'],
                                          ['4', '5', '6'],
                                          ['7', '8', '9'],
                                          ['face', '0', 'erase'],
                                        ])
                                          Padding(
                                            padding: EdgeInsets.only(
                                              bottom: tight ? 8 : 13,
                                            ),
                                            child: SizedBox(
                                              width: 310,
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: row
                                                    .map((n) => padKey(n, size))
                                                    .toList(),
                                              ),
                                            ),
                                          ),
                                      if (!setup)
                                        TextButton(
                                          onPressed: busy ? null : askExit,
                                          child: Text(
                                            broken
                                                ? _st(
                                                    'Выйти из аккаунта',
                                                    'Аккаунттан шығу',
                                                  )
                                                : _st(
                                                    'Забыли код?',
                                                    'Кодты ұмыттыңыз ба?',
                                                  ),
                                            style: const TextStyle(
                                              fontSize: 15,
                                              color: Color(0xff833d19),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 12,
                          right: 16,
                          child: IconButton(
                            key: const ValueKey('pin-door'),
                            tooltip: _st(
                              'Выйти из аккаунта',
                              'Аккаунттан шығу',
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xe6fffaf0),
                              minimumSize: const Size.square(48),
                            ),
                            onPressed: busy ? null : askExit,
                            icon: door(),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (confirming) exitSheet(),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_mobileLock) return widget.child;
    final hide = locked || loading;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: hide,
          child: ExcludeFocus(excluding: hide, child: widget.child),
        ),
        if (hide)
          Overlay.wrap(
            child: loading
                ? const Material(
                    color: milk,
                    child: Center(child: BulkaLoading()),
                  )
                : panel(),
          ),
      ],
    );
  }
}

Widget _pinBox(TextEditingController c, bool busy, VoidCallback submit) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: TextField(
        controller: c,
        enabled: !busy,
        keyboardType: TextInputType.number,
        obscureText: true,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, letterSpacing: 12),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        onChanged: (s) {
          if (s.length == 4) submit();
        },
        decoration: const InputDecoration(
          hintText: '••••',
          border: OutlineInputBorder(),
        ),
      ),
    );

PageRoute<T> _settingsRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return PageRouteBuilder<T>(
    transitionDuration: BulkaMotion.duration(
      context,
      const Duration(milliseconds: 285),
    ),
    reverseTransitionDuration: BulkaMotion.duration(
      context,
      const Duration(milliseconds: 235),
    ),
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionsBuilder: (ctx, animation, _, child) {
      final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: eased,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(.075, 0),
            end: Offset.zero,
          ).animate(eased),
          child: child,
        ),
      );
    },
  );
}

class _Settings07 extends StatefulWidget {
  const _Settings07({required this.api, required this.onChanged, this.restoreBack});
  final VoidCallback? restoreBack;
  final BulkaApiClient api;
  final Future<void> Function() onChanged;
  @override
  State<_Settings07> createState() => _Settings07State();
}

class _Settings07State extends State<_Settings07> {
  bool busy = false;
  _PhoneLock? get device => context.findAncestorStateOfType<_GateState>()?.lock;
  void notify(String s) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(bulkaSnackBar(content: Text(s)));
  }

  Future<void> manage({bool bio = false}) async {
    final l = device;
    if (l == null) {
      notify(_deviceOnly);
      return;
    }
    if (busy) return;
    setState(() => busy = true);
    try {
      if (!bio || !l.hasPin || l.face) {
        final ok = await Navigator.push<bool>(
          context,
          _settingsRoute<bool>(
            context,
            builder: (_) => _PinSetup(
              l,
              verifyOnly: bio && l.face,
              backup: bio && !l.hasPin,
            ),
          ),
        );
        if (ok != true || !mounted || l != device) return;
      }
      if (bio) {
        if (l.face) {
          await l.save({...l.data, 'face': false});
        } else {
          if (!await l.authenticate()) {
            notify(
              _st(
                'Биометрия недоступна или отменена. Вход по коду включён.',
                'Биометрия қолжетімсіз. Құпия код қосулы.',
              ),
            );
            return;
          }
          if (!mounted || l != device) return;
          await l.save({...l.data, 'face': true});
        }
      }
    } catch (_) {
      notify(
        _st(
          'Не удалось изменить настройки. Проверьте биометрию устройства.',
          'Құрылғының биометриясын тексеріңіз.',
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = device;
    final kk = AppLang.current == 'kk';
    Widget section(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 5, bottom: 11),
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          Material(
            color: const Color(0xfffffdfa),
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ],
      ),
    );
    Widget row(
      String path,
      String title,
      String? detail,
      VoidCallback action, {
      bool toggle = false,
    }) => BulkaPressScale(
      enabled: !busy,
      pressedScale: .978,
      child: ListTile(
        onTap: busy ? null : action,
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
        leading: Container(
          width: 39,
          height: 39,
          decoration: BoxDecoration(
            color: const Color(0xfffff1ce),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Center(
            child: SvgPicture.string(
              '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="$path" fill="none" stroke="#562812" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>',
              width: 21,
              height: 21,
            ),
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Color(0xff562812),
          ),
        ),
        subtitle: detail == null
            ? null
            : Text(
                detail,
                style: const TextStyle(fontSize: 12, color: Color(0xff795743)),
              ),
        trailing: toggle && l != null
            ? Switch.adaptive(
                value: l.face,
                activeTrackColor: const Color(0xffffbc16),
                onChanged: busy ? null : (_) => action(),
              )
            : const Icon(Icons.chevron_right_rounded, size: 21),
      ),
    );
    return _settingsPage(_st('Настройки', 'Баптаулар'), [
      section(
        _st('Язык приложения', 'Қолданба тілі'),
        Container(
          padding: const EdgeInsets.all(5),
          color: const Color(0xffebe3d8),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: kk ? Alignment.centerRight : Alignment.centerLeft,
                  duration: BulkaMotion.duration(
                    context,
                    const Duration(milliseconds: 260),
                  ),
                  curve: Curves.easeInOutCubic,
                  child: FractionallySizedBox(
                    widthFactor: .5,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xffffcf52),
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final k in ['ru', 'kk'])
                    Expanded(
                      child: Semantics(
                        selected: kk == (k == 'kk'),
                        button: true,
                        child: BulkaPressScale(
                          pressedScale: .96,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () async {
                              await AppLang.setLanguage(k);
                              if (mounted) setState(() {});
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Center(
                                child: Text(
                                  k == 'ru' ? 'Русский' : 'Қазақша',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      section(
        _st('Вход в приложение', 'Қолданбаға кіру'),
        Column(
          children: [
            row(
              'M6 6h.6M12 6h.6M18 6h.6M6 12h.6M12 12h.6M18 12h.6M6 18h.6M12 18h.6M18 18h.6',
              _st('Код-пароль', 'Құпия код'),
              l == null
                  ? _st('4 цифры для входа', 'Кіру үшін 4 сан')
                  : l.hasPin
                  ? _st('Включено', 'Қосулы')
                  : _st('Выключено', 'Өшірулі'),
              () => manage(),
            ),
            const Divider(
              height: 1,
              indent: 67,
              endIndent: 15,
              color: Color(0xffeee5d8),
            ),
            row(
              'M3 8V5q0-2 2-2h3m8 0h3q2 0 2 2v3m0 8v3q0 2-2 2h-3M8 21H5q-2 0-2-2v-3M8 8v2m8-2v2m-4-1v4h-1m-3 2q4 4 8 0',
              _mobileLock
                  ? _bioLabel
                  : _st('Face ID и биометрия', 'Face ID және биометрия'),
              _st('При открытии приложения', 'Қолданбаны ашқанда'),
              () => manage(bio: true),
              toggle: true,
            ),
          ],
        ),
      ),
      section(
        _st('Аккаунт', 'Аккаунт'),
        row(
          'M13 8a5 5 0 1 1-10 0a5 5 0 0 1 10 0M12 12l9 9m-5-5 3-3m0 6 3-3',
          _st('Изменить пароль', 'Құпиясөзді өзгерту'),
          null,
          () async {
            if (busy) return;
            setState(() => busy = true);
            try {
              await Navigator.push<void>(
                context,
                _settingsRoute<void>(
                  context,
                  builder: (_) => _ChangePassword(widget.api, widget.onChanged),
                ),
              );
            } finally {
              if (mounted) setState(() => busy = false);
            }
          },
        ),
      ),
    ], restoreBack: widget.restoreBack);
  }
}

Widget _settingsPage(String title, List<Widget> children, {VoidCallback? restoreBack}) => Scaffold(
  backgroundColor: const Color(0xfff8f3eb),
  appBar: AppBar(
    backgroundColor: const Color(0xfff8f3eb),
    foregroundColor: const Color(0xff562812),
    leading: restoreBack == null ? null : BackButton(onPressed: restoreBack),
    centerTitle: true,
    title: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
    ),
  ),
  body: SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 24, 18, 44),
          children: restoreBack == null ? children : [
            for (final child in children) IgnorePointer(child: child),
            const LinearProgressIndicator(color: _bulkaYellow),
          ],
        ),
      ),
    ),
  ),
);

class _PinSetup extends StatefulWidget {
  const _PinSetup(
    this.device, {
    required this.verifyOnly,
    required this.backup,
  });
  final _PhoneLock device;
  final bool verifyOnly, backup;
  @override
  State<_PinSetup> createState() => _PinSetupState();
}

class _PinSetupState extends State<_PinSetup> {
  final c = TextEditingController();
  late bool verified = !widget.device.hasPin;
  String? first, error;
  bool busy = false;
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final value = c.text;
    c.clear();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final l = widget.device;
      if (!verified) {
        verified = await l.verify(value);
        if (!verified) {
          error = l.wait > 0
              ? _st(
                  'Попробуйте через ${l.wait} с',
                  '${l.wait} с кейін қайталаңыз',
                )
              : _st('Код неверный', 'Код қате');
        } else if (widget.verifyOnly && mounted) {
          Navigator.pop(context, true);
        }
      } else if (first == null) {
        first = value;
      } else if (first != value) {
        first = null;
        error = _st('Коды не совпадают', 'Кодтар сәйкес келмейді');
      } else {
        await l.setPin(value);
        if (mounted) Navigator.pop(context, true);
      }
    } catch (_) {
      error = _st('Не удалось сохранить код', 'Код сақталмады');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: _settingsPage(_st('Код-пароль', 'Құпия код'), [
      const SizedBox(height: 26),
      const Icon(Icons.lock_outline_rounded, size: 46),
      const SizedBox(height: 20),
      Text(
        !verified
            ? _st('Введите действующий код', 'Қазіргі кодты енгізіңіз')
            : first != null
            ? _st('Повторите код', 'Кодты қайталаңыз')
            : _st('Придумайте код из 4 цифр', '4 таңбалы код ойлап табыңыз'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
      ),
      if (widget.backup)
        Text(
          _st(
            'Код нужен, если биометрия недоступна.',
            'Биометрия қолжетімсіз болса, код қажет.',
          ),
          textAlign: TextAlign.center,
        ),
      _pinBox(c, busy, submit),
      if (error != null) Text(error!, textAlign: TextAlign.center),
      if (widget.device.hasPin &&
          verified &&
          !widget.verifyOnly &&
          first == null)
        TextButton(
          onPressed: busy
              ? null
              : () async {
                  try {
                    await widget.device.save({});
                    if (context.mounted) Navigator.pop(context, true);
                  } catch (_) {
                    if (mounted)
                      setState(
                        () => error = _st('Ошибка сохранения', 'Сақтау қатесі'),
                      );
                  }
                },
          child: Text(
            _st('Отключить код и биометрию', 'Код пен биометрияны өшіру'),
          ),
        ),
    ]),
  );
}

class _ChangePassword extends StatefulWidget {
  const _ChangePassword(this.api, this.onChanged);
  final BulkaApiClient api;
  final Future<void> Function() onChanged;
  @override
  State<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final fields = List.generate(3, (_) => TextEditingController());
  final hidden = [true, true, true];
  bool busy = false, success = false;
  String? error;
  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final [old, next, again] = fields.map((c) => c.text).toList();
    error = old.isEmpty
        ? _st('Введите действующий пароль', 'Қазіргі құпиясөзді енгізіңіз')
        : next.length < 8 ||
              utf8.encode(next).length > 72 ||
              !RegExp(r'\p{L}', unicode: true).hasMatch(next) ||
              !RegExp(r'\p{N}', unicode: true).hasMatch(next)
        ? _st(
            'Нужны буква и цифра, от 8 символов до 72 байт',
            'Кемі 8 таңба, бір әріп және бір сан, ең көбі 72 байт',
          )
        : old == next
        ? _st(
            'Новый пароль должен отличаться',
            'Жаңа құпиясөз басқа болуы керек',
          )
        : next != again
        ? _st('Пароли не совпадают', 'Құпиясөздер сәйкес келмейді')
        : null;
    if (error != null) {
      setState(() {});
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      await widget.api.changeOwnPassword(old, next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = switch (e is ApiException ? e.code : null) {
          'WRONG_CURRENT_PASSWORD' => _st(
            'Действующий пароль неверный',
            'Қазіргі құпиясөз қате',
          ),
          'NO_PASSWORD' => _st(
            'Задайте пароль через «Забыли пароль?»',
            'Құпиясөзді қалпына келтіріңіз',
          ),
          _ => _st(
            'Не удалось изменить пароль. Попробуйте позже.',
            'Құпиясөз өзгертілмеді. Кейінірек қайталаңыз.',
          ),
        };
      });
      return;
    }
    if (!mounted) return;
    for (final f in fields) {
      f.clear();
    }
    setState(() => success = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final labels = [
      _st('Действующий пароль', 'Қазіргі құпиясөз'),
      _st('Новый пароль', 'Жаңа құпиясөз'),
      _st('Повторите новый пароль', 'Жаңа құпиясөзді қайталаңыз'),
    ];
    final content = success
        ? [
            const SizedBox(height: 92),
            const Icon(Icons.check_rounded, size: 70, color: Color(0xff087653)),
            Text(
              _st('Пароль изменён', 'Құпиясөз өзгертілді'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            Text(
              _st('Войдите с новым паролем', 'Жаңа құпиясөзбен кіріңіз'),
              textAlign: TextAlign.center,
            ),
          ]
        : [
            for (int n = 0; n < 3; n++) ...[
              Text(
                labels[n],
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 7),
              TextField(
                controller: fields[n],
                enabled: !busy,
                autocorrect: false,
                enableSuggestions: false,
                obscureText: hidden[n],
                autofillHints: [
                  n == 0 ? AutofillHints.password : AutofillHints.newPassword,
                ],
                textInputAction: n == 2
                    ? TextInputAction.done
                    : TextInputAction.next,
                onSubmitted: n == 2 ? (_) => submit() : null,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: Color(0xffebd4b9)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(
                      color: Color(0xff763815),
                      width: 1.5,
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: hidden[n]
                        ? _st('Показать', 'Көрсету')
                        : _st('Скрыть', 'Жасыру'),
                    onPressed: () => setState(() => hidden[n] = !hidden[n]),
                    icon: Icon(
                      hidden[n]
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 17),
            ],
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: fields[1],
              builder: (_, v, child) {
                final text = v.text;
                Widget chip(String label, bool ok) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: ok
                        ? const Color(0xffdef2e3)
                        : const Color(0xfff1e9de),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: ok
                          ? const Color(0xff12673c)
                          : const Color(0xff562812),
                    ),
                  ),
                );
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    chip(_st('8+ символов', '8+ таңба'), text.length >= 8),
                    chip(
                      _st('Буква', 'Әріп'),
                      RegExp(r'\p{L}', unicode: true).hasMatch(text),
                    ),
                    chip(
                      _st('Цифра', 'Сан'),
                      RegExp(r'\p{N}', unicode: true).hasMatch(text),
                    ),
                  ],
                );
              },
            ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Color(0xffa03015))),
          ];
    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Text(
          _st(
            'После смены пароля войдите заново.',
            'Құпиясөзді ауыстырған соң қайта кіріңіз.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 14),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xffffdf85), Color(0xffffb70b)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xff562812),
              minimumSize: const Size(0, 52),
            ),
            onPressed: busy ? null : submit,
            child: Text(busy ? '…' : _st('Сохранить пароль', 'Сақтау')),
          ),
        ),
      ],
    );
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: const Color(0xfffffcf8),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: LayoutBuilder(
              builder: (context, c) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              decoration: const BoxDecoration(
                                color: Color(0xffffbf20),
                                image: DecorationImage(
                                  image: AssetImage(
                                    'assets/brand/launch-brandbook-pattern.webp',
                                  ),
                                  alignment: Alignment.topRight,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              child: DecoratedBox(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xffffd058),
                                      Color(0x33ffc23a),
                                    ],
                                    stops: [.33, 1],
                                  ),
                                ),
                                child: SafeArea(
                                  bottom: false,
                                  child: Column(
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          15,
                                          12,
                                          15,
                                          20,
                                        ),
                                        child: Row(
                                          children: [
                                            const CircleAvatar(
                                              backgroundColor: Color(
                                                0x88ffffff,
                                              ),
                                              radius: 22,
                                              child: BackButton(
                                                color: Color(0xff562812),
                                              ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                _st(
                                                  'Безопасность',
                                                  'Қауіпсіздік',
                                                ),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 44),
                                          ],
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          20,
                                          4,
                                          20,
                                          24,
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.verified_user_outlined,
                                              size: 32,
                                              color: Color(0xff562812),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                _st(
                                                  'Изменить пароль',
                                                  'Құпиясөзді өзгерту',
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 23,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: -.8,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        height: 32,
                                        decoration: const BoxDecoration(
                                          color: Color(0xfffffcf8),
                                          borderRadius: BorderRadius.vertical(
                                            top: Radius.circular(32),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: content,
                              ),
                            ),
                          ],
                        ),
                        if (!success)
                          SafeArea(
                            top: false,
                            minimum: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                            child: footer,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
