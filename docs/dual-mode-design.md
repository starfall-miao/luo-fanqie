# 守护模式 × 独立模式 共存设计（提案）

> ⚠️ 本文是 v2.2 时期的旧提案，**已被 v2.4 取代**：不再使用 `PrimaryMode` 主模式切换，
> 独立专注与守护已改为一级导航并列的两个完整工作区。当前布局见
> [ui-layout-v2.4.md](ui-layout-v2.4.md)。

> 状态：设计稿，尚未实现。供确认方向后再动手。
> 结论先行：**两种模式不是二选一，而是"同一套能力、两种默认侧重"**。功能全部保留，模式只决定首页强调什么、以及把哪个能力放到一级入口。

---

## 1. 现状：两种模式其实已经存在，但没被"命名"

读完代码后确认：

| | 守护模式（现状的默认叙事） | 独立模式（事实存在，但被埋没） |
| --- | --- | --- |
| 代码里对应 | `strictMode` + `strictOverlay/strictLockTask/strictDnd/strictSnoozeNotifications`、`GuardPage`、`TargetAppService`、`CaptureService`、`AppWhitelistService`、`AutoLockService` | `PomodoroController` + `FocusPage`（"计时与待办"）+ `TasksPage` + `TaskController` |
| 入口 | 底部 Tab 第 3 个「守护」，今日页顶部「番茄 ToDo 联动」大卡 | 今日页右侧「计时与待办」小卡里的两个 `OutlinedButton`（计时/待办）→ 二级 `MaterialPageRoute` 推入 |
| 定位文案 | 番茄 ToDo 增强层 | 代码注释写的是"番茄 ToDo 之外的备用模块" |

**核心问题**：独立模式是完整的（自带状态机、任务、统计、音景、锁机都能独立跑），却在信息架构上被降级成"备用模块"，要 **今日 → 小卡 → 二级页** 三步才到核心功能。对想把它当独立番茄钟用的人非常不友好。

---

## 2. 设计原则

1. **不删任何功能**。模式是"导航与强调的预设"，不是"功能开关"。
2. **一键可切**，切换即时生效，持久化。
3. **跨模式互通**：独立专注也能开学霸守护（对"自己"守护）；守护模式下也能用内置计时补番茄 ToDo 没有的任务。
4. **统计不混账**：内置计时产生的统计属于落·番茄自己；番茄 ToDo 的数据只能通过**显式抓取导入**，两者永不自动合并（现有架构已经如此，明确写进文档避免误解）。

---

## 3. 具体方案

### 3.1 新增一个持久化字段

```dart
enum PrimaryMode { guard, standalone }

// AppSettings 增加两个字段：
final PrimaryMode primaryMode;            // 默认 PrimaryMode.guard（保持现有用户习惯）
final bool showIntegrationCard;           // 今日页是否显示「番茄 ToDo 联动」卡，默认 true
```

落点：`lib/features/settings/models/app_settings.dart`（字段 + fromJson/toJson/copyWith）、
`settings_controller.dart`（`setPrimaryMode`）、`settings_page.dart`（选择器）。
实现方式与刚落地的 `backgroundPattern` 完全一致，照抄即可。

### 3.2 导航随模式微调（不新增 Tab，避免拥挤）

`HomeShell` 的 5 个 Tab（今日/成长/守护/数据/我的）保持不变，但按模式调整**今日页的强调**：

- **guard 模式**（现状）：今日页顶部 = 「番茄 ToDo 联动」卡 + 守护相关信息；「计时与待办」收在侧栏小卡。
- **standalone 模式**：今日页顶部换成「开始专注」主按钮 + 今日番茄进度环；「番茄 ToDo 联动」卡按 `showIntegrationCard` 决定是否显示；`FocusPage` 提升为**一级可达**（今日页大按钮直达，或把「计时」提到底部 Tab 第 2 位）。

> 建议 standalone 模式下把底部 Tab 从「成长」让位为「专注」——但这是较大改动，**第一版先只改今日页的强调与直达入口**，风险最小。

### 3.3 模式切换入口（两处）

1. 「我的 → 外观」里加一个 `SegmentedButton<PrimaryMode>`：`联动守护 | 独立工作台`（主题里已经配好 segmentedButtonTheme）。
2. 今日页 `DecorHero` 右上角放一个轻量的模式胶囊，点一下循环切换 / 长按弹出说明。

### 3.4 首次启动引导

`main.dart` 首启时（检测到无历史配置）弹一次**单页选择**：「你主要想怎么用落·番茄？」→ 守护 / 独立 / 两者都要。选完写入 `primaryMode`。不做多步 onboarding，一屏搞定。

---

## 4. 跨模式互通的关键约束（最容易做错的地方）

- **学霸守护对谁生效**：`strictOverlay` 等 flag 目前是与"前台包名"绑定的守护。独立模式下，应明确它守护的是"落·番茄自己的专注"；守护模式下守护的是"别离开番茄 ToDo"。实现上建议把"被守护的目标"抽象成一个字段（守护模式=番茄 ToDo 包名，独立模式=落·番茄自身包名），而不是复制两套 strict 逻辑。
- **自动锁机的前台限制**：`app_settings.dart` 注释明确写了 `autoLockEnabled` 只在应用**前台**到点才触发，后台仍需用户回到应用。这是已知限制，不是 bug；双模式下都受此约束，文档要写清楚，别让用户以为独立模式能后台锁机。
- **退出次数**：`strictExitUsed` 每月 3 次的上限是**全局共享**的，不随模式分开计数（`settings_controller.dart` 的 `strictExitsRemaining`）。保持共享，避免用户靠切模式绕过限制。

---

## 5. 顺带可加的功能（按性价比排序）

1. **专注进度环 / 今日目标环**（首页）——`dailyGoalMinutes` 已存在，UI 上缺一个直观的环形呈现，正好填补首页空旷感。
2. **番茄 ToDo 检测结果的"健康分"**——把权限状态、是否安装、最近联动时间聚合成一个分数，替代现在一排散落的权限项。
3. **模式随时段自动切换**——例如工作时间=守护、晚上=独立，复用现有 `autoLockHour/Minute` 的排程思路。
4. **导入预览的批量操作**——`CaptureService` 抓取后逐条勾选导入，缺"全选/按领域批量归类"。
5. **统计页"来源"筛选**——区分"内置计时"与"番茄 ToDo 导入"两类的占比（前提是导入数据带上来源标记）。

---

## 6. 不建议做的

- 不要把守护和独立做成两个独立 App 或两套数据存储——成本高、用户要迁移数据、且统计会割裂。
- 不要在 standalone 模式隐藏守护 Tab——会让人误以为功能没了。

---

## 7. 落地拆分建议

| 阶段 | 内容 | 风险 |
| --- | --- | --- |
| P1 | 加 `primaryMode` + `showIntegrationCard` 字段与设置选择器 | 低（照抄 backgroundPattern 模式） |
| P2 | 今日页按模式切换顶部强调 + 直达专注入口 | 中（动今日页布局） |
| P3 | 首启单页引导 | 低 |
| P4 | 底部 Tab 随模式调整（成长↔专注） | 中高（动导航结构，需回归测试） |

建议先做 P1+P3 验证方向，再决定 P2/P4 要不要上。
