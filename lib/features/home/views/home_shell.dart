import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_background.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/tomato_mark.dart';
import '../../focus/views/focus_page.dart';
import '../../focus/views/lock_session_page.dart';
import '../../focus/views/session_page.dart';
import '../../guard/services/auto_lock_service.dart';
import '../../guard/views/guard_page.dart';
import '../../growth/views/growth_page.dart';
import '../../settings/models/app_settings.dart';
import '../../settings/providers/settings_controller.dart';
import '../../settings/views/settings_page.dart';
import '../../stats/views/stats_page.dart';
import '../../sync/providers/sync_controller.dart';
import '../../tasks/views/tasks_page.dart';
import '../../tasks/models/task.dart';
import '../../timer/providers/pomodoro_controller.dart';
import '../../today/views/today_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  static const _destinations = <_Destination>[
    _Destination('今日', Icons.today_outlined, Icons.today_rounded),
    _Destination('成长', Icons.trending_up_rounded, Icons.trending_up_rounded),
    _Destination('守护', Icons.shield_outlined, Icons.shield_rounded),
    _Destination('数据', Icons.insights_outlined, Icons.insights_rounded),
    _Destination('我的', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  int _index = 0;

  /// 懒加载：页面第一次被访问时才构建，之后保留状态（滚动位置、筛选等）。
  final Set<int> _visited = <int>{0};

  PomodoroController? _timer;
  SyncController? _sync;
  SettingsController? _settings;
  Timer? _autoLockTimer;
  bool _initialAutoLockChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = context.read<SettingsController>();
    if (!identical(settings, _settings)) {
      _settings?.removeListener(_onSettingsChanged);
      _settings = settings;
      settings.addListener(_onSettingsChanged);
    }
    final timer = context.read<PomodoroController>();
    if (!identical(timer, _timer)) {
      _timer?.justCompleted.removeListener(_onFocusCompleted);
      _timer = timer;
      timer.justCompleted.addListener(_onFocusCompleted);
      _sync = context.read<SyncController>();
    }
    _scheduleAutoLock();
    _syncNativeAutoLock();
    if (!_initialAutoLockChecked) {
      _initialAutoLockChecked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkAutoLock();
      });
    }
  }

  @override
  void dispose() {
    _autoLockTimer?.cancel();
    _settings?.removeListener(_onSettingsChanged);
    _timer?.justCompleted.removeListener(_onFocusCompleted);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _timer?.syncTime();
      _sync?.syncOnResume();
      _checkAutoLock();
    }
  }

  void _onSettingsChanged() {
    _scheduleAutoLock();
    _syncNativeAutoLock();
  }

  void _syncNativeAutoLock() {
    final settings = _settings?.settings;
    if (settings == null) return;
    const service = AutoLockService();
    if (settings.autoLockEnabled) {
      service.schedule(
        hour: settings.autoLockHour,
        minute: settings.autoLockMinute,
      );
    } else {
      service.cancel();
    }
  }

  String _dayKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  void _scheduleAutoLock() {
    _autoLockTimer?.cancel();
    final settings = _settings;
    if (settings == null || !settings.settings.autoLockEnabled) return;
    final next = settings.nextAutoLockTime();
    if (next == null) return;
    final delay = next.difference(DateTime.now());
    _autoLockTimer = Timer(
      delay.isNegative ? const Duration(seconds: 1) : delay,
      _checkAutoLock,
    );
  }

  void _checkAutoLock() {
    final settingsController = _settings;
    if (!mounted || settingsController == null) return;
    final settings = settingsController.settings;
    if (!settings.autoLockEnabled) return;
    final now = DateTime.now();
    if (settings.autoLockLastDate == _dayKey(now)) {
      _scheduleAutoLock();
      return;
    }
    final due = DateTime(
      now.year,
      now.month,
      now.day,
      settings.autoLockHour,
      settings.autoLockMinute,
    );
    if (now.isBefore(due)) {
      _scheduleAutoLock();
      return;
    }
    final endAt = due.add(Duration(minutes: settings.autoLockMinutes));
    if (!now.isBefore(endAt)) {
      settingsController.markAutoLockStarted(now);
      _scheduleAutoLock();
      return;
    }
    final timer = _timer;
    if (timer == null || timer.isRunning || timer.isPaused) {
      settingsController.markAutoLockStarted(now);
      _scheduleAutoLock();
      // 不再静默作废：给出「仍要锁机」的主动入口，用户可立刻补上这次锁机。
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: const Text('锁机时间到，但当前已有专注在进行'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: '仍要锁机',
            onPressed: () {
              if (!mounted) return;
              final end = DateTime.now().add(
                Duration(minutes: settings.autoLockMinutes),
              );
              unawaited(
                openLockSession(
                  context,
                  endAt: end,
                  minutes: settings.autoLockMinutes,
                  title: '睡眠 / 时段锁机',
                ),
              );
            },
          ),
        ));
      return;
    }
    if (LockSessionPage.active) {
      _scheduleAutoLock();
      return;
    }
    settingsController.markAutoLockStarted(now);
    HapticFeedback.mediumImpact();
    unawaited(
      openLockSession(
        context,
        endAt: endAt,
        minutes: settings.autoLockMinutes,
        title: '睡眠 / 时段锁机',
      ),
    );
    _scheduleAutoLock();
  }

  void _onFocusCompleted() {
    final completion = _timer?.consumeCompletion();
    if (completion == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const TomatoMark(size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                completion.task == null
                    ? '番茄落袋 · 专注 ${completion.phaseMinutes} 分钟'
                    : '「${completion.task!.title}」收获一颗番茄',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: '看记录',
          onPressed: () {
            if (mounted) _goTo(3);
          },
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _goTo(int index) {
    final target = index.clamp(0, _destinations.length - 1);
    if (target == _index) return;
    HapticFeedback.selectionClick();
    setState(() {
      _index = target;
      _visited.add(target);
    });
  }

  Future<void> _startFocusForTask(Task task) async {
    final timer = context.read<PomodoroController>();
    if (timer.isRunning) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('正在专注中，先暂停再切换待办')));
      return;
    }
    await launchFocusSession(context, task: task, resetPaused: true);
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const _SettingsScreen()));
  }

  void _openFocus() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const _FocusScreen()));
  }

  void _openTasks() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _TasksScreen(onStartFocus: _startFocusForTask),
      ),
    );
  }

  void _toggleQuickTheme() {
    final controller = context.read<SettingsController>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    controller.setThemeMode(dark ? AppThemeMode.light : AppThemeMode.dark);
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final settings = context.select<SettingsController, AppSettings>(
      (controller) => controller.settings,
    );
    final floatingNav = settings.floatingNav;
    final glass = settings.glassEffects;

    Widget pageAt(int index, Widget child) {
      if (!_visited.contains(index)) return const SizedBox.shrink();
      return TickerMode(
        enabled: index == _index,
        child: KeyedSubtree(key: ValueKey<int>(index), child: child),
      );
    }

    final pages = <Widget>[
      pageAt(
        0,
        TodayPage(
          onOpenGrowth: () => _goTo(1),
          onOpenGuard: () => _goTo(2),
          onOpenFocus: _openFocus,
          onOpenTasks: _openTasks,
          onStartTask: _startFocusForTask,
        ),
      ),
      pageAt(1, const GrowthPage()),
      pageAt(2, GuardPage(onOpenSettings: _openSettings)),
      pageAt(3, const StatsPage()),
      pageAt(4, const SettingsPage()),
    ];
    final stack = _FadeIndexedStack(index: _index, children: pages);

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final landscape =
                constraints.maxWidth >= 900 &&
                constraints.maxWidth > constraints.maxHeight;
            if (landscape) {
              return Row(
                children: [
                  _SideNav(
                    destinations: _destinations,
                    index: _index,
                    onSelected: _goTo,
                    dark: Theme.of(context).brightness == Brightness.dark,
                    onToggleTheme: _toggleQuickTheme,
                  ),
                  Expanded(child: stack),
                ],
              );
            }
            if (!floatingNav) return stack;
            final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
            return Stack(
              children: [
                Positioned.fill(child: stack),
                if (!keyboardOpen)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _FloatingNav(
                      destinations: _destinations,
                      index: _index,
                      onSelected: _goTo,
                      glass: glass,
                    ),
                  ),
              ],
            );
          },
        ),
        bottomNavigationBar: LayoutBuilder(
          builder: (context, constraints) {
            final landscape =
                constraints.maxWidth >= 900 &&
                constraints.maxWidth > constraints.maxHeight;
            if (landscape || floatingNav) return const SizedBox.shrink();
            return _DockedNav(
              destinations: _destinations,
              index: _index,
              onSelected: _goTo,
              backgroundColor: scheme.surfaceContainerLow,
            );
          },
        ),
      ),
    );
  }
}

