import SwiftUI
import SwiftData
import StoreKit
import Combine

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

// MARK: - Isolated In-Memory Sandbox Environment

/// Runs the 100% REAL `TodayView` inside an ephemeral in-memory SwiftData container
/// + ephemeral UserDefaults/AppState/UserSettings so the user experiences Weekyii's
/// real UI, real MindStamp ritual, and real Focus/Expiry loop with ZERO mutation to
/// their actual database, `daysStartedCount`, or iCloud sync.
@MainActor
private final class OnboardingSandboxEnvironment: ObservableObject {
    private static let ephemeralSuiteName = "com.fluentdesign.Weekyii.onboardingSandbox"
    /// Retains ephemeral `UserSettings` / `AppState` instances across sandbox dismissal
    /// to avoid the iOS 26 / Swift 6 `swift_task_deinitOnExecutorMainActorBackDeploy`
    /// `SIGABRT` crash when deallocating `@MainActor` `ObservableObject` instances.
    private static var retainedEphemeralHolders: [AnyObject] = []

    let container: ModelContainer
    let appState: AppState
    let userSettings: UserSettings
    private let ephemeralDefaults: UserDefaults

    init(
        theme: WeekTheme,
        appearanceModeRaw: String,
        killTimeHour: Int,
        killTimeMinute: Int,
        executionMode: ExecutionMode = .strict
    ) {
        let defaults = UserDefaults(suiteName: Self.ephemeralSuiteName) ?? .standard
        defaults.removePersistentDomain(forName: Self.ephemeralSuiteName)
        self.ephemeralDefaults = defaults

        let sandboxSettings = UserSettings(defaults: defaults, restoresBrowseModes: false)
        sandboxSettings.selectedThemeRaw = theme.rawValue
        sandboxSettings.appearanceModeRaw = appearanceModeRaw
        sandboxSettings.defaultKillTimeHour = killTimeHour
        sandboxSettings.defaultKillTimeMinute = killTimeMinute
        sandboxSettings.defaultExecutionModeRaw = executionMode.rawValue
        // Allow experiencing the picked VIP theme & Flexible Mode inside the temporary sandbox
        sandboxSettings.premiumThemeUnlocked = true
        sandboxSettings.vipAccessResolved = true
        sandboxSettings.hasCompletedOnboarding = true
        self.userSettings = sandboxSettings

        let sandboxAppState = AppState(defaults: defaults)
        self.appState = sandboxAppState
        Self.retainedEphemeralHolders.append(sandboxSettings)
        Self.retainedEphemeralHolders.append(sandboxAppState)

        let memContainer = (try? WeekyiiPersistence.makeModelContainer(inMemory: true))
            ?? (try! ModelContainer(for: WeekyiiPersistence.currentSchema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]))
        self.container = memContainer

