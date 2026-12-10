import SwiftUI
import SwiftData
import Combine

private enum MainTab: Hashable {
    case past
    case today
    case pending
    case extensions
    case settings
}

private struct AccountResolutionPresentation: Identifiable, Equatable {
    let id = UUID()
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var userSettings: UserSettings
    @Environment(CloudSyncCoordinator.self) private var cloudSyncCoordinator
    @Environment(PurchaseService.self) private var purchaseService
    @Query(sort: \TaskTypeDefinition.sortOrder) private var taskTypeDefinitions: [TaskTypeDefinition]
    @State private var selectedTab: MainTab = .today
    @State private var accountResolutionPresentation: AccountResolutionPresentation?
    /// The first-enable decision used to live only on the Settings screen; a
    /// relaunch left sync silently waiting with no hint on the main screen.
    @State private var showingInitialSyncDecision = false
    @State private var paywallFeature: VIPFeature?
    @State private var dismissedSyncBannerKey: String?
    @State private var tryOnTick = Date()
    @State private var showingOnboarding = false
    @State private var hasEvaluatedOnboarding = false

    private let tryOnTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var visualIdentity: String {
        "\(userSettings.selectedTheme.rawValue)-\(userSettings.appearanceModeRaw)"
    }

    /// A single switch that silences every app-driven animation: the system setting
    /// and Weekyii's own “减少动效” both funnel into one value.
    private var reduceMotion: Bool {
        systemReduceMotion || userSettings.reduceMotionEnabled
    }

    var body: some View {
        // 真机 1 MB 主线程栈防护：ContentView 同时承载 5 个 Tab + 多个弹窗/全屏引导，
        // Release（-O WMO）下深层 opaque 返回类型在首启 demangle 时易打穿主线程栈；
        // 将 TabView 与各重型弹窗目的地在 @inline(never) 独立函数中擦除为 AnyView。
        erasedRootTabView()
        .environment(\.weekyiiReduceMotion, reduceMotion)
        .id(appState.structureRevision)
        .environment(
            \.taskTypePresentationCatalog,
            TaskTypePresentationCatalog(definitions: taskTypeDefinitions)
        )
        .tint(.weekyiiPrimary)
        .safeAreaInset(edge: .top, spacing: 0) {
            erasedTopBanners()
        }
        .onReceive(tryOnTimer) { now in
            guard userSettings.themeTryOnExpiresAt != nil else { return }
            tryOnTick = now
            userSettings.expireThemeTryOnIfNeeded(now: now)
        }
        .confirmationDialog(
            initialSyncDecisionTitle,
            isPresented: $showingInitialSyncDecision,
            titleVisibility: .visible
        ) {
            switch cloudSyncCoordinator.status {
            case .initialEnableDecisionRequired(.remoteEmpty):
                Button(String(localized: "settings.icloud.decision.upload_local")) { resolveInitialSync(.uploadLocal) }
                Button(String(localized: "settings.icloud.decision.cancel"), role: .cancel) { resolveInitialSync(.cancel) }
            case .initialEnableDecisionRequired(.remoteNonempty):
                Button(String(localized: "settings.icloud.decision.use_local")) { resolveInitialSync(.useLocal) }
                Button(String(localized: "settings.icloud.decision.use_cloud"), role: .destructive) { resolveInitialSync(.useCloud) }
                Button(String(localized: "settings.icloud.decision.merge")) { resolveInitialSync(.merge) }
                Button(String(localized: "settings.icloud.decision.cancel"), role: .cancel) { resolveInitialSync(.cancel) }
            case .initialEnableDecisionRequired(.remoteHasNewerData):
                // No source-of-truth button: see CloudSyncInitialEnableDecision.
                Button(String(localized: "settings.icloud.decision.cancel"), role: .cancel) { resolveInitialSync(.cancel) }
            default:
                Button(String(localized: "action.cancel"), role: .cancel) { }
            }
        } message: {
            Text(initialSyncDecisionMessage)
        }
        .sheet(item: $paywallFeature) { feature in
            erasedVIPPaywall(for: feature)
        }
        .sheet(item: $accountResolutionPresentation, onDismiss: {
            cloudSyncCoordinator.deferAccountResolutionPresentation()
        }) { _ in
            erasedAccountResolutionSheet()
        }
        .onChange(of: cloudSyncCoordinator.status) { _, status in
            if case .accountDecisionRequired = status, !showingOnboarding {
                presentAccountResolution()
            }
        }
        .onChange(of: cloudSyncCoordinator.accountResolutionPresentationRequest) { _, _ in
            if !showingOnboarding {
                presentAccountResolution()
            }
        }
        .task {
            evaluateOnboardingIfNeeded()
            if isAccountResolutionRequired && !showingOnboarding {
                presentAccountResolution()
            }
        }
        .fullScreenCover(isPresented: $showingOnboarding, onDismiss: {
            if isAccountResolutionRequired {
                presentAccountResolution()
            }
        }) {
            erasedOnboardingFlow()
        }
        .alert(String(localized: "alert.title"), isPresented: Binding(
            get: { appState.runtimeErrorMessage != nil },
            set: { newValue in
                if !newValue { appState.runtimeErrorMessage = nil }
            }
        )) {
            Button(String(localized: "action.ok"), role: .cancel) { }
        } message: {
            Text(appState.runtimeErrorMessage ?? "")
        }
        .onOpenURL { url in
            guard LiveActivityAction.parse(url: url) != nil else { return }
            selectedTab = .today
            LiveActivityActionRouter.handle(
                url: url,
                modelContext: modelContext,
                appState: appState,
                userSettings: userSettings
            )
        }
    }

