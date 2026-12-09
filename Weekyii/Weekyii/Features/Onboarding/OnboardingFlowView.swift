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

/// Holds a completely isolated in-memory SwiftData container, ephemeral UserDefaults,
/// AppState, and UserSettings so the user experiences the 100% REAL `TodayView`
/// (adding tasks, editing, MindStamp ritual, starting, focusing, completing, or
/// expiring) with ZERO mutation to real user data, real AppState, or iCloud.
@MainActor
private final class OnboardingSandboxEnvironment: ObservableObject {
    private static let ephemeralSuiteName = "com.fluentdesign.Weekyii.onboardingSandbox"

    let container: ModelContainer
    let appState: AppState
    let userSettings: UserSettings
    private let ephemeralDefaults: UserDefaults

    init(mirroringTheme realTheme: WeekTheme, appearanceModeRaw: String) {
        let defaults = UserDefaults(suiteName: Self.ephemeralSuiteName) ?? .standard
        defaults.removePersistentDomain(forName: Self.ephemeralSuiteName)
        self.ephemeralDefaults = defaults

        let sandboxSettings = UserSettings(defaults: defaults, restoresBrowseModes: false)
        sandboxSettings.selectedThemeRaw = realTheme.rawValue
        sandboxSettings.appearanceModeRaw = appearanceModeRaw
        sandboxSettings.hasCompletedOnboarding = true
        self.userSettings = sandboxSettings

        let sandboxAppState = AppState(defaults: defaults)
        self.appState = sandboxAppState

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

        // Fetch today and seed 1 friendly starter draft task + 1 real MindStamp (呆胶布)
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
              today.status == .execute else { return }

        let unfinishedCount = today.tasks.filter { $0.zone == .focus || $0.zone == .frozen }.count
        for task in today.tasks where task.zone == .focus || task.zone == .frozen {
            context.delete(task)
        }
        today.expiredCount += unfinishedCount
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

// MARK: - Onboarding Flow View (Real TodayView in In-Memory Sandbox)

struct OnboardingFlowView: View {
    let onComplete: () -> Void

    @EnvironmentObject private var realUserSettings: UserSettings
    @Environment(PurchaseService.self) private var purchases

    @State private var sandbox: OnboardingSandboxEnvironment?
    @State private var sandboxInstanceID = UUID()

    var body: some View {
        Group {
            if let sandbox {
                SandboxTodayHostView(
                    sandbox: sandbox,
                    onReplay: {
                        sandbox.cleanup()
                        self.sandbox = OnboardingSandboxEnvironment(
                            mirroringTheme: realUserSettings.selectedTheme,
                            appearanceModeRaw: realUserSettings.appearanceModeRaw
                        )
                        sandboxInstanceID = UUID()
                    },
                    onExit: {
                        sandbox.cleanup()
                        realUserSettings.hasCompletedOnboarding = true
                        onComplete()
                    }
                )
                .id(sandboxInstanceID)
                .modelContainer(sandbox.container)
                .environmentObject(sandbox.appState)
                .environmentObject(sandbox.userSettings)
                .environment(\.taskTypePresentationCatalog, TaskTypePresentationCatalog(definitions: []))
                .environment(purchases)
            } else {
                Color.backgroundPrimary.ignoresSafeArea()
            }
        }
        .onAppear {
            if sandbox == nil {
                sandbox = OnboardingSandboxEnvironment(
                    mirroringTheme: realUserSettings.selectedTheme,
                    appearanceModeRaw: realUserSettings.appearanceModeRaw
                )
            }
        }
    }
}

// MARK: - Host View Running Inside the Isolated Sandbox ModelContainer

private struct SandboxTodayHostView: View {
    @ObservedObject var sandbox: OnboardingSandboxEnvironment
    let onReplay: () -> Void
    let onExit: () -> Void

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @Environment(PurchaseService.self) private var purchases

    @State private var todayStatus: DayStatus = .draft
    @State private var showingVIPSheet = false

    var body: some View {
        TodayView(animationsActive: true)
            .safeAreaInset(edge: .top, spacing: 0) {
                sandboxOverlayBar
            }
            .onAppear {
                refreshSandboxStatus()
            }
            .onChange(of: appState.dataRevision) { _, _ in
                refreshSandboxStatus()
            }
            .onChange(of: appState.stateTransitionRevision) { _, _ in
                refreshSandboxStatus()
            }
            .sheet(isPresented: $showingVIPSheet) {
                NavigationStack {
                    VIPServiceView(highlightedFeature: .themes, showsCloseButton: true)
                }
                .environment(purchases)
            }
    }

    private var sandboxOverlayBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.weekyiiPrimary)
                    Text(String(localized: "sandbox.banner.title", defaultValue: "体验沙箱 · 不影响真实数据"))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.weekyiiPrimary.opacity(0.12), in: Capsule())

                Spacer(minLength: 4)

                if todayStatus == .execute {
                    Button {
                        sandbox.simulateKillTimeExpiry()
                        refreshSandboxStatus()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text(String(localized: "sandbox.action.simulate_expire", defaultValue: "体验遗忘"))
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(Color.taskDDL)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.taskDDL.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    onExit()
                } label: {
                    Text(String(localized: "sandbox.exit", defaultValue: "退出体验"))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboardingSkipButton")
            }

            // Live contextual guide reacting to the REAL TodayView state
            HStack(spacing: 8) {
                Text(liveCoachText)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                if todayStatus == .completed || todayStatus == .expired {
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

                    Button {
                        onExit()
                    } label: {
                        Text(String(localized: "sandbox.action.enter_real", defaultValue: "开启真实第一天"))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color.weekyiiPrimary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("sandboxEnterRealAppButton")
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

    private var liveCoachText: String {
        switch todayStatus {
        case .empty, .draft:
            return String(localized: "sandbox.real.hint.draft", defaultValue: "在下方真实界面试试：点「+」添任务、拖截止时间，再点「准备开始」体验呆胶布启动仪式。")
        case .execute:
            return String(localized: "sandbox.real.hint.execute", defaultValue: "队列已锁定！点专注区「完成专注」逐项推进，或点右上「体验遗忘」感受截止清零。")
        case .completed:
            return String(localized: "sandbox.real.hint.completed", defaultValue: "这就是完整的一天！真实数据零污染。")
        case .expired:
            return String(localized: "sandbox.real.hint.expired", defaultValue: "到点未完项已清零仅留计数，明天轻装重启。")
        }
    }

    private func refreshSandboxStatus() {
        let todayId = TimeProvider().today.dayId
        let descriptor = FetchDescriptor<DayModel>(predicate: #Predicate { $0.dayId == todayId })
        if let day = try? modelContext.fetch(descriptor).first {
            todayStatus = day.status
        }
    }
}
