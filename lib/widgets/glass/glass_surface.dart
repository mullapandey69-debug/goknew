/*
 *     Copyright (C) 2026 Shivek Upadhyay
 */

import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// A frosted, translucent "liquid glass" panel: backdrop blur, a lit gradient
/// fill, a specular edge highlight and a soft drop shadow for depth.
///
/// Use [blur] = 0 for list rows: they keep the glass look without paying for a
/// backdrop filter on every row.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.blur = 24,
    this.padding,
    this.shadow = true,
    this.tint,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final EdgeInsetsGeometry? padding;
  final bool shadow;

  /// Optional colour mixed into the glass (e.g. the primary colour).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    final radius = borderRadius.resolve(Directionality.of(context));

    final underlay = (tint ?? colorScheme.surface).withValues(
      alpha: isDark ? 0.42 : 0.32,
    );
    final topFill = Color.alphaBlend(
      Colors.white.withValues(alpha: isDark ? 0.13 : 0.55),
      underlay,
    );
    final bottomFill = Color.alphaBlend(
      Colors.white.withValues(alpha: isDark ? 0.04 : 0.28),
      underlay,
    );

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [topFill, bottomFill],
        ),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    content = CustomPaint(
      foregroundPainter: _GlassEdgePainter(radius: radius, isDark: isDark),
      child: content,
    );

    if (blur > 0) {
      content = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: content,
      );
    }

    content = ClipRRect(borderRadius: radius, child: content);

    if (shadow) {
      content = CustomPaint(
        painter: _GlassShadowPainter(radius: radius, isDark: isDark),
        child: content,
      );
    }

    return content;
  }
}

class _GlassShadowPainter extends CustomPainter {
  const _GlassShadowPainter({required this.radius, required this.isDark});

  final BorderRadius radius;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = radius.toRRect(Offset.zero & size);
    // Draw only outside the glass so the shadow never muddies the panel.
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(80)),
      Path()..addRRect(rrect),
    );
    canvas
      ..save()
      ..clipPath(outside)
      ..drawRRect(
        rrect.shift(const Offset(0, 8)),
        Paint()
          ..color = Colors.black.withValues(alpha: isDark ? 0.34 : 0.14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlassShadowPainter old) =>
      old.radius != radius || old.isDark != isDark;
}

class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter({required this.radius, required this.isDark});

  final BorderRadius radius;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect).deflate(0.5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.50 : 0.95),
          Colors.white.withValues(alpha: isDark ? 0.06 : 0.25),
          Colors.white.withValues(alpha: isDark ? 0.22 : 0.60),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_GlassEdgePainter old) =>
      old.radius != radius || old.isDark != isDark;
}
