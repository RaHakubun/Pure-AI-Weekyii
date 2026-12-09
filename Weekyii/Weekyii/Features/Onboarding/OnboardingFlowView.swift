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

// MARK: - Pure In-Memory Sandbox Models (Zero SwiftData / iCloud Pollution)

private enum SandboxDayPhase: Equatable {
    case draft
    case executing
    case completed
    case expired
}

private struct SandboxTask: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var note: String
    var isCompleted: Bool = false
}

// MARK: - Interactive Day Sandbox Onboarding

/// A 100% in-memory, zero-pollution interactive simulation of a complete Weekyii day:
/// Draft (add task) -> Start + MindStamp (呆胶布) ritual -> Focus/Frozen execution ->
/// Day Closure (All Completed OR Kill-Time Forgotten) -> Enter real Today pristine.
struct OnboardingFlowView: View {
    let onComplete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeSkin) private var skin
    @EnvironmentObject private var userSettings: UserSettings
    @Environment(PurchaseService.self) private var purchases

    // Pure in-memory sandbox state (never touches SwiftData or AppState)
    @State private var phase: SandboxDayPhase = .draft
    @State private var draftTasks: [SandboxTask] = [
        SandboxTask(title: String(localized: "sandbox.seed.task1", defaultValue: "泡一杯热茶，理清今天思路"), note: String(localized: "sandbox.seed.task1.note", defaultValue: "10 分钟轻启动"))
    ]
    @State private var focusTask: SandboxTask?
    @State private var frozenTasks: [SandboxTask] = []
    @State private var completedTasks: [SandboxTask] = []
    @State private var expiredCount: Int = 0

    // Interactive composer & MindStamp (呆胶布) state
    @State private var newTaskText: String = ""
    @State private var hasAddedCustomTask = false
    @State private var showingStartRitual = false
    @State private var mindStampText: String = String(localized: "sandbox.mindstamp.default", defaultValue: "一次只做一件事，不必着急。")
    @State private var activeMindStamp: String?
    @State private var showingVIPSheet = false
    @FocusState private var isAddFieldFocused: Bool

    private var activeTheme: WeekTheme { userSettings.selectedTheme }
    private var palette: WeekThemePalette {
        activeTheme.palette(for: .system, systemIsDark: colorScheme == .dark)
    }

    private var accentColor: Color { Color(hex: palette.primary) }
    private var bgPrimary: Color { Color(hex: palette.backgroundPrimary) }
    private var bgSecondary: Color { Color(hex: palette.backgroundSecondary) }
    private var textPrimary: Color { Color(hex: palette.textPrimary) }
    private var textSecondary: Color { Color(hex: palette.textSecondary) }
    private var textTertiary: Color { Color(hex: palette.textTertiary) }

    var body: some View {
        ZStack {
            bgPrimary.ignoresSafeArea()
            ThemeSceneBackdropCanvas(
                backdrop: activeTheme.skin.sceneBackdrop,
                variant: .horologyVault
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                sandboxBanner
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        simulatedTodayHeader
                        stepGuidanceStrip

                        switch phase {
                        case .draft:
                            draftSandboxSection
                        case .executing:
                            executingSandboxSection
                        case .completed:
                            completedClosureSection
                        case .expired:
                            expiredClosureSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 120)
                }
                .scrollIndicators(.hidden)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomActionDock
        }
        .sheet(isPresented: $showingStartRitual) {
            mindStampStartSheet
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingVIPSheet) {
            NavigationStack {
                VIPServiceView(highlightedFeature: .themes, showsCloseButton: true)
            }
            .environment(purchases)
        }
        .task {
            if purchases.products.isEmpty {
                await purchases.loadProducts()
            }
            await purchases.refreshAccess()
        }
    }

    // MARK: - Top Sandbox Banner

    private var sandboxBanner: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(accentColor)
                Text(String(localized: "sandbox.banner.title", defaultValue: "体验沙箱 · 不影响真实数据"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(textPrimary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(accentColor.opacity(0.12), in: Capsule())

            Spacer()

            Button {
                finishSandbox()
            } label: {
                Text(String(localized: "sandbox.exit", defaultValue: "退出体验"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("onboardingSkipButton")
        }
    }

    // MARK: - Simulated Today Header (Real Weekyii Look)

    private var simulatedTodayHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(String(localized: "sandbox.day.subtitle", defaultValue: "模拟的一天"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(textTertiary)
                HStack(spacing: 8) {
                    Text(String(localized: "sandbox.day.title", defaultValue: "今天"))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(textPrimary)
                    phaseStatusPill
                }
            }

            Spacer()

            // Compact cutoff time badge
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(localized: "sandbox.cutoff.label", defaultValue: "截止时间"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(textTertiary)
                Text("22:00")
                    .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(phase == .expired ? Color.taskDDL : textPrimary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(bgSecondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(textPrimary.opacity(0.08), lineWidth: 0.75)
            )
        }
    }

    private var phaseStatusPill: some View {
        let (label, color): (String, Color) = {
            switch phase {
            case .draft: return (String(localized: "sandbox.status.draft", defaultValue: "草稿"), accentColor)
            case .executing: return (String(localized: "sandbox.status.executing", defaultValue: "专注中"), Color.accentOrange)
            case .completed: return (String(localized: "sandbox.status.completed", defaultValue: "已完成"), Color.accentGreen)
            case .expired: return (String(localized: "sandbox.status.expired", defaultValue: "已截止"), Color.taskDDL)
            }
        }()

        return Text(label)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(color.opacity(0.14), in: Capsule())
    }

    // MARK: - Live Step Progress Guide

    private var stepGuidanceStrip: some View {
        let currentHint: (step: String, text: String) = {
            switch phase {
            case .draft:
                if !hasAddedCustomTask {
                    return ("1/4", String(localized: "sandbox.hint.step1", defaultValue: "先往草稿里添加 1 条你想模拟的任务，或直接点推荐芯片。"))
                } else {
                    return ("2/4", String(localized: "sandbox.hint.step2", defaultValue: "清单就绪！点击底部「准备开始」，贴上呆胶布立下今日之誓。"))
                }
            case .executing:
                return ("3/4", String(localized: "sandbox.hint.step3", defaultValue: "队列已锁定！一次只做专注区这一件事，完成后下一项自动解锁；也可模拟「到点遗忘」。"))
            case .completed:
                return ("4/4", String(localized: "sandbox.hint.step4.done", defaultValue: "这就是全天完成的闭环！真实数据毫发无损，随时开启你的真实第一天。"))
            case .expired:
                return ("4/4", String(localized: "sandbox.hint.step4.expired", defaultValue: "到点未完的任务已被清零遗忘，只留计数、不把焦虑带进明天。"))
            }
        }()

        return HStack(alignment: .top, spacing: 10) {
            Text(currentHint.step)
                .font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(accentColor, in: Capsule())

            Text(currentHint.text)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accentColor.opacity(0.24), lineWidth: 0.75)
        )
    }

    // MARK: - Phase 1: Draft Sandbox

    private var draftSandboxSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Quick Add Composer
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    TextField(
                        String(localized: "sandbox.add.placeholder", defaultValue: "添加一条模拟任务…"),
                        text: $newTaskText
                    )
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(textPrimary)
                    .focused($isAddFieldFocused)
                    .submitLabel(.done)
                    .onSubmit { addCustomTask() }

                    Button {
                        addCustomTask()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(newTaskText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? textTertiary.opacity(0.5) : accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(newTaskText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(bgSecondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(accentColor.opacity(isAddFieldFocused ? 0.55 : 0.16), lineWidth: 1)
                )

                // One-tap quick add chips
                if !hasAddedCustomTask {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([
                                String(localized: "sandbox.chip.1", defaultValue: "专注阅读 20 分钟"),
                                String(localized: "sandbox.chip.2", defaultValue: "整理今日核心笔记"),
                                String(localized: "sandbox.chip.3", defaultValue: "晚间散步 15 分钟")
                            ], id: \.self) { chip in
                                Button {
                                    appendSandboxTask(title: chip)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "plus")
                                            .font(.system(size: 10, weight: .bold))
                                        Text(chip)
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    }
                                    .foregroundStyle(accentColor)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(accentColor.opacity(0.11), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            // Draft List Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(String(localized: "sandbox.draft.header", defaultValue: "今日草稿"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(textPrimary)
                    Spacer()
                    Text("\(draftTasks.count) 项")
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(textTertiary)
                }

                ForEach(Array(draftTasks.enumerated()), id: \.element.id) { idx, task in
                    HStack(spacing: 10) {
                        Text(String(format: "T%02d", idx + 1))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(task.title)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(textPrimary)
                            if !task.note.isEmpty {
                                Text(task.note)
                                    .font(.caption)
                                    .foregroundStyle(textTertiary)
                            }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    if idx + 1 < draftTasks.count {
                        Divider().overlay(textPrimary.opacity(0.07))
                    }
                }
            }
            .padding(16)
            .background(bgSecondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(textPrimary.opacity(0.08), lineWidth: 0.75)
            )
        }
    }

    // MARK: - Phase 2: Executing (Focus + Frozen + Complete + MindStamp)

    private var executingSandboxSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Active MindStamp (呆胶布) strip
            if let stamp = activeMindStamp, !stamp.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "bandage.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accentColor)
                    Text(stamp)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(bgSecondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(accentColor.opacity(0.2), lineWidth: 0.75)
                )
            }

            // Focus Zone (Hero Card)
            if let focus = focusTask {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label(String(localized: "sandbox.zone.focus", defaultValue: "专注区 · 唯一焦点"), systemImage: "scope")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                        Spacer()
                        Text("\(completedTasks.count + 1)/\(completedTasks.count + 1 + frozenTasks.count)")
                            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.82))
                    }

                    Text(focus.title)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button {
                            completeCurrentFocus()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 15, weight: .bold))
                                Text(String(localized: "sandbox.action.done_focus", defaultValue: "完成专注"))
                                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(accentColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.white, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("sandboxCompleteFocusButton")

                        Button {
                            simulateKillTimeExpired()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 12, weight: .bold))
                                Text(String(localized: "sandbox.action.simulate_expire", defaultValue: "体验遗忘"))
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
                .background(
                    LinearGradient(
                        colors: [accentColor, accentColor.opacity(0.82)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )
                .shadow(color: accentColor.opacity(0.28), radius: 14, x: 0, y: 6)
            }

            // Frozen Zone
            if !frozenTasks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label(String(localized: "sandbox.zone.frozen", defaultValue: "冻结区（按序等待解锁）"), systemImage: "snowflake")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(textSecondary)

                    ForEach(frozenTasks) { task in
                        HStack(spacing: 10) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(textTertiary)
                            Text(task.title)
                                .font(.system(size: 14.5, weight: .medium, design: .rounded))
                                .foregroundStyle(textSecondary)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(bgSecondary.opacity(0.75), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                }
            }

            // Complete Zone
            if !completedTasks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label(String(localized: "sandbox.zone.complete", defaultValue: "已完成"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.accentGreen)

                    ForEach(completedTasks) { task in
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(Color.accentGreen)
                            Text(task.title)
                                .font(.system(size: 14, weight: .medium, design: .rounded))
                                .foregroundStyle(textTertiary)
                                .strikethrough()
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(bgSecondary.opacity(0.65), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                }
            }
        }
    }

    // MARK: - Phase 3A: Completed Closure

    private var completedClosureSection: some View {
        VStack(spacing: 16) {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Color.accentGreen)

                Text(String(localized: "sandbox.closed.done.title", defaultValue: "模拟日 · 全部兑现"))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)

                Text(String(
                    format: String(localized: "sandbox.closed.done.detail", defaultValue: "你完成了全部 %lld 项模拟任务。真实使用中，这一天会完整沉淀进「过去」。"),
                    Int64(completedTasks.count)
                ))
                .font(.system(size: 13.5))
                .foregroundStyle(textSecondary)
                .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(bgSecondary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.accentGreen.opacity(0.28), lineWidth: 1)
            )

            // Let user also peek at the alternative path or replay
            HStack(spacing: 10) {
                Button {
                    resetSandbox()
                } label: {
                    Label(String(localized: "sandbox.replay", defaultValue: "再玩一次"), systemImage: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(bgSecondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                if !purchases.hasVIP {
                    Button {
                        showingVIPSheet = true
                    } label: {
                        Label(String(localized: "sandbox.explore_vip", defaultValue: "看看 VIP 主题"), systemImage: "crown.fill")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(accentColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Phase 3B: Expired / Forgotten Closure

    private var expiredClosureSection: some View {
        VStack(spacing: 16) {
            VStack(spacing: 10) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.taskDDL)

                Text(String(localized: "sandbox.closed.expired.title", defaultValue: "模拟日 · 到点遗忘"))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(textPrimary)

                Text(String(
                    format: String(localized: "sandbox.closed.expired.detail", defaultValue: "已完成 %1$lld 项，未完成的 %2$lld 项已被遗忘（仅留计数，不再保留详情），明天轻装重启。"),
                    Int64(completedTasks.count),
                    Int64(expiredCount)
                ))
                .font(.system(size: 13.5))
                .foregroundStyle(textSecondary)
                .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(bgSecondary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.taskDDL.opacity(0.28), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Button {
                    resetSandbox()
                } label: {
                    Label(String(localized: "sandbox.replay", defaultValue: "再玩一次"), systemImage: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(bgSecondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                if !purchases.hasVIP {
                    Button {
                        showingVIPSheet = true
                    } label: {
                        Label(String(localized: "sandbox.explore_vip", defaultValue: "看看 VIP 主题"), systemImage: "crown.fill")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(accentColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - MindStamp (呆胶布) Start Ritual Sheet

    private var mindStampStartSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "bandage.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .frame(width: 40, height: 40)
                    .background(accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "sandbox.ritual.title", defaultValue: "立下今日之誓 · 贴上呆胶布"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(textPrimary)
                    Text(String(localized: "sandbox.ritual.subtitle", defaultValue: "启动后队列将锁定，用一句话提醒今天的自己"))
                        .font(.caption)
                        .foregroundStyle(textSecondary)
                }
            }

            TextField(
                String(localized: "sandbox.ritual.placeholder", defaultValue: "写一句给今天的呆胶布…"),
                text: $mindStampText,
                axis: .vertical
            )
            .font(.system(size: 15, weight: .medium, design: .rounded))
            .lineLimit(2...3)
            .padding(14)
            .background(bgSecondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(accentColor.opacity(0.25), lineWidth: 1)
            )

            Spacer(minLength: 8)

            Button {
                startSimulatedDay()
            } label: {
                Text(String(localized: "sandbox.ritual.confirm", defaultValue: "立下今日之誓，开始专注"))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(accentColor, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sandboxConfirmStartButton")
        }
        .padding(20)
        .background(bgPrimary.ignoresSafeArea())
    }

    // MARK: - Bottom Action Dock

    @ViewBuilder
    private var bottomActionDock: some View {
        VStack(spacing: 0) {
            switch phase {
            case .draft:
                Button {
                    isAddFieldFocused = false
                    showingStartRitual = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text(String(localized: "sandbox.action.prepare_start", defaultValue: "准备开始（体验启动仪式）"))
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(accentColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: accentColor.opacity(0.28), radius: 10, x: 0, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(draftTasks.isEmpty)
                .accessibilityIdentifier("sandboxPrepareStartButton")

            case .executing:
                EmptyView()

            case .completed, .expired:
                Button {
                    finishSandbox()
                } label: {
                    Text(String(localized: "sandbox.action.enter_real", defaultValue: "开启我的真实第一天"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(accentColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: accentColor.opacity(0.28), radius: 10, x: 0, y: 4)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sandboxEnterRealAppButton")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 16)
        .background(phase == .executing ? Color.clear : bgPrimary.opacity(0.95))
    }

    // MARK: - Sandbox Actions (100% In-Memory)

    private func addCustomTask() {
        let trimmed = newTaskText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        appendSandboxTask(title: trimmed)
        newTaskText = ""
        isAddFieldFocused = false
    }

    private func appendSandboxTask(title: String) {
        withAnimation(.snappy(duration: 0.24)) {
            draftTasks.append(SandboxTask(title: title, note: ""))
            hasAddedCustomTask = true
        }
    }

    private func startSimulatedDay() {
        showingStartRitual = false
        let stamp = mindStampText.trimmingCharacters(in: .whitespacesAndNewlines)
        withAnimation(.snappy(duration: 0.3)) {
            activeMindStamp = stamp.isEmpty ? nil : stamp
            focusTask = draftTasks.first
            frozenTasks = Array(draftTasks.dropFirst())
            completedTasks = []
            expiredCount = 0
            phase = .executing
        }
    }

    private func completeCurrentFocus() {
        guard var current = focusTask else { return }
        current.isCompleted = true
        withAnimation(.snappy(duration: 0.28)) {
            completedTasks.append(current)
            if let next = frozenTasks.first {
                focusTask = next
                frozenTasks.removeFirst()
            } else {
                focusTask = nil
                phase = .completed
            }
        }
    }

    private func simulateKillTimeExpired() {
        let remaining = (focusTask == nil ? 0 : 1) + frozenTasks.count
        withAnimation(.snappy(duration: 0.28)) {
            expiredCount = remaining
            focusTask = nil
            frozenTasks = []
            phase = .expired
        }
    }

    private func resetSandbox() {
        withAnimation(.snappy(duration: 0.28)) {
            draftTasks = [
                SandboxTask(title: String(localized: "sandbox.seed.task1", defaultValue: "泡一杯热茶，理清今天思路"), note: String(localized: "sandbox.seed.task1.note", defaultValue: "10 分钟轻启动"))
            ]
            focusTask = nil
            frozenTasks = []
            completedTasks = []
            expiredCount = 0
            hasAddedCustomTask = false
            activeMindStamp = nil
            phase = .draft
        }
    }

    private func finishSandbox() {
        userSettings.hasCompletedOnboarding = true
        onComplete()
    }
}
