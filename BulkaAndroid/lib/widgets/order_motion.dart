import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

part 'beret_pickup.dart';

class OrderMotionPair extends StatefulWidget {
  const OrderMotionPair({super.key, required this.child});
  final Widget child;

  @override
  State<OrderMotionPair> createState() => _OrderMotionPairState();
}

class _OrderMotionPairState extends State<OrderMotionPair>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );
  _Art? _art;
  bool _requested = false;
  bool _failed = false;
  bool _reduced = false;
  bool _visible = false;
  bool _foreground = true;
  ScrollPosition? _scroll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground =
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _visible =
        TickerMode.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scroll) {
      _scroll?.removeListener(_onOffset);
      _scroll = position;
      _scroll?.addListener(_onOffset);
    }
    if (!_visible || _reduced) _clock.stop();
    _onOffset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    _sync();
  }

  // Check geometry once per frame, even during a drag or inertial scroll.
  bool _pending = false;
  void _onOffset() {
    if (_pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      _sync();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _sync() {
    if (!mounted) return;
    if (!_foreground || !_visible || _reduced || _failed) {
      _clock.stop();
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final y = box.localToGlobal(Offset.zero).dy;
    if (y + box.size.height <= 0 || y >= MediaQuery.sizeOf(context).height) {
      _clock.stop();
      return;
    }
    if (!_requested) {
      _requested = true;
      _load();
    } else if (_art != null && !_clock.isAnimating) {
      _clock.repeat();
    }
  }

  Future<void> _load() async {
    try {
      final art = await _Art.load();
      if (!mounted) {
        art.image.dispose();
        return;
      }
      setState(() => _art = art);
    } catch (error) {
      debugPrint("Order illustration decode failed: $error");
      if (mounted) setState(() => _failed = true);
      return;
    }
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll?.removeListener(_onOffset);
    _clock.dispose();
    _art?.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _MotionScope(
    art: _art,
    clock: _clock,
    useFallback: _reduced || _failed,
    child: widget.child,
  );
}

class _MotionScope extends InheritedWidget {
  const _MotionScope({
    required this.art,
    required this.clock,
    required this.useFallback,
    required super.child,
  });
  final _Art? art;
  final Animation<double> clock;
  final bool useFallback;

  @override
  bool updateShouldNotify(_MotionScope oldWidget) =>
      art != oldWidget.art || useFallback != oldWidget.useFallback;
}

class OrderFigure extends StatelessWidget {
  const OrderFigure({super.key, required this.pickup, required this.fallback});
  final bool pickup;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_MotionScope>();
    if (scope == null || scope.useFallback) return fallback;
    if (pickup) return BeretPickup(clock: scope.clock);
    final art = scope.art;
    return AnimatedOpacity(
      opacity: art == null ? 0 : 1,
      duration: const Duration(milliseconds: 150),
      child: art == null
          ? const SizedBox.expand()
          : RepaintBoundary(
              child: CustomPaint(
                painter: _FigurePainter(
                  art.image,
                  pickup ? art.pickup : art.delivery,
                  scope.clock,
                ),
                willChange: true,
                child: const SizedBox.expand(),
              ),
            ),
    );
  }
}

typedef _Frame = ({Float32List transforms, Int32List colors});
typedef _Cycle = ({Float32List rects, List<_Frame> frames});

class _Art {
  _Art(this.pickup, this.delivery, this.image);
  final _Cycle pickup;
  final _Cycle delivery;
  final ui.Image image;

  static Future<_Art> load() async {
    // Two little-endian pose tracks, then one transparent WebP atlas.
    // All frame buffers are views, so painting never has to unpack a pose.
    final data = await rootBundle.load('assets/order/forward02.bin');
    var offset = 0;
    _Cycle readCycle() {
      final frames = data.getUint32(offset, Endian.little);
      final parts = data.getUint32(offset + 4, Endian.little);
      offset += 8;
      Float32List coords() {
        final start = offset;
        offset += parts * 16;
        return Float32List.sublistView(data, start, offset);
      }

      final rects = coords();
      final poses = List.generate(frames, (_) {
        final transforms = coords();
        final start = offset;
        offset += parts * 4;
        return (
          transforms: transforms,
          colors: Int32List.sublistView(data, start, offset),
        );
      }, growable: false);
      return (rects: rects, frames: poses);
    }

    final pickup = readCycle();
    final delivery = readCycle();
    // Browser decoders may read the entire backing buffer, including the pose header.
    final codec = await ui.instantiateImageCodec(
      Uint8List.fromList(Uint8List.sublistView(data, offset)),
    );
    try {
      return _Art(pickup, delivery, (await codec.getNextFrame()).image);
    } finally {
      codec.dispose();
    }
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter(this.image, this.cycle, this.clock) : super(repaint: clock);
  final ui.Image image;
  final _Cycle cycle;
  final Animation<double> clock;
  final _paint = Paint()..filterQuality = FilterQuality.low;

  @override
  void paint(Canvas canvas, Size size) {
    final frames = cycle.frames;
    final frame = frames[(clock.value * frames.length).floor() % frames.length];
    canvas.save();
    canvas.scale(size.width / 820, size.height / 820);
    canvas.drawRawAtlas(
      image,
      frame.transforms,
      cycle.rects,
      frame.colors,
      BlendMode.modulate,
      null,
      _paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FigurePainter oldDelegate) =>
      cycle != oldDelegate.cycle ||
      image != oldDelegate.image ||
      clock != oldDelegate.clock;
}