    @inline(never)
    private func erasedRootTabView() -> AnyView {
        AnyView(
            TabView(selection: $selectedTab) {
                PastView()
                    .id(visualIdentity)
                    .tabItem {
                        tabLabel(String(localized: "tab.past"), systemImage: "clock.arrow.circlepath")
                    }
                    .tag(MainTab.past)

                TodayView(animationsActive: selectedTab == .today && scenePhase == .active && !reduceMotion)
                    .id(visualIdentity)
                    .tabItem {
                        tabLabel(String(localized: "tab.today"), systemImage: "sun.max")
                    }
                    .tag(MainTab.today)

                PendingView()
                    .id(visualIdentity)
                    .tabItem {
                        tabLabel(String(localized: "tab.pending"), systemImage: "calendar")
                    }
                    .tag(MainTab.pending)

                ExtensionsHubView(animationsActive: selectedTab == .extensions && scenePhase == .active && !reduceMotion)
                    .id(visualIdentity)
                    .tabItem {
                        tabLabel(String(localized: "tab.extensions"), systemImage: "circle.grid.2x2")
                    }
                    .tag(MainTab.extensions)

                SettingsView()
                    .tabItem {
                        tabLabel(String(localized: "tab.settings"), systemImage: "gearshape")
                    }
                    .tag(MainTab.settings)
            }
        )
    }

    @inline(never)
    private func erasedTopBanners() -> AnyView {
        AnyView(
            VStack(spacing: 0) {
                themeTryOnBanner
                cloudSyncStatusBanner
            }
        )
    }

    @inline(never)
    private func erasedVIPPaywall(for feature: VIPFeature) -> AnyView {
        AnyView(
            NavigationStack {
                VIPServiceView(highlightedFeature: feature, showsCloseButton: true)
            }
            .environment(purchaseService)
        )
    }

    @inline(never)
    private func erasedAccountResolutionSheet() -> AnyView {
        AnyView(CloudAccountResolutionSheet(coordinator: cloudSyncCoordinator))
    }

    @inline(never)
    private func erasedOnboardingFlow() -> AnyView {
        AnyView(
            OnboardingFlowView {
                showingOnboarding = false
            }
            .environmentObject(appState)
            .environmentObject(userSettings)
            .environment(purchaseService)
        )
    }

