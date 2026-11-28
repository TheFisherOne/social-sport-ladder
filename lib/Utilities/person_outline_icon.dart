import 'package:flutter/widgets.dart';
// this is included instead of simply using:
// icon = Icon(Icons.person_outline, color: Colors.black, size: iconSize);
// the problem this fixes is that it was not working because I had declared the firebase.json with a 1 year cache-control
// this could probably be removed in about a year from 2026.11.28 when everyones cache would have expired.
class PersonOutlineIcon extends StatelessWidget {
  const PersonOutlineIcon({
    super.key,
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _PersonOutlinePainter(color)),
    );
  }
}

class _PersonOutlinePainter extends CustomPainter {
  const _PersonOutlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawCircle(const Offset(12, 8), 3, paint);
    final shoulders = Path()
      ..moveTo(5, 19)
      ..lineTo(5, 17)
      ..cubicTo(5, 13, 19, 13, 19, 17)
      ..lineTo(19, 19)
      ..close();
    canvas.drawPath(shoulders, paint);
  }

  @override
  bool shouldRepaint(_PersonOutlinePainter oldDelegate) =>
      color != oldDelegate.color;
}
