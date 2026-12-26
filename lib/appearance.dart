import 'package:material_ui/material_ui.dart';

import 'artwork.dart';

const accents = {
  'cyan': ('Бирюзовый', Color(0xff32e4fa), Color(0xff006c82)),
  'blue': ('Синий', Color(0xff73acff), Color(0xff1751b9)),
  'purple': ('Фиолетовый', Color(0xffbc9bff), Color(0xff7139bb)),
  'mint': ('Мятный', Color(0xff54f2bb), Color(0xff00725a)),
  'amber': ('Янтарный', Color(0xffffbf57), Color(0xff955100)),
};

class Appearance {
  final bool dark, glow;
  final String accent;
  const Appearance(this.dark, this.accent, this.glow);

  Color get neon => (accents[accent] ?? accents['cyan']!).$2;
  Color get primary => dark ? neon : (accents[accent] ?? accents['cyan']!).$3;
  Color get ink => dark ? const Color(0xfff5f8ff) : const Color(0xff10263c);
  Color get muted => dark ? const Color(0xffb6cde2) : const Color(0xff475f77);
  Color get line => dark ? const Color(0xff284359) : const Color(0xffc7dae8);
  Color get base => dark ? const Color(0xff070e17) : const Color(0xffedf5fb);
  Color get rail => dark ? const Color(0xff0b1623) : const Color(0xfff6fbff);
  Color get ok => dark ? const Color(0xff28ee92) : const Color(0xff02754a);
  Color get chip => dark ? const Color(0xff1e3046) : const Color(0xffe3eef9);
  Color get surface => dark ? const Color(0xff122132) : Colors.white;

  ThemeData theme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: neon,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: primary,
          onPrimary: dark ? base : Colors.white,
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: muted,
          outlineVariant: line,
        );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      dividerColor: line,
      iconTheme: IconThemeData(color: muted),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: line,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: BorderSide(color: line),
        ),
      ),
    );
  }

  Widget art(Motif motif, [double? width, double? height]) =>
      Illustration(motif, neon, glow, width: width, height: height);

  BoxDecoration panel({
    bool selected = false,
    double radius = 18,
    bool bright = false,
  }) {
    final colors = dark
        ? [
            bright ? const Color(0xff1a2a3f) : const Color(0xff152337),
            bright ? const Color(0xff122435) : const Color(0xff0b1826),
          ]
        : [Colors.white, const Color(0xfff7fcff)];
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: selected ? primary : line,
        width: selected ? 1.3 : 1,
      ),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: selected
            ? [
                Color.alphaBlend(
                  primary.withValues(alpha: glow && dark ? 0.52 : .13),
                  colors[0],
                ),
                Color.alphaBlend(primary.withValues(alpha: .055), colors[1]),
                Color.alphaBlend(
                  primary.withValues(alpha: glow && dark ? 0.32 : .1),
                  colors[1],
                ),
              ]
            : colors,
      ),
      boxShadow: [
        if (glow && selected)
          BoxShadow(color: primary.withValues(alpha: .18), blurRadius: 18),
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.12 : .035),
          blurRadius: 13,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }
}

class DashedBorder extends CustomPainter {
  final Color color;
  const DashedBorder(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(15),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 12) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorder old) => old.color != color;
}
