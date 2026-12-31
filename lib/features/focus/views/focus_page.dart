import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../settings/providers/settings_controller.dart';
import '../../stats/providers/stats_controller.dart';
import '../../tasks/models/task.dart';
import '../../tasks/providers/task_controller.dart';
import '../../timer/models/pomodoro_phase.dart';
import '../../timer/providers/pomodoro_controller.dart';
import '../../timer/theme/phase_style.dart';
import 'lock_start_sheet.dart';
import 'session_page.dart';
import 'widgets/task_picker_sheet.dart';
import 'widgets/timer_dial.dart';

/// 计时页：FlClash 风格的仪表盘布局。
///
/// 顶部是页头，中间是一张「计时舞台」卡片（阶段切换 / 表盘 / 控制按钮），
/// 其余信息（任务卡、目标卡、今日足迹、今日建议）使用统一的 SoftCard 层级。
/// 宽屏下左右两栏，窄屏单栏。
class FocusPage extends StatelessWidget {
  const FocusPage({super.key, this.embedded = false});

  /// 作为「独立专注」工作台的子页嵌入时为 true：
  /// 隐藏本页的大标题页头，也不再额外套一层 SafeArea（由外层负责）。
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<PomodoroController>();
    final tasks = context.watch<TaskController>();
    final stats = context.watch<StatsController>();
    final settings = context.watch<SettingsController>().settings;
    final now = DateTime.now();
    final screenHeight = MediaQuery.sizeOf(context).height;
    final dialMax = screenHeight < 720
        ? 232.0
        : screenHeight < 800
        ? 258.0
        : screenHeight < 900
        ? 288.0
        : 312.0;
    final selected = tasks.taskById(timer.selectedTaskId);
    final goalProgress = settings.dailyGoalMinutes == 0
        ? 0.0
        : stats.todayMinutes / settings.dailyGoalMinutes;

    final content = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, embedded ? 4 : 14, 20, 110),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 780;
              final dialSize = wide
                  ? math.min(360.0, screenHeight * 0.46)
                  : dialMax;

              final header = _FocusHeader(
                now: now,
                sessionsToday: stats.todaySessions,
              );
              final stage = _TimerStage(
                timer: timer,
                rounds: settings.roundsPerLongBreak,
                taskTitle: selected?.title,
                maxSize: dialSize,
              );
              final taskCard = _FocusTaskCard(timer: timer, task: selected);
              final goalCard = _GoalCard(
                todayMinutes: stats.todayMinutes,
                todaySessions: stats.todaySessions,
                streak: stats.streak,
                goalMinutes: settings.dailyGoalMinutes,
                progress: goalProgress,
              );
              final todayCard = _TodayFocusCard(stats: stats, now: now);
              final tipCard = _FocusTipCard(phase: timer.phase);

              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!embedded) ...[header, const SizedBox(height: 14)],
                    stage,
                    const SizedBox(height: 12),
                    taskCard,
                    const SizedBox(height: 12),
                    goalCard,
                    const SizedBox(height: 12),
                    todayCard,
                    const SizedBox(height: 12),
                    tipCard,
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!embedded) ...[header, const SizedBox(height: 18)],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: stage),
                      const SizedBox(width: 18),
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            taskCard,
                            const SizedBox(height: 12),
                            goalCard,
                            const SizedBox(height: 12),
                            todayCard,
                            const SizedBox(height: 12),
                            tipCard,
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    if (embedded) return content;
    return SafeArea(bottom: false, child: content);
  }
}

/// 页头：品牌 / 日期 eyebrow + 大标题 + 今日番茄数。
class _FocusHeader extends StatelessWidget {
  const _FocusHeader({required this.now, required this.sessionsToday});

  final DateTime now;
  final int sessionsToday;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PageHeader(
      eyebrow: '落·番茄 · ${now.month}月${now.day}日 · 周${weekdayShort(now)}',
      title: '专注计时',
      subtitle: '选一颗任务，把注意力交给眼前这一颗番茄',
      trailing: InfoPill(
        icon: Icons.local_florist_rounded,
        label: '$sessionsToday 颗',
        color: scheme.primary,
      ),
    );
  }
}

/// 计时舞台：阶段切换 + 表盘 + 圆形控制按钮，统一放在一张卡片里。
class _TimerStage extends StatelessWidget {
  const _TimerStage({
    required this.timer,
    required this.rounds,
    required this.taskTitle,
    required this.maxSize,
  });

