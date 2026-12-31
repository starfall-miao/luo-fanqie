# 落·番茄 UI 改版说明（v2.3）

> 注：v2.4 已重构一级导航（独立专注 × 守护并列、移除主模式与今日页），当前信息架构以
> [ui-layout-v2.4.md](ui-layout-v2.4.md) 为准；本文保留 v2.3 的视觉体系、组件与逐页样式说明。

本次改版参考 [FlClash](https://github.com/concord-net/FlClash) 与界面库
[prism_ui](https://github.com/chen08209/prism_ui) 的设计语言，对「落·番茄」做整体视觉与交互升级：

- 从「暖色奶油 + 描边卡片」切换为 **Material 3 动态配色 + 分层表面 + 大圆角无描边卡片**；
- 桌面端使用 FlClash 式左侧栏，移动端使用 **悬浮胶囊导航**（可在设置中切回停靠底栏）；
- 保留番茄 ToDo 增强工作台、成长、守护、数据、计时与待办的原有能力，不删除既有功能；
- 信息架构重新梳理：今日页从入口集合升级为仪表盘，新增「下一件要紧事」、三项指标、
  任务联动；成长习惯支持撤销打卡；待办支持搜索；数据页补充今日 Hero；
- 性能上移除首页大图采样、拆分背景重绘层、懒加载页面并暂停不可见页面的动画，
  专注沉浸页把每秒倒计时重建限制在计时表盘与少量局部组件内。

## 1. 设计语言映射

| FlClash / prism_ui | 落·番茄 对应实现 |
| --- | --- |
| `ColorScheme.fromSeed` 动态色板 | `AppTheme.lightTheme(seed:)` / `darkTheme(seed:)`：八套种子色生成完整 Material 3 色板 |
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
  浅色主色全部校核过与白色文字的对比度（≥ 4.5:1）；深色主色使用更亮的同源色，
  并自动选用深色前景文字。
- **纯黑模式**：仅在深色主题生效，压低全部 surface 容器层级，适合 OLED。
- **语义色保留**：优先级、人生领域、状态提示继续使用 `AppPalette` 中的稳定语义色，
  不随种子色改变；卡片内的主色区域一律使用 `primaryContainer` / `onPrimaryContainer`。
- **背景**：`AppBackground` 不再加载 `sunset_ocean.jpg`，改为一个 `CustomPainter` 绘制
  双色渐变 + 两团主题色光晕，矢量纹理可选；静态背景层单独 `RepaintBoundary`，
  滚动内容不会触发背景重绘。
- **文字**：页面标题 27/700、卡片标题 15.5/700、正文 13.5–15；按钮统一胶囊形，
  图标底座统一为 34–38px 圆角方块。

## 3. 通用组件（`lib/shared/widgets/`）

- `app_theme.dart`：`AppColorSeed`、`AppRadii`、`AppSurfaceColors`（由主题色板推导）、
  `AppTheme.lightTheme/darkTheme`、`context.surfaces`。
- `app_ui.dart`：
  - `AppSectionHeader`：卡片外的分区标题（可带副标题 / 图标 / 右侧动作）。
  - `AppIconBox`：圆角图标底座。
  - `AppBadge`：状态胶囊 / 小圆点。
  - `AppGroup`：自动插入内缩分隔线的设置分组卡片。
  - `AppSettingRow`、`AppSwitchRow`：设置行与开关行。
  - `AppSegmented<T>` / `AppSegment<T>`：胶囊分段控件（等宽，支持图标）。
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
| 今日 | 大标题页头（窄屏让出标题宽度，保持一行）+ 焦点环 Hero（今日目标 / 倒计时 / 完成庆祝）+ 三指标条 + 「下一件要紧事」（读取待办排序第一项，展示优先级 / 标签 / 截止日期 / 进度，可一键开始专注）+ 今日成长习惯胶囊 + 本周专注柱状趋势 + 下一次锁机 + 番茄 ToDo 联动；宽屏双栏、窄屏单栏 |
| 成长 | `PageHeader` 大标题 + 今日习惯概览（`ProgressRing` + 状态胶囊）+ 人生领域横向胶囊筛选（带计数）+ 习惯 / 目标双栏；习惯行支持打卡与再次点击撤销（SnackBar 可撤销）；计划行显示领域、进度条与百分比；移除前二次确认；空状态用 `EmptyState`；添加弹层按来源预选类型 / 领域 |
| 守护 | 顶部联动状态总览（番茄 ToDo 状态 + 包名 + 权限已开启数 / 下一次锁机 / 页面导入三项摘要 + 打开番茄 ToDo / 权限与锁机设置）；系统权限改为 `AppGroup` + `AppSettingRow`，状态用 `AppBadge`；锁机计划、页面导入卡片化；双栏自适应；番茄 ToDo 检测 Future 缓存在 State；白名单弹层统一图标底座与胶囊 |
| 数据 | 页头 + 月份胶囊；区间切换改为 `AppSegmented`（日 / 周 / 月 / 年）；今日 Hero 使用 `primaryContainer` 渐变 + `ProgressRing`；三项指标用 `AppMetricTile`（窄宽 2+1）；近 7 天柱状图、周/月/年统计表、专注热力、最近记录、打断原因、应用使用统一卡片；空数据用 `EmptyState`；respect 原范围切换与统计逻辑 |
| 待办 / 编辑器 | 页头 + 多选 / 新建圆形按钮；三指标卡（进行中 / 预计番茄 / 今日完成）；`AppSegmented` 筛选；搜索按钮展开关键词搜索（匹配标题 / 标签 / 备注，不改变默认控件树）；任务卡展示优先级、类型、标签、截止日期、进度与「开始专注这颗任务」；宽屏两列；多选栏更紧凑；编辑器类型 / 优先级改 `AppSegmented`，标签建议胶囊，保留所有字段、校验与「种下这颗待办 / 保存修改」 |
| 计时 / 锁机 | 计时页改为 `PageHeader` + `AppSegmented` 阶段切换 + `TimerDial` 舞台卡 + 圆形主按钮；今日足迹、建议、任务、目标卡片化；`TimerDial` 保持构造签名，去掉 `MaskFilter.blur`，刻度复用 Paint，进度缓动，阶段主题色；任务选择弹层、锁机时长弹层、锁机页全部主题化，流程与文案不变 |
| 专注沉浸 | 保留全部入口与业务逻辑（严格模式、暂停 3 分钟、结束守护、中断原因、小工具、环境音、自定义音频、天气、看板娘、完成庆祝）；背景改为主题渐变 + 单层 `CustomPainter` 光晕；每秒重建隔离到 `_LiveTimerDial` / `_PlaybackRow` / `_TaskPill`，暂停 3 分钟倒计时用 `ValueNotifier`；新增日期头；引言与舞台卡片化 |
| 我的 / 设置 | 页头「我的 / 偏好设置」+ `primaryContainer` 渐变资料卡（连续专注 / 今日专注 / 累计番茄）；专注增强折叠行保留全部 5 项节奏与自动化 / 学霸模式 / 锁机 / 白名单 / 通知；主模式用 `AppSegmented`；外观新增八个种子色网格、纯黑模式、悬浮导航，保留主题模式、背景纹理（默认纯净）、毛玻璃、看板娘、天气背景；宽屏 300px 侧栏重做（今日专注进度 + 同步状态 + 小贴士）；安全页与同步弹层主题化 |

## 6. 功能与体验优化

- **今日页**：新增「下一件要紧事」，直接读取待办排序第一项（高优先级 / 临近截止在前），
  显示类型进度并可一键开始专注；新增今日专注 / 连续专注 / 今日完成三项指标；
  联动状态卡检测 Future 只创建一次，等待期间不显示假状态；移除重复「今日成长」入口的割裂感。
- **成长**：新增 `GrowthController.uncheckHabitToday` 与 `isHabitCheckedToday`，
  支持误触后撤销今日打卡；连续天数、累计次数与进度同步回退；`SnackBar` 提供撤销。
- **守护**：新增权限开启概览（x/5）与下一次锁机、页面导入状态摘要；手动刷新会切回检查中；
  单屏信息密度更高，但仍保持安全说明可见。
- **数据**：今日目标 Hero、范围切换胶囊化、空数据引导；月份范围统计与近 7 天趋势互补。
- **待办**：搜索、三指标摘要、优先级 / 类型 / 标签 / 进度 / 截止日期展示；
  完成 / 删除仍支持撤销。
- **设置**：八套种子色、纯黑模式、悬浮导航三项新外观能力并持久化；
  版本号升至 2.3.0+21。
- **性能**：背景由图片 + 多层 `Stack` 改单层 `CustomPainter`；`RepaintBoundary`
  隔离背景 / 沉浸页静态层 / 计时表盘；隐藏 Tab 通过 `TickerMode` 暂停动画；
  页面按需构建并保留状态；沉浸页避免每秒重建整页；`TimerDial` 减少 GPU 模糊。

## 7. 兼容性

- 旧设置 JSON 缺少 `colorSeed` / `pureBlack` / `floatingNav` 时分别回退为
  番茄 / false / true；未知种子色回退番茄；背景纹理缺省改为「纯净」。
- 不新增第三方依赖；保持 Flutter 3.47.9 / Dart 3.13 环境。
- 原有任务、习惯、专注记录、锁机、同步数据结构与同步协议未改动。

## 8. 验证方式

按约定不在本地运行 Flutter 工具链：

1. 推送到 GitHub 分支并通过 PR 触发 `CI / Analyze & test`（`flutter analyze` + `flutter test`）。
2. `.github/workflows/screenshots.yml` 通过 `RUN_GOLDENS=true flutter test test/screenshots_test.dart --update-goldens`
   重新生成 13 张 golden 截图并上传 artifact（今日 / 成长 / 守护 / 数据 / 深色今日 /
   数据长图 / 任务编辑 / 宽屏 / 设置 / 外观 / 计时 / 沉浸 / 海湾纯黑宽屏）。
3. 合并到 `main` 后再由 CI 的 Android 构建作业产出签名 APK / Release。

当前版本（分支 `feat/flclash-ui-v3`）验证结果：

- `flutter analyze`：No issues found
- `flutter test`：58 passed / 9 skipped（golden 测试默认跳过）
- 截图工作流：成功生成全部 golden 截图
