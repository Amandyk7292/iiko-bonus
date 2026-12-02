part of '../main.dart';

enum BulkaNavIconKind { home, catalog, cart, promos, locations, profile }

class BulkaNavIcon extends StatelessWidget {
  const BulkaNavIcon({
    required this.kind,
    required this.color,
    this.size = 24,
    this.active = false,
    super.key,
  });

  final BulkaNavIconKind kind;
  final Color color;
  final double size;
  final bool active;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _BulkaNavIconPainter(kind: kind, color: color, active: active),
    ),
  );
}

class _BulkaNavIconPainter extends CustomPainter {
  const _BulkaNavIconPainter({
    required this.kind,
    required this.color,
    required this.active,
  });

  final BulkaNavIconKind kind;
  final Color color;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = active ? color.withValues(alpha: 0.15) : Colors.transparent;

    switch (kind) {
      case BulkaNavIconKind.home:
        canvas.drawPath(_storefront, fill);
        canvas.drawPath(_storefront, stroke);
        canvas.drawPath(_awning, stroke);
        canvas.drawPath(_door, stroke);
      case BulkaNavIconKind.catalog:
        canvas.drawPath(_croissant, fill);
        canvas.drawPath(_croissant, stroke);
        canvas.drawPath(_pastryFolds, stroke);
      case BulkaNavIconKind.cart:
        canvas.drawPath(_basket, fill);
        canvas.drawPath(_basket, stroke);
        canvas.drawPath(_basketDetail, stroke);
      case BulkaNavIconKind.promos:
        _paintGift(canvas, stroke);
      case BulkaNavIconKind.locations:
        canvas.drawPath(_pin, fill);
        canvas.drawPath(_pin, stroke);
        canvas.drawCircle(const Offset(12, 10), 2.4, stroke);
      case BulkaNavIconKind.profile:
        canvas.drawCircle(const Offset(12, 7.1), 3.55, fill);
        canvas.drawCircle(const Offset(12, 7.1), 3.55, stroke);
        canvas.drawPath(_shoulders, fill);
        canvas.drawPath(_shoulders, stroke);
    }
    canvas.restore();
  }

  static final _storefront = Path()
    ..moveTo(21, 9.2)
    ..lineTo(18.8, 5)
    ..quadraticBezierTo(18.5, 4.4, 17.7, 4.4)
    ..lineTo(6.3, 4.4)
    ..quadraticBezierTo(5.5, 4.4, 5.2, 5)
    ..lineTo(3, 9.2)
    ..quadraticBezierTo(3, 11.4, 4.6, 12)
    ..lineTo(4.6, 18.4)
    ..quadraticBezierTo(4.6, 20, 6.2, 20)
    ..lineTo(17.8, 20)
    ..quadraticBezierTo(19.4, 20, 19.4, 18.4)
    ..lineTo(19.4, 12)
    ..quadraticBezierTo(21, 11.4, 21, 9.2)
    ..close();

  static final _awning = Path()
    ..moveTo(4.6, 12)
    ..quadraticBezierTo(6.5, 12.9, 8.8, 10.8)
    ..quadraticBezierTo(12, 14, 15.2, 10.8)
    ..quadraticBezierTo(17.5, 12.9, 19.4, 12);

  static final _door = Path()
    ..moveTo(10, 20)
    ..lineTo(10, 16.5)
    ..quadraticBezierTo(10, 15.6, 11, 15.6)
    ..lineTo(13, 15.6)
    ..quadraticBezierTo(14, 15.6, 14, 16.5)
    ..lineTo(14, 20);

  static final _croissant = Path()
    ..moveTo(2.8, 15.4)
    ..cubicTo(3.7, 9.5, 7.3, 6, 12, 6)
    ..cubicTo(16.7, 6, 20.3, 9.5, 21.2, 15.4)
    ..quadraticBezierTo(21.6, 18.4, 19.5, 17.7)
    ..cubicTo(16.7, 16.8, 15.5, 13, 12, 13)
    ..cubicTo(8.5, 13, 7.3, 16.8, 4.5, 17.7)
    ..quadraticBezierTo(2.4, 18.4, 2.8, 15.4)
    ..close();

  static final _pastryFolds = Path()
    ..moveTo(7.2, 7.4)
    ..quadraticBezierTo(7.9, 10.8, 9.7, 13.7)
    ..moveTo(16.8, 7.4)
    ..quadraticBezierTo(16.1, 10.8, 14.3, 13.7);

  static final _basket = Path()
    ..moveTo(3.2, 10.1)
    ..lineTo(20.8, 10.1)
    ..lineTo(18.7, 18.8)
    ..quadraticBezierTo(18.4, 20, 17.2, 20)
    ..lineTo(6.8, 20)
    ..quadraticBezierTo(5.6, 20, 5.3, 18.8)
    ..close();

  static final _basketDetail = Path()
    ..moveTo(7.7, 10)
    ..lineTo(10.1, 4.7)
    ..moveTo(16.3, 10)
    ..lineTo(13.9, 4.7)
    ..moveTo(9.3, 14.4)
    ..lineTo(9.8, 16.6)
    ..moveTo(14.7, 14.4)
    ..lineTo(14.2, 16.6);

  static final _pin = Path()
    ..moveTo(12, 21)
    ..cubicTo(9.7, 19.3, 5, 15.4, 5, 10.3)
    ..cubicTo(5, 6.2, 8.1, 3.2, 12, 3.2)
    ..cubicTo(15.9, 3.2, 19, 6.2, 19, 10.3)
    ..cubicTo(19, 15.4, 14.3, 19.3, 12, 21)
    ..close();

  static final _shoulders = Path()
    ..moveTo(4.5, 18.7)
    ..cubicTo(5.1, 15.3, 8.1, 13.7, 12, 13.7)
    ..cubicTo(15.9, 13.7, 18.9, 15.3, 19.5, 18.7)
    ..quadraticBezierTo(19.8, 20.3, 18.3, 20.3)
    ..lineTo(5.7, 20.3)
    ..quadraticBezierTo(4.2, 20.3, 4.5, 18.7)
    ..close();

  void _paintGift(Canvas canvas, Paint paint) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(4.2, 9.4, 15.6, 11),
        const Radius.circular(BulkaRadii.small),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3.5, 7.2, 17, 4),
        const Radius.circular(BulkaRadii.small),
      ),
      paint,
    );
    canvas.drawLine(const Offset(12, 7.2), const Offset(12, 20.4), paint);
    canvas.drawPath(
      Path()
        ..moveTo(11.8, 7)
        ..cubicTo(10.8, 3.4, 7.2, 3.2, 7.1, 5.2)
        ..cubicTo(7, 6.8, 9.2, 7.2, 11.8, 7),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(12.2, 7)
        ..cubicTo(13.2, 3.4, 16.8, 3.2, 16.9, 5.2)
        ..cubicTo(17, 6.8, 14.8, 7.2, 12.2, 7),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _BulkaNavIconPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.color != color ||
      oldDelegate.active != active;
}
