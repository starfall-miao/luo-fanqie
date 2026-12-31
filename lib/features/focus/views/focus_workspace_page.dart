import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../stats/providers/stats_controller.dart';
import '../../tasks/models/task.dart';
import '../../tasks/views/tasks_page.dart';
import 'focus_page.dart';

/// 「独立专注」工作台的两个分区：内置计时与内置待办。
enum _IndependentSection { focus, tasks }

/// 独立专注工作台：一级入口，把内置番茄钟与待办规划放进同一页。
///
/// 顶部是工作台页头与分区切换，下方用 [IndexedStack] 保留两个子页的状态：
/// 「专注计时」复用 [FocusPage]，「待办」复用 [TasksPage]，二者都以 embedded
/// 模式隐藏各自页头，避免重复标题与重复操作按钮。计时、待办与专注记录全部
/// 内置完成，不依赖番茄 ToDo。
class IndependentFocusPage extends StatefulWidget {
  const IndependentFocusPage({super.key, this.onStartFocus});

  /// 在待办里点「开始专注」时回调给外层（通常是启动沉浸专注页）。
  final ValueChanged<Task>? onStartFocus;

  @override
  State<IndependentFocusPage> createState() => _IndependentFocusPageState();
}

class _IndependentFocusPageState extends State<IndependentFocusPage> {
  _IndependentSection _section = _IndependentSection.focus;

  /// 待办里点「开始专注」：先通知外层，再把分段切回计时。
  void _handleStartFocus(Task task) {
    widget.onStartFocus?.call(task);
    if (!mounted) return;
    setState(() => _section = _IndependentSection.focus);
  }

  void _selectSection(_IndependentSection section) {
    if (_section == section) return;
    setState(() => _section = section);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stats = context.watch<StatsController>();

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: PageHeader(
                  eyebrow: '独立模式',
                  title: '独立专注',
                  subtitle: '内置番茄钟、待办规划与专注记录，不依赖番茄 ToDo',
                  trailing: InfoPill(
                    icon: Icons.local_fire_department_rounded,
                    label: '${stats.streak} 天',
                    color: scheme.primary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AppSegmented<_IndependentSection>(
                  segments: const [
                    AppSegment<_IndependentSection>(
                      value: _IndependentSection.focus,
                      label: '专注计时',
                      icon: Icons.timer_outlined,
                    ),
                    AppSegment<_IndependentSection>(
                      value: _IndependentSection.tasks,
                      label: '待办',
                      icon: Icons.checklist_rounded,
                    ),
                  ],
                  selected: _section,
                  onChanged: _selectSection,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: IndexedStack(
              sizing: StackFit.expand,
              index: _section.index,
              children: [
                TickerMode(
                  enabled: _section == _IndependentSection.focus,
                  child: const KeyedSubtree(
                    key: ValueKey<String>('independent-focus'),
                    child: FocusPage(embedded: true),
                  ),
                ),
                TickerMode(
                  enabled: _section == _IndependentSection.tasks,
                  child: KeyedSubtree(
                    key: const ValueKey<String>('independent-tasks'),
                    child: TasksPage(
                      embedded: true,
                      onStartFocus: _handleStartFocus,
                    ),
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
