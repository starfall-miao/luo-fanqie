import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/progress_ring.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../settings/providers/settings_controller.dart';
import '../../stats/models/focus_session.dart';
import '../../stats/models/interruption_event.dart';
import '../../stats/providers/stats_controller.dart';
import '../../stats/services/app_usage_service.dart';
import 'app_usage_sheet.dart';
import 'widgets/focus_heatmap.dart';
import 'widgets/weekly_chart.dart';

enum _StatsRange { day, week, month, year }

extension on _StatsRange {
  String get label => switch (this) {
    _StatsRange.day => '日',
    _StatsRange.week => '周',
    _StatsRange.month => '月',
    _StatsRange.year => '年',
  };
}

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  _StatsRange _range = _StatsRange.week;

  @override
  Widget build(BuildContext context) {
    final stats = context.watch<StatsController>();
    final settings = context.watch<SettingsController>().settings;
    final now = DateTime.now();
    final weekMinutes = stats.currentWeek().fold<int>(
      0,
      (sum, day) => sum + day.minutes,
    );
    final last7 = stats.lastNDays(7);
    final heatmapDays = stats.heatmap(weeks: 12);
    final goal = settings.dailyGoalMinutes;
    final goalProgress = goal <= 0 ? 0.0 : stats.todayMinutes / goal;

    final header = PageHeader(
      eyebrow: '数据',
      title: '专注统计',
      subtitle: '专注时长、打断原因与应用使用。',
      trailing: InfoPill(
        icon: Icons.calendar_month_rounded,
        label: '${now.month}月',
      ),
    );
    final rangeTabs = AppSegmented<_StatsRange>(
      segments: const [
        AppSegment<_StatsRange>(value: _StatsRange.day, label: '日'),
        AppSegment<_StatsRange>(value: _StatsRange.week, label: '周'),
        AppSegment<_StatsRange>(value: _StatsRange.month, label: '月'),
        AppSegment<_StatsRange>(value: _StatsRange.year, label: '年'),
      ],
      selected: _range,
      onChanged: (range) => setState(() => _range = range),
    );
    final hero = _TodayHero(
      minutes: stats.todayMinutes,
      sessions: stats.todaySessions,
      streak: stats.streak,
      goal: goal,
      progress: goalProgress,
      now: now,
    );
    final strip = _StatStrip(
      streak: stats.streak,
      weekSessions: stats.weekSessions,
      totalMinutes: stats.totalMinutes,
    );
    final chartCard = _Section(
      title: '近 7 天',
      subtitle: '每天专注的分钟数',
      icon: Icons.bar_chart_rounded,
      trailing: _SectionTrailing('共 $weekMinutes 分钟'),
      padding: const EdgeInsets.fromLTRB(10, 14, 14, 8),
      child: WeeklyFocusChart(days: last7),
    );
    final heatmapCard = _Section(
      title: '专注热力',
      subtitle: '最近 12 周 · 每格是一天',
      icon: Icons.grid_view_rounded,
      trailing: _SectionTrailing('连续 ${stats.streak} 天'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: FocusHeatmap(days: heatmapDays),
    );
    final periodTable = _PeriodTable(stats: stats, range: _range, now: now);
    final recent = _RecentSessions(sessions: stats.recent(limit: 5));
    final interruptionCard = _InterruptionCard(
      stats: stats,
      range: _range,
      now: now,
    );
    final appUsageCard = _AppUsageCard(range: _range, now: now);

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;
                final tabs = Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 420 : double.infinity,
                    ),
                    child: rangeTabs,
                  ),
                );
                if (wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      const SizedBox(height: 14),
                      tabs,
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                hero,
                                const SizedBox(height: 12),
                                strip,
                                const SizedBox(height: 16),
                                chartCard,
                                const SizedBox(height: 16),
                                heatmapCard,
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                periodTable,
                                const SizedBox(height: 16),
                                recent,
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: interruptionCard),
                          const SizedBox(width: 18),
                          Expanded(flex: 6, child: appUsageCard),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const _FooterQuote(),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 14),
                    tabs,
                    const SizedBox(height: 14),
                    hero,
                    const SizedBox(height: 12),
                    strip,
                    const SizedBox(height: 16),
                    chartCard,
                    const SizedBox(height: 16),
                    periodTable,
                    const SizedBox(height: 16),
                    heatmapCard,
                    const SizedBox(height: 16),
                    recent,
                    const SizedBox(height: 16),
                    interruptionCard,
                    const SizedBox(height: 16),
                    appUsageCard,
                    const SizedBox(height: 18),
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

