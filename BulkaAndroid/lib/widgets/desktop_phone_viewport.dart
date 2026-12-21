part of '../main.dart';

class BulkaDesktopPhoneViewport extends StatelessWidget {
  const BulkaDesktopPhoneViewport({
    required this.child,
    this.desktopModeOverride,
    this.staffDesktopMode = false,
    super.key,
  });

  static const desktopBreakpoint = 900.0;
  static const phoneContentSize = Size(430, 860);
  static const phoneSafeArea = EdgeInsets.only(top: 10, bottom: 10);
  static const _phoneFrameSize = Size(446, 884);

  final Widget child;
  final bool staffDesktopMode;

  @visibleForTesting
  final bool? desktopModeOverride;

  @override
  Widget build(BuildContext context) {
    final browserMediaQuery = MediaQuery.of(context);
    final browserSize = browserMediaQuery.size;
    final usePhoneViewport =
        desktopModeOverride ??
        (kIsWeb &&
            !bulkaBrowserIsTablet &&
            !bulkaBrowserIsPhone &&
            browserSize.width >= desktopBreakpoint);

    if (staffDesktopMode || !usePhoneViewport) return child;

    return RepaintBoundary(
      key: const ValueKey('bulka-desktop-backdrop'),
      child: CustomPaint(
        painter: const _BulkaDesktopBackdropPainter(),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final frameWidth = min(
                constraints.maxWidth,
                _phoneFrameSize.width,
              );
              final frameHeight = min(
                constraints.maxHeight,
                _phoneFrameSize.height,
              );
              final contentSize = Size(
                max(0, frameWidth - 16),
                max(0, frameHeight - 24),
              );
              final phoneMediaQuery = browserMediaQuery.copyWith(
                size: contentSize,
                padding: phoneSafeArea,
                viewPadding: phoneSafeArea,
                viewInsets: EdgeInsets.zero,
                systemGestureInsets: EdgeInsets.zero,
                displayFeatures: const [],
              );
              return Center(
                child: Semantics(
                  container: true,
                  child: SizedBox(
                    key: const ValueKey('bulka-desktop-phone-frame'),
                    width: frameWidth,
                    height: frameHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(42),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x4529111B),
                            blurRadius: 36,
                            offset: Offset(0, 16),
                          ),
                          BoxShadow(
                            color: Color(0x2429111B),
                            blurRadius: 7,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: CustomPaint(
                        painter: const _BurgundyPhoneFramePainter(),
                        child: Stack(
                          children: [
                            Positioned(
                              left: 8,
                              top: 16,
                              right: 8,
                              bottom: 8,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(34),
                                child: SizedBox(
                                  key: const ValueKey(
                                    'bulka-desktop-phone-content',
                                  ),
                                  width: contentSize.width,
                                  height: contentSize.height,
                                  child: MediaQuery(
                                    data: phoneMediaQuery,
                                    child: child,
                                  ),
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
            },
          ),
        ),
      ),
    );
  }
}

class _BurgundyPhoneFramePainter extends CustomPainter {
  const _BurgundyPhoneFramePainter();

  static const _metal = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFD49AAA),
      Color(0xFF8F435A),
      Color(0xFF542335),
      Color(0xFF9C5369),
      Color(0xFF3B1825),
    ],
    stops: [0, .23, .52, .77, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 16 || size.height <= 24) return;
    final bounds = Offset.zero & size;
    final edge = Paint()..shader = _metal.createShader(bounds);
    final bezel = RRect.fromRectAndRadius(
      bounds.deflate(4.5),
      const Radius.circular(38),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, const Radius.circular(42)),
      edge,
    );
    canvas.drawRRect(bezel, Paint()..color = const Color(0xFF180F14));
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds.deflate(.6), const Radius.circular(41)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x567B344A),
    );
    canvas.drawRRect(
      bezel,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = const Color(0xFFD494A5),
    );

    for (final y in [size.height * .1, size.height * .89]) {
      final antenna = Paint()
        ..color = const Color(0x70412032)
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(.4, y), Offset(4.3, y), antenna);
      canvas.drawLine(
        Offset(size.width - 4.3, y),
        Offset(size.width - .4, y),
        antenna,
      );
    }

    void sideButton(double x, double y, double height) {
      final button = Rect.fromLTWH(x, y, 4.5, height);
      final rim = RRect.fromRectAndRadius(button, const Radius.circular(2));
      canvas.drawRRect(
        rim.shift(const Offset(0, 1.2)),
        Paint()..color = const Color(0x75351320),
      );
      canvas.drawRRect(
        rim,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFBB7589), Color(0xFF662F42), Color(0xFF431E2C)],
          ).createShader(button),
      );
    }

    sideButton(-2.8, size.height * .127, 19);
    sideButton(-2.8, size.height * .173, 28);
    sideButton(-2.8, size.height * .224, 28);
    sideButton(size.width - 1.7, size.height * .196, 47);
    sideButton(size.width - 1.7, size.height * .342, 31);
  }

  @override
  bool shouldRepaint(covariant _BurgundyPhoneFramePainter oldDelegate) => false;
}

class _BulkaDesktopBackdropPainter extends CustomPainter {
  const _BulkaDesktopBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFF7F0E4), BlendMode.src);

    final shortestSide = min(size.width, size.height);
    final glowPaint = Paint()..color = const Color(0xFFFFC342).withAlpha(34);
    canvas.drawCircle(
      Offset(size.width * 0.08, size.height * 0.06),
      shortestSide * 0.42,
      glowPaint,
    );

    final ringPaint = Paint()
      ..color = const Color(0xFF6D3317).withAlpha(18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final ringCenter = Offset(size.width * 0.92, size.height * 0.88);
    for (final radiusFactor in const [0.20, 0.31, 0.42, 0.53]) {
      canvas.drawCircle(ringCenter, shortestSide * radiusFactor, ringPaint);
    }

    final accentPaint = Paint()
      ..color = const Color(0xFFD7AD66).withAlpha(28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = shortestSide * 0.035
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(size.width * 0.18, size.height * 0.96),
        width: shortestSide * 0.62,
        height: shortestSide * 0.28,
      ),
      pi * 1.08,
      pi * 0.72,
      false,
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BulkaDesktopBackdropPainter oldDelegate) {
    return false;
  }
}