        seedInitialSandboxDay()
    }

    func seedInitialSandboxDay() {
        let context = container.mainContext
        let timeProvider = TimeProvider()
        let sm = StateMachine(
            modelContainer: container,
            timeProvider: timeProvider,
            notificationService: NotificationService.shared,
            appState: appState,
            userSettings: userSettings
        )
        _ = sm.reconcile(now: Date(), force: true)

        let todayId = timeProvider.today.dayId
        let descriptor = FetchDescriptor<DayModel>(predicate: #Predicate { $0.dayId == todayId })
        if let today = try? context.fetch(descriptor).first {
            if today.tasks.isEmpty {
                let mutation = TaskMutationService(modelContext: context)
                let starter = TaskDraftPayload(
                    title: String(localized: "sandbox.seed.task1", defaultValue: "泡一杯热茶，理清今天思路"),
                    description: String(localized: "sandbox.seed.task1.note", defaultValue: "10 分钟轻启动"),
                    type: .regular,
                    taskTypeIdRaw: TaskType.regular.rawValue,
                    steps: [],
                    attachments: []
                )
                _ = try? mutation.createTask(in: today, payload: starter, zone: .draft)
            }
        }

        let stampDescriptor = FetchDescriptor<MindStampItem>()
        if ((try? context.fetchCount(stampDescriptor)) ?? 0) == 0 {
            let stamp = MindStampItem(
                text: String(localized: "sandbox.mindstamp.default", defaultValue: "一次只做一件事，不必着急。")
            )
            context.insert(stamp)
        }

        try? context.save()
        appState.bumpDataRevision()
    }

    func simulateKillTimeExpiry() {
        let context = container.mainContext
        let todayId = TimeProvider().today.dayId
        let descriptor = FetchDescriptor<DayModel>(predicate: #Predicate { $0.dayId == todayId })
        guard let today = try? context.fetch(descriptor).first,
              today.status == .execute || today.status == .completed else { return }

        let unfinishedCount = today.tasks.filter { $0.zone == .focus || $0.zone == .frozen }.count
        for task in today.tasks where task.zone == .focus || task.zone == .frozen {
            context.delete(task)
        }
        today.expiredCount += max(unfinishedCount, 1)
        today.status = .expired
        today.closedAt = Date()
        try? context.save()
        appState.bumpStateTransitionRevision()
        appState.bumpDataRevision()
    }

    func cleanup() {
        ephemeralDefaults.removePersistentDomain(forName: Self.ephemeralSuiteName)
    }
}

// MARK: - Complete 5-Step Guided Onboarding Flow

struct OnboardingFlowView: View {
    enum Stage: Int, CaseIterable {
        case welcome = 0
        case questionnaire = 1
        case themeWorld = 2
        case liveSandbox = 3
        case finale = 4
    }

    enum PainPoint: String, CaseIterable, Identifiable {
        case endlessList
        case scatteredFocus
        case bedtimeGuilt

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .endlessList: return "tray.full.fill"
            case .scatteredFocus: return "bolt.slash.fill"
            case .bedtimeGuilt: return "moon.zzz.fill"
            }
        }

        var title: String {
            switch self {
            case .endlessList: return String(localized: "onboarding.qa.pain.1.title", defaultValue: "清单越积越多，越看越焦虑")
            case .scatteredFocus: return String(localized: "onboarding.qa.pain.2.title", defaultValue: "总在多件事之间来回切换，一件没做完")
            case .bedtimeGuilt: return String(localized: "onboarding.qa.pain.3.title", defaultValue: "每天都有未完成项，睡前充满愧疚")
            }
        }

        var response: String {
            switch self {
            case .endlessList: return String(localized: "onboarding.qa.pain.1.reply", defaultValue: "Weekyii 只让你面对今天承诺的几件事，其余留给未来。")
            case .scatteredFocus: return String(localized: "onboarding.qa.pain.2.reply", defaultValue: "启动后专注区只留唯一焦点，做完再解锁下一项。")
            case .bedtimeGuilt: return String(localized: "onboarding.qa.pain.3.reply", defaultValue: "到达截止时间自动清零遗忘，让每一天都能体面收尾。")
            }
        }
    }

    struct CutoffPreset: Identifiable, Equatable {
        let hour: Int
        let minute: Int
        let label: String
        let caption: String
        var id: String { "\(hour):\(minute)" }
        var formatted: String { String(format: "%02d:%02d", hour, minute) }
    }

    let onComplete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var realUserSettings: UserSettings
    @Environment(PurchaseService.self) private var purchases

    @State private var stage: Stage = .welcome
    @State private var selectedPainPoint: PainPoint = .endlessList
    @State private var selectedCutoff: CutoffPreset = CutoffPreset(hour: 22, minute: 30, label: "22:30", caption: "标准节奏")
    @State private var preferredExecutionMode: ExecutionMode = .strict
    @State private var pickedTheme: WeekTheme = .astrolabe
    @State private var sandbox: OnboardingSandboxEnvironment?
    @State private var sandboxInstanceID = UUID()

    // Stage 5 soft paywall state
    @State private var selectedPlan: WeekyiiProduct = .yearly
    @State private var isPurchasing = false
    @State private var alertMessage: String?

    private let cutoffPresets: [CutoffPreset] = [
        CutoffPreset(hour: 21, minute: 0, label: "21:00", caption: String(localized: "onboarding.cutoff.early", defaultValue: "早睡松弛")),
        CutoffPreset(hour: 22, minute: 30, label: "22:30", caption: String(localized: "onboarding.cutoff.standard", defaultValue: "标准节奏")),
        CutoffPreset(hour: 23, minute: 45, label: "23:45", caption: String(localized: "onboarding.cutoff.late", defaultValue: "夜猫收尾"))
    ]

    private let curatedThemes: [WeekTheme] = [.astrolabe, .quenya, .paper, .cat, .amber, .ocean]

    private var activePreviewTheme: WeekTheme {
        stage == .welcome || stage == .questionnaire ? .amber : pickedTheme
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
        Group {
            if stage == .liveSandbox, let sandbox {
                SandboxTodayHostView(
                    sandbox: sandbox,
                    pickedTheme: pickedTheme,
                    onReplay: {
                        sandbox.cleanup()
                        self.sandbox = makeSandbox()
                        sandboxInstanceID = UUID()
                    },
                    onContinueToFinale: {
                        sandbox.cleanup()
                        self.sandbox = nil
                        WeekThemeRuntime.sync(theme: realUserSettings.selectedTheme, appearanceMode: realUserSettings.appearanceMode)
                        if OnboardingEligibilityResolver.shouldShowSoftPaywall(hasVIP: purchases.hasVIP) {
                            advance(to: .finale)
                        } else {
                            finishOnboarding()
                        }
                    },
                    onSkipAll: {
                        sandbox.cleanup()
                        self.sandbox = nil
                        finishOnboarding()
                    }
                )
                .id(sandboxInstanceID)
                .modelContainer(sandbox.container)
                .environmentObject(sandbox.appState)
                .environmentObject(sandbox.userSettings)
                .environment(\.taskTypePresentationCatalog, TaskTypePresentationCatalog(definitions: []))
                .environment(\.themeSkin, pickedTheme.skin)
                .environment(purchases)
                .transition(.opacity)
            } else {
                guidedChromeContainer
            }
        }
        .task {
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

    private var guidedChromeContainer: some View {
        ZStack {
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
                    switch stage {
                    case .welcome:
                        welcomeStage
                    case .questionnaire:
                        questionnaireStage
                    case .themeWorld:
                        themeWorldStage
                    case .liveSandbox:
                        EmptyView()
                    case .finale:
                        finaleSoftPaywallStage
                    }
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            if stage != .welcome {
                Button {
                    withAnimation(.snappy(duration: 0.28)) {
                        if stage == .finale {
                            enterLiveSandbox()
                        } else if let prev = Stage(rawValue: stage.rawValue - 1) {
                            stage = prev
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

            HStack(spacing: 6) {
                let totalDots = OnboardingEligibilityResolver.shouldShowSoftPaywall(hasVIP: purchases.hasVIP) ? 5 : 4
                ForEach(0..<totalDots, id: \.self) { idx in
                    Capsule()
                        .fill(idx == stage.rawValue ? accentColor : textPrimary.opacity(0.16))
                        .frame(width: idx == stage.rawValue ? 20 : 6, height: 6)
                }
            }
            .animation(.snappy(duration: 0.24), value: stage)

            Spacer()

            if stage == .finale {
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

    // MARK: - Stage 1: Welcome & Philosophy

    private var welcomeStage: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 14)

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

            Spacer(minLength: 22)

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

            Spacer(minLength: 22)

            primaryButton(
                title: String(localized: "onboarding.step1.cta", defaultValue: "开始定制我的 Weekyii"),
                identifier: "onboardingContinueStep1"
            ) {
                advance(to: .questionnaire)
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
                    .font(.system(size: 13.5))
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

    // MARK: - Stage 2: Interactive Q&A (Pain Point + Real Cutoff Time Setup)

    private var questionnaireStage: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(localized: "onboarding.qa.title", defaultValue: "先了解你的节奏"))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)
                        Text(String(localized: "onboarding.qa.subtitle", defaultValue: "用待办工具时，你最想解决哪个问题？"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(textSecondary)
                    }

                    // Question 1: Pain point cards
                    VStack(spacing: 10) {
                        ForEach(PainPoint.allCases) { item in
                            let isSelected = item == selectedPainPoint
                            Button {
                                withAnimation(.snappy(duration: 0.24)) {
                                    selectedPainPoint = item
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 10) {
                                        Image(systemName: item.icon)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(isSelected ? .white : accentColor)
                                            .frame(width: 32, height: 32)
                                            .background(isSelected ? accentColor : accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                                        Text(item.title)
                                            .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                            .foregroundStyle(textPrimary)
                                            .multilineTextAlignment(.leading)

                                        Spacer(minLength: 4)

                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 18))
                                            .foregroundStyle(isSelected ? accentColor : textTertiary.opacity(0.6))
                                    }

                                    if isSelected {
                                        Text(item.response)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(accentColor)
                                            .padding(.leading, 42)
                                            .transition(.opacity)
                                    }
                                }
                                .padding(13)
                                .background(
                                    isSelected ? accentColor.opacity(0.08) : bgSecondary.opacity(0.9),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(isSelected ? accentColor : textPrimary.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Question 2: Default Kill Time
                    VStack(alignment: .leading, spacing: 10) {
                        Text(String(localized: "onboarding.qa.cutoff.title", defaultValue: "每天几点「到点清零」，结束今天？"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)

                        HStack(spacing: 10) {
                            ForEach(cutoffPresets) { preset in
                                let isSelected = preset == selectedCutoff
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        selectedCutoff = preset
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        Text(preset.label)
                                            .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(isSelected ? .white : textPrimary)
                                        Text(preset.caption)
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundStyle(isSelected ? .white.opacity(0.88) : textSecondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        isSelected ? accentColor : bgSecondary,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(isSelected ? Color.clear : textPrimary.opacity(0.08), lineWidth: 0.75)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Question 3: Preferred Execution Mode
                    VStack(alignment: .leading, spacing: 10) {
                        Text(String(localized: "onboarding.qa.mode.title", defaultValue: "开启今天后，你偏好哪种专注方式？"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)

                        HStack(spacing: 10) {
                            executionModeCard(
                                mode: .strict,
                                icon: "lock.fill",
                                title: String(localized: "onboarding.qa.mode.strict.title", defaultValue: "严格锁定"),
                                detail: String(localized: "onboarding.qa.mode.strict.detail", defaultValue: "按序推进，心无旁骛"),
                                showsVIPBadge: false
                            )
                            executionModeCard(
                                mode: .flexible,
                                icon: "sparkles",
                                title: String(localized: "onboarding.qa.mode.flexible.title", defaultValue: "灵动微调"),
                                detail: String(localized: "onboarding.qa.mode.flexible.detail", defaultValue: "可插队调整与倒计时"),
                                showsVIPBadge: true
                            )
                        }
                    }

                    // Personalized Rhythm Summary Strip
                    HStack(spacing: 10) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accentColor)
                        Text(String(
                            format: String(localized: "onboarding.qa.summary", defaultValue: "已为你配置：每日 %1$@ 截止 · %2$@"),
                            selectedCutoff.formatted,
                            preferredExecutionMode == .strict
                                ? String(localized: "onboarding.qa.mode.strict.title", defaultValue: "严格锁定")
                                : String(localized: "onboarding.qa.mode.flexible.title", defaultValue: "灵动微调")
                        ))
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(textSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(accentColor.opacity(0.18), lineWidth: 0.75)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)

            primaryButton(
                title: String(localized: "onboarding.continue", defaultValue: "继续"),
                identifier: "onboardingContinueStep2"
            ) {
                // Save real preferred cutoff time
                realUserSettings.defaultKillTimeHour = selectedCutoff.hour
                realUserSettings.defaultKillTimeMinute = selectedCutoff.minute
                advance(to: .themeWorld)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Stage 3: Choose Visual Theme World

    private var themeWorldStage: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(String(localized: "onboarding.step2.title", defaultValue: "挑一个你喜欢的视觉世界"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)
                Text(String(localized: "onboarding.step2.sandbox_sub", defaultValue: "下一步将直接用你选的主题，带你进入 30 秒真实界面沙箱体验"))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(textSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.top, 10)

            Spacer(minLength: 14)

            VIPThemePreviewCard(theme: pickedTheme)
                .frame(width: 176, height: 280)
                .shadow(color: accentColor.opacity(0.22), radius: 20, x: 0, y: 10)
                .id(pickedTheme)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .animation(.snappy(duration: 0.25), value: pickedTheme)

            Spacer(minLength: 16)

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
                                    .overlay(Circle().strokeBorder(.white.opacity(0.75), lineWidth: 1.5))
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
                title: String(localized: "onboarding.step3.enter_sandbox", defaultValue: "进入 30 秒真实界面体验"),
                identifier: "onboardingEnterSandboxButton"
            ) {
                enterLiveSandbox()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Stage 5: Finale Soft Paywall (App Store 3.1.2 Compliant)

    private var finaleSoftPaywallStage: some View {
        let trialEligible = purchases.isTrialEligible
        let trialDays = purchases.trialDays ?? WeekyiiProduct.trialDays
        let yearlyProduct = purchases.products[.yearly]
        let selectedStoreProduct = purchases.products[selectedPlan]

        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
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

    // MARK: - Helpers & Actions

    private func executionModeCard(
        mode: ExecutionMode,
        icon: String,
        title: String,
        detail: String,
        showsVIPBadge: Bool
    ) -> some View {
        let isSelected = preferredExecutionMode == mode
        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                preferredExecutionMode = mode
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isSelected ? .white : accentColor)
                        .frame(width: 26, height: 26)
                        .background(isSelected ? accentColor : accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Spacer(minLength: 4)

                    if showsVIPBadge {
                        Text("VIP")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundStyle(accentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(accentColor.opacity(0.14), in: Capsule())
                    }
                }

                Text(title)
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)

                Text(detail)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(textSecondary)
                    .lineLimit(2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? accentColor.opacity(0.08) : bgSecondary,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? accentColor : textPrimary.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.75)
            )
        }
        .buttonStyle(.plain)
    }

    private func makeSandbox() -> OnboardingSandboxEnvironment {
        OnboardingSandboxEnvironment(
            theme: pickedTheme,
            appearanceModeRaw: realUserSettings.appearanceModeRaw,
            killTimeHour: selectedCutoff.hour,
            killTimeMinute: selectedCutoff.minute,
            executionMode: preferredExecutionMode
        )
    }

    private func enterLiveSandbox() {
        sandbox?.cleanup()
        sandbox = makeSandbox()
        sandboxInstanceID = UUID()
        WeekThemeRuntime.sync(theme: pickedTheme, appearanceMode: realUserSettings.appearanceMode)
        withAnimation(.snappy(duration: 0.28)) {
            stage = .liveSandbox
        }
    }

    private func advance(to next: Stage) {
        withAnimation(.snappy(duration: 0.28)) {
            stage = next
        }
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
        sandbox?.cleanup()
        sandbox = nil
        let resolvedTheme = OnboardingEligibilityResolver.resolvedThemeAfterDismiss(
            pickedTheme: pickedTheme,
            hasVIP: purchases.hasVIP,
            fallbackTheme: .amber
        )
        realUserSettings.selectedTheme = resolvedTheme
        WeekThemeRuntime.sync(theme: resolvedTheme, appearanceMode: realUserSettings.appearanceMode)
        realUserSettings.hasCompletedOnboarding = true
        onComplete()
    }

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
}

// MARK: - Stage 4: Real TodayView with Step-by-Step Interactive Checklist

private struct SandboxTodayHostView: View {
    @ObservedObject var sandbox: OnboardingSandboxEnvironment
    let pickedTheme: WeekTheme
    let onReplay: () -> Void
    let onContinueToFinale: () -> Void
    let onSkipAll: () -> Void

    @Query private var allDays: [DayModel]
    @EnvironmentObject private var appState: AppState

    private var todayDay: DayModel? {
        let todayId = TimeProvider().today.dayId
        return allDays.first(where: { $0.dayId == todayId })
    }

    private var todayStatus: DayStatus {
        todayDay?.status ?? .draft
    }

    private var taskCount: Int {
        todayDay?.tasks.count ?? 1
    }

    private var step1Done: Bool { taskCount >= 2 || todayStatus != .draft }
    private var step2Done: Bool { todayStatus == .execute || todayStatus == .completed || todayStatus == .expired }
    private var step3Done: Bool { todayStatus == .completed || todayStatus == .expired }

    var body: some View {
        TodayView(animationsActive: true)
            .safeAreaInset(edge: .top, spacing: 0) {
                stepByStepCoachBar
            }
    }

    private var stepByStepCoachBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.weekyiiPrimary)
                    Text(String(localized: "sandbox.banner.title", defaultValue: "新手体验"))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.weekyiiPrimary.opacity(0.12), in: Capsule())

                Spacer(minLength: 4)

                Button {
                    onSkipAll()
                } label: {
                    Text(String(localized: "sandbox.exit", defaultValue: "退出"))
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboardingSkipButton")
            }

            // 3-Step Live Progress Pills
            HStack(spacing: 6) {
                coachPill(number: 1, title: String(localized: "sandbox.pill.1", defaultValue: "添任务"), isDone: step1Done, isCurrent: !step1Done)
                coachPill(number: 2, title: String(localized: "sandbox.pill.2", defaultValue: "准备开始"), isDone: step2Done, isCurrent: step1Done && !step2Done)
                coachPill(number: 3, title: String(localized: "sandbox.pill.3", defaultValue: "完成/遗忘"), isDone: step3Done, isCurrent: step2Done && !step3Done)
            }

            // Current Single-Step Instruction + Contextual Action
            HStack(spacing: 10) {
                Text(currentStepPrompt)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                if todayStatus == .execute {
                    Button {
                        sandbox.simulateKillTimeExpiry()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 10.5, weight: .bold))
                            Text(String(localized: "sandbox.action.simulate_expire", defaultValue: "体验遗忘"))
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(Color.taskDDL)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.taskDDL.opacity(0.13), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else if step3Done {
                    if todayStatus == .completed {
                        Button {
                            sandbox.simulateKillTimeExpiry()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text(String(localized: "sandbox.action.simulate_expire", defaultValue: "体验遗忘"))
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(Color.taskDDL)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Color.taskDDL.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            onReplay()
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Color.textSecondary)
                                .frame(width: 28, height: 28)
                                .background(Color.textTertiary.opacity(0.14), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        onContinueToFinale()
                    } label: {
                        Text(String(localized: "sandbox.action.finish_step", defaultValue: "完成体验"))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.weekyiiPrimary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("sandboxFinishExperienceButton")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.backgroundSecondary.opacity(0.95), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.weekyiiPrimary.opacity(0.22), lineWidth: 0.75)
            )
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private func coachPill(number: Int, title: String, isDone: Bool, isCurrent: Bool) -> some View {
        HStack(spacing: 4) {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.accentGreen)
            } else {
                Text("\(number)")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(isCurrent ? .white : Color.textTertiary)
                    .frame(width: 15, height: 15)
                    .background(isCurrent ? Color.weekyiiPrimary : Color.textTertiary.opacity(0.18), in: Circle())
            }
            Text(title)
                .font(.system(size: 11.5, weight: isCurrent ? .bold : .medium, design: .rounded))
                .foregroundStyle(isDone ? Color.accentGreen : (isCurrent ? Color.textPrimary : Color.textTertiary))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(
            isDone ? Color.accentGreen.opacity(0.10) : (isCurrent ? Color.weekyiiPrimary.opacity(0.10) : Color.backgroundSecondary.opacity(0.6)),
            in: Capsule()
        )
    }

    private var currentStepPrompt: String {
        if !step1Done {
            return String(localized: "sandbox.step.prompt.1", defaultValue: "点下方草稿区的「+」，亲手添加一条任务。")
        }
        if !step2Done {
            return String(localized: "sandbox.step.prompt.2", defaultValue: "点底部「准备开始」，贴上呆胶布开启今天。")
        }
        if !step3Done {
            return String(localized: "sandbox.step.prompt.3", defaultValue: "点「完成专注」推进，也可试试右侧的到点遗忘。")
        }
        return todayStatus == .expired
            ? String(localized: "sandbox.step.prompt.done_expired", defaultValue: "到点未完的任务已自动遗忘，明天轻装重启。")
            : String(localized: "sandbox.step.prompt.done_completed", defaultValue: "很棒！你已体验完 Weekyii 的一天。")
    }
}
