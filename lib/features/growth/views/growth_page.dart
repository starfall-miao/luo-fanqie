import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/progress_ring.dart';
import '../../../shared/widgets/soft_card.dart';
import '../models/growth_item.dart';
import '../models/life_area.dart';
import '../providers/growth_controller.dart';

/// 成长页：今日习惯概览、人生领域筛选、全天习惯与目标/学习计划。
///
/// 视觉对齐 FlClash 改版：PageHeader + 大圆角卡片 + 胶囊筛选，
/// 所有颜色取自 Material 3 色板与 [AppPalette] 语义色。
class GrowthPage extends StatefulWidget {
  const GrowthPage({super.key});

  @override
  State<GrowthPage> createState() => _GrowthPageState();
}

class _GrowthPageState extends State<GrowthPage> {
  String? _areaFilter;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<GrowthController>();
    final areas = controller.areas;
    final activeArea =
        _areaFilter != null && areas.any((area) => area.name == _areaFilter)
        ? _areaFilter
        : null;
    final habits = controller.habits
        .where((item) => activeArea == null || item.area == activeArea)
        .toList(growable: false);
    final plans = controller.plans
        .where((item) => activeArea == null || item.area == activeArea)
        .toList(growable: false);
    final filtering = activeArea != null;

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
                PageHeader(
                  eyebrow: '成长',
                  title: '长期成长',
                  subtitle: '番茄 ToDo 管一颗番茄，这里管一整个阶段的自己。',
                  trailing: CircleIconButton(
                    icon: Icons.add_rounded,
                    tooltip: '添加成长项目',
                    size: 44,
                    filled: true,
                    onPressed: () => _addGrowth(context),
                  ),
                ),
                const SizedBox(height: 18),
                _TodayOverview(controller: controller),
                AppSectionHeader(
                  title: '人生领域',
                  subtitle: '把长期目标放回生活的不同部分',
                  icon: Icons.explore_rounded,
                  trailing: AppPillButton(
                    label: '添加领域',
                    icon: Icons.add_rounded,
                    onPressed: () => _addArea(context),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _AreaFilterRow(
                    areas: areas,
                    allCount: controller.items.length,
                    selected: activeArea,
                    countFor: controller.countInArea,
                    onSelected: (value) => setState(() => _areaFilter = value),
                  ),
                ),
                const SizedBox(height: 2),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final habitsSection = _HabitsSection(
                      habits: habits,
                      filtering: filtering,
                      checkedFor: (habit) =>
                          controller.isHabitCheckedToday(habit.id),
                      onToggle: (habit) => _toggleHabit(controller, habit),
                      onRemove: _confirmRemove,
                      onAdd: () => _addGrowth(
                        context,
                        initialType: GrowthType.habit,
                        initialArea: activeArea,
                      ),
                    );
                    final plansSection = _PlansSection(
                      plans: plans,
                      filtering: filtering,
                      onProgress: (plan) {
                        controller.addProgress(plan.id, 1);
                        HapticFeedback.selectionClick();
                      },
                      onRemove: _confirmRemove,
                      onAdd: () => _addGrowth(
                        context,
                        initialType: GrowthType.goal,
                        initialArea: activeArea,
                      ),
                    );
                    if (constraints.maxWidth < 900) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          habitsSection,
                          const SizedBox(height: 6),
                          plansSection,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: habitsSection),
                        const SizedBox(width: 16),
                        Expanded(child: plansSection),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _toggleHabit(GrowthController controller, GrowthItem habit) {
    if (controller.isHabitCheckedToday(habit.id)) {
      controller.uncheckHabitToday(habit.id);
      HapticFeedback.selectionClick();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('已撤销「${habit.title}」的今日打卡')),
        );
      return;
    }
    controller.checkInHabit(habit.id);
    HapticFeedback.mediumImpact();
    final streak = controller.habits
        .firstWhere((item) => item.id == habit.id, orElse: () => habit)
        .streak;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已打卡 · ${habit.title}（连续 $streak 天）'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => controller.uncheckHabitToday(habit.id),
          ),
        ),
      );
  }

  Future<void> _confirmRemove(GrowthItem item) async {
    final controller = context.read<GrowthController>();
    final confirmed = await showConfirmDialog(
      context,
      title: '移除「${item.title}」？',
      message: item.isHabit
          ? '将移除这个全天习惯，连续 ${item.streak} 天的记录也会一并清除。'
          : '将移除这个长期计划及其进度记录。',
      confirmText: '移除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    controller.remove(item.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已移除「${item.title}」'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => controller.add(item),
          ),
        ),
      );
  }

  Future<void> _addArea(BuildContext context) async {
    final controller = context.read<GrowthController>();
    final name = TextEditingController();
    final note = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('添加人生领域'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(hintText: '领域名称'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: note,
              decoration: const InputDecoration(hintText: '一句描述（可选）'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      controller.addArea(
        LifeArea(
          id: 'area-${DateTime.now().microsecondsSinceEpoch}',
          name: name.text.trim(),
          note: note.text.trim(),
          colorIndex: controller.areas.length,
        ),
      );
    }
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      name.dispose();
      note.dispose();
    });
  }

  Future<void> _addGrowth(
    BuildContext context, {
    GrowthType initialType = GrowthType.habit,
    String? initialArea,
  }) async {
    final controller = context.read<GrowthController>();
    final title = TextEditingController();
    final target = TextEditingController(text: '30');
    var type = initialType;
    final areas = controller.areas;
    final preferredArea =
        initialArea != null && areas.any((area) => area.name == initialArea)
        ? initialArea
        : null;
    String? areaName = preferredArea ?? (areas.isEmpty ? null : areas.first.name);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('添加成长项目'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<GrowthType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: '类型'),
                  items: [
                    for (final item in GrowthType.values)
                      DropdownMenuItem(value: item, child: Text(item.label)),
                  ],
                  onChanged: (value) {
                    if (value != null) setModalState(() => type = value);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: title,
                  decoration: const InputDecoration(hintText: '名称'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: areaName,
                  decoration: const InputDecoration(labelText: '人生领域'),
                  items: [
                    for (final area in controller.areas)
                      DropdownMenuItem(
                        value: area.name,
                        child: Text(area.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setModalState(() => areaName = value);
                    }
                  },
                ),
                if (type != GrowthType.habit) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: target,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: '目标量'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );
    if (result != true || title.text.trim().isEmpty) {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        title.dispose();
        target.dispose();
      });
      return;
    }
    final amount = int.tryParse(target.text.trim()) ?? 30;
    controller.add(
      GrowthItem(
        id: 'growth-${DateTime.now().microsecondsSinceEpoch}',
        title: title.text.trim(),
        type: type,
        area: areaName ?? '未分类',
        target: amount > 0 ? amount : 30,
        createdAt: DateTime.now(),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      title.dispose();
      target.dispose();
    });
    HapticFeedback.mediumImpact();
  }
}

