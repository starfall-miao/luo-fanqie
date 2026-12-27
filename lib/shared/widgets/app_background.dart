import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../features/settings/providers/settings_controller.dart';
import 'decor/background_pattern.dart';

/// 全局背景：跟随种子色的柔和渐变 + 右上角一团主题色光晕，
/// 再叠加可选的矢量纹理。
///
/// 与旧实现相比：
/// - 不再解码 `sunset_ocean.jpg`，减少启动时的图片解码与每帧纹理采样；
/// - 渐变与光晕合并为一个 [CustomPainter]，并用 [RepaintBoundary] 隔离，
///   页面滚动时背景不会跟着重绘；
/// - 光晕只保留两团（右上主色、左下辅助色），降低低端机的 overdraw。
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final dark = context.isDark;
    // 只有切换纹理时这一层才会重建。
    final pattern = context.select<SettingsController, BackgroundPattern>(
      (controller) => controller.settings.backgroundPattern,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            isComplex: false,
            willChange: false,
            painter: _BackdropPainter(
              top: surfaces.canvasTop,
              bottom: surfaces.canvasBottom,
              primary: scheme.primary,
              tertiary: scheme.tertiary,
              dark: dark,
            ),
          ),
        ),
        if (pattern != BackgroundPattern.none)
          Positioned.fill(
            child: PatternBackdrop(
              pattern: pattern,
              color: scheme.primary,
              opacity: dark ? 0.85 : 0.7,
            ),
          ),
        child,
      ],
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({
    required this.top,
    required this.bottom,
    required this.primary,
    required this.tertiary,
    required this.dark,
  });

  final Color top;
  final Color bottom;
  final Color primary;
  final Color tertiary;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );

    // 右上角：主题色光晕。中心在屏幕外，避免形成生硬的圆形边界。
    final primaryCenter = Offset(size.width * 0.92, -size.height * 0.06);
    final primaryRadius = size.width * (0.85 + size.height / size.width * 0.15);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            primary.withValues(alpha: dark ? 0.24 : 0.16),
            primary.withValues(alpha: dark ? 0.08 : 0.05),
            primary.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(
          Rect.fromCircle(center: primaryCenter, radius: primaryRadius),
        ),
    );

    // 左下角：辅助色光斑，给纯色背景一点层次。
    final softCenter = Offset(-size.width * 0.05, size.height * 0.9);
    final softRadius = size.width * 0.7;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            tertiary.withValues(alpha: dark ? 0.14 : 0.08),
            tertiary.withValues(alpha: 0),
          ],
        ).createShader(
          Rect.fromCircle(center: softCenter, radius: softRadius),
        ),
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) {
    return oldDelegate.top != top ||
        oldDelegate.bottom != bottom ||
        oldDelegate.primary != primary ||
        oldDelegate.tertiary != tertiary ||
        oldDelegate.dark != dark;
  }
}
