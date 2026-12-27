import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/progress_ring.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../focus/views/session_page.dart';
import '../../growth/models/growth_item.dart';
import '../../growth/providers/growth_controller.dart';
import '../../integration/services/target_app_service.dart';
import '../../settings/models/app_settings.dart';
import '../../settings/providers/settings_controller.dart';
import '../../stats/models/focus_session.dart';
import '../../stats/providers/stats_controller.dart';
import '../../tasks/models/task.dart';
import '../../tasks/providers/task_controller.dart';
import '../../timer/providers/pomodoro_controller.dart';

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.onOpenGrowth,
    required this.onOpenGuard,
    required this.onOpenFocus,
    required this.onOpenTasks,
    this.onStartTask,
  });

  final VoidCallback onOpenGrowth;
  final VoidCallback onOpenGuard;
  final VoidCallback onOpenFocus;
  final VoidCallback onOpenTasks;

  /// 由外壳传入的统一专注入口；为空时退回到直接开始自由专注。
  final ValueChanged<Task>? onStartTask;

  Future<void> _startTask(BuildContext context, Task task) async {
    final handler = onStartTask;
    if (handler != null) {
      handler(task);
      return;
    }
    final timer = context.read<PomodoroController>();
    if (timer.isRunning) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('正在专注中，先暂停再切换待办')));
      return;
    }
    await launchFocusSession(context, task: task, resetPaused: true);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().settings;
    final growth = context.watch<GrowthController>();
    final stats = context.watch<StatsController>();
    final timer = context.watch<PomodoroController>();
    final tasks = context.watch<TaskController>();
    final now = DateTime.now();
    final standalone = settings.primaryMode == PrimaryMode.standalone;
    final nextTask = tasks.pending.isEmpty ? null : tasks.pending.first;
    final weekday = const ['一', '二', '三', '四', '五', '六', '日'][now.weekday - 1];

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 112),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 780;
                final header = PageHeader(
                  eyebrow: '今日 · ${now.month}月${now.day}日 · 周$weekday',
                  title: '今天，先做最重要的一件事',
                  subtitle: standalone
                      ? '独立专注工作台 · 已连续专注 ${stats.streak} 天'
                      : '番茄 ToDo 增强工作台 · 已连续专注 ${stats.streak} 天',
                  // 窄屏把连续天数让给标题，避免标题被挤压换行；
                  // 宽屏保留 FlClash 式右上角状态胶囊。
                  trailing: wide
                      ? InfoPill(
                          icon: Icons.local_fire_department_rounded,
                          label: '${stats.streak} 天',
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                );
                final hero = _FocusCard(
                  settings: settings,
                  stats: stats,
                  timer: timer,
                  onOpenFocus: onOpenFocus,
                  onOpenTasks: onOpenTasks,
                );
                final metrics = _TodayMetrics(stats: stats, tasks: tasks);
                final nextTaskCard = nextTask == null
                    ? _NoTaskCard(onOpenTasks: onOpenTasks)
                    : _NextTaskCard(
                        task: nextTask,
                        onStart: () => _startTask(context, nextTask),
                        onOpenTasks: onOpenTasks,
                      );
                final growthCard = _GrowthCard(
                  growth: growth,
                  onOpenGrowth: onOpenGrowth,
                );
                final trendCard = _WeekTrendCard(days: stats.lastNDays(7));
                final lockCard = _NextLockCard(
                  settings: settings,
                  onOpenGuard: onOpenGuard,
                );
                final integrationCard = _IntegrationCard(
                  settings: settings,
                  onOpenGuard: onOpenGuard,
                );

                if (wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                hero,
                                const SizedBox(height: 12),
                                metrics,
                                const SizedBox(height: 12),
                                nextTaskCard,
                                const SizedBox(height: 12),
                                growthCard,
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                trendCard,
                                const SizedBox(height: 12),
                                lockCard,
                                const SizedBox(height: 12),
                                integrationCard,
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      const _FooterQuote(),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 16),
                    hero,
                    const SizedBox(height: 12),
                    metrics,
                    const SizedBox(height: 12),
                    nextTaskCard,
                    const SizedBox(height: 12),
                    growthCard,
                    const SizedBox(height: 12),
                    trendCard,
                    const SizedBox(height: 12),
                    lockCard,
                    const SizedBox(height: 12),
                    integrationCard,
                    const SizedBox(height: 20),
                    const _FooterQuote(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 首页视觉焦点：空闲时展示今日目标进度环 + 快速开始；
/// 计时中 / 暂停时展示实时倒计时环 + 暂停 / 继续 / 进入专注。
class _FocusCard extends StatelessWidget {
  const _FocusCard({
    required this.settings,
    required this.stats,
    required this.timer,
    required this.onOpenFocus,
    required this.onOpenTasks,
  });

  final AppSettings settings;
  final StatsController stats;
  final PomodoroController timer;
  final VoidCallback onOpenFocus;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final active = timer.isRunning || timer.isPaused;
    final scheme = Theme.of(context).colorScheme;
    final dark = context.isDark;
    final heroColor = scheme.primaryContainer;
    final onHero = scheme.onPrimaryContainer;
    final softHero = Color.lerp(
      scheme.primaryContainer,
      scheme.surface,
      dark ? 0.38 : 0.46,
    )!;

    final double ringProgress;
    final String ringCenter;
    final String ringUnit;
    final String headline;
    final String subline;
    var goalReached = false;
    if (active) {
      ringProgress = timer.progress;
      ringCenter = timer.remainingLabel;
      ringUnit = timer.isFocus ? '本次专注' : '休息中';
      headline = timer.isRunning ? '专注进行中' : '已暂停';
      subline = timer.selectedTask?.title ?? '自由专注';
    } else {
      final goal = settings.dailyGoalMinutes;
      goalReached = goal > 0 && stats.todayMinutes >= goal;
      ringProgress = goal <= 0 ? 0 : stats.todayMinutes / goal;
      ringCenter = '${stats.todayMinutes}';
      ringUnit = '/ $goal 分钟';
      headline = goalReached ? '今日目标达成' : '今日目标';
      subline = goalReached
          ? '已专注 ${stats.todaySessions} 颗番茄，落落替你开心'
          : '已完成 ${stats.todaySessions} 颗番茄 · 连续 ${stats.streak} 天';
    }

    final outlinedHeroStyle = OutlinedButton.styleFrom(
      foregroundColor: onHero,
      side: BorderSide(color: onHero.withValues(alpha: 0.22)),
      minimumSize: const Size(0, 42),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    );

    return SoftCard(
      radius: AppRadii.dialog,
      padding: const EdgeInsets.all(18),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [heroColor, softHero],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          final ring = ProgressRing(
            progress: ringProgress,
            size: active ? 148 : 136,
            strokeWidth: 12,
            padding: 6,
            animate: !active,
            progressColor: timer.isPaused ? onHero.withValues(alpha: 0.45) : scheme.primary,
            trackColor: onHero.withValues(alpha: 0.14),
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    ringCenter,
                    style: TextStyle(
                      fontSize: active ? 28 : 33,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: onHero,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  ringUnit,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: onHero.withValues(alpha: 0.68),
                  ),
                ),
              ],
            ),
          );

          final controls = Column(
            crossAxisAlignment: wide
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                children: [
                  if (active)
                    _PhaseDots(
                      completed: timer.completedInCycle,
                      rounds: timer.roundsPerLongBreak,
                      color: onHero,
                    ),
                  Text(
                    headline,
                    style: TextStyle(
                      fontSize: 19,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: onHero,
                    ),
                  ),
                  if (goalReached)
                    AppBadge(
                      label: '目标达成',
                      icon: Icons.check_circle_rounded,
                      color: scheme.primary,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                subline,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: wide ? TextAlign.start : TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: onHero.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (active) ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                      ),
                      onPressed: timer.toggle,
                      icon: Icon(
                        timer.isRunning
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 19,
                      ),
                      label: Text(timer.isRunning ? '暂停' : '继续'),
                    ),
                    OutlinedButton(
                      style: outlinedHeroStyle,
                      onPressed: onOpenFocus,
                      child: const Text('进入专注'),
                    ),
                  ] else ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                      ),
                      onPressed: () => launchFocusSession(context),
                      icon: const Icon(Icons.play_arrow_rounded, size: 19),
                      label: const Text('开始专注'),
                    ),
                    OutlinedButton(
                      style: outlinedHeroStyle,
                      onPressed: onOpenFocus,
                      child: const Text('计时'),
                    ),
                    OutlinedButton(
                      style: outlinedHeroStyle,
                      onPressed: onOpenTasks,
                      child: const Text('待办'),
                    ),
                  ],
                ],
              ),
            ],
          );

          if (wide) {
            return Row(
              children: [
                ring,
                const SizedBox(width: 22),
                Expanded(child: controls),
              ],
            );
          }
          return Column(
            children: [
              ring,
              const SizedBox(height: 16),
              controls,
            ],
          );
        },
      ),
    );
  }
}

