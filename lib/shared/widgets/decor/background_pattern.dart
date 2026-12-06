import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 全局背景装饰纹理。全部用 [CustomPainter] 现画，不引入任何图片资源，
/// 因此对安装包体积零影响，也能跟随主题色自动适配明暗。
enum BackgroundPattern {
  none,
  dots,
  grid,
  contours,
  arcs,
  diagonal,
  bokeh;

  String get label => switch (this) {
    BackgroundPattern.none => '纯净',
    BackgroundPattern.dots => '圆点',
    BackgroundPattern.grid => '方格',
    BackgroundPattern.contours => '等高线',
    BackgroundPattern.arcs => '同心弧',
    BackgroundPattern.diagonal => '斜纹',
    BackgroundPattern.bokeh => '光斑',
  };

  IconData get icon => switch (this) {
    BackgroundPattern.none => Icons.do_not_disturb_on_outlined,
    BackgroundPattern.dots => Icons.grain_rounded,
    BackgroundPattern.grid => Icons.grid_on_rounded,
    BackgroundPattern.contours => Icons.waves_rounded,
    BackgroundPattern.arcs => Icons.radio_button_checked_rounded,
    BackgroundPattern.diagonal => Icons.texture_rounded,
    BackgroundPattern.bokeh => Icons.blur_circular_rounded,
  };

  /// 循环切换到下一个纹理，用于"点一下换一个"的快捷交互。
  BackgroundPattern get next {
    final values = BackgroundPattern.values;
    final i = values.indexOf(this);
    return values[(i + 1) % values.length];
  }
}

/// 把纹理铺满父级，只负责"画"，不响应手势，也不参与命中测试。
class PatternBackdrop extends StatelessWidget {
  const PatternBackdrop({
    super.key,
    required this.pattern,
    required this.color,
    this.opacity = 1,
  });

  final BackgroundPattern pattern;
  final Color color;

  /// 总体强度系数，1 表示使用每种纹理各自的默认观感，0 表示完全不可见。
  final double opacity;

  @override
  Widget build(BuildContext context) {
    if (pattern == BackgroundPattern.none || opacity <= 0) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _PatternPainter(
            pattern: pattern,
            color: color,
            opacity: opacity.clamp(0, 1),
          ),
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter({
    required this.pattern,
    required this.color,
    required this.opacity,
  });

  final BackgroundPattern pattern;
  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (pattern) {
      case BackgroundPattern.none:
        break;
      case BackgroundPattern.dots:
        _paintDots(canvas, size);
      case BackgroundPattern.grid:
        _paintGrid(canvas, size);
      case BackgroundPattern.contours:
        _paintContours(canvas, size);
      case BackgroundPattern.arcs:
        _paintArcs(canvas, size);
      case BackgroundPattern.diagonal:
        _paintDiagonal(canvas, size);
      case BackgroundPattern.bokeh:
        _paintBokeh(canvas, size);
    }
  }

  /// 以右上角为焦点做亮度衰减，让圆点阵像被一束光扫过，
  /// 比均匀圆点更有层次，也更"设计感"。
  void _paintDots(Canvas canvas, Size size) {
    const spacing = 22.0;
    const baseRadius = 1.25;
    final focus = Offset(size.width, 0);
    final maxDistance = focus.distance;
    final paint = Paint()..style = PaintingStyle.fill;
    for (var y = spacing / 2; y < size.height + spacing; y += spacing) {
      for (var x = spacing / 2; x < size.width + spacing; x += spacing) {
        final distance = (Offset(x, y) - focus).distance / maxDistance;
        final falloff = (1 - distance).clamp(0.0, 1.0);
        final radius =
            baseRadius * (0.45 + 0.55 * falloff);
        final alpha = 0.10 + 0.16 * falloff;
        paint.color = color.withValues(alpha: alpha * opacity);
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    const spacing = 30.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = color.withValues(alpha: 0.07 * opacity);
    for (var x = 0.0; x <= size.width + spacing; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height + spacing; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  /// 用正弦叠加出柔和起伏的横向曲线，模拟地形等高线。
  void _paintContours(Canvas canvas, Size size) {
    const rowSpacing = 30.0;
    const amplitude = 7.0;
    const wavelength = 150.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.09 * opacity);
    var rowIndex = 0;
    for (var y = -rowSpacing; y < size.height + rowSpacing; y += rowSpacing) {
      final phase = rowIndex * 0.55;
      final path = Path();
      for (var x = -wavelength; x <= size.width + wavelength; x += 8) {
        final dy =
            y +
            amplitude * math.sin((x / wavelength) * 2 * math.pi + phase) +
            amplitude * 0.35 * math.sin((x / (wavelength * 0.5)) * 2 * math.pi);
        if (x == -wavelength) {
          path.moveTo(x, dy);
        } else {
          path.lineTo(x, dy);
        }
      }
      canvas.drawPath(path, paint);
      rowIndex += 1;
    }
  }

  /// 从右上角发散的同心圆弧，营造"落日涟漪"的指向感。
  void _paintArcs(Canvas canvas, Size size) {
    const step = 38.0;
    final center = Offset(size.width * 0.92, -size.height * 0.08);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.08 * opacity);
    final maxRadius =
        Offset(size.width, size.height).distance + step;
    for (var radius = step; radius <= maxRadius; radius += step) {
      canvas.drawCircle(center, radius, paint);
    }
  }

  void _paintDiagonal(Canvas canvas, Size size) {
    const spacing = 26.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.06 * opacity);
    final extent = size.width + size.height;
    for (var d = -size.height; d <= extent; d += spacing) {
      canvas.drawLine(Offset(d, 0), Offset(d + size.height, size.height), paint);
    }
  }

  /// 固定随机种子的柔焦光斑，确定性绘制，不会每帧抖动。
  void _paintBokeh(Canvas canvas, Size size) {
    final random = math.Random(11);
    final fill = Paint()..style = PaintingStyle.fill;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 26; i += 1) {
      final center = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      final radius = 10 + random.nextDouble() * 34;
      final alpha = 0.035 + random.nextDouble() * 0.05;
      fill.color = color.withValues(alpha: alpha * opacity);
      canvas.drawCircle(center, radius, fill);
      ring.color = color.withValues(alpha: alpha * 1.4 * opacity);
      canvas.drawCircle(center, radius, ring);
    }
  }

  @override
  bool shouldRepaint(_PatternPainter oldDelegate) {
    return oldDelegate.pattern != pattern ||
        oldDelegate.color != color ||
        oldDelegate.opacity != opacity;
  }
}