/// 「卡片外的分区标题 + SoftCard 内容」的统一封装。
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.all(14),
    required this.child,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppSectionHeader(
          title: title,
          subtitle: subtitle,
          icon: icon,
          trailing: trailing,
        ),
        SoftCard(padding: padding, child: child),
      ],
    );
  }
}

/// 分区标题右侧的小号主题色信息。
class _SectionTrailing extends StatelessWidget {
  const _SectionTrailing(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 140),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.end,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _RangeRow {
  const _RangeRow({
    required this.label,
    required this.detail,
    required this.sessions,
    required this.minutes,
  });

  final String label;
  final String detail;
  final int sessions;
  final int minutes;
}

class _PeriodTable extends StatelessWidget {
  const _PeriodTable({
    required this.stats,
    required this.range,
    required this.now,
  });

  final StatsController stats;
  final _StatsRange range;
  final DateTime now;

  List<_RangeRow> _rows() {
    switch (range) {
      case _StatsRange.day:
        final sessions = stats.sessionsOn(now);
        if (sessions.isEmpty) {
          return const [
            _RangeRow(label: '今天', detail: '还没有专注记录', sessions: 0, minutes: 0),
          ];
        }
        return [
          for (final session in sessions)
            _RangeRow(
              label: clockLabel(session.endedAt),
              detail: session.taskTitle,
              sessions: 1,
              minutes: session.minutes,
            ),
        ];
      case _StatsRange.week:
        const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
        final week = stats.currentWeek();
        return [
          for (var i = 0; i < week.length; i += 1)
            _RangeRow(
              label: weekdays[i],
              detail: '${week[i].date.month}/${week[i].date.day}',
              sessions: week[i].sessions,
              minutes: week[i].minutes,
            ),
        ];
      case _StatsRange.month:
        final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
        final rows = <_RangeRow>[];
        for (var startDay = 1; startDay <= daysInMonth; startDay += 7) {
          final endDay = math.min(startDay + 6, daysInMonth);
          final start = DateTime(now.year, now.month, startDay);
          final end = DateTime(now.year, now.month, endDay + 1);
          final sessions = stats.sessionsBetween(start, end);
          rows.add(
            _RangeRow(
              label: startDay == endDay ? '$startDay日' : '$startDay–$endDay日',
              detail: '${now.month}月第${rows.length + 1}周',
              sessions: sessions.length,
              minutes: sessions.fold<int>(0, (sum, s) => sum + s.minutes),
            ),
          );
        }
        return rows;
      case _StatsRange.year:
        return [
          for (var month = 1; month <= 12; month += 1)
            _RangeRow(
              label: '$month月',
              detail: '${now.year}',
              sessions: stats
                  .sessionsBetween(
                    DateTime(now.year, month, 1),
                    DateTime(now.year, month + 1, 1),
                  )
                  .length,
              minutes: stats
                  .sessionsBetween(
                    DateTime(now.year, month, 1),
                    DateTime(now.year, month + 1, 1),
                  )
                  .fold<int>(0, (sum, s) => sum + s.minutes),
            ),
        ];
    }
  }

  String get _title => '${range.label}统计表';

  String get _subtitle => switch (range) {
    _StatsRange.day => '${now.month}月${now.day}日 · 今日专注',
    _StatsRange.week => '本周一至周日',
    _StatsRange.month => '${now.year}年${now.month}月 · 按周汇总',
    _StatsRange.year => '${now.year}年 · 按月汇总',
  };

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final rows = _rows();
    final totalSessions = rows.fold<int>(0, (sum, row) => sum + row.sessions);
    final totalMinutes = rows.fold<int>(0, (sum, row) => sum + row.minutes);
    final allEmpty = rows.every((row) => row.minutes == 0);