/// 当前轮次的番茄进度点（第 N / 共 M 颗）。
class _PhaseDots extends StatelessWidget {
  const _PhaseDots({
    required this.completed,
    required this.rounds,
    required this.color,
  });

  final int completed;
  final int rounds;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rounds; i += 1)
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < completed ? color : color.withValues(alpha: 0.2),
            ),
          ),
      ],
    );
  }
}

/// 今日三项小指标：一条卡片三列，窄屏也稳定不溢出。
class _TodayMetrics extends StatelessWidget {
  const _TodayMetrics({required this.stats, required this.tasks});

  final StatsController stats;
  final TaskController tasks;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final divider = Container(
      width: 1,
      height: 38,
      color: surfaces.border.withValues(alpha: 0.45),
    );
    return SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      radius: AppRadii.lg,
      child: Row(
        children: [
          Expanded(
            child: _MetricCell(
              icon: Icons.timer_outlined,
              label: '今日专注',
              value: '${stats.todayMinutes}',
              unit: '分钟',
              tint: scheme.primary,
            ),
          ),
          divider,
          Expanded(
            child: _MetricCell(
              icon: Icons.local_fire_department_outlined,
              label: '连续专注',
              value: '${stats.streak}',
              unit: '天',
              tint: scheme.tertiary,
            ),
          ),
          divider,
          Expanded(
            child: _MetricCell(
              icon: Icons.task_alt_rounded,
              label: '今日完成',
              value: '${tasks.completedTodayCount}',
              unit: '项',
              tint: AppPalette.sage,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: tint),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: surfaces.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          FittedBox(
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
                    fontSize: 23,
                    height: 1.05,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: context.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 3),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: surfaces.faint,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 下一件要紧事：取出待办里排在最前的一项，一键开始。
class _NextTaskCard extends StatelessWidget {
  const _NextTaskCard({
    required this.task,
    required this.onStart,
    required this.onOpenTasks,
  });

  final Task task;
  final VoidCallback onStart;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    final now = DateTime.now();
    final priorityColor = switch (task.priority) {
      TaskPriority.high => AppPalette.tomato,
      TaskPriority.medium => AppPalette.apricot,
      TaskPriority.low => AppPalette.sage,
    };
    final String progressText;
    final double progress;
    if (task.hasTarget) {
      progressText = '${task.periodLabel(now)} ${task.progressLabel(now)}';
      progress = task.progressRatio(now);
    } else {
      progressText =
          '${task.completedPomodoros}/${task.estimatedPomodoros} 颗番茄 · 约 ${task.focusMinutes} 分钟';
      progress = task.estimatedProgress;
    }
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBox(
                icon: Icons.bolt_rounded,
                size: 34,
                iconSize: 18,
                radius: 11,
                filled: true,
                color: scheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '下一件要紧事',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: surfaces.muted,
                  ),
                ),
              ),
              AppPillButton(label: '全部待办', onPressed: onOpenTasks),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            task.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppBadge(label: '${task.priority.label}优先', color: priorityColor),
              if (task.tag.trim().isNotEmpty) TagChip(label: task.tag, small: true),
              if (task.dueDate != null)
                Text(
                  task.isOverdue(now: now)
                      ? '已逾期'
                      : '${task.dueDate!.month}月${task.dueDate!.day}日',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: task.isOverdue(now: now)
                        ? AppPalette.tomato
                        : surfaces.faint,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SoftProgressBar(value: progress, height: 6),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  progressText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: surfaces.muted),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                ),
                onPressed: onStart,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('开始'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoTaskCard extends StatelessWidget {
  const _NoTaskCard({required this.onOpenTasks});

  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AppIconBox(
            icon: Icons.add_task_rounded,
            size: 38,
            radius: 12,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '今天还没有待办',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '先写下一件要做的事，再开始一颗番茄。',
                  style: TextStyle(fontSize: 11.5, color: surfaces.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppPillButton(label: '去添加', onPressed: onOpenTasks),
        ],
      ),
    );
  }
}

/// 今日习惯打卡：可点按的习惯胶囊，替代原先的圆形网格。
class _GrowthCard extends StatelessWidget {
  const _GrowthCard({required this.growth, required this.onOpenGrowth});

