import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../shared/widgets/app_ui.dart';
import '../../../../shared/widgets/common.dart';
import '../../../../shared/widgets/soft_card.dart';
import '../../../../shared/widgets/tomato_mark.dart';
import '../../../tasks/models/task.dart';
import '../../../tasks/providers/task_controller.dart';
import '../../../timer/providers/pomodoro_controller.dart';

class _TaskChoice {
  const _TaskChoice(this.taskId);

  final String? taskId;
}

/// 从待办里挑一颗任务，绑定到本次专注。
Future<void> showFocusTaskPicker(BuildContext context) async {
  final timer = context.read<PomodoroController>();
  if (timer.isRunning) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('专注进行中，暂停后再更换任务')));
    return;
  }
  final surfaces = context.surfaces;
  final choice = await showModalBottomSheet<_TaskChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: surfaces.sheet,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadii.dialog),
      ),
    ),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (sheetContext) =>
        _TaskPickerSheet(selectedTaskId: timer.selectedTaskId),
  );
  if (choice == null || !context.mounted) return;
  timer.selectTask(choice.taskId);
}

class _TaskPickerSheet extends StatelessWidget {
  const _TaskPickerSheet({required this.selectedTaskId});

  final String? selectedTaskId;

  @override
  Widget build(BuildContext context) {
    final tasks = context.watch<TaskController>().pending;
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: surfaces.border,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  AppIconBox(
                    icon: Icons.local_florist_rounded,
                    size: 40,
                    iconSize: 20,
                    radius: 13,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '这次，专注于什么？',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '选一颗待办任务，收获的番茄会记在它名下。',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: surfaces.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ChoiceRow(
                        leading: const AppIconBox(
                          icon: Icons.all_inclusive_rounded,
                          size: 38,
                          iconSize: 19,
                          radius: 12,
                        ),
                        title: '自由专注',
                        subtitle: '不关联任务，也很好',
                        selected: selectedTaskId == null,
                        onTap: () => Navigator.of(
                          context,
                        ).pop(const _TaskChoice(null)),
                      ),
                      for (final task in tasks)
                        _TaskChoiceTile(
                          task: task,
                          selected: task.id == selectedTaskId,
                          onTap: () =>
                              Navigator.of(context).pop(_TaskChoice(task.id)),
                        ),
                      if (tasks.isEmpty) ...[
                        const SizedBox(height: 4),
                        _EmptyTaskCard(
                          message: '待办还是空的。先去「任务」页种下一颗，再回来安心专注。',
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        '剩余 ${tasks.length} 个待办 · 选一件，先开始',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: surfaces.faint),
                      ),
                    ],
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

/// 选中的行用 primaryContainer 底色，其余与卡片表面分层。
Color _rowColor(BuildContext context, bool selected) {
  final surfaces = context.surfaces;
  final scheme = Theme.of(context).colorScheme;
  if (selected) {
    return scheme.primaryContainer.withValues(
      alpha: context.isDark ? 0.55 : 0.8,
    );
  }
  return surfaces.cardMuted.withValues(alpha: 0.55);
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        radius: AppRadii.lg,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        color: _rowColor(context, selected),
        onTap: onTap,
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: selected
                          ? scheme.onPrimaryContainer.withValues(alpha: 0.72)
                          : surfaces.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              Icon(
                Icons.check_circle_rounded,
                color: scheme.primary,
                size: 22,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TaskChoiceTile extends StatelessWidget {
  const _TaskChoiceTile({
    required this.task,
    required this.selected,
    required this.onTap,
  });

  final Task task;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final tag = task.tag.trim();
    final metaStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 11,
      color: selected
          ? scheme.onPrimaryContainer.withValues(alpha: 0.72)
          : surfaces.muted,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SoftCard(
        radius: AppRadii.lg,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        color: _rowColor(context, selected),
        onTap: onTap,
        child: Row(
          children: [
            AppIconBox(
              icon: Icons.local_florist_rounded,
              size: 38,
              iconSize: 19,
              radius: 12,
              color: tag.isEmpty ? scheme.primary : AppPalette.tag(tag),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 7,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (tag.isNotEmpty) TagChip(label: tag, small: true),
                      Text(
                        '${task.kind.shortLabel} · ${task.focusMinutes} 分钟/次',
                        style: metaStyle,
                      ),
                      if (task.hasTarget)
                        Text(
                          '· ${task.progressLabel(DateTime.now())}',
                          style: metaStyle,
                        )
                      else if (task.dueDate != null)
                        Text(
                          '· ${dueDateLabel(task.dueDate!)}',
                          style: metaStyle,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? scheme.primary : Colors.transparent,
                border: Border.all(
                  color: selected ? scheme.primary : surfaces.faint,
                  width: 1.5,
                ),
              ),
              child: selected
                  ? Icon(Icons.check_rounded, size: 14, color: scheme.onPrimary)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyTaskCard extends StatelessWidget {
  const _EmptyTaskCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return SoftCard(
      radius: AppRadii.lg,
      padding: const EdgeInsets.all(16),
      color: surfaces.cardMuted.withValues(alpha: 0.55),
      child: Row(
        children: [
          const TomatoMark(size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: surfaces.muted,
                height: 1.55,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