    final header = AppSectionHeader(
      title: _title,
      subtitle: _subtitle,
      icon: Icons.stacked_line_chart_rounded,
      trailing: _SectionTrailing('$totalSessions 颗 · $totalMinutes 分钟'),
    );

    if (allEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: EmptyState(
              icon: Icon(Icons.insights_rounded, size: 38, color: scheme.primary),
              title: '这个周期还没有专注记录',
              message: '去专注页种下第一颗番茄，这里就会长出曲线。',
            ),
          ),
        ],
      );
    }

    final maxMinutes = rows.fold<int>(
      0,
      (max, row) => math.max(max, row.minutes),
    );
    final maxY = maxMinutes <= 60
        ? 60.0
        : (maxMinutes * 1.25 / 30).ceil() * 30.0;
    final labelStep = rows.length <= 6 ? 1 : (rows.length / 5).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        SoftCard(
          padding: const EdgeInsets.fromLTRB(8, 16, 16, 10),
          child: SizedBox(
            height: 188,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (rows.length - 1).clamp(1, 999).toDouble(),
                minY: 0,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 3,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: surfaces.border.withValues(alpha: 0.5),
                    strokeWidth: 1,
                    dashArray: const [4, 5],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: maxY / 3,
                      getTitlesWidget: (value, meta) {
                        if (value <= 0) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          space: 5,
                          child: Text(
                            '${value.toInt()}',
                            style: TextStyle(
                              fontSize: 9.5,
                              color: surfaces.faint,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= rows.length) {
                          return const SizedBox.shrink();
                        }
                        if (index % labelStep != 0 &&
                            index != rows.length - 1) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 8,
                          child: Text(
                            rows[index].label,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: surfaces.muted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.inverseSurface,
                    tooltipBorderRadius: BorderRadius.circular(10),
                    getTooltipItems: (spots) => [
                      for (final spot in spots)
                        LineTooltipItem(
                          '${rows[spot.x.toInt()].label} · ${spot.y.toInt()} 分钟',
                          TextStyle(
                            color: scheme.onInverseSurface,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < rows.length; i += 1)
                        FlSpot(i.toDouble(), rows[i].minutes.toDouble()),
                    ],
                    isCurved: true,
                    curveSmoothness: 0.3,
                    preventCurveOverShooting: true,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    color: scheme.primary,
                    dotData: FlDotData(
                      show: rows.length <= 12,
                      getDotPainter: (spot, percent, barData, index) =>
                          FlDotCirclePainter(
                            radius: 3,
                            color: scheme.primary,
                            strokeWidth: 2,
                            strokeColor: surfaces.card,
                          ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          scheme.primary.withValues(alpha: 0.24),
                          scheme.primary.withValues(alpha: 0.01),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutCubic,
            ),
          ),
        ),
      ],
    );
  }
}

class _InterruptionCard extends StatelessWidget {
  const _InterruptionCard({
    required this.stats,
    required this.range,
    required this.now,
  });

  final StatsController stats;
  final _StatsRange range;
  final DateTime now;

  (DateTime, DateTime) get _bounds {
    final startOfToday = startOfDay(now);
    return switch (range) {
      _StatsRange.day => (startOfToday, addDays(startOfToday, 1)),
      _StatsRange.week => (startOfWeek(now), addDays(startOfWeek(now), 7)),
      _StatsRange.month => (
        DateTime(now.year, now.month, 1),
        DateTime(now.year, now.month + 1, 1),
      ),
      _StatsRange.year => (
        DateTime(now.year, 1, 1),
        DateTime(now.year + 1, 1, 1),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (start, end) = _bounds;
    final events = stats.interruptionsBetween(start, end);
    final grouped = <String, List<InterruptionEvent>>{};
    for (final event in events) {
      grouped.putIfAbsent(event.reason, () => []).add(event);
    }
    final entries = grouped.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppSectionHeader(
          title: '打断原因',
          subtitle: '${range.label}统计 · 共 ${events.length} 次',
          icon: Icons.pause_circle_outline_rounded,
        ),
        if (entries.isEmpty)
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: EmptyState(
              icon: Icon(
                Icons.self_improvement_rounded,
                size: 38,
                color: scheme.primary,
              ),
              title: '这段时间没有被主动打断',
              message: '保持专注的节奏，落落为你骄傲。',
            ),
          )
        else
          AppGroup(
            padding: const EdgeInsets.symmetric(vertical: 4),
            children: [
              for (final entry in entries)
                _ReasonRow(
                  reason: entry.key,
                  count: entry.value.length,
                  total: events.length,
                ),
            ],
          ),
      ],
    );
  }
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    required this.reason,
    required this.count,
    required this.total,
  });

  final String reason;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final ratio = total <= 0 ? 0.0 : count / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          AppIconBox(
            icon: Icons.pause_circle_outline_rounded,
            size: 34,
            iconSize: 17,
            radius: 11,
            color: scheme.tertiary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        reason,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$count 次',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: surfaces.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SoftProgressBar(
                  value: ratio,
                  height: 5,
                  color: scheme.tertiary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AppUsageCard extends StatefulWidget {
  const _AppUsageCard({required this.range, required this.now});

  final _StatsRange range;
  final DateTime now;

  @override
  State<_AppUsageCard> createState() => _AppUsageCardState();
}

class _AppUsageCardState extends State<_AppUsageCard> {
  static const _service = AppUsageService();
  bool? _hasAccess;
  Future<List<AppUsageEntry>>? _query;
  bool _loadingAccess = true;

  @override
  void initState() {
    super.initState();
    _loadAccess();
  }

  @override
  void didUpdateWidget(covariant _AppUsageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.range != widget.range) {
      _refreshQuery();
    }
  }

  (DateTime, DateTime) get _bounds {
    final startOfToday = startOfDay(widget.now);
    return switch (widget.range) {
      _StatsRange.day => (startOfToday, addDays(startOfToday, 1)),
      _StatsRange.week => (
        startOfWeek(widget.now),
        addDays(startOfWeek(widget.now), 7),
      ),
      _StatsRange.month => (
        DateTime(widget.now.year, widget.now.month, 1),
        DateTime(widget.now.year, widget.now.month + 1, 1),
      ),
      _StatsRange.year => (
        DateTime(widget.now.year, 1, 1),
        DateTime(widget.now.year + 1, 1, 1),
      ),
    };
  }

  Future<void> _loadAccess() async {
    final access = await _service.hasAccess();
    if (!mounted) return;
    setState(() {
      _hasAccess = access;
      _loadingAccess = false;
    });
    if (access) _refreshQuery();
  }

  void _refreshQuery() {
    if (_hasAccess != true) return;
    final (start, end) = _bounds;
    setState(() {
      _query = _service.query(start: start, end: end);
    });
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final supported = _service.supported;
    final Widget body;
    if (!supported) {
      body = SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: EmptyState(
          icon: Icon(
            Icons.phone_android_rounded,
            size: 38,
            color: scheme.primary,
          ),
          title: '仅 Android 支持',
          message: 'iOS、桌面与 Web 不提供跨应用使用统计。',
        ),
      );
    } else if (_loadingAccess) {
      body = SoftCard(
        padding: const EdgeInsets.all(16),
        child: Text(
          '正在检查使用情况访问…',
          style: TextStyle(fontSize: 12, color: surfaces.muted),
        ),
      );
    } else if (_hasAccess != true) {
      body = SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: EmptyState(
          icon: Icon(
            Icons.verified_user_outlined,
            size: 38,
            color: scheme.primary,
          ),
          title: '需要「使用情况访问」权限',
          message:
              '需要你在系统设置中授予「使用情况访问」权限，才能统计专注之外打开了哪些 App。应用不会读取屏幕内容。',
          action: OutlinedButton.icon(
            onPressed: () async {
              await _service.openAccessSettings();
              if (mounted) await _loadAccess();
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('去系统设置'),
          ),
        ),
      );
    } else {
      body = FutureBuilder<List<AppUsageEntry>>(
        future: _query,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return SoftCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                '正在读取使用情况…',
                style: TextStyle(fontSize: 12, color: surfaces.muted),
              ),
            );
          }
          final entries = (snapshot.data ?? const <AppUsageEntry>[])
              .take(5)
              .toList();
          if (entries.isEmpty) {
            return SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: EmptyState(
                icon: Icon(
                  Icons.apps_outage_rounded,
                  size: 38,
                  color: scheme.primary,
                ),
                title: '这个周期还没有应用使用记录',
                message: 'Android 的使用情况通常需要间隔一段时间才会汇总。',
              ),
            );
          }
          final maxMinutes = entries.first.minutes;
          return SoftCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Column(
              children: [
                for (var i = 0; i < entries.length; i += 1) ...[
                  _AppUsageRow(
                    entry: entries[i],
                    ratio: maxMinutes <= 0
                        ? 0.0
                        : entries[i].minutes / maxMinutes,
                  ),
                  if (i != entries.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppSectionHeader(
          title: '应用使用',
          subtitle: supported
              ? 'Android 系统使用情况 · ${widget.range.label}'
              : '仅 Android 支持',
          icon: Icons.apps_rounded,
          trailing: supported
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_hasAccess == true) ...[
                      AppPillButton(
                        label: '全部应用',
                        onPressed: () {
                          final (start, end) = _bounds;
                          showAppUsageDetails(
                            context,
                            start: start,
                            end: end,
                            label: widget.range.label,
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                    CircleIconButton(
                      icon: Icons.refresh_rounded,
                      onPressed: _loadingAccess ? null : _loadAccess,
                      tooltip: '刷新使用情况',
                      size: 32,
                    ),
                  ],
                )
              : null,
        ),
        body,
      ],
    );
  }
}

class _AppUsageRow extends StatelessWidget {
  const _AppUsageRow({required this.entry, required this.ratio});

  final AppUsageEntry entry;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                entry.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${entry.minutes} 分钟',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: surfaces.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SoftProgressBar(value: ratio, height: 5, color: scheme.primary),
      ],
    );
  }
}

