# Weekyii iOS 转化率提升与产品战略执行计划

- **创建日期**：2026-12-10
- **适用分支**：`online-chatgpt-develop`（仅聚焦 iOS 端，暂不涉及 iPad 端）
- **当前版本基线**：`MARKETING_VERSION = 1.3`（`WeekyiiTests`: 600/600 PASS）
- **文档定位**：本文件既是战略依据与风险评审文档，也是后续逐阶段打勾追踪的执行清单（Living Checklist）。

---

## 一、战略背景与核心诊断

### 1.1 现状判断
- **产品内核是对的**：Weekyii 最具差异化、最容易形成口碑记忆的壁垒是两件事：
  1. **反焦虑执行哲学**：「立下今日之誓 → 一次只做一件事 → 到点未完即遗忘」；
  2. **高定主题审美与仪式感**：星盘 / 魔戒（Quenya）/ 纸墨 / 猫等同类少见的动态主题体验。
- **当前转化率低于市场平均值的 4 个代码级根因**：
  1. **零首启引导 & 零第 0 天试用触达**：`App/ContentView.swift` 与 `App/WeekyiiApp.swift` 无任何 Onboarding 流程，新用户打开即落入空白今日草稿页，70%–80% 的高意图第 0 天流量在连付费墙和主题都没见过的情况下直接流失。
  2. **免费/付费边界失衡**：`Services/PurchaseService.swift` 中 `VIPFeature` 仅 3 项（`themes` / `flexibleMode` / `cloudSync`）。项目、习惯、悬置箱、呆胶布、洞察统计、小组件全部免费；而 3 个付费项中 `cloudSync` 单设备新用户零感知、`flexibleMode` 理解门槛高、`themes` 藏在「设置 → 外观与主题」深处且无法试穿。
  3. **有 14 天试用却缺高光触达**：`WeekyiiProduct.yearly` 已配置 14 天试用（StoreKit 沙盒配置 ¥68/年），但付费页仅在 3 个被动撞墙点出现，缺少情绪峰值时的顺势引导。
  4. **付费页转化表达偏弱**：`Resources/VIPServiceView.swift` 4 档并列（月/季/年/永久）易引发选择犹豫，顶部主标语偏文艺，缺少清晰的免费 vs VIP 价值对比与「0 元开启 14 天、随时取消」的安心时间轴。

### 1.2 核心战略原则
- **少加横向大模块，先打通商业闭环**：短期内不再新增类似“项目/习惯”的新重型模块，全力聚焦 **首启转化漏斗 → 付费页升级 → 主题试穿与合理额度 → 审美传播飞轮**。
- **核心日/周执行永久免费，高阶扩展与定制进入 VIP**。
- **少下主观判断，多呈现客观事实；对老用户 100% 温和兼容，绝不锁死已有数据**。

---

## 二、对外发布机制与上线风险清单（必看）

> **发布前提确认**：Onboarding、新版付费页、主题限时试穿、软额度控制、结案海报均属于 iOS 原生代码改动，**必须打包发新版通过 App Store 审核后才会对线上用户生效**（建议规划为 `1.3.x` 或 `1.4` 正式版，先经 TestFlight 内部验证 24–48 小时再提交审核）。

以下 8 类对外暴露的真实风险，必须在开发与提审阶段逐条落盘防守：