/// 今日习惯概览：进度环 + 状态徽标 + 计划/领域小胶囊。
class _TodayOverview extends StatelessWidget {
  const _TodayOverview({required this.controller});

  final GrowthController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    final total = controller.todayHabits;
    final checked = controller.todayChecked;
    final ratio = total == 0 ? 0.0 : checked / total;
    final done = total > 0 && checked >= total;
    final badgeColor = done ? AppPalette.sage : null;

    return SoftCard(
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          ProgressRing(
            progress: ratio,
            size: 72,
            strokeWidth: 7,
            progressColor: done ? AppPalette.sage : scheme.primary,
            center: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$checked/$total',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '今日习惯',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppBadge(
                      label: total == 0
                          ? '待开始'
                          : (done ? '已完成' : '进行中'),
                      color: badgeColor,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  total == 0
                      ? '先添加一个全天习惯，从今天开始积累。'
                      : (done
                            ? '今天的习惯都打卡了，保持住。'
                            : '$checked 个已完成 · ${total - checked} 个待完成'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: surfaces.muted,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    InfoPill(
                      icon: Icons.flag_rounded,
                      label: '${controller.plans.length} 个长期计划',
                    ),
                    InfoPill(
                      icon: Icons.category_rounded,
                      label: '${controller.areas.length} 个人生领域',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 人生领域胶囊筛选：全部 + 每个领域及其项目计数，可横向滚动。
class _AreaFilterRow extends StatelessWidget {
  const _AreaFilterRow({
    required this.areas,
    required this.allCount,
    required this.selected,
    required this.countFor,
    required this.onSelected,
  });

  final List<LifeArea> areas;
  final int allCount;
  final String? selected;
  final int Function(String area) countFor;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _AreaPill(
            label: '全部',
            count: allCount,
            selected: selected == null,
            onTap: () => onSelected(null),
          ),
          for (final area in areas) ...[
            const SizedBox(width: 8),
            _AreaPill(
              label: area.name,
              count: countFor(area.name),
              dotColor: AppPalette.tag(area.name),
              selected: selected == area.name,
              onTap: () => onSelected(area.name),
            ),
          ],
        ],
      ),
    );
  }
}

class _AreaPill extends StatelessWidget {
  const _AreaPill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    final foreground = selected ? scheme.onPrimary : scheme.onSurface;
    return Material(
      color: selected ? scheme.primary : surfaces.cardMuted,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (selected) return;
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? scheme.onPrimary : dotColor,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.onPrimary.withValues(alpha: 0.18)
                      : surfaces.card,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  '$count',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: selected ? scheme.onPrimary : surfaces.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 全天习惯分区：空状态或分组列表。
class _HabitsSection extends StatelessWidget {
  const _HabitsSection({
    required this.habits,
    required this.filtering,
    required this.checkedFor,
    required this.onToggle,
    required this.onRemove,
    required this.onAdd,
  });

  final List<GrowthItem> habits;
  final bool filtering;
  final bool Function(GrowthItem habit) checkedFor;
  final ValueChanged<GrowthItem> onToggle;
  final ValueChanged<GrowthItem> onRemove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: '全天习惯',
          subtitle: '不绑番茄，也能每天打卡',
          icon: Icons.wb_sunny_rounded,
          trailing: AppBadge(label: '${habits.length} 项'),
        ),
        if (habits.isEmpty)
          SoftCard(
            radius: AppRadii.xl,
            padding: EdgeInsets.zero,
            child: EmptyState(
              title: filtering ? '这个领域还没有习惯' : '还没有全天习惯',
              message: filtering
                  ? '换一个领域看看，或为这里添加一个习惯。'
                  : '从喝水、拉伸、阅读十分钟开始，让每天有一点稳定的积累。',
              icon: const AppIconBox(
                icon: Icons.check_circle_outline_rounded,
                size: 44,
                iconSize: 23,
                radius: 15,
                color: AppPalette.sage,
              ),
              action: OutlinedButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('添加'),
              ),
            ),
          )
        else
          AppGroup(
            children: [
              for (final habit in habits)
                _HabitRow(
                  item: habit,
                  checked: checkedFor(habit),
                  onToggle: () => onToggle(habit),
                  onRemove: () => onRemove(habit),
                ),
            ],
          ),
      ],
    );
  }
}

