import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/immersive/immersive_mode_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/tomato_mark.dart';
import '../../companion/luoluo_companion.dart';
import '../../guard/views/app_whitelist_sheet.dart';
import '../../companion/luoluo_mascot.dart';
import '../../settings/providers/settings_controller.dart';
import '../../weather/providers/weather_controller.dart';
import '../../weather/views/weather_scene.dart';
import '../../soundscape/soundscape_controller.dart';
import '../../stats/models/interruption_event.dart';
import '../../stats/providers/stats_controller.dart';
import '../../tasks/models/task.dart';
import '../../timer/models/pomodoro_phase.dart';
import '../../timer/providers/pomodoro_controller.dart';
import '../../timer/theme/phase_style.dart';
import 'widgets/timer_dial.dart';

const _quotes = <String>[
  '落落把耳朵竖起来啦，一起把这一颗番茄吃完吧。',
  '你写你的，我趴在旁边看书，不吵你。',
  '累了就眨眨眼，落落去给你倒杯水。',
  '慢慢来呀，落落会一直在这里陪着你。',
  '这一颗番茄里，藏着我们小小的未来。',
  '专注的时候，落落的尾巴也会安静下来。',
];

Future<void> launchFocusSession(
  BuildContext context, {
  Task? task,
  bool resetPaused = false,
  int? focusMinutes,
  bool? strictOverride,
}) async {
  if (!context.mounted) return;
  final timer = context.read<PomodoroController>();
  final settings = context.read<SettingsController>().settings;
  if (timer.isRunning) {
    await _openSession(context, strict: strictOverride ?? settings.strictMode);
    return;
  }
  if (timer.isPaused && resetPaused) timer.reset();
  if (timer.phase != PomodoroPhase.focus) {
    timer.switchPhase(PomodoroPhase.focus);
  }
  if (task != null) {
    timer.selectTask(task.id);
  }
  final minutes =
      focusMinutes ?? task?.focusMinutes ?? timer.selectedTask?.focusMinutes;
  timer.start(focusMinutes: minutes);
  HapticFeedback.mediumImpact();
  if (!context.mounted) return;
  await _openSession(context, strict: strictOverride ?? settings.strictMode);
}

Future<void> _openSession(BuildContext context, {required bool strict}) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, animation, secondaryAnimation) =>
          SessionPage(strict: strict),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curve = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: curve,
          child: ScaleTransition(
            scale: Tween<double>(begin: 1.02, end: 1).animate(curve),
            child: child,
          ),
        );
      },
    ),
  );
}

class SessionPage extends StatefulWidget {
  const SessionPage({super.key, required this.strict});

  final bool strict;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> with WidgetsBindingObserver {
  static const _immersive = ImmersiveModeService();

  PomodoroController? _timer;
  SoundscapeController? _soundscape;
  late final String _quote;
  late int _lastCompletedInCycle;
  bool _completed = false;
  bool _finishing = false;
  bool _allowPop = false;
  bool _guardEnabled = false;
  bool _graceActive = false;
  DateTime? _graceUntil;
  Timer? _graceTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _quote = _quotes[DateTime.now().millisecondsSinceEpoch % _quotes.length];
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_graceActive) {
      final until = _graceUntil;
      if (until != null && !DateTime.now().isBefore(until)) {
        _endGracePause();
      }
      return;
    }
    if (widget.strict && !_guardEnabled && !_completed) {
      unawaited(_startImmersive());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _soundscape ??= context.read<SoundscapeController>();
    final timer = context.read<PomodoroController>();
    if (identical(timer, _timer)) return;
    _timer?.removeListener(_handleTimer);
    _timer = timer;
    _lastCompletedInCycle = timer.completedInCycle;
    timer.addListener(_handleTimer);
    unawaited(_startImmersive());
  }

  Future<void> _startImmersive() async {
    final settings = context.read<SettingsController>().settings;
    await _immersive.enter();
    if (!widget.strict) return;
    final timer = _timer;
    if (settings.strictLockTask) {
      await _immersive.startLockTask();
    }
    if (settings.strictDnd) {
      await _immersive.startDnd();
    }
    final endAt = timer?.endAt;
    if (settings.strictSnoozeNotifications && endAt != null) {
      await _immersive.startNotificationGuard(endAt);
    }
    if (!settings.strictOverlay ||
        timer == null ||
        endAt == null ||
        !timer.isRunning) {
      return;
    }
    final started = await _immersive.startStrictGuard(
      endAt: endAt,
      title: timer.selectedTask?.title ?? timer.phase.label,
      whitelist: settings.whitelistPackages,
    );
    if (mounted) {
      setState(() => _guardEnabled = started);
    }
  }

