// 落·番茄 - 主题设计
//
// 参考 FlClash（prism_ui）的设计语言：
//   · 种子色 → Material 3 完整色板，浅/深色同源
//   · 页面底色与卡片分层（surface → surfaceContainerLow → High）
//   · 大圆角、无投影的卡片，胶囊按钮 / 分段控件 / 浮动导航
//   · 纯黑模式（OLED）与八套可选种子色
//
// 所有页面统一通过 `context.surfaces` / `Theme.of(context).colorScheme`
// 取色，不再硬编码暖色背景。

import 'package:flutter/material.dart';

/// 八套可选种子色。每套都给出浅色主色与深色主色，
/// 其余角色由 Material 3 的 seed 算法推导。
enum AppColorSeed {
  tomato('番茄', Color(0xFFC63F22), Color(0xFFFF9075)),
  sunset('落日', Color(0xFFA9560C), Color(0xFFFFB35C)),
  forest('森林', Color(0xFF177A52), Color(0xFF6FD3A6)),
  ocean('海湾', Color(0xFF256BD1), Color(0xFF84B8FF)),
  violet('紫藤', Color(0xFF6D4FD8), Color(0xFFBBA5FF)),
  sakura('樱粉', Color(0xFFC63F73), Color(0xFFFF9CBE)),
  amber('琥珀', Color(0xFF9A6B08), Color(0xFFF4C152)),
  graphite('石墨', Color(0xFF59616E), Color(0xFFB3BDCB));

  const AppColorSeed(this.label, this.primary, this.darkPrimary);

  final String label;
  final Color primary;
  final Color darkPrimary;
}

/// 全局圆角常量（对齐 FlClash 的 AppCorner）。
class AppRadii {
  AppRadii._();

  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double group = 26;
  static const double dialog = 28;
  static const double pill = 999;
}

/// 语义色与标签色。它们独立于主题色，不随种子色变化，
/// 用于优先级、领域、状态等需要稳定语义的位置。
abstract final class AppPalette {
  static const tomato = Color(0xFFD94A2B);
  static const tomatoDeep = Color(0xFFB93B21);
  static const coral = Color(0xFFFF8A65);
  static const apricot = Color(0xFFF4A261);
  static const sun = Color(0xFFFFC978);
  static const cream = Color(0xFFFFF8F1);
  static const ink = Color(0xFF2B1C19);
  static const plum = Color(0xFF7A5AC8);
  static const sage = Color(0xFF2E9B6B);
  static const sky = Color(0xFF3A78C9);

  static const darkTomato = Color(0xFFFF9075);
  static const darkCoral = Color(0xFFFFB39D);

  static const _tagColors = <String, Color>{
    '学习': Color(0xFF2F7BD9),
    '工作': Color(0xFFD94A2B),
    '生活': Color(0xFF2E9B6B),
    '阅读': Color(0xFF8D6E55),
    '运动': Color(0xFFC96A12),
    '健康': Color(0xFF2E9B6B),
    '创作': Color(0xFF6D4FD8),
    '关系': Color(0xFFC63F73),
    '财务': Color(0xFF9A6B08),
  };

  static Color tag(String tag) {
    final known = _tagColors[tag];
    if (known != null) return known;
    if (tag.trim().isEmpty) return tomato;
    final hash = tag.runes.fold<int>(
      0,
      (sum, rune) => (sum * 31 + rune) & 0x7fffffff,
    );
    const palette = <Color>[
      tomato,
      sky,
      sage,
      Color(0xFF8D6E55),
      Color(0xFFC96A12),
      plum,
      Color(0xFF2F8F83),
      Color(0xFFC63F73),
    ];
    return palette[hash % palette.length];
  }

  static Color tagSoft(String tag, Brightness brightness) {
    final base = AppPalette.tag(tag);
    return brightness == Brightness.dark
        ? base.withValues(alpha: 0.22)
        : base.withValues(alpha: 0.11);
  }
}

/// 每个主题独有的表面颜色，用来做渐变背景、卡片层级和弱化文字。
/// 统一由 [ColorScheme] 推导，深浅色与纯黑模式自动适配。
@immutable
class AppSurfaceColors extends ThemeExtension<AppSurfaceColors> {
  const AppSurfaceColors({
    required this.canvasTop,
    required this.canvasBottom,
    required this.card,
    required this.cardMuted,
    required this.border,
    required this.muted,
    required this.faint,
    required this.glow,
    required this.track,
    required this.nav,
    required this.sheet,
    required this.heroStart,
    required this.heroEnd,
    required this.accent,
    required this.onAccent,
  });