| 风险类别 | 具体隐患场景 | 必须落实的防御方案 |
| --- | --- | --- |
| **1. App Store 3.1.2 订阅审核拒审** | Onboarding 软付费墙缺少关闭按钮、关闭按钮延迟/隐蔽、或缺少自动续费/隐私/EULA/恢复购买入口 | 软付费墙直接复用 `VIPServiceView` 合规底座：右上角**立即可见**的关闭按钮（×）+「恢复购买」+ 底部固定自动续费说明 + 隐私政策 & 标准 EULA 链接 |
| **2. 试用资格文案失实（3.1.2 高频拒审点）** | 已用过试用期的用户或非试用资格区账号，仍看到「今天 ¥0 免费体验 14 天」 | 严禁硬编码价格和试用天数！所有价格读 `product.displayPrice`，试用时间轴与按钮文案严格绑定 `purchases.isTrialEligible` 动态切换（「免费开启 14 天体验」vs「立即开通 VIP」） |
| **3. 弱网 / StoreKit 拉取失败导致首启卡死** | 审核员或地铁弱网下打开 Onboarding 第 4 屏，`purchases.products` 尚未返回导致白屏或无法进入 App | 第 4 屏内置加载态 + 重试按钮，且**任何状态下关闭按钮均立即可点**，随时可跳过进入主页；在 Onboarding 第 1 屏出现时即提前 `Task { await purchases.loadProducts() }` 预热 |
| **4. 覆盖升级老用户误弹 Onboarding（1 星差评重灾区）** | 已有历史数据的老用户升级新版后，突然被强行拉进新用户引导 | **双重跳过判定**：`hasCompletedOnboarding == true` **OR** 本地 SwiftData 已存在任意 Day / Task / Project / Habit 记录 **OR** `daysStartedCount > 0` **OR** 非默认用户设置，满足任一即视为老用户，静默标记完成、永不打扰 |
| **5. 换机/重装已付费 VIP 与 iCloud 同步弹窗打架** | 老 VIP 用户换新机重装，本地暂无数据导致弹 Onboarding，结果既向 VIP 推销付费，又与 `ContentView` 的 `showingInitialSyncDecision` 并发冲突 | ① 若 `purchases.hasVIP == true`，Onboarding 自动跳过第 4 屏付费墙；<br>② Onboarding 展示期间挂起 `showingInitialSyncDecision` / `accountResolutionPresentation`，待 Onboarding 关闭后再按原逻辑拉起同步决策 |
| **6. 主题限时试穿污染持久化与 iCloud 同步** | 免费用户试穿 VIP 主题后强退 App，若直接写入 `UserSettings.selectedTheme`，会导致免费用户永久白嫖或把 VIP 主题同步污染到其他设备 | 试穿状态与 `selectedTheme` **严格隔离**：引入独立的临时试穿态（`trialPreviewTheme` + `trialPreviewExpiresAt`），仅作用于渲染层与倒计时提示条，不写入 `selectedTheme`、不触发云同步；到期或冷启动超时自动无感回退原免费主题 |
| **7. 收紧免费额度引发老用户反感或审核质疑** | 老用户升级前已创建 3 个项目或 5 个习惯，若升级后变只读/报错会被狂打 1 星 | 采用 **Soft Cap（新建软上限）**：已有项目与习惯 **100% 可查看、编辑、完成、删除**；仅在 `活跃数 >= 免费上限` 且点击「新建」时才触发温和 VIP 试用引导，并写明「现有记录不受影响」 |
| **8. 多语言 & 自动化测试回归** | 新增中文文案漏配英文导致海外审核/英文环境乱码；首启全屏弹窗阻断 `-uiTesting` 导致 UITest 全挂 | ① 所有新文案全部写入 `Resources/Localizable.xcstrings`（`zh-Hans` + `en`）；<br>② `-uiTesting` 自动跳过 Onboarding，另提供 `-uiTestingForceOnboarding` 专测首启流 |

---

## 三、分阶段执行计划与进度追踪

### 阶段 0：锁定当前稳定基线（iOS 项目页改版提交）
- **目标**：将已验收的 iOS 项目首页（磁贴/轨迹分化）与项目详情页（随主题响应双轨卡片 + 阶段航道）干净提交至 `online-chatgpt-develop`。
- **涉及文件**：
  - `Features/Extensions/ExtensionsHubView.swift`
  - `Features/Extensions/ProjectDetailView.swift`
- **执行清单**：
  - [x] 完成项目首页磁贴 4 尺寸重构 + 轨迹视图分化 + 详情页双轨阶段航道
  - [x] 核验 0 行逻辑/模型/iCloud/Widget 改动，`WeekyiiTests` 600/600 PASS
  - [x] 提交当前阶段改动到 `online-chatgpt-develop`（含本计划文档）

---

### 阶段 1：首日交互式沙箱体验（Interactive Day Sandbox，零污染模拟真实一天）
- **目标**：摒弃突兀的 PPT 弹窗和进门拦路付费墙，让新用户在**纯内存沙箱（100% 真实手感、0% 污染真实 SwiftData / iCloud / 启动天数）**里亲手走完 Weekyii 完整的一天，真正爱上产品后再开启自己的真实第一天。
- **核心体验闭环**：
  1. **模拟草稿态（Draft）**：预置 1 条轻任务，引导用户添加 1 条模拟任务（支持手动输入或推荐芯片一键添加）；
  2. **准备开始 + 呆胶布（MindStamp）仪式**：点击「准备开始」弹出呆胶布仪式 Sheet，写一句给今天的提醒，点击「立下今日之誓」锁定队列；
  3. **专注推进（Focus / Frozen / Complete）**：亲手点击「完成专注」感受逐项解锁，同时支持点击「体验遗忘」感受截止时间清零的另一条路径；
  4. **模拟日结案**：展示「全部兑现」或「到点遗忘」结案卡，提供「开启我的真实第一天」主入口与克制的「看看 VIP 主题」次入口（绝不强推），退出后真实今日 100% 干净无污染。