  final GrowthController growth;
  final VoidCallback onOpenGrowth;

  @override
  Widget build(BuildContext context) {
    final habits = growth.habits.take(6).toList();
    final checked = growth.todayChecked;
    final total = growth.todayHabits;
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: '今日成长',
            subtitle: total > 0
                ? '已打卡 $checked / $total 个全天习惯'
                : '还没有全天习惯',
            trailing: TextButton(
              onPressed: onOpenGrowth,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('全部'),
            ),
          ),
          const SizedBox(height: 10),
          if (habits.isEmpty)
            _EmptyGrowthHint(onOpenGrowth: onOpenGrowth)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final habit in habits)
                  _HabitChip(
                    habit: habit,
                    onTap: () => growth.checkInHabit(habit.id),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _EmptyGrowthHint extends StatelessWidget {
  const _EmptyGrowthHint({required this.onOpenGrowth});

  final VoidCallback onOpenGrowth;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surfaces.cardMuted.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          AppIconBox(
            icon: Icons.spa_outlined,
            size: 34,
            iconSize: 18,
            radius: 11,
            color: AppPalette.sage,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '番茄 ToDo 之外，也给生活留一点长期积累。',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: surfaces.muted,
              ),
            ),
          ),
          const SizedBox(width: 6),
          AppPillButton(
            label: '去添加',
            onPressed: onOpenGrowth,
          ),
        ],
      ),
    );
  }
}