  final Color canvasTop;
  final Color canvasBottom;
  final Color card;
  final Color cardMuted;
  final Color border;
  final Color muted;
  final Color faint;
  final Color glow;
  final Color track;
  final Color nav;
  final Color sheet;
  final Color heroStart;
  final Color heroEnd;

  /// 当前种子色的强调色及其上的文字色（用于自绘容器）。
  final Color accent;
  final Color onAccent;

  static AppSurfaceColors fromScheme(
    ColorScheme scheme, {
    required bool pureBlack,
    required bool dark,
  }) {
    final card = dark
        ? (pureBlack ? scheme.surfaceContainerLow : scheme.surfaceContainerLow)
        : scheme.surfaceContainerLowest;
    final cardMuted = dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerHigh;
    final canvasTop = pureBlack
        ? const Color(0xFF000000)
        : Color.lerp(scheme.surface, scheme.primary, dark ? 0.035 : 0.025)!;
    final canvasBottom = dark
        ? (pureBlack ? const Color(0xFF000000) : scheme.surfaceContainerLowest)
        : Color.lerp(scheme.surface, scheme.primary, 0.085)!;
    return AppSurfaceColors(
      canvasTop: canvasTop,
      canvasBottom: canvasBottom,
      card: card,
      cardMuted: cardMuted,
      border: scheme.outlineVariant.withValues(alpha: dark ? 0.55 : 0.72),
      muted: scheme.onSurfaceVariant,
      faint: scheme.onSurfaceVariant.withValues(alpha: dark ? 0.62 : 0.66),
      glow: scheme.primary,
      track: scheme.surfaceContainerHighest,
      nav: dark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
      sheet: dark
          ? (pureBlack ? const Color(0xFF111113) : scheme.surfaceContainerLow)
          : scheme.surfaceContainerLowest,
      heroStart: Color.lerp(scheme.primary, Colors.black, dark ? 0.12 : 0.3)!,
      heroEnd: Color.lerp(scheme.tertiary, Colors.black, 0.38)!,
      accent: scheme.primary,
      onAccent: scheme.onPrimary,
    );
  }

  /// 保留浅/深两套静态常量，便于测试与不依赖 BuildContext 的场景。
  static final light = AppSurfaceColors.fromScheme(
    AppTheme.lightTheme().colorScheme,
    pureBlack: false,
    dark: false,
  );

  static final dark = AppSurfaceColors.fromScheme(
    AppTheme.darkTheme().colorScheme,
    pureBlack: false,
    dark: true,
  );

  @override
  AppSurfaceColors copyWith({
    Color? canvasTop,
    Color? canvasBottom,
    Color? card,
    Color? cardMuted,
    Color? border,
    Color? muted,
    Color? faint,
    Color? glow,
    Color? track,
    Color? nav,
    Color? sheet,
    Color? heroStart,
    Color? heroEnd,
    Color? accent,
    Color? onAccent,
  }) {
    return AppSurfaceColors(
      canvasTop: canvasTop ?? this.canvasTop,
      canvasBottom: canvasBottom ?? this.canvasBottom,
      card: card ?? this.card,
      cardMuted: cardMuted ?? this.cardMuted,
      border: border ?? this.border,
      muted: muted ?? this.muted,
      faint: faint ?? this.faint,
      glow: glow ?? this.glow,
      track: track ?? this.track,
      nav: nav ?? this.nav,
      sheet: sheet ?? this.sheet,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
    );
  }