  void _openAccessibilitySettings() {
    unawaited(_immersive.openAccessibilitySettings());
  }

  void _handleTimer() {
    final timer = _timer;
    if (timer == null) return;
    // 休息阶段正在跑（自动开始休息）：这时应显示休息倒计时。
    final breakRunning = timer.isRunning && !timer.isFocus;
    if (timer.completedInCycle > _lastCompletedInCycle) {
      _lastCompletedInCycle = timer.completedInCycle;
      // 自然结束：先释放通知静音与任务锁定，保留守护到点回跳的能力。
      unawaited(_immersive.stopDnd());
      unawaited(_immersive.stopNotificationGuard());
      unawaited(_immersive.stopLockTask());
      unawaited(_immersive.clearKeepScreenOn());
      // 自动开始休息时让位给休息倒计时；未自动开始则保留完成庆祝。
      setState(() => _completed = !breakRunning);
    } else if (_completed && breakRunning) {
      // 自动开始的休息已跑起来，别让完成庆祝永久盖住它。
      setState(() => _completed = false);
    }
  }

  Future<void> _pauseForGrace() async {
    final timer = _timer;
    if (timer == null ||
        !widget.strict ||
        _completed ||
        _finishing ||
        _graceActive) {
      return;
    }
    HapticFeedback.mediumImpact();
    timer.pause();
    await _immersive.stopStrictGuard();
    await _immersive.stopDnd();
    await _immersive.stopNotificationGuard();
    await _immersive.stopLockTask();
    if (!mounted) return;
    _graceTicker?.cancel();
    setState(() {
      _graceActive = true;
      _guardEnabled = false;
      _graceUntil = DateTime.now().add(const Duration(minutes: 3));
    });
    _graceTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final until = _graceUntil;
      if (!mounted || until == null || DateTime.now().isBefore(until)) {
        setState(() {});
        return;
      }
      _endGracePause();
    });
  }

  void _endGracePause() {
    _graceTicker?.cancel();
    _graceTicker = null;
    if (!mounted) return;
    setState(() {
      _graceActive = false;
      _graceUntil = null;
    });
    final timer = _timer;
    if (timer != null && timer.isPaused && !_completed) {
      timer.start(focusMinutes: timer.selectedTask?.focusMinutes);
    }
    if (widget.strict && !_completed) {
      unawaited(_startImmersive());
    }
  }

  Future<void> _minimize() async {
    if (widget.strict) return;
    Navigator.of(context).pop();
  }

  Future<void> _finish({bool emergency = false}) async {
    if (_finishing) return;
    final timer = _timer;
    final focusRunning =
        timer != null &&
        timer.phase == PomodoroPhase.focus &&
        timer.progress > 0 &&
        !_completed;
    String? reason;
    if (focusRunning) {
      final settingsController = context.read<SettingsController>();
      if (widget.strict && settingsController.strictExitsRemaining <= 0) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('这个月的退出机会用完啦'),
            content: const Text('落落会陪你等到计时结束。系统设置和无障碍服务仍然可以随时关闭，这是留给你的安全出口。'),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('继续专注'),
              ),
            ],
          ),
        );
        return;
      }
      reason = await _askInterruptionReason(emergency: emergency);
      if (reason == null || !mounted) return;
      if (widget.strict) settingsController.consumeStrictExit();
      final elapsed = math.max(
        1,
        ((timer.totalMillis - timer.remainingMillis) / 60000).round(),
      );
      context.read<StatsController>().recordInterruption(
        InterruptionEvent(
          id: 'interruption-${DateTime.now().microsecondsSinceEpoch}',
          taskId: timer.selectedTaskId,
          taskTitle: timer.selectedTask?.title ?? '自由专注',
          reason: reason,
          at: DateTime.now(),
          elapsedMinutes: elapsed,
        ),
      );
    } else {
      final confirmed = await showConfirmDialog(
        context,
        title: emergency ? '结束学霸模式？' : '提前结束这次专注？',
        message: emergency
            ? '本轮专注不会计入番茄记录，学霸守护会解除。'
            : '结束本轮不会计入番茄记录，休息时间可以从首页重新开始。',
        confirmText: '结束本轮',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    _finishing = true;
    _allowPop = true;
    timer?.reset();
    await _immersive.stopStrictGuard();
    await _immersive.leave();
    if (mounted) Navigator.of(context).pop();
  }

  Future<String?> _askInterruptionReason({required bool emergency}) async {
    const reasons = <String>['分心走神', '接电话 / 回消息', '临时任务', '会议', '太累了', '想先停一下'];
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) {
        final surfaces = sheetContext.surfaces;
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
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
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                emergency ? '要结束学霸模式吗？' : '这一颗番茄，被什么打断啦？',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                '选一个原因，落落记在小本本上；本次不会计入番茄记录。',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: surfaces.muted,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final reason in reasons)
                    ActionChip(
                      label: Text(reason),
                      onPressed: () => Navigator.of(sheetContext).pop(reason),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: const Text('继续专注'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showSounds() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => const _SoundscapeSheet(),
    );
  }

  Future<void> _showTools() async {
    final timer = _timer!;
    final stats = context.read<StatsController>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: sheetContext.surfaces.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('专注小工具', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 14),
            _ToolRow(
              icon: Icons.timer_outlined,
              title: '本轮专注',
              subtitle: '${timer.remainingLabel} · ${timer.phase.label}',
            ),
            _ToolRow(
              icon: Icons.local_florist_rounded,
              title: '今日收获',
              subtitle: '${stats.todaySessions} 颗番茄 · ${stats.todayMinutes} 分钟',
            ),
            _ToolRow(
              icon: Icons.graphic_eq_rounded,
              title: '环境音',
              subtitle: '雨声、海浪与篝火，全部离线',
              onTap: () {
                Navigator.of(sheetContext).pop();
                _showSounds();
              },
            ),
            _ToolRow(
              icon: Icons.apps_rounded,
              title: '白名单应用',
              subtitle:
                  context
                      .read<SettingsController>()
                      .settings
                      .whitelistPackages
                      .isEmpty
                  ? '还没有设置，严格专注时不允许其他 App'
                  : '打开已允许的 ${context.read<SettingsController>().settings.whitelistPackages.length} 个应用',
              onTap: () {
                Navigator.of(sheetContext).pop();
                showWhitelistLauncher(context);
              },
            ),
            _ToolRow(
              icon: Icons.shield_outlined,
              title: '学霸模式',
              subtitle: widget.strict ? '已开启 · 切 App 时全屏守护' : '未开启',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (!widget.strict)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _minimize();
                      },
                      icon: const Icon(Icons.vertical_align_bottom_rounded),
                      label: const Text('最小化'),
                    ),
                  ),
                if (!widget.strict) const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _finish(emergency: widget.strict);
                    },
                    icon: const Icon(Icons.stop_rounded),
                    label: Text(widget.strict ? '结束守护' : '结束本轮'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _graceTicker?.cancel();
    _timer?.removeListener(_handleTimer);
    unawaited(_soundscape?.stop() ?? Future<void>.value());
    unawaited(_immersive.leave());
    super.dispose();
  }

  String get _graceRemainingLabel {
    final until = _graceUntil;
    if (until == null) return '暂停中';
    final seconds = until.difference(DateTime.now()).inSeconds.clamp(0, 180);
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '暂停中 ${minutes.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}，落落会在结束后重新守护';
  }

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<PomodoroController>();
    final task = timer.selectedTask;
    final strict = widget.strict;
    final companionOn = context.select<SettingsController, bool>(
      (controller) => controller.settings.companionEnabled,
    );
    final canPop = !strict || _completed || _allowPop;
    final overlayOn = context.select<SettingsController, bool>(
      (controller) => controller.settings.strictOverlay,
    );
    final guardMissing =
        strict && overlayOn && !_guardEnabled && _immersive.supported;
    return PopScope(
      canPop: canPop,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: _SessionBackground(
          phase: timer.phase,
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 800;
                final dialSize = math.min(
                  wide ? 360.0 : 310.0,
                  math.min(
                    constraints.maxWidth * (wide ? 0.38 : 0.82),
                    constraints.maxHeight * 0.55,
                  ),
                );
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 42 : 20,
                    wide ? 24 : 14,
                    wide ? 42 : 20,
                    26,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1080),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SessionTopBar(
                            strict: strict,
                            completed: _completed,
                            onMinimize: _minimize,
                            onTools: _showTools,
                            onSounds: _showSounds,
                          ),
                          const SizedBox(height: 20),
                          if (guardMissing)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  10,
                                  8,
                                  10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.apricot.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.shield_outlined,
                                      size: 16,
                                      color: AppPalette.tomato,
                                    ),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        '开启「学霸守护」后，切到其他 App 时落落会弹出全屏提醒。',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          height: 1.45,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _openAccessibilitySettings,
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                      child: const Text('去开启'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (_graceActive)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  10,
                                  8,
                                  10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.sage.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.pause_circle_outline_rounded,
                                      size: 16,
                                      color: AppPalette.sage,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _graceRemainingLabel,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          height: 1.45,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _endGracePause,
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                      child: const Text('回到专注'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  flex: 4,
                                  child: _SessionQuote(
                                    quote: _quote,
                                    task: task,
                                    strict: strict,
                                    showMascot: companionOn,
                                    compact: false,
                                  ),
                                ),
                                Expanded(
                                  flex: 6,
                                  child: _SessionCenter(
                                    timer: timer,
                                    completed: _completed,
                                    strict: strict,
                                    dialSize: dialSize,
                                    onPause: timer.toggle,
                                    onFinish: () => _finish(emergency: strict),
                                    onGrace: _pauseForGrace,
                                    onMinimize: _minimize,
                                    onTools: _showTools,
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            _SessionQuote(
                              quote: _quote,
                              task: task,
                              strict: strict,
                              showMascot: companionOn,
                              compact: true,
                            ),
                            const SizedBox(height: 10),
                            _SessionCenter(
                              timer: timer,
                              completed: _completed,
                              strict: strict,
                              dialSize: dialSize,
                              onPause: timer.toggle,
                              onFinish: () => _finish(emergency: strict),
                              onGrace: _pauseForGrace,
                              onMinimize: _minimize,
                              onTools: _showTools,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionBackground extends StatelessWidget {
  const _SessionBackground({required this.phase, required this.child});

  final PomodoroPhase phase;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final weather = context.watch<WeatherController>();
    final snapshot = weather.snapshot;
    if (weather.enabled && snapshot != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          WeatherScene(snapshot: snapshot),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(
                alpha: context.isDark ? 0.24 : 0.08,
              ),
            ),
          ),
          child,
        ],
      );
    }
    final dark = context.isDark;
    final visuals = visualsFor(phase);
    final baseTop = dark ? const Color(0xFF171014) : const Color(0xFFFFF5ED);
    final baseBottom = dark ? const Color(0xFF24140F) : const Color(0xFFFFE6D7);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [baseTop, baseBottom],
            ),
          ),
        ),
        Positioned(
          top: -160,
          right: -100,
          child: _glow(
            visuals.gradient.first.withValues(alpha: dark ? 0.26 : 0.3),
            440,
          ),
        ),
        Positioned(
          bottom: -180,
          left: -120,
          child: _glow(
            visuals.gradient.last.withValues(alpha: dark ? 0.2 : 0.24),
            420,
          ),
        ),
        child,
      ],
    );
  }

  Widget _glow(Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );
}

