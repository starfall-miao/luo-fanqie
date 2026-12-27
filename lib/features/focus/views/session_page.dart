import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/immersive/immersive_mode_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../../shared/widgets/tomato_mark.dart';
import '../../companion/luoluo_companion.dart';
import '../../guard/views/app_whitelist_sheet.dart';
import '../../companion/luoluo_mascot.dart';
import '../../settings/providers/settings_controller.dart';
import '../../weather/models/weather_snapshot.dart';
import '../../weather/providers/weather_controller.dart';
import '../../weather/views/weather_scene.dart';
import '../../soundscape/soundscape_controller.dart';
import '../../stats/models/interruption_event.dart';
import '../../stats/providers/stats_controller.dart';
import '../../tasks/models/task.dart';
import '../../timer/models/pomodoro_phase.dart';
import '../../timer/providers/pomodoro_controller.dart';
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
  late final String _dateLabel;
  late int _lastCompletedInCycle;
  bool _completed = false;
  bool _finishing = false;
  bool _allowPop = false;
  bool _guardEnabled = false;
  bool _graceActive = false;
  DateTime? _graceUntil;
  Timer? _graceTicker;
  final ValueNotifier<int> _graceRemaining = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = DateTime.now();
    _quote = _quotes[now.millisecondsSinceEpoch % _quotes.length];
    _dateLabel = '${now.month}月${now.day}日 · 周${weekdayShort(now)}';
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
    _graceRemaining.value = 180;
    _graceTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final until = _graceUntil;
      if (!mounted || until == null) {
        return;
      }
      final remaining = until.difference(DateTime.now());
      if (remaining.inMilliseconds <= 0) {
        _endGracePause();
        return;
      }
      final seconds = remaining.inSeconds.clamp(0, 180).toInt();
      _graceRemaining.value = seconds;
    });
  }

  void _endGracePause() {
    _graceTicker?.cancel();
    _graceTicker = null;
    if (!mounted) return;
    _graceRemaining.value = 0;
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
                      shape: const StadiumBorder(),
                      side: BorderSide.none,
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
    _graceRemaining.dispose();
    unawaited(_soundscape?.stop() ?? Future<void>.value());
    unawaited(_immersive.leave());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 800;
                final dialSize = math.min(
                  wide ? 340.0 : 310.0,
                  math.min(
                    constraints.maxWidth * (wide ? 0.38 : 0.82),
                    constraints.maxHeight * 0.55,
                  ),
                );
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 42 : 16,
                    wide ? 24 : 12,
                    wide ? 42 : 16,
                    28,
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
                            dateLabel: _dateLabel,
                            onMinimize: _minimize,
                            onTools: _showTools,
                            onSounds: _showSounds,
                          ),
                          const SizedBox(height: 16),
                          if (guardMissing)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _GuardWarningBanner(
                                onOpenSettings: _openAccessibilitySettings,
                              ),
                            ),
                          if (_graceActive)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _GraceBanner(
                                remaining: _graceRemaining,
                                onResume: _endGracePause,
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
                                    strict: strict,
                                    showMascot: companionOn,
                                    compact: false,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  flex: 6,
                                  child: _SessionCenter(
                                    completed: _completed,
                                    strict: strict,
                                    wide: true,
                                    dialSize: dialSize,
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
                              strict: strict,
                              showMascot: companionOn,
                              compact: true,
                            ),
                            const SizedBox(height: 12),
                            _SessionCenter(
                              completed: _completed,
                              strict: strict,
                              wide: false,
                              dialSize: dialSize,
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
  const _SessionBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final snapshot = context.select<WeatherController, WeatherSnapshot?>(
      (controller) => controller.enabled ? controller.snapshot : null,
    );
    if (snapshot != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: WeatherScene(snapshot: snapshot)),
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
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    final dark = context.isDark;
    final phase = context.select<PomodoroController, PomodoroPhase>(
      (timer) => timer.phase,
    );
    // 光晕颜色跟随主题色板与阶段切换，不再写死暖色。
    final swatch = switch (phase) {
      PomodoroPhase.focus => (scheme.primary, scheme.tertiary),
      PomodoroPhase.shortBreak => (scheme.tertiary, scheme.primary),
      PomodoroPhase.longBreak => (scheme.secondary, scheme.primary),
    };
    // 浅色用 primary/tertiaryContainer 叠出柔和主题渐变；深色与纯黑
    // 直接沿用 AppSurfaceColors 的 canvas，保证纯黑模式仍是黑底。
    final top = dark
        ? surfaces.canvasTop
        : Color.lerp(scheme.surface, scheme.primaryContainer, 0.28)!;
    final bottom = dark
        ? surfaces.canvasBottom
        : Color.lerp(scheme.surface, scheme.tertiaryContainer, 0.32)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            isComplex: false,
            willChange: false,
            painter: _SessionBackdropPainter(
              top: top,
              bottom: bottom,
              primary: swatch.$1,
              secondary: swatch.$2,
              dark: dark,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// 专注页背景：主题双色渐变 + 两团主题色光晕，合并为单层绘制并
/// 由 [RepaintBoundary] 隔离，计时每秒刷新时不会带动背景重绘。
class _SessionBackdropPainter extends CustomPainter {
  const _SessionBackdropPainter({
    required this.top,
    required this.bottom,
    required this.primary,
    required this.secondary,
    required this.dark,
  });

  final Color top;
  final Color bottom;
  final Color primary;
  final Color secondary;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ).createShader(rect),
    );

    final primaryCenter = Offset(size.width * 0.9, -size.height * 0.05);
    final primaryRadius = math.max(size.width, size.height) * 0.62;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            primary.withValues(alpha: dark ? 0.26 : 0.22),
            primary.withValues(alpha: dark ? 0.08 : 0.06),
            primary.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(
          Rect.fromCircle(center: primaryCenter, radius: primaryRadius),
        ),
    );

    final softCenter = Offset(-size.width * 0.06, size.height * 0.96);
    final softRadius = size.width * 0.7;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            secondary.withValues(alpha: dark ? 0.16 : 0.10),
            secondary.withValues(alpha: 0),
          ],
        ).createShader(
          Rect.fromCircle(center: softCenter, radius: softRadius),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _SessionBackdropPainter oldDelegate) {
    return oldDelegate.top != top ||
        oldDelegate.bottom != bottom ||
        oldDelegate.primary != primary ||
        oldDelegate.secondary != secondary ||
        oldDelegate.dark != dark;
  }
}

