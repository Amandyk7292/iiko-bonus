part of '../main.dart';

extension _CashierQrScannerView on _CashierQrScannerState {
  String get _messageKey => switch (_status) {
    _CashierScannerStatus.loading => 'cashier_scanner_loading',
    _CashierScannerStatus.denied => 'cashier_scanner_denied',
    _CashierScannerStatus.unavailable => 'cashier_scanner_unavailable',
    _CashierScannerStatus.paused => 'cashier_scanner_paused',
    _CashierScannerStatus.running =>
      _invalidQr ? 'cashier_scanner_invalid' : 'cashier_scanner_hint',
  };

  Widget _buildScanner() {
    final running = _status == _CashierScannerStatus.running;
    final loading = _status == _CashierScannerStatus.loading;
    final matched = _matched;
    final busy = _verifying || matched != null;
    final reduced = BulkaMotion.reduced(context);
    return Scaffold(
      key: const ValueKey('cashier-live-scanner'),
      backgroundColor: const Color(0xfffffdfa),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final side = min(
              320.0,
              min(box.maxWidth - 44, max(164.0, box.maxHeight - 280)),
            );
            return Column(
              children: [
                Container(
                  width: double.infinity,
                  height: 104,
                  decoration: const BoxDecoration(
                    color: Color(0xffffbf19),
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(28),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: .25,
                        child: Image.asset(
                          'assets/brand/launch-brandbook-pattern.webp',
                          scale: 2.1,
                          repeat: ImageRepeat.repeat,
                          fit: BoxFit.none,
                        ),
                      ),
                      Center(
                        child: Image.asset(
                          'assets/brand/launch-brandbook-logo.webp',
                          width: 100,
                          semanticLabel: 'Bulka',
                        ),
                      ),
                      Positioned(
                        top: 12,
                        right: 12,
                        child: IconButton.filledTonal(
                          key: const ValueKey('cashier-scanner-close'),
                          tooltip: 'cashier_scanner_close'.tr,
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xfffff5d7),
                            foregroundColor: _bulkaBrown,
                          ),
                          onPressed: () => _finish(null),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        SizedBox(height: box.maxHeight > 740 ? 46 : 22),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            matched != null
                                ? 'reg_assisted'.tr
                                : 'cashier_scanner_title'.tr,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: _headingFont,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: _bulkaBrown,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox.square(
                          dimension: side,
                          child: CustomPaint(
                            foregroundPainter: _CashierQrFrame(),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  const ColoredBox(color: Color(0xff321b11)),
                                  _camera.buildPreview(),
                                  if (running && !busy && !reduced)
                                    const IgnorePointer(child: _QrBeam()),
                                  if (busy || !running)
                                    ColoredBox(
                                      color: const Color(0xfffff2d5),
                                      child: Center(
                                        child: matched != null
                                            ? TweenAnimationBuilder<double>(
                                                tween: Tween(
                                                  begin: 0.0,
                                                  end: 1.0,
                                                ),
                                                curve: Curves.easeOutBack,
                                                duration: Duration(
                                                  milliseconds: reduced
                                                      ? 0
                                                      : 490,
                                                ),
                                                builder: (_, t, child) =>
                                                    Transform.scale(
                                                      scale: t,
                                                      child: child,
                                                    ),
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    CircleAvatar(
                                                      radius: side * .14,
                                                      backgroundColor:
                                                          _bulkaYellow,
                                                      child: Icon(
                                                        Icons.check_rounded,
                                                        color: _bulkaBrown,
                                                        size: side * .18,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 14),
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 18,
                                                          ),
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        child: Text(
                                                          matched.name,
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 26,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color:
                                                                    _bulkaBrown,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            : loading || _verifying
                                            ? const CircularProgressIndicator(
                                                color: _bulkaBrown,
                                              )
                                            : const Icon(
                                                Icons.qr_code_scanner_rounded,
                                                size: 78,
                                                color: _bulkaBrown,
                                              ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              matched != null
                                  ? matched.location
                                  : _verifying
                                  ? 'cashier_qr_checking'.tr
                                  : _lookupFailed
                                  ? 'cashier_qr_unavailable'.tr
                                  : _messageKey.tr,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.4,
                                color: _lookupFailed || _invalidQr
                                    ? _authErrorRed
                                    : _loginMuted,
                              ),
                            ),
                          ),
                        ),
                        if (!busy && !running && !loading)
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: FilledButton.icon(
                              key: const ValueKey('cashier-scanner-retry'),
                              onPressed: () => unawaited(_start()),
                              style: FilledButton.styleFrom(
                                backgroundColor: _bulkaYellow,
                                foregroundColor: _bulkaBrown,
                              ),
                              icon: const Icon(Icons.refresh),
                              label: Text('cashier_scanner_retry'.tr),
                            ),
                          ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _QrBeam extends StatefulWidget {
  const _QrBeam();
  @override
  State<_QrBeam> createState() => _QrBeamState();
}

class _QrBeamState extends State<_QrBeam> with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1550),
  )..repeat(reverse: true);
  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: motion,
    builder: (_, child) => Align(
      alignment: Alignment(
        0,
        Curves.easeInOut.transform(motion.value) * 1.8 - .9,
      ),
      child: child,
    ),
    child: Container(
      height: 3,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        color: _bulkaYellow,
        boxShadow: const [BoxShadow(color: Color(0xffffb800), blurRadius: 12)],
      ),
    ),
  );
}

class _CashierQrFrame extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20)),
      border,
    );
    final corner = Paint()
      ..color = _bulkaYellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const edge = 28.0;
    for (final flipX in [false, true]) {
      for (final flipY in [false, true]) {
        canvas.save();
        canvas.translate(flipX ? size.width : 0, flipY ? size.height : 0);
        canvas.scale(flipX ? -1 : 1, flipY ? -1 : 1);
        canvas.drawPath(
          Path()
            ..moveTo(0, edge)
            ..lineTo(0, 20)
            ..quadraticBezierTo(0, 0, 20, 0)
            ..lineTo(edge, 0),
          corner,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CashierQrFrame oldDelegate) => false;
}
