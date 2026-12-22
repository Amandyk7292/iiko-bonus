import 'home_banner_rail.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';

class SushiBanner extends StatefulWidget {
  const SushiBanner({super.key, required this.url, required this.fallback, this.carousel = false});
  final bool carousel;
  final String url;
  final Widget fallback;
  @override
  State<SushiBanner> createState() => _SushiBannerState();
}

class _SushiBannerState extends State<SushiBanner>
    with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 123200),
  );
  static const curve = Cubic(.38, 0, .22, 1);
  static const plate = AssetImage('assets/order/sushi05-plate.png');
  static const logo = AssetImage('assets/brand/kamaji-logo.png');
  ScrollPosition? scroll;
  bool pending = false;
  bool ready = false, enabled = false;
  String? language;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next != scroll) {
      scroll?.removeListener(sync);
      scroll = next;
      scroll?.addListener(sync);
    }
    enabled =
        TickerMode.of(context) &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !MediaQuery.disableAnimationsOf(context);
    sync();
  }

  void sync() {
    if (!enabled || !ready) {
      clock.stop();
      return;
    }
    if (pending) return;
    pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      pending = false;
      if (!mounted || !enabled || !ready) return;
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y + box.size.height <= 0 || y >= MediaQuery.sizeOf(context).height) {
        clock.stop();
      } else if (!clock.isAnimating) {
        clock.repeat();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> load(String lang) async {
    bool failed = false;
    await Future.wait([
      for (final image in [
        plate,
        logo,
        AssetImage('assets/order/sushi05-$lang.png'),
      ])
        precacheImage(image, context, onError: (_, __) => failed = true),
    ]);
    if (!mounted || language != lang || failed) return;
    setState(() => ready = true);
    sync();
  }

  @override
  void dispose() {
    scroll?.removeListener(sync);
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = Uri.tryParse(widget.url)?.path;
    final lang =
        file ==
            '/storage/v1/object/public/stories/promo/sushi01-20261215-kz.jpg'
        ? 'kz'
        : file ==
              '/storage/v1/object/public/stories/promo/sushi01-20261215-ru.jpg'
        ? 'ru'
        : null;
    if (MediaQuery.disableAnimationsOf(context)) {
      language = null;
      ready = false;
      return widget.fallback;
    }
    if (language != lang) {
      language = lang;
      ready = false;
      clock.stop();
      if (lang != null && !MediaQuery.disableAnimationsOf(context)) load(lang);
    }
    if (lang == null || !ready || MediaQuery.disableAnimationsOf(context))
      return widget.fallback;
    return RepaintBoundary(
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(
          width: 720,
          height: 270,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/order/sushi05-$lang.png',
                  fit: BoxFit.fill,
                ),
              ),
              Positioned(
                right: -288 * (context.dependOnInheritedWidgetOfExactType<BannerDepth>()?.offset ?? 0),
                top: 0,
                width: 288,
                height: 270,
                child: AnimatedBuilder(
                  animation: clock,

                  builder: (_, child) {
                    final phase = clock.value * (widget.carousel ? 44 : 22);
                    final t = phase % 1;
                    final showLogo = phase.floor().isOdd;
                    double ease(double x) => curve.transform(x.clamp(0.0, 1.0));
                    final angle = 1 - ease(t / .23) + ease((t - .86) / .14);
                    return Opacity(
                      opacity: (1 - angle).clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 1 - .16 * angle,
                        child: Transform.rotate(
                          angle: angle * 12 * math.pi / 180,
                          child: showLogo
                              ? const Padding(
                                  padding: EdgeInsets.all(25),
                                  child: Image(
                                    image: logo,
                                    fit: BoxFit.contain,
                                  ),
                                )
                              : const Image(image: plate, fit: BoxFit.contain),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                left: 43.2,
                top: 35.65,
                width: lang == 'kz' ? 290.6 : 193.5,
                height: 39.5,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: AnimatedBuilder(
                    animation: clock,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(-1, -1),
                          end: Alignment(1, 1),
                          colors: [
                            Colors.transparent,
                            Color(0x99ffffff),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    builder: (_, child) {
                      final t = clock.value * 28 % 1;
                      if (t >= .44) return const SizedBox.shrink();
                      return FractionalTranslation(
                        translation: Offset(
                          2.64 * curve.transform(t / .44) - 1.32,
                          0,
                        ),
                        child: Transform.scale(scaleX: .32, child: child),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
