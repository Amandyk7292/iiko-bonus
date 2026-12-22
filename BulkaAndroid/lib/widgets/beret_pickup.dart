part of 'order_motion.dart';

class BeretPickup extends StatefulWidget {
  const BeretPickup({
    super.key,
    this.clock = const AlwaysStoppedAnimation(0.0),
  });
  final Animation<double> clock;
  @override
  State<BeretPickup> createState() => _BeretPickupState();
}

class _BeretPickupState extends State<BeretPickup> {
  ui.Image? image;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final data = await rootBundle.load('assets/order/beret05.png');
    if (!mounted) return;
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(data));
    try {
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => image = frame.image);
    } finally {
      codec.dispose();
    }
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _BeretPainter(image, widget.clock),
      child: const SizedBox.expand(),
    ),
  );
}

class _BeretPainter extends CustomPainter {
  _BeretPainter(this.image, this.clock) : super(repaint: clock);
  final ui.Image? image;
  final Animation<double> clock;
  static final cuts =
      [
            [154, 227, 171, 207, 192, 199, 204, 219, 163, 246, 151, 239],
            [
              0,
              0,
              200,
              0,
              148,
              82,
              143,
              123,
              180,
              193,
              157,
              206,
              113,
              216,
              71,
              192,
              82,
              125,
              107,
              102,
              111,
              75,
              89,
              73,
              80,
              49,
              0,
              48,
            ],
            [
              107,
              78,
              117,
              84,
              114,
              101,
              97,
              117,
              75,
              112,
              53,
              63,
              67,
              47,
              84,
              54,
              88,
              79,
            ],
            [141, 95, 170, 78, 211, 83, 213, 153, 153, 146, 147, 123],
          ]
          .map(
            (v) => Path()
              ..addPolygon([
                for (int i = 0; i < v.length; i += 2)
                  Offset(v[i].toDouble(), v[i + 1].toDouble()),
              ], true),
          )
          .toList();
  @override
  void paint(Canvas c, Size size) {
    final im = image;
    if (im == null) return;
    final a = clock.value * 4 * math.pi, rad = math.pi / 180;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    c.save();
    c.scale(size.width / 250, size.height / 250);
    c.drawOval(
      const Rect.fromLTWH(78, 228, 112, 7),
      Paint()
        ..color = const Color(0x30884200)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    c.translate(125 + 2.5 * math.sin(a - .6), 156 - 2.75 * (1 - math.cos(a)));
    c.rotate(3.5 * math.sin(a) * rad);
    c.translate(-122, -158);
    c.scale(.97, .96);
    void part(int id, Offset origin, double angle, [Offset? target]) {
      final p = target ?? origin;
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(angle * rad);
      c.translate(-origin.dx, -origin.dy);
      c.clipPath(cuts[id]);
      c.drawImageRect(
        im,
        Rect.fromLTWH(0, im.height / 2, im.width / 2, im.height / 2),
        const Rect.fromLTWH(0, 0, 250, 250),
        paint,
      );
      c.restore();
    }

    for (final back in [true, false]) {
      final phase = a + (back ? math.pi : 0),
          stride = math.cos(phase),
          bend = math.max(0.0, math.sin(phase));
      final thigh = 23 * stride + 3, calf = thigh - 9 - bend * 25;
      final hip = Offset(back ? 122 : 132, 149);
      final knee = hip + Offset.fromDirection(math.pi / 2 - thigh * rad, 41);
      final foot = knee + Offset.fromDirection(math.pi / 2 - calf * rad, 36);
      final leg = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 16
        ..color = Color(back ? 0xffbb7542 : 0xffe9a472);
      c.drawLine(hip, knee, leg);
      c.drawLine(knee, foot, leg..strokeWidth = 14);
      part(0, const Offset(161, 217), 36 - 19 * stride + 25 * bend, foot);
    }
    part(
      3,
      const Offset(145, 101),
      9 * math.cos(a),
      Offset(145, 101 + 3 * math.sin(a)),
    );
    part(1, Offset.zero, 0);
    c.drawCircle(
      const Offset(108, 91),
      12,
      Paint()..color = const Color(0xfff3d0a2),
    );
    part(2, const Offset(108, 91), 23 * math.sin(2 * a));
    c.restore();
  }

  @override
  bool shouldRepaint(_BeretPainter old) =>
      image != old.image || clock != old.clock;
}