  @override
  AppSurfaceColors lerp(
    covariant ThemeExtension<AppSurfaceColors>? other,
    double t,
  ) {
    if (other is! AppSurfaceColors) return this;
    return AppSurfaceColors(
      canvasTop: Color.lerp(canvasTop, other.canvasTop, t)!,
      canvasBottom: Color.lerp(canvasBottom, other.canvasBottom, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardMuted: Color.lerp(cardMuted, other.cardMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      faint: Color.lerp(faint, other.faint, t)!,
      glow: Color.lerp(glow, other.glow, t)!,
      track: Color.lerp(track, other.track, t)!,
      nav: Color.lerp(nav, other.nav, t)!,
      sheet: Color.lerp(sheet, other.sheet, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppSurfaceColors get surfaces =>
      Theme.of(this).extension<AppSurfaceColors>()!;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color get primary => Theme.of(this).colorScheme.primary;

  Color get onSurface => Theme.of(this).colorScheme.onSurface;

  TextStyle get timerTextStyle => TextStyle(
    fontSize: 58,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: onSurface,
  );
}

abstract final class AppTheme {
  /// golden 截图测试使用的备用字体。生产环境保持 null，沿用系统字体。
  static String? debugFontFamily;

  /// 与 [debugFontFamily] 搭配的拉丁/标点回退字体，仅用于截图测试。
  static String? debugFontFallback;

  static const _fontFallback = <String>[
    'PingFang SC',
    'HarmonyOS Sans SC',
    'Noto Sans CJK SC',
    'Noto Sans SC',
    'Microsoft YaHei',
    'Droid Sans Fallback',
  ];

  /// 默认浅色主题（保留旧 API，等价于 lightTheme()）。
  static ThemeData get light => lightTheme();

  /// 默认深色主题（保留旧 API，等价于 darkTheme()）。
  static ThemeData get dark => darkTheme();

  static ThemeData lightTheme({
    AppColorSeed seed = AppColorSeed.tomato,
    bool pureBlack = false,
  }) => _build(seed, Brightness.light, pureBlack: false);

  static ThemeData darkTheme({
    AppColorSeed seed = AppColorSeed.tomato,
    bool pureBlack = false,
  }) => _build(seed, Brightness.dark, pureBlack: pureBlack);

  /// 在黑白之间选择对比度更高的前景色。
  static Color _onColor(Color background) {
    final luminance = background.computeLuminance();
    final white = 1.05 / (luminance + 0.05);
    final black = (luminance + 0.05) / 0.05;
    return white >= black ? Colors.white : const Color(0xFF1B1110);
  }

  static ThemeData _build(
    AppColorSeed seed,
    Brightness brightness, {
    required bool pureBlack,
  }) {
    final dark = brightness == Brightness.dark;
    final accent = dark ? seed.darkPrimary : seed.primary;
    final onAccent = _onColor(accent);

    var scheme = ColorScheme.fromSeed(
      seedColor: seed.primary,
      brightness: brightness,
    ).copyWith(primary: accent, onPrimary: onAccent);

    // 纯黑模式：OLED 深色，压低所有容器层级，避免泛灰。
    if (pureBlack && dark) {
      scheme = scheme.copyWith(
        surface: const Color(0xFF000000),
        surfaceContainerLowest: const Color(0xFF000000),
        surfaceContainerLow: const Color(0xFF0C0C0E),
        surfaceContainer: const Color(0xFF141416),
        surfaceContainerHigh: const Color(0xFF1C1C1F),
        surfaceContainerHighest: const Color(0xFF252528),
        onSurface: const Color(0xFFF4F2F0),
        onSurfaceVariant: const Color(0xFFB9B5B0),
        outline: const Color(0xFF6E6A64),
        outlineVariant: const Color(0xFF35332F),
      );
    }

    final surfaces = AppSurfaceColors.fromScheme(
      scheme,
      pureBlack: pureBlack,
      dark: dark,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: debugFontFamily,
    );
    final fontFallback = debugFontFallback == null
        ? _fontFallback
        : <String>[debugFontFallback!, ..._fontFallback];
    final textTheme = base.textTheme
        .apply(
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
          fontFamilyFallback: fontFallback,
        )
        .copyWith(
          displayLarge: TextStyle(
            fontSize: 36,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            color: scheme.onSurface,
          ),
          displayMedium: TextStyle(
            fontSize: 30,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: scheme.onSurface,
          ),
          displaySmall: TextStyle(
            fontSize: 27,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: scheme.onSurface,
          ),
          headlineLarge: TextStyle(
            fontSize: 24,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: scheme.onSurface,
          ),
          headlineMedium: TextStyle(
            fontSize: 20,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
          headlineSmall: TextStyle(
            fontSize: 17,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          titleLarge: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
          titleMedium: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          titleSmall: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          bodyLarge: TextStyle(
            fontSize: 15,
            height: 1.5,
            color: scheme.onSurface,
          ),
          bodyMedium: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: scheme.onSurface,
          ),
          bodySmall: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: surfaces.muted,
          ),
          labelLarge: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            color: scheme.onSurface,
          ),
          labelMedium: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            color: surfaces.muted,
          ),
          labelSmall: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
            color: surfaces.muted,
          ),
        );
    final effectiveTextTheme = debugFontFamily == null
        ? textTheme
        : textTheme.apply(fontFamily: debugFontFamily);

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      borderSide: BorderSide.none,
    );
    const pillShape = StadiumBorder();
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.xl),
    );
    // 按钮/胶囊等控件显式指定的 TextStyle 不会自动继承截图测试字体，
    // 这里统一带上字体族与中文回退，保证 golden 截图中按钮文字也能正常显示。
    TextStyle labelStyle({
      double fontSize = 14,
      FontWeight fontWeight = FontWeight.w600,
      double letterSpacing = 0.1,
    }) => TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      fontFamily: debugFontFamily,
      fontFamilyFallback: fontFallback,
    );

    return base.copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: surfaces.canvasTop,
      textTheme: effectiveTextTheme,
      primaryTextTheme: base.primaryTextTheme.apply(
        fontFamilyFallback: _fontFallback,
      ),
      extensions: <ThemeExtension<dynamic>>[surfaces],
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      dividerTheme: DividerThemeData(
        color: surfaces.border.withValues(alpha: 0.65),
        thickness: 1,
        space: 1,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _AppPageTransitionsBuilder(),
          TargetPlatform.iOS: _AppPageTransitionsBuilder(),
          TargetPlatform.macOS: _AppPageTransitionsBuilder(),
          TargetPlatform.windows: _AppPageTransitionsBuilder(),
          TargetPlatform.linux: _AppPageTransitionsBuilder(),
          TargetPlatform.fuchsia: _AppPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
      ),
      iconTheme: IconThemeData(color: scheme.onSurface, size: 22),
      cardTheme: CardThemeData(
        color: surfaces.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          ),
          shape: const WidgetStatePropertyAll(pillShape),
          textStyle: WidgetStatePropertyAll(labelStyle()),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          shape: const StadiumBorder(),
          textStyle: labelStyle(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: surfaces.border),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: const StadiumBorder(),
          textStyle: labelStyle(),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaces.cardMuted.withValues(alpha: dark ? 0.75 : 0.6),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        hintStyle: TextStyle(
          color: surfaces.faint,
          fontSize: 14.5,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
        labelStyle: TextStyle(
          color: surfaces.muted,
          fontSize: 13.5,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFFF0EDEA) : const Color(0xFF1E1B1A),
        contentTextStyle: TextStyle(
          color: dark ? const Color(0xFF1E1B1A) : const Color(0xFFF7F3EF),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
        actionTextColor: dark ? scheme.primary : scheme.primaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaces.sheet,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surfaces.sheet,
        modalBarrierColor: Colors.black.withValues(alpha: 0.45),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.dialog)),
        ),
        showDragHandle: false,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onAccent;
          return surfaces.faint;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return surfaces.track;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: surfaces.track,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.12),
        trackHeight: 5,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: surfaces.track,
        circularTrackColor: surfaces.track,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFFF0EDEA) : const Color(0xFF1E1B1A),
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: TextStyle(
          color: dark ? const Color(0xFF1E1B1A) : const Color(0xFFF7F3EF),
          fontSize: 12,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: surfaces.sheet,
        headerBackgroundColor: scheme.primary,
        headerForegroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: surfaces.sheet,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaces.cardMuted,
        selectedColor: scheme.primaryContainer,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: scheme.onPrimaryContainer,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
        ),
        side: BorderSide.none,
        elevation: 0,
        pressElevation: 0,
        showCheckmark: false,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        iconColor: scheme.primary,
        dense: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaces.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.dialog),
        ),
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
        contentTextStyle: TextStyle(
          fontSize: 14,
          height: 1.55,
          color: surfaces.muted,
          fontFamily: debugFontFamily,
          fontFamilyFallback: fontFallback,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: const CircleBorder(),
        elevation: 2,
        focusElevation: 3,
        highlightElevation: 4,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(pillShape),
          side: WidgetStatePropertyAll(BorderSide(color: surfaces.border)),
          textStyle: WidgetStatePropertyAll(labelStyle(fontSize: 13)),
          visualDensity: VisualDensity.compact,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaces.nav,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        height: 64,
        elevation: 0,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
            fontFamily: debugFontFamily,
            fontFamilyFallback: fontFallback,
          ),
        ),
      ),
    );
  }
}

/// 页面进入：淡入 + 轻微上移，时长 260ms，与 FlClash 的克制动效一致。
class _AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const _AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.035),
          end: Offset.zero,
        ).animate(curve),
        child: child,
      ),
    );
  }
}
