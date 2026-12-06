import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/immersive/immersive_mode_service.dart';
import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/decor/background_pattern.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../../shared/widgets/tomato_mark.dart';
import '../../settings/models/app_settings.dart';
import '../../settings/providers/settings_controller.dart';
import '../../stats/providers/stats_controller.dart';
import '../../stats/services/app_usage_service.dart';
import '../../sync/providers/sync_controller.dart';
import '../../guard/services/auto_lock_service.dart';
import '../../weather/models/weather_snapshot.dart';
import '../../guard/views/app_whitelist_sheet.dart';
import '../../sync/views/sync_settings_sheet.dart';
import 'security_page.dart';
import '../../tasks/providers/task_controller.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _focusExpanded = false;

  Future<void> _ensureStrictGuard(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    const service = ImmersiveModeService();
    final enabled = await service.isStrictGuardEnabled();
    if (enabled || !context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('开启学霸守护？'),
        content: const Text(
          '学霸模式可以用「无障碍置顶守护」在你切到其他 App 时，铺满屏幕提醒你回到专注，并在计时结束后自动回到落·番茄。\n\n'
          '它只读取当前前台应用的包名，不读取屏幕文字、密码或聊天内容。你可以随时关闭学霸模式，或在系统无障碍设置里停用服务。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('去开启'),
          ),
        ],
      ),
    );
    if (go == true) await service.openAccessibilitySettings();
  }

  Future<void> _ensureDnd(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    const service = ImmersiveModeService();
    final granted = await service.isDndAccessGranted();
    if (granted || !context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('允许专注时静音通知？'),
        content: const Text(
          '需要你在系统设置里授予「勿扰访问」权限。专注期间系统通知会静音，结束后自动恢复原来的勿扰状态；通知不会被删除，也不会被读取内容。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('去开启'),
          ),
        ],
      ),
    );
    if (go == true) await service.openDndAccessSettings();
  }

  Future<void> _pickWeatherCity(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '天气城市',
                style: Theme.of(sheetContext).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                '天气数据来自 Open-Meteo；只用于生成背景，不上传你的数据。',
                style: TextStyle(
                  fontSize: 11,
                  color: sheetContext.surfaces.muted,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final city in weatherCities)
                    ChoiceChip(
                      label: Text(city.name),
                      selected:
                          context
                              .read<SettingsController>()
                              .settings
                              .weatherCity ==
                          city.name,
                      onSelected: (_) =>
                          Navigator.of(sheetContext).pop(city.name),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || selected == null) return;
    context.read<SettingsController>().setWeatherCity(selected);
  }

  Future<void> _showAutoLockSetup(BuildContext context) async {
    const service = AutoLockService();
    final ignoring = await service.isIgnoringBatteryOptimizations();
    if (!context.mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('让锁机更准时'),
        content: Text(
          '自动锁机依赖系统闹钟。忽略电池优化可以减少应用被杀，自启动权限请在你的手机管家/系统设置里允许落·番茄。\n\n'
          '当前电池优化：${ignoring ? '已忽略' : '未忽略'}。部分定制系统即使授权也可能拦截后台启动，这种情况下会尽量改为通知提醒。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('autostart'),
            child: const Text('自启动设置'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('battery'),
            child: const Text('忽略电池优化'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (action == 'battery') {
      await service.requestIgnoreBatteryOptimizations();
    } else if (action == 'autostart') {
      await service.openAutostartSettings();
    }
  }

  Future<void> _pickAutoLockTime(BuildContext context) async {
    final settingsController = context.read<SettingsController>();
    final current = settingsController.settings;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: current.autoLockHour,
        minute: current.autoLockMinute,
      ),
    );
    if (picked == null) return;
    settingsController.setAutoLockTime(picked.hour, picked.minute);
  }

  Future<void> _pickAutoLockDuration(BuildContext context) async {
    final settingsController = context.read<SettingsController>();
    final selected = await showModalBottomSheet<int>(
      context: context,
      constraints: const BoxConstraints(maxWidth: 560),
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '锁机时长',
                style: Theme.of(sheetContext).textTheme.headlineSmall,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final minutes in [30, 45, 60, 120, 240, 480, 600, 720])
                    ChoiceChip(
                      label: Text('$minutes 分钟'),
                      selected:
                          settingsController.settings.autoLockMinutes ==
                          minutes,
                      onSelected: (_) =>
                          Navigator.of(sheetContext).pop(minutes),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null) settingsController.setAutoLockMinutes(selected);
  }

  Future<void> _ensureNotificationListener(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    const service = ImmersiveModeService();
    final enabled = await service.isNotificationListenerEnabled();
    if (enabled || !context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('允许拦截并放回通知？'),
        content: const Text(
          '需要你在系统设置中授予「通知使用权」。专注期间收到的新通知会被系统 snooze 收起，专注结束后由系统放回；不读取通知内容，也不伪造通知。这是系统勿扰不可用时的兜底。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('去开启'),
          ),
        ],
      ),
    );
    if (go == true) await service.openNotificationListenerSettings();
  }

  @override
  Widget build(BuildContext context) {
    final settingsController = context.watch<SettingsController>();
    final settings = settingsController.settings;
    final stats = context.watch<StatsController>();
    final tasks = context.watch<TaskController>();
    final sync = context.watch<SyncController>();

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final content = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(
                      eyebrow: '我的',
                      title: '偏好设置',
                      subtitle: '调整专注、锁机、白名单与同步方式。',
                    ),
                    const SizedBox(height: 20),
                    _ProfileCard(
                      streak: stats.streak,
                      totalSessions: stats.totalSessions,
                      todayMinutes: stats.todayMinutes,
                    ),
                    const SizedBox(height: 20),
                    _SettingRow(
                      icon: Icons.tune_rounded,
                      title: '专注增强',
                      subtitle: '专注节奏、学霸模式、锁机、白名单与通知',
                      value: _focusExpanded ? '收起' : '展开',
                      onTap: () =>
                          setState(() => _focusExpanded = !_focusExpanded),
                    ),
                    const SizedBox(height: 10),
                    if (_focusExpanded) ...[
                      const _SectionLabel(title: '专注节奏'),
                      const SizedBox(height: 9),
                      SoftCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        radius: 16,
                        child: Column(
                          children: [
                            _SettingRow(
                              icon: Icons.timer_rounded,
                              title: '专注时长',
                              subtitle: '一颗番茄有多久',
                              value: '${settings.focusMinutes} 分钟',
                              onTap: () async {
                                final result = await _showNumberSheet(
                                  context,
                                  title: '专注时长',
                                  description: '让一颗番茄刚好装下一段注意力。',
                                  value: settings.focusMinutes,
                                  min: 5,
                                  max: 90,
                                  step: 5,
                                  unit: '分钟',
                                  presets: const [15, 25, 45, 60],
                                );
                                if (result != null) {
                                  settingsController.setFocusMinutes(result);
                                }
                              },
                            ),
                            _RowDivider(),
                            _SettingRow(
                              icon: Icons.coffee_rounded,
                              title: '短休息',
                              subtitle: '每颗番茄之间的小憩',
                              value: '${settings.shortBreakMinutes} 分钟',
                              onTap: () async {
                                final result = await _showNumberSheet(
                                  context,
                                  title: '短休息',
                                  description: '起身伸个懒腰，让眼睛看看远处。',
                                  value: settings.shortBreakMinutes,
                                  min: 1,
                                  max: 30,
                                  step: 1,
                                  unit: '分钟',
                                  presets: const [3, 5, 10],
                                );
                                if (result != null) {
                                  settingsController.setShortBreakMinutes(
                                    result,
                                  );
                                }
                              },
                            ),
                            _RowDivider(),
                            _SettingRow(
                              icon: Icons.nights_stay_rounded,
                              title: '长休息',
                              subtitle: '完成一组番茄后的奖励',
                              value: '${settings.longBreakMinutes} 分钟',
                              onTap: () async {
                                final result = await _showNumberSheet(
                                  context,
                                  title: '长休息',
                                  description: '一组结束后，值得更从容的休息。',
                                  value: settings.longBreakMinutes,
                                  min: 5,
                                  max: 60,
                                  step: 5,
                                  unit: '分钟',
                                  presets: const [10, 15, 20, 30],
                                );
                                if (result != null) {
                                  settingsController.setLongBreakMinutes(
                                    result,
                                  );
                                }
                              },
                            ),
                            _RowDivider(),
                            _SettingRow(
                              icon: Icons.all_inclusive_rounded,
                              title: '长休息间隔',
                              subtitle: '每完成几颗番茄进入长休息',
                              value: '每 ${settings.roundsPerLongBreak} 颗',
                              onTap: () async {
                                final result = await _showNumberSheet(
                                  context,
                                  title: '长休息间隔',
                                  description: '一组番茄的数量，建议 3 到 5 颗。',
                                  value: settings.roundsPerLongBreak,
                                  min: 2,
                                  max: 8,
                                  step: 1,
                                  unit: '颗',
                                  presets: const [2, 3, 4, 5, 6],
                                );
                                if (result != null) {
                                  settingsController.setRoundsPerLongBreak(
                                    result,
                                  );
                                }
                              },
                            ),
                            _RowDivider(),
                            _SettingRow(
                              icon: Icons.flag_rounded,
                              title: '每日目标',
                              subtitle: '今天想专注多久',
                              value: '${settings.dailyGoalMinutes} 分钟',
                              onTap: () async {
                                final result = await _showNumberSheet(
                                  context,
                                  title: '每日目标',
                                  description: '一个够得着的目标，更容易被完成。',
                                  value: settings.dailyGoalMinutes,
                                  min: 30,
                                  max: 480,
                                  step: 30,
                                  unit: '分钟',
                                  presets: const [60, 90, 120, 180, 240],
                                );
                                if (result != null) {
                                  settingsController.setDailyGoalMinutes(
                                    result,
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const _SectionLabel(title: '自动化与提醒'),
                      const SizedBox(height: 9),
                      SoftCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        radius: 16,
                        child: Column(
                          children: [
                            _SwitchRow(
                              icon: Icons.play_circle_outline_rounded,
                              title: '自动开始休息',
                              subtitle: '专注结束后，小憩自动开始',
                              value: settings.autoStartBreak,
                              onChanged: settingsController.setAutoStartBreak,
                            ),
                            _RowDivider(),
                            _SwitchRow(
                              icon: Icons.autorenew_rounded,
                              title: '自动开始下一颗',
                              subtitle: '休息结束后，继续下一轮专注',
                              value: settings.autoStartFocus,
                              onChanged: settingsController.setAutoStartFocus,
                            ),
                            _RowDivider(),
                            _SwitchRow(
                              icon: Icons.notifications_active_outlined,
                              title: '系统通知',
                              subtitle: '结束计时后在通知栏提醒（Android）',
                              value: settings.notificationsEnabled,
                              onChanged:
                                  settingsController.setNotificationsEnabled,
                            ),
                            _RowDivider(),
                            _SwitchRow(
                              icon: Icons.shield_moon_outlined,
                              title: '学霸模式',
                              subtitle: '切换 App 时全屏提醒，计时结束自动回来（Android 无障碍守护）',
                              value: settings.strictMode,
                              onChanged: (value) async {
                                settingsController.setStrictMode(value);
                                if (value) await _ensureStrictGuard(context);
                              },
                            ),
                            if (!kIsWeb &&
                                defaultTargetPlatform ==
                                    TargetPlatform.android) ...[
                              _RowDivider(),
                              _SwitchRow(
                                icon: Icons.fullscreen_rounded,
                                title: '置顶全屏提醒',
                                subtitle: '离开应用时全屏提醒；需要无障碍守护',
                                value: settings.strictOverlay,
                                onChanged: (value) async {
                                  settingsController.setStrictOverlay(value);
                                  if (value) await _ensureStrictGuard(context);
                                },
                              ),
                              _RowDivider(),
                              _SwitchRow(
                                icon: Icons.lock_outline_rounded,
                                title: '锁定任务',
                                subtitle: '禁止桌面与多任务，开始时会由系统确认',
                                value: settings.strictLockTask,
                                onChanged: settingsController.setStrictLockTask,
                              ),
                              _RowDivider(),
                              _SwitchRow(
                                icon: Icons.notifications_off_outlined,
                                title: '专注时静音通知',
                                subtitle: '开启系统勿扰，结束后恢复；不读取通知内容',
                                value: settings.strictDnd,
                                onChanged: (value) async {
                                  settingsController.setStrictDnd(value);
                                  if (value) await _ensureDnd(context);
                                },
                              ),
                              _RowDivider(),
                              _SwitchRow(
                                icon: Icons.visibility_off_outlined,
                                title: '免打扰兜底',
                                subtitle: '系统勿扰不可用时，用通知 snooze 拦截并放回',
                                value: settings.strictSnoozeNotifications,
                                onChanged: (value) async {
                                  settingsController
                                      .setStrictSnoozeNotifications(value);
                                  if (value) {
                                    await _ensureNotificationListener(context);
                                  }
                                },
                              ),
                              _RowDivider(),
                              _SettingRow(
                                icon: Icons.event_available_rounded,
                                title: '本月退出机会',
                                subtitle: '提前结束严格专注会消耗一次，每月自动恢复三次',
                                value:
                                    '剩余 ${settingsController.strictExitsRemaining}/3',
                                onTap: null,
                              ),
                              _RowDivider(),
                              _SwitchRow(
                                icon: Icons.schedule_rounded,
                                title: '睡眠 / 重要时段锁机',
                                subtitle: '到点进入锁机，直到设定时长结束；尽量用后台闹钟拉起',
                                value: settings.autoLockEnabled,
                                onChanged:
                                    settingsController.setAutoLockEnabled,
                              ),
                              if (settings.autoLockEnabled) ...[
                                _RowDivider(),
                                _SettingRow(
                                  icon: Icons.alarm_rounded,
                                  title: '每天开始时间',
                                  subtitle: '每天这个时间自动开始严格专注',
                                  value:
                                      '${settings.autoLockHour.toString().padLeft(2, '0')}:${settings.autoLockMinute.toString().padLeft(2, '0')}',
                                  onTap: () => _pickAutoLockTime(context),
                                ),
                                _RowDivider(),
                                _SettingRow(
                                  icon: Icons.timelapse_rounded,
                                  title: '锁机时长（可跨夜）',
                                  subtitle: '自动锁机开始后持续的时间',
                                  value: '${settings.autoLockMinutes} 分钟',
                                  onTap: () => _pickAutoLockDuration(context),
                                ),
                                _RowDivider(),
                                _SettingRow(
                                  icon: Icons.battery_saver_outlined,
                                  title: '后台准时准备',
                                  subtitle: '忽略电池优化并允许自启动，减少被系统限制',
                                  value: '',
                                  onTap: () => _showAutoLockSetup(context),
                                ),
                              ],
                              _RowDivider(),
                              _SettingRow(
                                icon: Icons.apps_rounded,
                                title: '应用白名单',
                                subtitle: '严格专注时允许打开的应用；为空则不允许其他 App',
                                value: settings.whitelistPackages.isEmpty
                                    ? '未设置'
                                    : '${settings.whitelistPackages.length} 个',
                                onTap: () => showAppWhitelistPicker(context),
                              ),
                              _RowDivider(),
                              _SettingRow(
                                icon: Icons.accessibility_new_rounded,
                                title: '学霸守护设置',
                                subtitle: '打开系统无障碍设置，开启或关闭置顶守护',
                                value: '',
                                onTap: () => const ImmersiveModeService()
                                    .openAccessibilitySettings(),
                              ),
                            ],
                            _RowDivider(),
                            _SwitchRow(
                              icon: Icons.volume_up_outlined,
                              title: '声音提醒',
                              subtitle: '番茄完成时播放提示音',
                              value: settings.soundEnabled,
                              onChanged: settingsController.setSoundEnabled,
                            ),
                            _RowDivider(),
                            _SwitchRow(
                              icon: Icons.vibration_rounded,
                              title: '震动反馈',
                              subtitle: '完成番茄时轻轻震动一下',
                              value: settings.hapticsEnabled,
                              onChanged: settingsController.setHapticsEnabled,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    const SizedBox(height: 20),
                    const _SectionLabel(title: '主模式'),
                    const SizedBox(height: 9),
                    SoftCard(
                      padding: const EdgeInsets.all(14),
                      radius: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SegmentedButton<PrimaryMode>(
                            segments: [
                              for (final mode in PrimaryMode.values)
                                ButtonSegment(
                                  value: mode,
                                  label: Text(mode.label),
                                  icon: Icon(
                                    mode == PrimaryMode.guard
                                        ? Icons.shield_outlined
                                        : Icons.timer_outlined,
                                  ),
                                ),
                            ],
                            selected: {settings.primaryMode},
                            onSelectionChanged: (selection) =>
                                settingsController.setPrimaryMode(
                                  selection.first,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            settings.primaryMode.hint,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.surfaces.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel(title: '外观'),
                    const SizedBox(height: 9),
                    SoftCard(
                      padding: const EdgeInsets.all(8),
                      radius: 16,
                      child: Row(
                        children: [
                          for (final mode in AppThemeMode.values)
                            Expanded(
                              child: _ThemeOption(
                                mode: mode,
                                selected: settings.themeMode == mode,
                                onTap: () =>
                                    settingsController.setThemeMode(mode),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SoftCard(
                      padding: const EdgeInsets.all(14),
                      radius: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.palette_outlined,
                                size: 18,
                                color: context.surfaces.muted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '背景纹理',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '纯矢量绘制，不增加安装包体积',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.surfaces.faint,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                settings.backgroundPattern.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final pattern in BackgroundPattern.values)
                                _PatternChip(
                                  pattern: pattern,
                                  selected:
                                      settings.backgroundPattern == pattern,
                                  onTap: () => settingsController
                                      .setBackgroundPattern(pattern),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SoftCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      radius: 16,
                      child: Column(
                        children: [
                          _SwitchRow(
                            icon: Icons.blur_on_rounded,
                            title: '毛玻璃效果',
                            subtitle: '更通透，但低端设备可能掉帧；关闭更流畅',
                            value: settings.glassEffects,
                            onChanged: settingsController.setGlassEffects,
                          ),
                          _RowDivider(),
                          _SwitchRow(
                            icon: Icons.pets_rounded,
                            title: '落落看板娘',
                            subtitle: '让猫娘落落陪你一起专注',
                            value: settings.companionEnabled,
                            onChanged: settingsController.setCompanionEnabled,
                          ),
                          _RowDivider(),
                          _SwitchRow(
                            icon: Icons.cloud_outlined,
                            title: '天气背景',
                            subtitle: '根据所选城市天气改变专注背景；缓存可离线',
                            value: settings.weatherBackgroundEnabled,
                            onChanged:
                                settingsController.setWeatherBackgroundEnabled,
                          ),
                          if (settings.weatherBackgroundEnabled) ...[
                            _RowDivider(),
                            _SettingRow(
                              icon: Icons.location_city_rounded,
                              title: '天气城市',
                              subtitle: '不申请定位；只请求所选城市的天气',
                              value: settings.weatherCity,
                              onTap: () => _pickWeatherCity(context),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel(title: '数据'),
                    const SizedBox(height: 9),
                    SoftCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      radius: 16,
                      child: Column(
                        children: [
                          _SettingRow(
                            icon: Icons.cleaning_services_outlined,
                            title: '清除已完成任务',
                            subtitle: tasks.completed.isEmpty
                                ? '暂时没有已完成任务'
                                : '共 ${tasks.completed.length} 个，专注记录会保留',
                            value: '',
                            onTap: () async {
                              if (tasks.completed.isEmpty) return;
                              final confirmed = await showConfirmDialog(
                                context,
                                title: '清除已完成任务？',
                                message:
                                    '将移除 ${tasks.completed.length} 个已完成任务，专注记录和统计数据不会受到影响。',
                                confirmText: '清除',
                                destructive: true,
                              );
                              if (!confirmed || !context.mounted) return;
                              final count = tasks.clearCompleted();
                              HapticFeedback.mediumImpact();
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(content: Text('已清理 $count 个任务')),
                                );
                            },
                          ),
                          _RowDivider(),
                          _SettingRow(
                            icon: Icons.delete_sweep_outlined,
                            title: '清空专注记录',
                            subtitle: stats.totalSessions == 0
                                ? '还没有专注记录'
                                : '共 $stats.totalSessions 条，无法恢复',
                            value: '',
                            onTap: () async {
                              if (stats.totalSessions == 0) return;
                              final confirmed = await showConfirmDialog(
                                context,
                                title: '清空所有专注记录？',
                                message: '统计图表和连续天数将被重置，已收获的任务番茄数不会改变。此操作无法撤销。',
                                confirmText: '清空',
                                destructive: true,
                              );
                              if (!confirmed || !context.mounted) return;
                              stats.clearAll();
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(content: Text('专注记录已清空')),
                                );
                            },
                          ),
                          if (!kIsWeb &&
                              defaultTargetPlatform ==
                                  TargetPlatform.android) ...[
                            _RowDivider(),
                            _SettingRow(
                              icon: Icons.query_stats_rounded,
                              title: '应用使用情况',
                              subtitle: '需要系统使用情况访问；只在统计页展示汇总',
                              value: '去授权',
                              onTap: () =>
                                  const AppUsageService().openAccessSettings(),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel(title: '跨设备同步'),
                    const SizedBox(height: 9),
                    SoftCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      radius: 16,
                      child: Column(
                        children: [
                          _SettingRow(
                            icon: Icons.cloud_sync_rounded,
                            title: '文件服务器同步',
                            subtitle: sync.isConfigured
                                ? (sync.lastError ??
                                      (sync.autoSync ? '自动同步已开启' : '手动同步'))
                                : 'WebDAV / Alist / FTP，自建才安全',
                            value: sync.statusLabel,
                            onTap: () => showSyncSettings(context),
                          ),
                          if (sync.isConfigured) ...[
                            _RowDivider(),
                            _SettingRow(
                              icon: Icons.sync_rounded,
                              title: '立即同步',
                              subtitle: sync.lastSyncAt == null
                                  ? '还没有同步过'
                                  : '上次同步 ${relativeDayLabel(sync.lastSyncAt!)} ${clockLabel(sync.lastSyncAt!)}',
                              value: sync.isSyncing ? '同步中…' : '',
                              onTap: sync.isSyncing
                                  ? null
                                  : () async {
                                      final ok = await sync.syncNow();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                        ..hideCurrentSnackBar()
                                        ..showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              ok
                                                  ? '同步完成，任务和专注记录已合并'
                                                  : (sync.lastError ?? '同步失败'),
                                            ),
                                          ),
                                        );
                                    },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const _SectionLabel(title: '关于落·番茄'),
                    const SizedBox(height: 9),
                    SoftCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      radius: 16,
                      child: Column(
                        children: [
                          _SettingRow(
                            icon: Icons.shield_outlined,
                            title: '只属于你的数据',
                            subtitle: '所有任务与记录只保存在本机',
                            value: '',
                            onTap: null,
                          ),
                          _RowDivider(),
                          _SettingRow(
                            icon: Icons.verified_user_outlined,
                            title: '安全与权限',
                            subtitle: '数据去向、按需权限与文件服务器说明',
                            value: '',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SecurityPage(),
                              ),
                            ),
                          ),
                          _RowDivider(),
                          _SettingRow(
                            icon: Icons.info_outline_rounded,
                            title: '版本',
                            subtitle: '落·番茄',
                            value: '2.2.0',
                            onTap: () => showLicensePage(
                              context: context,
                              applicationName: '落·番茄',
                              applicationVersion: '2.2.0',
                              applicationLegalese: '把时间种成番茄。',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const Center(child: TomatoMark(size: 34)),
                    const SizedBox(height: 10),
                    Center(
                      child: Text(
                        '落·番茄 · 把时间种成番茄',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 0.8,
                          color: context.surfaces.faint,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        '用 Flutter 认真制作',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: context.surfaces.faint.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  ],
                );
                if (constraints.maxWidth < 940) return content;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: content),
                    const SizedBox(width: 24),
                    SizedBox(
                      width: 300,
                      child: _SettingsSidebar(
                        sync: sync,
                        stats: stats,
                        settings: settings,
                      ),
                    ),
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

class _SettingsSidebar extends StatelessWidget {
  const _SettingsSidebar({
    required this.sync,
    required this.stats,
    required this.settings,
  });

  final SyncController sync;
  final StatsController stats;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final progress = settings.dailyGoalMinutes == 0
        ? 0.0
        : stats.todayMinutes / settings.dailyGoalMinutes;
    return Column(
      children: [
        SoftCard(
          padding: const EdgeInsets.all(18),
          radius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.today_rounded, size: 16, color: scheme.primary),
                  const SizedBox(width: 7),
                  Text(
                    '今日专注',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: surfaces.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '${stats.todayMinutes}',
                style: TextStyle(
                  fontSize: 34,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: context.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '分钟 · ${stats.todaySessions} 颗番茄 · 连续 ${stats.streak} 天',
                style: TextStyle(fontSize: 10.5, color: surfaces.faint),
              ),
              const SizedBox(height: 12),
              SoftProgressBar(value: progress, height: 6),
              const SizedBox(height: 8),
              Text(
                '目标 ${settings.dailyGoalMinutes} 分钟',
                style: TextStyle(fontSize: 10, color: surfaces.faint),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SoftCard(
          padding: const EdgeInsets.all(18),
          radius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.cloud_sync_rounded,
                    size: 16,
                    color: sync.isConfigured ? scheme.primary : surfaces.faint,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '同步状态',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: surfaces.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                sync.isConfigured
                    ? (sync.autoSync ? '自动同步已开启' : '手动同步')
                    : '未开启，数据只在本机',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                sync.lastError ??
                    (sync.lastSyncAt == null
                        ? '只连接你自己填写的文件服务器。'
                        : '上次同步 ${relativeDayLabel(sync.lastSyncAt!)} ${clockLabel(sync.lastSyncAt!)}'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.55,
                  color: surfaces.faint,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => showSyncSettings(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(sync.isConfigured ? '管理同步' : '开启同步'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SoftCard(
          padding: const EdgeInsets.all(18),
          radius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.eco_rounded, size: 16, color: surfaces.faint),
                  const SizedBox(width: 7),
                  Text(
                    '桌面小贴士',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: surfaces.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                '把窗口放在屏幕一侧，拨一颗番茄，让桌面也成为一个安静的自习室。',
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.7,
                  color: surfaces.faint,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.streak,
    required this.totalSessions,
    required this.todayMinutes,
  });

  final int streak;
  final int totalSessions;
  final int todayMinutes;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      radius: 18,
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.primary.withValues(
                alpha: context.isDark ? 0.18 : 0.09,
              ),
              border: Border.all(color: surfaces.border.withValues(alpha: 0.9)),
            ),
            alignment: Alignment.center,
            child: const TomatoMark(size: 34),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '番茄种植者',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontSize: 19),
                ),
                const SizedBox(height: 5),
                Text(
                  totalSessions == 0
                      ? '今天也来种下第一颗番茄吧'
                      : '已种下 $totalSessions 颗番茄 · 今日 $todayMinutes 分钟',
                  style: TextStyle(fontSize: 11, color: surfaces.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InfoPill(
            icon: Icons.local_fire_department_rounded,
            label: '$streak 天',
            color: streak > 0 ? AppPalette.tomato : surfaces.muted,
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.6,
          color: context.surfaces.muted,
        ),
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 58, right: 16),
      child: Divider(
        height: 1,
        color: context.surfaces.border.withValues(alpha: 0.55),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(
                  alpha: context.isDark ? 0.15 : 0.075,
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 17, color: scheme.primary),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: context.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.45,
                      color: surfaces.faint,
                    ),
                  ),
                ],
              ),
            ),
            if (value.isNotEmpty)
              Text(
                value,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: surfaces.muted,
                ),
              ),
            if (onTap != null) ...[
              const SizedBox(width: 3),
              Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: surfaces.faint,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(
                alpha: context.isDark ? 0.15 : 0.075,
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: scheme.primary),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 10.5, color: surfaces.faint),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: (next) {
              HapticFeedback.selectionClick();
              onChanged(next);
            },
          ),
        ],
      ),
    );
  }
}

class _PatternChip extends StatelessWidget {
  const _PatternChip({
    required this.pattern,
    required this.selected,
    required this.onTap,
  });

  final BackgroundPattern pattern;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: context.isDark ? 0.2 : 0.1)
              : surfaces.cardMuted.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? scheme.primary.withValues(alpha: 0.35)
                : surfaces.border.withValues(alpha: 0.6),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              pattern.icon,
              size: 16,
              color: selected ? scheme.primary : surfaces.muted,
            ),
            const SizedBox(width: 6),
            Text(
              pattern.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? scheme.primary : surfaces.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final AppThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = context.surfaces;
    final (label, icon) = switch (mode) {
      AppThemeMode.system => ('跟随系统', Icons.brightness_auto_rounded),
      AppThemeMode.light => ('浅色', Icons.light_mode_rounded),
      AppThemeMode.dark => ('深色', Icons.dark_mode_rounded),
    };
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 13),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: context.isDark ? 0.2 : 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? scheme.primary.withValues(alpha: 0.3)
                : Colors.transparent,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? scheme.primary : surfaces.muted,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? scheme.primary : surfaces.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<int?> _showNumberSheet(
  BuildContext context, {
  required String title,
  required String description,
  required int value,
  required int min,
  required int max,
  required int step,
  required String unit,
  required List<int> presets,
}) {
  var current = value;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (sheetContext) {
      final surfaces = sheetContext.surfaces;
      final scheme = Theme.of(sheetContext).colorScheme;
      return StatefulBuilder(
        builder: (context, setModalState) {
          final safePresets = presets
              .where((preset) => preset >= min && preset <= max)
              .toList();
          return SingleChildScrollView(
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
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 5),
                Text(
                  description,
                  style: TextStyle(fontSize: 11.5, color: surfaces.muted),
                ),
                const SizedBox(height: 22),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$current',
                        style: TextStyle(
                          fontSize: 54,
                          height: 1,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        unit,
                        style: TextStyle(fontSize: 13, color: surfaces.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Slider(
                  value: current.toDouble(),
                  min: min.toDouble(),
                  max: max.toDouble(),
                  divisions: ((max - min) / step).round().clamp(1, 1000),
                  onChanged: (value) => setModalState(
                    () => current = (value / step).round() * step,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$min',
                        style: TextStyle(fontSize: 10, color: surfaces.faint),
                      ),
                      Text(
                        '$max',
                        style: TextStyle(fontSize: 10, color: surfaces.faint),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in safePresets)
                      GestureDetector(
                        onTap: () => setModalState(() => current = preset),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: current == preset
                                ? scheme.primary.withValues(alpha: 0.12)
                                : surfaces.cardMuted.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$preset $unit',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: current == preset
                                  ? scheme.primary
                                  : surfaces.muted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 26),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(current),
                    child: const Text('保存'),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