- **老用户 & 边界保护**：
  - `OnboardingEligibilityResolver`（纯函数 + 5 项单元测试）：老用户升级静默跳过、`-uiTesting` 跳过、`-uiTestingForceOnboarding` 随时调起复测。
  - 沙箱展示期间与 `ContentView` 的 iCloud 同步决策弹窗互斥。
- **执行清单**：
  - [x] 新增 `OnboardingEligibilityResolver` 与单元测试（覆盖全新安装 / 老用户升级 / 老 VIP 换机 / `-uiTesting`）
  - [x] 重构 `Features/Onboarding/OnboardingFlowView.swift` 为纯内存一日交互沙箱（草稿 → 呆胶布启动 → 专注/冻结/完成 → 结案/遗忘两条路径）
  - [x] 在 `App/ContentView.swift` 接入首启展示逻辑，并处理与 iCloud 弹窗互斥
  - [x] 补齐 `Resources/Localizable.xcstrings` 中英文双语文案
  - [x] 全量 `WeekyiiTests` 跑通（605/605 PASS）+ 模拟器实测全链路确认
  - [x] 修订版阶段 1 提交到 `online-chatgpt-develop`

---

### 阶段 2：付费页转化重构 + 高意图场景触达（主题试穿 & 软额度 & 高光引导）
- **目标**：把 VIP 从「可有可无的皮肤包」升级为「清晰的进阶效率与审美体系」，在最高意图的瞬间自然转化。
- **具体拆解**：
  1. **重构 `Resources/VIPServiceView.swift`**：
     - 主推卡片聚焦年费（`14 天 ¥0 试用 → 年费`，全部动态读 StoreKit）；其余档位（月/季/永久）清晰紧凑排列；
     - 新增直观的 **「免费 vs VIP」能力对照表** + **3 步安心试用时间轴**（动态适配 `isTrialEligible`）；
     - 主 CTA 按钮文案强行动导向（`免费开启 14 天体验` / `立即开通 VIP`）。
  2. **VIP 主题「无限次限时试穿 10 分钟」**：
     - 免费用户在「外观与主题」选中 VIP 主题时，提供「**试穿 10 分钟**」按钮（支持无限次重复试穿，与「开通 VIP」并列）；
     - 试穿期间通过独立临时状态覆盖渲染（不污染 `selectedTheme` 和 iCloud），主页顶部显示极简可收起胶囊「正在试穿「星盘」· 免费试用 14 天保留」，到期自动无感恢复。
  3. **温柔的免费进阶额度（Soft Cap，100% 保护老用户）**：
     - 免费额度确认：**5 个活跃项目 + 5 个活跃习惯**（核心今天/本周/过去/未来永久不设限）；
     - 已有超额老数据完全可看/可改/可完成；仅新建第 6 个活跃项目或第 6 个活跃习惯时优雅拉起 `VIPServiceView`（高亮对应权益）。
  4. **高光时刻单次轻触达**：
     - 用户**首次完成当日全部任务**时，在完成卡片底部展示一行克制的试用提示（仅展示一次、可忽略、绝不弹窗打断仪式感）。
  > **工程维护约定（已记录）**：未来若给 `TodayView` 新增任何必填 `@EnvironmentObject`，必须同步在 `Features/Onboarding/OnboardingFlowView.swift` 的沙箱注入处补齐，以保证新手体验沙箱 100% 自动同步最新 `TodayView` 且零崩溃。
- **执行清单**：
  - [x] 升级 `VIPServiceView.swift`（3 步试用时间轴 + 免费/VIP 能力对照 + 4 权益网格）
  - [x] 实现 VIP 主题无限次 10 分钟限时试穿机制（独立内存临时态 + 顶部倒计时条 + 到期自动回退 + 单元测试）
  - [x] 落地免费 5 项目 / 5 习惯软上限逻辑（含老用户零锁定保护 + 单元测试）
  - [x] 接入「首次全天完成」高光轻引导
  - [x] 补齐 `Resources/Localizable.xcstrings` 24 条中英文双语文案
  - [x] 全量 `WeekyiiTests` 跑通（607/607 PASS）+ 模拟器安装启动
  - [x] 阶段 2 提交到 `online-chatgpt-develop`

---

