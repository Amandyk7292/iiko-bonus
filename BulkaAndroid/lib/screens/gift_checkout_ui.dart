part of '../main.dart';

const _giftInk = _textDark;
const _giftSurface = Color(0xfffffdfa);
const _giftHint = Color(0xff69564d);
const _giftRule = _customerNavigationDivider;
const _giftBody = TextStyle(
  fontSize: 14,
  height: 1.35,
  fontWeight: FontWeight.w500,
  color: _giftInk,
);
const _giftHeading = TextStyle(
  fontSize: 16,
  height: 1.3,
  fontWeight: FontWeight.w700,
  letterSpacing: -.45,
  color: _giftInk,
);
const _giftCaption = TextStyle(
  fontSize: 11,
  height: 1.45,
  fontWeight: FontWeight.w500,
  color: _giftHint,
);
const _giftAction = TextStyle(
  fontSize: 10,
  height: 1.35,
  letterSpacing: 1.15,
  fontWeight: FontWeight.w700,
  color: _giftInk,
);

class _GiftActionButton extends StatelessWidget {
  const _GiftActionButton(this.label, this.onTap, {this.busy = false});
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: BulkaPressScale(
      pressedScale: .983,
      child: Material(
        color: Colors.transparent,
        child: BulkaButtonSurface(
          radius: 2,
          ink: true,
          disabled: onTap == null && !busy,
          child: InkWell(
            onTap: onTap,
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: _giftInk,
                      ),
                    )
                  : Text(
                      label.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: _giftAction.copyWith(
                        fontSize: 11,
                        color: onTap == null ? _giftHint : _giftInk,
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _GiftHeader extends StatelessWidget {
  const _GiftHeader(this.title, {this.back, this.close, this.step});
  final String title;
  final VoidCallback? back, close;
  final int? step;
  @override
  Widget build(BuildContext context) {
    final current = step;
    return Column(
      children: [
        Row(
          children: [
            SizedBox.square(
              dimension: 48,
              child: back == null
                  ? null
                  : IconButton(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.transparent,
                      ),
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onPressed: back,
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: _giftInk,
                        size: 19,
                      ),
                    ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: BulkaMotion.duration(context, BulkaMotion.standard),
                child: Text(
                  title,
                  key: ValueKey(title),
                  textAlign: TextAlign.center,
                  style: _giftHeading,
                ),
              ),
            ),
            SizedBox.square(
              dimension: 48,
              child: close == null
                  ? null
                  : IconButton(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.transparent,
                      ),
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonTooltip,
                      onPressed: close,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 25,
                        color: _giftInk,
                      ),
                    ),
            ),
          ],
        ),
        if (current != null) ...[
          Row(
            children: [
              for (var i = 0; i < 5; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 11),
                    child: Semantics(
                      selected: i == current,
                      child: AnimatedDefaultTextStyle(
                        duration: BulkaMotion.duration(
                          context,
                          BulkaMotion.standard,
                        ),
                        style: _giftBody.copyWith(
                          fontWeight: FontWeight.w700,
                          color: i <= current
                              ? _giftInk
                              : const Color(0xffaf9e91),
                        ),
                        child: Text('${i + 1}', textAlign: TextAlign.center),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          TweenAnimationBuilder<double>(
            duration: BulkaMotion.duration(context, BulkaMotion.emphasized),
            curve: Curves.easeInOutCubic,
            tween: Tween(end: (current + 1) / 5),
            builder: (_, v, _) => ColoredBox(
              color: _customerNavigationDivider,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: v,
                  child: const SizedBox(
                    height: 2,
                    child: ColoredBox(color: _bulkaYellow),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _GiftLine extends StatelessWidget {
  const _GiftLine(
    this.label,
    this.onTap, {
    this.placeholder = false,
    this.icon = Icons.keyboard_arrow_down_rounded,
  });
  final String label;
  final VoidCallback onTap;
  final bool placeholder;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _giftRule)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: _giftBody.copyWith(
                  color: placeholder ? _giftHint : _giftInk,
                ),
              ),
            ),
            Icon(icon, size: 19, color: _giftInk),
          ],
        ),
      ),
    ),
  );
}

InputDecoration _giftUnderline(String label, {Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      labelStyle: _giftBody.copyWith(color: _giftHint),
      floatingLabelStyle: _giftBody.copyWith(color: _giftHint),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      fillColor: Colors.transparent,
      filled: false,
      counterText: '',
      suffixIcon: suffix,
      border: const UnderlineInputBorder(),
      enabledBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: _giftRule),
      ),
      focusedBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: _giftInk, width: 1.35),
      ),
    );

Future<T?> _giftPanel<T>(
  BuildContext context,
  Widget content, {
  bool rounded = false,
}) => showModalBottomSheet<T>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  sheetAnimationStyle: BulkaMotion.sheetStyle(context),
  backgroundColor: _giftSurface,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(rounded ? 24 : 0)),
  ),
  clipBehavior: Clip.antiAlias,
  showDragHandle: false,
  builder: (_) =>
      SafeArea(top: false, child: SingleChildScrollView(child: content)),
);

class _CheckoutConfetti extends StatelessWidget {
  const _CheckoutConfetti();
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 3400),
      builder: (_, v, _) => v == 1
          ? const SizedBox.shrink()
          : CustomPaint(painter: _GiftRibbonPainter(v)),
    ),
  );
}

class _GiftRibbonPainter extends CustomPainter {
  const _GiftRibbonPainter(this.progress);
  final double progress;
  static const palette = [
    0xffffbc16,
    0xffdc2b65,
    0xff8756f8,
    0xff32cbb5,
    0xfff06721,
    0xff3884fc,
    0xffdb3452,
  ];
  @override
  void paint(Canvas c, Size s) {
    final rand = Random(17);
    final paint = Paint();
    c.clipRect(Offset.zero & s);
    for (var i = 0; i < 82; i++) {
      final angle = rand.nextDouble() * pi * 2;
      final t = (progress - rand.nextDouble() * .14) * 1.24;
      final dx = (rand.nextDouble() - .5) * s.width * 1.23;
      final speed = .82 + rand.nextDouble() * .8;
      final lift = rand.nextDouble() * s.height * .42;
      final w = rand.nextDouble() * 6 + 4;
      if (t < 0) continue;
      final x =
          s.width * .5 + dx * (1 - exp(-7 * t)) + sin(t * 14 + angle) * 26 * t;
      final y =
          s.height * .24 -
          lift * (1 - exp(-10 * t)) +
          speed * s.height * t * t * 1.48;
      paint.color = Color(
        palette[i % palette.length],
      ).withValues(alpha: (1 - t).clamp(0.0, .16) / .16);
      c.save();
      c.translate(x, y);
      c.rotate(angle + t * 11);
      c.scale(.14 + cos(angle + t * 18).abs(), 1);
      if (i % 7 == 0) {
        final p = Path()
          ..moveTo(0, -16)
          ..cubicTo(13, -8, -14, -5, 0, 1)
          ..cubicTo(13, 6, -13, 8, 0, 16);
        c.drawPath(
          p,
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6,
        );
      } else {
        c.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: w,
            height: w * (i % 3 == 0 ? 2.5 : 1.2),
          ),
          paint..style = PaintingStyle.fill,
        );
      }
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_GiftRibbonPainter old) => progress != old.progress;
}
