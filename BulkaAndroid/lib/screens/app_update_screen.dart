part of '../main.dart';

class RequiredAppUpdateScreen extends StatelessWidget {
  const RequiredAppUpdateScreen({
    required this.requirement,
    required this.onUpdate,
    super.key,
  });

  final RequiredAppUpdate requirement;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xff522509);
    const cream = Color(0xfffffdf7);
    final media = MediaQuery.of(context);
    final store = Theme.of(context).platform == TargetPlatform.iOS
        ? 'App Store'
        : 'Google Play';
    final width = media.size.width.clamp(0.0, 440.0);
    final hero = (media.size.height * .44)
        .clamp(180.0, width * 1.1 + 180)
        .toDouble();
    final size = (hero * .43).clamp(86.0, width * .4 + 86).toDouble();
    return Scaffold(
      key: const ValueKey('required-app-update-screen'),
      backgroundColor: const Color(0xffffbc0b),
      body: Stack(
        children: [
          const Positioned.fill(
            child: ExcludeSemantics(
              child: Opacity(
                opacity: .22,
                child: Image(
                  image: AssetImage(
                    'assets/brand/launch-brandbook-pattern.webp',
                  ),
                  repeat: ImageRepeat.repeat,
                  width: 300,
                  fit: BoxFit.none,
                ),
              ),
            ),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: media.disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 1250),
            builder: (context, value, child) {
              final enter = Curves.easeOutCubic.transform(
                (value / .84).clamp(0.0, 1.0),
              );
              final panel = Curves.easeOutCubic.transform(
                ((value - .07) / .68).clamp(0.0, 1.0),
              );
              final badge = Curves.easeOutBack.transform(
                ((value - .3) / .68).clamp(0.0, 1.0),
              );
              return Column(
                children: [
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Semantics(
                            label: 'app_update_illustration_semantics'.tr,
                            image: true,
                            child: SizedBox(
                              height: hero,
                              child: Center(
                                child: Transform.translate(
                                  offset: Offset(
                                    0,
                                    media.padding.top * .5 -
                                        (1 - enter) * size * .55,
                                  ),
                                  child: Transform.rotate(
                                    angle: -.21 * (1 - enter),
                                    child: Opacity(
                                      opacity: .15 + .85 * enter,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        clipBehavior: Clip.none,
                                        children: [
                                          for (final factor in [1.52, 1.96])
                                            Transform.scale(
                                              scale:
                                                  .65 +
                                                  .35 *
                                                      Curves.easeOut.transform(
                                                        value,
                                                      ),
                                              child: Container(
                                                width: size * factor,
                                                height: size * factor,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: factor < 1.6
                                                              ? .48
                                                              : .24,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          SizedBox.square(
                                            dimension: size,
                                            child: Stack(
                                              clipBehavior: Clip.none,
                                              children: [
                                                Positioned.fill(
                                                  child: DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0xfffff9e8,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            size * .25,
                                                          ),
                                                      boxShadow: const [
                                                        BoxShadow(
                                                          color: Color(
                                                            0x23673200,
                                                          ),
                                                          blurRadius: 26,
                                                          offset: Offset(0, 12),
                                                        ),
                                                      ],
                                                    ),
                                                    child: Padding(
                                                      padding: EdgeInsets.all(
                                                        size * .13,
                                                      ),
                                                      child: Image.asset(
                                                        'assets/brand/launch-brandbook-logo.webp',
                                                        excludeFromSemantics:
                                                            true,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  right: -size * .05,
                                                  bottom: -size * .05,
                                                  child: Transform.translate(
                                                    offset: Offset(
                                                      0,
                                                      (1 - badge) * size * .2,
                                                    ),
                                                    child: Opacity(
                                                      opacity: badge.clamp(
                                                        0.0,
                                                        1.0,
                                                      ),
                                                      child: Container(
                                                        width: size * .36,
                                                        height: size * .36,
                                                        decoration:
                                                            BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              color: ink,
                                                              border:
                                                                  Border.all(
                                                                    color:
                                                                        cream,
                                                                    width: 4,
                                                                  ),
                                                            ),
                                                        child: Icon(
                                                          Icons
                                                              .arrow_upward_rounded,
                                                          color: const Color(
                                                            0xffffde80,
                                                          ),
                                                          size: size * .21,
                                                        ),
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
                              ),
                            ),
                          ),
                        ),
                        SliverLayoutBuilder(
                          builder: (context, constraints) => SliverToBoxAdapter(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: max(
                                  0.0,
                                  constraints.viewportMainAxisExtent - hero,
                                ),
                              ),
                              child: Transform.translate(
                                offset: Offset(0, 26 * (1 - panel)),
                                child: DecoratedBox(
                                  decoration: const BoxDecoration(
                                    color: cream,
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(38),
                                    ),
                                  ),
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 460,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          28,
                                          38,
                                          28,
                                          36,
                                        ),
                                        child: Opacity(
                                          opacity: .2 + .8 * panel,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Semantics(
                                                header: true,
                                                child: Text(
                                                  'app_update_title'.tr,
                                                  style: TextStyle(
                                                    fontFamily: _headingFont,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: width * .076,
                                                    height: 1.12,
                                                    letterSpacing: -1,
                                                    color: ink,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Text(
                                                'app_update_body'.tr,
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  height: 1.52,
                                                  color: Color(0xff72513b),
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 8,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xffffefca,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(24),
                                                ),
                                                child: Text(
                                                  'app_update_version'.trArgs({
                                                    'version': requirement
                                                        .targetVersion,
                                                  }),
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.bold,
                                                    color: ink,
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
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ColoredBox(
                    color: cream,
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.fromLTRB(22, 12, 22, 20),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 410),
                          child: FilledButton(
                            key: const ValueKey('required-app-update-button'),
                            onPressed: onUpdate,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xffffc534),
                              foregroundColor: ink,
                              minimumSize: const Size(double.infinity, 58),
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                            ),
                            child: Text(
                              'app_update_button'.trArgs({'store': store}),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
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
          ),
        ],
      ),
    );
  }
}
