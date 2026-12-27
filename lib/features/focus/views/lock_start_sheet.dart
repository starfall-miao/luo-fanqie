import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_ui.dart';
import '../../../shared/widgets/soft_card.dart';
import '../../settings/providers/settings_controller.dart';
import 'lock_session_page.dart';

Future<void> showLockStartSheet(BuildContext context) async {
  final surfaces = context.surfaces;
  await showModalBottomSheet<void>(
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
    builder: (_) => _LockStartSheet(
      onStart: (minutes) {
        openLockSession(
          context,
          endAt: DateTime.now().add(Duration(minutes: minutes)),
          minutes: minutes,
          title: '手动锁机',
        );
      },
    ),
  );
}

class _LockStartSheet extends StatefulWidget {
  const _LockStartSheet({required this.onStart});

  final ValueChanged<int> onStart;

  @override
  State<_LockStartSheet> createState() => _LockStartSheetState();
}

class _LockStartSheetState extends State<_LockStartSheet> {
  int _minutes = 45;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final scheme = Theme.of(context).colorScheme;
    final settings = context.watch<SettingsController>();
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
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
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const AppIconBox(
                  icon: Icons.lock_clock_rounded,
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
                        '落落要把门关上啦',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '这段时间只做一件事。每月有 3 次提前退出机会。',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.4,
                          color: surfaces.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const AppSectionHeader(
              title: '锁机时长',
              padding: EdgeInsets.fromLTRB(2, 0, 2, 8),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final minutes in [30, 45, 60, 120, 240, 480, 600, 720])
                  ChoiceChip(
                    label: Text('$minutes 分钟'),
                    selected: _minutes == minutes,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _minutes = minutes),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SoftCard(
              radius: AppRadii.lg,
              padding: const EdgeInsets.all(14),
              color: surfaces.cardMuted.withValues(alpha: 0.6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '强制自控选项会按设置生效：置顶提醒、锁定任务、静音通知、应用白名单。开始后会进入锁机页。',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.55,
                        color: surfaces.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final cancel = OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('今天先不锁'),
                );
                final start = FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    navigator.pop();
                    if (!settings.settings.strictMode) {
                      messenger
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text('锁机会使用严格界面，可在专注增强里打开置顶/锁定任务'),
                          ),
                        );
                    }
                    widget.onStart(_minutes);
                  },
                  icon: const Icon(Icons.lock_rounded, size: 17),
                  label: const Text('开始锁机'),
                );
                if (constraints.maxWidth < 300) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      cancel,
                      const SizedBox(height: 10),
                      start,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: cancel),
                    const SizedBox(width: 10),
                    Expanded(child: start),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