class _SessionTopBar extends StatelessWidget {
  const _SessionTopBar({
    required this.strict,
    required this.completed,
    required this.onMinimize,
    required this.onTools,
    required this.onSounds,
  });

  final bool strict;
  final bool completed;
  final VoidCallback onMinimize;
  final VoidCallback onTools;
  final VoidCallback onSounds;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Row(
      children: [
        if (!strict)
          CircleIconButton(
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: '最小化，继续计时',
            onPressed: onMinimize,
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: AppPalette.tomato.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.shield_moon_outlined,
                  size: 14,
                  color: AppPalette.tomato,
                ),
                const SizedBox(width: 5),
                Text(
                  completed ? '本轮完成' : '学霸模式',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppPalette.tomato,
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        Text(
          '落·番茄',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            letterSpacing: 1.6,
            fontSize: 13,
            color: surfaces.muted,
          ),
        ),
        const Spacer(),
        CircleIconButton(
          icon: Icons.graphic_eq_rounded,
          tooltip: '环境音',
          onPressed: onSounds,
        ),
        const SizedBox(width: 8),
        CircleIconButton(
          icon: Icons.grid_view_rounded,
          tooltip: '专注小工具',
          onPressed: onTools,
        ),
      ],
    );
  }
}

class _SessionQuote extends StatelessWidget {
  const _SessionQuote({
    required this.quote,
    required this.task,
    required this.strict,
    required this.showMascot,
    required this.compact,
  });

