import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';

class HomeBannerRail extends StatefulWidget {
  const HomeBannerRail({
    super.key,
    required this.items,
    this.urls = const [],
    this.seconds = 5,
    this.effect = 9,
  });
  final List<Widget> items;
  final List<String> urls;
  final int effect, seconds;
  @override
  State<HomeBannerRail> createState() => _HomeBannerRailState();
}

class _HomeBannerRailState extends State<HomeBannerRail>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion;
  @override
  void initState() {
    super.initState();
    motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  void warmNext() {
    if (widget.urls.length < 2) return;
    final url = widget.urls[(index + 1) % widget.urls.length];
    if (url.startsWith('http')) {
      unawaited(precacheImage(NetworkImage(url), context, onError: (_, _) {}));
    }
  }

  Timer? timer;
  int index = 0, direction = 1;
  bool reduced = false, visible = false, dragging = false;
  double dx = 0;
  int get next => (index + direction) % widget.items.length;

  void schedule() {
    timer?.cancel();
    if (visible && !reduced && widget.items.length > 1) {
      warmNext();
      timer = Timer.periodic(
        Duration(seconds: widget.seconds),
        (_) => advance(1),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.of(context);
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (visible != active || reduced != disabled) {
      visible = active;
      reduced = disabled;
      schedule();
    }
  }

  void advance(int step) {
    if (motion.isAnimating || dragging || widget.items.length < 2) return;
    direction = step;
    if (reduced) {
      setState(() => index = next);
      return;
    }
    setState(() {});
    motion.forward(from: 0).then((_) {
      if (!mounted) return;
      setState(() {
        index = next;
        motion.reset();
        warmNext();
      });
    });
  }

  void finishDrag(int step) {
    if (!dragging) return;
    dragging = false;
    if (step != 0) advance(step);
    schedule();
  }

  @override
  void dispose() {
    timer?.cancel();
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.length == 1) return widget.items.first;
    return GestureDetector(
      onHorizontalDragStart: (_) {
        dx = 0;
        dragging = true;
        timer?.cancel();
      },
      onHorizontalDragUpdate: (e) => dx += e.delta.dx,
      onHorizontalDragCancel: () => finishDrag(0),
      onHorizontalDragEnd: (e) {
        final velocity = e.primaryVelocity ?? 0;
        final distance = velocity.abs() > 200 ? velocity : dx;
        finishDrag(
          distance.abs() < 25
              ? 0
              : distance < 0
              ? 1
              : -1,
        );
      },
      child: AnimatedBuilder(
        animation: motion,
        builder: (context, _) {
          final t = const Cubic(.32, .04, .17, 1).transform(motion.value);
          Widget layer(int n, bool incoming) {
            final f = incoming ? 1 - t : t;
            final x = (incoming ? 1.0 : -1.0) * direction * f;
            Widget child = RepaintBoundary(child: widget.items[n]);
            Widget move(double a, double b) =>
                FractionalTranslation(translation: Offset(a, b), child: child);
            if (motion.isAnimating) {
              switch (widget.effect) {
                case 1:
                  child = move(x, 0);
                  break;
                case 2:
                  if (incoming) child = Opacity(opacity: t, child: child);
                  break;
                case 3:
                  child = Transform.scale(
                    scale: 1 + f * (incoming ? -.22 : .18),
                    child: child,
                  );
                  if (incoming) child = Opacity(opacity: t, child: child);
                  break;
                case 4:
                  if (incoming) {
                    child = ClipPath(
                      clipper: _BannerMask(t, false, direction),
                      child: child,
                    );
                  }
                  break;
                case 5:
                  child = move(0, x);
                  break;
                case 6:
                  child = Transform(
                    alignment: x > 0
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .001)
                      ..rotateY(x * math.pi / 2),
                    child: child,
                  );
                  child = move(x, 0);
                  break;
                case 7:
                  if (incoming) {
                    child = ClipPath(
                      clipper: _BannerMask(t, true, direction),
                      child: child,
                    );
                  }
                  break;
                case 8:
                  if (incoming) {
                    child = Transform.rotate(angle: .244 * x, child: child);
                    child = move(x * 1.15, 0);
                  } else {
                    child = Transform.scale(scale: 1 - .11 * t, child: child);
                  }
                  break;
                case 10:
                  if (incoming) {
                    child = Opacity(
                      opacity: t,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: 12 * f,
                          sigmaY: 12 * f,
                        ),
                        child: Transform.scale(
                          scale: 1 + .09 * f,
                          child: child,
                        ),
                      ),
                    );
                  }
                  break;
                default:
                  child = move(incoming ? x : x * .4, 0);
              }
            }
            return BannerDepth(
              key: ValueKey(n),
              offset: incoming && widget.effect == 9 ? x * .65 : 0,
              child: child,
            );
          }

          return IgnorePointer(
            ignoring: motion.isAnimating,
            child: Stack(
              fit: StackFit.expand,
              children: [
                layer(index, false),
                if (motion.isAnimating) layer(next, true),
              ],
            ),
          );
        },
      ),
    );
  }
}

class BannerDepth extends InheritedWidget {
  const BannerDepth({super.key, required this.offset, required super.child});
  final double offset;
  @override
  bool updateShouldNotify(BannerDepth oldWidget) => oldWidget.offset != offset;
}

class _BannerMask extends CustomClipper<Path> {
  const _BannerMask(this.progress, this.circle, this.direction);
  final double progress;
  final bool circle;
  final int direction;
  @override
  Path getClip(Size size) {
    if (circle) {
      return Path()..addOval(
        Rect.fromCircle(
          center: Offset(size.width * .76, size.height * .5),
          radius: size.width * progress * 1.1,
        ),
      );
    }
    return Path()..addRect(
      Rect.fromLTWH(
        direction == 1 ? 0 : size.width * (1 - progress),
        0,
        size.width * progress,
        size.height,
      ),
    );
  }

  @override
  bool shouldReclip(_BannerMask old) => true;
}
