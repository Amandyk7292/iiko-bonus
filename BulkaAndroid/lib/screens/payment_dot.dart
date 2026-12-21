part of '../main.dart';

Future<void> _showPaymentDot(
  BuildContext context,
  FortePaymentOutcome outcome,
  int? amount,
) async {
  final reduced = BulkaMotion.reduced(context);
  final route = PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration(milliseconds: reduced ? 0 : 240),
    pageBuilder: (_, animation, secondary) => PopScope(
      canPop: false,
      child: _PaymentDot(
        outcome: outcome,
        amount: amount,
        duration: Duration(milliseconds: reduced ? 950 : 2150),
      ),
    ),
    transitionsBuilder: (_, animation, secondary, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: .45, end: 1.0).animate(animation),
        child: child,
      ),
    ),
  );
  await Navigator.of(context).push(route);
}

class _PaymentDot extends StatefulWidget {
  const _PaymentDot({this.outcome, this.amount, this.duration});
  final FortePaymentOutcome? outcome;
  final int? amount;
  final Duration? duration;

  @override
  State<_PaymentDot> createState() => _PaymentDotState();
}

class _PaymentDotState extends State<_PaymentDot> {
  Timer? _dismiss;

  @override
  void initState() {
    super.initState();
    final duration = widget.duration;
    if (duration != null) {
      _dismiss = Timer(duration, () {
        final route = ModalRoute.of(context);
        if (route == null || !route.isActive) return;
        final nav = Navigator.of(context);
        if (route.isCurrent) {
          nav.pop();
        } else {
          nav.removeRoute(route);
        }
      });
    }
  }

  @override
  void dispose() {
    _dismiss?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outcome = widget.outcome;
    final amount = widget.amount;
    final kk = AppLang.current == 'kk';
    final paid = outcome == FortePaymentOutcome.paid;
    final closed = outcome == FortePaymentOutcome.closed;
    final checking = outcome == null;
    final reduced = BulkaMotion.reduced(context);
    final title = checking
        ? (kk ? 'Төлемді тексеріп жатырмыз' : 'Проверяем платёж')
        : paid
        ? (kk ? 'Төлем сәтті өтті' : 'Оплата прошла')
        : closed
        ? (kk ? 'Төлем тоқтатылды' : 'Платёж отменён')
        : (kk ? 'Төлем өтпеді' : 'Оплата не прошла');
    final hint = checking
        ? (kk ? 'Банктен жауап күтеміз' : 'Уточняем статус в банке…')
        : paid
        ? [
            if (amount != null) _cartMoney(amount),
            kk ? 'Тапсырысыңызға рақмет!' : 'Спасибо за заказ!',
          ].join(' · ')
        : closed
        ? (kk ? 'Тауарлар себетте қалды' : 'Товары остались в корзине')
        : (kk
              ? 'Басқа картаны таңдауға болады'
              : 'Вы можете выбрать другую карту');
    const ink = Color(0xff502610);
    return Scaffold(
      backgroundColor: const Color(0xfffffbf5),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final start = min(230.0, box.maxHeight * .34);
            return TweenAnimationBuilder<double>(
              duration: Duration(milliseconds: reduced ? 0 : 1340),
              tween: Tween(begin: 0.0, end: 1.0),
              builder: (context, value, child) {
                final t = Curves.easeInOut.transform(
                  min(1.0, value * 1340 / 1040),
                );
                double part(double a, double b) =>
                    ((t - a) / (b - a)).clamp(0.0, 1.0).toDouble();
                final shrink = part(0, .32),
                    rise = part(.32, .74),
                    settle = part(.74, 1);
                final width = min(292.0, box.maxWidth * .82);
                final text = Curves.easeOut.transform(
                  ((value * 1340 - 880) / 460).clamp(0.0, 1.0).toDouble(),
                );
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(),
                    Transform.translate(
                      offset: Offset(
                        0,
                        -54 + start * (1 - rise) - 19 * (rise - settle),
                      ),
                      child: Container(
                        width:
                            width -
                            (width - 54) * shrink +
                            6 * rise +
                            45 * settle,
                        height: 54 + 6 * rise + 45 * settle,
                        decoration: BoxDecoration(
                          color: paid
                              ? const Color(0xffffc83c)
                              : closed || checking
                              ? const Color(0xffffe7a5)
                              : const Color(0xffffdbbf),
                          borderRadius: BorderRadius.circular(60),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x179f5b16),
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Transform.scale(
                          scale: Curves.easeOut.transform(
                            ((value * 1340 - 760) / 380)
                                .clamp(0.0, 1.0)
                                .toDouble(),
                          ),
                          child: checking
                              ? const SizedBox.square(
                                  dimension: 32,
                                  child: BulkaLoading(color: ink),
                                )
                              : CustomPaint(
                                  size: const Size.square(55),
                                  painter: _DotMark(paid, closed),
                                ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: box.maxHeight * .5 + min(57.0, box.maxHeight * .08),
                      left: 16,
                      right: 16,
                      bottom: 0,
                      child: Opacity(
                        opacity: text,
                        child: Transform.translate(
                          offset: Offset(0, 15 * (1 - text)),
                          child: child,
                        ),
                      ),
                    ),
                  ],
                );
              },
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    const Text(
                      'BULKA',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6,
                        fontSize: 11,
                        color: Color(0xff866855),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: _headingFont,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xff796153),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DotMark extends CustomPainter {
  const _DotMark(this.paid, this.closed);
  final bool paid, closed;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final p = Path();
    if (paid) {
      p
        ..moveTo(4, 12)
        ..lineTo(9, 17)
        ..lineTo(20, 6);
    } else if (closed) {
      p
        ..moveTo(10, 5)
        ..lineTo(3, 12)
        ..lineTo(10, 19)
        ..moveTo(3, 12)
        ..lineTo(14, 12)
        ..quadraticBezierTo(21, 12, 21, 19);
    } else {
      p
        ..moveTo(6, 6)
        ..lineTo(18, 18)
        ..moveTo(18, 6)
        ..lineTo(6, 18);
    }
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xff502610),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DotMark old) => paid != old.paid || closed != old.closed;
}