/// 今日概览 Hero：主题 primaryContainer 渐变 + ProgressRing。
/// 只使用当前主题色板，深浅色与纯黑模式下都保持可读。
class _TodayHero extends StatelessWidget {
  const _TodayHero({
    required this.minutes,
    required this.sessions,
    required this.streak,
    required this.goal,
    required this.progress,
    required this.now,
  });

  final int minutes;
  final int sessions;
  final int streak;
  final int goal;
  final double progress;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = context.isDark;
    final onHero = scheme.onPrimaryContainer;
    final softHero = Color.lerp(
      scheme.primaryContainer,
      scheme.surface,
      dark ? 0.38 : 0.46,
    )!;
    final clamped = progress.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();
    final goalReached = goal > 0 && minutes >= goal;
    final remaining = goal <= 0 ? 0 : math.max(0, goal - minutes);
    final String status;
    if (goal <= 0) {
      status = '还没有设置今日目标。';
    } else if (goalReached) {
      status = '今日目标达成，给自己一点奖励吧。';
    } else {
      status = '距离今日目标还差 $remaining 分钟';
    }

    final ring = ProgressRing(
      progress: clamped,
      size: 124,
      strokeWidth: 10,
      padding: 4,
      progressColor: onHero,
      trackColor: onHero.withValues(alpha: 0.14),
      center: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$minutes',
              style: TextStyle(
                fontSize: 30,
                height: 1.05,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: onHero,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '分钟',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: onHero.withValues(alpha: 0.66),
            ),
          ),
        ],
      ),
    );

    return SoftCard(
      radius: AppRadii.dialog,
      padding: const EdgeInsets.all(18),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [scheme.primaryContainer, softHero],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 430;
          final details = Column(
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
                  Text(
                    '今日专注',
                    style: TextStyle(
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: onHero,
                    ),
                  ),
                  AppBadge(
                    label: '完成 $percent%',
                    icon: Icons.track_changes_rounded,
                    color: onHero,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${now.month}月${now.day}日 · $status',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: wide ? TextAlign.start : TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: onHero.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                children: [
                  AppBadge(
                    label: '$sessions 颗番茄',
                    icon: Icons.local_florist_rounded,
                    color: onHero,
                  ),
                  AppBadge(
                    label: '连续 $streak 天',
                    icon: Icons.local_fire_department_rounded,
                    color: onHero,
                  ),
                  AppBadge(
                    label: '目标 $goal 分钟',
                    icon: Icons.flag_rounded,
                    color: onHero,
                  ),
                ],
              ),
            ],
          );
          if (wide) {
            return Row(
              children: [
                ring,
                const SizedBox(width: 20),
                Expanded(child: details),
              ],
            );
          }
          return Column(
            children: [
              ring,
              const SizedBox(height: 14),
              details,
            ],
          );
        },
      ),
    );
  }
}