class _HabitChip extends StatelessWidget {
  const _HabitChip({required this.habit, required this.onTap});

  final GrowthItem habit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final color = AppPalette.tag(habit.area);
    final checked = habit.checkedToday;
    return Material(
      color: checked
          ? color.withValues(alpha: context.isDark ? 0.22 : 0.12)
          : surfaces.cardMuted.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: checked ? color : color.withValues(alpha: 0.14),
                ),
                alignment: Alignment.center,
                child: checked
                    ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                    : Text(
                        habit.title.isEmpty ? '' : habit.title.substring(0, 1),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 112),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      habit.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      checked ? '已打卡 · 连续 ${habit.streak} 天' : '连续 ${habit.streak} 天',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: checked ? color : surfaces.faint,
                        fontWeight: checked ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 本周专注迷你趋势：7 根柱子对应近 7 天专注分钟数，今天高亮。
class _WeekTrendCard extends StatelessWidget {
  const _WeekTrendCard({required this.days});

  final List<DayStat> days;

  static const _weekdayLabels = <String>['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final maxMinutes = days.fold<int>(0, (m, d) => math.max(m, d.minutes));
    final total = days.fold<int>(0, (sum, d) => sum + d.minutes);
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: '本周专注',
            subtitle: '近 7 天每日专注分钟',
            trailing: Text(
              '$total 分钟',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 104,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < days.length; i += 1)
                  Expanded(
                    child: _DayBar(
                      day: days[i],
                      maxMinutes: maxMinutes,
                      isToday: i == days.length - 1,
                      label: _weekdayLabels[(days[i].date.weekday - 1) % 7],
                      track: surfaces.track,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.day,
    required this.maxMinutes,
    required this.isToday,
    required this.label,
    required this.track,
  });

  final DayStat day;
  final int maxMinutes;
  final bool isToday;
  final String label;
  final Color track;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final ratio = maxMinutes <= 0 ? 0.0 : day.minutes / maxMinutes;
    const maxHeight = 58.0;
    final height = math.max(4.0, maxHeight * ratio);
    return Tooltip(
      message: '${day.date.month}月${day.date.day}日 · ${day.minutes} 分钟',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            day.minutes > 0 ? '${day.minutes}' : '',
            maxLines: 1,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: isToday ? scheme.primary : surfaces.faint,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: 18,
            height: 4 + height,
            decoration: BoxDecoration(
              color: isToday
                  ? scheme.primary
                  : (day.minutes > 0
                      ? scheme.primary.withValues(alpha: 0.34)
                      : track),
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
              color: isToday ? context.onSurface : surfaces.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _NextLockCard extends StatelessWidget {
  const _NextLockCard({required this.settings, required this.onOpenGuard});

  final AppSettings settings;
  final VoidCallback onOpenGuard;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final hh = settings.autoLockHour.toString().padLeft(2, '0');
    final mm = settings.autoLockMinute.toString().padLeft(2, '0');
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          AppIconBox(
            icon: Icons.lock_clock_rounded,
            size: 38,
            iconSize: 19,
            radius: 12,
            color: settings.autoLockEnabled ? scheme.primary : surfaces.muted,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '下一次锁机',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  settings.autoLockEnabled
                      ? '每天 $hh:$mm · ${settings.autoLockMinutes} 分钟'
                      : '睡眠 / 重要时段锁机未开启',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: surfaces.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          AppPillButton(label: '调整', onPressed: onOpenGuard),
        ],
      ),
    );
  }
}

/// 番茄 ToDo 联动状态卡。Future 只创建一次，避免每次重建都重新检测。
class _IntegrationCard extends StatefulWidget {
  const _IntegrationCard({required this.settings, required this.onOpenGuard});