  final PomodoroController timer;
  final int rounds;
  final String? taskTitle;
  final double maxSize;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        children: [
          _PhaseSwitch(timer: timer),
          const SizedBox(height: 14),
          RepaintBoundary(
            child: TimerDial(
              phase: timer.phase,
              status: timer.status,
              progress: timer.progress,
              remainingLabel: timer.remainingLabel,
              roundNumber: timer.roundNumber,
              rounds: rounds,
              completedInCycle: timer.completedInCycle,
              taskTitle: taskTitle,
              maxSize: maxSize,
            ),
          ),
          const SizedBox(height: 12),
          _TimerControls(timer: timer),
        ],
      ),
    );
  }
}

/// 阶段切换：使用 AppSegmented 胶囊分段控件，保留「计时中不可切换」的提示。
class _PhaseSwitch extends StatelessWidget {
  const _PhaseSwitch({required this.timer});

  final PomodoroController timer;

  @override
  Widget build(BuildContext context) {
    final segments = <AppSegment<PomodoroPhase>>[
      for (final phase in PomodoroPhase.values)
        AppSegment<PomodoroPhase>(
          value: phase,
          label: phase.label,
          icon: visualsFor(phase).icon,
        ),
    ];
    return AppSegmented<PomodoroPhase>(
      segments: segments,
      selected: timer.phase,
      height: 40,
      onChanged: (phase) {
        if (timer.phase == phase) return;
        if (timer.isRunning) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text('先暂停，再切换阶段吧')));
          return;
        }
        timer.switchPhase(phase);
      },
    );
  }
}

class _TimerControls extends StatelessWidget {
  const _TimerControls({required this.timer});

  final PomodoroController timer;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final isRunning = timer.isRunning;
    final label = switch (timer.status) {
      PomodoroStatus.running =>
        timer.phase == PomodoroPhase.focus ? '正在专注，点按暂停' : '正在休息，点按暂停',
      PomodoroStatus.paused => '已暂停，继续加油',
      PomodoroStatus.idle =>
        timer.phase == PomodoroPhase.focus ? '点按开始，种下一颗番茄' : '点按开始休息',
    };

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleIconButton(
              icon: Icons.replay_rounded,
              tooltip: '重新开始这一阶段',
              size: 46,
              onPressed: () {
                HapticFeedback.selectionClick();
                timer.reset();
              },
            ),
            const SizedBox(width: 22),
            _PrimaryTimerButton(
              isRunning: isRunning,
              onTap: () {
                HapticFeedback.mediumImpact();
                if (timer.isRunning) {
                  timer.pause();
                } else {
                  launchFocusSession(context);
                }
              },
            ),
            const SizedBox(width: 22),
            CircleIconButton(
              icon: Icons.skip_next_rounded,
              tooltip: timer.phase == PomodoroPhase.focus ? '跳过这段专注' : '结束休息',
              size: 46,
              onPressed: () {
                HapticFeedback.selectionClick();
                timer.skip();
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            color: surfaces.faint,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 2),
        if (timer.isRunning)
          TextButton.icon(
            onPressed: () => launchFocusSession(context),
            icon: const Icon(Icons.open_in_full_rounded, size: 14),
            label: const Text('进入沉浸专注'),
          )
        else
          TextButton.icon(
            onPressed: () => showLockStartSheet(context),
            icon: const Icon(Icons.lock_clock_rounded, size: 14),
            label: const Text('锁机专注'),
          ),
      ],
    );
  }
}

/// 主按钮：主题色实心圆 + 主题色柔光，图标在播放 / 暂停之间淡入切换。
class _PrimaryTimerButton extends StatelessWidget {
  const _PrimaryTimerButton({required this.isRunning, required this.onTap});

  final bool isRunning;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: isRunning ? '暂停计时' : '开始计时',
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withValues(
                alpha: context.isDark ? 0.34 : 0.26,
              ),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: scheme.primary,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 78,
              height: 78,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey<bool>(isRunning),
                  size: 38,
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 今日足迹：最近三条专注记录。
class _TodayFocusCard extends StatelessWidget {
  const _TodayFocusCard({required this.stats, required this.now});

  final StatsController stats;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final sessions = stats.sessionsOn(now).take(3).toList(growable: false);
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: '今日足迹',
            subtitle: '${stats.todayMinutes} 分钟 · ${stats.todaySessions} 颗番茄',
            trailing: Icon(
              Icons.insights_rounded,
              size: 18,
              color: surfaces.faint,
            ),
          ),
          const SizedBox(height: 12),
          if (sessions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.local_florist_outlined,
                    size: 18,
                    color: surfaces.faint,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '今天还没有专注记录。选一颗任务，种下第一颗番茄。',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: surfaces.muted,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < sessions.length; i += 1) ...[
              Row(
                children: [
                  AppIconBox(
                    icon: Icons.timer_outlined,
                    size: 30,
                    iconSize: 15,
                    radius: 10,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      sessions[i].taskTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: context.onSurface),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    clockLabel(sessions[i].endedAt),
                    style: TextStyle(fontSize: 10.5, color: surfaces.faint),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '${sessions[i].minutes}′',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: surfaces.muted,
                    ),
                  ),
                ],
              ),
              if (i != sessions.length - 1)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Divider(
                    height: 1,
                    color: surfaces.border.withValues(alpha: 0.5),
                  ),
                ),
            ],
        ],
      ),
    );
  }
}