  final String quote;
  final Task? task;
  final bool strict;
  final bool showMascot;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showMascot)
            LuoLuoCompanion(
              message: quote,
              mascotSize: compact ? 88 : 150,
              compact: compact,
              studying: true,
            )
          else
            Text(
              quote,
              style: theme.textTheme.displaySmall?.copyWith(
                fontSize: 26,
                height: 1.5,
                letterSpacing: 0.4,
                color: context.onSurface,
              ),
            ),
          const SizedBox(height: 14),
          if (task != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: surfaces.card.withValues(alpha: 0.62),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: surfaces.border.withValues(alpha: 0.7),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.local_florist_rounded,
                    size: 15,
                    color: AppPalette.tomato,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      task!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: surfaces.muted),
                    ),
                  ),
                ],
              ),
            ),
          if (strict) ...[
            const SizedBox(height: 12),
            Text(
              '已开启学霸模式：本轮结束前不能暂停或最小化。离开应用时落落会全屏提醒，可点「结束守护」退出。',
              style: TextStyle(
                fontSize: 10.5,
                height: 1.6,
                color: surfaces.faint,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionCenter extends StatelessWidget {
  const _SessionCenter({
    required this.timer,
    required this.completed,
    required this.strict,
    required this.dialSize,
    required this.onPause,
    required this.onFinish,
    required this.onMinimize,
    required this.onTools,
    required this.onGrace,
  });

  final PomodoroController timer;
  final bool completed;
  final bool strict;
  final double dialSize;
  final VoidCallback onPause;
  final VoidCallback onFinish;
  final VoidCallback onMinimize;
  final VoidCallback onTools;
  final VoidCallback onGrace;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final stats = context.watch<StatsController>();
    if (completed) {
      return Column(
        children: [
          if (context.select<SettingsController, bool>(
            (controller) => controller.settings.companionEnabled,
          ))
            const LuoLuoMascot(size: 112, happy: true)
          else
            const TomatoMark(size: 82, withGlow: true),
          const SizedBox(height: 10),
          Text('番茄落袋啦，落落抱抱你！', style: Theme.of(context).textTheme.displaySmall),
          const SizedBox(height: 7),
          Text(
            '今天已经收获 ${stats.todaySessions} 颗番茄 · ${stats.todayMinutes} 分钟',
            style: TextStyle(fontSize: 12, color: surfaces.muted),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: 210,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('回到番茄田'),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        TimerDial(
          phase: timer.phase,
          status: timer.status,
          progress: timer.progress,
          remainingLabel: timer.remainingLabel,
          roundNumber: timer.roundNumber,
          rounds: timer.roundsPerLongBreak,
          completedInCycle: timer.completedInCycle,
          taskTitle: timer.selectedTask?.title,
          maxSize: dialSize,
        ),
        const SizedBox(height: 18),
        if (!strict)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleIconButton(
                icon: Icons.vertical_align_bottom_rounded,
                tooltip: '最小化',
                onPressed: onMinimize,
              ),
              const SizedBox(width: 18),
              _PrimaryRoundButton(
                icon: timer.isRunning
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                onTap: onPause,
              ),
              const SizedBox(width: 18),
              CircleIconButton(
                icon: Icons.stop_rounded,
                tooltip: '结束本轮',
                onPressed: onFinish,
              ),
            ],
          )
        else
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: onTools,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.grid_view_rounded, size: 15),
                label: const Text('小工具'),
              ),
              TextButton.icon(
                onPressed: onGrace,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.pause_circle_outline_rounded, size: 15),
                label: const Text('暂停 3 分钟'),
              ),
              TextButton.icon(
                onPressed: onFinish,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.lock_open_rounded, size: 15),
                label: const Text('结束守护'),
              ),
            ],
          ),
        const SizedBox(height: 10),
        Text(
          strict ? '保持专注，落落在门口守着' : '离开这个页面，计时也会继续',
          style: TextStyle(fontSize: 10.5, color: surfaces.faint),
        ),
      ],
    );
  }
}

