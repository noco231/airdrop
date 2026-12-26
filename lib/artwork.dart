import 'package:material_ui/material_ui.dart';

enum Motif { plane, upload, waves, sidebar, laptop, phone, devices }

class Illustration extends StatelessWidget {
  final Motif motif;
  final Color accent;
  final bool glow;
  final double? width, height;

  const Illustration(
    this.motif,
    this.accent,
    this.glow, {
    super.key,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size(width ?? double.infinity, height ?? double.infinity),
      painter: _Artwork(motif, accent, glow),
    ),
  );
}

class _Artwork extends CustomPainter {
  final Motif motif;
  final Color accent;
  final bool glow;
  const _Artwork(this.motif, this.accent, this.glow);

  @override
  bool shouldRepaint(_Artwork old) =>
      old.motif != motif || old.accent != accent || old.glow != glow;

  static const blue = Color(0xff2878ff);
  Color get ice => Color.lerp(accent, Colors.white, .45)!;

  Paint gradient(Rect area, List<Color> colors) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    ).createShader(area);

  void trace(Canvas canvas, Path path, Paint ink, double blur) {
    if (glow) {
      ink.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
      canvas.drawPath(path, ink);
      ink.maskFilter = null;
    }
    canvas.drawPath(path, ink);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    switch (motif) {
      case Motif.plane:
        canvas.scale(size.width / 40, size.height / 40);
        final plane = Path()
          ..moveTo(3, 12)
          ..lineTo(34, 3)
          ..cubicTo(38, 2, 41, 5, 39, 9)
          ..lineTo(26, 36)
          ..quadraticBezierTo(23, 41, 20, 36)
          ..lineTo(16.5, 24)
          ..lineTo(29, 12)
          ..lineTo(14, 21)
          ..lineTo(3, 18)
          ..quadraticBezierTo(-2, 15, 3, 12)
          ..close();
        trace(
          canvas,
          plane,
          gradient(plane.getBounds(), [
            ice,
            accent,
            blue,
            const Color(0xff134ddc),
          ]),
          7,
        );
      case Motif.upload:
        canvas.scale(size.width / 80, size.height / 68);
        final folder = Path()
          ..moveTo(4, 51)
          ..lineTo(4, 16)
          ..quadraticBezierTo(4, 6, 14, 6)
          ..lineTo(28, 6)
          ..quadraticBezierTo(32, 6, 35, 10)
          ..lineTo(40, 16)
          ..lineTo(66, 16)
          ..quadraticBezierTo(76, 16, 76, 26)
          ..lineTo(76, 51)
          ..quadraticBezierTo(76, 61, 66, 61)
          ..lineTo(14, 61)
          ..quadraticBezierTo(4, 61, 4, 51)
          ..close();
        canvas.drawPath(
          folder,
          gradient(folder.getBounds(), [
            accent.withValues(alpha: .21),
            blue.withValues(alpha: .1),
          ]),
        );
        trace(
          canvas,
          folder,
          gradient(folder.getBounds(), [ice, accent, blue])
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.5
            ..strokeJoin = StrokeJoin.round,
          9,
        );
        trace(
          canvas,
          Path()
            ..moveTo(40, 47)
            ..lineTo(40, 30)
            ..moveTo(31, 38)
            ..lineTo(40, 30)
            ..lineTo(49, 38),
          Paint()
            ..color = ice
            ..strokeWidth = 3.1
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
          5,
        );
      case Motif.waves:
      case Motif.sidebar:
        if (glow) {
          canvas.clipRect(Offset.zero & size);
          canvas.scale(size.width / 500, size.height / 300);
          final side = motif == Motif.sidebar;
          for (int i = 0; i < 24; i++) {
            final t = i / 23;
            final path = side
                ? (Path()
                    ..moveTo(-5, 111 + 23 * t)
                    ..cubicTo(145, 117, 200, 8 + 34 * t, 520, 66 - 12 * t))
                : (Path()
                    ..moveTo(-10, 155 + 31 * t)
                    ..cubicTo(
                      98,
                      89 + 97 * t,
                      189,
                      238 - 61 * t,
                      320,
                      196 - 7 * t,
                    )
                    ..cubicTo(
                      432,
                      208 + 33 * t,
                      439,
                      112 + 45 * t,
                      515,
                      112 + 4 * t,
                    ));
            final stroke = Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = i == 0 ? 1.4 : 1
              ..shader = LinearGradient(
                colors: [
                  blue.withValues(alpha: .01),
                  accent.withValues(alpha: i == 1 ? 0.35 : .052),
                  blue.withValues(alpha: side ? .053 : .006),
                  const Color(0xff139aff).withValues(alpha: side ? .032 : .092),
                  accent.withValues(alpha: .01),
                ],
              ).createShader(const Rect.fromLTWH(0, 0, 500, 300));
            if (i % 5 == 0) {
              stroke.strokeWidth = 18;
              stroke.maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
            }
            canvas.drawPath(path, stroke);
          }
          if (side) {
            final edge = Path()
              ..moveTo(-5, 270)
              ..cubicTo(190, 252, 238, 213, 510, 224);
            trace(
              canvas,
              edge,
              gradient(const Rect.fromLTWH(0, 200, 500, 70), [
                  blue.withValues(alpha: .05),
                  accent.withValues(alpha: .85),
                  blue.withValues(alpha: .08),
                ])
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6,
              6,
            );
            edge.cubicTo(300, 209, 239, 272, -5, 290);
            canvas.drawPath(
              edge,
              gradient(edge.getBounds(), [
                accent.withValues(alpha: .18),
                blue.withValues(alpha: .015),
              ]),
            );
          }
        }
      case Motif.devices:
      case Motif.laptop:
      case Motif.phone:
        final phone = motif == Motif.phone;
        final both = motif == Motif.devices;
        canvas.scale(
          size.width /
              (both
                  ? 142
                  : phone
                  ? 34
                  : 88),
          size.height /
              (both
                  ? 68
                  : phone
                  ? 64
                  : 56),
        );
        final frame = gradient(const Rect.fromLTWH(0, 0, 66, 58), [
          ice,
          accent,
          const Color(0xff466687),
          ice,
        ]);
        if (!phone) {
          canvas.save();
          if (both) canvas.translate(0, 12);
          device(canvas, const Rect.fromLTWH(10, 2, 68, 46), frame, both);
          final base = RRect.fromRectAndRadius(
            const Rect.fromLTWH(1, 48, 86, 6),
            const Radius.circular(4),
          );
          canvas.drawRRect(base, frame);
          canvas.drawLine(
            const Offset(35, 50),
            const Offset(53, 50),
            Paint()
              ..color = const Color(0xff192b4d)
              ..strokeWidth = 2,
          );
          canvas.restore();
        }
        if (phone || both) {
          if (both) canvas.translate(105, 2);
          device(canvas, const Rect.fromLTWH(1, 1, 32, 62), frame, both);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(11, 3, 12, 3),
              const Radius.circular(2),
            ),
            Paint()..color = const Color(0xff0a1626),
          );
        }
    }
    canvas.restore();
  }

  void device(Canvas canvas, Rect rect, Paint frame, bool dim) {
    final body = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    trace(canvas, Path()..addRRect(body), frame, 8);
    canvas.drawRRect(
      body.deflate(2.5),
      Paint()..color = const Color(0xff091523),
    );
    canvas.drawRRect(
      body.deflate(dim ? 3 : 4),
      gradient(
        rect,
        dim
            ? [
                accent.withValues(alpha: .4),
                const Color(0xff14263f),
                const Color(0xff126099),
              ]
            : [ice, blue, const Color(0xff2439ba), accent],
      ),
    );
  }
}
