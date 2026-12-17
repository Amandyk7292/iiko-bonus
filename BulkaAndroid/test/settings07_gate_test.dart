import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/rendering.dart';
import 'dart:io' as io;
import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulka_bonus/main.dart'
    show AppLang, CustomerAvatar, buildBulkaTheme;
import 'package:local_auth/local_auth.dart' as biometric;
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as vault;
import 'package:cryptography/cryptography.dart' as crypt;
import 'package:crypto/crypto.dart' as digests;

class FakeBiometrics {
  static int calls = 0;
  static bool allow = false;
  Future<List<biometric.BiometricType>> getAvailableBiometrics() async => [
    biometric.BiometricType.face,
  ];
  Future<bool> authenticate({
    required String localizedReason,
    required bool biometricOnly,
  }) async {
    expect(biometricOnly, true);
    calls++;
    return allow;
  }
}

String _st(String ru, String kk) => AppLang.current == 'kk' ? kk : ru;
bool get _mobileLock => true;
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
    final auth = FakeBiometrics();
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
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: ink,
                                                      ),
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
                    child: Center(child: CircularProgressIndicator()),
                  )
                : panel(),
          ),
      ],
    );
  }
}

void main() {
  test('PIN matching and throttle', () async {
    vault.FlutterSecureStorage.setMockInitialValues({});
    final lock = _PhoneLock('77011111111');
    await lock.setPin('1234');
    expect(await lock.verify('1234'), true);
    for (int n = 0; n < 5; n++) {
      expect(await lock.verify('9876'), false);
    }
    final restored = _PhoneLock('77011111111');
    await restored.load();
    expect(restored.wait, greaterThan(0));
  });
  testWidgets(
    'biometry runs on cold launch and resume, cancellation keeps gate closed',
    (t) async {
      vault.FlutterSecureStorage.setMockInitialValues({});
      final lock = _PhoneLock('77022222222');
      await lock.save({'hash': 'hash', 'salt': 'salt', 'face': true});
      await t.pumpWidget(
        MaterialApp(
          builder: (_, child) => _AppLockGate(
            identity: '77022222222',
            logout: () async {},
            login: () async {},
            child: child!,
          ),
          home: const Scaffold(body: Text('private')),
        ),
      );
      await t.pumpAndSettle();
      expect(FakeBiometrics.calls, 1);
      expect(find.text('private'), findsNothing);
      await t.tap(find.byKey(const ValueKey('unlock-2')));
      await t.pump();
      FakeBiometrics.allow = true;
      await t.tap(find.byKey(const ValueKey('unlock-face')));
      await t.pumpAndSettle();
      expect(find.text('private'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      FakeBiometrics.allow = false;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(FakeBiometrics.calls, 3);
      expect(find.text('private'), findsNothing);
    },
  );
  for (final width in [390.0, 320.0]) {
    testWidgets('door recovery, cancellation and mandatory PIN at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width == 390 ? 800 : 568);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      vault.FlutterSecureStorage.setMockInitialValues({});
      final lock = _PhoneLock('77033333333');
      await lock.save({'hash': 'hash', 'salt': 'salt', 'face': false});
      final id = ValueNotifier<String?>('77033333333');
      var fail = true, inputs = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          builder: (_, child) => ValueListenableBuilder<String?>(
            valueListenable: id,
            builder: (_, v, _) => _AppLockGate(
              identity: v,
              logout: () async {
                if (fail) throw Exception();
                id.value = null;
              },
              login: () async {
                inputs++;
              },
              child: child!,
            ),
          ),
          home: const Scaffold(body: Text('private')),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('private'), findsNothing);
      Future<void> press(String k) async {
        final f = find.byKey(ValueKey(k));
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await press('pin-door');
      await press('pin-stay');
      expect(inputs, 0);
      await press('pin-door');
      await press('pin-logout-confirm');
      await lock.load();
      expect(lock.hasPin, true);
      expect(inputs, 0);
      fail = false;
      await t.tap(find.text('Забыли код?'));
      await t.pumpAndSettle();
      await press('pin-logout-confirm');
      expect(inputs, 1);
      await lock.load();
      expect(lock.hasPin, false);
      expect(lock.setup, true);
      id.value = '77033333333';
      await t.pumpAndSettle();
      expect(find.text('Создайте код-пароль'), findsOneWidget);
      for (final n in '43214320'.split('')) {
        await press('unlock-$n');
      }
      expect(find.text('Коды не совпадают. Повторите ввод.'), findsOneWidget);
      expect(find.text('private'), findsNothing);
      for (final n in '4321'.split('')) {
        await press('unlock-$n');
      }
      await t.pumpAndSettle();
      expect(find.text('private'), findsOneWidget);
      await lock.load();
      expect(lock.hasPin, true);
      expect(lock.setup, false);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('private'), findsNothing);
      for (final n in '4321'.split('')) {
        await press('unlock-$n');
      }
      expect(find.text('private'), findsOneWidget);
    });
  }
}
