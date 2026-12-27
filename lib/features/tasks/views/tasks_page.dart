import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../timer/providers/pomodoro_controller.dart';
import '../models/task.dart';
import '../providers/task_controller.dart';
import 'widgets/task_editor_sheet.dart';

enum _TaskFilter { all, pending, completed }

Color _priorityColor(TaskPriority priority) => switch (priority) {
  TaskPriority.high => AppPalette.tomato,
  TaskPriority.medium => AppPalette.apricot,
  TaskPriority.low => AppPalette.sage,
};

Color _kindColor(TaskKind kind) => switch (kind) {
  TaskKind.pomodoro => AppPalette.tomato,
  TaskKind.goal => AppPalette.apricot,
  TaskKind.habit => AppPalette.sage,
};

IconData _kindIcon(TaskKind kind) => switch (kind) {
  TaskKind.pomodoro => Icons.timer_outlined,
  TaskKind.goal => Icons.flag_outlined,
  TaskKind.habit => Icons.eco_outlined,
};

class TasksPage extends StatefulWidget {
  const TasksPage({super.key, this.onStartFocus});

  final ValueChanged<Task>? onStartFocus;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = <String>{};
  _TaskFilter _filter = _TaskFilter.all;
  bool _selectionMode = false;
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _enterSelection(String id) {
    HapticFeedback.mediumImpact();
    setState(() {
      _selectionMode = true;
      _selectedIds.add(id);
    });
  }

