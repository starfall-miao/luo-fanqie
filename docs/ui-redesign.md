# 落·番茄 UI 改版说明（v2.2）

本次改版参考 [FlClash](https://github.com/concord-net/FlClash) 与界面库
[prism_ui](https://github.com/chen08209/prism_ui) 的设计语言，对「落·番茄」做整体视觉与交互升级：

- 从「暖色奶油 + 描边卡片」切换为 **Material 3 动态配色 + 分层表面 + 大圆角无描边卡片**；
- 桌面端使用 FlClash 式左侧栏，移动端使用 **悬浮胶囊导航**（可在设置中切回停靠底栏）；
- 保留番茄 ToDo 增强工作台、成长、守护、数据、计时与待办的原有能力，不删除既有功能；
- 信息架构重新梳理：今日页从入口集合升级为仪表盘，新增「下一件要紧事」、三项指标、任务联动等；
- 性能上移除首页大图采样、拆分背景重绘层、懒加载页面并暂停不可见页面的动画。

## 1. 设计语言映射

| FlClash / prism_ui | 落·番茄 对应实现 |
| --- | --- |
| `ColorScheme.fromSeed` 动态色板 | `AppTheme.lightTheme(seed:)` / `darkTheme(seed:)`：八套种子色生成完整 Material 3 色板，保留番茄红配色 |
| 分层表面 | 页面 `surface` → 卡片 `surfaceContainerLow / Lowest` → 输入与分段底座 `surfaceContainerHigh` |
| 大圆角、无投影卡片 | `SoftCard`（默认圆角 24、无边框、无投影）、`AppGroup` |
| `InfoHeader` + 分组列表 | `PageHeader`、`AppSectionHeader`、`AppGroup` / `AppSettingRow` / `AppSwitchRow` |
| `SegmentedControl` | `AppSegmented<T>`：主题色实心胶囊选中态 + 180ms 缓动 |
| 悬浮胶囊底栏 | 移动端 `_FloatingNav`（圆角 28、主题色选中胶囊、可选毛玻璃） |
| 桌面网格仪表盘 | 今日页：焦点环 Hero + 三指标条 + 下一件要紧事 + 习惯 + 周趋势 + 锁机 / 联动 |
| 动态色 / 纯黑 | 「我的 → 外观」新增 8 套种子色、纯黑模式、浮动导航开关 |
| 克制动效 | 页面淡入上移 260ms；Tab 切换淡入 220ms；只在可见页运行动画 |

## 2. 主题与色彩

- **八套种子色**：番茄（默认）、落日、森林、海湾、紫藤、樱粉、琥珀、石墨。
- **纯黑模式**：仅在深色主题生效，压低全部 surface 容器层级，适合 OLED。
- **语义色保留**：优先级、人生领域、状态提示继续使用 `AppPalette` 中的稳定语义色，
  不随种子色改变；卡片内的主色区域一律使用 `primaryContainer` / `onPrimaryContainer`。
- **背景**：`AppBackground` 不再加载 `sunset_ocean.jpg`，改为一个 `CustomPainter` 绘制
  双色渐变 + 两团主题色光晕，矢量纹理可选；静态背景层单独 `RepaintBoundary`，
  滚动内容不会触发背景重绘。
- **文字**：标题更紧凑（27/700 页面标题、15.5/700 卡片标题），正文 13.5–15，
  按钮统一为胶囊形，图标底座统一为 34–38px 圆角方块。

## 3. 通用组件（`lib/shared/widgets/`）

- `app_theme.dart`：`AppColorSeed`、`AppRadii`、`AppSurfaceColors`（由主题色板推导）、
  `AppTheme.lightTheme/darkTheme`、`context.surfaces`。
- `app_ui.dart`：
  - `AppSectionHeader`：卡片外的分区标题（可带副标题 / 图标 / 右侧动作）。
  - `AppIconBox`：圆角图标底座。
  - `AppBadge`：状态胶囊 / 小圆点。
  - `AppGroup`：自动插入内缩分隔线的设置分组卡片。
  - `AppSettingRow`、`AppSwitchRow`：设置行与开关行。
  - `AppSegmented<T>` / `AppSegment<T>`：胶囊分段控件（等宽）。
  - `AppMetricTile`：仪表盘指标卡。
  - `AppPillButton`：小号 tonal 胶囊按钮。
- `common.dart`：`PageHeader`、`SectionTitle`、`TagChip`、`InfoPill`、
  `CircleIconButton`、`SoftProgressBar`、`EmptyState`、`showConfirmDialog`。
- `soft_card.dart`：基础卡片（可选毛玻璃、渐变、点击水波纹）。
- `progress_ring.dart`：带平滑动画的进度环（倒计时场景可关闭动画）。

## 4. 导航骨架

- **桌面（≥900px 且宽大于高）**：236px 侧栏，品牌区 → 「工作台」分组 → 5 个导航项
  （`primaryContainer` 胶囊选中 + 小圆点）→ 底部深浅色快捷切换。
- **移动端**：默认悬浮胶囊导航（圆角 28、选中项主题色胶囊）；`我的 → 外观 → 悬浮导航`
  关闭后回退为停靠底栏。键盘弹出时自动隐藏悬浮导航。
- **页面状态**：`_FadeIndexedStack` + 懒加载：首次访问才构建页面，之后保留滚动位置、
  筛选与输入状态；不可见页通过 `TickerMode` 暂停动画，减少后台重绘。

## 5. 页面改造

| 页面 | 改造要点 |
| --- | --- |
| 今日 | 大标题页头 + 焦点环 Hero（今日目标 / 倒计时）+ 三指标条 + 下一件要紧事（可直接开始）+ 今日成长习惯胶囊 + 本周专注柱状趋势 + 下一次锁机 + 番茄 ToDo 联动；宽屏双栏，窄屏单栏 |
| 成长 | 待补充 |
| 守护 | 待补充 |
| 数据 | 待补充 |
| 我的 / 设置 | 待补充 |
| 计时与待办 | 待补充 |
| 专注沉浸页 / 锁机 | 待补充 |

## 6. 功能与体验优化

- 「下一件要紧事」直接读取待办排序中的第一项，显示优先级 / 标签 / 进度 / 截止日期，
  可一键开始专注，也可以进入全部待办。
- 今日页的锁机与联动状态卡给出更清晰的状态（检查中 / 已就绪 / 未检测到），
  检测 Future 只创建一次，避免页面重建时重复请求。
- 设置新增八套种子色、纯黑模式、浮动导航开关；背景纹理默认「纯净」。
- 其余待补充。

## 7. 验证方式

按约定不在本地运行 Flutter 工具链：

1. 推送到 GitHub 分支并通过 PR 触发 `CI / Analyze & test`（`flutter analyze` + `flutter test`）。
2. 合并到 `main` 后再由 CI 的 Android 构建作业产出签名 APK / Release。
3. 截图由 `RUN_GOLDENS=true flutter test test/screenshots_test.dart --update-goldens` 在 CI 中生成。
