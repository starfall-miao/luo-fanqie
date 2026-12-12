import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/decor/background_pattern.dart';
import '../../../shared/widgets/decor/decor_hero.dart';
import '../../../shared/widgets/progress_ring.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../focus/views/session_page.dart';
import '../../growth/providers/growth_controller.dart';
import '../../integration/services/target_app_service.dart';
import '../../settings/models/app_settings.dart';
import '../../settings/providers/settings_controller.dart';
import '../../stats/models/focus_session.dart';
import '../../stats/providers/stats_controller.dart';
import '../../timer/providers/pomodoro_controller.dart';

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.onOpenGrowth,
    required this.onOpenGuard,
    required this.onOpenFocus,
    required this.onOpenTasks,
  });

  final VoidCallback onOpenGrowth;
  final VoidCallback onOpenGuard;
  final VoidCallback onOpenFocus;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().settings;
    final growth = context.watch<GrowthController>();
    final stats = context.watch<StatsController>();
    final timer = context.watch<PomodoroController>();
    final now = DateTime.now();
    final standalone = settings.primaryMode == PrimaryMode.standalone;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecorHero(
                  eyebrow: '今日 · ${now.month}月${now.day}日',
                  title: '今天，先做最重要的一件事',
                  subtitle: standalone
                      ? '独立专注工作台 · 已连续专注 ${stats.streak} 天'
                      : '番茄 ToDo 增强工作台 · 已连续专注 ${stats.streak} 天',
                  accentIcon: standalone
                      ? Icons.timer_outlined
                      : Icons.local_fire_department_rounded,
                  pattern: BackgroundPattern.contours,
                  trailing: InfoPill(
                    icon: Icons.local_fire_department_rounded,
                    label: '${stats.streak} 天',
                  ),
                ),
                const SizedBox(height: 16),
                _FocusCard(
                  settings: settings,
                  stats: stats,
                  timer: timer,
                  onOpenFocus: onOpenFocus,
                  onOpenTasks: onOpenTasks,
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 700;
                    final growthCard = _GrowthCard(
                      growth: growth,
                      onOpenGrowth: onOpenGrowth,
                    );
                    final side = _SideColumn(
                      settings: settings,
                      showIntegration: !standalone,
                      onOpenGuard: onOpenGuard,
                    );
                    if (!wide) {
                      return Column(
                        children: [
                          growthCard,
                          const SizedBox(height: 14),
                          side,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: growthCard),
                        const SizedBox(width: 14),
                        Expanded(flex: 4, child: side),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                _WeekTrendCard(days: stats.lastNDays(7)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 首页视觉焦点：空闲时展示今日目标进度环 + 快速开始；
/// 计时中/暂停时展示实时倒计时环 + 暂停/继续/进入专注。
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
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;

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
      headline = goalReached ? '今日目标达成 🎉' : '今日目标';
      subline = goalReached
          ? '已专注 ${stats.todaySessions} 颗番茄，落落替你开心'
          : '已完成 ${stats.todaySessions} 颗番茄 · 连续 ${stats.streak} 天';
    }

    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          final ring = ProgressRing(
            progress: ringProgress,
            size: active ? 158 : 140,
            strokeWidth: 12,
            padding: 6,
            // 目标环平滑动画；倒计时环每秒高频刷新，关闭动画避免拖影。
            animate: !active,
            progressColor: active && timer.isPaused
                ? surfaces.muted
                : scheme.primary,
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ringCenter,
                  style: TextStyle(
                    fontSize: active ? 30 : 34,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: context.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ringUnit,
                  style: TextStyle(
                    fontSize: 11,
                    color: surfaces.muted,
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (active) ...[
                    _PhaseDots(
                      completed: timer.completedInCycle,
                      rounds: timer.roundsPerLongBreak,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Text(
                      headline,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                subline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: surfaces.muted),
              ),
              const SizedBox(height: 14),
              if (active) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      onPressed: timer.toggle,
                      icon: Icon(
                        timer.isRunning
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(timer.isRunning ? '暂停' : '继续'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: onOpenFocus,
                      child: const Text('进入专注'),
                    ),
                  ],
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: () => launchFocusSession(context),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('开始专注'),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton(
                      onPressed: onOpenFocus,
                      child: const Text('计时'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: onOpenTasks,
                      child: const Text('待办'),
                    ),
                  ],
                ),
              ],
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
              const SizedBox(height: 18),
              controls,
            ],
          );
        },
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
    final maxMinutes = days.fold<int>(0, (m, d) => math.max(m, d.minutes));
    final total = days.fold<int>(0, (sum, d) => sum + d.minutes);

    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('本周专注', style: Theme.of(context).textTheme.titleMedium),
              ),
              Text(
                '$total 分钟',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: surfaces.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < days.length; i++)
                Expanded(
                  child: _DayBar(
                    day: days[i],
                    maxMinutes: maxMinutes,
                    isToday: i == days.length - 1,
                  ),
                ),
            ],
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
  });

  final DayStat day;
  final int maxMinutes;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final ratio = maxMinutes <= 0 ? 0.0 : day.minutes / maxMinutes;
    const maxHeight = 56.0;
    final height = math.max(4.0, maxHeight * ratio);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: maxHeight,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              width: 16,
              height: height,
              decoration: BoxDecoration(
                color: isToday
                    ? scheme.primary
                    : (day.minutes > 0
                        ? scheme.primary.withValues(alpha: 0.35)
                        : surfaces.faint),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _WeekTrendCard._weekdayLabels[(day.date.weekday - 1) % 7],
          style: TextStyle(
            fontSize: 11,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
            color: isToday ? context.onSurface : surfaces.muted,
          ),
        ),
      ],
    );
  }
}