class _SettingsScreen extends StatelessWidget {
  const _SettingsScreen();

  @override
  Widget build(BuildContext context) {
    return _SubPageScaffold(title: '设置', child: const SettingsPage());
  }
}

class _FocusScreen extends StatelessWidget {
  const _FocusScreen();

  @override
  Widget build(BuildContext context) {
    return const _SubPageScaffold(title: '计时与待办', child: FocusPage());
  }
}

class _TasksScreen extends StatelessWidget {
  const _TasksScreen({required this.onStartFocus});

  final ValueChanged<Task> onStartFocus;

  @override
  Widget build(BuildContext context) {
    return _SubPageScaffold(
      title: '全部待办',
      child: TasksPage(onStartFocus: onStartFocus),
    );
  }
}

/// 二级页外壳：返回按钮 + 小标题，内容页自身仍使用 PageHeader 大标题。
class _SubPageScaffold extends StatelessWidget {
  const _SubPageScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 0),
                child: Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: '返回',
                      size: 40,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: surfaces.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// 桌面侧栏：品牌区 + 分组导航 + 底部外观快捷切换。
class _SideNav extends StatelessWidget {
  const _SideNav({
    required this.destinations,
    required this.index,
    required this.onSelected,
    required this.dark,
    required this.onToggleTheme,
  });

