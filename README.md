# 落·番茄

> 番茄 ToDo 的增强工作台：番茄 ToDo 负责一颗番茄，落·番茄负责一整个阶段的自己。

<p>
  <img alt="status" src="https://img.shields.io/badge/status-beta-orange" />
  <img alt="version" src="https://img.shields.io/badge/version-2.4.0--beta-f15b3d" />
  <img alt="flutter" src="https://img.shields.io/badge/Flutter-3.47.9-027DFD?logo=flutter" />
  <a href="https://github.com/starfall-miao/luo-fanqie/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/starfall-miao/luo-fanqie/actions/workflows/ci.yml/badge.svg" /></a>
</p>

落·番茄是 **`com.plan.kot32.tomatotime`（番茄 ToDo）的外挂增强层**，同时也是一套完整的**独立专注工作台**：

- **独立专注 × 守护并列**：两者都是一级入口、都是完整工作区，不再用「主模式」二选一；
- **独立专注**：内置番茄钟、待办规划、目标与习惯、沉浸专注、锁机专注、专注统计，不依赖番茄 ToDo；
- **守护**：番茄 ToDo 检测与联动、系统权限、睡眠/重要时段锁机、白名单、每月退出次数、显式页面导入；
- **成长**：全天习惯、人生领域、学习计划、长期目标；
- **数据**：专注时长、热力、打断原因、应用使用统计；
- **同步**：只支持用户自建的 WebDAV / OpenAlist / FTP。

<p align="center">
  <img src="docs/screenshots/01-independent-focus.png" width="180" alt="独立专注" />
  <img src="docs/screenshots/03-guard.png" width="180" alt="守护" />
  <img src="docs/screenshots/10-tasks.png" width="180" alt="独立专注 · 待办" />
  <img src="docs/screenshots/14-import-sheet.png" width="180" alt="导入数据面板" />
  <br />
  <sub>独立专注 · 守护 · 独立专注 · 待办 · 导入数据（图标 + 弹层）</sub>
</p>

<p align="center">
  <img src="docs/screenshots/09-settings.png" width="180" alt="偏好设置" />
  <img src="docs/screenshots/12-appearance.png" width="180" alt="外观与种子色" />
  <img src="docs/screenshots/04-data.png" width="180" alt="数据" />
  <img src="docs/screenshots/11-session.png" width="180" alt="沉浸专注" />
  <br />
  <sub>偏好设置 · 八套种子色与纯黑 · 数据 · 沉浸专注</sub>
</p>

<p align="center">
  <img src="docs/screenshots/08-wide-dashboard.png" width="760" alt="宽屏独立专注工作台" />
  <br />
  <sub>桌面 236px 侧栏 +「专注与守护 / 成长与回顾」分组 + 宽屏独立专注</sub>
</p>

<p align="center">
  <img src="docs/screenshots/13-wide-ocean-dark.png" width="760" alt="海湾种子色 + 纯黑模式" />
  <br />
  <sub>海湾种子色 + 纯黑模式 + 侧栏工作台</sub>
</p>

## 界面与体验（v2.4）

当前布局方案见 [docs/ui-layout-v2.4.md](docs/ui-layout-v2.4.md)，v2.3 的视觉体系与组件说明见 [docs/ui-redesign.md](docs/ui-redesign.md)。

### 两个并列的一级工作区

- **独立专注**：顶部分段在「专注计时」与「待办」之间切换。
  - 专注计时：专注 / 小憩 / 长休息阶段、表盘倒计时、开始/暂停/重置/跳过、
    进入沉浸专注、锁机专注、任务绑定、今日目标与足迹、专注提示；
  - 待办：进行中 / 预计番茄 / 今日完成指标、全部/待办/完成筛选、搜索、
    多选与撤销、任务编辑弹层（普通 / 目标 / 习惯）；
  - 两页用 `IndexedStack` 保留滚动与筛选状态，点击待办卡上的「开始专注」会启动计时并切回专注计时。
- **守护**：番茄 ToDo 联动状态总览（安装状态、权限 x/5、下一次锁机、页面导入）、
  系统权限分组（无障碍、通知使用权、勿扰、使用情况、电池优化、自启动）、
  锁机计划、白名单、番茄ToDo 页面导入；「权限与锁机设置」进入完整设置。

### 移除主模式与今日页

- 一级导航固定为 **独立专注 / 守护 / 成长 / 数据 / 我的**；桌面侧栏按
  「专注与守护」和「成长与回顾」分组展示。
- 删除 `PrimaryMode` 与设置页的主模式选择器；旧设置 JSON 中的 `primaryMode` 自动忽略。
- 删除旧「今日」页：专注内容并入独立专注，守护内容回到守护页。

### 导入数据修复

- 守护页页头新增 **导入数据** 圆形图标按钮（`Icons.download_rounded`，tooltip「导入数据」），
  首屏总览卡新增带图标的「导入数据」按钮。
- 新增「导入番茄 ToDo 数据」弹层：说明三步流程，并根据页面导入是否开启给出
  「开启页面导入 / 检查已抓取内容 / 打开番茄ToDo / 无障碍设置」。