class _PrimaryRoundButton extends StatelessWidget {
  const _PrimaryRoundButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: icon == Icons.pause_rounded ? '暂停' : '继续',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                scheme.primary,
                AppPalette.apricot.withValues(alpha: 0.95),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.3),
                blurRadius: 26,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Icon(icon, size: 36, color: Colors.white),
        ),
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      trailing: onTap == null
          ? null
          : Icon(Icons.chevron_right_rounded, size: 17, color: surfaces.faint),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: context.primary.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: context.primary),
      ),
      title: Text(title, style: const TextStyle(fontSize: 13.5)),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 11, color: surfaces.faint),
      ),
    );
  }
}

Future<void> _addCustomSound(
  BuildContext context,
  SoundscapeController controller,
) async {
  final nameController = TextEditingController();
  final urlController = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('添加自定义音频'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            decoration: const InputDecoration(hintText: '名字，例如：雨夜电台'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: urlController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(hintText: 'http(s) 音频直链'),
          ),
          const SizedBox(height: 10),
          Text(
            '音频会下载到本机离线缓存。只添加你有权使用的音源。',
            style: TextStyle(
              fontSize: 10.5,
              color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
            ),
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
          child: const Text('下载'),
        ),
      ],
    ),
  );
  if (result != true || !context.mounted) {
    nameController.dispose();
    urlController.dispose();
    return;
  }
  final error = await controller.addCustomFromUrl(
    name: nameController.text,
    url: urlController.text,
  );
  nameController.dispose();
  urlController.dispose();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(error ?? '已添加并缓存自定义音频')));
}