  void _toggleSelected(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
      if (_selectedIds.isEmpty) _selectionMode = false;
    });
  }

  void _selectAll(List<Task> visible) {
    setState(() {
      _selectedIds.addAll(visible.map((task) => task.id));
    });
  }

  void _toggleSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      if (_searching) {
        _searching = false;
        _query = '';
        _searchController.clear();
      } else {
        _searching = true;
      }
    });
  }

  void _clearQuery() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _completeSelected(TaskController controller) {
    for (final id in _selectedIds) {
      final task = controller.taskById(id);
      if (task != null && !task.done) controller.toggleDone(id);
    }
    HapticFeedback.mediumImpact();
    final count = _selectedIds.length;
    _exitSelection();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已收下 $count 颗待办')));
  }

  Future<void> _deleteSelected(TaskController controller) async {
    final count = _selectedIds.length;
    final confirmed = await showConfirmDialog(
      context,
      title: '删除选中的待办？',
      message: '将移除 $count 个待办，可用下方的撤销恢复。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final removed = <Task>[];
    for (final id in _selectedIds.toList()) {
      final task = controller.remove(id);
      if (task != null) removed.add(task);
    }
    _exitSelection();
    if (removed.isEmpty) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已移除 ${removed.length} 个待办'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () {
              for (final task in removed.reversed) {
                controller.insert(task);
              }
            },
          ),
        ),
      );
  }

  Widget _buildTile(
    BuildContext context,
    Task task,
    String? selectedTaskId,
  ) {
    return _TaskTile(
      task: task,
      selected: task.id == selectedTaskId,
      selectionMode: _selectionMode,
      selectedForSelection: _selectedIds.contains(task.id),
      onTap: _selectionMode
          ? () => _toggleSelected(task.id)
          : () => showTaskEditor(context, task: task),
      onLongPress: () => _enterSelection(task.id),
      onToggleSelection: () => _toggleSelected(task.id),
      onStart: widget.onStartFocus == null || _selectionMode
          ? null
          : () => widget.onStartFocus!(task),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TaskController>();
    final selectedTaskId = context.select<PomodoroController, String?>(
      (timer) => timer.selectedTaskId,
    );
    final tasks = controller.sorted;
    final completedCount = tasks.length - controller.pendingCount;
    final filtered = switch (_filter) {
      _TaskFilter.all => tasks,
      _TaskFilter.pending => tasks.where((task) => !task.done).toList(),
      _TaskFilter.completed => tasks.where((task) => task.done).toList(),
    };
    final query = _query.trim().toLowerCase();
    final visible = query.isEmpty
        ? filtered
        : filtered
              .where(
                (task) =>
                    task.title.toLowerCase().contains(query) ||
                    task.tag.toLowerCase().contains(query) ||
                    task.notes.toLowerCase().contains(query),
              )
              .toList();

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  eyebrow: '任务',
                  title: '待办清单',
                  subtitle: '今天要推进的事，一件一件完成。',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (tasks.isNotEmpty || _selectionMode)
                        CircleIconButton(
                          icon: _selectionMode
                              ? Icons.close_rounded
                              : Icons.checklist_rounded,
                          tooltip: _selectionMode ? '退出多选' : '多选',
                          size: 42,
                          onPressed: _selectionMode
                              ? _exitSelection
                              : () => setState(() {
                                  _selectionMode = true;
                                  _selectedIds.clear();
                                }),
                        ),
                      const SizedBox(width: 8),
                      CircleIconButton(
                        icon: Icons.add_rounded,
                        tooltip: '新建任务',
                        size: 48,
                        filled: true,
                        onPressed: () => showTaskEditor(context),
                      ),
                    ],
                  ),
                ),
                if (_selectionMode) ...[
                  const SizedBox(height: 14),
                  _SelectionBar(
                    selectedCount: _selectedIds.length,
                    totalCount: visible.length,
                    onSelectAll: () => _selectAll(visible),
                    onComplete: () => _completeSelected(controller),
                    onDelete: () => _deleteSelected(controller),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: AppMetricTile(
                        label: '进行中',
                        value: '${controller.pendingCount}',
                        unit: '项',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppMetricTile(
                        label: '预计番茄',
                        value: '${controller.pendingEstimatedPomodoros}',
                        unit: '颗',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppMetricTile(
                        label: '今日完成',
                        value: '${controller.completedTodayCount}',
                        unit: '项',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: AppSegmented<_TaskFilter>(
                        segments: [
                          AppSegment(
                            value: _TaskFilter.all,
                            label: '全部 ${tasks.length}',
                          ),
                          AppSegment(
                            value: _TaskFilter.pending,
                            label: '待办 ${controller.pendingCount}',
                          ),
                          AppSegment(
                            value: _TaskFilter.completed,
                            label: '完成 $completedCount',
                          ),
                        ],
                        selected: _filter,
                        onChanged: (value) => setState(() => _filter = value),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleIconButton(
                      icon: _searching
                          ? Icons.close_rounded
                          : Icons.search_rounded,
                      tooltip: _searching ? '收起搜索' : '搜索待办',
                      size: 40,
                      onPressed: _toggleSearch,
                    ),
                  ],
                ),
                if (_searching) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: '搜索标题、标签或备注',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清除搜索',
                              onPressed: _clearQuery,
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (visible.isEmpty) {
                      return _EmptyTasks(
                        filter: _filter,
                        searching: query.isNotEmpty,
                        onClearSearch: _clearQuery,
                      );
                    }
                    final wide = constraints.maxWidth >= 760;
                    if (wide) {
                      final width = (constraints.maxWidth - 12) / 2;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          for (final task in visible)
                            SizedBox(
                              width: width,
                              child: _buildTile(
                                context,
                                task,
                                selectedTaskId,
                              ),
                            ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        for (var i = 0; i < visible.length; i += 1) ...[
                          _buildTile(context, visible[i], selectedTaskId),
                          if (i != visible.length - 1)
                            const SizedBox(height: 10),
                        ],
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
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.selectedCount,
    required this.totalCount,
    required this.onSelectAll,
    required this.onComplete,
    required this.onDelete,
  });

  final int selectedCount;
  final int totalCount;
  final VoidCallback onSelectAll;
  final VoidCallback onComplete;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
      radius: AppRadii.lg,
      child: Row(
        children: [
          AppIconBox(
            icon: Icons.checklist_rounded,
            size: 30,
            iconSize: 16,
            radius: 10,
            color: scheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              selectedCount == 0 ? '选择待办' : '已选 $selectedCount 个',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.onSurface,
              ),
            ),
          ),
          TextButton(
            onPressed:
                totalCount == 0 || selectedCount == totalCount
                ? null
                : onSelectAll,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('全选'),
          ),
          IconButton(
            tooltip: '标记完成',
            onPressed: selectedCount == 0 ? null : onComplete,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.check_circle_outline_rounded,
              size: 19,
              color: selectedCount == 0
                  ? context.surfaces.faint
                  : AppPalette.sage,
            ),
          ),
          IconButton(
            tooltip: '删除选中',
            onPressed: selectedCount == 0 ? null : onDelete,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: selectedCount == 0 ? context.surfaces.faint : scheme.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({
    required this.task,
    required this.selected,
    required this.selectionMode,
    required this.selectedForSelection,
    required this.onTap,
    required this.onLongPress,
    required this.onToggleSelection,
    this.onStart,
  });

  final Task task;
  final bool selected;
  final bool selectionMode;
  final bool selectedForSelection;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onToggleSelection;
  final VoidCallback? onStart;

  void _toggleDone(BuildContext context) {
    HapticFeedback.lightImpact();
    context.read<TaskController>().toggleDone(task.id);
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final overdue = task.isOverdue(now: now);
    final priorityColor = _priorityColor(task.priority);
    final String progressHead;
    final String progressLabel;
    final double progress;
    if (task.hasTarget) {
      progressHead = task.isHabit
          ? '${task.scheduleLabel()} · ${task.periodLabel(now)}'
          : '目标进度';
      progressLabel = task.progressLabel(now);
      progress = task.progressRatio(now);
    } else {
      progressHead = '番茄进度';
      progressLabel = '${task.completedPomodoros} / ${task.estimatedPomodoros} 颗';
      progress = task.estimatedProgress;
    }
    final progressDone = progress >= 1;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: task.done ? 0.72 : 1,
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
        radius: AppRadii.lg,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: selectionMode
                  ? _SelectionMark(
                      selected: selectedForSelection,
                      onTap: onToggleSelection,
                    )
                  : task.isHabit
                  ? _HabitMark(done: task.done || progressDone)
                  : _TaskCheckbox(
                      done: task.done,
                      priorityColor: priorityColor,
                      onTap: () => _toggleDone(context),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: task.done
                                ? surfaces.muted
                                : context.onSurface,
                            decoration: task.done
                                ? TextDecoration.lineThrough
                                : null,
                            decorationColor: surfaces.faint,
                          ),
                        ),
                      ),
                      if (selected) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: '当前专注任务',
                          child: Icon(
                            Icons.timer_rounded,
                            size: 15,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (task.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      task.notes.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: surfaces.muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AppBadge(
                        label: '${task.priority.label}优先',
                        color: priorityColor,
                      ),
                      AppBadge(
                        label: task.kind.shortLabel,
                        color: _kindColor(task.kind),
                        icon: _kindIcon(task.kind),
                      ),
                      if (task.tag.trim().isNotEmpty)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: TagChip(label: task.tag, small: true),
                        ),
                      if (overdue)
                        _MetaBadge(
                          label: '逾期',
                          icon: Icons.error_outline_rounded,
                          color: scheme.error,
                        )
                      else if (task.dueDate != null)
                        _MetaBadge(
                          label: dueDateLabel(task.dueDate!),
                          icon: Icons.event_rounded,
                          color: isToday(task.dueDate!)
                              ? scheme.primary
                              : surfaces.muted,
                        ),
                      _MetaBadge(
                        label: '${task.focusMinutes} 分钟/次',
                        icon: Icons.timer_outlined,
                        color: surfaces.muted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final maxWidth = constraints.maxWidth;
                      return Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxWidth),
                            child: Text(
                              progressHead,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: surfaces.faint,
                              ),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxWidth),
                            child: Text(
                              progressLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: progressDone
                                    ? AppPalette.sage
                                    : surfaces.muted,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 5),
                  SoftProgressBar(
                    value: progress,
                    height: 5,
                    color: progressDone ? AppPalette.sage : null,
                  ),
                ],
              ),
            ),
            if (!task.done && onStart != null && !selectionMode) ...[
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: CircleIconButton(
                  icon: Icons.play_arrow_rounded,
                  tooltip: '开始专注这颗任务',
                  filled: true,
                  size: 36,
                  onPressed: onStart,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SelectionMark extends StatelessWidget {
  const _SelectionMark({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      checked: selected,
      button: true,
      label: selected ? '取消选择' : '选择待办',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 25,
          height: 25,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected
                ? scheme.primary
                : scheme.primary.withValues(alpha: 0.06),
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : scheme.primary.withValues(alpha: 0.45),
              width: 1.5,
            ),
          ),
          child: AnimatedScale(
            duration: const Duration(milliseconds: 160),
            scale: selected ? 1 : 0,
            child: Icon(Icons.check_rounded, size: 15, color: scheme.onPrimary),
          ),
        ),
      ),
    );
  }
}

