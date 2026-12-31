import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/immersive/immersive_mode_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../growth/models/growth_item.dart';
import '../../growth/providers/growth_controller.dart';
import '../../integration/services/capture_service.dart';
import '../../integration/services/target_app_service.dart';
import '../../settings/models/app_settings.dart';
import '../../settings/providers/settings_controller.dart';
import '../../stats/services/app_usage_service.dart';
import '../services/auto_lock_service.dart';
import 'app_whitelist_sheet.dart';

/// 守护页可自动检测的权限数量（自启动权限需用户手动确认）。
const int _kDetectablePermissions = 5;

class GuardPage extends StatefulWidget {
  const GuardPage({super.key, required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  State<GuardPage> createState() => _GuardPageState();
}

class _GuardPageState extends State<GuardPage> with WidgetsBindingObserver {
  static const _immersive = ImmersiveModeService();
  static const _usage = AppUsageService();
  static const _autoLock = AutoLockService();
  static const _capture = CaptureService();

  bool? _accessibility;
  bool? _notificationListener;
  bool? _dnd;
  bool? _usageAccess;
  bool? _battery;
  bool _loading = true;
  bool? _captureEnabled;
  late Future<TargetAppStatus> _targetFuture;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _targetFuture = _inspectTarget();
    _loadStatuses();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _primeCapture();
      await _checkPendingCapture();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadStatuses();
      _checkPendingCapture();
      if (!mounted) return;
      setState(() => _targetFuture = _inspectTarget());
    }
  }

  Future<TargetAppStatus> _inspectTarget() {
    return const TargetAppService().inspect(
      packageName: 'com.plan.kot32.tomatotime',
      fallbackLabel: '番茄ToDo',
    );
  }

  Future<void> _primeCapture() async {
    if (!mounted) return;
    final settings = context.read<SettingsController>().settings;
    await _capture.setTarget(settings.targetAppPackage);
    final enabled = await _capture.isEnabled();
    if (mounted) setState(() => _captureEnabled = enabled);
  }

  Future<void> _loadStatuses() async {
    final accessibility = await _immersive.isStrictGuardEnabled();
    final listener = await _immersive.isNotificationListenerEnabled();
    final dnd = await _immersive.isDndAccessGranted();
    final usage = await _usage.hasAccess();
    final battery = await _autoLock.isIgnoringBatteryOptimizations();
    final capture = await _capture.isEnabled();
    if (!mounted) return;
    setState(() {
      _accessibility = accessibility;
      _notificationListener = listener;
      _dnd = dnd;
      _usageAccess = usage;
      _battery = battery;
      _captureEnabled = capture;
      _loading = false;
    });
  }

  /// 手动刷新：同时重新检测番茄 ToDo 的安装状态。
  Future<void> _refreshAll() async {
    if (_loading || !mounted) return;
    setState(() {
      _loading = true;
      _targetFuture = _inspectTarget();
    });
    await _loadStatuses();
  }

  Future<void> _checkPendingCapture() async {
    if (!mounted) return;
    final texts = await _capture.consumePending();
    if (!mounted || texts.isEmpty) return;
    await _showCapturePreview(texts);
  }