class _SoundscapeSheet extends StatelessWidget {
  const _SoundscapeSheet();

  @override
  Widget build(BuildContext context) {
    final sound = context.watch<SoundscapeController>();
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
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
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('环境音', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 5),
          Text(
            '内置音频随应用打包；自定义音频会下载并缓存在本机。请只使用你有权使用的直链，应用不会抓取 B 站。',
            style: TextStyle(fontSize: 11, color: surfaces.faint),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (final scene in Soundscape.values)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: scene == Soundscape.fire ? 0 : 8,
                    ),
                    child: GestureDetector(
                      onTap: () => sound.toggle(scene),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: sound.active == scene
                              ? scheme.primary.withValues(alpha: 0.12)
                              : surfaces.cardMuted.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: sound.active == scene
                                ? scheme.primary.withValues(alpha: 0.45)
                                : Colors.transparent,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              switch (scene) {
                                Soundscape.rain => Icons.water_drop_outlined,
                                Soundscape.waves => Icons.waves_rounded,
                                Soundscape.fire =>
                                  Icons.local_fire_department_outlined,
                              },
                              size: 22,
                              color: sound.active == scene
                                  ? scheme.primary
                                  : surfaces.muted,
                            ),
                            const SizedBox(height: 7),
                            Text(
                              scene.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: sound.active == scene
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: sound.active == scene
                                    ? scheme.primary
                                    : surfaces.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.volume_down_rounded, size: 17, color: surfaces.faint),
              Expanded(
                child: Slider(value: sound.volume, onChanged: sound.setVolume),
              ),
              Icon(Icons.volume_up_rounded, size: 17, color: surfaces.faint),
            ],
          ),
          if (sound.customSupported) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '自定义音频',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: surfaces.muted,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: sound.loadingCustom
                      ? null
                      : () => _addCustomSound(context, sound),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('添加'),
                ),
              ],
            ),
            if (sound.customSounds.isEmpty)
              Text(
                '还没有自定义音频。支持 mp3 / wav / ogg 等直链。',
                style: TextStyle(fontSize: 10.5, color: surfaces.faint),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final custom in sound.customSounds)
                    InputChip(
                      label: Text(custom.name),
                      selected: sound.activeCustomId == custom.id,
                      onPressed: () => sound.toggleCustom(custom),
                      onDeleted: () => sound.removeCustom(custom),
                      deleteIcon: const Icon(Icons.close_rounded, size: 14),
                    ),
                ],
              ),
          ],
          if (sound.active != null || sound.activeCustomId != null)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: sound.stop,
                icon: const Icon(Icons.stop_rounded, size: 17),
                label: const Text('停止环境音'),
              ),
            ),
          if (sound.error != null) ...[
            const SizedBox(height: 10),
            Text(
              sound.error!,
              style: TextStyle(fontSize: 11, color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}
