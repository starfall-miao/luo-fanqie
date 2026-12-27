import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../features/settings/providers/settings_controller.dart';

/// FlClash 风格的基础卡片：大圆角、无投影、无重边框，直接使用
/// `surfaceContainerLow` 的层级底色。可选的按压水波由 Material InkWell 提供。
///
/// 毛玻璃只在用户于设置中明确开启时才启用（默认关闭），避免低端设备
/// 为每张卡片额外采样背景而掉帧。
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = AppRadii.xl,
    this.color,
    this.gradient,
    this.border,
    this.onTap,
    this.onLongPress,
    this.shadow = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  final BoxBorder? border;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final dark = context.isDark;
    final glass = context.select<SettingsController, bool>(
      (controller) => controller.settings.glassEffects,
    );
    final borderRadius = BorderRadius.circular(radius);
    final baseColor = color ?? surfaces.card;
    final fillColor = glass
        ? baseColor.withValues(alpha: dark ? 0.74 : 0.84)
        : baseColor;

    Widget content = Padding(padding: padding, child: child);
    if (onTap != null || onLongPress != null) {
      content = InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        splashColor: Theme.of(context).colorScheme.primary.withValues(
          alpha: dark ? 0.16 : 0.08,
        ),
        highlightColor: Theme.of(context).colorScheme.primary.withValues(
          alpha: dark ? 0.08 : 0.04,
        ),
        child: content,
      );
    }

    Widget surface = Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          color: gradient == null
              ? (glass ? fillColor : Colors.transparent)
              : null,
          gradient: gradient,
          borderRadius: borderRadius,
          border:
              border ??
              (glass ? Border.all(color: surfaces.border.withValues(alpha: 0.6)) : null),
        ),
        child: content,
      ),
    );

    if (glass) {
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: surface,
        ),
      );
    }

    Widget card = ClipRRect(
      borderRadius: borderRadius,
      child: Material(
        color: gradient == null ? (glass ? Colors.transparent : fillColor) : Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: surface,
      ),
    );

    if (shadow) {
      card = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.22 : 0.06),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: card,
      );
    }
    return card;
  }
}
