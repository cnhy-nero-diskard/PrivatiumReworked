import 'package:flutter/widgets.dart';

/// The icon of the app, a folded letter with the words just visible inside. It is
/// drawn like docs/icon/privatium.svg, and says nothing to a screen reader.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: CustomPaint(size: Size.square(size), painter: const _Letter()),
  );
}

class _Letter extends CustomPainter {
  const _Letter();

  static const _pine = Color(0xFF123238);

  /// The parts of the letter from the back to the front, with the corners of
  /// each. Where there are two more numbers, the way to that corner is a curve
  /// around the first two.
  static const _parts = [
    (
      Color(0xFFF0A63C),
      [
        [42.0, 39.5],
        [68.5, 42.0],
        [66.0, 68.5],
        [39.5, 66.0],
      ],
    ),
    (
      Color(0xFFD48422),
      [
        [42.0, 39.5],
        [68.5, 42.0],
        [68.1, 46.5],
        [46.1, 44.4],
        [44.0, 66.4],
        [39.5, 66.0],
      ],
    ),
    (
      Color(0xFFE4EFEA),
      [
        [39.0, 28.5],
        [75.0, 28.5],
        [79.5, 28.5, 79.5, 33.0],
        [79.5, 39.0],
        [68.5, 42.0],
        [42.0, 39.5],
      ],
    ),
    (
      Color(0xFFC3D8D1),
      [
        [39.0, 28.5],
        [46.0, 28.5],
        [42.0, 39.5],
      ],
    ),
    (
      Color(0xFFC9DFD8),
      [
        [79.5, 39.0],
        [79.5, 75.0],
        [79.5, 79.5, 75.0, 79.5],
        [69.0, 79.5],
        [66.0, 68.5],
        [68.5, 42.0],
      ],
    ),
    (
      Color(0xFFA8C6BD),
      [
        [79.5, 39.0],
        [79.5, 46.0],
        [68.5, 42.0],
      ],
    ),
    (
      Color(0xFF7FAFA4),
      [
        [69.0, 79.5],
        [33.0, 79.5],
        [28.5, 79.5, 28.5, 75.0],
        [28.5, 69.0],
        [39.5, 66.0],
        [66.0, 68.5],
      ],
    ),
    (
      Color(0xFF659589),
      [
        [69.0, 79.5],
        [62.0, 79.5],
        [66.0, 68.5],
      ],
    ),
    (
      Color(0xFFA9C9C0),
      [
        [28.5, 69.0],
        [28.5, 33.0],
        [28.5, 28.5, 33.0, 28.5],
        [39.0, 28.5],
        [42.0, 39.5],
        [39.5, 66.0],
      ],
    ),
    (
      Color(0xFF8AB0A6),
      [
        [28.5, 69.0],
        [28.5, 62.0],
        [39.5, 66.0],
      ],
    ),
  ];

  /// Where the flaps are folded.
  static const _folds = [
    (Offset(38.6, 27.2), Offset(42, 39.5)),
    (Offset(80.8, 38.6), Offset(68.5, 42)),
    (Offset(69.4, 80.8), Offset(66, 68.5)),
    (Offset(27.2, 69.4), Offset(39.5, 66)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = _pine)
      ..scale(size.width / 72)
      ..translate(-18, -18);
    for (final (color, corners) in _parts) {
      canvas.drawPath(_shape(corners), Paint()..color = color);
    }
    final line = Paint()
      ..color = _pine
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2;
    for (final (from, to) in _folds) {
      canvas.drawLine(from, to, line);
    }
    canvas
      ..drawPath(_shape(_parts.first.$2), line)
      // The words, which lie as crooked as the paper.
      ..translate(54, 54)
      ..rotate(5.4 * 3.14159265 / 180)
      ..translate(-54, -54);
    line
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.8;
    canvas
      ..drawLine(const Offset(47.2, 51), const Offset(60.8, 51), line)
      ..drawLine(const Offset(47.2, 58.5), const Offset(55.7, 58.5), line);
  }

  static Path _shape(List<List<double>> corners) {
    final path = Path()..moveTo(corners.first[0], corners.first[1]);
    for (final corner in corners.skip(1)) {
      switch (corner) {
        case [final x, final y]:
          path.lineTo(x, y);
        case [final aroundX, final aroundY, final x, final y]:
          path.quadraticBezierTo(aroundX, aroundY, x, y);
      }
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_Letter oldDelegate) => false;
}