/// 三项累计指标：连续专注 / 本周番茄 / 累计专注。
class _StatStrip extends StatelessWidget {
  const _StatStrip({
    required this.streak,
    required this.weekSessions,
    required this.totalMinutes,
  });

  final int streak;
  final int weekSessions;
  final int totalMinutes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tiles = <Widget>[
      AppMetricTile(
        label: '连续专注',
        value: '$streak',
        unit: '天',
        icon: Icons.local_fire_department_rounded,
        accent: scheme.primary,
      ),
      AppMetricTile(
        label: '本周番茄',
        value: '$weekSessions',
        unit: '颗',
        icon: Icons.local_florist_rounded,
        accent: scheme.tertiary,
      ),
      AppMetricTile(
        label: '累计专注',
        value: compactMinutes(totalMinutes),
        unit: compactMinutesUnit(totalMinutes),
        icon: Icons.hourglass_bottom_rounded,
        accent: scheme.secondary,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: tiles[0]),
                  const SizedBox(width: 10),
                  Expanded(child: tiles[1]),
                ],
              ),
              const SizedBox(height: 10),
              Row(children: [Expanded(child: tiles[2])]),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: tiles[0]),
            const SizedBox(width: 10),
            Expanded(child: tiles[1]),
            const SizedBox(width: 10),
            Expanded(child: tiles[2]),
          ],
        );
      },
    );
  }
}

