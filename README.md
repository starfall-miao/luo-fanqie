# 落·番茄

> 番茄 ToDo 的增强工作台：番茄 ToDo 负责一颗番茄，落·番茄负责一整个阶段的自己。

<p>
  <img alt="status" src="https://img.shields.io/badge/status-beta-orange" />
  <img alt="version" src="https://img.shields.io/badge/version-2.3.0--beta-f15b3d" />
  <img alt="flutter" src="https://img.shields.io/badge/Flutter-3.47.9-027DFD?logo=flutter" />
  <a href="https://github.com/starfall-miao/luo-fanqie/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/starfall-miao/luo-fanqie/actions/workflows/ci.yml/badge.svg" /></a>
</p>

落·番茄已从“另一个番茄钟”重建为 **`com.plan.kot32.tomatotime`（番茄 ToDo）的外挂增强层**：

- 番茄 ToDo 继续负责任务、番茄计时和它原有的习惯；
- 落·番茄补充：全天习惯、人生领域、学习计划、长期目标；
- 检测番茄 ToDo 并接管守护；
- 睡眠/重要时段锁机、白名单、每月退出次数；
- 通知 snooze、应用使用统计、自建文件服务器同步；
- 旧番茄计时与待办保留，但收进二级“计时与待办”入口。
- v2.3 全新界面：参考 FlClash 的 Material 3 设计语言，加入八套种子色、纯黑模式、
  桌面侧栏与移动端悬浮胶囊导航，今日页升级为仪表盘。

<p align="center">
  <img src="docs/screenshots/01-today.png" width="180" alt="今日工作台" />
  <img src="docs/screenshots/02-growth.png" width="180" alt="成长计划" />
  <img src="docs/screenshots/03-guard.png" width="180" alt="守护" />
  <img src="docs/screenshots/04-data.png" width="180" alt="数据" />
  <br />
  <sub>今日 · 成长 · 守护 · 数据</sub>
</p>

<p align="center">
  <img src="docs/screenshots/09-settings.png" width="180" alt="偏好设置" />
  <img src="docs/screenshots/12-appearance.png" width="180" alt="外观与种子色" />
  <img src="docs/screenshots/10-focus.png" width="180" alt="专注计时" />
  <img src="docs/screenshots/11-session.png" width="180" alt="专注沉浸" />
  <br />
  <sub>偏好设置 · 外观与八套种子色 · 专注计时 · 沉浸专注</sub>
</p>

<p align="center">
  <img src="docs/screenshots/08-wide-dashboard.png" width="760" alt="横屏工作台" />
  <br />
  <sub>横屏与桌面使用 236px 侧栏 + 内容区</sub>
</p>

<p align="center">
  <img src="docs/screenshots/13-wide-ocean-dark.png" width="760" alt="海湾种子色 + 纯黑模式" />
  <br />
  <sub>海湾种子色 + 纯黑模式 + 侧栏工作台</sub>
</p>

## 界面与体验（v2.3）

详细的设计语言映射、组件清单与逐页改动见 [docs/ui-redesign.md](docs/ui-redesign.md)。

- **FlClash 风格设计体系**：Material 3 动态色板、分层表面、24px 大圆角无描边卡片、
  胶囊分段控件与按钮；暖色奶油旧主题彻底替换。
- **八套种子色**：番茄（默认）、落日、森林、海湾、紫藤、樱粉、琥珀、石墨，
  在「我的 → 外观」即时切换，深浅色同源。
- **纯黑模式**：OLED 屏幕更省电；**悬浮导航**：移动端默认使用 FlClash 式悬浮胶囊底栏，
  可一键切回停靠底栏。两者都会持久化。
- **今日仪表盘**：今日目标 / 实时倒计时焦点环、今日专注 / 连续天数 / 今日完成三项指标、
  「下一件要紧事」可直接开始专注、今日成长习惯胶囊、本周专注柱状趋势、
  下一次锁机与番茄 ToDo 联动状态卡；宽屏双栏、窄屏单栏。
- **我的 / 设置**：新增主题模式胶囊、八套种子色网格、背景纹理、纯黑、悬浮导航、
  毛玻璃、看板娘与天气背景选择；保留全部原有专注、学霸模式、锁机、白名单、
  数据清理、同步与安全设置。