/// 今日建议：随当前阶段切换提醒。
class _FocusTipCard extends StatelessWidget {
  const _FocusTipCard({required this.phase});

  final PomodoroPhase phase;

  @override
  Widget build(BuildContext context) {
    final (title, text, icon) = switch (phase) {
      PomodoroPhase.focus => (
        '专注提示',
        '把手机翻个面。此刻只做一件事，剩下的等番茄落袋再说。',
        Icons.visibility_outlined,
      ),
      PomodoroPhase.shortBreak => (
        '小憩提示',
        '站起来伸个懒腰，看看六米以外的风景。',
        Icons.eco_outlined,
      ),
      PomodoroPhase.longBreak => (
        '长休息提示',
        '泡杯茶，让眼睛和大脑都真正离开屏幕一会儿。',
        Icons.nights_stay_outlined,
      ),
    };
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      color: surfaces.cardMuted.withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBox(
                icon: icon,
                size: 34,
                iconSize: 17,
                radius: 11,
                color: scheme.primary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '今日建议',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      style: TextStyle(fontSize: 11, color: surfaces.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: surfaces.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// 任务卡：当前绑定的待办，点击打开任务选择弹层。
class _FocusTaskCard extends StatelessWidget {
  const _FocusTaskCard({required this.timer, required this.task});

  final PomodoroController timer;
  final Task? task;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final currentTask = task;
    final tag = currentTask?.tag;
    final accent = tag == null ? context.primary : AppPalette.tag(tag);
    return SoftCard(
      padding: const EdgeInsets.all(16),
      onTap: () => showFocusTaskPicker(context),
      child: Row(
        children: [
          AppIconBox(
            icon: task == null
                ? Icons.add_task_rounded
                : Icons.local_florist_rounded,
            size: 42,
            iconSize: 20,
            radius: 14,
            color: accent,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task?.title ?? '选择要专注的任务',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                ),
                const SizedBox(height: 4),
                Text(
                  currentTask == null
                      ? '选一颗待办，让每颗番茄都有落处'
                      : (currentTask.hasTarget
                            ? '${currentTask.isHabit ? currentTask.scheduleLabel() : currentTask.kind.shortLabel} · ${currentTask.focusMinutes} 分钟/次 · ${currentTask.progressLabel(DateTime.now())}'
                            : '${currentTask.kind.shortLabel} · ${currentTask.focusMinutes} 分钟/次 · 已收获 ${currentTask.completedPomodoros} 颗番茄'),
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: surfaces.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (timer.isRunning)
            Tooltip(
              message: '专注中，暂停后可更换任务',
              child: Icon(
                Icons.lock_outline_rounded,
                size: 17,
                color: surfaces.faint,
              ),
            )
          else
            Icon(Icons.chevron_right_rounded, size: 20, color: surfaces.faint),
        ],
      ),
    );
  }
}

/// 目标卡：今日分钟数、目标进度、番茄与连续天数。
class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.todayMinutes,
    required this.todaySessions,
    required this.streak,
    required this.goalMinutes,
    required this.progress,
  });

  final int todayMinutes;
  final int todaySessions;
  final int streak;
  final int goalMinutes;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final done = todayMinutes >= goalMinutes;
    final remaining = math.max(0, goalMinutes - todayMinutes);
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: '今日专注',
            subtitle: done
                ? '今日目标达成，剩下的时间留一点给自己。'
                : '再专注 $remaining 分钟，就达成今日目标。',
            trailing: done
                ? const AppBadge(
                    label: '已达成',
                    icon: Icons.emoji_events_rounded,
                  )
                : null,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$todayMinutes',
                style: TextStyle(
                  fontSize: 32,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: context.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '/ $goalMinutes 分钟',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: surfaces.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SoftProgressBar(
            value: progress,
            height: 7,
            gradient: LinearGradient(
              colors: [scheme.primary, scheme.tertiary],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  icon: Icons.local_florist_rounded,
                  value: '$todaySessions',
                  label: '颗番茄',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  icon: Icons.local_fire_department_rounded,
                  value: '$streak',
                  label: '天连续',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surfaces.cardMuted.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: scheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      color: context.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(fontSize: 10.5, color: surfaces.muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
