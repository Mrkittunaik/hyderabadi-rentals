import 'package:material_ui/material_ui.dart';

/// Drawn pictures of places for a business, used for their categories and examples.
class ShopArt extends StatelessWidget {
  const ShopArt(this.kind, {super.key, this.label});
  final String kind;
  final String? label;
  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        image: label != null,
        child: RepaintBoundary(child: CustomPaint(painter: _ArtPainter(kind), size: Size.infinite)),
      );
}

const _ink = Color(0xFF1B1B1B), _glass = Color(0xFFFFE3A6), _glass2 = Color(0xFFFFD27A), _white = Color(0xFFFFFFFF), _grey = Color(0xFFD9D4CC), _door = Color(0xFF3A2C22);

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.kind);
  final String kind;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint();
    final (sky, tone) = switch (kind) {
      'shop' => (const Color(0xFFFFE9D6), const Color(0xFFDC1631)),
      'showroom' => (const Color(0xFFEFE6FF), const Color(0xFF7A3FF2)),
      'office' => (const Color(0xFFDFF3EF), const Color(0xFF0A7D78)),
      'mall' => (const Color(0xFFFFE3EC), const Color(0xFFC2185B)),
      'godown' => (const Color(0xFFF3EADB), const Color(0xFF7A5230)),
      _ => (const Color(0xFFE4F5E8), const Color(0xFF0B7F3F)),
    };
    canvas.drawRect(Offset.zero & s, p..color = sky);
    // Drawn on a 120 by 100 board that covers the whole space, standing on its lower edge.
    final k = s.width / 120 > s.height / 100 ? s.height / 100 : s.width / 120;
    final wide = s.width / k, tall = s.height / k;
    canvas.scale(k);
    canvas.translate((wide - 120) / 2, tall - 100);
    void box(double x, double y, double w, double h, Color c, [double r = 0]) => canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p..color = c);
    canvas.drawCircle(const Offset(98, 20), 8, p..color = _white);
    box(-300, 86, 720, 14, const Color(0xFFBDB6AC));
    box(-300, 86, 720, 2, const Color(0xFF9C948A));

    void awning(double x, double y, double w, int n) {
      final each = w / n;
      for (var i = 0; i < n; i++) {
        final c = i.isEven ? tone : _white;
        canvas.drawRect(Rect.fromLTWH(x + i * each, y, each, 8), p..color = c);
        canvas.drawArc(Rect.fromLTWH(x + i * each, y + 4, each, 8), 0, 3.1416, true, p);
      }
    }

    void person(double x, Color c) {
      canvas.drawCircle(Offset(x, 73), 2.6, p..color = _ink);
      box(x - 3, 76, 6, 10, c, 2.5);
    }

    switch (kind) {
      case 'shop':
        box(22, 34, 76, 52, _white);
        box(22, 34, 76, 10, _ink);
        box(38, 37, 44, 4, _glass2, 2);
        awning(18, 45, 84, 8);
        box(28, 60, 34, 20, _glass);
        box(68, 58, 20, 28, _door);
        box(71, 61, 14, 15, _glass);
        for (var i = 0; i < 4; i++) {
          box(31 + i * 7.6, 71, 5, 9, [tone, _ink, const Color(0xFF0B7F3F), const Color(0xFFF08A24)][i], 1);
        }
        person(108, const Color(0xFFF08A24));
      case 'showroom':
        box(12, 30, 96, 56, _white);
        box(12, 30, 96, 9, tone);
        box(42, 33, 36, 3, _white, 1.5);
        for (var i = 0; i < 4; i++) {
          box(16 + i * 23.0, 43, 20, 18, i.isEven ? _glass : _glass2);
          if (i != 2) box(16 + i * 23.0, 64, 20, 22, i.isEven ? _glass2 : _glass);
        }
        box(62, 64, 20, 22, _door);
        box(71.5, 66, 1.5, 18, _glass2);
        // A dressed figure in the window.
        canvas.drawCircle(const Offset(26, 70), 2.4, p..color = _ink);
        canvas.drawPath(Path()..moveTo(26, 72)..lineTo(20, 85)..lineTo(32, 85)..close(), p..color = tone);
        box(92, 74, 6, 11, _ink, 1);
      case 'office':
        box(34, 6, 40, 80, tone);
        box(76, 32, 26, 54, const Color(0xFF0E5F5B));
        for (var r = 0; r < 8; r++) {
          for (var c = 0; c < 4; c++) {
            box(38 + c * 8.6, 11 + r * 8.2, 6, 5, (r * 3 + c * 5) % 4 == 0 ? _white : _glass);
          }
        }
        for (var r = 0; r < 6; r++) {
          box(80, 37 + r * 8.0, 18, 4, r.isEven ? _glass : _glass2);
        }
        box(47, 77, 14, 9, _door);
        box(14, 70, 14, 16, const Color(0xFF3E8E4C), 7);
        box(20, 80, 2, 6, _door);
      case 'mall':
        box(8, 38, 104, 48, _white);
        box(36, 22, 48, 64, tone);
        box(44, 28, 32, 6, _white, 3);
        for (var i = 0; i < 3; i++) {
          box(41 + i * 13.5, 40, 11, 24, i == 1 ? _glass2 : _glass);
        }
        box(46, 68, 28, 18, _door);
        box(59.4, 68, 1.2, 18, _glass2);
        for (final x in [12.0, 88.0]) {
          box(x, 44, 20, 14, _glass);
          box(x, 64, 20, 22, _glass2);
          box(x, 61, 20, 4, tone);
        }
        person(30 + 4, _ink);
      case 'godown':
        canvas.drawPath(Path()..moveTo(12, 42)..quadraticBezierTo(60, 10, 108, 42)..close(), p..color = tone);
        box(12, 42, 96, 44, _grey);
        box(30, 50, 34, 36, const Color(0xFF8C8478));
        for (var i = 0; i < 6; i++) {
          box(30, 53 + i * 5.0, 34, 1.2, const Color(0xFF6E675D));
        }
        box(30, 78, 34, 8, _ink);
        for (final (x, y) in const [(74.0, 74.0), (87.0, 74.0), (80.0, 62.0)]) {
          box(x, y, 12, 12, const Color(0xFFF08A24), 1);
          box(x + 5, y, 2, 12, _glass);
        }
        box(54, 30, 12, 5, _glass, 1);
      default:
        box(18, 32, 84, 54, _white);
        box(18, 32, 84, 11, tone);
        // A cup on the name board.
        box(55, 34.5, 8, 6, _white, 2);
        canvas.drawCircle(const Offset(64, 37), 2, p..color = _white);
        canvas.drawCircle(const Offset(64, 37), 1, p..color = tone);
        awning(14, 43, 92, 9);
        box(24, 58, 46, 18, _glass);
        for (final x in [33.0, 47.0, 61.0]) {
          box(x - .4, 56, .8, 6, _ink);
          canvas.drawCircle(Offset(x, 63), 2.4, p..color = const Color(0xFFF08A24));
        }
        box(77, 57, 18, 29, _door);
        box(80, 60, 12, 14, _glass);
        box(24, 78, 14, 1.8, _ink);
        box(30.4, 79, 1.2, 7, _ink);
        person(46, tone);
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.kind != kind;
}