- **性能**：移除首页大图解码与采样；背景渐变 / 光晕合并为单个 `CustomPainter` 并用
  `RepaintBoundary` 隔离；页面懒加载并保留滚动 / 筛选状态；不可见页暂停动画
  （`TickerMode`）；移动端键盘弹出时自动隐藏悬浮导航。

## 新导航

| 模块 | 内容 |
| --- | --- |
| **今日** | 今日目标 / 倒计时焦点环、下一件要紧事、成长习惯打卡、周趋势、锁机与联动状态、旧计时/待办入口 |
| **成长** | 全天习惯（支持撤销打卡）、人生领域筛选、学习计划、长期目标与进度 |
| **守护** | 番茄 ToDo 联动与状态总览、系统权限、锁机计划、白名单、显式页面导入 |
| **数据** | 今日目标 Hero、主题化日 / 周 / 月 / 年统计、专注热力、最近记录、打断原因、应用使用 |
| **我的** | 外观（种子色 / 纯黑 / 悬浮导航 / 纹理）、主模式、专注增强、同步、安全与关于 |

## 与番茄 ToDo 的边界

番茄 ToDo **没有公开 API**。落·番茄不会假装可以自动双向同步：

- 能检测：是否安装、前台包名、通知、系统使用情况；
- 能守护：全屏提醒、锁定任务、勿扰、通知 snooze、白名单；
- 能导入：后续通过无障碍“显式抓取当前页面文字”，由用户确认后导入；
- **不能**：读取它的内部数据库、修改它的任务、替它开始计时、双向同步。

当前 Beta 已支持显式页面抓取：开启独立无障碍服务后，番茄ToDo 页面会出现「导入此页」按钮；抓取的文字回到 Guard 页预览、勾选后导入成长模块。不会持续读取屏幕。

## Android 系统守护

- 番茄 ToDo 包名：`com.plan.kot32.tomatotime`
- 可选系统权限：通知使用权、使用情况访问、无障碍、勿扰、电池优化/自启动
- 屏幕锁定：独立锁机页，每月 3 次提前打开机会
- 睡眠 / 重要时段锁机：每日开始时间 + 跨夜时长
- 通知 snooze：系统勿扰不可用时兜底，不读取通知内容
- 应用白名单：学习类应用建议，排除手机厂商自带包名

> iOS、桌面和 Web 没有上述系统级能力；它们保留同一套成长、数据、导入和同步界面，不提供假开关。

## 成长模块

- 全天习惯：不依赖番茄计时，每天可打卡，记录连续天数；
- 打卡后可以再次点击撤销，避免误触后无法回退；
- 人生领域：学习、健康、创作、关系、财务，可自定义和筛选；
- 长期目标 / 学习计划：目标量、当前进度、所属人生领域；
- 未来会继续扩展人生领域、阶段复盘和学习档案。

## 数据与同步

- 数据页保留日/周/月/年折线图、打断原因、应用使用全部/单应用查询。
- 数据页顶部新增今日目标进度环与统计摘要，空数据状态给出明确引导。
- 待办页支持按标题 / 标签 / 备注搜索，任务卡展示优先级、类型、截止日期与进度。
- 同步仍只支持用户自建的 WebDAV / OpenAlist / FTP，不接入第三方云。
- 本地数据优先；关闭同步时没有上传。
- 旧计时/待办数据仍保留在本机。

## 构建与测试

```bash
flutter pub get
flutter run
flutter test
```

要求 Flutter 3.47.9+、Dart 3.13+。

当前验证：**58 项测试通过**（另有 9 项 golden 截图测试默认跳过）、`flutter analyze` 0 issues；Android Release APK 由 GitHub Actions 自动构建并发布 Beta。

## 下载

<https://github.com/starfall-miao/luo-fanqie/releases>

所有 Release 都是 Beta / Pre-release。

## 明确不做

- 不抓取 B 站受版权音频；
- 不抓取网络天气照片，天气背景使用 Open-Meteo 数据 + 本地绘制场景；
- 不做隐藏桌面图标、改壁纸、加固启动器、自动防关闭、防卸载；
- 不做未经用户点击的持续屏幕读取和数据库破解。

<sub>当前版本：2.3.0 · Beta · 番茄 ToDo 增强工作台</sub>
