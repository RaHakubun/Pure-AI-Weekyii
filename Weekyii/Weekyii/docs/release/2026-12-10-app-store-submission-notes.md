# Weekyii iOS 1.4 (1) 上架提审材料（Release Ready）

- **分支**：`online-chatgpt-develop`
- **版本基线**：`MARKETING_VERSION = 1.4` / `CURRENT_PROJECT_VERSION = 1`（主 App 与 `WeekyiiWidget` 已同步）
- **工程验证**：
  - `Release (-O WMO)` 全量编译（含 `WeekyiiWidget`）：**BUILD SUCCEEDED**
  - `WeekyiiTests` 单元测试：**611/611 PASS（0 failures）**
  - 法律链接探活：Apple 标准 EULA（`HTTP 200`）、隐私政策（`HTTP 200`）

---

## 一、App Store「新功能 / What's New」（可直接粘贴）

### 中文（简体）
```
这一次，让每一天与每一个长期项目都更有掌控感：

• 全新第 8 套高定主题「青瓷」：灵感源自宋代汝窑天青与金缮工艺，覆盖专属海棠委角专注主卡、名窑四色扩展看板、12 枚宋瓷手绘矢量图标与专属山水状态画卷。
• 8 套 VIP 主题视觉深化：全部 VIP 主题卡片升级为按模块/语义区分的独立底色；「终端」主题截止时间卡片升级为随紧迫度跃动的绿色 0/1 代码火焰；优化「猫猫」主题动态插画与「数据与安全」保险库布局。
• 全新「项目立项工作室」：全屏 4 步渐进式引导，帮你理清目标、周期与关键备忘，并实时预览专属主题立项卡与磁贴尺寸。
• 草稿与冻结区「四象限智能整理」：新增单一整理按钮（轻按轮切四象限 / 来源 / 类型 / 项目优先 / 习惯优先，长按切换分区紧凑视图与标准列表），手动拖拽自动保留自定义顺序，严格与灵动模式均与专注顺序实时同步。
• 每日 15 分钟 VIP 主题与灵动模式试穿：免费用户每天可免费试穿 15 分钟，窗口内支持 8 套 VIP 主题任意互切并同步体验灵动模式，满意再开启 14 天免费试用。
• 今日结案海报与首日交互沙箱：支持导出 3:4 / 9:16 主题结案海报（仅留遗忘计数、不暴露未完细节）；新用户打开即可在独立体验空间完整走完 Weekyii 的一天。
```

### English
```
This release brings deeper focus, richer craftsmanship, and effortless ways to experience Weekyii:

• New 8th Premium Theme — "Celadon": Inspired by Song-dynasty Ru-ware porcelain and Kintsugi gold seams, featuring indented-corner porcelain hero cards, four-kiln extension tiles, 12 hand-drawn ceramic glyphs, and a serene shanshui artwork canvas.
• Visual Craft Across All 8 VIP Themes: Every VIP theme now gives each card its own harmonized surface tint; Terminal's Kill Time card features a live green 0/1 binary code flame that intensifies as your cutoff approaches; plus a refined Vault layout for Data & Security.
• Full-Screen Project Studio: A guided 4-step charter flow to define your goal, timeline, notes, and custom tile identity with a live preview card.
• Four-Quadrant Queue & Smart Organize: Tap to cycle Eisenhower Quadrants, Source, Type, Project-First, or Habit-First sorting—or long-press to switch between Grouped Compact sub-zones and Standard List—always synced 1:1 with your next Focus task.
• Daily 15-Minute VIP Try-On: Non-VIP users can preview all 8 premium themes (switching freely within the 15-minute window) together with Flexible Mode once per day before starting a 14-day free trial.
• Today Closure Posters & Day-One Sandbox: Export 3:4 or 9:16 closure cards (expired tasks stay private—count only) and let new users experience a complete simulated Weekyii day.
```

---

## 二、App Store Review Notes（英文，直接粘贴至 App Store Connect → App Review Information → Notes）

```
Thank you for reviewing Weekyii 1.4. Here are a few helpful notes regarding the updated flows in this release:

1. Interactive 5-Step Onboarding & Isolated Sandbox (New Users Only):
   - Newly installed users are guided through a 5-step onboarding flow, including an interactive simulated "Today" experience running on an isolated in-memory SwiftData container (Step 4) so users can try adding a task, starting the day, completing focus, and experiencing cutoff expiration without modifying real data.
   - Existing users upgrading from previous versions automatically skip onboarding.
   - Step 5 presents an optional 14-day VIP trial offer with an immediately visible Close button in the top corner, Restore Purchases, Privacy Policy, and Apple's Standard EULA.

2. Dynamic StoreKit Pricing & 14-Day Trial Eligibility (Guideline 3.1.2):
   - All subscription prices are fetched dynamically via StoreKit 2 (`product.displayPrice`).
   - Trial copy and timeline UI dynamically adapt to `isTrialEligible` (non-eligible accounts see standard subscription copy without free-trial claims).

3. Daily 15-Minute VIP Theme & Flexible Mode Try-On:
   - Non-VIP users can tap any of the 8 premium themes in Settings > Appearance or in the VIP Services carousel to preview it live for 15 minutes (once per calendar day).
   - Inside the active 15-minute window, users may switch freely among all 8 VIP themes without resetting the countdown and may also try Flexible Mode.
   - iCloud Sync and Extension quota limits remain strictly gated to active VIP entitlements. Upon expiry, the app automatically reverts to the user's free theme and Strict Mode.

4. Soft Cap for Free Extensions (5 Projects / 5 Habits / 3 Suspended Tasks / 5 Mind Stamps):
   - Core daily and weekly planning remains completely free. Non-VIP users can maintain up to 5 active projects, 5 active habits, 3 suspended tasks, and 5 mind stamps; creating beyond the cap opens the optional VIP upgrade sheet.
   - Existing users who already exceed these counts retain 100% full read, edit, complete, assign, and delete access to all existing records.
```

---

## 三、App Store 截图更新建议清单（优先更新前 4 张）

| 序号 | 建议画面 | 核心卖点文案 |
| --- | --- | --- |
| **图 1（首图）** | 高定主题（「青瓷」或「昆雅」）下的「当下」专注执行页 + 分区紧凑队列 | 一次只做一件事 · 到点未完即遗忘 |
| **图 2** | 「终端」主题 0/1 代码火焰截止时间卡 + 今日结案海报（3:4 特写） | 每天都有体面收尾，拒绝清单焦虑 |
| **图 3** | 全屏「项目立项工作室」第 4 步（实时立项卡 + 磁贴选择器）+ 四色扩展看板 | 从立项到周推进，把大目标拆进每一周 |
| **图 4** | VIP 高定主题画廊（青瓷 / 昆雅 / 星轨 / 猫猫 / 终端）+ 每日 15 分钟试穿 | 8 套高定动态主题，每日免费试穿 15 分钟 |
