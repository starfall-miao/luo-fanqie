import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// 环形进度仪表。用于今日目标、数据概览等需要"一眼看到比例"的位置。
///
/// 纯 [CustomPainter] 绘制，进度弧带圆角端点，中心可放任意内容（通常是大号数字）。
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.progress,
    required this.size,
    required this.strokeWidth,
    required this.center,
    this.trackColor,
    this.progressColor,
    this.padding = 0,
  });

  /// 进度比例，0~1，超出会自动夹取。
  final double progress;

  /// 外径。
  final double size;

  /// 圆环线宽。
  final double strokeWidth;

  /// 圆环中心的内容（大号数字、标签等）。
  final Widget center;

  final Color? trackColor;
  final Color? progressColor;

  /// 中心内容与圆环内缘的额外留白。
  final double padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    final clamped = progress.clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _RingPainter(
              progress: clamped,
              strokeWidth: strokeWidth,
              trackColor: trackColor ?? surfaces.track,
              progressColor: progressColor ?? scheme.primary,
            ),
          ),
          // 中心可用直径 = 外径 - 两侧线宽 - 额外留白。
          SizedBox(
            width: math.max(0, size - strokeWidth * 2 - padding),
            height: math.max(0, size - strokeWidth * 2 - padding),
            child: Center(child: center),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.trackColor,
    required this.progressColor,
  });

  final double progress;
  final double strokeWidth;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    final progressPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = progressColor;
    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(rect, startAngle, sweepAngle, false, progressPaint);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor;
  }
}