  Future<void> _showCapturePreview(List<String> texts) async {
    final selected = <int>{for (var i = 0; i < texts.length; i += 1) i};
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => FractionallySizedBox(
          heightFactor: 0.82,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.surfaces.border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppIconBox(
                      icon: Icons.download_rounded,
                      size: 40,
                      iconSize: 20,
                      radius: 13,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '预览抓取内容',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '选择要导入为成长项目的文字；原页面内容不会被修改。',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.surfaces.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    itemCount: texts.length,
                    itemBuilder: (context, index) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: selected.contains(index),
                      onChanged: (value) => setSheetState(() {
                        if (value == true) {
                          selected.add(index);
                        } else {
                          selected.remove(index);
                        }
                      }),
                      title: Text(
                        texts[index],
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: selected.isEmpty
                        ? null
                        : () => Navigator.of(sheetContext).pop(true),
                    child: Text('导入 ${selected.length} 项'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final growth = context.read<GrowthController>();
    growth.ensureArea('番茄ToDo导入');
    for (final index in selected) {
      final text = texts[index];
      final type =
          text.contains('每天') || text.contains('每日') || text.contains('习惯')
          ? GrowthType.habit
          : text.contains('学习') ||
                text.contains('课程') ||
                text.contains('阅读') ||
                text.contains('单词')
          ? GrowthType.learning
          : GrowthType.goal;
      growth.add(
        GrowthItem(
          id: 'imported-${DateTime.now().microsecondsSinceEpoch}-$index',
          title: text.length > 60 ? text.substring(0, 60) : text,
          type: type,
          area: '番茄ToDo导入',
          createdAt: DateTime.now(),
        ),
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已导入 ${selected.length} 项到成长模块')));
  }

  /// 打开导入入口弹层：说明步骤，并根据页面导入权限状态给出下一步操作。
  Future<void> _openImportSheet(BuildContext context) async {
    final settings = context.read<SettingsController>().settings;
    final enabled = _captureEnabled == true;
    final surfaces = context.surfaces;
    final action = await showModalBottomSheet<_ImportSheetAction>(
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
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (sheetContext) => _ImportSheet(
        enabled: enabled,
        onOpenSettings: () =>
            Navigator.of(sheetContext).pop(_ImportSheetAction.openSettings),
        onOpenTarget: () =>
            Navigator.of(sheetContext).pop(_ImportSheetAction.openTarget),
        onCheckPending: () =>
            Navigator.of(sheetContext).pop(_ImportSheetAction.checkPending),
      ),
    );
    if (!mounted || action == null) return;
    if (action == _ImportSheetAction.openSettings) {
      await _capture.openSettings();
      if (mounted) await _loadStatuses();
    } else if (action == _ImportSheetAction.checkPending) {
      await _checkPendingCapture();
    } else if (action == _ImportSheetAction.openTarget) {
      await const TargetAppService().launch(settings.targetAppPackage);
    }
  }

  Widget _buildOverview(
    BuildContext context, {
    required AppSettings settings,
    required int granted,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final dark = context.isDark;
    final heroColor = scheme.primaryContainer;
    final onHero = scheme.onPrimaryContainer;
    final softHero = Color.lerp(
      heroColor,
      scheme.surface,
      dark ? 0.38 : 0.46,
    )!;
    final hh = settings.autoLockHour.toString().padLeft(2, '0');
    final mm = settings.autoLockMinute.toString().padLeft(2, '0');
    final captureValue = _captureEnabled == null
        ? '检查中'
        : (_captureEnabled == true ? '已开启' : '未开启');
    return SoftCard(
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(18),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [heroColor, softHero],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<TargetAppStatus>(
            future: _targetFuture,
            builder: (context, snapshot) {
              final waiting = snapshot.connectionState != ConnectionState.done;
              final status = snapshot.data;
              final installed = !waiting && (status?.installed ?? false);
              final label = status?.label ?? settings.targetAppLabel;
              final badgeLabel = waiting
                  ? '检查中'
                  : (installed ? '已就绪' : '未检测到');
              final statusLine = waiting
                  ? '正在检查应用安装状态…'
                  : installed
                  ? '$label 已就绪，可直接联动打开'
                  : '未检测到 $label，请确认已安装';
              final tone = waiting
                  ? onHero
                  : (installed ? scheme.primary : scheme.error);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppIconBox(
                        icon: Icons.shield_rounded,
                        size: 40,
                        iconSize: 20,
                        radius: 13,
                        color: onHero,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '番茄 ToDo 联动',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                height: 1.25,
                                fontWeight: FontWeight.w700,
                                color: onHero,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              status?.packageName ??
                                  'com.plan.kot32.tomatotime',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                letterSpacing: 0.1,
                                color: onHero.withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      AppBadge(
                        label: badgeLabel,
                        color: tone,
                        filled: !waiting,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          statusLine,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.4,
                            color: onHero.withValues(alpha: 0.68),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: onHero.withValues(alpha: dark ? 0.12 : 0.08),
              borderRadius: BorderRadius.circular(AppRadii.lg),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _OverviewMetric(
                    label: '权限已开启',
                    value: _loading
                        ? '检查中'
                        : '$granted/$_kDetectablePermissions',
                    labelColor: onHero.withValues(alpha: 0.72),
                    valueColor: onHero,
                  ),
                ),
                _OverviewDivider(color: onHero.withValues(alpha: 0.16)),
                Expanded(
                  child: _OverviewMetric(
                    label: '下一次锁机',
                    value: settings.autoLockEnabled ? '$hh:$mm' : '未开启',
                    labelColor: onHero.withValues(alpha: 0.72),
                    valueColor: onHero,
                  ),
                ),
                _OverviewDivider(color: onHero.withValues(alpha: 0.16)),
                Expanded(
                  child: _OverviewMetric(
                    label: '页面导入',
                    value: captureValue,
                    labelColor: onHero.withValues(alpha: 0.72),
                    valueColor: onHero,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: onHero,
                  side: BorderSide(color: onHero.withValues(alpha: 0.24)),
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                onPressed: () => _openImportSheet(context),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('导入数据'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: onHero,
                  side: BorderSide(color: onHero.withValues(alpha: 0.24)),
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                onPressed: () => const TargetAppService().launch(
                  settings.targetAppPackage,
                ),
                child: const Text('打开番茄ToDo'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                onPressed: widget.onOpenSettings,
                child: const Text('权限与锁机设置'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _permissionRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool? enabled,
    required Future<void> Function() onTap,
    String? value,
    String? subtitle,
  }) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final checking = enabled == null && value == null;
    final statusText =
        value ?? (checking ? '检查中' : (enabled == true ? '已开启' : '去开启'));
    final tone = checking
        ? surfaces.faint
        : (enabled == true
              ? AppPalette.sage
              : (value != null ? scheme.primary : AppPalette.tomato));
    return AppSettingRow(
      icon: icon,
      title: label,
      subtitle: subtitle,
      accent: enabled == true
          ? AppPalette.sage
          : (checking ? surfaces.faint : null),
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppBadge(label: statusText, color: tone),
          const SizedBox(width: 2),
          Icon(Icons.chevron_right_rounded, size: 18, color: surfaces.faint),
        ],
      ),
    );
  }

  Widget _buildPermissionsSection(
    BuildContext context, {
    required int granted,
    required bool allPermissions,
  }) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final statusLabel = _loading
        ? '检查中'
        : '$granted/$_kDetectablePermissions 已开启';
    final statusColor = _loading
        ? surfaces.muted
        : (allPermissions ? AppPalette.sage : scheme.primary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: '系统权限',
          subtitle: _loading ? '正在检查…' : '点击进入对应系统设置',
          icon: Icons.verified_user_outlined,
          trailing: AppBadge(label: statusLabel, color: statusColor),
        ),
        AppGroup(
          children: [
            _permissionRow(
              context,
              icon: Icons.accessibility_new_rounded,
              label: '无障碍守护',
              enabled: _accessibility,
              onTap: _immersive.openAccessibilitySettings,
            ),
            _permissionRow(
              context,
              icon: Icons.notifications_active_outlined,
              label: '通知使用权',
              enabled: _notificationListener,
              onTap: _immersive.openNotificationListenerSettings,
            ),
            _permissionRow(
              context,
              icon: Icons.do_not_disturb_on_outlined,
              label: '勿扰访问',
              enabled: _dnd,
              onTap: _immersive.openDndAccessSettings,
            ),
            _permissionRow(
              context,
              icon: Icons.analytics_outlined,
              label: '应用使用情况',
              enabled: _usageAccess,
              onTap: _usage.openAccessSettings,
            ),
            _permissionRow(
              context,
              icon: Icons.battery_saver_outlined,
              label: '忽略电池优化',
              enabled: _battery,
              onTap: _autoLock.requestIgnoreBatteryOptimizations,
            ),
            _permissionRow(
              context,
              icon: Icons.memory_rounded,
              label: '自启动权限',
              enabled: null,
              value: '去设置',
              subtitle: '系统不提供检测，请手动确认',
              onTap: _autoLock.openAutostartSettings,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLockSection(BuildContext context, AppSettings settings) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final enabled = settings.autoLockEnabled;
    final hh = settings.autoLockHour.toString().padLeft(2, '0');
    final mm = settings.autoLockMinute.toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: '锁机计划',
          subtitle: enabled
              ? '到点自动进入锁机，守住睡眠与重要时段'
              : '尚未设置睡眠 / 重要时段锁机',
          icon: Icons.lock_clock_rounded,
          trailing: AppBadge(
            label: enabled ? '已开启' : '未开启',
            color: enabled ? AppPalette.sage : surfaces.muted,
          ),
        ),
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppIconBox(
                    icon: Icons.nights_stay_rounded,
                    size: 36,
                    iconSize: 18,
                    radius: 12,
                    color: enabled ? scheme.primary : surfaces.muted,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          enabled ? '每天 $hh:$mm 自动锁机' : '自动锁机未开启',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          enabled
                              ? '持续 ${settings.autoLockMinutes} 分钟 · 锁机期间只保留白名单应用'
                              : '每天 $hh:$mm · 持续 ${settings.autoLockMinutes} 分钟',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.45,
                            color: surfaces.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: widget.onOpenSettings,
                    child: const Text('调整计划'),
                  ),
                  OutlinedButton(
                    onPressed: () => showAppWhitelistPicker(context),
                    child: Text(
                      settings.whitelistPackages.isEmpty
                          ? '设置白名单'
                          : '白名单 ${settings.whitelistPackages.length}',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImportSection(BuildContext context, AppSettings settings) {
    final surfaces = context.surfaces;
    final enabled = _captureEnabled == true;
    final statusLabel = _captureEnabled == null
        ? '检查中'
        : (enabled ? '已开启' : '未开启');
    final statusColor = enabled ? AppPalette.sage : surfaces.muted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: '番茄ToDo 页面导入',
          subtitle: enabled
              ? '页面导入已开启 · 仅在你点击「导入此页」时抓取'
              : '开启后，番茄ToDo 页面会出现「导入此页」按钮',
          icon: Icons.import_contacts_rounded,
          trailing: AppBadge(label: statusLabel, color: statusColor),
        ),
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '没有公开 API，所以采用显式抓取：打开番茄ToDo → 点击悬浮的「导入此页」→ 回到落·番茄预览并确认。不会持续读取屏幕，也不会读取密码。',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.6,
                  color: surfaces.muted,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await _capture.openSettings();
                      if (mounted) _loadStatuses();
                    },
                    icon: Icon(
                      enabled
                          ? Icons.settings_rounded
                          : Icons.accessibility_new_rounded,
                      size: 18,
                    ),
                    label: Text(enabled ? '无障碍设置' : '开启页面导入'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => const TargetAppService().launch(
                      settings.targetAppPackage,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('打开番茄ToDo'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _checkPendingCapture,
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('检查已抓取内容'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().settings;
    final permissionStates = <bool?>[
      _accessibility,
      _notificationListener,
      _dnd,
      _usageAccess,
      _battery,
    ];
    final granted = permissionStates.where((value) => value == true).length;
    final allPermissions =
        !_loading && permissionStates.every((value) => value == true);

    final header = PageHeader(
      eyebrow: '守护',
      title: '把手机交给落落',
      subtitle: '检测番茄 ToDo、系统权限、锁机与白名单。',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleIconButton(
            icon: Icons.download_rounded,
            tooltip: '导入数据',
            size: 40,
            onPressed: () => _openImportSheet(context),
          ),
          const SizedBox(width: 8),
          CircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新权限状态',
            size: 40,
            onPressed: _loading ? null : _refreshAll,
          ),
        ],
      ),
    );
    final overview = _buildOverview(
      context,
      settings: settings,
      granted: granted,
    );
    final permissionsSection = _buildPermissionsSection(
      context,
      granted: granted,
      allPermissions: allPermissions,
    );
    final lockSection = _buildLockSection(context, settings);
    final importSection = _buildImportSection(context, settings);

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 16),
                    overview,
                    const SizedBox(height: 8),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: permissionsSection),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                lockSection,
                                const SizedBox(height: 2),
                                importSection,
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      permissionsSection,
                      const SizedBox(height: 2),
                      lockSection,
                      const SizedBox(height: 2),
                      importSection,
                    ],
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

/// 状态总览卡里的单个指标：小标签 + 大数值。
class _OverviewMetric extends StatelessWidget {
  const _OverviewMetric({
    required this.label,
    required this.value,
    required this.labelColor,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color labelColor;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: labelColor,
            ),
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontSize: 18,
              height: 1.05,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

/// 状态总览卡指标之间的细分隔线。
class _OverviewDivider extends StatelessWidget {
  const _OverviewDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 32,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: color,
    );
  }
}

/// 导入弹层关闭后的后续动作。
enum _ImportSheetAction { openSettings, openTarget, checkPending }

/// 导入数据入口弹层：说明步骤，并根据页面导入权限状态给出下一步。
class _ImportSheet extends StatelessWidget {
  const _ImportSheet({
    required this.enabled,
    required this.onOpenSettings,
    required this.onOpenTarget,
    required this.onCheckPending,
  });

  final bool enabled;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenTarget;
  final VoidCallback onCheckPending;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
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
                  color: surfaces.border,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppIconBox(
                  icon: Icons.download_rounded,
                  size: 42,
                  iconSize: 21,
                  radius: 14,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '导入番茄 ToDo 数据',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '打开番茄ToDo → 点击悬浮的『导入此页』→ 回落后预览确认',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.5,
                          color: surfaces.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: surfaces.cardMuted,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: surfaces.muted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '若没有待导入内容，请先到番茄ToDo 点击悬浮按钮。',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: surfaces.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (enabled) ...[
                  FilledButton.icon(
                    onPressed: onCheckPending,
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const Text('检查已抓取内容'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onOpenTarget,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('打开番茄ToDo'),
                  ),
                ] else ...[
                  FilledButton.icon(
                    onPressed: onOpenSettings,
                    icon: const Icon(
                      Icons.accessibility_new_rounded,
                      size: 18,
                    ),
                    label: const Text('开启页面导入'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onOpenTarget,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('打开番茄ToDo'),
                  ),
                ],
              ],
            ),
            if (enabled) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.settings_rounded, size: 18),
                  label: const Text('无障碍设置'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