    @ViewBuilder
    private var themeTryOnBanner: some View {
        if let tryOnTheme = userSettings.activeThemeTryOn(now: tryOnTick) {
            let remaining = userSettings.themeTryOnRemainingSeconds(now: tryOnTick)
            let mins = remaining / 60
            let secs = remaining % 60
            let countdown = String(format: "%d:%02d", mins, secs)

            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.weekyiiPrimary)

                Text(String(
                    format: String(localized: "vip.tryon.banner", defaultValue: "正在试穿「%1$@」· %2$@"),
                    tryOnTheme.displayName,
                    countdown
                ))
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    paywallFeature = .themes
                } label: {
                    Text(
                        purchaseService.isTrialEligible
                            ? String(localized: "vip.tryon.keep_trial", defaultValue: "14 天免费保留")
                            : String(localized: "vip.tryon.keep_unlock", defaultValue: "解锁主题")
                    )
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.weekyiiPrimary, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    userSettings.endThemeTryOn()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(Color.textTertiary.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
            .overlay(alignment: .bottom) {
                Divider().overlay(Color.weekyiiPrimary.opacity(0.18))
            }
        }
    }

    private func evaluateOnboardingIfNeeded() {
        guard !hasEvaluatedOnboarding else { return }
        hasEvaluatedOnboarding = true

        let arguments = ProcessInfo.processInfo.arguments
        let isRunningUITests = arguments.contains("-uiTesting")
        let forceOnboarding = arguments.contains(OnboardingEligibilityResolver.forceLaunchArgument)

        var taskDescriptor = FetchDescriptor<TaskItem>()
        taskDescriptor.fetchLimit = 1
        var projectDescriptor = FetchDescriptor<ProjectModel>()
        projectDescriptor.fetchLimit = 1
        var habitDescriptor = FetchDescriptor<HabitModel>()
        habitDescriptor.fetchLimit = 1

        let hasExistingTasks = ((try? modelContext.fetchCount(taskDescriptor)) ?? 0) > 0
        let hasExistingProjects = ((try? modelContext.fetchCount(projectDescriptor)) ?? 0) > 0
        let hasExistingHabits = ((try? modelContext.fetchCount(habitDescriptor)) ?? 0) > 0

        let input = OnboardingEligibilityInput(
            hasCompletedOnboarding: userSettings.hasCompletedOnboarding,
            hasExistingTasks: hasExistingTasks,
            hasExistingProjects: hasExistingProjects,
            hasExistingHabits: hasExistingHabits,
            daysStartedCount: appState.daysStartedCount,
            isRunningUITests: isRunningUITests,
            forceOnboardingForUITests: forceOnboarding
        )

        if OnboardingEligibilityResolver.shouldPresentOnboarding(input) {
            showingOnboarding = true
        } else if !userSettings.hasCompletedOnboarding && !isRunningUITests {
            // Silently mark existing upgraded users as onboarded so they are never interrupted.
            userSettings.hasCompletedOnboarding = true
        }
    }

    private func tabLabel(_ title: String, systemImage: String) -> some View {
        Label {
            Text(title)
        } icon: {
            if userSettings.selectedTheme.skin.drawsMiddleEarthGlyphs, let glyph = LotrGlyph(systemName: systemImage) {
                LotrTabIcon.image(glyph, fallbackSystemName: systemImage)
            } else if userSettings.selectedTheme.skin.glyphs == .cat, let glyph = CatGlyph(tabSystemName: systemImage) {
                CatTabIcon.image(glyph, fallbackSystemName: systemImage)
            } else if userSettings.selectedTheme.skin.glyphs == .astrolabe, let glyph = AstrolabeGlyph(tabSystemName: systemImage) {
                AstrolabeTabIcon.image(glyph, fallbackSystemName: systemImage)
            } else if userSettings.selectedTheme.skin.glyphs == .celadon, let glyph = CeladonGlyph(tabSystemName: systemImage) {
                CeladonTabIcon.image(glyph, fallbackSystemName: systemImage)
            } else {
                Image(systemName: systemImage)
                    .symbolVariant(.none)
            }
        }
    }

    private var isAccountResolutionRequired: Bool {
        cloudSyncCoordinator.diagnosticsSnapshot.accountResolutionRequired
    }

