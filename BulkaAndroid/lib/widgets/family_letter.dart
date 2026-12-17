part of '../main.dart';

const _letterInk = Color(0xff502712);
const _letterGold = Color(0xffffb300);
const _envelopeImage = AssetImage(
  'assets/brand/bulka_notification_envelope.webp',
);

Future<bool?> _openFamilyLetter(
  BuildContext context,
  Map<String, dynamic> invitation,
) {
  final reduced = BulkaMotion.reduced(context);
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x7528160a),
    transitionDuration: reduced
        ? Duration.zero
        : const Duration(milliseconds: 180),
    pageBuilder: (context, _, _) => BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: _FamilyLetter(invitation: invitation, reduced: reduced),
            ),
          ),
        ),
      ),
    ),
  );
}

double _letterPhase(double ms, double start, double span) =>
    ((ms - start) / span).clamp(0.0, 1.0).toDouble();

class _FamilyLetter extends StatelessWidget {
  const _FamilyLetter({required this.invitation, required this.reduced});
  final Map<String, dynamic> invitation;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1100.0 : 0.0, end: 1100.0),
      duration: Duration(milliseconds: reduced ? 0 : 1100),
      child: _LetterContents(invitation: invitation),
      builder: (context, ms, child) {
        final glide = Curves.easeInOut.transform(_letterPhase(ms, 318, 406));
        final grow = Curves.easeOutCubic.transform(_letterPhase(ms, 397, 450));
        final appear = Curves.easeOutCubic.transform(_letterPhase(ms, 0, 265));
        final open = _letterPhase(ms, 322, 110);
        final offset = 122 * (1 - glide) + 30 * (1 - appear);
        return Stack(
          key: const ValueKey('family-letter'),
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 86),
              child: IgnorePointer(
                ignoring: ms < 820,
                child: Transform.translate(
                  offset: Offset(0, offset),
                  child: Transform.scale(
                    alignment: Alignment.topCenter,
                    scale: .36 + .64 * grow,
                    child: Opacity(
                      opacity: _letterPhase(ms, 398, 153),
                      child: ClipRect(
                        clipper: _LetterReveal(grow),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: SizedBox(
                  height: 340,
                  child: CustomPaint(
                    foregroundPainter: _LetterSparkles(ms),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Transform.translate(
                        offset: Offset(0, 10 + offset),
                        child: Transform.rotate(
                          angle: -.16 * (1 - appear),
                          child: Transform.scale(
                            scale: appear * (1.44 - .44 * glide),
                            child: SizedBox.square(
                              dimension: 150,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Opacity(
                                    opacity: open,
                                    child: const Image(
                                      image: _envelopeImage,
                                      excludeFromSemantics: true,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  if (ms < 466)
                                    Opacity(
                                      opacity: 1 - _letterPhase(ms, 345, 121),
                                      child: CustomPaint(
                                        painter: _SealedEnvelope(ms),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LetterReveal extends CustomClipper<Rect> {
  const _LetterReveal(this.progress);
  final double progress;
  @override
  Rect getClip(Size size) =>
      Offset.zero & Size(size.width, size.height * progress);
  @override
  bool shouldReclip(_LetterReveal old) => progress != old.progress;
}

class _LetterContents extends StatelessWidget {
  const _LetterContents({required this.invitation});
  final Map<String, dynamic> invitation;
  static const _bold = TextStyle(
    fontWeight: FontWeight.w700,
    color: _letterInk,
  );
  Widget _detail(IconData icon, String title, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xfffff0cc),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Icon(icon, color: const Color(0xff803c10), size: 21),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: _bold.copyWith(fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              text,
              style: const TextStyle(
                color: Color(0xff755846),
                fontSize: 13,
                height: 1.48,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final limit = _asDouble(invitation['dailyLimit']);
    final role = _familyRole(_asString(invitation['relation']));
    final name = _asString(invitation['ownerName']);
    final pad = MediaQuery.sizeOf(context).width < 360 ? 14.0 : 22.0;
    Widget answer(bool accept) => TextButton(
      key: ValueKey(accept ? 'letter-accept' : 'letter-decline'),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
        minimumSize: const Size(0, 55),
        backgroundColor: accept ? _letterGold : const Color(0xfffffdf8),
        foregroundColor: _letterInk,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: accept
              ? BorderSide.none
              : const BorderSide(color: Color(0xffdfcbae)),
        ),
      ),
      onPressed: () => Navigator.of(context).pop(accept),
      child: Text(
        _familyText(accept ? 'accept' : 'decline'),
        textAlign: TextAlign.center,
        style: _bold.copyWith(fontSize: 16),
      ),
    );
    final stackButtons = MediaQuery.textScalerOf(context).scale(16) > 19;
    return Material(
      color: const Color(0xfffffaf1),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.only(bottom: 22, left: pad, right: pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 13),
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xfff5eddf),
                  minimumSize: const Size.square(46),
                ),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(
                  Icons.close_rounded,
                  color: _letterInk,
                  size: 21,
                ),
              ),
            ),
            const SizedBox(height: 28),
            Semantics(
              header: true,
              child: Text(
                _familyText('letterTitle'),
                textAlign: TextAlign.center,
                style: _bold.copyWith(
                  fontSize: 24,
                  letterSpacing: -.7,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(height: 9),
            Text.rich(
              TextSpan(
                text: _familyText('letterFrom'),
                children: [TextSpan(text: name, style: _bold)],
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _letterInk,
                fontSize: 16,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: const Color(0xffffedc4),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BulkaNavIcon(
                      kind: BulkaNavIconKind.family,
                      color: _letterInk,
                      size: 17,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        "${_familyText('letterRole')} · $role",
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _letterInk,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 19),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x086f4424),
                    blurRadius: 20,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _detail(
                    Icons.account_balance_wallet_outlined,
                    limit > 0
                        ? _familyText(
                            'letterLimit',
                          ).replaceAll('{amount}', formatGroupedNumber(limit))
                        : _familyText('payment'),
                    _familyText(limit > 0 ? 'letterPay' : 'letterNoPay'),
                  ),
                  const Divider(height: 31, color: Color(0xfff1e6d6)),
                  _detail(
                    Icons.loyalty_outlined,
                    _familyText('sharedBonus'),
                    _familyText('letterBonus'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (stackButtons) ...[
              answer(true),
              const SizedBox(height: 10),
              answer(false),
            ] else
              Row(
                children: [
                  Expanded(child: answer(false)),
                  const SizedBox(width: 10),
                  Expanded(child: answer(true)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SealedEnvelope extends CustomPainter {
  const _SealedEnvelope(this.ms);
  final double ms;
  @override
  void paint(Canvas canvas, Size size) {
    const body = Rect.fromLTWH(18, 57, 114, 78);
    final bounds = RRect.fromRectAndRadius(body, const Radius.circular(7));
    final paint = Paint();
    final cover = Curves.easeInOut.transform(_letterPhase(ms, 196, 248));
    final tip = 57 + 51 * cos(pi * cover);
    final lid = Path()
      ..moveTo(18, 57)
      ..lineTo(132, 57)
      ..lineTo(75, tip)
      ..close();
    canvas.drawShadow(
      Path()..addRRect(bounds),
      const Color(0x88572501),
      7,
      false,
    );
    canvas.drawRRect(bounds, paint..color = const Color(0xffdd8605));
    if (cover > .5) {
      canvas.drawPath(lid, paint..color = const Color(0xffffdb8e));
    }
    final paper = body
        .deflate(6)
        .shift(Offset(0, -22 * _letterPhase(ms, 324, 154)));
    canvas.drawRRect(
      RRect.fromRectAndRadius(paper, const Radius.circular(5)),
      paint..color = const Color(0xfffff1cf),
    );
    canvas.save();
    canvas.clipRRect(bounds);
    canvas.drawPath(
      Path()
        ..moveTo(18, 57)
        ..lineTo(75, 101)
        ..lineTo(132, 57)
        ..lineTo(132, 135)
        ..lineTo(18, 135)
        ..close(),
      paint..color = const Color(0xfff5a000),
    );
    paint.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xffffdd57), Color(0xfffca800)],
    ).createShader(body);
    canvas.drawPath(
      Path()
        ..moveTo(16, 135)
        ..lineTo(75, 85)
        ..lineTo(134, 135)
        ..close(),
      paint,
    );
    if (cover <= .5) canvas.drawPath(lid, paint);
    canvas.restore();
    paint.shader = null;
    if (ms < 251) {
      final seal = 1 - _letterPhase(ms, 156, 95);
      canvas.drawCircle(
        const Offset(75, 99),
        13 * seal,
        paint..color = const Color(0xff74330c),
      );
      canvas.drawCircle(
        const Offset(75, 99),
        10 * seal,
        paint..color = const Color(0xff9b5522),
      );
    }
  }

  @override
  bool shouldRepaint(_SealedEnvelope oldDelegate) => ms != oldDelegate.ms;
}

class _LetterSparkles extends CustomPainter {
  const _LetterSparkles(this.ms);
  final double ms;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.width / 2;
    final paint = Paint();
    if (ms > 225 && ms < 705) {
      final t = _letterPhase(ms, 225, 480);
      canvas.drawCircle(
        Offset(
          center,
          207 - 122 * Curves.easeInOut.transform(_letterPhase(ms, 318, 406)),
        ),
        50 + 111 * Curves.easeOutCubic.transform(t),
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = _letterGold.withValues(alpha: .6 * sin(t * pi)),
      );
    }
    paint.style = PaintingStyle.fill;
    if (ms > 332 && ms < 980) {
      for (var i = 0; i < 16; i++) {
        final t = _letterPhase(ms, 332 + (i % 4) * 28.0, 560);
        if (t == 0 || t == 1) continue;
        final v = 1 - (1 - t) * (1 - t);
        final a = i * 2.4;
        canvas.save();
        canvas.translate(
          center + cos(a) * (60 + 140 * v),
          170 + sin(a) * (52 + 130 * v) - 85 * v + 95 * t * t,
        );
        canvas.rotate(a + 4 * t);
        final color = const [
          _letterGold,
          Color(0xfffff0b1),
          Color(0xffe18419),
        ][i % 3];
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-2, -4, 4, 8),
            const Radius.circular(1.5),
          ),
          paint..color = color.withValues(alpha: sin(pi * t)),
        );
        canvas.restore();
      }
    }
    var i = 0;
    for (final (x, y, r) in const [
      (-80.0, 65.0, 12.0),
      (79.0, 48.0, 10.0),
      (95.0, 107.0, 6.0),
      (-96.0, 121.0, 5.0),
    ]) {
      final t = _letterPhase(ms, 730 + 22.0 * i++, 290);
      if (t == 0) continue;
      final v = Curves.easeOutCubic.transform(t);
      canvas.save();
      canvas.translate(center + x * (.7 + .3 * v), y + 8 * (1 - v));
      canvas.rotate(v - 1);
      canvas.scale(r * (v + .38 * sin(t * pi)));
      final path = Path()
        ..moveTo(0, -1)
        ..quadraticBezierTo(.12, -.12, 1, 0)
        ..quadraticBezierTo(.12, .12, 0, 1)
        ..quadraticBezierTo(-.12, .12, -1, 0)
        ..quadraticBezierTo(-.12, -.12, 0, -1)
        ..close();
      canvas.drawPath(path, paint..color = _letterGold);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LetterSparkles oldDelegate) => ms != oldDelegate.ms;
}