- 下方页面导入分区、检查已抓取内容、抓取预览弹层的标题与按钮均补上导入图标。
- Android 悬浮「导入此页」按钮加入白色矢量下载图标（`ic_import_data.xml`），
  优化前台判断（事件包名 + `rootInActiveWindow` 双保险）与位置（状态栏高度 + 72dp）。

### 视觉与性能（延续 v2.3）

- FlClash / prism_ui 风格：Material 3 种子色色板、分层表面、24px 无描边圆角卡片、
  胶囊按钮与分段控件；八套种子色（番茄 / 落日 / 森林 / 海湾 / 紫藤 / 樱粉 / 琥珀 / 石墨）、
  纯黑模式、悬浮导航均可持久化。
- 背景用单个 `CustomPainter` 绘制渐变光晕并隔离重绘；页面懒加载并保留状态；
  不可见页暂停动画；专注沉浸页每秒重建限制在局部组件。
- 待办页支持按标题 / 标签 / 备注搜索；成长支持撤销今日打卡。

## 导航

| 模块 | 内容 |
| --- | --- |
| **独立专注** | 完整内置番茄钟（阶段切换 / 表盘 / 沉浸 / 锁机）+ 完整待办（指标 / 筛选 / 搜索 / 多选 / 编辑） |
| **守护** | 番茄 ToDo 联动与状态总览、导入数据入口与弹层、系统权限、锁机计划、白名单 |
| **成长** | 全天习惯（支持撤销打卡）、人生领域筛选、学习计划、长期目标与进度 |
| **数据** | 今日目标 Hero、主题化日 / 周 / 月 / 年统计、专注热力、最近记录、打断原因、应用使用 |
| **我的** | 外观（种子色 / 纯黑 / 悬浮导航 / 纹理）、专注增强（节奏 / 学霸模式 / 锁机 / 通知 / 白名单）、同步、安全与关于 |

## 与番茄 ToDo 的边界

番茄 ToDo **没有公开 API**。落·番茄不会假装可以自动双向同步：

- 能检测：是否安装、前台包名、通知、系统使用情况；
- 能守护：全屏提醒、锁定任务、勿扰、通知 snooze、白名单；
- 能导入：通过无障碍**显式抓取当前页面文字**，由用户确认后导入成长模块；
- **不能**：读取它的内部数据库、修改它的任务、替它开始计时、双向同步。

开启独立无障碍服务后，番茄ToDo 页面会出现带导入图标的悬浮「导入此页」按钮；
点击后回到落·番茄守护页，预览、勾选并导入。只在用户点击时抓取，不持续读取屏幕，
也不读取密码或聊天内容。

## Android 系统守护

- 番茄 ToDo 包名：`com.plan.kot32.tomatotime`
- 可选系统权限：通知使用权、使用情况访问、无障碍、勿扰、电池优化/自启动
- 屏幕锁定：独立锁机页，每月 3 次提前打开机会
- 睡眠 / 重要时段锁机：每日开始时间 + 跨夜时长
- 通知 snooze：系统勿扰不可用时兜底，不读取通知内容
- 应用白名单：学习类应用建议，排除手机厂商自带包名

> iOS、桌面和 Web 没有上述系统级能力；它们保留同一套独立专注、成长、数据、导入和同步界面，不提供假开关。

## 成长模块

- 全天习惯：不依赖番茄计时，每天可打卡，记录连续天数；打卡后可再次点击撤销；
- 人生领域：学习、健康、创作、关系、财务，可自定义和筛选；
- 长期目标 / 学习计划：目标量、当前进度、所属人生领域；
- 未来会继续扩展人生领域、阶段复盘和学习档案。

## 数据与同步

- 数据页保留日/周/月/年折线图、打断原因、应用使用全部/单应用查询。
- 数据页顶部提供今日目标进度环与统计摘要，空数据状态给出明确引导。
- 同步仍只支持用户自建的 WebDAV / OpenAlist / FTP，不接入第三方云。
- 本地数据优先；关闭同步时没有上传。
- 旧计时 / 待办与专注记录数据仍保留在本机，无需迁移。

## 构建与测试

```bash
flutter pub get
flutter run
flutter test
```

要求 Flutter 3.47.9+、Dart 3.13+。

当前验证：**60 项测试通过**（另有 10 项 golden 截图测试默认跳过）、`flutter analyze` 0 issues；Android Release APK 由 GitHub Actions 自动构建并发布 Beta。

## 下载

<https://github.com/starfall-miao/luo-fanqie/releases>

所有 Release 都是 Beta / Pre-release。

## 明确不做

- 不抓取 B 站受版权音频；
- 不抓取网络天气照片，天气背景使用 Open-Meteo 数据 + 本地绘制场景；
- 不做隐藏桌面图标、改壁纸、加固启动器、自动防关闭、防卸载；
- 不做未经用户点击的持续屏幕读取和数据库破解。

<sub>当前版本：2.4.0 · Beta · 番茄 ToDo 增强工作台</sub>