  final List<_Destination> destinations;
  final int index;
  final ValueChanged<int> onSelected;
  final bool dark;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 236,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          right: BorderSide(color: surfaces.border.withValues(alpha: 0.35)),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 38,
                      height: 38,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '落·番茄',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '专注工作台',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Text(
                '工作台',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: surfaces.faint,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (var i = 0; i < destinations.length; i += 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _SidebarTile(
                        destination: destinations[i],
                        selected: i == index,
                        onTap: () => onSelected(i),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: surfaces.cardMuted.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onToggleTheme,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              dark
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                dark ? '切换到浅色' : '切换到深色',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '番茄 ToDo 增强工作台 · Beta',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: surfaces.faint),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    return Semantics(
      selected: selected,
      button: true,
      label: destination.label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? destination.selectedIcon
                        : destination.icon,
                    size: 20,
                    color: selected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      destination.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                  if (selected)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.55),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 移动端悬浮胶囊导航（FlClash 风格）。外层安全区留白由这里负责。
class _FloatingNav extends StatelessWidget {
  const _FloatingNav({
    required this.destinations,
    required this.index,
    required this.onSelected,
    required this.glass,
  });

  final List<_Destination> destinations;
  final int index;
  final ValueChanged<int> onSelected;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    final borderRadius = BorderRadius.circular(28);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        children: [
          for (var i = 0; i < destinations.length; i += 1)
            Expanded(
              child: _NavItem(
                destination: destinations[i],
                selected: i == index,
                onTap: () => onSelected(i),
              ),
            ),
        ],
      ),
    );

    Widget bar;
    if (glass) {
      bar = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: surfaces.nav.withValues(alpha: context.isDark ? 0.72 : 0.82),
              borderRadius: borderRadius,
              border: Border.all(
                color: surfaces.border.withValues(alpha: 0.55),
              ),
            ),
            child: row,
          ),
        ),
      );
    } else {
      bar = DecoratedBox(
        decoration: BoxDecoration(
          color: surfaces.nav,
          borderRadius: borderRadius,
          border: Border.all(color: surfaces.border.withValues(alpha: 0.55)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: context.isDark ? 0.35 : 0.10),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: row,
      );
    }

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 64,
              decoration: BoxDecoration(
                borderRadius: borderRadius,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: borderRadius,
                clipBehavior: Clip.antiAlias,
                child: bar,
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _DockedNav extends StatelessWidget {
  const _DockedNav({
    required this.destinations,
    required this.index,
    required this.onSelected,
    required this.backgroundColor,
  });

  final List<_Destination> destinations;
  final int index;
  final ValueChanged<int> onSelected;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          top: BorderSide(color: surfaces.border.withValues(alpha: 0.45)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i += 1)
                Expanded(
                  child: _NavItem(
                    destination: destinations[i],
                    selected: i == index,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      label: destination.label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? destination.selectedIcon : destination.icon,
                    size: 21,
                    color: selected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// 保留各页状态，切换 Tab 时整体淡入 220ms。
class _FadeIndexedStack extends StatefulWidget {
  const _FadeIndexedStack({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<_FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant _FadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
      child: IndexedStack(
        index: widget.index,
        children: widget.children,
      ),
    );
  }
}