    @ViewBuilder
    private var cloudSyncStatusBanner: some View {
        let diagnostics = cloudSyncCoordinator.diagnosticsSnapshot
        if let kind = CloudSyncDiagnosticsSnapshot.bannerKind(
            for: diagnostics.status,
            requested: diagnostics.requested,
            requiresAccountResolution: diagnostics.accountResolutionRequired
        ) {
            let bannerKey = "\(kind)-\(diagnostics.account)"
            let isTransient = kind == .offline || kind == .paused || (kind == .accountUnavailable && diagnostics.account != .noAccount)
            if dismissedSyncBannerKey != bannerKey {
                HStack(spacing: 8) {
                    if kind == .syncing {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: bannerSymbol(for: kind))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                    }

                    Text(bannerMessage(for: kind, failure: diagnostics.lastFailure))
                        .font(.footnote.weight(.medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if kind == .accountDecision {
                        Button(String(localized: "settings.icloud.banner.account.open")) {
                            presentAccountResolution()
                        }
                        .font(.footnote.weight(.bold))
                        .accessibilityIdentifier("cloud.sync.banner.review")
                    } else if kind == .initialDecision {
                        Button(String(localized: "settings.icloud.banner.initial_decision.open", defaultValue: "选择")) {
                            showingInitialSyncDecision = true
                        }
                        .font(.footnote.weight(.bold))
                        .accessibilityIdentifier("cloud.sync.banner.initialDecision")
                    } else if kind == .locked {
                        Button(String(localized: "settings.icloud.banner.renew", defaultValue: "续订")) {
                            paywallFeature = .cloudSync
                        }
                        .font(.footnote.weight(.bold))
                        .accessibilityIdentifier("cloud.sync.banner.renew")
                    } else if diagnostics.manualSyncAllowed {
                        Button {
                            Task { await cloudSyncCoordinator.syncNow() }
                        } label: {
                            Text(String(localized: "settings.icloud.sync_now"))
                                .font(.footnote.weight(.bold))
                        }
                        .accessibilityIdentifier("cloud.sync.banner.syncNow")
                    }

                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            dismissedSyncBannerKey = bannerKey
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Color.textTertiary.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "action.close", defaultValue: "关闭"))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.textTertiary.opacity(0.16), lineWidth: 0.75)
                )
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: bannerKey) {
                    guard isTransient else { return }
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    withAnimation(.snappy(duration: 0.25)) {
                        dismissedSyncBannerKey = bannerKey
                    }
                }
                .accessibilityIdentifier("cloud.sync.statusBanner")
            }
        }
    }

    private func bannerMessage(for kind: CloudSyncBannerKind, failure: CloudSyncFailurePresentation?) -> String {
        switch kind {
        case .accountDecision: String(localized: "settings.icloud.banner.account_decision")
        case .quotaExceeded: String(localized: "settings.icloud.banner.quota")
        case .paused: failure?.localizedDescription ?? CloudSyncFailurePresentation(reason: .other).localizedDescription
        case .offline: String(localized: "settings.icloud.banner.offline")
        case .accountUnavailable: accountUnavailableBannerMessage
        case .locked: String(localized: "settings.icloud.banner.locked")
        case .syncing: String(localized: "settings.icloud.banner.syncing")
        case .initialDecision:
            // A decision withheld because iCloud holds records this build cannot
            // read must say so; the generic "waiting for you to choose" text would
            // point at a choice that is deliberately not offered.
            cloudSyncCoordinator.status == .initialEnableDecisionRequired(.remoteHasNewerData)
                ? String(localized: "settings.icloud.decision.newer_data_title", defaultValue: "需要先更新 Weekyii")
                : String(localized: "settings.icloud.banner.initial_decision", defaultValue: "iCloud 同步已开启，等待你选择以哪份数据为准。")
        }
    }

    /// "Not signed in" and "iCloud is momentarily unreachable" both surface as
    /// `.accountUnavailable`, but only the first is something the user can fix.
    /// The generic copy sent people to check an account that was fine.
    private var accountUnavailableBannerMessage: String {
        switch cloudSyncCoordinator.diagnosticsSnapshot.account {
        case .noAccount:
            String(localized: "settings.icloud.banner.account_signed_out", defaultValue: "未登录 iCloud，同步已暂停。")
        case .temporarilyUnavailable, .unableToCheck:
            String(localized: "settings.icloud.banner.account_temporarily_unavailable", defaultValue: "暂时连不上 iCloud，稍后会自动重试。")
        case .unchecked, .available, .restricted:
            String(localized: "settings.icloud.banner.account_unavailable")
        }
    }

    private func bannerSymbol(for kind: CloudSyncBannerKind) -> String {
        switch kind {
        case .accountDecision: "person.crop.circle.badge.exclamationmark"
        case .quotaExceeded, .paused: "exclamationmark.icloud"
        case .offline: "wifi.slash"
        case .accountUnavailable, .locked: "icloud.slash"
        case .syncing: "arrow.triangle.2.circlepath.icloud"
        case .initialDecision: "questionmark.circle"
        }
    }

    private var initialSyncDecisionTitle: String {
        switch cloudSyncCoordinator.status {
        case .initialEnableDecisionRequired(.remoteEmpty): String(localized: "settings.icloud.decision.empty_title")
        case .initialEnableDecisionRequired(.remoteNonempty): String(localized: "settings.icloud.decision.nonempty_title")
        case .initialEnableDecisionRequired(.remoteHasNewerData): String(localized: "settings.icloud.decision.newer_data_title", defaultValue: "需要先更新 Weekyii")
        default: String(localized: "settings.icloud.decision.title")
        }
    }

    private var initialSyncDecisionMessage: String {
        switch cloudSyncCoordinator.status {
        case .initialEnableDecisionRequired(.remoteEmpty): String(localized: "settings.icloud.decision.empty_message")
        case .initialEnableDecisionRequired(.remoteNonempty): String(localized: "settings.icloud.decision.nonempty_message")
        case .initialEnableDecisionRequired(.remoteHasNewerData):
            String(
                localized: "settings.icloud.decision.newer_data_message",
                defaultValue: "iCloud 中有本版本无法读取的数据，可能由更新版本的 Weekyii 写入。为避免删除这些数据，暂时不能选择以哪份数据为准。请升级 Weekyii 后再开启同步。"
            )
        default: ""
        }
    }

    private func resolveInitialSync(_ choice: CloudSyncInitialEnableChoice) {
        showingInitialSyncDecision = false
        Task { await cloudSyncCoordinator.resolveInitialEnable(choice) }
    }

    private func presentAccountResolution() {
        guard isAccountResolutionRequired else { return }
        if accountResolutionPresentation == nil {
            accountResolutionPresentation = AccountResolutionPresentation()
        }
    }
}

