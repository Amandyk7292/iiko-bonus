part of '../main.dart';

/// Shows the local launch artwork only while real initialization is pending.
class BulkaInitializationView extends StatelessWidget {
  const BulkaInitializationView({
    required this.initialization,
    required this.child,
    this.isWeb = kIsWeb,
    super.key,
  });

  final Future<void> initialization;
  final Widget child;
  final bool isWeb;

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: initialization,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done) return child;
      return isWeb
          ? const SizedBox.shrink()
          : const NativeLaunchArtwork(holdFirstFrame: true);
    },
  );
}

/// Uses the supplied launch artwork without changing the logo's proportions.
class NativeLaunchArtwork extends StatefulWidget {
  const NativeLaunchArtwork({this.holdFirstFrame = false, super.key});

  static const asset = 'assets/brand/wrapper-start.png';
  static const background = Color(0xFFFFC238);
  final bool holdFirstFrame;

  @override
  State<NativeLaunchArtwork> createState() => _NativeLaunchArtworkState();
}

class _NativeLaunchArtworkState extends State<NativeLaunchArtwork>
    with SingleTickerProviderStateMixin {
  static const _logo = AssetImage('assets/brand/launch-brandbook-logo.webp');
  static const _pattern = AssetImage(
    'assets/brand/launch-brandbook-pattern.webp',
  );
  _BulkaLaunchWrapperState? _wrapper;
  bool _holdingFirstFrame = false;
  bool _nativeFrameReady = false;
  bool _preparingPaper = false;
  bool _paperReady = false;
  late final AnimationController _unfold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wrapper != null) return;
    if (BulkaMotion.reduced(context)) {
      _unfold.stop();
      _unfold.value = 0;
      return;
    }
    if (!_preparingPaper) {
      _preparingPaper = true;
      unawaited(_preparePaper());
    }
    _startUnfold();
  }

  Future<void> _preparePaper() async {
    var failed = false;
    await Future.wait([
      for (final artwork in [_logo, _pattern])
        precacheImage(artwork, context, onError: (_, _) => failed = true),
    ]);
    if (!mounted || failed) return;
    _paperReady = true;
    _startUnfold();
  }

  void _startUnfold() {
    if (_nativeFrameReady &&
        _paperReady &&
        _unfold.isDismissed &&
        !_unfold.isAnimating &&
        !BulkaMotion.reduced(context)) {
      _unfold.forward();
    }
  }

  @override
  void initState() {
    super.initState();
    _wrapper = context.findAncestorStateOfType<_BulkaLaunchWrapperState>();
    if (_wrapper != null) {
      _wrapper!._pending++;
      return;
    }
    if (!kIsWeb && widget.holdFirstFrame) {
      // Match the OS splash while the first local PNG decodes.
      WidgetsBinding.instance.deferFirstFrame();
      _holdingFirstFrame = true;
    }
  }

  void _onNativeFrame() {
    if (_nativeFrameReady) return;
    _nativeFrameReady = true;
    _releaseFirstFrame();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startUnfold();
    });
  }

  void _releaseFirstFrame() {
    if (!_holdingFirstFrame) return;
    _holdingFirstFrame = false;
    scheduleMicrotask(WidgetsBinding.instance.allowFirstFrame);
  }

  @override
  void dispose() {
    _releaseFirstFrame();
    _wrapper?._stageFinished();
    if (_wrapper == null) _unfold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _wrapper != null
      ? ColoredBox(
          color: NativeLaunchArtwork.background,
          child: Image.asset(
            NativeLaunchArtwork.asset,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        )
      : ColoredBox(
          color: NativeLaunchArtwork.background,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                NativeLaunchArtwork.asset,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                  if (frame != null) _onNativeFrame();
                  return child;
                },
                errorBuilder: (context, error, stackTrace) {
                  _onNativeFrame();
                  return const SizedBox.expand();
                },
              ),
              if (!BulkaMotion.reduced(context))
                AnimatedBuilder(
                  animation: _unfold,
                  child: const Image(image: _logo, excludeFromSemantics: true),
                  builder: (context, logo) {
                    final phase = _unfold.value;
                    if (phase == 0) return const SizedBox.shrink();
                    final opening = Curves.easeOutCubic.transform(phase);
                    return Opacity(
                      opacity: (phase * 6).clamp(0.0, 1.0),
                      child: RepaintBoundary(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final height = box.maxHeight;
                            final width = box.maxWidth;
                            final sheetHeight = height * 0.54;
                            final crestWidth = min(
                              width * 0.78,
                              min(340.0, max(width, height * 9 / 16) * 0.505),
                            );
                            return ColoredBox(
                              color: const Color(0xFFFAF1E2),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    top: -height * 0.435 * opening,
                                    height: sheetHeight,
                                    child: const _LaunchPaper(
                                      pattern: _pattern,
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: -height * 0.39 * opening,
                                    height: sheetHeight,
                                    child: const RotatedBox(
                                      quarterTurns: 2,
                                      child: _LaunchPaper(pattern: _pattern),
                                    ),
                                  ),
                                  Center(
                                    child: SizedBox(
                                      width: crestWidth,
                                      child: logo,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
}

class _LaunchPaper extends StatelessWidget {
  const _LaunchPaper({required this.pattern});

  final ImageProvider pattern;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _LaunchPaperEdge(),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFB300),
        image: DecorationImage(
          image: pattern,
          fit: BoxFit.none,
          alignment: Alignment.bottomCenter,
          repeat: ImageRepeat.repeat,
          scale: 1.9,
          opacity: 0.40,
        ),
      ),
      child: const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(0, 0.79),
            end: Alignment.bottomCenter,
            colors: [Color(0x00D28023), Color(0xA3D28023)],
          ),
        ),
      ),
    ),
  );
}