class _RecentSessions extends StatelessWidget {
  const _RecentSessions({required this.sessions});

  final List<FocusSession> sessions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppSectionHeader(
          title: '最近记录',
          subtitle: '一颗一颗，都算数',
          icon: Icons.history_rounded,
          trailing: sessions.isEmpty ? null : _SectionTrailing('${sessions.length} 条'),
        ),
        if (sessions.isEmpty)
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: EmptyState(
              icon: Icon(
                Icons.local_florist_rounded,
                size: 38,
                color: scheme.primary,
              ),
              title: '还没有专注记录',
              message: '去专注页，种下今天的第一颗番茄吧。',
            ),
          )
        else
          AppGroup(
            padding: const EdgeInsets.symmetric(vertical: 4),
            children: [
              for (final session in sessions) _SessionRow(session: session),
            ],
          ),
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session});

  final FocusSession session;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(
        children: [
          AppIconBox(
            icon: Icons.local_florist_rounded,
            size: 36,
            iconSize: 17,
            radius: 12,
            color: scheme.primary,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.taskTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${relativeDayLabel(session.endedAt)} ${clockLabel(session.endedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: surfaces.faint),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${session.minutes}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: context.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 2),
          Text('分钟', style: TextStyle(fontSize: 9.5, color: surfaces.faint)),
        ],
      ),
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