private struct CloudAccountResolutionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: CloudSyncCoordinator
    @State private var isResolving = false
    @State private var confirmingUseLocal = false

    private var context: CloudAccountResolutionContext? { coordinator.accountResolutionContext }

    /// "Use this device's data" deletes the new account's Weekyii zone before
    /// uploading. When that zone holds data it is as destructive as "use iCloud".
    private var useLocalDeletesCloudData: Bool {
        (context?.targetCloudEntityCount ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("cloud.accountSwitch.message")
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)

                    contextSummary

                    if context?.targetCloudIsEmpty == true {
                        Label(
                            String(localized: "cloud.accountSwitch.emptyCloudWarning"),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("cloud.accountSwitch.emptyCloudWarning")
                    }

                    if case .failed(let failure) = context?.progress {
                        Text(LocalizedStringKey(failure.localizationKey))
                            .font(.subheadline)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("cloud.accountSwitch.failure")
                    }

                    if coordinator.accountResolutionJournalUnavailable {
                        Text("cloud.accountSwitch.error.journalUnavailable")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("cloud.accountSwitch.journalFailure")
                    }

                    resolutionActions
                }
                .padding(24)
            }
            .navigationTitle("cloud.accountSwitch.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("cloud.accountSwitch.later") {
                        coordinator.deferAccountResolutionPresentation()
                        dismiss()
                    }
                    .accessibilityIdentifier("cloud.accountSwitch.later")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            await coordinator.prepareAccountResolutionContext()
        }
    }

    @ViewBuilder
    private var contextSummary: some View {
        if let context {
            VStack(alignment: .leading, spacing: 8) {
                Text(String.localizedStringWithFormat(
                    String(localized: "cloud.accountSwitch.localCount"),
                    context.localEntityCount
                ))
                if let cloudCount = context.targetCloudEntityCount {
                    Text(String.localizedStringWithFormat(
                        String(localized: "cloud.accountSwitch.cloudCount"),
                        cloudCount
                    ))
                } else if context.progress == .inspecting {
                    Label("cloud.accountSwitch.inspecting", systemImage: "icloud")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if case .resolving = context.progress {
                    Label("cloud.accountSwitch.resolving", systemImage: "arrow.triangle.2.circlepath.icloud")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("cloud.accountSwitch.summary")
        } else {
            ProgressView("cloud.accountSwitch.inspecting")
                .accessibilityIdentifier("cloud.accountSwitch.progress")
        }
    }

    private var resolutionActions: some View {
        VStack(spacing: 10) {
            Button(role: useLocalDeletesCloudData ? .destructive : nil) {
                if useLocalDeletesCloudData {
                    confirmingUseLocal = true
                } else {
                    resolve(.useLocal)
                }
            } label: {
                Label("cloud.accountSwitch.useLocal", systemImage: "iphone")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isResolving || !canResolveTarget)
            .accessibilityIdentifier("cloud.accountSwitch.useLocal")
            .confirmationDialog(
                String(localized: "cloud.accountSwitch.useLocal.confirm.title", defaultValue: "用本机数据覆盖这个 iCloud 账户？"),
                isPresented: $confirmingUseLocal,
                titleVisibility: .visible
            ) {
                Button(String(localized: "cloud.accountSwitch.useLocal.confirm.action", defaultValue: "删除 iCloud 中的数据并上传本机"), role: .destructive) {
                    resolve(.useLocal)
                }
                Button(String(localized: "action.cancel"), role: .cancel) { }
            } message: {
                Text(String(
                    format: String(localized: "cloud.accountSwitch.useLocal.confirm.message", defaultValue: "这个 iCloud 账户里现有 %lld 项 Weekyii 数据，将被删除并替换为本机数据。此操作无法撤销。"),
                    locale: Locale.current,
                    Int64(context?.targetCloudEntityCount ?? 0)
                ))
            }

            Button {
                resolve(.useCloud)
            } label: {
                Label("cloud.accountSwitch.useCloud", systemImage: "icloud")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isResolving || !canResolveTarget)
            .accessibilityIdentifier("cloud.accountSwitch.useCloud")

            Button {
                resolve(.merge)
            } label: {
                Label("cloud.accountSwitch.merge", systemImage: "arrow.triangle.merge")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isResolving || !canResolveTarget)
            .accessibilityIdentifier("cloud.accountSwitch.merge")

            Button(role: .destructive) {
                resolve(.disable)
            } label: {
                Label("cloud.accountSwitch.disable", systemImage: "icloud.slash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isResolving)
            .accessibilityIdentifier("cloud.accountSwitch.disable")
        }
    }

    private var canResolveTarget: Bool {
        context?.targetAccountAvailable == true
            && !coordinator.accountResolutionJournalUnavailable
            && !isResolutionBlockedByNewerData
    }

    /// Every choice on this sheet would delete the target zone or apply the part
    /// of it this build can read. When the zone holds records it cannot read,
    /// none of them is safe, so the buttons are disabled rather than left
    /// looking available while the coordinator silently refuses the tap.
    private var isResolutionBlockedByNewerData: Bool {
        guard case .failed(.cloudHasNewerData)? = context?.progress else { return false }
        return true
    }

    private func resolve(_ choice: CloudAccountResolutionChoice) {
        isResolving = true
        Task {
            await coordinator.resolveAccountSwitch(choice)
            if case .accountDecisionRequired = coordinator.status {
                if coordinator.accountResolutionContext == nil {
                    await coordinator.prepareAccountResolutionContext()
                }
                isResolving = false
            } else {
                dismiss()
            }
        }
    }
}