class _LaunchPaperEdge extends CustomClipper<Path> {
  const _LaunchPaperEdge();

  @override
  Path getClip(Size size) {
    final amplitude = min(9.0, size.height * 0.08);
    final edge = size.height - amplitude;
    final path = Path()..lineTo(0, edge);
    for (var part = 1; part <= 48; part++) {
      final position = part / 48;
      path.lineTo(
        size.width * position,
        edge + sin(position * pi * 6) * amplitude,
      );
    }
    return path
      ..lineTo(size.width, 0)
      ..close();
  }

  @override
  bool shouldReclip(_LaunchPaperEdge oldClipper) => false;
}

/// One overlay survives the preference, welcome and session gates.
class BulkaLaunchWrapper extends StatefulWidget {
  const BulkaLaunchWrapper({
    required this.child,
    this.opened = false,
    super.key,
  });
  final bool opened;
  final Widget child;
  @override
  State<BulkaLaunchWrapper> createState() => _BulkaLaunchWrapperState();
}

class _BulkaLaunchWrapperState extends State<BulkaLaunchWrapper>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    value: widget.opened ? .46 : 0,
  );
  int _pending = 0;
  bool _started = false, _opened = false, _closing = false, _done = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BulkaMotion.reduced(context)) {
      _motion.stop();
      _done = true;
    } else if (!_started && !_done) {
      _started = true;
      unawaited(_start());
    }
  }

  static const _launch = MethodChannel('com.bulka.bonus/launch');

  Future<bool> _nativeOpening() async {
    try {
      return await _launch
              .invokeMethod<bool>('active')
              .timeout(const Duration(milliseconds: 500)) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _start() async {
    final nativeOpening =
        widget.opened ||
        (defaultTargetPlatform == TargetPlatform.iOS && await _nativeOpening());
    if (!mounted || _done) return;
    if (nativeOpening) {
      _motion.value = .46;
    }
    bool failed = false;
    final binding = WidgetsBinding.instance;
    binding.deferFirstFrame();
    try {
      await Future.wait([
        for (final image in [
          _NativeLaunchArtworkState._logo,
          const AssetImage(NativeLaunchArtwork.asset),
        ])
          precacheImage(image, context, onError: (_, _) => failed = true),
      ]).timeout(
        const Duration(milliseconds: 700),
        onTimeout: () {
          failed = true;
          return [];
        },
      );
    } finally {
      binding.allowFirstFrame();
    }
    if (!mounted || _done) return;
    if (failed && !nativeOpening) {
      setState(() => _done = true);
      return;
    }
    // Android holds its starting window over Flutter until the first raster.
    // Start the reveal on a fresh frame, after the system splash has left.
    if (!nativeOpening && defaultTargetPlatform == TargetPlatform.android) {
      await WidgetsBinding.instance.waitUntilFirstFrameRasterized.timeout(
        const Duration(seconds: 1),
        onTimeout: () {},
      );
      if (!mounted || _done) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _done) return;
    }
    if (nativeOpening) {
      if (!widget.opened) await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _done) return;
      if (!widget.opened) {
        try {
          await _launch
              .invokeMethod<void>('release')
              .timeout(const Duration(seconds: 2));
        } catch (_) {
          // The native window also has an independent fallback timeout.
        }
      }
      if (!mounted || _done) return;
    } else {
      await _motion.animateTo(
        .46,
        duration: const Duration(milliseconds: 1100),
      );
      if (mounted && !_done) {
        _motion.value = .46;
      }
    }
    if (!mounted || _done) return;
    _opened = true;
    _reveal();
  }

  void _stageFinished() {
    _pending--;
    // A new gate can replace the previous one in this same frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal();
    });
  }

  void _reveal() {
    if (!_opened || _pending != 0 || _closing || _done) return;
    _closing = true;
    _motion.animateTo(1, duration: const Duration(milliseconds: 1090)).then((
      _,
    ) {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    fit: StackFit.expand,
    children: [
      widget.child,
      if (!_done)
        Positioned.fill(
          child: BlockSemantics(
            key: const ValueKey('launch-wrapper-cover'),
            child: AbsorbPointer(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, _) {
                    const curve = Cubic(.42, 0, .24, 1);
                    final t = curve.transform(
                      (_motion.value / .46).clamp(0.0, 1.0),
                    );
                    final elapsed =
                        max(0.0, (_motion.value - .46) / .54) * 1090;
                    final fade = curve.transform(
                      ((elapsed - 440) / 650).clamp(0.0, 1.0),
                    );
                    final ink = curve.transform(
                      ((elapsed - 350) / 410).clamp(0.0, 1.0),
                    );
                    return Opacity(
                      opacity: 1 - fade,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final width = min(340.0, box.maxWidth * .6);
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(
                                color: NativeLaunchArtwork.background,
                              ),
                              const Image(
                                image: AssetImage(NativeLaunchArtwork.asset),
                                fit: BoxFit.fill,
                                excludeFromSemantics: true,
                              ),
                              Positioned(
                                left: (box.maxWidth - width) / 2,
                                top: box.maxHeight * .44,
                                width: width,
                                height: width * .48,
                                child: Opacity(
                                  opacity: t * (1 - ink),
                                  child: Transform.rotate(
                                    angle: -(1 - t) * pi / 36,
                                    child: Transform.scale(
                                      scale: .64 + .36 * t,
                                      child: const Image(
                                        image: _NativeLaunchArtworkState._logo,
                                        fit: BoxFit.contain,
                                        excludeFromSemantics: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
