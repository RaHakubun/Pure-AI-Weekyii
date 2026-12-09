import SwiftUI
import SwiftData
import StoreKit

// MARK: - Eligibility & Resolution (Pure, Unit-Testable)

struct OnboardingEligibilityInput: Equatable, Sendable {
    let hasCompletedOnboarding: Bool
    let hasExistingTasks: Bool
    let hasExistingProjects: Bool
    let hasExistingHabits: Bool
    let daysStartedCount: Int
    let isRunningUITests: Bool
    let forceOnboardingForUITests: Bool
}

enum OnboardingEligibilityResolver {
    static let forceLaunchArgument = "-uiTestingForceOnboarding"

    static func shouldPresentOnboarding(_ input: OnboardingEligibilityInput) -> Bool {
        if input.forceOnboardingForUITests {
            return true
        }
        if input.isRunningUITests {
            return false
        }
        if input.hasCompletedOnboarding {
            return false
        }
        if input.hasExistingTasks || input.hasExistingProjects || input.hasExistingHabits || input.daysStartedCount > 0 {
            return false
        }
        return true
    }

    static func shouldShowSoftPaywall(hasVIP: Bool) -> Bool {
        !hasVIP
    }

    static func resolvedThemeAfterDismiss(
        pickedTheme: WeekTheme,
        hasVIP: Bool,
        fallbackTheme: WeekTheme = .amber
    ) -> WeekTheme {
        if pickedTheme.requiresVIP && !hasVIP {
            return fallbackTheme
        }
        return pickedTheme
    }
}

// MARK: - Onboarding Flow View

struct OnboardingFlowView: View {
    enum Step: Int, CaseIterable {
        case philosophy = 0
        case themePicker = 1
        case firstTask = 2
        case softPaywall = 3
    }

    let onComplete: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var userSettings: UserSettings
    @Environment(PurchaseService.self) private var purchases

    @State private var currentStep: Step = .philosophy
    @State private var pickedTheme: WeekTheme = .astrolabe
    @State private var firstTaskTitle: String = ""
    @State private var selectedPlan: WeekyiiProduct = .yearly
    @State private var isPurchasing = false
    @State private var alertMessage: String?
    @FocusState private var isTaskFieldFocused: Bool

    private let curatedThemes: [WeekTheme] = [.astrolabe, .quenya, .paper, .cat, .amber, .ocean]

    private let taskSuggestions: [String] = [
        String(localized: "onboarding.task.suggestion.1", defaultValue: "整理本周最重要的三件事"),
        String(localized: "onboarding.task.suggestion.2", defaultValue: "专注阅读 30 分钟"),
        String(localized: "onboarding.task.suggestion.3", defaultValue: "推进手头最关键的一项工作")
    ]

    private var activePreviewTheme: WeekTheme {
        currentStep == .philosophy ? .amber : pickedTheme
    }

    private var previewColors: WeekThemePalette {
        activePreviewTheme.palette(for: .system, systemIsDark: colorScheme == .dark)
    }

    private var accentColor: Color { Color(hex: previewColors.primary) }
    private var bgPrimary: Color { Color(hex: previewColors.backgroundPrimary) }
    private var bgSecondary: Color { Color(hex: previewColors.backgroundSecondary) }
    private var textPrimary: Color { Color(hex: previewColors.textPrimary) }
    private var textSecondary: Color { Color(hex: previewColors.textSecondary) }
    private var textTertiary: Color { Color(hex: previewColors.textTertiary) }

