part of '../main.dart';

class WelcomeAward extends StatefulWidget {
  const WelcomeAward({super.key, required this.balance});
  final double balance;
  @override
  State<WelcomeAward> createState() => _WelcomeAwardState();
}

class _WelcomeAwardState extends State<WelcomeAward> {
  bool details = false;
  @override
  Widget build(BuildContext context) {
    final kk = AppLang.current == 'kk';
    String tr(String ru, String kz) => kk ? kz : ru;
    const brown = Color(0xff3e1d0e);
    final reduced = BulkaMotion.reduced(context);
    final total = widget.balance.round();
    final label = tr('Мои бонусы', 'Менің бонустарым');
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xffffb818), Color(0xffffda67), Color(0xfffff2cb)],
          ),
        ),
        child: SafeArea(
          child: DefaultTextStyle(
            style: Theme.of(
              context,
            ).textTheme.bodyMedium!.copyWith(color: brown, fontSize: 15),
            textAlign: TextAlign.center,
            child: TweenAnimationBuilder<double>(
              duration: Duration(milliseconds: reduced ? 0 : 2100),
              tween: Tween(begin: 0.0, end: 1.0),
              builder: (context, t, _) {
                final award = (3000 * ((t - .28) / .72).clamp(0, 1)).round();
                String amount(int n) => '${formatUiInteger(context, n)} Б';
                return LayoutBuilder(
                  builder: (context, c) {
                    final size = min(262.0, max(158.0, c.maxHeight * .365));
                    return Stack(
                      children: [
                        const SizedBox.expand(),
                        Positioned.fill(
                          child: SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: c.maxHeight,
                              ),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(18),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text(
                                          'Bulka',
                                          style: TextStyle(
                                            fontSize: 27,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -1,
                                          ),
                                        ),
                                        Flexible(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(26),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 13,
                                              vertical: 9,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const _WelcomeCoin(),
                                                const SizedBox(width: 7),
                                                Flexible(
                                                  child: Text(
                                                    amount(
                                                      total - 3000 + award,
                                                    ),
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!details)
                                    SizedBox(
                                      height: size,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          const Positioned.fill(
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: RadialGradient(
                                                  colors: [
                                                    Color(0xfffff6cb),
                                                    Color(0x00fff6cb),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          Transform.scale(
                                            scale: Curves.easeOutBack.transform(
                                              min(1.0, t * 3),
                                            ),
                                            child: SizedBox.square(
                                              dimension: size,
                                              child: Transform.translate(
                                                offset: Offset(
                                                  0,
                                                  -size *
                                                      .055 *
                                                      pow(
                                                        max(
                                                          0.0,
                                                          sin(4 * pi * t),
                                                        ),
                                                        2,
                                                      ),
                                                ),
                                                child: Transform.rotate(
                                                  angle: .07 * sin(4 * pi * t),
                                                  child: _DancingBaker(
                                                    reduced ? 0 : 4 * pi * t,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 90,
                                      color: brown,
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      children: [
                                        Text(
                                          details
                                              ? label
                                              : tr(
                                                  'Добро пожаловать!',
                                                  'Қош келдіңіз!',
                                                ),
                                          style: const TextStyle(
                                            fontSize: 25,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -.8,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            details
                                                ? amount(total)
                                                : '+${amount(award)}',
                                            style: const TextStyle(
                                              fontSize: 54,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: -2,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          details
                                              ? tr(
                                                  'Начислено за регистрацию  +3 000 Б',
                                                  'Тіркелгеніңіз үшін  +3 000 Б',
                                                )
                                              : tr(
                                                  'Бонусы за первую регистрацию',
                                                  'Алғашқы тіркелгеніңіз үшін бонус',
                                                ),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          tr(
                                            'Бонусами можно оплатить\nдо 30% стоимости товаров.',
                                            'Тауар құнының 30%-ына дейін\nбонустармен төлей аласыз.',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(18),
                                    child: Column(
                                      children: [
                                        const Text(
                                          '1 бонус = 1 ₸',
                                          style: TextStyle(fontSize: 13),
                                        ),
                                        const SizedBox(height: 14),
                                        SizedBox(
                                          width: double.infinity,
                                          child: FilledButton(
                                            onPressed: () {
                                              if (details) {
                                                Navigator.pop(context);
                                              } else {
                                                setState(() => details = true);
                                              }
                                            },
                                            style: FilledButton.styleFrom(
                                              backgroundColor: brown,
                                              foregroundColor: Colors.white,
                                              minimumSize: const Size(0, 56),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(19),
                                              ),
                                            ),
                                            child: Text(
                                              details
                                                  ? tr(
                                                      'Продолжить',
                                                      'Жалғастыру',
                                                    )
                                                  : '$label   →',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 17,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (!details && !reduced)
                          for (int j = 0; j < 8; j++)
                            _flight(j, t, c.maxWidth, size),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _flight(int j, double t, double width, double size) {
    final u = (t - .04 - j * .073) / .44;
    if (u <= 0 || u >= 1) return const SizedBox.shrink();
    final x = width * (.13 + .74 * ((j * 3) % 8) / 7);
    return Positioned(
      left: x + (width - 108 - x) * u,
      top: 25 + (size * .72 + 55) * (1 - u) - sin(pi * u) * 88,
      child: IgnorePointer(
        child: Transform.scale(
          scale: 1.65 * sin(pi * u),
          child: const _WelcomeCoin(),
        ),
      ),
    );
  }
}

class _WelcomeCoin extends StatelessWidget {
  const _WelcomeCoin();
  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xffed9900), width: 1.5),
      gradient: const LinearGradient(
        colors: [Color(0xffffef9f), Color(0xffffb800)],
      ),
    ),
    child: const FittedBox(
      child: Text(
        'Б',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 13,
          color: Color(0xff914600),
        ),
      ),
    ),
  );
}
