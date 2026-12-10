# Weekyii iOS 上架提审材料（Release Ready）

- **分支**：`online-chatgpt-develop`
- **版本基线**：`MARKETING_VERSION = 1.4` / `CURRENT_PROJECT_VERSION = 1`（主 App 与 `WeekyiiWidget` 已同步）
- **工程验证**：
  - `Release (-O WMO)` 全量编译（含 `WeekyiiWidget` + `-validate-for-store`）：**BUILD SUCCEEDED**
  - `Release` 二进制模拟器冷启动验证：**运行稳定，零主线程栈溢出崩溃**
  - `WeekyiiTests` 单元测试：**610/610 PASS（0 failures）**
  - `Localizable.xcstrings` 本轮新增 `231` 条词条：**0 缺失、0 占位符错位**
  - 法律链接探活：Apple 标准 EULA（`HTTP 200`）、隐私政策（`HTTP 200`）

---

## 一、App Store「新功能 / What's New」（可直接粘贴）

### 中文（简体）
```
这一次，让每一天与每一个长期项目都更有掌控感：

• 全新「项目立项工作室」：全屏 4 步渐进式引导，帮你理清目标、周期与关键备忘，并实时预览专属主题立项卡与磁贴尺寸。
• 草稿与冻结区「四象限智能整理」：新增单一整理按钮（轻按切换四象限 / 来源 / 类型排序，长按切换分区紧凑视图与标准列表），严格与灵动模式均与专注顺序实时同步。
• 今日结案海报：完成今日全部承诺或到达截止时间自动遗忘后，可一键生成 3:4 / 9:16 主题结案海报分享，严格仅留遗忘计数、不暴露未完细节。
• VIP 主题无限次 10 分钟试穿：现在可在「外观与主题」及「VIP 服务」中随时免费试穿任意高定动态主题 10 分钟，满意再开启 14 天免费体验。
• 全新交互式首日沙箱体验：新用户打开即可在独立体验空间里完整走完 Weekyii 的一天；优化呆胶布「人生补丁」引导与习惯缺勤标记，修复若干显示细节。
```

### English
```
This release brings deeper focus, clearer project momentum, and effortless ways to experience Weekyii:

• Full-Screen Project Studio: A guided 4-step charter flow to define your goal, timeline, notes, and custom tile identity with a live preview card.
• Four-Quadrant Queue & Grouped View: Tap the unified organize button to cycle Eisenhower Quadrants, Source, or Type sorting—or long-press to switch between Grouped Compact sub-zones and Standard List—always synced 1:1 with your next Focus task.
• Today Closure Posters: Export 3:4 or 9:16 theme-matched closure cards when you finish all tasks or reach your daily cutoff (expired tasks remain private—count only).
• Unlimited 10-Minute VIP Theme Try-On: Preview any premium dynamic theme live across the app for 10 minutes at a time from Appearance or the VIP page before starting a 14-day free trial.
• Interactive Day-One Sandbox & Polish: New users can experience a complete simulated Weekyii day before starting their own, plus refined MindStamp prompts, clear missed-habit markers, and UI polish across all themes.
```

---

## 二、App Store Review Notes（英文，直接粘贴至 App Store Connect → App Review Information → Notes）

```
Thank you for reviewing this update to Weekyii. Here are a few helpful notes regarding the new flows in this release:

1. Interactive 5-Step Onboarding & Isolated Sandbox (New Users Only):
   - Newly installed users are guided through a 5-step onboarding flow, including an interactive simulated "Today" experience running on an isolated in-memory SwiftData container (Step 4) so users can try adding a task, starting the day, completing focus, and experiencing cutoff expiration without modifying real data.
   - Existing users upgrading from previous versions automatically skip onboarding.
   - Step 5 presents an optional 14-day VIP trial offer with an immediately visible Close button ("Not now / Close") in the top corner, Restore Purchases, Privacy Policy, and Apple's Standard EULA.

2. Dynamic StoreKit Pricing & 14-Day Trial Eligibility (Guideline 3.1.2):
   - All subscription prices are fetched dynamically via StoreKit 2 (`product.displayPrice`).
   - Trial copy and timeline UI dynamically adapt to `isTrialEligible` (non-eligible accounts see standard subscription copy without free-trial claims).

3. Unlimited 10-Minute VIP Theme Try-On:
   - Non-VIP users can tap any premium theme in Settings > Appearance or in the VIP Services carousel to preview it live for 10 minutes (purely ephemeral in-memory state; automatically reverts to the user's free theme upon expiry without affecting saved preferences or iCloud sync).

4. Soft Cap for Free Active Projects & Habits (5 each):
   - Core daily/weekly planning remains completely free. Non-VIP users can maintain up to 5 active projects and 5 active habits; creating a 6th prompts the optional VIP upgrade sheet.
   - Existing users with more than 5 active projects or habits retain 100% full read/edit/complete access to all existing records.
```

---

## 三、App Store 截图更新建议清单（优先更新前 4 张）

| 序号 | 建议画面 | 核心卖点文案 |
| --- | --- | --- |
| **图 1（首图）** | 高定主题（星盘或昆雅）下的「当下」专注执行页 + 分区紧凑队列 | 一次只做一件事 · 到点未完即遗忘 |
| **图 2** | 今日「全部完成」与「到点遗忘」双路径结案海报（3:4 卡片特写） | 每天都有体面收尾，拒绝清单焦虑 |
| **图 3** | 全屏「项目立项工作室」第 4 步（实时立项卡 + 颜色/磁贴选择器）+ 项目磁贴看板 | 从立项到周推进，把大目标拆进每一周 |
| **图 4** | VIP 高定主题画廊（昆雅 / 星盘 / 纸墨 / 猫猫）+ 10 分钟试穿提示条 | 7 套高定动态主题，随时免费试穿 |