    var body: some View {
        ZStack {
            // Dynamic theme-reactive background
            ZStack(alignment: .top) {
                bgPrimary
                ThemeSceneBackdropCanvas(
                    backdrop: activePreviewTheme.skin.sceneBackdrop,
                    variant: .horologyVault
                )
                RadialGradient(
                    colors: [accentColor.opacity(0.18), accentColor.opacity(0)],
                    center: .top,
                    startRadius: 0,
                    endRadius: 360
                )
                .frame(height: 440)
            }
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.35), value: activePreviewTheme)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                Group {
                    switch currentStep {
                    case .philosophy:
                        philosophyStep
                    case .themePicker:
                        themePickerStep
                    case .firstTask:
                        firstTaskStep
                    case .softPaywall:
                        softPaywallStep
                    }
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))
            }
        }
        .task {
            // Preload StoreKit products on Step 1 so Step 4 has zero blank flash.
            if purchases.products.isEmpty {
                await purchases.loadProducts()
            }
            await purchases.refreshAccess()
        }
        .alert(
            String(localized: "vip.title", defaultValue: "VIP 服务"),
            isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )
        ) {
            Button(String(localized: "action.ok", defaultValue: "好的")) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            if currentStep != .philosophy {
                Button {
                    isTaskFieldFocused = false
                    withAnimation(.snappy(duration: 0.28)) {
                        if let prev = Step(rawValue: currentStep.rawValue - 1) {
                            currentStep = prev
                        }
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(textSecondary)
                        .frame(width: 34, height: 34)
                        .background(textPrimary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 34, height: 34)
            }

            Spacer()

            // Step indicator dots
            HStack(spacing: 6) {
                let totalSteps = OnboardingEligibilityResolver.shouldShowSoftPaywall(hasVIP: purchases.hasVIP) ? 4 : 3
                ForEach(0..<totalSteps, id: \.self) { idx in
                    Capsule()
                        .fill(idx == currentStep.rawValue ? accentColor : textPrimary.opacity(0.16))
                        .frame(width: idx == currentStep.rawValue ? 20 : 6, height: 6)
                }
            }
            .animation(.snappy(duration: 0.24), value: currentStep)

            Spacer()

            if currentStep == .softPaywall {
                Button {
                    finishOnboarding()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(textSecondary)
                        .frame(width: 34, height: 34)
                        .background(textPrimary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "vip.close", defaultValue: "关闭"))
                .accessibilityIdentifier("onboardingPaywallCloseButton")
            } else {
                Button {
                    isTaskFieldFocused = false
                    finishOnboarding()
                } label: {
                    Text(String(localized: "onboarding.skip", defaultValue: "跳过"))
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboardingSkipButton")
            }
        }
    }

    // MARK: - Step 1: Philosophy

    private var philosophyStep: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 16)

            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.14))
                        .frame(width: 72, height: 72)
                    Image(systemName: "sun.horizon.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(accentColor)
                }

                Text("Weekyii")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)

                Text(String(localized: "onboarding.step1.subtitle", defaultValue: "不堆砌无尽清单，只兑现今天的承诺"))
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }

            Spacer(minLength: 24)

            VStack(spacing: 12) {
                principleCard(
                    icon: "seal.fill",
                    title: String(localized: "onboarding.principle.1.title", defaultValue: "立下今日之誓"),
                    detail: String(localized: "onboarding.principle.1.detail", defaultValue: "早上确定今天要做的事，点击启动后队列即刻锁定。")
                )
                principleCard(
                    icon: "scope",
                    title: String(localized: "onboarding.principle.2.title", defaultValue: "一次只做一件事"),
                    detail: String(localized: "onboarding.principle.2.detail", defaultValue: "专注区只留当前唯一焦点，做完再解锁下一项。")
                )
                principleCard(
                    icon: "flame.fill",
                    title: String(localized: "onboarding.principle.3.title", defaultValue: "到点未完即遗忘"),
                    detail: String(localized: "onboarding.principle.3.detail", defaultValue: "到达截止时间自动清零，不把焦虑拖进明天。")
                )
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 24)

            primaryButton(
                title: String(localized: "onboarding.step1.cta", defaultValue: "开始定制我的 Weekyii"),
                identifier: "onboardingContinueStep1"
            ) {
                advance(to: .themePicker)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    private func principleCard(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(accentColor)
                .frame(width: 40, height: 40)
                .background(accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)
                Text(detail)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(bgSecondary.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(textPrimary.opacity(0.08), lineWidth: 0.75)
        )
    }

    // MARK: - Step 2: Live Theme Showcase

    private var themePickerStep: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(String(localized: "onboarding.step2.title", defaultValue: "挑一个你喜欢的视觉世界"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)
                Text(String(localized: "onboarding.step2.subtitle", defaultValue: "点选即可实时预览，稍后随时可在设置中切换"))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(textSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.top, 12)

            Spacer(minLength: 14)

            // Live miniature phone preview of selected theme
            VIPThemePreviewCard(theme: pickedTheme)
                .frame(width: 176, height: 280)
                .shadow(color: accentColor.opacity(0.22), radius: 20, x: 0, y: 10)
                .id(pickedTheme)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .animation(.snappy(duration: 0.25), value: pickedTheme)

            Spacer(minLength: 16)

            // Horizontal theme selector chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(curatedThemes) { theme in
                        let isSelected = theme == pickedTheme
                        let tColors = theme.palette(for: .system, systemIsDark: colorScheme == .dark)
                        Button {
                            withAnimation(.snappy(duration: 0.24)) {
                                pickedTheme = theme
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Color(hex: tColors.primary))
                                    .frame(width: 14, height: 14)
                                    .overlay(
                                        Circle().strokeBorder(.white.opacity(0.75), lineWidth: 1.5)
                                    )
                                Text(theme.displayName)
                                    .font(.system(size: 13.5, weight: isSelected ? .bold : .semibold, design: .rounded))
                                    .foregroundStyle(isSelected ? textPrimary : textSecondary)
                                if theme.requiresVIP {
                                    Text("VIP")
                                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Color(hex: tColors.primary))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Color(hex: tColors.primary).opacity(0.14), in: Capsule())
                                }
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background(
                                isSelected ? bgSecondary : bgSecondary.opacity(0.65),
                                in: Capsule(style: .continuous)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        isSelected ? Color(hex: tColors.primary) : textPrimary.opacity(0.1),
                                        lineWidth: isSelected ? 1.5 : 0.75
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }

            Spacer(minLength: 18)

            primaryButton(
                title: String(localized: "onboarding.continue", defaultValue: "继续"),
                identifier: "onboardingContinueStep2"
            ) {
                advance(to: .firstTask)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Step 3: Write First Task

    private var firstTaskStep: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(String(localized: "onboarding.step3.title", defaultValue: "写下今天的第一件小事"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)
                Text(String(localized: "onboarding.step3.subtitle", defaultValue: "它会直接放入你的今日草稿，随时可以增删或启动"))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(textSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.top, 16)

            Spacer(minLength: 24)

            VStack(alignment: .leading, spacing: 14) {
                TextField(
                    String(localized: "onboarding.step3.placeholder", defaultValue: "例如：整理本周最重要的三件事"),
                    text: $firstTaskTitle
                )
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .background(bgSecondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(accentColor.opacity(isTaskFieldFocused ? 0.6 : 0.2), lineWidth: 1.2)
                )
                .focused($isTaskFieldFocused)
                .submitLabel(.done)
                .onSubmit { proceedFromFirstTask() }

                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "onboarding.step3.suggestions", defaultValue: "或者直接点选一条灵感"))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(textTertiary)
                        .padding(.horizontal, 2)

                    ForEach(taskSuggestions, id: \.self) { suggestion in
                        Button {
                            firstTaskTitle = suggestion
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: firstTaskTitle == suggestion ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(firstTaskTitle == suggestion ? accentColor : textTertiary)
                                Text(suggestion)
                                    .font(.system(size: 14, weight: .medium, design: .rounded))
                                    .foregroundStyle(textPrimary)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(bgSecondary.opacity(0.85), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(
                                        firstTaskTitle == suggestion ? accentColor.opacity(0.4) : textPrimary.opacity(0.08),
                                        lineWidth: 0.75
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 24)

            VStack(spacing: 10) {
                let hasText = !firstTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                primaryButton(
                    title: hasText
                        ? String(localized: "onboarding.step3.cta_add", defaultValue: "放入今日草稿并继续")
                        : String(localized: "onboarding.step3.cta_later", defaultValue: "稍后再写"),
                    identifier: "onboardingContinueStep3"
                ) {
                    proceedFromFirstTask()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Step 4: 14-Day Free Trial Soft Paywall (App Store 3.1.2 Compliant)

    private var softPaywallStep: some View {
        let trialEligible = purchases.isTrialEligible
        let trialDays = purchases.trialDays ?? WeekyiiProduct.trialDays
        let yearlyProduct = purchases.products[.yearly]
        let selectedStoreProduct = purchases.products[selectedPlan]

        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    // Personalized headline
                    VStack(spacing: 8) {
                        if pickedTheme.requiresVIP {
                            Text(String(
                                format: String(localized: "onboarding.paywall.theme_title", defaultValue: "解锁「%@」与全部 VIP 权益"),
                                pickedTheme.displayName
                            ))
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)
                            .multilineTextAlignment(.center)
                        } else {
                            Text(String(localized: "onboarding.paywall.default_title", defaultValue: "解锁完整 Weekyii VIP"))
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(textPrimary)
                                .multilineTextAlignment(.center)
                        }

                        Text(
                            trialEligible
                                ? String(format: String(localized: "onboarding.paywall.trial_sub", defaultValue: "先免费体验 %lld 天，到期前随时可取消"), Int64(trialDays))
                                : String(localized: "onboarding.paywall.regular_sub", defaultValue: "全套高定动态主题、灵动专注模式与 iCloud 同步")
                        )
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(textSecondary)
                        .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 6)

                    // Peace-of-Mind Trial Timeline (only shown when genuinely trial-eligible)
                    if trialEligible {
                        VStack(alignment: .leading, spacing: 12) {
                            trialTimelineRow(
                                icon: "lock.open.fill",
                                title: String(localized: "onboarding.timeline.today.title", defaultValue: "今天"),
                                detail: String(localized: "onboarding.timeline.today.detail", defaultValue: "0 元立即解锁全部主题、灵动模式与 iCloud 同步"),
                                isHighlighted: true
                            )
                            trialTimelineRow(
                                icon: "bell.badge.fill",
                                title: String(format: String(localized: "onboarding.timeline.remind.title", defaultValue: "第 %lld 天前"), Int64(max(trialDays - 2, 1))),
                                detail: String(localized: "onboarding.timeline.remind.detail", defaultValue: "不满意可随时在系统设置中一键取消，不产生费用"),
                                isHighlighted: false
                            )
                            trialTimelineRow(
                                icon: "crown.fill",
                                title: String(format: String(localized: "onboarding.timeline.after.title", defaultValue: "%lld 天后"), Int64(trialDays)),
                                detail: yearlyProduct.map {
                                    String(format: String(localized: "onboarding.timeline.after.price", defaultValue: "按 %@/年 自动续费，陪伴你的每一周"), $0.displayPrice)
                                } ?? String(localized: "onboarding.timeline.after.fallback", defaultValue: "自动续费年度会员，随时可管理"),
                                isHighlighted: false
                            )
                        }
                        .padding(16)
                        .background(bgSecondary.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(accentColor.opacity(0.18), lineWidth: 0.75)
                        )
                        .padding(.horizontal, 20)
                    } else {
                        // Concise VIP highlights for non-trial-eligible accounts
                        VStack(alignment: .leading, spacing: 10) {
                            trialTimelineRow(
                                icon: "paintpalette.fill",
                                title: String(localized: "vip.benefit.themes.title", defaultValue: "全套高定动态主题"),
                                detail: String(localized: "vip.benefit.themes.detail", defaultValue: "星盘、魔戒、纸墨、猫等专属视觉与插画"),
                                isHighlighted: true
                            )
                            trialTimelineRow(
                                icon: "sparkles",
                                title: String(localized: "vip.benefit.flexible.title", defaultValue: "灵动执行模式"),
                                detail: String(localized: "vip.benefit.flexible.detail", defaultValue: "解冻队列、灵活插队与专注倒计时提醒"),
                                isHighlighted: false
                            )
                            trialTimelineRow(
                                icon: "icloud.fill",
                                title: String(localized: "vip.benefit.sync.title", defaultValue: "iCloud 多端同步"),
                                detail: String(localized: "vip.benefit.sync.detail", defaultValue: "私有云同步，换机数据不丢失"),
                                isHighlighted: false
                            )
                        }
                        .padding(16)
                        .background(bgSecondary.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 20)
                    }

                    // Plan Picker (focused 3 options: Yearly featured + Monthly + Lifetime)
                    if purchases.products.isEmpty {
                        VStack(spacing: 10) {
                            if purchases.isLoadingProducts {
                                ProgressView()
                                Text(String(localized: "vip.plans.loading", defaultValue: "正在获取价格…"))
                                    .font(.footnote)
                                    .foregroundStyle(textSecondary)
                            } else {
                                Text(String(localized: "vip.error.products_unavailable", defaultValue: "暂时无法连接 App Store，请稍后再试。"))
                                    .font(.footnote)
                                    .foregroundStyle(textSecondary)
                                    .multilineTextAlignment(.center)
                                Button(String(localized: "vip.plans.retry", defaultValue: "重新获取价格")) {
                                    Task { await purchases.loadProducts() }
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(accentColor)
                            }
                        }
                        .padding(.vertical, 16)
                    } else {
                        VStack(spacing: 10) {
                            if let yearly = yearlyProduct {
                                onboardingPlanRow(
                                    item: .yearly,
                                    product: yearly,
                                    badge: trialEligible
                                        ? String(format: String(localized: "onboarding.plan.trial_badge", defaultValue: "%lld 天免费试用"), Int64(trialDays))
                                        : String(localized: "onboarding.plan.recommended", defaultValue: "推荐")
                                )
                            }
                            HStack(spacing: 10) {
                                if let monthly = purchases.products[.monthly] {
                                    onboardingCompactPlan(.monthly, product: monthly)
                                }
                                if let lifetime = purchases.products[.lifetime] {
                                    onboardingCompactPlan(.lifetime, product: lifetime)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)

            // Pinned bottom purchase bar (App Store 3.1.2 compliant)
            VStack(spacing: 10) {
                if let product = selectedStoreProduct {
                    let isYearlyTrial = (selectedPlan == .yearly && trialEligible)
                    primaryButton(
                        title: isPurchasing
                            ? String(localized: "onboarding.purchasing", defaultValue: "正在连接 App Store…")
                            : (isYearlyTrial
                                ? String(format: String(localized: "onboarding.paywall.cta_trial", defaultValue: "免费开启 %lld 天体验"), Int64(trialDays))
                                : String(format: String(localized: "onboarding.paywall.cta_buy", defaultValue: "立即开通 · %@"), product.displayPrice)),
                        identifier: "onboardingPurchaseButton"
                    ) {
                        Task { await performPurchase(selectedPlan) }
                    }
                    .disabled(isPurchasing)
                } else {
                    primaryButton(
                        title: String(localized: "onboarding.paywall.continue_free", defaultValue: "先免费开始使用"),
                        identifier: "onboardingContinueFreeButton"
                    ) {
                        finishOnboarding()
                    }
                }

                // Compliance disclosure + Restore + Legal links
                VStack(spacing: 6) {
                    if let product = selectedStoreProduct {
                        Text(renewalDisclosure(for: selectedPlan, product: product, trialEligible: trialEligible, trialDays: trialDays))
                            .font(.system(size: 10.5))
                            .foregroundStyle(textTertiary)
                            .multilineTextAlignment(.center)
                    }

                    HStack(spacing: 14) {
                        Button(String(localized: "vip.restore", defaultValue: "恢复购买")) {
                            Task {
                                await purchases.restorePurchases()
                                if purchases.hasVIP {
                                    finishOnboarding()
                                } else if let msg = purchases.lastErrorMessage {
                                    alertMessage = msg
                                }
                            }
                        }
                        if let privacy = VIPLegalLinks.privacyPolicy {
                            Link(String(localized: "vip.legal.privacy", defaultValue: "隐私政策"), destination: privacy)
                        }
                        if let terms = VIPLegalLinks.termsOfUse {
                            Link(String(localized: "vip.legal.terms", defaultValue: "使用条款"), destination: terms)
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(textSecondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 16)
            .background(bgPrimary.opacity(0.95))
        }
    }

    private func trialTimelineRow(icon: String, title: String, detail: String, isHighlighted: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isHighlighted ? .white : accentColor)
                .frame(width: 28, height: 28)
                .background(isHighlighted ? accentColor : accentColor.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func onboardingPlanRow(item: WeekyiiProduct, product: Product, badge: String) -> some View {
        let isSelected = selectedPlan == item
        return Button {
            withAnimation(.snappy(duration: 0.2)) { selectedPlan = item }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? accentColor : textTertiary)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(String(localized: "vip.plan.yearly", defaultValue: "年度 VIP"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)
                        Text(badge)
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(accentColor, in: Capsule())
                    }
                    Text(product.displayPrice + String(localized: "vip.per_year", defaultValue: " / 年"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(textSecondary)
                }

                Spacer()

                Text(product.displayPrice)
                    .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(textPrimary)
            }
            .padding(14)
            .background(
                isSelected ? accentColor.opacity(0.10) : bgSecondary,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? accentColor : textPrimary.opacity(0.1), lineWidth: isSelected ? 1.8 : 0.75)
            )
        }
        .buttonStyle(.plain)
    }

    private func onboardingCompactPlan(_ item: WeekyiiProduct, product: Product) -> some View {
        let isSelected = selectedPlan == item
        let label = item == .lifetime
            ? String(localized: "vip.plan.lifetime", defaultValue: "永久买断")
            : String(localized: "vip.plan.monthly", defaultValue: "月度 VIP")

        return Button {
            withAnimation(.snappy(duration: 0.2)) { selectedPlan = item }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(label)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(textSecondary)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15))
                        .foregroundStyle(isSelected ? accentColor : textTertiary)
                }
                Text(product.displayPrice)
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(textPrimary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? accentColor.opacity(0.10) : bgSecondary,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? accentColor : textPrimary.opacity(0.1), lineWidth: isSelected ? 1.6 : 0.75)
            )
        }
        .buttonStyle(.plain)
    }

    private func renewalDisclosure(for item: WeekyiiProduct, product: Product, trialEligible: Bool, trialDays: Int) -> String {
        if item == .lifetime {
            return String(format: String(localized: "onboarding.legal.lifetime", defaultValue: "一次性买断 %@，无自动续费。"), product.displayPrice)
        }
        if item == .yearly && trialEligible {
            return String(
                format: String(localized: "onboarding.legal.yearly_trial", defaultValue: "免费试用 %1$lld 天，到期后将按 %2$@/年 自动续费，可随时在 Apple ID 设置中取消。"),
                Int64(trialDays),
                product.displayPrice
            )
        }
        let unit = item == .yearly
            ? String(localized: "vip.unit.year", defaultValue: "年")
            : String(localized: "vip.unit.month", defaultValue: "月")
        return String(
            format: String(localized: "onboarding.legal.recurring", defaultValue: "按 %1$@/%2$@ 自动续费，可随时在 Apple ID 设置中取消。"),
            product.displayPrice,
            unit
        )
    }

    // MARK: - Helpers & Actions

    private func primaryButton(title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(accentColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: accentColor.opacity(0.28), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func advance(to step: Step) {
        withAnimation(.snappy(duration: 0.28)) {
            currentStep = step
        }
    }

    private func proceedFromFirstTask() {
        isTaskFieldFocused = false
        saveFirstTaskIfNeeded()
        if OnboardingEligibilityResolver.shouldShowSoftPaywall(hasVIP: purchases.hasVIP) {
            advance(to: .softPaywall)
        } else {
            finishOnboarding()
        }
    }

    private func saveFirstTaskIfNeeded() {
        let trimmed = firstTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let vm = TodayViewModel(
            modelContext: modelContext,
            timeProvider: TimeProvider(),
            notificationService: NotificationService.shared,
            appState: appState,
            userSettings: userSettings
        )
        vm.refresh()
        try? vm.addTask(title: trimmed, type: userSettings.defaultTaskType, taskTypeIdRaw: userSettings.defaultTaskTypeIdRaw)
        appState.bumpDataRevision()
    }

    private func performPurchase(_ item: WeekyiiProduct) async {
        isPurchasing = true
        let outcome = await purchases.purchase(item)
        isPurchasing = false
        switch outcome {
        case .purchased:
            finishOnboarding()
        case .pending:
            alertMessage = String(localized: "vip.purchase.pending", defaultValue: "购买正在等待系统确认，完成后将自动解锁。")
        case .cancelled:
            break
        case .failed(let message):
            alertMessage = message
        }
    }

    private func finishOnboarding() {
        let resolvedTheme = OnboardingEligibilityResolver.resolvedThemeAfterDismiss(
            pickedTheme: pickedTheme,
            hasVIP: purchases.hasVIP,
            fallbackTheme: .amber
        )
        userSettings.selectedTheme = resolvedTheme
        userSettings.hasCompletedOnboarding = true
        onComplete()
    }
}