/// 学霸守护提示条：主题色容器 + 胶囊按钮。
class _GuardWarningBanner extends StatelessWidget {
  const _GuardWarningBanner({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: dark ? 0.36 : 0.62),
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Row(
        children: [
          Icon(
            Icons.shield_outlined,
            size: 17,
            color: scheme.onPrimaryContainer,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '开启「学霸守护」后，切到其他 App 时落落会弹出全屏提醒。',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.45,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: onOpenSettings,
            style: TextButton.styleFrom(
              foregroundColor: scheme.onPrimaryContainer,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: const Text('去开启'),
          ),
        ],
      ),
    );
  }
}

/// 暂停 3 分钟提示条：倒计时由 ValueNotifier 驱动，只重建这一行文案，
/// 不再每秒 setState 整个沉浸页。
class _GraceBanner extends StatelessWidget {
  const _GraceBanner({required this.remaining, required this.onResume});

  final ValueListenable<int> remaining;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = context.isDark;
    return ValueListenableBuilder<int>(
      valueListenable: remaining,
      builder: (context, seconds, _) {
        final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
        final rest = (seconds % 60).toString().padLeft(2, '0');
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          decoration: BoxDecoration(
            color: scheme.tertiaryContainer.withValues(
              alpha: dark ? 0.34 : 0.58,
            ),
            borderRadius: BorderRadius.circular(AppRadii.xl),
          ),
          child: Row(
            children: [
              Icon(
                Icons.pause_circle_outline_rounded,
                size: 17,
                color: scheme.onTertiaryContainer,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '暂停中 $minutes:$rest，落落会在结束后重新守护',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.45,
                      color: scheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: onResume,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onTertiaryContainer,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('回到专注'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SessionTopBar extends StatelessWidget {
  const _SessionTopBar({
    required this.strict,
    required this.completed,
    required this.dateLabel,
    required this.onMinimize,
    required this.onTools,
    required this.onSounds,
  });

  final bool strict;
  final bool completed;
  final String dateLabel;
  final VoidCallback onMinimize;
  final VoidCallback onTools;
  final VoidCallback onSounds;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: surfaces.card.withValues(alpha: context.isDark ? 0.78 : 0.86),
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
        child: Row(
          children: [
            if (!strict)
              CircleIconButton(
                icon: Icons.keyboard_arrow_down_rounded,
                tooltip: '最小化，继续计时',
                onPressed: onMinimize,
              )
            else
              AppBadge(
                label: completed ? '本轮完成' : '学霸模式',
                icon: Icons.shield_moon_outlined,
                color: scheme.primary,
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const TomatoMark(size: 17),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '落·番茄',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                letterSpacing: 1.2,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: surfaces.muted,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.3,
                      color: surfaces.faint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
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
        ),
      ),
    );
  }
}

class _SessionQuote extends StatelessWidget {
  const _SessionQuote({
    required this.quote,
    required this.strict,
    required this.showMascot,
    required this.compact,
  });

  final String quote;
  final bool strict;
  final bool showMascot;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final theme = Theme.of(context);
    return RepaintBoundary(
      child: SoftCard(
        radius: AppRadii.xl,
        padding: EdgeInsets.fromLTRB(
          compact ? 14 : 22,
          compact ? 14 : 22,
          compact ? 14 : 22,
          compact ? 14 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showMascot)
              LuoLuoCompanion(
                message: quote,
                mascotSize: compact ? 72 : 140,
                compact: compact,
                studying: true,
              )
            else
              Text(
                quote,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontSize: compact ? 20 : 24,
                  height: 1.5,
                  letterSpacing: 0.2,
                  color: context.onSurface,
                ),
              ),
            const SizedBox(height: 14),
            const _TaskPill(),
            if (strict) ...[
              const SizedBox(height: 12),
              Text(
                '已开启学霸模式：本轮结束前不能暂停或最小化。离开应用时落落会全屏提醒，可点「结束守护」退出。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: surfaces.faint,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 任务胶囊：只订阅选中待办的标题，不跟随计时器每秒重建。
class _TaskPill extends StatelessWidget {
  const _TaskPill();

  @override
  Widget build(BuildContext context) {
    final title = context.select<PomodoroController, String?>(
      (timer) => timer.selectedTask?.title,
    );
    if (title == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(
          alpha: context.isDark ? 0.42 : 0.6,
        ),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_florist_rounded,
            size: 15,
            color: scheme.onPrimaryContainer,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionCenter extends StatelessWidget {
  const _SessionCenter({
    required this.completed,
    required this.strict,
    required this.wide,
    required this.dialSize,
    required this.onFinish,
    required this.onMinimize,
    required this.onTools,
    required this.onGrace,
  });

  final bool completed;
  final bool strict;
  final bool wide;
  final double dialSize;
  final VoidCallback onFinish;
  final VoidCallback onMinimize;
  final VoidCallback onTools;
  final VoidCallback onGrace;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      radius: AppRadii.xl,
      padding: wide
          ? const EdgeInsets.fromLTRB(26, 24, 26, 22)
          : const EdgeInsets.fromLTRB(14, 18, 14, 16),
      child: completed
          ? const _CompletedCelebration()
          : _FocusStage(
              strict: strict,
              dialSize: dialSize,
              onFinish: onFinish,
              onMinimize: onMinimize,
              onTools: onTools,
              onGrace: onGrace,
            ),
    );
  }
}

/// 专注舞台：只有表盘订阅计时器，按钮与提示保持独立。
class _FocusStage extends StatelessWidget {
  const _FocusStage({
    required this.strict,
    required this.dialSize,
    required this.onFinish,
    required this.onMinimize,
    required this.onTools,
    required this.onGrace,
  });

  final bool strict;
  final double dialSize;
  final VoidCallback onFinish;
  final VoidCallback onMinimize;
  final VoidCallback onTools;
  final VoidCallback onGrace;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LiveTimerDial(maxSize: dialSize),
        const SizedBox(height: 16),
        if (!strict)
          _PlaybackRow(onMinimize: onMinimize, onFinish: onFinish)
        else
          _StrictActions(
            onTools: onTools,
            onGrace: onGrace,
            onFinish: onFinish,
          ),
        const SizedBox(height: 12),
        Text(
          strict ? '保持专注，落落在门口守着' : '离开这个页面，计时也会继续',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, height: 1.4, color: surfaces.faint),
        ),
      ],
    );
  }
}

/// 计时表盘是整页唯一跟随秒针重建的子树，并用 RepaintBoundary
/// 把它每帧的重绘限制在表盘内部。
class _LiveTimerDial extends StatelessWidget {
  const _LiveTimerDial({required this.maxSize});

  final double maxSize;

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<PomodoroController>();
    return RepaintBoundary(
      child: TimerDial(
        phase: timer.phase,
        status: timer.status,
        progress: timer.progress,
        remainingLabel: timer.remainingLabel,
        roundNumber: timer.roundNumber,
        rounds: timer.roundsPerLongBreak,
        completedInCycle: timer.completedInCycle,
        taskTitle: timer.selectedTask?.title,
        maxSize: maxSize,
      ),
    );
  }
}

class _PlaybackRow extends StatelessWidget {
  const _PlaybackRow({required this.onMinimize, required this.onFinish});

  final VoidCallback onMinimize;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final running = context.select<PomodoroController, bool>(
      (timer) => timer.isRunning,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        CircleIconButton(
          icon: Icons.vertical_align_bottom_rounded,
          tooltip: '最小化',
          onPressed: onMinimize,
        ),
        const SizedBox(width: 16),
        _PrimaryRoundButton(
          icon: running ? Icons.pause_rounded : Icons.play_arrow_rounded,
          onTap: () => context.read<PomodoroController>().toggle(),
        ),
        const SizedBox(width: 16),
        CircleIconButton(
          icon: Icons.stop_rounded,
          tooltip: '结束本轮',
          onPressed: onFinish,
        ),
      ],
    );
  }
}

class _StrictActions extends StatelessWidget {
  const _StrictActions({
    required this.onTools,
    required this.onGrace,
    required this.onFinish,
  });

  final VoidCallback onTools;
  final VoidCallback onGrace;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        OutlinedButton.icon(
          onPressed: onTools,
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          icon: const Icon(Icons.grid_view_rounded, size: 15),
          label: const Text('小工具'),
        ),
        TextButton.icon(
          onPressed: onGrace,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          icon: const Icon(Icons.pause_circle_outline_rounded, size: 15),
          label: const Text('暂停 3 分钟'),
        ),
        TextButton.icon(
          onPressed: onFinish,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          icon: const Icon(Icons.lock_open_rounded, size: 15),
          label: const Text('结束守护'),
        ),
      ],
    );
  }
}

/// 完成庆祝：只在庆祝态订阅今日统计，平时不参与重建。
class _CompletedCelebration extends StatelessWidget {
  const _CompletedCelebration();

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final theme = Theme.of(context);
    final stats = context.watch<StatsController>();
    final companionOn = context.select<SettingsController, bool>(
      (controller) => controller.settings.companionEnabled,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (companionOn)
          const LuoLuoMascot(size: 112, happy: true)
        else
          const TomatoMark(size: 82, withGlow: true),
        const SizedBox(height: 12),
        Text(
          '番茄落袋啦，落落抱抱你！',
          textAlign: TextAlign.center,
          style: theme.textTheme.displaySmall?.copyWith(fontSize: 22),
        ),
        const SizedBox(height: 8),
        Text(
          '今天已经收获 ${stats.todaySessions} 颗番茄 · ${stats.todayMinutes} 分钟',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, height: 1.5, color: surfaces.muted),
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: 220,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('回到番茄田'),
          ),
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
    final isPause = icon == Icons.pause_rounded;
    return Semantics(
      button: true,
      label: isPause ? '暂停' : '继续',
      child: Tooltip(
        message: isPause ? '暂停' : '继续',
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.primary,
                Color.lerp(scheme.primary, scheme.tertiary, 0.55)!,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.28),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 72,
                height: 72,
                child: Icon(icon, size: 34, color: scheme.onPrimary),
              ),
            ),
          ),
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
      leading: AppIconBox(icon: icon, size: 38, iconSize: 18, radius: 12),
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
                          borderRadius: BorderRadius.circular(AppRadii.xl),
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
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          custom.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      shape: const StadiumBorder(),
                      side: BorderSide.none,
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