class _HabitMark extends StatelessWidget {
  const _HabitMark({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 25,
      height: 25,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppPalette.sage.withValues(alpha: done ? 0.9 : 0.1),
        border: Border.all(
          color: AppPalette.sage.withValues(alpha: 0.65),
          width: 1.4,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.eco_rounded,
        size: 14,
        color: done ? Colors.white : AppPalette.sage,
      ),
    );
  }
}

class _TaskCheckbox extends StatelessWidget {
  const _TaskCheckbox({
    required this.done,
    required this.priorityColor,
    required this.onTap,
  });

  final bool done;
  final Color priorityColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      checked: done,
      button: true,
      label: done ? '标记为未完成' : '标记为完成',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 25,
          height: 25,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppPalette.sage : Colors.transparent,
            border: Border.all(
              color: done
                  ? AppPalette.sage
                  : priorityColor.withValues(alpha: 0.75),
              width: 1.6,
            ),
          ),
          child: AnimatedScale(
            duration: const Duration(milliseconds: 180),
            scale: done ? 1 : 0,
            child: Icon(Icons.check_rounded, size: 15, color: scheme.onPrimary),
          ),
        ),
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11.5, color: color),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 10.5, color: color)),
      ],
    );
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks({
    required this.filter,
    required this.searching,
    required this.onClearSearch,
  });

  final _TaskFilter filter;
  final bool searching;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    if (searching) {
      return SoftCard(
        radius: AppRadii.lg,
        padding: EdgeInsets.zero,
        child: EmptyState(
          title: '没有找到匹配的待办',
          message: '换个关键词试试，或者清除搜索看看全部待办。',
          icon: Icon(
            Icons.search_off_rounded,
            size: 40,
            color: Theme.of(context).colorScheme.primary,
          ),
          action: OutlinedButton.icon(
            onPressed: onClearSearch,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('清除搜索'),
          ),
        ),
      );
    }
    final (title, message) = switch (filter) {
      _TaskFilter.all => ('番茄田还是空的', '种下第一颗任务，让它和一个番茄一起长大。'),
      _TaskFilter.pending => ('待办都完成啦', '给自己倒杯水，或者再种下一颗新的种子。'),
      _TaskFilter.completed => ('还没有完成的任务', '完成的番茄会安静地躺在这里，等你回来看看。'),
    };
    return SoftCard(
      radius: AppRadii.lg,
      padding: EdgeInsets.zero,
      child: EmptyState(
        title: title,
        message: message,
        action: filter == _TaskFilter.completed
            ? null
            : FilledButton.icon(
                onPressed: () => showTaskEditor(context),
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text('种下一颗任务'),
              ),
      ),
    );
  }
}