  final AppSettings settings;
  final VoidCallback onOpenGuard;

  @override
  State<_IntegrationCard> createState() => _IntegrationCardState();
}

class _IntegrationCardState extends State<_IntegrationCard> {
  late Future<TargetAppStatus> _future;

  @override
  void initState() {
    super.initState();
    _future = _inspect();
  }

  @override
  void didUpdateWidget(covariant _IntegrationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.targetAppPackage != widget.settings.targetAppPackage ||
        oldWidget.settings.targetAppLabel != widget.settings.targetAppLabel) {
      _future = _inspect();
    }
  }

  Future<TargetAppStatus> _inspect() async {
    final packageName = widget.settings.targetAppPackage;
    final label = widget.settings.targetAppLabel;
    try {
      // 不使用 Timer 超时（会在 Widget 测试结束时空挂 pending timer）；
      // 平台通道未返回期间先按「未检测到应用」展示，返回后自动刷新。
      return await const TargetAppService().inspect(
        packageName: packageName,
        fallbackLabel: label,
      );
    } catch (_) {
      return TargetAppStatus(
        packageName: packageName,
        label: label,
        installed: false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<TargetAppStatus>(
      future: _future,
      builder: (context, snapshot) {
        final status = snapshot.data;
        final waiting = snapshot.connectionState != ConnectionState.done;
        final installed = status?.installed ?? false;
        final ready = !waiting && installed;
        // 平台通道未返回时先按「未检测到」展示，避免界面长时间停在「检查中」；
        // 返回已安装后自动切换为「已就绪」。
        final label = installed ? '已就绪' : '未检测到应用';
        return SoftCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              AppIconBox(
                icon: Icons.sync_alt_rounded,
                size: 38,
                iconSize: 19,
                radius: 12,
                color: ready ? scheme.primary : surfaces.muted,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '番茄 ToDo 联动',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: waiting
                                ? surfaces.faint
                                : (ready
                                      ? AppPalette.sage
                                      : scheme.error),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: surfaces.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              AppPillButton(label: '配置', onPressed: widget.onOpenGuard),
            ],
          ),
        );
      },
    );
  }
}

class _FooterQuote extends StatelessWidget {
  const _FooterQuote();

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.eco_rounded, size: 13, color: surfaces.faint),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '种下的时间，终会发芽。',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.4,
                color: surfaces.faint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
