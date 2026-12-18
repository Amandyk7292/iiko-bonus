import 'package:flutter/material.dart';

/// Quiet light: fade only, never move or resize the surrounding layout.
class QuietLight extends StatefulWidget {
  const QuietLight({super.key, required this.child});
  final Widget child;
  @override
  State<QuietLight> createState() => _QuietLightState();
}

class _QuietLightState extends State<QuietLight>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final opacity = controller
      .drive(CurveTween(curve: Curves.easeInOut))
      .drive(Tween(begin: .35, end: 1.0));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      controller.stop();
      controller.value = 1;
    } else if (!controller.isAnimating) {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: opacity, child: widget.child);
}

class BulkaLoading extends StatelessWidget {
  const BulkaLoading({super.key, this.color, this.semanticsLabel})
    : wide = false;
  const BulkaLoading.wide({super.key, this.color})
    : wide = true,
      semanticsLabel = null;
  final bool wide;
  final Color? color;
  final String? semanticsLabel;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          semanticsLabel ??
          (Localizations.localeOf(context).languageCode == 'kk'
              ? 'Жүктелуде'
              : 'Загрузка'),
      child: Center(
        widthFactor: wide ? null : 1,
        heightFactor: 1,
        child: SizedBox(
          width: wide ? 112 : 32,
          height: wide ? 14 : 28,
          child: _DoughLoader(color: color),
        ),
      ),
    );
  }
}

class _DoughLoader extends StatefulWidget {
  const _DoughLoader({this.color});
  final Color? color;
  @override
  State<_DoughLoader> createState() => _DoughLoaderState();
}

class _DoughLoaderState extends State<_DoughLoader>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _clock.stop();
      _clock.value = 0;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: DoughPainter(
        _clock,
        widget.color,
        Theme.of(context).brightness == Brightness.dark,
      ),
    ),
  );
}

/// Variant 04. Each dot compresses briefly on takeoff and landing.
class DoughPainter extends CustomPainter {
  DoughPainter(this.clock, this.color, this.dark) : super(repaint: clock);
  final Animation<double> clock;
  final Color? color;
  final bool dark;
  static const _stages = [
    (0.0, 3.0, 1.02, .96),
    (.12, 4.0, 1.12, .82),
    (.32, -8.0, .92, 1.09),
    (.52, 4.0, 1.12, .82),
    (.58, 3.0, 1.02, .96),
    (1.0, 3.0, 1.02, .96),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final unit = (size.width / 56).clamp(0.0, size.height / 34);
    if (unit <= 0) return;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(unit);
    final paint = Paint();
    for (var i = 0; i < 3; i++) {
      final phase = (clock.value - i * 145 / 1350) % 1;
      final j = _stages.indexWhere((s) => s.$1 > phase);
      final a = _stages[j - 1], b = _stages[j];
      final t = Curves.easeInOut.transform((phase - a.$1) / (b.$1 - a.$1));
      double blend(double l, double r) => l + (r - l) * t;
      final x = 18.0 * (i - 1);
      final ink =
          color ??
          [
            dark ? const Color(0xffffe2a3) : const Color(0xff713512),
            const Color(0xffe58014),
            const Color(0xffffb612),
          ][i];
      paint
        ..style = PaintingStyle.fill
        ..color = ink.withValues(alpha: .15);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 13), width: 14, height: 3.4),
        paint,
      );
      canvas.save();
      canvas.translate(x, 2 + blend(a.$2, b.$2));
      canvas.scale(blend(a.$3, b.$3), blend(a.$4, b.$4));
      paint.color = ink;
      canvas.drawCircle(Offset.zero, 7.5, paint);
      paint
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4
        ..color = const Color(0x88ffffff);
      canvas.drawPath(
        Path()
          ..moveTo(-4, -1)
          ..quadraticBezierTo(-3, -4, 0, -4),
        paint,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DoughPainter old) =>
      clock != old.clock || color != old.color || dark != old.dark;
}

class BulkaRefresh extends StatefulWidget {
  const BulkaRefresh({super.key, required this.child, required this.onRefresh});
  final Widget child;
  final RefreshCallback onRefresh;
  @override
  State<BulkaRefresh> createState() => _BulkaRefreshState();
}

class _BulkaRefreshState extends State<BulkaRefresh> {
  bool visible = false;
  @override
  Widget build(BuildContext context) => RefreshIndicator.noSpinner(
    onRefresh: widget.onRefresh,
    onStatusChange: (status) {
      final show =
          status == RefreshIndicatorStatus.armed ||
          status == RefreshIndicatorStatus.snap ||
          status == RefreshIndicatorStatus.refresh;
      if (mounted && visible != show) setState(() => visible = show);
    },
    child: Stack(
      children: [
        widget.child,
        if (visible)
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Material(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: BulkaLoading(),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
