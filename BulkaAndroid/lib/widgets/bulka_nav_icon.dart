part of '../main.dart';

enum BulkaNavIconKind {
  home,
  catalog,
  cart,
  promos,
  locations,
  profile,
  history,
  family,
}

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
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BulkaNavIconPainter(kind: kind, color: color, active: active),
      ),
    );
  }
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
      ..strokeWidth = active ? 2.15 : 1.85
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (kind) {
      case BulkaNavIconKind.home:
        canvas.drawPath(_homeSilhouette, Paint()..color = color);
        break;
      case BulkaNavIconKind.history:
        canvas.drawPath(_historySilhouette, Paint()..color = color);
        break;
      case BulkaNavIconKind.family:
        canvas.drawPath(_familySilhouettes, stroke..strokeWidth = 1.65);
        break;
      case BulkaNavIconKind.catalog:
        canvas.drawPath(_catalogCategories, stroke);
        break;
      case BulkaNavIconKind.cart:
        _paintBag(canvas, stroke);
        break;
      case BulkaNavIconKind.promos:
        _paintGift(canvas, stroke);
        break;
      case BulkaNavIconKind.locations:
        canvas.drawPath(_locationPin, stroke);
        canvas.drawCircle(const Offset(12, 10), 2.5, stroke);
        break;
      case BulkaNavIconKind.profile:
        _paintProfile(canvas, stroke);
        break;
    }
    canvas.restore();
  }

  static final Path _homeSilhouette = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(2.6, 10.9)
    ..quadraticBezierTo(2.1, 10.1, 3, 9.4)
    ..lineTo(10.8, 3.2)
    ..quadraticBezierTo(12, 2.2, 13.2, 3.2)
    ..lineTo(21, 9.4)
    ..quadraticBezierTo(21.9, 10.1, 21.4, 10.9)
    ..lineTo(20.3, 11.6)
    ..lineTo(20.3, 19.2)
    ..quadraticBezierTo(20.3, 21, 18.4, 21)
    ..lineTo(5.6, 21)
    ..quadraticBezierTo(3.7, 21, 3.7, 19.2)
    ..lineTo(3.7, 11.6)
    ..close()
    ..moveTo(9.6, 21)
    ..lineTo(9.6, 14.7)
    ..quadraticBezierTo(9.6, 13.7, 10.6, 13.7)
    ..lineTo(13.4, 13.7)
    ..quadraticBezierTo(14.4, 13.7, 14.4, 14.7)
    ..lineTo(14.4, 21)
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(12, 9), radius: 1.2));

  static final Path _historySilhouette = Path()
    ..fillType = PathFillType.evenOdd
    ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9.3))
    ..moveTo(11, 6.8)
    ..lineTo(11, 12.4)
    ..quadraticBezierTo(11, 12.9, 11.5, 13.2)
    ..lineTo(15, 15.3)
    ..quadraticBezierTo(15.8, 15.8, 16.3, 15)
    ..quadraticBezierTo(16.8, 14.2, 16, 13.7)
    ..lineTo(13, 11.9)
    ..lineTo(13, 6.8)
    ..quadraticBezierTo(13, 5.8, 12, 5.8)
    ..quadraticBezierTo(11, 5.8, 11, 6.8)
    ..close();

  static final Path _familySilhouettes = Path()
    ..addOval(Rect.fromCircle(center: const Offset(5.5, 7.1), radius: 2.1))
    ..addOval(Rect.fromCircle(center: const Offset(18.5, 7.1), radius: 2.1))
    ..addOval(Rect.fromCircle(center: const Offset(12, 11), radius: 1.65))
    ..moveTo(1.8, 18.4)
    ..lineTo(1.8, 16)
    ..arcToPoint(const Offset(8.1, 13.2), radius: const Radius.circular(3.8))
    ..moveTo(15.9, 13.2)
    ..arcToPoint(const Offset(22.2, 16), radius: const Radius.circular(3.8))
    ..lineTo(22.2, 18.4)
    ..moveTo(8.5, 20)
    ..lineTo(8.5, 18.7)
    ..arcToPoint(const Offset(15.5, 18.7), radius: const Radius.circular(3.5))
    ..lineTo(15.5, 20);

  static final _locationPin = Path()
    ..moveTo(12, 21)
    ..cubicTo(9.8, 18.6, 5.5, 14.5, 5.5, 10)
    ..cubicTo(5.5, 6.4, 8.4, 3.5, 12, 3.5)
    ..cubicTo(15.6, 3.5, 18.5, 6.4, 18.5, 10)
    ..cubicTo(18.5, 14.5, 14.2, 18.6, 12, 21)
    ..close();

  static final _catalogCategories = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3.5, 3.5, 6.4, 6.4),
        const Radius.circular(1.4),
      ),
    )
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3.5, 14.1, 6.4, 6.4),
        const Radius.circular(1.4),
      ),
    )
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(14.1, 14.1, 6.4, 6.4),
        const Radius.circular(1.4),
      ),
    )
    ..moveTo(17.3, 2.9)
    ..lineTo(21.1, 6.7)
    ..lineTo(17.3, 10.5)
    ..lineTo(13.5, 6.7)
    ..close();

  void _paintBag(Canvas canvas, Paint paint) {
    final bag = Path()
      ..moveTo(5.2, 9)
      ..quadraticBezierTo(5.2, 8.2, 6, 8.2)
      ..lineTo(18, 8.2)
      ..quadraticBezierTo(18.8, 8.2, 18.8, 9)
      ..lineTo(19.6, 19.2)
      ..quadraticBezierTo(19.7, 20.4, 18.5, 20.4)
      ..lineTo(5.5, 20.4)
      ..quadraticBezierTo(4.3, 20.4, 4.4, 19.2)
      ..close();
    canvas.drawPath(bag, paint);
    canvas.drawPath(
      Path()
        ..moveTo(8.4, 9.5)
        ..lineTo(8.4, 6.8)
        ..cubicTo(8.4, 4.6, 10, 3.6, 12, 3.6)
        ..cubicTo(14, 3.6, 15.6, 4.6, 15.6, 6.8)
        ..lineTo(15.6, 9.5),
      paint,
    );
    canvas.drawLine(const Offset(8.4, 12), const Offset(8.4, 13.1), paint);
    canvas.drawLine(const Offset(15.6, 12), const Offset(15.6, 13.1), paint);
  }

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

  void _paintProfile(Canvas canvas, Paint paint) {
    canvas.drawCircle(const Offset(12, 7.1), 3.7, paint);
    canvas.drawPath(
      Path()
        ..moveTo(4.3, 20.1)
        ..cubicTo(4.8, 15.7, 7.7, 13.5, 12, 13.5)
        ..cubicTo(16.3, 13.5, 19.2, 15.7, 19.7, 20.1)
        ..quadraticBezierTo(16, 21.1, 12, 21.1)
        ..quadraticBezierTo(8, 21.1, 4.3, 20.1),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _BulkaNavIconPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.color != color ||
      oldDelegate.active != active;
}
