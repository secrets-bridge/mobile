// The Secrets Bridge mark: two squares joined by a route that turns
// once at a ring. Geometry copied from the console's Logo.tsx (a 28×28
// box); lime on dark, ink with a lime ring on light.

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.sb;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MarkPainter(shape: dark ? c.accent : c.ink, ringFill: dark ? c.bg : c.accent),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.shape, required this.ringFill});
  final Color shape, ringFill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 28);
    final fill = Paint()..color = shape;
    canvas.drawRect(const Rect.fromLTWH(0, 0, 10, 10), fill);
    canvas.drawRect(const Rect.fromLTWH(18, 18, 10, 10), fill);
    final route = Paint()
      ..color = shape
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawLine(const Offset(10, 5), const Offset(19.5, 5), route);
    canvas.drawLine(const Offset(23, 8.5), const Offset(23, 18), route);
    canvas.drawCircle(const Offset(23, 5), 3.2, Paint()..color = ringFill);
    canvas.drawCircle(
      const Offset(23, 5),
      3.2,
      Paint()
        ..color = shape
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.shape != shape || old.ringFill != ringFill;
}

/// The mark and the name, for the top of a screen.
class Lockup extends StatelessWidget {
  const Lockup({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LogoMark(size: 22),
        const SizedBox(width: 10),
        Text(
          'Secrets Bridge',
          style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.3),
        ),
      ],
    );
  }
}