/// 当前轮次的番茄进度点（第 N / 共 M 颗）。
class _PhaseDots extends StatelessWidget {
  const _PhaseDots({required this.completed, required this.rounds});

  final int completed;
  final int rounds;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rounds; i += 1)
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < completed
                  ? scheme.primary
                  : scheme.primary.withValues(alpha: 0.18),
            ),
          ),
      ],
    );
  }
}

/// 今日习惯打卡网格：可点按的圆形勾选，替代原先寡淡的 CheckboxListTile。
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
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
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
              child: const Text('全部'),
            ),
          ),
          const SizedBox(height: 14),
          if (habits.isEmpty)
            Text(
              '番茄 ToDo 之外，也给生活留一点长期积累。',
              style: TextStyle(fontSize: 12, color: context.surfaces.muted),
            )
          else
            Wrap(
              spacing: 14,
              runSpacing: 16,
              children: [
                for (final habit in habits)
                  _HabitDot(
                    title: habit.title,
                    area: habit.area,
                    streak: habit.streak,
                    checked: habit.checkedToday,
                    onTap: () => growth.checkInHabit(habit.id),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _HabitDot extends StatelessWidget {
  const _HabitDot({
    required this.title,
    required this.area,
    required this.streak,
    required this.checked,
    required this.onTap,
  });

  final String title;
  final String area;
  final int streak;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final color = AppPalette.tag(area);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 76,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: checked
                    ? color.withValues(alpha: 0.9)
                    : color.withValues(alpha: 0.1),
                border: checked
                    ? null
                    : Border.all(
                        color: color.withValues(alpha: 0.45),
                        width: 1.5,
                      ),
              ),
              alignment: Alignment.center,
              child: checked
                  ? const Icon(Icons.check_rounded,
                      color: Colors.white, size: 26)
                  : Text(
                      title.isEmpty ? '' : title.substring(0, 1),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
            ),
            const SizedBox(height: 7),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: context.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '连续 $streak 天',
              style: TextStyle(
                fontSize: 10,
                color: checked ? color : surfaces.faint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideColumn extends StatelessWidget {
  const _SideColumn({
    required this.settings,
    required this.showIntegration,
    required this.onOpenGuard,
  });

  final AppSettings settings;
  final bool showIntegration;
  final VoidCallback onOpenGuard;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SectionTitle(
                title: '下一次锁机',
                subtitle: settings.autoLockEnabled
                    ? '${settings.autoLockHour.toString().padLeft(2, '0')}:${settings.autoLockMinute.toString().padLeft(2, '0')} · ${settings.autoLockMinutes} 分钟'
                    : '睡眠 / 重要时段锁机未开启',
                trailing: Icon(
                  Icons.lock_clock_rounded,
                  size: 18,
                  color: context.surfaces.faint,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: onOpenGuard,
                child: const Text('调整锁机计划'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (showIntegration)
          _IntegrationCard(onOpenGuard: onOpenGuard)
        else
          _StandaloneHint(onOpenGuard: onOpenGuard),
      ],
    );
  }
}

/// 独立模式下的提示卡：说明当前主模式，并提供切回联动守护的入口。
class _StandaloneHint extends StatelessWidget {
  const _StandaloneHint({required this.onOpenGuard});

  final VoidCallback onOpenGuard;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.timer_outlined,
                size: 18,
                color: context.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('独立工作台', style: Theme.of(context).textTheme.titleMedium),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '以落·番茄自带计时与待办为主。番茄 ToDo 联动与守护仍可在守护页使用。',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: context.surfaces.muted,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onOpenGuard, child: const Text('守护与联动')),
        ],
      ),
    );
  }
}

class _IntegrationCard extends StatelessWidget {
  const _IntegrationCard({required this.onOpenGuard});

  final VoidCallback onOpenGuard;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().settings;
    return FutureBuilder<TargetAppStatus>(
      future: const TargetAppService().inspect(
        packageName: settings.targetAppPackage,
        fallbackLabel: settings.targetAppLabel,
      ),
      builder: (context, snapshot) {
        final status = snapshot.data;
        final installed = status?.installed ?? false;
        return SoftCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppPalette.tomato.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.sync_alt_rounded,
                  color: AppPalette.tomato,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${status?.label ?? settings.targetAppLabel} 联动',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      installed ? '已检测到应用' : '未检测到应用',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.surfaces.muted,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: onOpenGuard,
                child: const Text('配置守护'),
              ),
            ],
          ),
        );
      },
    );
  }
}
