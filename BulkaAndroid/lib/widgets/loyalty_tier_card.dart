part of '../main.dart';

class LoyaltyTierCard extends StatelessWidget {
  const LoyaltyTierCard({
    this.tier,
    this.cashbackPercent = 0,
    this.bonusBalance = 0,
    this.personalAccountBalance = 0,
    this.loadingAnimation,
    this.balanceUnavailable = false,
    this.onPersonalAccountTap,
    this.onLearnMoreTap,
    super.key,
  });

  final Tier? tier;
  final int cashbackPercent;
  final double? bonusBalance;
  final double? personalAccountBalance;
  final Animation<double>? loadingAnimation;
  final bool balanceUnavailable;
  final VoidCallback? onPersonalAccountTap;
  final VoidCallback? onLearnMoreTap;

  String _amount(num value) {
    final normalized = value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    return normalized.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ' ',
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = tier;
    final name = current?.localizedName ?? 'tier_base'.tr;
    final percent = current?.percent ?? cashbackPercent;
    final code = current?.code ?? switch (cashbackPercent) {
      3 => 'bronze', 4 => 'silver', 5 => 'gold',
      _ => bonusBalance == null ? SessionStore.walletPalette : null,
    };
    final metal = code == null && bonusBalance == null
        ? _WalletMetal.pending
        : _WalletMetal.forCode(code);
    const brown = Color(0xFF562811);
    const cream = Color(0xFFFFF5DC);
    const radius = BorderRadius.all(Radius.circular(24));
    final reduced = BulkaMotion.reduced(context);
    TextStyle style(
      double size, {
      Color color = brown,
      FontWeight weight = FontWeight.w700,
    }) => TextStyle(
      fontFamily: size >= 20 ? _headingFont : _descriptionFont,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: 1.25,
    );

    Widget layer(BoxDecoration decoration, Widget content) => Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: -25,
          child: DecoratedBox(decoration: decoration),
        ),
        content,
      ],
    );

    Widget enter(
      Widget child,
      int delay,
      int duration,
      double distance, {
      bool pop = false,
    }) {
      if (reduced) return child;
      return TweenAnimationBuilder<double>(
        duration: Duration(milliseconds: delay + duration),
        tween: Tween(begin: 0.0, end: 1.0),
        child: child,
        builder: (context, time, child) {
          final t = ((time * (duration + delay) - delay) / duration).clamp(
            0.0,
            1.0,
          );
          final progress =
              (delay == 0 ? Curves.easeOutCubic : Curves.easeOutBack).transform(
                t,
              );
          return Opacity(
            opacity: (t * 3).clamp(0.0, 1.0),
            child: pop
                ? Transform.rotate(
                    angle: -1.4 * (1 - progress),
                    child: Transform.scale(
                      scale: 0.2 + 0.8 * progress,
                      child: child,
                    ),
                  )
                : Transform.translate(
                    offset: Offset(0, distance * (1 - progress)),
                    child: Transform.rotate(
                      angle: delay == 0 ? -0.07 * (1 - progress) : 0,
                      child: child,
                    ),
                  ),
          );
        },
      );
    }

    final details = InkWell(
      key: const ValueKey('loyalty-learn-more'),
      onTap: onLearnMoreTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                'loyalty_learn_more'.tr,
                style: style(12, color: cream),
              ),
            ),
            const Icon(Icons.chevron_right, size: 17, color: cream),
          ],
        ),
      ),
    );
    final level = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CustomPaint(size: Size.square(17), painter: _TierCrown()),
        const SizedBox(width: 6),
        Flexible(
          child: bonusBalance == null
              ? _ProfilePlaceholder(
                  key: const ValueKey('profile-tier-loading'),
                  animation: loadingAnimation,
                  width: 124,
                  height: 14,
                  base: const Color(0x38FFF1CF),
                  highlight: const Color(0x95FFEBBB),
                )
              : Wrap(
                  spacing: 6,
                  children: [
                    Text(name, style: style(13, color: cream)),
                    Text(
                      'tier_cashback_rate'.trArgs({'rate': '$percent'}),
                      style: style(13, color: metal.highlight),
                    ),
                  ],
                ),
        ),
      ],
    );
    final amount = bonusBalance == null
        ? Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: _ProfilePlaceholder(
                key: const ValueKey('profile-bonus-loading'),
                animation: loadingAnimation,
                width: 135,
                height: 26,
                base: const Color(0x30A75A08),
                highlight: const Color(0x99FFF3D4),
              ),
            ),
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${_amount(bonusBalance!)} $_bonusUnit',
              style: style(30, color: metal.ink, weight: FontWeight.w800),
            ),
          );
    final rate = Text(
      'loyalty_bonus_rate'.tr,
      style: style(12, color: metal.ink, weight: FontWeight.w500),
    );
    return Semantics(
      container: true,
      child: ClipRRect(
        key: const ValueKey('loyalty-tier-card'),
        borderRadius: radius,
        child: LayoutBuilder(
          builder: (context, box) {
            final compact =
                box.maxWidth < 310 ||
                MediaQuery.textScalerOf(context).scale(13) > 15;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                enter(
                  layer(
                    BoxDecoration(color: metal.header, borderRadius: radius),
                    Material(
                      type: MaterialType.transparency,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          18,
                          compact ? 12 : 4,
                          14,
                          4,
                        ),
                        child: compact
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [level, details],
                              )
                            : Row(
                                children: [
                                  Expanded(child: level),
                                  const SizedBox(width: 5),
                                  details,
                                ],
                              ),
                      ),
                    ),
                  ),
                  0,
                  450,
                  45,
                ),
                enter(
                  layer(
                    BoxDecoration(
                      borderRadius: radius,
                      gradient: LinearGradient(
                        begin: const Alignment(-1, -0.55),
                        end: const Alignment(1, 0.55),
                        stops: const [0, 0.32, 0.60, 0.84, 1],
                        colors: metal.colors,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'loyalty_bonus_balance'.tr,
                                  style: style(14, color: metal.ink),
                                ),
                              ),
                              Image.asset(
                                'assets/brand/launch-brandbook-logo.webp',
                                width: 44,
                                height: 21,
                                fit: BoxFit.contain,
                                excludeFromSemantics: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          if (compact) ...[
                            amount,
                            rate,
                          ] else
                            Row(
                              children: [
                                Expanded(child: amount),
                                const SizedBox(width: 8),
                                rate,
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  200,
                  610,
                  85,
                ),
                enter(
                  Material(
                    color: const Color(0xFFFFFDF8),
                    shape: const RoundedRectangleBorder(
                      borderRadius: radius,
                      side: BorderSide(color: Color(0xFFECDCC4)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('loyalty-personal-account'),
                      onTap: onPersonalAccountTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: metal.tint,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 21,
                                color: brown,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'loyalty_personal_account'.tr,
                                    style: style(12, weight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 2),
                                  if (personalAccountBalance == null &&
                                      !balanceUnavailable)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: _ProfilePlaceholder(
                                        key: const ValueKey(
                                          'profile-balance-loading',
                                        ),
                                        animation: loadingAnimation,
                                        width: 96,
                                        height: 18,
                                      ),
                                    )
                                  else if (personalAccountBalance != null)
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '${_amount(personalAccountBalance!)} ₸',
                                        style: style(21),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            enter(
                              const CircleAvatar(
                                backgroundColor: Color(0xFFFFB300),
                                radius: 21,
                                child: Icon(Icons.add, color: brown, size: 24),
                              ),
                              730,
                              450,
                              0,
                              pop: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  410,
                  525,
                  46,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TierCrown extends CustomPainter {
  const _TierCrown([this.color = const Color(0xFFFFF5DC)]);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final crown = Path()
      ..moveTo(3, 6)
      ..lineTo(8, 11)
      ..lineTo(12, 3)
      ..lineTo(16, 11)
      ..lineTo(21, 6)
      ..lineTo(19, 18)
      ..lineTo(5, 18)
      ..close()
      ..moveTo(6, 21)
      ..lineTo(18, 21);
    canvas.drawPath(
      crown,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.7
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_TierCrown oldDelegate) => color != oldDelegate.color;
}

enum _WalletMetal {
  bronze(
    Color(0xFF502516),
    Color(0xFFFFC595),
    Color(0xFFFFE6CE),
    Color(0xFF401C0B),
    [
      Color(0xFFE69B60),
      Color(0xFFFFD1A4),
      Color(0xFFE8A36F),
      Color(0xFFD98B52),
      Color(0xFFF2B27A),
    ],
  ),
  pending(
    Color(0xff847569), Color(0xfffff8ee), Color(0xffefe8df), Color(0xff4d4036),
    [Color(0xffeee6db),Color(0xfff7f1e8),Color(0xffeee6db),Color(0xffe8dfd3),Color(0xffefe6da)],
  ),
  silver(
    Color(0xFF34383F),
    Color(0xFFE1EBF9),
    Color(0xFFE8EDF3),
    Color(0xFF262C36),
    [
      Color(0xFFC3CEDB),
      Color(0xFFF2F6FC),
      Color(0xFFCCD6E1),
      Color(0xFFAFBDCF),
      Color(0xFFD6DFEA),
    ],
  ),
  gold(
    Color(0xFF562811),
    Color(0xFFFFCD49),
    Color(0xFFFFF1D1),
    Color(0xFF562811),
    [
      Color(0xFFFFCC46),
      Color(0xFFFFE38A),
      Color(0xFFFFC52C),
      Color(0xFFFFB300),
      Color(0xFFFFD057),
    ],
  );

  const _WalletMetal(
    this.header,
    this.highlight,
    this.tint,
    this.ink,
    this.colors,
  );
  final Color header, highlight, tint, ink;
  final List<Color> colors;

  // The highest active tier is stored as platinum, even though its wallet is gold.
  static _WalletMetal forCode(String? code) =>
      switch (code?.trim().toLowerCase()) {
        'bronze' => bronze,
        'silver' => silver,
        'platinum' || 'gold' => gold,
        _ => gold,
      };
}

/// One shared clock keeps the highlights in sync across the profile and wallet.
class _ProfilePlaceholder extends StatelessWidget {
  const _ProfilePlaceholder({
    required this.animation,
    required this.width,
    required this.height,
    this.radius = 8,
    this.base = const Color(0xFFEDE1D2),
    this.highlight = const Color(0xFFFFF8ED),
    super.key,
  });

  final Animation<double>? animation;
  final double width;
  final double height;
  final double radius;
  final Color base;
  final Color highlight;

  @override
  Widget build(BuildContext context) {
    final source = animation;
    Widget paint(double t) {
      final x = -2.1 + t * 4.2;
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment(x - 0.85, -0.32),
            end: Alignment(x + 0.85, 0.32),
            colors: [base, highlight, base],
          ),
        ),
      );
    }

    if (source == null || BulkaMotion.reduced(context)) return paint(0);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: source,
        builder: (_, _) => paint(source.value),
      ),
    );
  }
}