### 阶段 3：审美增长飞轮 —— 「今日结案海报」一键分享
- **目标**：把 Weekyii 独有的「完成仪式感」和「到点遗忘释然感」+ 高定主题插画，做成用户愿意主动发小红书/抖音/朋友圈的原生分享卡片，拉动自然新增流量。
- **具体拆解**：
  - 在「今日全部完成」与「今日已过期（遗忘）」两种结算态提供「分享今日结案」按钮；
  - 使用 SwiftUI `ImageRenderer` 导出高清 3:4 / 9:16 主题海报（融合当前激活主题背景、日期、完成/遗忘统计、极简 Weekyii 水印）；
  - 系统原生 `ShareLink` / 存图分享，零第三方 SDK 依赖。
- **执行清单**：
  - [x] 设计并实现 `TodayClosurePosterView`、`TodayClosurePosterSheet` 与 `@3x` `ImageRenderer` 导出服务（支持 3:4 社交图 / 9:16 故事图切换）
  - [x] 接入 `TodayView` 完成态与遗忘态结算入口（严格只留遗忘计数，绝不泄露过期详情）
  - [x] 补齐 15 条中英双语文案 + 隐私防泄露与 `@3x` 图像渲染单元测试（`WeekyiiTests` 608/608 PASS）
  - [x] 阶段 3 提交到 `online-chatgpt-develop`

---

### 阶段 4：发布前总检 & 上线后数据复盘口径
- **目标**：确保 App Store 审核一次通过，并建立清晰的上线后转化观测基准。
- **提审前必检项**：
  - [ ] StoreKit 沙盒全链路测试（购买 / 14 天试用 / 取消 / 恢复购买 / 无试用资格账号文案切换）
  - [ ] 全新安装 / 从旧版覆盖升级 / 弱网断网 / 深浅色 / 中英文 5 组验收回归
  - [ ] 更新 App Store 截图与宣传文案（首图直出高定主题 + 承诺与遗忘核心卖点）
  - [ ] 编写 App Store Review Notes（说明 14 天试用逻辑、关闭按钮位置、老用户数据零受影响）
- **上线后核心观测指标（App Store Connect → App Analytics）**：
  - **下载 → 试用开启率**（目标：由当前低于市场均值提升至 **5%–10%+**）
  - **试用 → 付费留存率**（关注第 14 天后真实扣款转化，目标 **30%–45%**）
  - **客单结构**：观察年费 vs 永久版占比，验证 14 天试用对年费的拉动效果

---

## 四、执行日志（每完成一步在此追加）
- **2026-12-10**：建立本战略与执行计划文档，明确 4 阶段路线与 8 项 App Store 线上发布防线。
- **2026-12-10（阶段 0 完成）**：提交 iOS 项目首页（磁贴/轨迹分化）与项目详情页（随主题双轨卡片 + 阶段航道）至 `online-chatgpt-develop`（`WeekyiiTests` 600/600 PASS，0 逻辑层改动）。
- **2026-12-10（阶段 1 完整 5 步定稿）**：融合「① 哲学开场 → ② 痛点问答与真实截止时间设定 → ③ 实时主题世界挑选 → ④ 独立内存 SwiftData 容器托管 100% 真实 `TodayView` + 3 步实时打卡渐进引导（添任务 ✓ → 呆胶布启动 ✓ → 完成/遗忘 ✓）→ ⑤ 合规 14 天免费试用收官」，零污染真实数据，`WeekyiiTests` 605/605 PASS。
- **2026-12-10（阶段 2 完成）**：重构 `VIPServiceView`（3 步安心试用时间轴 + 免费 vs VIP 权益对比表 + 4 权益网格）、上线无限次 10 分钟 VIP 主题限时试穿（纯内存态不污染 `selectedThemeRaw`/iCloud + 全局顶部倒计时悬浮条）、落地免费 5 活跃项目 / 5 活跃习惯软上限（100% 保护老用户已有数据）、接入首次全天完成轻触达，`WeekyiiTests` 607/607 PASS，提交至 `online-chatgpt-develop`。
- **2026-12-10（阶段 3 完成）**：落地「今日结案海报」一键生成与原生分享飞轮（`TodayClosurePosterView` + `TodayClosurePosterSheet`，支持 3:4 社交图 / 9:16 故事图 `@3x` 高清渲染、完整响应所有主题画风与深浅色、支持「全部兑现」与「到点遗忘」双路径且严格不泄露过期任务详情），`WeekyiiTests` 608/608 PASS，提交至 `online-chatgpt-develop`。
