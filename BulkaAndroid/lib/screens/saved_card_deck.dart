part of '../main.dart';

// The primary card and the selected row follow opposite arcs. At the
// midpoint each keeps moving along its arc but takes on its new size.
class _SavedCardDeck extends StatefulWidget {
  const _SavedCardDeck({
    required this.primaryId,
    required this.primary,
    required this.otherHeading,
    required this.rows,
  });

  final String primaryId;
  final Widget primary;
  final Widget? otherHeading;
  final Map<String, Widget> rows;

  @override
  State<_SavedCardDeck> createState() => _SavedCardDeckState();
}

class _SavedCardDeckState extends State<_SavedCardDeck>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  );
  final _primaryKey = GlobalKey();
  final _slots = <GlobalKey>[];
  late List<String> _order;
  int _target = -1;
  double _distance = 0;
  Widget? _previousPrimary;
  Widget? _previousRow;
  bool _opening = true;

  @override
  void initState() {
    super.initState();
    _order = widget.rows.keys.toList();
    _motion.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _previousPrimary = null;
        _previousRow = null;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BulkaMotion.reduced(context)) {
      _motion.value = 1;
    } else if (_opening) {
      _motion.forward();
    }
    _opening = false;
  }

  double? _center(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero)).dy;
  }

  @override
  void didUpdateWidget(_SavedCardDeck old) {
    super.didUpdateWidget(old);
    if (old.primaryId == widget.primaryId &&
        _order.length == widget.rows.length &&
        _order.every(widget.rows.containsKey)) {
      return;
    }
    final index = _order.indexOf(widget.primaryId);
    if (index >= 0 && widget.rows.containsKey(old.primaryId)) {
      _order[index] = old.primaryId;
      final top = _center(_primaryKey);
      final bottom = _center(_slots[index]);
      if (top != null &&
          bottom != null &&
          bottom > top &&
          !BulkaMotion.reduced(context)) {
        _previousPrimary = old.primary;
        _previousRow = old.rows[widget.primaryId];
        _target = index;
        _distance = bottom - top;
        _motion.forward(from: 0);
      } else {
        _motion.value = 1;
      }
    } else {
      _motion.value = 1;
    }
    _order.removeWhere((id) => !widget.rows.containsKey(id));
    _order.addAll(widget.rows.keys.where((id) => !_order.contains(id)));
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    while (_slots.length < _order.length) {
      _slots.add(GlobalKey());
    }
    return AnimatedBuilder(
      animation: _motion,
      builder: (context, child) {
        final t = _motion.value;
        final swap = _previousPrimary != null;
        final early = swap && t < .5;
        final p = t * t * (3 - 2 * t);
        final arc = sin(pi * p);
        final side = early ? -1.0 : 1.0;
        final rise = 1 - Curves.easeOutCubic.transform(t);
        Widget moving(Widget child, bool gold) {
          if (!swap) {
            final wait = gold
                ? rise
                : 1 -
                      Curves.easeOutCubic.transform(
                        ((t - .2) / .7).clamp(0.0, 1.0),
                      );
            return Opacity(
              opacity: 1 - wait,
              child: Transform.translate(
                offset: gold
                    ? Offset(-50 * wait, 95 * wait)
                    : Offset(0, 30 * wait),
                child: Transform.scale(
                  scale: gold ? 1 - .24 * wait : 1,
                  child: Transform.rotate(
                    angle: gold ? -.105 * wait : 0,
                    child: child,
                  ),
                ),
              ),
            );
          }
          final direction = gold ? 1.0 : -1.0;
          final scale = gold
              ? 1 - .54 * min(p, 1 - p) - .225 * arc
              : 1 - .44 * arc;
          return Opacity(
            opacity: 1,
            child: Transform.translate(
              offset: Offset(
                direction * side * 83 * arc,
                direction * _distance * min(p, 1 - p),
              ),
              child: Transform.scale(
                scale: scale,
                child: Transform.rotate(
                  angle: direction * side * .14 * arc,
                  child: child,
                ),
              ),
            ),
          );
        }

        return IgnorePointer(
          ignoring: swap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeyedSubtree(
                key: _primaryKey,
                child: moving(early ? _previousPrimary! : widget.primary, true),
              ),
              const SizedBox(height: 20),
              if (widget.otherHeading != null)
                Opacity(
                  opacity: swap ? 1 - arc : 1,
                  child: widget.otherHeading,
                ),
              for (final (i, id) in _order.indexed)
                KeyedSubtree(
                  key: _slots[i],
                  child: swap && i != _target
                      ? Opacity(opacity: 1 - .76 * arc, child: widget.rows[id])
                      : moving(early ? _previousRow! : widget.rows[id]!, false),
                ),
            ],
          ),
        );
      },
    );
  }
}

// Paint only during a sweep. Idle cards don't schedule frames.
class _GoldSheen extends StatefulWidget {
  const _GoldSheen({required this.child});
  final Widget child;
  @override
  State<_GoldSheen> createState() => _GoldSheenState();
}

class _GoldSheenState extends State<_GoldSheen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 730),
  );
  Timer? _first, _repeat;
  bool _visible = false;
  bool _resumed =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        !BulkaMotion.reduced(context) &&
        TickerMode.of(context) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    if (!_visible || !_resumed) {
      _cancel();
      _sweep.reset();
    } else if (_first == null && _repeat == null) {
      _first = Timer(const Duration(milliseconds: 440), () {
        _first = null;
        _sweep.forward(from: 0);
        _repeat = Timer.periodic(
          const Duration(seconds: 5),
          (_) => _sweep.forward(from: 0),
        );
      });
    }
  }

  void _cancel() {
    _first?.cancel();
    _repeat?.cancel();
    _first = null;
    _repeat = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancel();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      key: const ValueKey('saved-card-sheen'),
      painter: const _GoldenCardPattern(),
      foregroundPainter: _CardLight(_sweep),
      child: widget.child,
    ),
  );
}

class _CardLight extends CustomPainter {
  _CardLight(this.sweep) : super(repaint: sweep);
  final Animation<double> sweep;

  @override
  void paint(Canvas canvas, Size size) {
    final t = sweep.value;
    if (t <= 0 || t >= 1) return;
    final w = size.width * .46;
    final skew = size.height * .4;
    final x = -w + (size.width + w + skew) * t;
    final glow = Colors.white.withValues(alpha: .55 * sin(pi * t));
    final shader = LinearGradient(
      colors: [const Color(0x00FFF5CE), glow, const Color(0x00FFF5CE)],
      stops: const [0, .56, 1],
    ).createShader(Rect.fromLTWH(x, 0, w, size.height));
    canvas.save();
    canvas.skew(-.4, 0);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width + skew, size.height),
      Paint()..shader = shader,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardLight old) => sweep != old.sweep;
}