/// 目标与学习分区：空状态或分组列表。
class _PlansSection extends StatelessWidget {
  const _PlansSection({
    required this.plans,
    required this.filtering,
    required this.onProgress,
    required this.onRemove,
    required this.onAdd,
  });

  final List<GrowthItem> plans;
  final bool filtering;
  final ValueChanged<GrowthItem> onProgress;
  final ValueChanged<GrowthItem> onRemove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: '目标与学习',
          subtitle: '阶段目标与学习计划',
          icon: Icons.flag_rounded,
          trailing: AppBadge(label: '${plans.length} 项'),
        ),
        if (plans.isEmpty)
          SoftCard(
            radius: AppRadii.xl,
            padding: EdgeInsets.zero,
            child: EmptyState(
              title: filtering ? '这个领域还没有目标' : '还没有长期目标或学习计划',
              message: filtering
                  ? '换一个领域看看，或为这里添加一个目标。'
                  : '给未来几个月定一个方向，拆成可以逐步推进的进度。',
              icon: const AppIconBox(
                icon: Icons.flag_outlined,
                size: 44,
                iconSize: 23,
                radius: 15,
                color: AppPalette.sky,
              ),
              action: OutlinedButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('添加'),
              ),
            ),
          )
        else
          AppGroup(
            children: [
              for (final plan in plans)
                _PlanRow(
                  item: plan,
                  onProgress: () => onProgress(plan),
                  onRemove: () => onRemove(plan),
                ),
            ],
          ),
      ],
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({
    required this.item,
    required this.checked,
    required this.onToggle,
    required this.onRemove,
  });

  final GrowthItem item;
  final bool checked;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            AppIconBox(
              icon: checked ? Icons.check_rounded : Icons.circle_outlined,
              color: checked ? AppPalette.sage : AppPalette.tag(item.area),
              size: 36,
              iconSize: 18,
              radius: 12,
              filled: checked,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (checked) ...[
                        const SizedBox(width: 8),
                        const AppBadge(
                          label: '已打卡',
                          color: AppPalette.sage,
                          icon: Icons.check_rounded,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.area} · 连续 ${item.streak} 天',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      color: surfaces.faint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            _MiniIconButton(
              icon: Icons.close_rounded,
              tooltip: '移除',
              onTap: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.item,
    required this.onProgress,
    required this.onRemove,
  });

  final GrowthItem item;
  final VoidCallback onProgress;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final isLearning = item.type == GrowthType.learning;
    final accent = isLearning ? AppPalette.sky : AppPalette.apricot;
    final percent = (item.ratio * 100).round();

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIconBox(
                icon: isLearning
                    ? Icons.menu_book_rounded
                    : Icons.flag_rounded,
                color: accent,
                size: 34,
                iconSize: 17,
                radius: 11,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.area} · '
                      '${item.progress.toStringAsFixed(0)}/${item.target}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: surfaces.faint,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _MiniIconButton(
                icon: Icons.add_rounded,
                tooltip: '增加进度',
                onTap: onProgress,
              ),
              const SizedBox(width: 2),
              _MiniIconButton(
                icon: Icons.close_rounded,
                tooltip: '移除',
                onTap: onRemove,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: SoftProgressBar(value: item.ratio, height: 6, color: accent),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              AppBadge(label: item.type.label, color: accent),
              const Spacer(),
              Text(
                '$percent%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: surfaces.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 行内小号圆形图标按钮，用于增加进度与移除。
class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: surfaces.cardMuted,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 17, color: surfaces.muted),
          ),
        ),
      ),
    );
  }
}
