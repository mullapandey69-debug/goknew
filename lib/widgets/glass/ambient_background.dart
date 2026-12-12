/*
 *     Copyright (C) 2026 Shivek Upadhyay
 */

import 'package:material_ui/material_ui.dart';

/// Opaque base colour with soft, colourful light blobs. Every glass surface in
/// the app sits on top of this, which is what gives the frosted layers
/// something to refract.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    // Pure black keeps its OLED look: only a faint glow.
    final isPureBlack = isDark && colorScheme.surface == const Color(0xFF000000);
    final strength = isPureBlack ? 0.45 : 1.0;
    final primaryAlpha = (isDark ? 0.34 : 0.26) * strength;
    final tertiaryAlpha = (isDark ? 0.26 : 0.22) * strength;
    final secondaryAlpha = (isDark ? 0.22 : 0.20) * strength;

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: colorScheme.surface),
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _blob(
                const Alignment(-1, -0.85),
                1.15,
                colorScheme.primary.withValues(alpha: primaryAlpha),
              ),
              _blob(
                const Alignment(1.1, -0.05),
                0.95,
                colorScheme.tertiary.withValues(alpha: tertiaryAlpha),
              ),
              _blob(
                const Alignment(-0.5, 1.05),
                1.05,
                colorScheme.secondary.withValues(alpha: secondaryAlpha),
              ),
            ],
          ),
        ),
        child,
      ],
    );
  }

  Widget _blob(Alignment center, double radius, Color color) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: center,
          radius: radius,
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}
