import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'background_pattern.dart';

/// 页面顶部的装饰性横幅：深色渐变 + 矢量纹理 + 大号水印图标，
/// 用来填补首页/守护/成长等页面"标题下面一片空白"的空旷感。
///
/// 纯矢量绘制，不引入任何图片资源。
class DecorHero extends StatelessWidget {
  const DecorHero({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.accentIcon,
    this.trailing,
    this.onTap,
    this.pattern = BackgroundPattern.arcs,
    this.accentIconSize = 132,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  /// 右侧的大号装饰水印图标，半透明，纯装饰不响应手势。
  final IconData? accentIcon;
  final double accentIconSize;

  /// 右上角的小挂件（比如连续天数胶囊）。
  final Widget? trailing;
  final VoidCallback? onTap;
  final BackgroundPattern pattern;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final borderRadius = BorderRadius.circular(24);
    final content = Stack(
      children: [
        Positioned.fill(
          child: PatternBackdrop(
            pattern: pattern,
            color: Colors.white,
            opacity: 0.9,
          ),
        ),
        if (accentIcon != null)
          Positioned(
            right: -18,
            bottom: -26,
            child: IgnorePointer(
              child: Icon(
                accentIcon,
                size: accentIconSize,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      eyebrow,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 2,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                  fontSize: 25,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: Colors.white.withValues(alpha: 0.74),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final card = ClipRRect(
      borderRadius: borderRadius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [surfaces.heroStart, surfaces.heroEnd],
          ),
          borderRadius: borderRadius,
          border: Border.all(color: surfaces.border.withValues(alpha: 0.4)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: onTap == null
              ? content
              : InkWell(onTap: onTap, child: content),
        ),
      ),
    );

    return card;
  }
}
