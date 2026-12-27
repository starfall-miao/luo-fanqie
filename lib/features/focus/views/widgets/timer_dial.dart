import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../timer/models/pomodoro_phase.dart';

/// 计时表盘。
///
/// 视觉全部来自 Material 3 色板：底色使用 `primaryContainer`，进度弧与刻度
/// 使用当前阶段对应的主题色（专注 primary / 小憩 tertiary / 长休息 secondary）。
/// 构造签名保持不变，计时页与沉浸页共用。
///
/// 性能：表盘绘制隔离在 [RepaintBoundary] 中，只有进度变化时才重绘；
/// 每秒钟的进度用短缓动追上，弧线不会跳变或抖动。
class TimerDial extends StatelessWidget {
  const TimerDial({
    super.key,
    required this.phase,
    required this.status,
    required this.progress,
    required this.remainingLabel,
    required this.roundNumber,
    required this.rounds,
    required this.completedInCycle,
    required this.taskTitle,
    this.maxSize = 318,
  });

  final PomodoroPhase phase;
  final PomodoroStatus status;
  final double progress;
  final String remainingLabel;
  final int roundNumber;
  final int rounds;
  final int completedInCycle;
  final String? taskTitle;
  final double maxSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _accentFor(scheme, phase);
    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaWidth = MediaQuery.sizeOf(context).width;
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : mediaWidth - 64;
        final size = math.min(
          math.min(available, mediaWidth - 64),
          maxSize,
        );
        final timeSize = size * 0.185;
        return Center(
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: progress),
                      duration: const Duration(milliseconds: 480),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) => CustomPaint(
                        painter: _DialPainter(
                          progress: value,
                          accent: accent,
                          containerColor: scheme.primaryContainer,
                          onContainerColor: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: size * 0.19),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _PhaseBadge(
                          phase: phase,
                          status: status,
                          accent: accent,
                        ),
                      ),
                      SizedBox(height: size * 0.045),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          remainingLabel,
                          style: TextStyle(
                            fontSize: timeSize,
                            height: 1,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 11),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _RoundDots(
                          rounds: rounds,
                          completed: completedInCycle,
                          accent: accent,
                          idle: status == PomodoroStatus.idle,
                          inactiveColor: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        taskTitle ?? phase.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: scheme.onPrimaryContainer.withValues(
                            alpha: 0.74,
                          ),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (phase == PomodoroPhase.focus) ...[
                        const SizedBox(height: 3),
                        Text(
                          '第 $roundNumber 颗 / 共 $rounds 颗',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: scheme.onPrimaryContainer.withValues(
                              alpha: 0.56,
                            ),
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 每个阶段对应的主题强调色，深浅色与种子色自动适配。
Color _accentFor(ColorScheme scheme, PomodoroPhase phase) => switch (phase) {
  PomodoroPhase.focus => scheme.primary,
  PomodoroPhase.shortBreak => scheme.tertiary,
  PomodoroPhase.longBreak => scheme.secondary,
};

IconData _iconFor(PomodoroPhase phase) => switch (phase) {
  PomodoroPhase.focus => Icons.local_fire_department_rounded,
  PomodoroPhase.shortBreak => Icons.eco_rounded,
  PomodoroPhase.longBreak => Icons.nights_stay_rounded,
};

class _PhaseBadge extends StatelessWidget {
  const _PhaseBadge({
    required this.phase,
    required this.status,
    required this.accent,
  });

  final PomodoroPhase phase;
  final PomodoroStatus status;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = switch (status) {
      PomodoroStatus.running => phase == PomodoroPhase.focus ? '专注中' : '休息中',
      PomodoroStatus.paused => '已暂停',
      PomodoroStatus.idle => phase == PomodoroPhase.focus ? '准备专注' : '休息一下',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: context.isDark ? 0.28 : 0.12),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_iconFor(phase), size: 12, color: accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.2,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w600,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundDots extends StatelessWidget {
  const _RoundDots({
    required this.rounds,
    required this.completed,
    required this.accent,
    required this.idle,
    required this.inactiveColor,
  });

  final int rounds;
  final int completed;
  final Color accent;
  final bool idle;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rounds; i += 1)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            width: i < completed ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              color: i < completed
                  ? accent
                  : (i == completed && !idle
                        ? accent.withValues(alpha: 0.45)
                        : inactiveColor.withValues(alpha: 0.28)),
            ),
          ),
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.progress,
    required this.accent,
    required this.containerColor,
    required this.onContainerColor,
  });

  final double progress;
  final Color accent;
  final Color containerColor;
  final Color onContainerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2 - 4;
    final ringRadius = outerRadius - 22;
    final ringWidth = size.width * 0.045;
    final clamped = progress.clamp(0.0, 1.0);
    final discRect = Rect.fromCircle(center: center, radius: outerRadius);

    // 表盘底盘：primaryContainer 上的柔和径向渐变，制造 FlClash 式分层。
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.2,
          colors: [
            Color.lerp(containerColor, onContainerColor, 0.07) ??
                containerColor,
            containerColor,
          ],
        ).createShader(discRect),
    );
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = onContainerColor.withValues(alpha: 0.10),
    );

    // 60 格刻度：经过的刻度被点亮，Paint 复用避免每帧重复分配。
    final tickPaint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i += 1) {
      final angle = -math.pi / 2 + (2 * math.pi * i / 60);
      final isMajor = i % 5 == 0;
      final active = i / 60 <= clamped + 0.0001;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final start = center + direction * (outerRadius - 9);
      final end = center + direction * (outerRadius - (isMajor ? 1.5 : 4));
      tickPaint
        ..color = active
            ? accent.withValues(alpha: 0.9)
            : onContainerColor.withValues(alpha: isMajor ? 0.38 : 0.20)
        ..strokeWidth = isMajor ? 1.7 : 1.1;
      canvas.drawLine(start, end, tickPaint);
    }

    final ringRect = Rect.fromCircle(center: center, radius: ringRadius);
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = ringWidth;

    // 轨道。
    canvas.drawArc(
      ringRect,
      0,
      math.pi * 2,
      false,
      strokePaint..color = onContainerColor.withValues(alpha: 0.14),
    );

    if (clamped <= 0) {
      _drawKnob(canvas, center + Offset(0, -ringRadius), ringWidth);
      return;
    }

    const startAngle = -math.pi / 2;
    final sweep = math.pi * 2 * clamped;
    // 先画一圈宽一点的半透明弧作为柔光（不用模糊滤镜，省 GPU）。
    canvas.drawArc(
      ringRect,
      startAngle,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = ringWidth * 1.6
        ..color = accent.withValues(alpha: 0.22),
    );
    canvas.drawArc(
      ringRect,
      startAngle,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = ringWidth
        ..color = accent,
    );

    final endAngle = startAngle + sweep;
    final endPoint =
        center + Offset(math.cos(endAngle), math.sin(endAngle)) * ringRadius;
    _drawKnob(canvas, endPoint, ringWidth);
  }

  /// 进度末端的圆点：主题色外圈 + primaryContainer 内芯。
  void _drawKnob(Canvas canvas, Offset position, double ringWidth) {
    final dotRadius = ringWidth * 0.62;
    canvas.drawCircle(
      position,
      dotRadius + 2.2,
      Paint()..color = accent,
    );
    canvas.drawCircle(
      position,
      dotRadius,
      Paint()..color = containerColor,
    );
  }

  @override
  bool shouldRepaint(covariant _DialPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.containerColor != containerColor ||
      oldDelegate.onContainerColor != onContainerColor;
}
