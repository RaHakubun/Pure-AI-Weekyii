import SwiftUI
import SwiftData
import QuickLook

private struct QuenyaStatusAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

private enum TodaySection: Int {
    case today
    case week
}

private enum TaskEditorContext: String {
    case draft
    case flexibleExecution
}

private enum DraftTaskEditorMode: Identifiable {
    case create(TaskEditorContext)
    case edit(TaskItem, TaskEditorContext)

    var id: String {
        switch self {
        case .create(let context):
            return "create-\(context.rawValue)"
        case .edit(let task, let context):
            return "edit-\(context.rawValue)-\(task.id.uuidString)"
        }
    }
}

enum TodayStartFlowStep: Equatable {
    case warning
    case ritual
}

struct TodayStartFlowCoordinator {
    var isPresented = false
    var step: TodayStartFlowStep = .warning

    mutating func present() {
        isPresented = true
        step = .warning
    }

    mutating func chooseDirectEnter() {
        step = .ritual
    }

    mutating func cancel() {
        isPresented = false
        step = .warning
    }
}

private struct PendingPostponeRequest {
    let taskID: UUID
    let taskTitle: String
    let targetDate: Date
}

private struct KillTimeEditDraft: Equatable {
    let dayId: String
    let baseHour: Int
    let baseMinute: Int
    var proposedHour: Int
    var proposedMinute: Int

    var hasChanges: Bool {
        proposedHour != baseHour || proposedMinute != baseMinute
    }

    func isValid(for day: DayModel) -> Bool {
        dayId == day.dayId
            && baseHour == day.killTimeHour
            && baseMinute == day.killTimeMinute
            && (day.status == .draft || day.status == .execute)
    }
}

struct TodayView: View {
    private enum TodayKillTimeConfirmMode: Equatable {
        case normal
        case immediateExpire(expiredCount: Int)
    }

    private struct KillTimeConfirmationSnapshot: Equatable {
        let draft: KillTimeEditDraft
        let mode: TodayKillTimeConfirmMode
    }

    private let floatingStartOverlayReserveHeight: CGFloat = 120
    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    let animationsActive: Bool

    init(animationsActive: Bool = true) {
        self.animationsActive = animationsActive
    }

    private static let dayIDFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let longDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let postponeDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var userSettings: UserSettings
    @Environment(\.themeSkin) private var todaySkin

    @State private var viewModel: TodayViewModel?
    @State private var selectedTaskForDetail: TaskItem?
    @State private var draftTaskEditorMode: DraftTaskEditorMode?
    @State private var errorMessage: String?
    @State private var startFlowCoordinator = TodayStartFlowCoordinator()
    @State private var startFlowStamp: MindStampItem?
    @State private var startFlowDetent: PresentationDetent = .fraction(0.5)
    @State private var killTimeEditDraft: KillTimeEditDraft?
    @State private var killTimeConfirmation: KillTimeConfirmationSnapshot?
    @State private var selectedSection: TodaySection = .today
    @State private var taskForPostpone: TaskItem?
    @State private var pendingPostponeRequest: PendingPostponeRequest?
    @State private var pendingPostponePreview: TodayViewModel.PostponePreview?
    @State private var showingPostponeConfirm = false
    @State private var showingPostponeWeekCreationConfirm = false
    @State private var paywallFeature: VIPFeature?
    @State private var closurePosterPayload: TodayClosurePosterPayload?
    @State private var pendingFlexibleUpgradeAfterPaywall = false
    @State private var focusReminder = FocusReminderEngine.shared
    @State private var isFocusReminderExpanded = false
    @State private var isFocusStepsExpanded = false
    @State private var isFocusAttachmentsExpanded = false
    @AppStorage("todayCompletedZoneCollapsed") private var isCompletedZoneCollapsed = false
    @AppStorage("weekyii.today.queueCompactGrouped") private var todayQueueCompactGrouped = true
    @AppStorage("weekyii.today.queueSortStrategy") private var todayQueueSortStrategyRaw = QueueSortStrategy.quadrant.rawValue
    @State private var focusImagePreview: ImagePreviewItem?
    @State private var focusFilePreviewURL: FocusFilePreviewItem?
    @State private var taskForSuspend: TaskItem?

    private func requestSuspendTask(_ task: TaskItem) {
        let count = viewModel?.suspendedTaskCount() ?? 0
        if VIPQuotaPolicy.canCreateSuspendedTask(suspendedTaskCount: count, hasVIP: userSettings.hasVIPAccess) {
            taskForSuspend = task
        } else {
            paywallFeature = .unlimitedExtensions
        }
    }
    @State private var terminalConsoleEntries: [TerminalConsoleEntry] = []
    @State private var terminalPreviousSnapshot: TerminalObservationSnapshot?
    @State private var pendingTerminalVerb: (verb: String, at: Date)?
    

    var body: some View {
        NavigationStack {
            Group {
                if let viewModel {
                    if let day = viewModel.today {
                        content(for: day, viewModel: viewModel)
                    } else if let message = viewModel.errorMessage {
                        loadingErrorView(message: message) {
                            viewModel.refresh()
                        }
                    } else {
                        ProgressView()
                    }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(todaySceneBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    WeekLogo(size: .medium, animated: true)
                }
            }
            .alert(String(localized: "alert.title"), isPresented: Binding(get: {
                errorMessage != nil
            }, set: { newValue in
                if !newValue { errorMessage = nil }
            })) {
                Button(String(localized: "action.ok"), role: .cancel) { }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .onAppear {
            if viewModel == nil {
                let model = TodayViewModel(
                    modelContext: modelContext,
                    timeProvider: TimeProvider(),
                    notificationService: NotificationService.shared,
                    appState: appState,
                    userSettings: userSettings,
                    liveActivityService: TodayLiveActivityService.shared
                )
                viewModel = model
            }
            viewModel?.refresh()
            viewModel?.seedDraftTasksForUITestsIfNeeded()
            viewModel?.seedFlexibleExecutionForUITestsIfNeeded()
        }
        .onChange(of: userSettings.defaultKillTimeHour) { _, _ in
            viewModel?.refresh()
        }
        .onChange(of: userSettings.defaultKillTimeMinute) { _, _ in
            viewModel?.refresh()
        }
        .onChange(of: userSettings.focusReminderMinutes) { _, newValue in
            // Changing the default moves any dial that is not counting down — even
            // when the change happens in draft/completed state before the reminder
            // row is mounted. A running reminder keeps the rung chosen for its task.
            guard !focusReminder.isArmed else { return }
            focusReminder.retune(to: newValue, now: Date())
        }
        .onChange(of: viewModel?.today?.dayId) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
        }
        .onChange(of: viewModel?.today?.status) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
            if viewModel?.today?.status != .draft, startFlowCoordinator.isPresented {
                startFlowStamp = nil
                startFlowCoordinator.cancel()
            }
            // The reminder belongs to a running day. Once the day is settled there
            // is nothing left to nudge, and the chime must not fire on top of the
            // kill-time reminder that already owns that moment. Resetting the dial
            // to the configured default keeps the next day from inheriting a
            // one-off drag from yesterday.
            if viewModel?.today?.status != .execute {
                focusReminder.expireWithDay()
                focusReminder.retune(to: userSettings.focusReminderMinutes, now: Date())
                isFocusReminderExpanded = false
                isFocusStepsExpanded = false
                isFocusAttachmentsExpanded = false
            }
        }
        .onChange(of: viewModel?.today?.killTimeHour) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
            clampFocusReminderToDeadline(for: viewModel?.today)
        }
        .onChange(of: viewModel?.today?.killTimeMinute) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
            clampFocusReminderToDeadline(for: viewModel?.today)
        }
        .refreshOnStateTransitions(using: appState) {
            viewModel?.refresh()
        }
        .onChange(of: viewModel?.errorMessage) { _, newValue in
            if let newValue {
                errorMessage = newValue
            }
        }
        .sheet(item: $selectedTaskForDetail) { task in
            // Today aggregates tasks from several sources; a habit task opens
            // its own read-only card drawn from the habit.
            if task.habit != nil {
                HabitTaskDetailSheet(task: task)
            } else {
                TaskEditorSheet(
                    title: String(localized: "task.detail.title"),
                    isReadOnly: true,
                    initialTitle: task.title,
                    initialDescription: task.taskDescription,
                    initialType: task.taskType,
                    initialTypeIdRaw: task.taskTypeIdRaw,
                    initialSteps: task.steps,
                    initialAttachments: task.attachments,
                    onSave: { _, _, _, _, _ in }
                )
            }
        }
        .sheet(item: $draftTaskEditorMode) { mode in
            draftTaskEditorSheet(mode: mode)
        }
        .sheet(isPresented: $startFlowCoordinator.isPresented, onDismiss: {
            startFlowStamp = nil
            startFlowCoordinator.cancel()
            startFlowDetent = .fraction(0.5)
        }) {
            if let viewModel {
                startFlowSheet(viewModel: viewModel)
                    .presentationDetents(
                        [.fraction(0.5), .fraction(0.62), .large],
                        selection: $startFlowDetent
                    )
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Color.backgroundPrimary)
            }
        }
        .sheet(item: $taskForPostpone) { task in
            PostponeTaskSheet(
                taskTitle: task.title,
                onSubmit: { targetDate in
                    stagePostponeRequest(for: task, targetDate: targetDate)
                },
                presentationStyle: .sheet,
                onCancel: {
                    taskForPostpone = nil
                }
            )
            .presentationDetents([.fraction(0.58), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Color.backgroundPrimary)
            .presentationCornerRadius(26)
        }
        .sheet(item: $taskForSuspend) { task in
            MoveToSuspendedBoxSheet(
                taskTitle: task.title,
                initialCountdownDays: userSettings.suspendedDefaultCountdownDays,
                onConfirm: { countdownDays in
                    guard let viewModel else { return }
                    do {
                        try viewModel.moveTaskToSuspendedBox(task, countdownDays: countdownDays)
                        noteTerminalAction("park \"\(task.title)\"", tone: .cmd)
                        taskForSuspend = nil
                    } catch {
                        taskForSuspend = nil
                        errorMessage = error.localizedDescription
                    }
                },
                onCancel: {
                    taskForSuspend = nil
                }
            )
            .presentationDetents([.fraction(0.46), .medium])
            .presentationDragIndicator(.visible)
            .presentationBackground(Color.backgroundPrimary)
            .presentationCornerRadius(26)
        }
        .sheet(item: $paywallFeature, onDismiss: {
            if pendingFlexibleUpgradeAfterPaywall {
                pendingFlexibleUpgradeAfterPaywall = false
                if userSettings.hasFlexibleModeAccess,
                   let viewModel,
                   let day = viewModel.today,
                   day.status == .execute,
                   day.executionMode != .flexible {
                    applyFocusExecutionMode(.flexible, for: day, viewModel: viewModel)
                }
            }
        }) { feature in
            AnyView(
                NavigationStack {
                    VIPServiceView(highlightedFeature: feature, showsCloseButton: true)
                }
                .environment(PurchaseService.shared)
            )
        }
        .sheet(item: $closurePosterPayload) { payload in
            AnyView(TodayClosurePosterSheet(payload: payload))
        }
        .sheet(item: $focusFilePreviewURL) { item in
            FocusQuickLookSheet(url: item.url)
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $focusImagePreview) { item in
            ImageViewerScreen(image: item.image)
        }
        .alert("确认后移任务", isPresented: $showingPostponeConfirm) {
            Button(String(localized: "action.cancel"), role: .cancel) {
                clearPendingPostponeContext()
            }
            Button("确认后移") {
                guard let viewModel else { return }
                if let pending = pendingPostponeRequest {
                    noteTerminalAction("postpone \"\(pending.taskTitle)\"", tone: .cmd)
                }
                confirmPostponeRequest(viewModel: viewModel)
            }
        } message: {
            Text(postponeConfirmMessage)
        }
        .alert("目标周尚未创建", isPresented: $showingPostponeWeekCreationConfirm) {
            Button(String(localized: "action.cancel"), role: .cancel) {
                clearPendingPostponeContext()
            }
            Button("创建并移动", role: .destructive) {
                guard let viewModel else { return }
                if let pending = pendingPostponeRequest {
                    noteTerminalAction("postpone \"\(pending.taskTitle)\"", tone: .cmd)
                }
                confirmPostponeWithWeekCreation(viewModel: viewModel)
            }
        } message: {
            Text(postponeCreateWeekConfirmMessage)
        }
    }

    @ViewBuilder
    private func content(for day: DayModel, viewModel: TodayViewModel) -> some View {
        let terminalSnapshot = currentTerminalSnapshot(for: day)
        TodayWeekSwitcher(selectedSection: $selectedSection, isPagingEnabled: false) {
            todayContent(day: day, viewModel: viewModel)
        } weekContent: {
            WeekOverviewContentView()
        }
        .background(Color.clear)
        .onAppear {
            syncTerminalTelemetry(with: terminalSnapshot)
        }
        .onChange(of: terminalSnapshot) { _, newValue in
            syncTerminalTelemetry(with: newValue)
        }
    }

    private func todayContent(day: DayModel, viewModel: TodayViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                // 顶部状态卡片
                erasedStatusCard(for: day)

                // 任务流区域
                taskFlowSection(day: day, viewModel: viewModel)

                // 截止时间（放在最后）
                erasedKillTimeCard(day: day, viewModel: viewModel)
            }
            .weekPadding(WeekSpacing.base)
            .backgroundPreferenceValue(QuenyaStatusAnchorKey.self) { anchor in
                GeometryReader { proxy in
                    if todaySkin.isQuenya, let anchor {
                        let bounds = proxy[anchor]
                        Image("QuenyaNarsil")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: bounds.width * 0.90)
                            .scaleEffect(x: -1, y: 1)
                            .opacity(0.88)
                            .position(x: bounds.midX, y: bounds.maxY + WeekSpacing.lg * 0.5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(.bottom, shouldShowFloatingStartButton(for: day) ? floatingStartOverlayReserveHeight : 0)
        }
        .overlay(alignment: .bottom) {
            if shouldShowFloatingStartButton(for: day) {
                floatingStartButtonOverlay
            }
        }
    }

    // 启动崩溃修复（1.2 (3)，iOS 27 真机）：
    // 原先这里是 5 路 `@ViewBuilder switch`，返回类型是把 5 个状态视图全部拼进去的
    // `_ConditionalContent` 复合类型。编译器在判断 `day.status` 之前就按每个分支视图
    // 类型的真实大小，在栈上一次性预留全部缓冲区，再叠加类型元数据的递归解析，
    // 把 1MB 的主线程栈撑爆。
    // 现在每个状态单独放进一个不内联的函数，并用 `AnyView` 隔开：
    // - 这里只持有固定大小的 `AnyView`，不再为 5 个分支预留栈空间；
    // - 只有当前状态那一支的视图类型会在它自己的栈帧里实例化，其余分支不会被解析。
    // 不要把这里改回 `@ViewBuilder switch`，也不要去掉 `@inline(never)`。
    private func taskFlowSection(day: DayModel, viewModel: TodayViewModel) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.lg) {
            stateContent(day: day, viewModel: viewModel)
                .id(day.status)
                .transition(WeekMotion.dayStateTransition(reduceMotion: reduceMotion))
        }
        .animation(WeekMotion.gentle(reduceMotion: reduceMotion), value: day.status)
    }

    private func stateContent(day: DayModel, viewModel: TodayViewModel) -> AnyView {
        switch day.status {
        case .empty:
            return erasedEmptyStateContent(day: day, viewModel: viewModel)
        case .draft:
            return erasedDraftStateContent(day: day, viewModel: viewModel)
        case .execute:
            return erasedExecuteStateContent(day: day, viewModel: viewModel)
        case .completed:
            return erasedCompletedStateContent(day: day)
        case .expired:
            return erasedExpiredStateContent(day: day)
        }
    }

    @inline(never)
    private func erasedEmptyStateContent(day: DayModel, viewModel: TodayViewModel) -> AnyView {
        AnyView(emptyStateContent(day: day, viewModel: viewModel))
    }

    @inline(never)
    private func erasedDraftStateContent(day: DayModel, viewModel: TodayViewModel) -> AnyView {
        AnyView(draftStateContent(day: day, viewModel: viewModel))
    }

    @inline(never)
    private func erasedExecuteStateContent(day: DayModel, viewModel: TodayViewModel) -> AnyView {
        AnyView(executeStateContent(day: day, viewModel: viewModel))
    }

    @inline(never)
    private func erasedCompletedStateContent(day: DayModel) -> AnyView {
        AnyView(completedStateContent(day: day))
    }

    @inline(never)
    private func erasedExpiredStateContent(day: DayModel) -> AnyView {
        AnyView(expiredStateContent(day: day))
    }

    /// The status card and kill-time card sit beside the task flow in the same
    /// stack; erasing them keeps the page's top-level type small as well.
    @inline(never)
    private func erasedStatusCard(for day: DayModel) -> AnyView {
        AnyView(statusCard(for: day))
    }

    @inline(never)
    private func erasedKillTimeCard(day: DayModel, viewModel: TodayViewModel) -> AnyView {
        AnyView(killTimeCard(day: day, viewModel: viewModel))
    }

    // MARK: - Status Card

    /// Small caption over the status seal. Rubricated skins (红皮书) ink its
    /// first character like every other heading on the page.
    private func statusCaption(_ title: String) -> Text {
        if let section = todaySkin.section, section.rubric != nil {
            var plain = section
            plain.titlePrefix = nil
            return WeekSectionHeader.rubricText(title, section: plain, ink: .textSecondary)
                .font(.caption)
        }
        return Text(verbatim: title)
            .font(.caption)
            .foregroundColor(.textSecondary)
    }
    
    private var usesCrispTechnicalWash: Bool {
        switch todaySkin.sceneBackdrop {
        case .astrolabe, .brutal, .neon, .paper, .terminal:
            return true
        case .quenya, .cat, .celadon, .none:
            return false
        }
    }

    private func todayStatusCardAccent(for day: DayModel) -> Color? {
        guard usesCrispTechnicalWash else { return day.status.color }
        return day.status == .expired ? .taskDDL : .weekyiiPrimary
    }

    private var todayKillTimeCardAccent: Color {
        usesCrispTechnicalWash ? .weekyiiPrimary : .accentOrange
    }

    @ViewBuilder
    private func statusCard(for day: DayModel) -> some View {
        WeekCard(
            accentColor: todayStatusCardAccent(for: day),
            quenyaStatus: day.status == .execute && day.focusTask != nil
        ) {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                HStack {
                    VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                        statusCaption(String(localized: "today.status"))
                        StatusBadge(status: day.status)
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: WeekSpacing.xs) {
                        Text(todaySkin.drawsMiddleEarthGlyphs
                             ? String(localized: "today.days_journeyed")
                             : String(localized: "today.days_started"))
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                        if todaySkin.drawsMiddleEarthGlyphs {
                            Text("\(appState.daysStartedCount)")
                                .font(.system(size: 28, weight: .bold))
                                .monospacedDigit()
                                .foregroundColor(.weekyiiPrimary)
                        } else {
                            Text("\(appState.daysStartedCount)")
                                .font(.titleMedium)
                                .foregroundColor(.weekyiiPrimary)
                        }
                    }
                }

                ThemeStatusArtwork(
                    theme: userSettings.selectedTheme,
                    renderingMode: animationsActive ? .animated : .staticImage,
                    terminalState: userSettings.selectedTheme == .terminal
                        ? TerminalArtworkState(
                            entries: terminalConsoleEntries,
                            dayStatus: day.status,
                            completedCount: day.completedTasks.count
                        )
                        : nil
                )
                    .frame(maxWidth: .infinity)
                    .frame(height: 88)
                    .themeArtworkFrame(cornerRadius: WeekRadius.medium)

                // 日期显示
                if todaySkin.drawsMiddleEarthGlyphs {
                    HStack(spacing: 6) {
                        LotrGlyphView(glyph: .quill)
                            .frame(width: 14, height: 14)
                            .foregroundColor(.textSecondary)
                        Text(formatDate(day.dayId))
                            .font(.subheadline)
                            .foregroundColor(.textSecondary)
                        if todaySkin.isQuenya {
                            Text("· sí")
                                .font(.subheadline)
                                .italic()
                                .foregroundColor(.weekyiiPrimary)
                        }
                    }
                } else {
                    if todaySkin.isQuenya {
                        HStack(spacing: 4) {
                            Text(formatDate(day.dayId))
                            Text("· sí").italic().foregroundColor(.weekyiiPrimary)
                        }
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                    } else {
                        Text(formatDate(day.dayId))
                            .font(.bodyMedium)
                            .foregroundColor(.textSecondary)
                    }
                }
            }
        }
        // Anchor to the status card, so the horizontal sword sits directly below
        // the original illustration. It remains behind both cards and text.
        .anchorPreference(key: QuenyaStatusAnchorKey.self, value: .bounds) { anchor in
            day.status == .execute && day.focusTask != nil ? anchor : nil
        }
    }

    @ViewBuilder
    private func killTimeCard(day: DayModel, viewModel: TodayViewModel) -> some View {
        if day.status == .expired {
            TodayEndedKillTimeFootnote(hour: day.killTimeHour, minute: day.killTimeMinute)
        } else {
            editableKillTimeCard(day: day, viewModel: viewModel)
        }
    }

    private func killTimeTitleRow(deadline: Date?, isEditable: Bool) -> some View {
        HStack(spacing: WeekSpacing.xs) {
            ThemedSectionIcon(systemName: "clock.fill", tint: todayKillTimeCardAccent)
            ThemedSectionTitle(title: String(localized: "killtime.title"))
            if todaySkin.isQuenya {
                Text("· lúmë").font(.caption).italic().foregroundColor(.weekyiiPrimary)
            }
            Spacer(minLength: WeekSpacing.sm)
            if isEditable {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    if let text = killTimeRemainingText(deadline: deadline, now: context.date) {
                        Text(text)
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private func killTimeRemainingText(deadline: Date?, now: Date) -> String? {
        guard let deadline else { return nil }
        let remaining = KillTimeDeadline.remainingMinutes(until: deadline, at: now)
        guard remaining > 0 else { return nil }
        let minutes = Int(remaining)
        guard minutes > 0 else { return nil }
        if minutes >= 60 {
            return String(
                format: String(localized: "killtime.remaining.hours", defaultValue: "还剩 %1$lld 小时 %2$lld 分"),
                locale: Locale.current,
                Int64(minutes / 60),
                Int64(minutes % 60)
            )
        }
        return String(
            format: String(localized: "killtime.remaining.minutes", defaultValue: "还剩 %lld 分钟"),
            locale: Locale.current,
            Int64(minutes)
        )
    }

    private func killTimePendingBar(hour: Int, minute: Int, day: DayModel, viewModel: TodayViewModel) -> some View {
        HStack(spacing: WeekSpacing.md) {
            Text(String(
                format: String(localized: "killtime.pending.change_to", defaultValue: "改为 %@？"),
                String(format: "%02d:%02d", hour, minute)
            ))
            .font(.subheadline.weight(.medium))
            .foregroundColor(.textPrimary)
            .monospacedDigit()
            Spacer(minLength: WeekSpacing.sm)
            Button(String(localized: "action.cancel")) {
                clearKillTimeEditing()
            }
            .font(.subheadline)
            .foregroundColor(.textSecondary)
            .buttonStyle(.plain)
            Button {
                guard let draft = validKillTimeEditDraft(for: day) else {
                    clearKillTimeEditing()
                    return
                }
                do {
                    let impact = try viewModel.evaluateKillTimeChangeImpact(
                        hour: draft.proposedHour,
                        minute: draft.proposedMinute,
                        expectedDayId: draft.dayId,
                        expectedHour: draft.baseHour,
                        expectedMinute: draft.baseMinute
                    )
                    let mode: TodayKillTimeConfirmMode
                    switch impact {
                    case .normal:
                        mode = .normal
                    case .immediateExpire(let expiredCount):
                        mode = .immediateExpire(expiredCount: expiredCount)
                    }
                    killTimeConfirmation = KillTimeConfirmationSnapshot(draft: draft, mode: mode)
                } catch let error as WeekyiiError {
                    switch error {
                    case .killTimePreviewOutdated, .cannotEditStartedDay:
                        clearKillTimeEditing()
                    default:
                        break
                    }
                    errorMessage = error.localizedDescription
                } catch {
                    errorMessage = error.localizedDescription
                }
            } label: {
                Text(String(localized: "killtime.pending.confirm", defaultValue: "确认"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.weekyiiOnPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.weekyiiPrimary, in: Capsule())
            }
            .buttonStyle(ScaleButtonStyle())
        }
        .padding(.horizontal, WeekSpacing.md)
        .frame(maxHeight: .infinity)
        .background(Color.accentOrange.opacity(0.1), in: RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous))
    }

    @ViewBuilder
    private func editableKillTimeCard(day: DayModel, viewModel: TodayViewModel) -> some View {
        let preview = validKillTimeEditDraft(for: day)
        let displayedHour = preview?.proposedHour ?? day.killTimeHour
        let displayedMinute = preview?.proposedMinute ?? day.killTimeMinute
        let hasPendingChange = preview?.hasChanges ?? false
        let deadline = KillTimeDeadline.date(for: day.date, hour: displayedHour, minute: displayedMinute)

        let isEditable = day.status == .draft || day.status == .execute

        WeekCard(accentColor: todayKillTimeCardAccent) {
            VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                // The header row turns into the confirm bar while a change is
                // pending, so the card never changes height mid-drag.
                ZStack {
                    if isEditable && hasPendingChange {
                        killTimePendingBar(hour: displayedHour, minute: displayedMinute, day: day, viewModel: viewModel)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    } else {
                        killTimeTitleRow(deadline: deadline, isEditable: isEditable)
                            .transition(.opacity)
                    }
                }
                .frame(height: 34)
                .animation(.easeInOut(duration: 0.22), value: hasPendingChange)

                KillTimeEditor(
                    dayDate: day.date,
                    hour: displayedHour,
                    minute: displayedMinute,
                    isEditable: isEditable,
                    rangeAnchorMinutes: day.killTimeHour * 60 + day.killTimeMinute,
                    onChange: { hour, minute in
                        updateKillTimePreview(hour: hour, minute: minute, for: day)
                    },
                    animationsActive: animationsActive
                )
            }
            // Flames sit behind the content, fill the card to its edges
            // (WeekCard pads by WeekSpacing.lg and clips). Normal flames stay
            // below the track; urgent flames can rise into the space above it.
            .backgroundPreferenceValue(KillTimeLayoutAnchorKey.self) { anchors in
                // 昆雅保留火焰，即使截止时间卡当前不可编辑。
                if isEditable || todaySkin.isQuenya {
                    GeometryReader { proxy in
                        // Measured in the content's space; the flames extend by
                        // WeekSpacing.lg to the card edges, so add it back.
                        let bottom = proxy.size.height + WeekSpacing.lg
                        let ceiling: KillTimeFlameCeiling? = anchors.slider.map { sliderAnchor in
                            let trackY = proxy[sliderAnchor].minY + KillTimeSlider.trackCenterY(isCat: todaySkin.glyphs == .cat)
                            let timeRect = anchors.time.map { proxy[$0] }
                            let totalWidth = proxy.size.width + WeekSpacing.lg * 2
                            return KillTimeFlameCeiling(
                                left: bottom - trackY + 22,
                                right: bottom - (timeRect?.minY ?? trackY - 60),
                                transition: ((timeRect?.maxX ?? proxy.size.width * 0.4) + WeekSpacing.lg) / totalWidth,
                                trackHeight: bottom - trackY
                            )
                        }
                        if let deadline {
                            KillTimeFlameBackground(
                                deadline: deadline,
                                animationsActive: animationsActive,
                                ceiling: ceiling,
                                selectableRange: anchors.selectableRange
                            )
                            .padding(-WeekSpacing.lg)
                        } else {
                            Color.clear
                        }
                    }
                }
            }
        }
        .alert(
            todayKillTimeConfirmTitle,
            isPresented: Binding(
                get: { killTimeConfirmation != nil },
                set: { isPresented in
                    if !isPresented { killTimeConfirmation = nil }
                }
            )
        ) {
            let confirmation = killTimeConfirmation
            Button(String(localized: "action.cancel"), role: .cancel) {
                killTimeConfirmation = nil
            }
            Button("确认") {
                guard let confirmation else { return }
                applyTodayKillTime(confirmation, viewModel: viewModel)
            }
        } message: {
            Text(todayKillTimeConfirmMessage)
        }
    }
    
    // MARK: - Empty State
    
    @ViewBuilder
    private func emptyStateContent(day: DayModel, viewModel: TodayViewModel) -> some View {
        WeekCard {
            VStack(spacing: WeekSpacing.xl) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 60))
                    .foregroundStyle(Color.weekyiiGradient)
                
                VStack(spacing: WeekSpacing.sm) {
                    Text(String(localized: "today.empty.title"))
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)
                    
                    Text(String(localized: "today.empty.subtitle"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
        
        WeekButton(String(localized: "action.create"), icon: "plus.circle.fill", style: .primary) {
            draftTaskEditorMode = .create(.draft)
        }
    }
    
    // MARK: - Draft State
    
    @ViewBuilder
    private func draftStateContent(day: DayModel, viewModel: TodayViewModel) -> some View {
        WeekCard {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                DraftEditorView(
                    day: day,
                    viewModel: viewModel,
                    onAddTask: {
                        draftTaskEditorMode = .create(.draft)
                    },
                    onEditTask: { task in
                        draftTaskEditorMode = .edit(task, .draft)
                    },
                    onPostponeTask: { task in
                        taskForPostpone = task
                    }
                )
            }
        }
    }
    
    // MARK: - Execute State
    
    /// The three cards of an executing day are erased one at a time.
    ///
    /// Built inline, this function's own frame had to hold the type of all three
    /// cards at once — measured at roughly 320 KB of the 1 MB main-thread stack,
    /// which is what tipped the classic themes over when the day went live.
    @ViewBuilder
    private func executeStateContent(day: DayModel, viewModel: TodayViewModel) -> some View {
        if day.focusTask != nil {
            erasedFocusCard(day: day, viewModel: viewModel)
        }
        if day.executionMode == .flexible || !day.frozenTasks.isEmpty {
            erasedExecutionQueueCard(day: day, viewModel: viewModel)
        }
        if !day.completedTasks.isEmpty {
            erasedCompletedCard(day: day)
        }
    }

    @inline(never)
    private func erasedFocusCard(day: DayModel, viewModel: TodayViewModel) -> AnyView {
        AnyView(focusCard(day: day, viewModel: viewModel))
    }

    @inline(never)
    private func erasedExecutionQueueCard(day: DayModel, viewModel: TodayViewModel) -> AnyView {
        AnyView(executionQueueCard(day: day, viewModel: viewModel))
    }

    @inline(never)
    private func erasedCompletedCard(day: DayModel) -> AnyView {
        AnyView(completedCard(day: day))
    }

    @ViewBuilder
    private func focusCard(day: DayModel, viewModel: TodayViewModel) -> some View {
        // 专注任务
        if let focusTask = day.focusTask {
            WeekCard(useGradient: true) {
                erasedFocusCardBody(day: day, focusTask: focusTask, viewModel: viewModel)
            }
            .id(focusTask.id)
            .transition(WeekMotion.focusPromoteTransition(reduceMotion: reduceMotion))
            .animation(WeekMotion.gentle(reduceMotion: reduceMotion), value: focusTask.id)
        }
    }

    /// The focus card's content is erased before it reaches `WeekCard`.
    ///
    /// Inline, the card's content type was carried by every frame between the
    /// page and the card — 300 KB of the 1 MB main-thread stack on device, more
    /// than the card's own drawing cost.
    @inline(never)
    private func erasedFocusCardBody(day: DayModel, focusTask: TaskItem, viewModel: TodayViewModel) -> AnyView {
        AnyView(focusCardBody(day: day, focusTask: focusTask, viewModel: viewModel))
    }

    @ViewBuilder
    private func focusCardBody(day: DayModel, focusTask: TaskItem, viewModel: TodayViewModel) -> some View {
        let showsReminderTray = day.executionMode == .flexible
            && (isFocusReminderExpanded || focusReminder.isArmed)

        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            // Zone 1: Status + started time + mode switcher
            HStack(alignment: .center, spacing: 6) {
                WeekFeatureLabel(systemImage: "target", title: String(localized: "focus.title"))
                    .layoutPriority(1)
                if todaySkin.isQuenya {
                    Text("\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010}")
                        .font(.custom("AlcarinTengwar-Regular", size: 13))
                        .foregroundColor(.weekyiiPrimaryLight.opacity(0.82))
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                if focusTask.startedAt != nil {
                    Text("·")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.weekyiiOnFeatureSecondary.opacity(0.7))
                        .accessibilityHidden(true)
                    focusStartedTimeView(startedAt: focusTask.startedAt)
                }
                Spacer(minLength: 4)
                FocusExecutionModeSwitch(
                    mode: day.executionMode,
                    hasVIPAccess: userSettings.hasFlexibleModeAccess,
                    theme: userSettings.selectedTheme
                ) {
                    toggleFocusExecutionMode(for: day, viewModel: viewModel)
                }
                .layoutPriority(2)
            }

            // Task hero + optional origin chips below title
            VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(focusTask.title)
                        .font(.titleMedium)
                        .foregroundColor(.weekyiiOnFeature)
                        .onTapGesture {
                            selectedTaskForDetail = focusTask
                        }

                    WeekFeatureCursor()
                }

                let hasFlexibleExtras = day.executionMode == .flexible
                    && (!focusTask.steps.isEmpty || !focusTask.attachments.isEmpty)
                if focusTask.project != nil || focusTask.habit != nil || hasFlexibleExtras {
                    HStack(spacing: WeekSpacing.xs) {
                        if focusTask.project != nil {
                            TaskProjectOriginBadge(
                                project: focusTask.project,
                                isOnDarkBackground: true
                            )
                        }
                        if focusTask.habit != nil {
                            TaskHabitOriginBadge(
                                habit: focusTask.habit,
                                isOnDarkBackground: true
                            )
                        }
                        if day.executionMode == .flexible, !focusTask.steps.isEmpty {
                            erasedFocusStepsToggleChip(focusTask: focusTask)
                        }
                        if day.executionMode == .flexible, !focusTask.attachments.isEmpty {
                            erasedFocusAttachmentsToggleChip(focusTask: focusTask)
                        }
                    }
                }
            }

            // Optional expanded steps checklist (flexible mode only, collapsed by default)
            if day.executionMode == .flexible, isFocusStepsExpanded, !focusTask.steps.isEmpty {
                erasedFocusStepsList(focusTask: focusTask, viewModel: viewModel)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                        )
                    )
            }

            // Optional expanded attachments shelf (flexible mode only, collapsed by default)
            if day.executionMode == .flexible, isFocusAttachmentsExpanded, !focusTask.attachments.isEmpty {
                erasedFocusAttachmentsShelf(focusTask: focusTask)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                        )
                    )
            }

            // Zone 2: Expandable focus reminder tray (flexible mode only, expands from middle)
            if showsReminderTray {
                erasedFocusReminderRow(day: day, focusTask: focusTask)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                        )
                    )
            }

            // Zone 3: Unified bottom task action dock
            focusActionBar(day: day, focusTask: focusTask, viewModel: viewModel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: showsReminderTray)
        .animation(.spring(response: 0.32, dampingFraction: 0.84), value: isFocusStepsExpanded)
        .animation(.spring(response: 0.32, dampingFraction: 0.84), value: isFocusAttachmentsExpanded)
        .onAppear {
            focusReminder.discardIfStale(now: Date())
            if let armedTask = focusReminder.taskId, armedTask != focusTask.id {
                resetReminderForNewFocus()
            } else if focusReminder.isArmed {
                isFocusReminderExpanded = true
            }
        }
        .onChange(of: focusTask.id) { _, _ in
            // A different task is in the focus seat: the reminder belonged to the
            // previous one, so it goes back to the configured default and collapses.
            resetReminderForNewFocus()
            isFocusStepsExpanded = false
            isFocusAttachmentsExpanded = false
        }
    }

    @inline(never)
    private func erasedFocusStepsToggleChip(focusTask: TaskItem) -> AnyView {
        AnyView(focusStepsToggleChip(focusTask: focusTask))
    }

    private func focusStepsToggleChip(focusTask: TaskItem) -> some View {
        let total = focusTask.steps.count
        let done = focusTask.steps.filter(\.isCompleted).count
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                isFocusStepsExpanded.toggle()
                if isFocusStepsExpanded {
                    isFocusAttachmentsExpanded = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: done == total ? "checkmark.circle.fill" : "checklist")
                    .font(.system(size: 11, weight: .semibold))
                Text("\(done)/\(total)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                Image(systemName: isFocusStepsExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .foregroundColor(.weekyiiOnFeature)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(Color.weekyiiOnFeature.opacity(isFocusStepsExpanded ? 0.24 : 0.14))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "flexible.steps.chip.label", defaultValue: "任务步骤"))
        .accessibilityValue("\(done)/\(total)")
        .accessibilityIdentifier("focusStepsToggleChip")
    }

    @inline(never)
    private func erasedFocusStepsList(focusTask: TaskItem, viewModel: TodayViewModel) -> AnyView {
        AnyView(focusStepsList(focusTask: focusTask, viewModel: viewModel))
    }

    private func focusStepsList(focusTask: TaskItem, viewModel: TodayViewModel) -> some View {
        let sorted = TaskResourceIdentity.sortedSteps(focusTask.steps)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(sorted, id: \.id) { step in
                Button {
                    do {
                        try viewModel.toggleFocusStep(step)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: step.isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(
                                step.isCompleted
                                    ? Color.weekyiiOnFeature.opacity(0.65)
                                    : Color.weekyiiOnFeature
                            )
                        Text(step.title)
                            .font(.caption.weight(.medium))
                            .strikethrough(step.isCompleted, color: .weekyiiOnFeature.opacity(0.55))
                            .foregroundColor(
                                step.isCompleted
                                    ? Color.weekyiiOnFeature.opacity(0.62)
                                    : Color.weekyiiOnFeature
                            )
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.weekyiiOnFeature.opacity(0.11))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.weekyiiOnFeature.opacity(0.16), lineWidth: 1)
                )
        )
        .accessibilityIdentifier("focusStepsList")
    }

    @inline(never)
    private func erasedFocusAttachmentsToggleChip(focusTask: TaskItem) -> AnyView {
        AnyView(focusAttachmentsToggleChip(focusTask: focusTask))
    }

    private func focusAttachmentsToggleChip(focusTask: TaskItem) -> some View {
        let count = focusTask.attachments.count
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                isFocusAttachmentsExpanded.toggle()
                if isFocusAttachmentsExpanded {
                    isFocusStepsExpanded = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "paperclip")
                    .font(.system(size: 11, weight: .semibold))
                Text("\(count)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                Image(systemName: isFocusAttachmentsExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .foregroundColor(.weekyiiOnFeature)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(Color.weekyiiOnFeature.opacity(isFocusAttachmentsExpanded ? 0.24 : 0.14))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "flexible.attachments.chip.label", defaultValue: "任务附件"))
        .accessibilityValue("\(count)")
        .accessibilityIdentifier("focusAttachmentsToggleChip")
    }

    @inline(never)
    private func erasedFocusAttachmentsShelf(focusTask: TaskItem) -> AnyView {
        AnyView(focusAttachmentsShelf(focusTask: focusTask))
    }

    private func focusAttachmentsShelf(focusTask: TaskItem) -> some View {
        let sorted = focusTask.attachments.sorted { $0.createdAt < $1.createdAt }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(sorted, id: \.id) { attachment in
                    focusAttachmentTile(attachment)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.weekyiiOnFeature.opacity(0.11))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.weekyiiOnFeature.opacity(0.16), lineWidth: 1)
                )
        )
        .accessibilityIdentifier("focusAttachmentsShelf")
    }

    @ViewBuilder
    private func focusAttachmentTile(_ attachment: TaskAttachment) -> some View {
        if let data = attachment.data, let image = UIImage(data: data) {
            Button {
                focusImagePreview = ImagePreviewItem(image: image)
            } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.weekyiiOnFeature.opacity(0.26), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(attachment.fileName.isEmpty ? "图片附件" : attachment.fileName)
        } else {
            let displayName = attachment.fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "附件"
                : attachment.fileName
            let ext = (displayName as NSString).pathExtension.uppercased()
            let iconName = ext == "PDF" ? "doc.richtext" : "doc.text"

            Button {
                openFileAttachment(attachment)
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.weekyiiOnFeature.opacity(0.16))
                            .frame(width: 32, height: 32)
                        Image(systemName: iconName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.weekyiiOnFeature)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.weekyiiOnFeature)
                            .lineLimit(1)
                        Text(ext.isEmpty
                             ? String(localized: "flexible.attachments.preview", defaultValue: "点击预览")
                             : "\(ext) · \(String(localized: "flexible.attachments.preview", defaultValue: "点击预览"))")
                            .font(.system(size: 10))
                            .foregroundColor(.weekyiiOnFeature.opacity(0.72))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 56)
                .frame(maxWidth: 164, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.black.opacity(0.18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.weekyiiOnFeature.opacity(0.22), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func openFileAttachment(_ attachment: TaskAttachment) {
        guard let data = attachment.data else { return }
        let safeName = attachment.fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "attachment-\(attachment.id.uuidString)"
            : attachment.fileName.replacingOccurrences(of: "/", with: "_")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(attachment.id.uuidString)-\(safeName)")
        do {
            try data.write(to: url, options: .atomic)
            focusFilePreviewURL = FocusFilePreviewItem(url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The reminder tray is erased on the way in so its type is not carried by
    /// every stack frame between the page and the focus card.
    @inline(never)
    private func erasedFocusReminderRow(day: DayModel, focusTask: TaskItem) -> AnyView {
        AnyView(focusReminderRow(day: day, focusTask: focusTask))
    }

    private func focusReminderRow(day: DayModel, focusTask: TaskItem) -> some View {
        FocusReminderRow(
            taskId: focusTask.id,
            taskTitle: focusTask.title,
            deadline: KillTimeDeadline.date(
                for: day.date,
                hour: day.killTimeHour,
                minute: day.killTimeMinute
            ),
            engine: focusReminder,
            theme: userSettings.selectedTheme,
            onChime: { FocusChime.play(sound: userSettings.focusReminderSound) },
            onDismiss: {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                    isFocusReminderExpanded = false
                }
            }
        )
    }

    private func resetReminderForNewFocus() {
        focusReminder.disarm()
        focusReminder.retune(to: userSettings.focusReminderMinutes, now: Date())
        isFocusReminderExpanded = false
    }

    private func clampFocusReminderToDeadline(for day: DayModel?) {
        guard let day,
              let deadline = KillTimeDeadline.date(
                for: day.date,
                hour: day.killTimeHour,
                minute: day.killTimeMinute
              ) else { return }
        focusReminder.clampToDeadline(deadline, now: Date())
    }

    @ViewBuilder
    private func executionQueueCard(day: DayModel, viewModel: TodayViewModel) -> some View {
        if day.executionMode == .flexible || !day.frozenTasks.isEmpty {
            WeekCard {
                ZStack(alignment: .topLeading) {
                    if day.executionMode == .flexible {
                        DraftEditorView(
                            day: day,
                            viewModel: viewModel,
                            presentationMode: .flexibleExecution,
                            onAddTask: {
                                draftTaskEditorMode = .create(.flexibleExecution)
                            },
                            onEditTask: { task in
                                draftTaskEditorMode = .edit(task, .flexibleExecution)
                            },
                            onPostponeTask: { task in
                                taskForPostpone = task
                            },
                            onToggleLock: {
                                do {
                                    try viewModel.setDraftZoneUnlocked(!day.isDraftZoneUnlocked)
                                } catch {
                                    errorMessage = error.localizedDescription
                                }
                            },
                            onPromoteToFocus: { task in
                                do {
                                    try viewModel.promoteExecutionTaskToFocus(task)
                                } catch {
                                    errorMessage = error.localizedDescription
                                }
                            },
                            onMoveToSuspendedBox: { task in
                                requestSuspendTask(task)
                            }
                        )
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: 6)),
                                removal: .opacity.combined(with: .offset(y: -4))
                            )
                        )
                    } else {
                        FrozenZoneView(
                            day: day,
                            viewModel: viewModel,
                            tasks: day.frozenTasks,
                            showsProjectOrigin: true,
                            showsHabitOrigin: true,
                            onTapTask: { task in
                                selectedTaskForDetail = task
                            },
                            onPostponeTask: { task in
                                taskForPostpone = task
                            }
                        )
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: -6)),
                                removal: .opacity.combined(with: .offset(y: 4))
                            )
                        )
                    }
                }
                .animation(.spring(response: 0.38, dampingFraction: 0.84), value: day.executionMode)
            }
        }
    }

    @ViewBuilder
    private func completedCard(day: DayModel) -> some View {
        // 已完成任务（严格模式与灵动模式均支持折叠展开）
        if !day.completedTasks.isEmpty {
            WeekCard {
                VStack(alignment: .leading, spacing: isCompletedZoneCollapsed ? 0 : WeekSpacing.md) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.24)) {
                            isCompletedZoneCollapsed.toggle()
                        }
                    } label: {
                        HStack(spacing: WeekSpacing.xs) {
                            WeekSectionHeader(
                                systemImage: "checkmark.circle.fill",
                                title: String(localized: "complete.title"),
                                count: day.completedTasks.count,
                                tint: .accentGreen
                            )

                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.textTertiary)
                                .rotationEffect(.degrees(isCompletedZoneCollapsed ? -90 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "complete.title"))
                    .accessibilityValue(isCompletedZoneCollapsed ? "已折叠" : "已展开")
                    .accessibilityIdentifier("completedZoneToggleButton")

                    if !isCompletedZoneCollapsed {
                        CompleteZoneView(tasks: day.completedTasks, onTapTask: { task in
                            selectedTaskForDetail = task
                        })
                        .transition(.opacity)
                    }
                }
                .clipped()
            }
            .animation(.easeInOut(duration: 0.24), value: isCompletedZoneCollapsed)
        }
    }

    @ViewBuilder
    private func focusActionBar(day: DayModel, focusTask: TaskItem, viewModel: TodayViewModel) -> some View {
        let isBracket = todaySkin.feature?.primaryAction.kind == .bracket
        let bracketCompact = isBracket && day.executionMode == .flexible
        let horizontalPad: CGFloat = bracketCompact ? 2 : ((isBracket || day.executionMode == .flexible) ? 6 : WeekSpacing.sm)

        VStack(spacing: WeekSpacing.sm) {
            Rectangle()
                .fill(Color.weekyiiOnFeature.opacity(0.18))
                .frame(height: 1)

            erasedFocusActionButtons(
                day: day,
                focusTask: focusTask,
                viewModel: viewModel,
                isBracket: isBracket,
                horizontalPad: horizontalPad
            )
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: day.executionMode)
    }

    /// Toggles the expandable focus reminder tray in the middle of the card.
    ///
    /// - Collapsed: expands the tray to show the stepless duration slider.
    /// - Expanded & idle: collapses the tray back to strict-mode card height.
    /// - Armed: stops the active reminder and collapses the tray.
    private func toggleFocusReminderTray(day: DayModel) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
            if focusReminder.isArmed {
                focusReminder.disarm()
                isFocusReminderExpanded = false
                return
            }
            if isFocusReminderExpanded {
                isFocusReminderExpanded = false
            } else if remainingMinutesBeforeDeadline(day: day) > 0 {
                isFocusReminderExpanded = true
            }
        }
    }

    private func remainingMinutesBeforeDeadline(day: DayModel) -> Int {
        guard let deadline = KillTimeDeadline.date(
            for: day.date,
            hour: day.killTimeHour,
            minute: day.killTimeMinute
        ) else { return FocusReminderLadder.fallbackMinutes }
        let remaining = deadline.timeIntervalSince(Date()) / 60
        guard remaining > 0 else { return 0 }
        return max(1, Int(remaining.rounded(.down)))
    }

    /// The action row is erased so its button hierarchy stays out of the parent
    /// focus-card stack frame.
    @inline(never)
    private func erasedFocusActionButtons(
        day: DayModel,
        focusTask: TaskItem,
        viewModel: TodayViewModel,
        isBracket: Bool,
        horizontalPad: CGFloat
    ) -> AnyView {
        AnyView(focusActionButtons(
            day: day,
            focusTask: focusTask,
            viewModel: viewModel,
            isBracket: isBracket,
            horizontalPad: horizontalPad
        ))
    }

    @ViewBuilder
    private func focusActionButtons(
        day: DayModel,
        focusTask: TaskItem,
        viewModel: TodayViewModel,
        isBracket: Bool,
        horizontalPad: CGFloat
    ) -> some View {
        let bracketCompact = isBracket && day.executionMode == .flexible
        let showsSecondaryIcons = !bracketCompact

        HStack(spacing: bracketCompact ? 4 : WeekSpacing.xs) {
            // Secondary actions sit in a non-expanding horizontal scroll rail so long
            // localized labels (e.g. English "Postpone / Swap / Park / Remind") NEVER
            // push the Focus card wider than the screen, while "Done Focus" stays pinned.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: bracketCompact ? 2 : (isBracket ? 4 : WeekSpacing.xs)) {
                    Button {
                        taskForPostpone = focusTask
                    } label: {
                        HStack(spacing: WeekSpacing.xs) {
                            if showsSecondaryIcons {
                                ThemedSymbol(systemName: "calendar.badge.clock", size: 13)
                            }
                            Text("后移")
                        }
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.vertical, WeekSpacing.xs)
                        .padding(.horizontal, horizontalPad)
                    }
                    .weekyiiFeatureAction()
                    .buttonStyle(.plain)

                    if day.executionMode == .flexible {
                        Button {
                            do {
                                noteTerminalAction("swap", tone: .cmd)
                                try viewModel.exchangeFocusWithFirstDraft()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        } label: {
                            HStack(spacing: WeekSpacing.xs) {
                                if showsSecondaryIcons {
                                    Image(systemName: "arrow.triangle.swap")
                                }
                                Text("交换")
                            }
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.vertical, WeekSpacing.xs)
                            .padding(.horizontal, horizontalPad)
                        }
                        .weekyiiFeatureAction()
                        .buttonStyle(.plain)
                        .disabled(!day.isDraftZoneUnlocked || day.frozenTasks.isEmpty)
                        .opacity(day.isDraftZoneUnlocked && !day.frozenTasks.isEmpty ? 1 : 0.45)
                        .accessibilityIdentifier("focusExchangeButton")
                        .transition(
                            .asymmetric(
                                insertion: .scale(scale: 0.84, anchor: .leading).combined(with: .opacity),
                                removal: .scale(scale: 0.84, anchor: .leading).combined(with: .opacity)
                            )
                        )

                        if TodayViewModel.isEligibleForSuspendedBox(focusTask) {
                            Button {
                                requestSuspendTask(focusTask)
                            } label: {
                                HStack(spacing: WeekSpacing.xs) {
                                    if showsSecondaryIcons {
                                        Image(systemName: "tray.and.arrow.down")
                                    }
                                    Text(String(localized: "flexible.action.suspend_short", defaultValue: "悬置"))
                                }
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.vertical, WeekSpacing.xs)
                                .padding(.horizontal, horizontalPad)
                            }
                            .weekyiiFeatureAction()
                            .buttonStyle(.plain)
                            .accessibilityLabel(String(localized: "flexible.action.move_to_suspended", defaultValue: "转入悬置箱"))
                            .accessibilityIdentifier("focusSuspendButton")
                            .transition(
                                .asymmetric(
                                    insertion: .scale(scale: 0.84, anchor: .leading).combined(with: .opacity),
                                    removal: .scale(scale: 0.84, anchor: .leading).combined(with: .opacity)
                                )
                            )
                        }

                        Button {
                            toggleFocusReminderTray(day: day)
                        } label: {
                            HStack(spacing: WeekSpacing.xs) {
                                if showsSecondaryIcons {
                                    Image(systemName: (focusReminder.isArmed || isFocusReminderExpanded)
                                          ? "hourglass"
                                          : "hourglass.bottomhalf.filled")
                                }
                                Text(String(localized: "focus.reminder.button", defaultValue: "提醒"))
                            }
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.vertical, WeekSpacing.xs)
                            .padding(.horizontal, horizontalPad)
                        }
                        .weekyiiFeatureAction()
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "focus.reminder.title", defaultValue: "专注提醒"))
                        .accessibilityValue(focusReminder.isArmed
                                            ? String(localized: "focus.reminder.on", defaultValue: "已开启")
                                            : String(localized: "focus.reminder.off", defaultValue: "未开启"))
                        .accessibilityIdentifier("focusReminderButton")
                        .transition(
                            .asymmetric(
                                insertion: .scale(scale: 0.84, anchor: .leading).combined(with: .opacity),
                                removal: .scale(scale: 0.84, anchor: .leading).combined(with: .opacity)
                            )
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                do {
                    noteTerminalAction("done \"\(focusTask.title)\"", tone: .ok)
                    try viewModel.doneFocus()
                } catch {
                    errorMessage = error.localizedDescription
                }
            } label: {
                HStack(spacing: bracketCompact ? 2 : WeekSpacing.xs) {
                    if showsSecondaryIcons {
                        ThemedSymbol(systemName: "checkmark.circle.fill", size: 13)
                    }
                    Text(String(localized: "action.done_focus"))
                }
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.vertical, WeekSpacing.xs)
                .padding(.horizontal, bracketCompact ? 4 : horizontalPad)
            }
            .weekyiiFeatureAction(isPrimary: true)
            .buttonStyle(.plain)
            .layoutPriority(1)
        }
    }

    @ViewBuilder
    private func focusStartedTimeView(startedAt: Date?) -> some View {
        if let startedAt {
            Text(formatTime(startedAt))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundColor(.weekyiiOnFeatureSecondary)
        }
    }

    private func toggleFocusExecutionMode(for day: DayModel, viewModel: TodayViewModel) {
        let targetMode: ExecutionMode = day.executionMode == .flexible ? .strict : .flexible
        if targetMode == .flexible, !userSettings.hasFlexibleModeAccess {
            pendingFlexibleUpgradeAfterPaywall = true
            paywallFeature = .flexibleMode
            return
        }
        applyFocusExecutionMode(targetMode, for: day, viewModel: viewModel)
    }

    private func applyFocusExecutionMode(_ mode: ExecutionMode, for day: DayModel, viewModel: TodayViewModel) {
        if let killDate = KillTimeDeadline.date(for: day.date, hour: day.killTimeHour, minute: day.killTimeMinute),
           Date() >= killDate {
            _ = AppHealthCoordinator(
                modelContainer: modelContext.container,
                timeProvider: TimeProvider(),
                notificationService: .shared,
                appState: appState,
                userSettings: userSettings,
                autoStartSettings: userSettings,
                liveActivityService: TodayLiveActivityService.shared
            ).reconcile(trigger: .minuteTick, force: true)
            viewModel.refresh()
            return
        }

        guard day.status == .empty || day.status == .draft || day.status == .execute else {
            viewModel.refresh()
            return
        }
        guard day.executionMode != mode else { return }

        let previousDefaultModeRaw = userSettings.defaultExecutionModeRaw
        let previousMode = day.executionMode
        let previousDraftZoneUnlocked = day.isDraftZoneUnlocked

        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
            userSettings.defaultExecutionModeRaw = mode.rawValue
            day.executionMode = mode
            day.isDraftZoneUnlocked = false
        }

        do {
            try modelContext.save()
            if mode != .flexible {
                focusReminder.disarm()
                isFocusReminderExpanded = false
                isFocusStepsExpanded = false
                isFocusAttachmentsExpanded = false
            }
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                day.executionMode = previousMode
                day.isDraftZoneUnlocked = previousDraftZoneUnlocked
                userSettings.defaultExecutionModeRaw = previousDefaultModeRaw
            }
            errorMessage = "执行模式未能保存：\(error.localizedDescription)"
        }
    }

    // MARK: - Completed State
    
    @ViewBuilder
    private func completedStateContent(day: DayModel) -> some View {
        VStack(spacing: WeekSpacing.md) {
            TodayCompletedCelebrationSection(
                completedTasks: day.completedTasks,
                theme: userSettings.selectedTheme,
                reduceMotion: reduceMotion
            )

            closurePosterButton(for: day)

            if !userSettings.hasVIPAccess,
               !userSettings.hasDismissedFirstCompletionVIPNudge,
               !day.completedTasks.isEmpty {
                firstCompletionVIPNudgeCard
            }
        }
    }

    private func closurePosterButton(for day: DayModel) -> some View {
        Button {
            closurePosterPayload = TodayClosurePosterPayload.make(
                from: day,
                daysStartedCount: appState.daysStartedCount,
                theme: userSettings.selectedTheme
            )
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(String(localized: "poster.entry.action", defaultValue: "生成今日结案海报"))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Color.weekyiiPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.weekyiiPrimary.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.weekyiiPrimary.opacity(0.22), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("todayShareClosurePosterButton")
    }

    private var firstCompletionVIPNudgeCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.weekyiiPrimary)
                .frame(width: 30, height: 30)
                .background(Color.weekyiiPrimary.opacity(0.12), in: Circle())

            Button {
                userSettings.hasDismissedFirstCompletionVIPNudge = true
                paywallFeature = .themes
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "vip.nudge.completed.title", defaultValue: "今日全部兑现"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                    Text(String(localized: "vip.nudge.completed.subtitle", defaultValue: "免费体验 14 天 VIP，解锁高定主题与灵动模式"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    userSettings.hasDismissedFirstCompletionVIPNudge = true
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.textTertiary)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.weekyiiPrimary.opacity(0.18), lineWidth: 0.75)
        )
    }
    
    // MARK: - Expired State

    @ViewBuilder
    private func expiredStateContent(day: DayModel) -> some View {
        TodayExpiredOutcomeCard(day: day)

        closurePosterButton(for: day)

        if !day.completedTasks.isEmpty {
            TodayExpiredCompletedList(
                tasks: day.completedTasks,
                expiredCount: day.expiredCount,
                onTapTask: { task in
                    selectedTaskForDetail = task
                }
            )
        }
    }

    // MARK: - Helper Methods

    @ViewBuilder
    private func loadingErrorView(message: String, onRetry: @escaping () -> Void) -> some View {
        WeekCard(accentColor: .taskDDL) {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                HStack(spacing: WeekSpacing.sm) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.taskDDL)
                    Text(String(localized: "alert.title"))
                        .font(.titleSmall)
                        .foregroundColor(.textPrimary)
                }
                Text(message)
                    .font(.bodyMedium)
                    .foregroundColor(.textSecondary)
                WeekButton("重试", icon: "arrow.clockwise", style: .secondary, action: onRetry)
            }
        }
        .padding(WeekSpacing.base)
    }

    private func shouldShowFloatingStartButton(for day: DayModel) -> Bool {
        day.status == .draft && !day.sortedDraftTasks.isEmpty
    }

    @ViewBuilder
    /// The button floats directly over the themed scene. A solid backdrop band
    /// here would not match animated theme backgrounds and
    /// read as a halo; the scroll content already reserves room underneath.
    private var floatingStartButtonOverlay: some View {
        WeekButton(
            "准备开始",
            icon: "play.circle.fill",
            style: .primary
        ) {
            startFlowDetent = .fraction(0.5)
            startFlowCoordinator.present()
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("todayFloatingStartButton")
        .padding(.horizontal, WeekSpacing.base)
        .padding(.vertical, WeekSpacing.sm)
    }

    @ViewBuilder
    private func draftTaskEditorSheet(mode: DraftTaskEditorMode) -> some View {
        switch mode {
        case .create(let context):
            TaskEditorSheet(
                title: String(localized: "draft.add_title"),
                initialType: userSettings.defaultTaskType,
                initialTypeIdRaw: userSettings.defaultTaskTypeIdRaw,
                showsImmediateFocusOption: context == .flexibleExecution,
                onSave: { _, _, _, _, _ in },
                onSaveWithImmediateFocus: { title, description, type, typeIdRaw, steps, attachments, promoteImmediately in
                    guard let viewModel else { return }
                    do {
                        switch context {
                        case .draft:
                            try viewModel.addTask(
                                title: title,
                                description: description,
                                type: type,
                                taskTypeIdRaw: typeIdRaw,
                                steps: steps,
                                attachments: attachments
                            )
                        case .flexibleExecution:
                            try viewModel.addExecutionTask(
                                title: title,
                                description: description,
                                type: type,
                                taskTypeIdRaw: typeIdRaw,
                                steps: steps,
                                attachments: attachments,
                                promoteImmediately: promoteImmediately
                            )
                        }
                        noteTerminalAction("add \"\(title)\"", tone: .ok)
                        draftTaskEditorMode = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            )
        case .edit(let task, _) where task.habit != nil:
            // Habit tasks are owned by their habit and are never edited here.
            HabitTaskDetailSheet(task: task)
        case .edit(let task, let context):
            TaskEditorSheet(
                title: String(localized: "draft.edit_title"),
                initialTitle: task.title,
                initialDescription: task.taskDescription,
                initialType: task.taskType,
                initialTypeIdRaw: task.taskTypeIdRaw,
                initialSteps: task.steps,
                initialAttachments: task.attachments,
                onSave: { _, _, _, _, _ in },
                onSaveWithTypeId: { title, description, type, typeIdRaw, steps, attachments in
                    guard let viewModel else { return }
                    do {
                        switch context {
                        case .draft:
                            try viewModel.updateTask(
                                task,
                                title: title,
                                description: description,
                                type: type,
                                taskTypeIdRaw: typeIdRaw,
                                steps: steps,
                                attachments: attachments
                            )
                        case .flexibleExecution:
                            try viewModel.updateExecutionTask(
                                task,
                                title: title,
                                description: description,
                                type: type,
                                taskTypeIdRaw: typeIdRaw,
                                steps: steps,
                                attachments: attachments
                            )
                        }
                        noteTerminalAction("edit \"\(title)\"", tone: .cmd)
                        draftTaskEditorMode = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            )
        }
    }
    
    private struct TerminalObservationSnapshot: Equatable {
        let dayId: String
        let status: DayStatus
        let focusTaskId: UUID?
        let focusTitle: String?
        let completedCount: Int
        let frozenCount: Int
        let draftCount: Int
        let killTimeHour: Int
        let killTimeMinute: Int
        let executionModeRaw: String
        let queueSortStrategyRaw: String
        let queueCompactGrouped: Bool
        let isDraftZoneUnlocked: Bool
        let focusReminderArmed: Bool
        let focusReminderMinutes: Int
        let selectedSection: TodaySection
        let selectedThemeRaw: String
    }

    private func currentTerminalSnapshot(for day: DayModel) -> TerminalObservationSnapshot {
        let actualReminderMinutes: Int = {
            if focusReminder.isArmed,
               let start = focusReminder.startedAt,
               let end = focusReminder.endsAt {
                return max(1, Int(round(end.timeIntervalSince(start) / 60.0)))
            }
            return focusReminder.minutes
        }()
        return TerminalObservationSnapshot(
            dayId: day.dayId,
            status: day.status,
            focusTaskId: day.focusTask?.id,
            focusTitle: day.focusTask?.title,
            completedCount: day.completedTasks.count,
            frozenCount: day.frozenTasks.count,
            draftCount: day.sortedDraftTasks.count,
            killTimeHour: day.killTimeHour,
            killTimeMinute: day.killTimeMinute,
            executionModeRaw: day.executionMode.rawValue,
            queueSortStrategyRaw: todayQueueSortStrategyRaw,
            queueCompactGrouped: todayQueueCompactGrouped,
            isDraftZoneUnlocked: day.isDraftZoneUnlocked,
            focusReminderArmed: focusReminder.isArmed,
            focusReminderMinutes: actualReminderMinutes,
            selectedSection: selectedSection,
            selectedThemeRaw: userSettings.selectedThemeRaw
        )
    }

    private func noteTerminalAction(
        _ command: String,
        tone: TerminalConsoleEntry.Tone = .cmd
    ) {
        pendingTerminalVerb = (command, Date())
        appendTerminalLine("$ \(command)", tone: tone)
    }

    private func appendTerminalLine(_ text: String, tone: TerminalConsoleEntry.Tone) {
        if terminalConsoleEntries.last?.text == text && terminalConsoleEntries.last?.tone == tone {
            return
        }
        terminalConsoleEntries.append(TerminalConsoleEntry(text: text, tone: tone))
        if terminalConsoleEntries.count > 6 {
            terminalConsoleEntries.removeFirst(terminalConsoleEntries.count - 6)
        }
    }

    private func syncTerminalTelemetry(with current: TerminalObservationSnapshot) {
        guard let previous = terminalPreviousSnapshot, previous.dayId == current.dayId else {
            terminalPreviousSnapshot = current
            terminalConsoleEntries = []
            switch current.status {
            case .completed:
                appendTerminalLine("$ focus.summary --verify", tone: .cmd)
                appendTerminalLine("[OK] done (\(current.completedCount)/\(current.completedCount))", tone: .ok)
                appendTerminalLine("* EXIT 0 // ALL DONE · CONGRATS!", tone: .congrats)
            case .execute:
                appendTerminalLine("> session \(current.dayId) [exec]", tone: .cmd)
                if let focus = current.focusTitle {
                    appendTerminalLine("> focus: \(focus)", tone: .ok)
                } else {
                    appendTerminalLine("> _ready", tone: .ok)
                }
            case .draft:
                appendTerminalLine("> session \(current.dayId) [draft]", tone: .cmd)
                appendTerminalLine("> queued: \(current.draftCount) items", tone: .ok)
            case .expired:
                appendTerminalLine("[ERR] \(current.dayId) · expired", tone: .warn)
            case .empty:
                appendTerminalLine("> session.active", tone: .cmd)
                appendTerminalLine("> _ready", tone: .ok)
            }
            return
        }

        terminalPreviousSnapshot = current

        let hasRecentDirectVerb: Bool = {
            guard let pending = pendingTerminalVerb else { return false }
            return Date().timeIntervalSince(pending.at) < 0.75
        }()

        if previous.selectedThemeRaw != current.selectedThemeRaw,
           current.selectedThemeRaw == WeekTheme.terminal.rawValue {
            appendTerminalLine("> attach tty0 // \(current.status.rawValue)", tone: .cmd)
            if current.status == .completed {
                appendTerminalLine("[OK] done (\(current.completedCount)/\(current.completedCount))", tone: .ok)
                appendTerminalLine("* EXIT 0 // ALL DONE · CONGRATS!", tone: .congrats)
            } else if let focus = current.focusTitle {
                appendTerminalLine("> focus: \(focus)", tone: .ok)
            }
            return
        }

        if current.status == .completed && previous.status != .completed {
            if !hasRecentDirectVerb {
                let title = previous.focusTitle ?? "task"
                appendTerminalLine("[OK] done \"\(title)\"", tone: .ok)
            }
            appendTerminalLine("* EXIT 0 // ALL DONE · CONGRATS!", tone: .congrats)
            return
        }

        if current.completedCount > previous.completedCount {
            if !hasRecentDirectVerb {
                let title = previous.focusTitle ?? "task"
                appendTerminalLine("[OK] done \"\(title)\"", tone: .ok)
            }
            if let nextFocus = current.focusTitle {
                appendTerminalLine("> next: \(nextFocus)", tone: .cmd)
            }
            return
        }

        if previous.status == .draft && current.status == .execute {
            appendTerminalLine("$ exec start", tone: .cmd)
            if let focus = current.focusTitle {
                appendTerminalLine("[OK] focus: \(focus)", tone: .ok)
            }
            return
        }

        if current.status == .expired && previous.status != .expired {
            appendTerminalLine("[ERR] killtime reached · expired", tone: .warn)
            return
        }

        if current.focusTaskId != previous.focusTaskId {
            if let focus = current.focusTitle {
                appendTerminalLine("> focus -> \(focus)", tone: .ok)
            } else {
                appendTerminalLine("> focus cleared", tone: .cmd)
            }
            return
        }

        if current.executionModeRaw != previous.executionModeRaw {
            let label = current.executionModeRaw == ExecutionMode.flexible.rawValue ? "flex" : "strict"
            appendTerminalLine("$ mode -> [\(label)]", tone: .ok)
        }

        if current.killTimeHour != previous.killTimeHour || current.killTimeMinute != previous.killTimeMinute {
            let formatted = String(format: "%02d:%02d", current.killTimeHour, current.killTimeMinute)
            appendTerminalLine("$ killtime -> \(formatted)", tone: .ok)
        }

        if current.draftCount != previous.draftCount || current.frozenCount != previous.frozenCount {
            if !hasRecentDirectVerb {
                if current.status == .draft {
                    appendTerminalLine("$ draft.sync [\(current.draftCount) items]", tone: .cmd)
                } else {
                    appendTerminalLine("$ queue [\(current.frozenCount) frozen]", tone: .cmd)
                }
            }
        }

        if current.queueSortStrategyRaw != previous.queueSortStrategyRaw {
            appendTerminalLine("$ sort -> \(current.queueSortStrategyRaw)", tone: .cmd)
        }

        if current.queueCompactGrouped != previous.queueCompactGrouped {
            appendTerminalLine("$ layout -> \(current.queueCompactGrouped ? "grouped" : "flat")", tone: .cmd)
        }

        if current.isDraftZoneUnlocked != previous.isDraftZoneUnlocked {
            appendTerminalLine("$ draft.lock -> \(current.isDraftZoneUnlocked ? "open" : "locked")", tone: .cmd)
        }

        if current.focusReminderArmed != previous.focusReminderArmed ||
            (current.focusReminderArmed && current.focusReminderMinutes != previous.focusReminderMinutes) {
            appendTerminalLine(
                current.focusReminderArmed
                    ? "$ timer --armed \(current.focusReminderMinutes)m"
                    : "$ timer --off",
                tone: .cmd
            )
        }

        if current.selectedSection != previous.selectedSection {
            appendTerminalLine(current.selectedSection == .week ? "$ cd ~/week" : "$ cd ~/today", tone: .cmd)
        }
    }

    private func formatDate(_ dayId: String) -> String {
        guard let date = Self.dayIDFormatter.date(from: dayId) else { return dayId }
        return Self.longDateFormatter.string(from: date)
    }
    
    private func formatTime(_ date: Date) -> String {
        Self.timeFormatter.string(from: date)
    }

    private var postponeConfirmMessage: String {
        guard let request = pendingPostponeRequest else { return "确认后移该任务？" }
        return "确认将「\(request.taskTitle)」后移到 \(formatPostponeDate(request.targetDate)) 吗？"
    }

    private var postponeCreateWeekConfirmMessage: String {
        guard let preview = pendingPostponePreview else {
            return "目标周尚未创建，确认后会自动创建并完成任务后移。"
        }
        return "将创建 \(preview.targetWeekId) 后把任务移动到 \(formatPostponeDate(preview.targetDate))。是否继续？"
    }

    private func stagePostponeRequest(for task: TaskItem, targetDate: Date) {
        taskForPostpone = nil
        pendingPostponeRequest = PendingPostponeRequest(
            taskID: task.id,
            taskTitle: task.title,
            targetDate: targetDate.startOfDay
        )
        showingPostponeConfirm = true
    }

    private func confirmPostponeRequest(viewModel: TodayViewModel) {
        guard let request = pendingPostponeRequest else { return }
        do {
            let preview = try viewModel.previewPostpone(
                taskID: request.taskID,
                taskTitle: request.taskTitle,
                targetDate: request.targetDate
            )
            pendingPostponePreview = preview
            if preview.requiresWeekCreation {
                showingPostponeWeekCreationConfirm = true
            } else {
                _ = try viewModel.commitPostpone(preview, allowWeekCreation: false)
                clearPendingPostponeContext()
            }
        } catch {
            errorMessage = error.localizedDescription
            clearPendingPostponeContext()
        }
    }

    private func confirmPostponeWithWeekCreation(viewModel: TodayViewModel) {
        guard let preview = pendingPostponePreview else { return }
        do {
            _ = try viewModel.commitPostpone(preview, allowWeekCreation: true)
            clearPendingPostponeContext()
        } catch {
            errorMessage = error.localizedDescription
            clearPendingPostponeContext()
        }
    }

    private func clearPendingPostponeContext() {
        showingPostponeConfirm = false
        showingPostponeWeekCreationConfirm = false
        taskForPostpone = nil
        pendingPostponeRequest = nil
        pendingPostponePreview = nil
    }

    private func formatPostponeDate(_ date: Date) -> String {
        Self.postponeDateFormatter.string(from: date)
    }

    private var todayKillTimeConfirmTitle: String {
        switch killTimeConfirmation?.mode {
        case .normal:
            return "确认修改截止时间"
        case .immediateExpire(_):
            return "新时间会导致今日任务立即过期"
        case nil:
            return "确认修改截止时间"
        }
    }

    private var todayKillTimeConfirmMessage: String {
        switch killTimeConfirmation?.mode {
        case .normal:
            return "确认后将更新今日截止时间。"
        case .immediateExpire(let expiredCount):
            return "确认后今日未完成内容将立即过期（\(expiredCount) 项）。"
        case nil:
            return "确认后将更新今日截止时间。"
        }
    }

    private func applyTodayKillTime(_ confirmation: KillTimeConfirmationSnapshot, viewModel: TodayViewModel) {
        let draft = confirmation.draft
        do {
            switch confirmation.mode {
            case .normal:
                try viewModel.changeKillTime(
                    hour: draft.proposedHour,
                    minute: draft.proposedMinute,
                    expectedDayId: draft.dayId,
                    expectedHour: draft.baseHour,
                    expectedMinute: draft.baseMinute,
                    allowImmediateExpire: false,
                    confirmedExpiredCount: nil
                )
            case .immediateExpire(let expiredCount):
                try viewModel.changeKillTime(
                    hour: draft.proposedHour,
                    minute: draft.proposedMinute,
                    expectedDayId: draft.dayId,
                    expectedHour: draft.baseHour,
                    expectedMinute: draft.baseMinute,
                    allowImmediateExpire: true,
                    confirmedExpiredCount: expiredCount
                )
            }
            clearKillTimeEditing()
        } catch let error as WeekyiiError {
            switch error {
            case .killTimeImmediateExpireConfirmationRequired(_), .killTimeImmediateExpireImpactChanged(_):
                killTimeConfirmation = nil
            case .killTimePreviewOutdated, .cannotEditStartedDay:
                clearKillTimeEditing()
            default:
                killTimeConfirmation = nil
            }
            errorMessage = error.localizedDescription
        } catch {
            killTimeConfirmation = nil
            errorMessage = error.localizedDescription
        }
    }

    private func validKillTimeEditDraft(for day: DayModel) -> KillTimeEditDraft? {
        guard let draft = killTimeEditDraft, draft.isValid(for: day) else { return nil }
        return draft
    }

    private func updateKillTimePreview(hour: Int, minute: Int, for day: DayModel) {
        guard (day.status == .draft || day.status == .execute),
              (0...23).contains(hour), (0...59).contains(minute) else {
            clearKillTimeEditing()
            return
        }

        let current = validKillTimeEditDraft(for: day)
        let draft = KillTimeEditDraft(
            dayId: day.dayId,
            baseHour: current?.baseHour ?? day.killTimeHour,
            baseMinute: current?.baseMinute ?? day.killTimeMinute,
            proposedHour: hour,
            proposedMinute: minute
        )
        killTimeConfirmation = nil
        killTimeEditDraft = draft.hasChanges ? draft : nil
    }

    private func invalidateKillTimeEditingIfNeeded(for day: DayModel?) {
        guard let day, let draft = killTimeEditDraft, draft.isValid(for: day) else {
            clearKillTimeEditing()
            return
        }
        if let confirmation = killTimeConfirmation, !confirmation.draft.isValid(for: day) {
            killTimeConfirmation = nil
        }
    }

    private func clearKillTimeEditing() {
        killTimeEditDraft = nil
        killTimeConfirmation = nil
    }

    @ViewBuilder
    private func startFlowSheet(viewModel: TodayViewModel) -> some View {
        let day = viewModel.today
        let draftCount = day?.sortedDraftTasks.count ?? 0
        let killTimeHour = day?.killTimeHour ?? 20
        let killTimeMinute = day?.killTimeMinute ?? 0
        let killTimeText = String(format: "%02d:%02d", killTimeHour, killTimeMinute)

        VStack(spacing: WeekSpacing.md) {
            if userSettings.startRitualEnabled {
                startFlowStepIndicator
                    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: startFlowCoordinator.step)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
            }

            if startFlowCoordinator.step == .warning {
                StartFlowWarningStepView(
                    draftCount: draftCount,
                    killTimeText: killTimeText,
                    showsRitualNext: userSettings.startRitualEnabled,
                    onCancel: {
                        startFlowStamp = nil
                        startFlowDetent = .fraction(0.5)
                        startFlowCoordinator.cancel()
                    },
                    onContinue: {
                        // When the start-day ritual is switched off, confirming the
                        // warning starts the day immediately instead of showing a stamp.
                        guard userSettings.startRitualEnabled else {
                            do {
                                try viewModel.startDay()
                                startFlowStamp = nil
                                startFlowDetent = .fraction(0.5)
                                startFlowCoordinator.cancel()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                            return
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        startFlowStamp = viewModel.pickStartRitualStamp()
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                            startFlowCoordinator.chooseDirectEnter()
                            startFlowDetent = .fraction(0.62)
                        }
                    }
                )
                .transition(.asymmetric(
                    insertion: .opacity,
                    removal: .opacity.combined(with: .offset(x: -24))
                ))
            } else {
                StartFlowRitualStepView(
                    stamp: startFlowStamp,
                    onConfirm: {
                        do {
                            try viewModel.startDay()
                            startFlowStamp = nil
                            startFlowDetent = .fraction(0.5)
                            startFlowCoordinator.cancel()
                            return true
                        } catch {
                            errorMessage = error.localizedDescription
                            return false
                        }
                    }
                )
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(x: 24)),
                    removal: .opacity
                ))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, WeekSpacing.lg)
        .padding(.top, WeekSpacing.lg)
        .padding(.bottom, WeekSpacing.base)
        .weekSceneBackground(.meridianDome)
    }

    @ViewBuilder
    private var startFlowStepIndicator: some View {
        let isStep2 = startFlowCoordinator.step == .ritual
        switch userSettings.selectedTheme {
        case .quenya:
            let gold = Color.dynamic(lightHex: "#80602E", darkHex: "#DBB66D")
            HStack(spacing: 8) {
                Rectangle().fill(gold.opacity(0.85)).frame(width: 44, height: 1.5)
                Rectangle().fill(gold).frame(width: 6, height: 6).rotationEffect(.degrees(45))
                Rectangle().fill(isStep2 ? gold.opacity(0.85) : gold.opacity(0.24)).frame(width: 44, height: 1.5)
            }
        case .astrolabe:
            let brass = Color.dynamic(lightHex: "#B57D28", darkHex: "#E5B968")
            HStack(spacing: 8) {
                Rectangle().fill(brass.opacity(0.85)).frame(width: 38, height: 1.2)
                AstrolabeGlyphView(glyph: .northStar)
                    .foregroundStyle(brass)
                    .frame(width: 13, height: 13)
                Rectangle().fill(isStep2 ? brass.opacity(0.85) : brass.opacity(0.24)).frame(width: 38, height: 1.2)
            }
        case .cat:
            HStack(spacing: 8) {
                Circle().fill(Color.weekyiiPrimary).frame(width: 7, height: 7)
                CatGlyphView(glyph: .paw)
                    .foregroundStyle(Color.weekyiiPrimary.opacity(isStep2 ? 0.95 : 0.45))
                    .frame(width: 14, height: 14)
                Circle().fill(isStep2 ? Color.weekyiiPrimary : Color.weekyiiPrimary.opacity(0.25)).frame(width: 7, height: 7)
            }
        case .brutal:
            let ink = Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
            HStack(spacing: 6) {
                Rectangle().fill(ink).frame(width: 28, height: 6)
                Rectangle()
                    .fill(isStep2 ? Color(hex: "#FFD43B") : .clear)
                    .frame(width: 28, height: 6)
                    .overlay(Rectangle().strokeBorder(ink, lineWidth: 1.5))
            }
        case .neon:
            HStack(spacing: 8) {
                Capsule()
                    .fill(Color(hex: "#FF4DA6"))
                    .frame(width: 36, height: 3.5)
                    .shadow(color: Color(hex: "#FF4DA6").opacity(0.75), radius: 4)
                Capsule()
                    .fill(isStep2 ? Color(hex: "#00F0FF") : Color(hex: "#00F0FF").opacity(0.22))
                    .frame(width: 36, height: 3.5)
                    .shadow(color: isStep2 ? Color(hex: "#00F0FF").opacity(0.75) : .clear, radius: 4)
            }
        case .paper:
            let red = Color.dynamic(lightHex: "#B23A2E", darkHex: "#E0705F")
            HStack(spacing: 8) {
                Rectangle().fill(red.opacity(0.65)).frame(width: 32, height: 1)
                Text("✦")
                    .font(.system(size: 10))
                    .foregroundStyle(red)
                Rectangle().fill(isStep2 ? red.opacity(0.65) : red.opacity(0.20)).frame(width: 32, height: 1)
            }
        case .terminal:
            let green = Color.dynamic(lightHex: "#1B7F3B", darkHex: "#33FF66")
            Text(isStep2 ? "[ STEP 2 / 2 · SEAL ]" : "[ STEP 1 / 2 · INIT ]")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(green)
        default:
            HStack(spacing: 8) {
                Capsule().fill(Color.weekyiiPrimary).frame(width: 36, height: 3.5)
                Capsule().fill(isStep2 ? Color.weekyiiPrimary : Color.weekyiiPrimary.opacity(0.22)).frame(width: 36, height: 3.5)
            }
        }
    }

    @ViewBuilder
    private var todaySceneBackground: some View {
        ZStack {
            Color.backgroundPrimary
            ThemeSceneBackdropCanvas(
                backdrop: userSettings.selectedTheme.skin.sceneBackdrop,
                variant: .meridianDome,
                animationsActive: animationsActive
            )
            .transition(.opacity)
        }
        .ignoresSafeArea()
    }
    
}

private struct TodayWeekSwitcher<TodayContent: View, WeekContent: View>: View {
    @Binding var selectedSection: TodaySection
    let isPagingEnabled: Bool
    let todayContent: TodayContent
    let weekContent: WeekContent

    @GestureState private var dragTranslation: CGFloat = 0
    @GestureState private var isDragging = false

    init(
        selectedSection: Binding<TodaySection>,
        isPagingEnabled: Bool = true,
        @ViewBuilder todayContent: () -> TodayContent,
        @ViewBuilder weekContent: () -> WeekContent
    ) {
        self._selectedSection = selectedSection
        self.isPagingEnabled = isPagingEnabled
        self.todayContent = todayContent()
        self.weekContent = weekContent()
    }

    var body: some View {
        VStack(spacing: 0) {
            // 胶囊切换器 - 独立于 GeometryReader
            SectionToggleView(
                progress: selectedSection == .today ? 0 : 1,
                selectedSection: selectedSection,
                onSelect: { target in
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selectedSection = target
                    }
                }
            )
            .padding(.horizontal, WeekSpacing.base)
            .padding(.top, WeekSpacing.sm)
            .padding(.bottom, WeekSpacing.md)
            
            // 内容页面 - 使用 GeometryReader 测量宽度
            GeometryReader { geometry in
                let width = geometry.size.width
                let baseOffset = -CGFloat(selectedIndex) * width
                let rawOffset = baseOffset + dragTranslation
                let clampedOffset = min(0, max(rawOffset, -width))

                HStack(spacing: 0) {
                    todayContent
                        .frame(width: width)
                    weekContent
                        .frame(width: width)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .offset(x: clampedOffset)
                .clipped()
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selectedSection)
                .transaction { transaction in
                    if isDragging {
                        transaction.animation = nil
                    }
                }
                .simultaneousGesture(dragGesture(width: width))
            }
        }
    }

    private var selectedIndex: Int {
        selectedSection == .today ? 0 : 1
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($dragTranslation) { value, state, _ in
                guard isPagingEnabled else { return }
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                state = value.translation.width
            }
            .updating($isDragging) { value, state, _ in
                guard isPagingEnabled else { return }
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                state = true
            }
            .onEnded { value in
                guard isPagingEnabled else { return }
                let baseOffset = -CGFloat(selectedIndex) * width
                let predictedOffset = baseOffset + value.predictedEndTranslation.width
                let clamped = min(0, max(predictedOffset, -width))
                let predictedProgress = max(0, min(-clamped / max(width, 1), 1))
                let target: TodaySection = predictedProgress > 0.5 ? .week : .today
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    selectedSection = target
                }
            }
    }
}

private struct StartFlowWarningStepView: View {
    let draftCount: Int
    let killTimeText: String
    let showsRitualNext: Bool
    let onCancel: () -> Void
    let onContinue: () -> Void

    @EnvironmentObject private var settings: UserSettings
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    private var theme: WeekTheme { settings.selectedTheme }

    private var buttonRadius: CGFloat {
        switch theme {
        case .terminal: return 0
        case .brutal: return 4
        case .paper: return 3
        case .quenya: return 12
        case .astrolabe: return 14
        case .celadon: return 14
        default: return 99
        }
    }

    var body: some View {
        let isQuenya = theme == .quenya
        let quenyaGold = Color.dynamic(lightHex: "#80602E", darkHex: "#DBB66D")
        let quenyaEmber = Color.dynamic(lightHex: "#B54A1C", darkHex: "#E88B44")

        VStack(spacing: WeekSpacing.base) {
            step1Header(quenyaGold: quenyaGold, quenyaEmber: quenyaEmber)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("开始任务流头部信息")
                .accessibilityIdentifier("startFlowSheetHeader")

            // Unified dual-column oath card
            HStack(spacing: 0) {
                oathMetricColumn(
                    icon: "checklist",
                    lotrGlyph: .quill,
                    catGlyph: .paw,
                    label: theme == .terminal ? "TASKS" : "草稿任务",
                    value: theme == .terminal ? "\(draftCount)" : "\(draftCount) 项",
                    valueColor: .textPrimary
                )

                oathCardDivider(quenyaGold: quenyaGold)

                oathMetricColumn(
                    icon: "clock.fill",
                    lotrGlyph: .hourglass,
                    catGlyph: .alarm,
                    label: theme == .terminal ? "KILL_AT" : "截止时间",
                    value: killTimeText,
                    valueColor: .weekyiiPrimary
                )
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .modifier(StartFlowCardSurface(theme: theme, isHeroRitual: isQuenya || theme == .neon || theme == .brutal))

            // Restrained oath commitment notice
            HStack(alignment: .center, spacing: 10) {
                oathNoticeIcon(quenyaEmber: quenyaEmber)

                Text(theme == .terminal
                     ? "WARN: irreversible after exec; unfinished items expire at kill_time."
                     : "开启后不可撤回，截止时间未完成项将被过期遗忘。")
                    .font(.system(size: 12, weight: .medium, design: theme == .terminal ? .monospaced : skin.typography.bodyDesign))
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                (isQuenya ? quenyaEmber : Color.weekyiiPrimary).opacity(colorScheme == .dark ? 0.14 : 0.08),
                in: RoundedRectangle(cornerRadius: theme == .terminal ? 0 : (theme == .brutal ? 4 : 10), style: .continuous)
            )
            .overlay {
                if isQuenya {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(quenyaGold.opacity(0.28), lineWidth: 0.75)
                } else if theme == .brutal {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2"), lineWidth: 1.5)
                } else if theme == .terminal {
                    Rectangle().strokeBorder(Color.weekyiiPrimary.opacity(0.45), lineWidth: 1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("开始任务流风险提示")
            .accessibilityIdentifier("startFlowWarningCard")

            Spacer(minLength: 0)

            step1ActionButtons(quenyaGold: quenyaGold)
                .padding(.bottom, 4)
        }
    }

    @ViewBuilder
    private func step1Header(quenyaGold: Color, quenyaEmber: Color) -> some View {
        VStack(spacing: 7) {
            switch theme {
            case .quenya:
                ZStack {
                    Circle()
                        .strokeBorder(quenyaGold.opacity(0.32), lineWidth: 1)
                        .frame(width: 54, height: 54)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [quenyaEmber.opacity(0.20), quenyaGold.opacity(0.08), .clear],
                                center: .center,
                                startRadius: 4,
                                endRadius: 27
                            )
                        )
                        .frame(width: 54, height: 54)
                    LotrGlyphView(glyph: .ring)
                        .foregroundStyle(quenyaGold)
                        .frame(width: 28, height: 28)
                }
                Text("\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010} · SÍ")
                    .font(.custom("AlcarinTengwar-Regular", size: 12))
                    .foregroundStyle(quenyaGold.opacity(0.70))
                Text("立下今日之誓")
                    .font(.system(size: 21, weight: .bold, design: .serif))
                    .foregroundStyle(Color.textPrimary)

            case .astrolabe:
                let brass = Color.dynamic(lightHex: "#B57D28", darkHex: "#E5B968")
                ZStack {
                    Circle()
                        .strokeBorder(brass.opacity(0.45), lineWidth: 1)
                        .frame(width: 54, height: 54)
                    Circle()
                        .fill(Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.18 : 0.10))
                        .frame(width: 46, height: 46)
                    AstrolabeGlyphView(glyph: .armillary)
                        .foregroundStyle(Color.weekyiiPrimary)
                        .frame(width: 27, height: 27)
                }
                Text("CELESTIAL · MERIDIAN")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(brass)
                Text("校准今日星轨")
                    .font(.system(size: 21, weight: .semibold, design: .serif))
                    .foregroundStyle(Color.textPrimary)

            case .cat:
                ZStack {
                    Circle()
                        .fill(Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .frame(width: 52, height: 52)
                    CatGlyphView(glyph: .face)
                        .foregroundStyle(Color.weekyiiPrimary)
                        .frame(width: 28, height: 28)
                }
                Text("准备开工啦")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.textPrimary)

            case .brutal:
                Text("LOCK IN // TODAY")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(Color.dynamic(lightHex: "#FFD43B", darkHex: "#111111"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.dynamic(lightHex: "#111111", darkHex: "#FFD43B"))
                Text("开启今日任务流")
                    .font(.system(size: 23, weight: .black))
                    .foregroundStyle(Color.textPrimary)

            case .neon:
                ZStack {
                    Circle()
                        .strokeBorder(
                            LinearGradient(colors: [Color(hex: "#FF4DA6"), Color(hex: "#00F0FF")], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1.5
                        )
                        .frame(width: 50, height: 50)
                        .shadow(color: Color(hex: "#00F0FF").opacity(0.45), radius: 8)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color(hex: "#00F0FF"))
                }
                Text("SYSTEM // LAUNCH SEQUENCE")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Color(hex: "#FF85C2"))
                Text("开启今日任务流")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(Color.textPrimary)

            case .paper:
                let red = Color.dynamic(lightHex: "#B23A2E", darkHex: "#E0705F")
                ZStack {
                    Circle()
                        .strokeBorder(red.opacity(0.65), lineWidth: 1.2)
                        .frame(width: 46, height: 46)
                    Image(systemName: "seal")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(red)
                }
                Text("今日手账启封")
                    .font(.system(size: 21, weight: .semibold, design: .serif))
                    .foregroundStyle(Color.textPrimary)

            case .terminal:
                HStack(spacing: 6) {
                    Text("> weekyii today start")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.weekyiiPrimary)
                    Rectangle()
                        .fill(Color.weekyiiPrimary)
                        .frame(width: 8, height: 16)
                }
                .padding(.top, 4)

            default:
                ZStack {
                    Circle()
                        .fill(Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.20 : 0.12))
                        .frame(width: 48, height: 48)
                    Image(systemName: "seal.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.weekyiiPrimary)
                }
                Text("开启今日任务流")
                    .font(.system(size: 21, weight: .bold, design: skin.typography.titleDesign))
                    .foregroundStyle(Color.textPrimary)
            }

            Text(theme == .terminal ? "// tasks execute sequentially until done or kill_time" : "按序专注推进，直至完成或抵达截止时间。")
                .font(.system(size: theme == .terminal ? 12 : 14, weight: .regular, design: theme == .terminal ? .monospaced : skin.typography.bodyDesign))
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private func oathCardDivider(quenyaGold: Color) -> some View {
        switch theme {
        case .quenya:
            VStack(spacing: 4) {
                Rectangle().fill(quenyaGold.opacity(0.32)).frame(width: 0.75, height: 18)
                Rectangle().fill(quenyaGold.opacity(0.75)).frame(width: 5, height: 5).rotationEffect(.degrees(45))
                Rectangle().fill(quenyaGold.opacity(0.32)).frame(width: 0.75, height: 18)
            }
        case .astrolabe:
            let brass = Color.dynamic(lightHex: "#B57D28", darkHex: "#E5B968")
            VStack(spacing: 4) {
                Rectangle().fill(brass.opacity(0.32)).frame(width: 0.8, height: 16)
                AstrolabeGlyphView(glyph: .northStar)
                    .foregroundStyle(brass.opacity(0.85))
                    .frame(width: 9, height: 9)
                Rectangle().fill(brass.opacity(0.32)).frame(width: 0.8, height: 16)
            }
        case .cat:
            VStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { _ in
                    Circle().fill(Color.weekyiiPrimary.opacity(0.32)).frame(width: 3, height: 3)
                }
            }
        case .brutal:
            Rectangle().fill(Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")).frame(width: 2, height: 44)
        case .neon:
            Rectangle()
                .fill(LinearGradient(colors: [Color(hex: "#FF4DA6"), Color(hex: "#00F0FF")], startPoint: .top, endPoint: .bottom))
                .frame(width: 1, height: 42)
        default:
            Rectangle()
                .fill(Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.24 : 0.16))
                .frame(width: 1, height: 42)
        }
    }

    @ViewBuilder
    private func oathNoticeIcon(quenyaEmber: Color) -> some View {
        switch theme {
        case .quenya:
            LotrGlyphView(glyph: .beacon).foregroundStyle(quenyaEmber).frame(width: 17, height: 17)
        case .astrolabe:
            AstrolabeGlyphView(glyph: .sundial).foregroundStyle(Color.weekyiiPrimary).frame(width: 16, height: 16)
        case .cat:
            CatGlyphView(glyph: .bell).foregroundStyle(Color.weekyiiPrimary).frame(width: 16, height: 16)
        case .terminal:
            Text("[!]")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.weekyiiPrimary)
        default:
            Image(systemName: "lock.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.weekyiiPrimary.opacity(0.85))
        }
    }

    private func step1ActionButtons(quenyaGold: Color) -> some View {
        let isQuenya = theme == .quenya
        let isBrutal = theme == .brutal
        let isTerminal = theme == .terminal
        let cancelTitle = isTerminal ? "[ CANCEL ]" : "我再想想"
        let nextTitle: String = {
            if !showsRitualNext { return isTerminal ? "[ START ]" : "开启今日" }
            switch theme {
            case .quenya: return "步入誓约"
            case .astrolabe: return "校准星轨"
            case .cat: return "准备出发"
            case .brutal: return "NEXT"
            case .neon: return "INITIALIZE"
            case .paper: return "启封继续"
            case .celadon: return "温瓷启程"
            case .terminal: return "[ NEXT -> ]"
            default: return "继续"
            }
        }()

        return HStack(spacing: WeekSpacing.md) {
            Button(action: onCancel) {
                Text(cancelTitle)
                    .font(.system(size: 15, weight: isBrutal ? .black : .semibold, design: isTerminal ? .monospaced : (isQuenya || theme == .paper ? .serif : skin.typography.bodyDesign)))
                    .foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        Color.backgroundSecondary,
                        in: RoundedRectangle(cornerRadius: buttonRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: buttonRadius, style: .continuous)
                            .strokeBorder(
                                isBrutal
                                    ? Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
                                    : (isQuenya ? quenyaGold.opacity(0.55) : Color.weekyiiPrimary.opacity(0.35)),
                                lineWidth: isBrutal ? 2 : 1.1
                            )
                    }
            }
            .buttonStyle(ScaleButtonStyle())
            .accessibilityIdentifier("startFlowSecondaryButton")

            Button(action: onContinue) {
                HStack(spacing: 6) {
                    Text(nextTitle)
                    if showsRitualNext && !isTerminal {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .bold))
                    }
                }
                .font(.system(size: 15, weight: isBrutal ? .black : .semibold, design: isTerminal ? .monospaced : (isQuenya || theme == .paper ? .serif : skin.typography.bodyDesign)))
                .foregroundStyle(
                    isQuenya
                        ? Color(hex: "#F8EEDB")
                        : (isBrutal ? Color(hex: "#FFD43B") : Color.weekyiiOnPrimary)
                )
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background {
                    let btnShape = RoundedRectangle(cornerRadius: buttonRadius, style: .continuous)
                    if isQuenya {
                        btnShape.fill(LinearGradient(colors: [Color(hex: "#493D2B"), Color(hex: "#2E2319")], startPoint: .top, endPoint: .bottom))
                    } else if isBrutal {
                        btnShape.fill(Color(hex: "#111111"))
                    } else {
                        btnShape.fill(Color.weekyiiGradient)
                    }
                }
                .overlay {
                    if isBrutal {
                        RoundedRectangle(cornerRadius: buttonRadius, style: .continuous)
                            .strokeBorder(Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2"), lineWidth: 2)
                    } else if isQuenya {
                        RoundedRectangle(cornerRadius: buttonRadius, style: .continuous)
                            .strokeBorder(quenyaGold.opacity(0.85), lineWidth: 1.2)
                    }
                }
                .shadow(
                    color: isBrutal ? Color.dynamic(lightHex: "#111111", darkHex: "#2B50FF") : Color.weekyiiPrimary.opacity(0.28),
                    radius: isBrutal ? 0 : 10,
                    x: isBrutal ? 3 : 0,
                    y: isBrutal ? 3 : 4
                )
            }
            .buttonStyle(ScaleButtonStyle())
            .accessibilityIdentifier("startFlowPrimaryButton")
        }
    }

    private func oathMetricColumn(
        icon: String,
        lotrGlyph: LotrGlyph,
        catGlyph: CatGlyph,
        label: String,
        value: String,
        valueColor: Color
    ) -> some View {
        let isQuenya = theme == .quenya
        return VStack(spacing: 6) {
            HStack(spacing: 5) {
                if isQuenya {
                    LotrGlyphView(glyph: lotrGlyph)
                        .foregroundStyle(Color.weekyiiPrimary)
                        .frame(width: 14, height: 14)
                } else if theme == .cat {
                    CatGlyphView(glyph: catGlyph)
                        .foregroundStyle(Color.weekyiiPrimary)
                        .frame(width: 14, height: 14)
                } else if theme == .astrolabe {
                    AstrolabeGlyphView(glyph: lotrGlyph == .hourglass ? .sundial : .northStar)
                        .foregroundStyle(Color.weekyiiPrimary)
                        .frame(width: 14, height: 14)
                } else if theme != .terminal {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.weekyiiPrimary.opacity(0.85))
                }
                Text(label)
                    .font(.system(size: 12, weight: .medium, design: theme == .terminal ? .monospaced : skin.typography.bodyDesign))
                    .foregroundStyle(Color.textSecondary)
            }
            Text(value)
                .font(
                    isQuenya
                        ? .custom("Cinzel", size: 22).weight(.bold)
                        : (theme == .terminal
                            ? .system(size: 22, weight: .bold, design: .monospaced)
                            : .system(size: 24, weight: theme == .brutal ? .black : .bold, design: skin.typography.bodyDesign))
                )
                .foregroundStyle(valueColor)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StartFlowRitualStepView: View {
    let stamp: MindStampItem?
    let onConfirm: () -> Bool

    @EnvironmentObject private var settings: UserSettings
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardRevealed = false

    private var theme: WeekTheme { settings.selectedTheme }

    private var quoteText: String? {
        guard let stamp else { return nil }
        let trimmed = stamp.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var contentText: String {
        if let quoteText {
            return quoteText
        }
        return "给自己一个清晰而坚定的开始。"
    }

    var body: some View {
        VStack(spacing: WeekSpacing.md) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: WeekSpacing.md) {
                    // Centered Ceremonial Mind Stamp Oath Card
                    VStack(alignment: .leading, spacing: WeekSpacing.md) {
                        ritualCardHeader

                        if let blob = stamp?.imageBlob, let uiImage = UIImage(data: blob) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 128)
                                .clipShape(RoundedRectangle(cornerRadius: theme == .terminal ? 0 : max(WeekRadius.small, 10), style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: theme == .terminal ? 0 : max(WeekRadius.small, 10), style: .continuous)
                                        .strokeBorder(Color.weekyiiPrimary.opacity(0.22), lineWidth: 1)
                                }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            if theme != .terminal && theme != .brutal && theme != .neon {
                                Image(systemName: "quote.opening")
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundStyle(Color.weekyiiPrimary.opacity(0.38))
                                    .accessibilityHidden(true)
                            }

                            Text(contentText)
                                .font(ritualQuoteFont)
                                .foregroundStyle(quoteText == nil ? Color.textSecondary : Color.textPrimary)
                                .multilineTextAlignment(.leading)
                                .lineSpacing(6)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("startFlowRitualText")

                        HStack {
                            Spacer()
                            Text("把注意力收束到唯一入口")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color.textTertiary)
                                .tracking(theme == .quenya || theme == .neon ? 1.0 : 0.3)
                        }
                    }
                    .padding(.leading, theme == .paper ? WeekSpacing.lg + 8 : WeekSpacing.lg)
                    .padding(.trailing, WeekSpacing.lg)
                    .padding(.vertical, WeekSpacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modifier(StartFlowCardSurface(theme: theme, isHeroRitual: true))
                    .scaleEffect(cardRevealed ? 1.0 : 0.94)
                    .opacity(cardRevealed ? 1.0 : 0.0)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("呆胶布内容：\(contentText)")
                    .accessibilityIdentifier("startFlowRitualCard")
                }
                .padding(.vertical, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HoldToStartButton(theme: theme, onCompleted: onConfirm)
                .accessibilityIdentifier("startFlowPrimaryButton")
                .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if reduceMotion {
                cardRevealed = true
            } else {
                withAnimation(.spring(response: 0.50, dampingFraction: 0.80)) {
                    cardRevealed = true
                }
            }
        }
    }

    private var ritualQuoteFont: Font {
        switch theme {
        case .terminal:
            return .system(size: 18, weight: .medium, design: .monospaced)
        case .brutal:
            return .system(size: 21, weight: .black, design: .default)
        case .cat:
            return .system(size: 20, weight: .semibold, design: .rounded)
        case .quenya, .paper, .astrolabe:
            return .system(size: 21, weight: .medium, design: .serif)
        default:
            return .system(size: 20, weight: .semibold, design: skin.typography.titleDesign)
        }
    }

    @ViewBuilder
    private var ritualCardHeader: some View {
        switch theme {
        case .quenya:
            HStack {
                Label("今日呆胶布", systemImage: "bandage.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.weekyiiPrimary)
                Spacer()
                Text("\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010}")
                    .font(.custom("AlcarinTengwar-Regular", size: 13))
                    .foregroundStyle(Color.weekyiiPrimary.opacity(0.55))
            }
        case .astrolabe:
            HStack(spacing: 6) {
                AstrolabeGlyphView(glyph: .northStar)
                    .foregroundStyle(Color.weekyiiPrimary)
                    .frame(width: 14, height: 14)
                Text("今日呆胶布")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.weekyiiPrimary)
                Spacer()
                Text("MERIDIAN")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Color.accentOrange.opacity(0.80))
            }
        case .cat:
            HStack(spacing: 6) {
                CatGlyphView(glyph: .paw)
                    .foregroundStyle(Color.weekyiiPrimary)
                    .frame(width: 15, height: 15)
                Text("今日呆胶布")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.weekyiiPrimary)
                Spacer()
            }
        case .brutal:
            HStack {
                Text("OATH // TODAY")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(Color.dynamic(lightHex: "#FFD43B", darkHex: "#111111"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.dynamic(lightHex: "#111111", darkHex: "#FFD43B"))
                Spacer()
            }
        case .neon:
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(hex: "#FF4DA6"))
                    .frame(width: 6, height: 6)
                    .shadow(color: Color(hex: "#FF4DA6"), radius: 4)
                Text("LAUNCH_RITUAL // READY")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Color.weekyiiPrimary)
                Spacer()
            }
        case .terminal:
            HStack(spacing: 6) {
                Text("> weekyii today start --seal")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.weekyiiPrimary)
                Rectangle()
                    .fill(Color.weekyiiPrimary)
                    .frame(width: 6, height: 11)
                Spacer()
            }
        default:
            HStack(spacing: 6) {
                Image(systemName: "bandage.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text("今日呆胶布")
                    .font(.caption.weight(.semibold))
                Spacer()
            }
            .foregroundStyle(Color.weekyiiPrimary)
        }
    }
}

/// Ceremonial Hold-to-Start button: smoothly charges over 0.75s with progressive
/// tactile haptics (soft -> light -> medium -> heavy -> success) and dual-layer
/// high-contrast masked typography across all 15 themes.
private struct HoldToStartButton: View {
    let theme: WeekTheme
    let onCompleted: () -> Bool

    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    @State private var isPressing = false
    @State private var progress: CGFloat = 0
    @State private var didComplete = false
    @State private var lastHapticStage: Int = 0
    @State private var chargeTask: Task<Void, Never>?
    @State private var completionTask: Task<Void, Never>?

    private let holdDuration: TimeInterval = 0.75

    private var cornerRadius: CGFloat {
        switch theme {
        case .terminal: return 0
        case .brutal: return 4
        case .paper: return 3
        case .quenya: return 12
        case .astrolabe: return 14
        case .celadon: return 14
        default: return 99
        }
    }

    private var labelText: String {
        switch theme {
        case .quenya:
            if didComplete { return "誓约已成" }
            if isPressing { return "戒焰凝聚中…" }
            return "长按铸就今日"
        case .astrolabe:
            if didComplete { return "已入今日轨道" }
            if isPressing { return "浑仪校准中…" }
            return "长按校准星轨"
        case .cat:
            if didComplete { return "开工大吉！" }
            if isPressing { return "猫爪盖章中…" }
            return "长按盖下猫爪印"
        case .brutal:
            if didComplete { return "LOCKED IN!" }
            if isPressing { return "LOCKING..." }
            return "HOLD TO LOCK IN"
        case .neon:
            if didComplete { return "ONLINE" }
            if isPressing { return "SYNCHRONIZING..." }
            return "长按充能启动"
        case .paper:
            if didComplete { return "今日已启封" }
            if isPressing { return "印泥浸润中…" }
            return "长按钤印启封"
        case .celadon:
            if didComplete { return "窑火已起" }
            if isPressing { return "温瓷落定中…" }
            return "长按温瓷启程"
        case .terminal:
            let blocks = Int((progress * 8).rounded())
            let bar = String(repeating: "█", count: min(8, max(0, blocks)))
                + String(repeating: "░", count: max(0, 8 - min(8, max(0, blocks))))
            if didComplete { return "[ STARTED ]" }
            if isPressing { return "[\(bar)]" }
            return "[ HOLD TO EXEC ]"
        default:
            if didComplete { return "今日已开启" }
            if isPressing { return "蓄力开启中…" }
            return "长按开启今日"
        }
    }

    private var chargeGradient: LinearGradient {
        switch theme {
        case .quenya:
            return LinearGradient(
                colors: [Color(hex: "#B54516"), Color(hex: "#DE862F"), Color(hex: "#F2CC74")],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .astrolabe:
            return LinearGradient(
                colors: [Color(hex: "#163161"), Color(hex: "#285399"), Color(hex: "#B57D28")],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .celadon:
            return LinearGradient(
                colors: [Color(hex: "#184246"), Color(hex: "#2B696D"), Color(hex: "#DFB36B")],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .neon:
            return LinearGradient(
                colors: [Color(hex: "#FF4DA6"), Color(hex: "#00F0FF")],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .brutal:
            return LinearGradient(
                colors: [Color(hex: "#FFD43B"), Color(hex: "#FFD43B")],
                startPoint: .leading,
                endPoint: .trailing
            )
        default:
            return Color.weekyiiGradient
        }
    }

    private var idleLabelColor: Color {
        switch theme {
        case .quenya: return Color(hex: "#E9CA8D")
        case .brutal: return Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
        case .neon: return Color(hex: "#7DF5FF")
        default: return Color.weekyiiPrimary
        }
    }

    private var chargedLabelColor: Color {
        switch theme {
        case .quenya: return Color(hex: "#24160A")
        case .astrolabe: return Color(hex: "#FFFFFF")
        case .celadon: return Color(hex: "#FFFFFF")
        case .brutal: return Color(hex: "#111111")
        case .neon: return Color(hex: "#04121A")
        default: return Color.weekyiiOnPrimary
        }
    }

    private var helperHintText: String {
        if didComplete { return "祝你今天专注顺遂" }
        switch theme {
        case .quenya: return "长按铸戒，点亮今日誓约"
        case .astrolabe: return "长按转动浑仪，锁定今日航向"
        case .cat: return "按住盖上橘猫印章，开始今天"
        case .brutal: return "PRESS & HOLD TO COMMIT"
        case .neon: return "按住完成神经同步启动"
        case .paper: return "长按落印，启封今日书页"
        case .celadon: return "长按温瓷落定，开启今日青瓷一页"
        case .terminal: return "// hold 0.75s to commit today's queue"
        default: return "按住不放，完成今日启动仪式"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isQuenya = theme == .quenya
        let quenyaGold = Color.dynamic(lightHex: "#A78346", darkHex: "#DBB66D")

        VStack(spacing: 8) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let fillWidth = width * min(max(progress, 0), 1)

                ZStack {
                    // Base idle track
                    if isQuenya {
                        shape.fill(
                            LinearGradient(
                                colors: [Color(hex: "#3A2D21"), Color(hex: "#251B13")],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    } else if theme == .neon {
                        shape.fill(Color(hex: "#0E1426"))
                    } else if theme == .brutal {
                        shape.fill(Color.backgroundSecondary)
                    } else {
                        shape
                            .fill(Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    }

                    // Advancing luminous charge fill
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(chargeGradient)
                            .frame(width: fillWidth)
                        Spacer(minLength: 0)
                    }
                    .clipShape(shape)

                    // Quenya fiery Tengwar Ring-inscription illuminates as the fire charges!
                    if isQuenya {
                        Text("\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010} \u{E024}\u{E02C}\u{E044}\u{E022}\u{E040} \u{E022}\u{E02C}\u{E04C}\u{E011}\u{E046}\u{E010}\u{E051} \u{E02E}\u{E04A}\u{E011}\u{E046}\u{E00C}\u{E044}")
                            .font(.custom("AlcarinTengwar-Regular", size: 17))
                            .foregroundStyle(Color(hex: "#FFE7A8").opacity(0.16 + 0.34 * Double(progress)))
                            .lineLimit(1)
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: max(fillWidth, width * 0.25))
                            }
                            .allowsHitTesting(false)
                    }

                    // Idle-layer label (visible on unfilled portion)
                    buttonLabel(foreground: idleLabelColor)

                    // Charged-layer label (high-contrast text revealed strictly over the filled portion)
                    buttonLabel(foreground: chargedLabelColor)
                        .mask(alignment: .leading) {
                            Rectangle()
                                .frame(width: fillWidth)
                        }
                }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        theme == .brutal
                            ? Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
                            : (isQuenya
                                ? (isPressing ? Color(hex: "#F5C45E") : quenyaGold.opacity(0.85))
                                : (theme == .neon
                                    ? Color(hex: "#00F0FF").opacity(isPressing ? 1.0 : 0.70)
                                    : Color.weekyiiPrimary.opacity(isPressing ? 0.90 : 0.45))),
                        lineWidth: theme == .brutal ? 2.5 : 1.5
                    )
                }
                .shadow(
                    color: theme == .brutal
                        ? Color.dynamic(lightHex: "#111111", darkHex: "#2B50FF")
                        : (isQuenya
                            ? Color(hex: "#E87A24").opacity(isPressing ? 0.55 : 0.16)
                            : (theme == .neon
                                ? Color(hex: "#00F0FF").opacity(isPressing ? 0.58 : 0.24)
                                : Color.weekyiiPrimary.opacity(isPressing ? 0.38 : 0.12))),
                    radius: theme == .brutal ? 0 : (isPressing ? 18 : 8),
                    x: theme == .brutal ? (isPressing ? 2 : 4) : 0,
                    y: theme == .brutal ? (isPressing ? 2 : 4) : (isPressing ? 6 : 3)
                )
            }
            .frame(height: 56)
            .scaleEffect(didComplete ? 1.03 : (isPressing ? 0.975 : 1.0))
            .animation(.spring(response: 0.25, dampingFraction: 0.72), value: isPressing)
            .animation(.spring(response: 0.28, dampingFraction: 0.65), value: didComplete)
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !didComplete, !isPressing else { return }
                        beginCharge()
                    }
                    .onEnded { _ in
                        guard !didComplete else { return }
                        cancelCharge()
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("长按开启今日")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                triggerImmediateCompletion()
            }

            Text(helperHintText)
                .font(.system(size: 11, weight: .regular, design: theme == .terminal ? .monospaced : skin.typography.bodyDesign))
                .foregroundStyle(Color.textTertiary)
                .animation(.easeInOut(duration: 0.2), value: didComplete)
        }
        .onDisappear {
            chargeTask?.cancel()
            chargeTask = nil
            completionTask?.cancel()
            completionTask = nil
        }
    }

    private func buttonLabel(foreground: Color) -> some View {
        HStack(spacing: 8) {
            if theme == .quenya && !didComplete {
                LotrGlyphView(glyph: .ring)
                    .foregroundStyle(foreground)
                    .frame(width: 20, height: 20)
            } else if theme == .cat && !didComplete {
                CatGlyphView(glyph: .paw)
                    .foregroundStyle(foreground)
                    .frame(width: 19, height: 19)
            } else if theme == .astrolabe && !didComplete {
                AstrolabeGlyphView(glyph: .sunDisc)
                    .foregroundStyle(foreground)
                    .frame(width: 19, height: 19)
            } else if theme != .terminal {
                Image(systemName: didComplete ? "checkmark.circle.fill" : (isPressing ? "flame.fill" : "hand.tap.fill"))
                    .font(.system(size: 16, weight: .bold))
            }
            Text(labelText)
                .font(.system(size: 16, weight: theme == .brutal ? .black : .bold, design: theme == .terminal ? .monospaced : (theme == .quenya || theme == .paper ? .serif : skin.typography.bodyDesign)))
        }
        .foregroundStyle(foreground)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func beginCharge() {
        isPressing = true
        lastHapticStage = 0
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()

        chargeTask?.cancel()
        let startTime = Date()
        chargeTask = Task { @MainActor in
            while !Task.isCancelled {
                let elapsed = Date().timeIntervalSince(startTime)
                let nextProgress = min(CGFloat(elapsed / holdDuration), 1.0)
                progress = nextProgress

                let stage = Int(nextProgress * 4) // 1 at 25%, 2 at 50%, 3 at 75%
                if stage > lastHapticStage && stage < 4 {
                    lastHapticStage = stage
                    switch stage {
                    case 1: UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    case 2: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    case 3: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    default: break
                    }
                }

                if nextProgress >= 1.0 {
                    finishCharge()
                    return
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func cancelCharge() {
        chargeTask?.cancel()
        chargeTask = nil
        isPressing = false
        lastHapticStage = 0
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
            progress = 0
        }
    }

    private func finishCharge() {
        chargeTask?.cancel()
        chargeTask = nil
        completionTask?.cancel()
        didComplete = true
        isPressing = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        completionTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let succeeded = onCompleted()
            if !succeeded {
                didComplete = false
                withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                    progress = 0
                }
            }
        }
    }

    private func triggerImmediateCompletion() {
        guard !didComplete else { return }
        progress = 1.0
        finishCharge()
    }
}

/// Theme-aware surface used by both steps of the Start Flow so every free and
/// VIP theme keeps its own unmistakable material language.
private struct StartFlowCardSurface: ViewModifier {
    let theme: WeekTheme
    var isHeroRitual: Bool = false

    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        switch theme {
        case .quenya:
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            let gold = Color.dynamic(lightHex: "#A78346", darkHex: "#DBB66D")
            content
                .background {
                    ZStack {
                        shape.fill(Color.dynamic(lightHex: "#F7F1E5", darkHex: "#29201A"))
                        if isHeroRitual {
                            Image("QuenyaWhiteTree")
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(colorScheme == .dark ? Color.white : gold)
                                .opacity(0.065)
                                .frame(width: 90, height: 108)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                                .padding(14)
                        }
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(gold.opacity(0.68), lineWidth: 1.2) }
                .overlay {
                    if isHeroRitual {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(gold.opacity(0.30), lineWidth: 0.6)
                            .padding(5)
                            .allowsHitTesting(false)
                    }
                }
        case .brutal:
            let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
            let ink = Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
            let hardShadow = Color.dynamic(lightHex: "#111111", darkHex: "#2B50FF")
            content
                .background(Color.backgroundSecondary, in: shape)
                .clipShape(shape)
                .overlay { shape.strokeBorder(ink, lineWidth: 2.5) }
                .shadow(color: hardShadow, radius: 0, x: 4, y: 4)
        case .neon:
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            let cyan = Color(hex: "#00F0FF")
            let magenta = Color(hex: "#FF4DA6")
            content
                .background(Color.dynamic(lightHex: "#F4FBFD", darkHex: "#0E1426"), in: shape)
                .overlay {
                    if isHeroRitual {
                        CornerBracketsShape(inset: 9, arm: 12, radius: 3)
                            .stroke(cyan.opacity(0.5), lineWidth: 1.2)
                            .allowsHitTesting(false)
                    }
                }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(colors: [magenta, cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.5
                    )
                }
                .shadow(color: cyan.opacity(colorScheme == .dark ? 0.24 : 0.12), radius: 12)
        case .paper:
            let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
            let rule = Color.dynamic(lightHex: "#D6C9B4", darkHex: "#4A453D")
            let red = Color.dynamic(lightHex: "#B23A2E", darkHex: "#E0705F")
            content
                .background {
                    ZStack(alignment: .leading) {
                        shape.fill(Color.backgroundSecondary)
                        if isHeroRitual {
                            Rectangle()
                                .fill(red.opacity(0.55))
                                .frame(width: 1.2)
                                .padding(.leading, 16)
                        }
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(rule, lineWidth: 0.75) }
        case .terminal:
            let green = Color.dynamic(lightHex: "#1B7F3B", darkHex: "#33FF66")
            content
                .background(Color.dynamic(lightHex: "#F2F5F2", darkHex: "#05100A"))
                .overlay { Rectangle().strokeBorder(green.opacity(0.8), lineWidth: 1.2) }
        case .astrolabe:
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            let border = Color.dynamic(lightHex: "#C5CFE0", darkHex: "#2C3E63")
            let brass = Color.dynamic(lightHex: "#B57D28", darkHex: "#E5B968")
            content
                .background {
                    ZStack(alignment: .bottomTrailing) {
                        shape.fill(Color.dynamic(lightHex: "#FAFCFF", darkHex: "#111A2E"))
                        if isHeroRitual {
                            AstrolabeDegreeWatermark(color: brass.opacity(colorScheme == .dark ? 0.16 : 0.14))
                                .frame(width: 108, height: 108)
                                .offset(x: 18, y: 18)
                        }
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(isHeroRitual ? brass.opacity(0.55) : border, lineWidth: 1.1) }
                .overlay {
                    if isHeroRitual {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(brass.opacity(0.24), lineWidth: 0.65)
                            .padding(5)
                            .allowsHitTesting(false)
                    }
                }
        default:
            if let card = skin.card {
                content.themedSurface(card, tint: isHeroRitual && card.tintsWithAccent ? .weekyiiPrimary : nil, tintOpacity: 0.08)
            } else {
                let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                content
                    .background(Color.backgroundSecondary, in: shape)
                    .overlay {
                        if isHeroRitual {
                            shape.fill(
                                LinearGradient(
                                    colors: [Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.14 : 0.08), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                    }
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(
                            Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.24 : 0.16),
                            lineWidth: 0.85
                        )
                    }
                    .weekSoftShadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.05), radius: 12, y: 4)
            }
        }
    }
}
/// 高级 Segmented Control 样式的切换器
/// 两个标签始终可见，高亮胶囊在背后滑动，带渐变和玻璃质感
private struct SectionToggleView: View {
    let progress: CGFloat
    let selectedSection: TodaySection
    let onSelect: (TodaySection) -> Void
    @Environment(\.themeSkin) private var skin

    /// 魔戒 and 指环王 draw a flat book surface: no gloss, no inner shadow.
    private var isLotr: Bool { skin.drawsMiddleEarthGlyphs }
    private var isAngularSkin: Bool { (skin.card?.cornerRadius ?? 12) <= 6 }
    private var hardShadow: ThemeShadowSkin? {
        guard let shadow = skin.card?.shadow, shadow.radius == 0 else { return nil }
        return shadow
    }
    private var trackRadius: CGFloat {
        if isAngularSkin, let card = skin.card { return card.cornerRadius }
        return height / 2
    }
    private var indicatorRadius: CGFloat {
        if isAngularSkin, let card = skin.card { return max(0, card.cornerRadius - 1) }
        return (height - 6) / 2
    }
    private var trackShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: trackRadius, style: .continuous)
    }
    private var indicatorShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: indicatorRadius, style: .continuous)
    }

    private var indicatorColors: [Color] {
        if let gilded = skin.gildedFill {
            return [gilded.top.color, gilded.bottom.color]
        }
        if isAngularSkin {
            return [Color.weekyiiPrimary, Color.weekyiiPrimary]
        }
        return isLotr
            ? [Color.weekyiiPrimaryLight, Color.weekyiiPrimary]
            : [Color.weekyiiPrimary, Color.weekyiiPrimary.opacity(0.85)]
    }

    /// Ink on the selected half: the leather's own ink when the skin gilds it.
    private var selectedInk: Color {
        skin.gildedFill?.ink.color ?? .weekyiiOnPrimary
    }

    /// Gilt hairline inside the selected leather, or the classic soft rim.
    private var indicatorRim: Color {
        if let gilded = skin.gildedFill { return gilded.hairline.color }
        if isAngularSkin {
            return hardShadow != nil ? (skin.card?.border.color ?? Color.clear) : Color.clear
        }
        return isLotr ? Color.clear : Color.white.opacity(0.2)
    }
    
    private let height: CGFloat = 44
    
    var body: some View {
        HStack(spacing: 0) {
            // 今日 按钮
            Button {
                onSelect(.today)
            } label: {
                HStack(spacing: 6) {
                    ThemedSymbol(systemName: "sun.max.fill", size: 16)
                        .font(.system(size: 14, weight: .medium))
                    Text(String(localized: "tab.today"))
                        .font(.bodyMedium.weight(.semibold))
                }
                .foregroundColor(selectedSection == .today ? selectedInk : .textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("todaySectionTodayButton")
            
            // 本周 按钮
            Button {
                onSelect(.week)
            } label: {
                HStack(spacing: 6) {
                    ThemedSymbol(systemName: "calendar", size: 16)
                        .font(.system(size: 14, weight: .medium))
                    Text(String(localized: "tab.week"))
                        .font(.bodyMedium.weight(.semibold))
                }
                .foregroundColor(selectedSection == .week ? selectedInk : .textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("todaySectionWeekButton")
        }
        .background(
            GeometryReader { geo in
                let halfWidth = geo.size.width / 2
                let indicatorX = progress * halfWidth
                
                // 滑动的高亮块 - 带渐变（方角皮肤平铺主色）
                indicatorShape
                    .fill(
                        LinearGradient(
                            colors: indicatorColors,
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: halfWidth - 4, height: height - 6)
                    .offset(x: indicatorX + 2, y: 3)
                    // 顶部高光（魔戒与方角皮肤不加高光）
                    .overlay(
                        indicatorShape
                            .fill(
                                LinearGradient(
                                    colors: (isLotr || isAngularSkin) ? [Color.clear] : [
                                        Color.white.opacity(0.4),
                                        Color.white.opacity(0.1),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .frame(width: halfWidth - 4, height: height - 6)
                            .offset(x: indicatorX + 2, y: 3)
                    )
                    // 边框
                    .overlay(
                        indicatorShape
                            .strokeBorder(
                                indicatorRim,
                                lineWidth: skin.gildedFill != nil ? 1 : (hardShadow != nil ? 1.5 : (isLotr || isAngularSkin ? 0 : 0.5))
                            )
                            .frame(width: halfWidth - 4, height: height - 6)
                            .offset(x: indicatorX + 2, y: 3)
                    )
                    // 阴影
                    .weekSoftShadow(color: Color.weekyiiPrimary.opacity(0.4), radius: 8, x: 0, y: 4)
                    .weekSoftShadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 1)
            }
        )
        .background(
            // 底层背景轨道
            trackShape
                .fill(isLotr ? Color.backgroundTertiary : (isAngularSkin ? Color.backgroundSecondary : Color.backgroundSecondary.opacity(0.8)))
                .overlay(
                    Group {
                        if isAngularSkin, let card = skin.card {
                            trackShape.strokeBorder(card.border.color, lineWidth: min(card.borderWidth, 2))
                        } else {
                            trackShape
                                .strokeBorder(
                                    LinearGradient(
                                        colors: isLotr
                                            ? [Color.clear, Color.clear]
                                            : [
                                                Color.white.opacity(0.3),
                                                Color.white.opacity(0.1),
                                                Color.black.opacity(0.05)
                                            ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 1
                                )
                        }
                    }
                )
                // 内阴影模拟（方角与魔戒跳过）
                .overlay(
                    trackShape
                        .stroke(Color.black.opacity((isLotr || isAngularSkin) ? 0 : 0.08), lineWidth: 2)
                        .blur(radius: 2)
                        .mask(trackShape.fill(Color.black))
                        .offset(y: 1)
                )
        )
        .clipShape(trackShape)
        .background {
            if let hardShadow {
                trackShape
                    .fill(hardShadow.color.color)
                    .offset(x: min(hardShadow.x, 3), y: min(hardShadow.y, 3))
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: progress)
    }
}

private struct CatSunbeamBackground: View {
    let animationsActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var shouldAnimate: Bool { animationsActive && !reduceMotion }

    var body: some View {
        Group {
            if shouldAnimate {
                TimelineView(.animation(minimumInterval: 1.0 / 10.0)) { timeline in
                    scene(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                scene(time: 0)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func scene(time: TimeInterval) -> some View {
        // A slow swell, so the light feels like it moves with passing clouds.
        let swell = 0.85 + 0.15 * CGFloat(sin(time * 0.35))
        if colorScheme == .dark {
            nightRoom(swell: swell, time: time)
        } else {
            sunnyRoom(swell: swell)
        }
    }

    private func sunnyRoom(swell: CGFloat) -> some View {
        Canvas { context, size in
            let beam = Color(hex: "#FFF6E6")
            // Three bands of light, each a slanted strip entering from the top trailing edge.
            let bands: [(start: CGFloat, width: CGFloat, alpha: Double)] = [
                (0.50, 0.16, 0.85), (0.72, 0.09, 0.65), (0.86, 0.05, 0.5),
            ]
            let slant = size.height * 0.55
            for band in bands {
                let x0 = size.width * band.start
                let w = size.width * band.width
                var strip = Path()
                strip.move(to: CGPoint(x: x0, y: 0))
                strip.addLine(to: CGPoint(x: x0 + w, y: 0))
                strip.addLine(to: CGPoint(x: x0 + w - slant, y: size.height))
                strip.addLine(to: CGPoint(x: x0 - slant, y: size.height))
                strip.closeSubpath()
                context.fill(
                    strip,
                    with: .linearGradient(
                        Gradient(colors: [beam.opacity(band.alpha * Double(swell)), beam.opacity(0)]),
                        startPoint: CGPoint(x: x0, y: 0),
                        endPoint: CGPoint(x: x0 - slant * 0.7, y: size.height * 0.75)
                    )
                )
            }
        }
    }

    private func nightRoom(swell: CGFloat, time: TimeInterval) -> some View {
        ZStack {
            RadialGradient(
                colors: [Color(hex: "#F29A5E").opacity(0.16 * Double(swell)), Color(hex: "#F29A5E").opacity(0)],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 360
            )
            Canvas { context, size in
                var seed: UInt64 = 0xCA7_5EA7_57A2_2025
                func next() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat((seed >> 33) % 10_000) / 10_000
                }
                for index in 0..<22 {
                    let x = next() * size.width
                    // Stars stay in the upper part of the page, where the window is.
                    let y = next() * size.height * 0.45
                    let r = 0.6 + next() * 0.9
                    let twinkle = 0.55 + 0.45 * sin(time * 0.8 + Double(index))
                    let star = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                    context.fill(star, with: .color(Color(hex: "#F7E7C6").opacity(0.22 * twinkle)))
                }
            }
        }
    }
}

// MARK: - Expired Day Presentation

/// Outcome card shown once today has expired. It distinguishes a started day
/// that ran out of time from a planned day that was never started, reading
/// only persisted fields (`expiredCount`, `initiatedAt`, raw draft records).
private struct TodayExpiredOutcomeCard: View {
    let day: DayModel

    /// Same rule as the Past calendar's grey face.
    private var isNotStarted: Bool {
        day.expiredCount == 0 && day.initiatedAt == nil
    }

    private var failureKind: PastDayFailureKind {
        isNotStarted ? .notStarted : .unfinished
    }

    private var tint: Color {
        isNotStarted ? .textTertiary : .taskDDL
    }

    private var killTimeText: String {
        String(format: "%02d:%02d", day.killTimeHour, day.killTimeMinute)
    }

    /// Draft records survive expiry (hidden by `DayModel`'s terminal getters)
    /// until garbage collection, so today's planned count is still readable.
    private var plannedCount: Int {
        day.tasks.filter { $0.zone == .draft }.count
    }

    private var completedCount: Int { day.completedTasks.count }
    private var expiredCount: Int { day.expiredCount }

    private var completionPercent: Int {
        let total = completedCount + expiredCount
        guard total > 0 else { return 0 }
        return Int((Double(completedCount) / Double(total) * 100).rounded())
    }

    private var title: String {
        isNotStarted
            ? String(localized: "today.expired.not_started.title", defaultValue: "今天没有开始")
            : String(localized: "today.expired.unfinished.title", defaultValue: "今天没能全部完成")
    }

    private var subtitle: String {
        if isNotStarted {
            if plannedCount > 0 {
                return String(
                    format: String(
                        localized: "today.expired.not_started.subtitle",
                        defaultValue: "写好的 %1$lld 项计划在 %2$@ 过期了"
                    ),
                    plannedCount,
                    killTimeText
                )
            }
            return String(
                format: String(localized: "today.expired.not_started.subtitle_no_count", defaultValue: "计划在 %@ 过期了"),
                killTimeText
            )
        }
        return String(
            format: String(localized: "today.expired.unfinished.subtitle", defaultValue: "%1$@ 截止时还剩 %2$lld 项"),
            killTimeText,
            expiredCount
        )
    }

    var body: some View {
        WeekCard(accentColor: tint) {
            HStack(spacing: WeekSpacing.md) {
                PastFailureFaceMark(kind: failureKind)
                    .frame(width: 26, height: 26)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(tint.opacity(0.12)))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.titleSmall)
                        .foregroundColor(.textPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.textSecondary)
                }
                Spacer(minLength: 0)
            }

            if isNotStarted {
                Text(String(
                    localized: "today.expired.not_started.comfort",
                    defaultValue: "没关系。明天早一点点“开始”，让计划真正动起来。"
                ))
                .font(.bodyMedium)
                .foregroundColor(.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: WeekSpacing.sm) {
                    outcomeBar
                    HStack {
                        Text(String(
                            format: String(localized: "today.expired.stat.completed", defaultValue: "完成 %lld"),
                            completedCount
                        ))
                        .foregroundColor(.accentGreen)
                        Spacer()
                        Text(String(
                            format: String(localized: "today.expired.stat.expired", defaultValue: "过期 %lld"),
                            expiredCount
                        ))
                        .foregroundColor(.taskDDL)
                        Spacer()
                        Text(String(
                            format: String(localized: "today.expired.stat.rate", defaultValue: "完成率 %lld%%"),
                            completionPercent
                        ))
                        .foregroundColor(.textSecondary)
                    }
                    .font(.captionBold)
                    .monospacedDigit()
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Completed vs. expired share of the day, green then muted red.
    private var outcomeBar: some View {
        GeometryReader { proxy in
            let total = max(completedCount + expiredCount, 1)
            let gap: CGFloat = completedCount > 0 && expiredCount > 0 ? 2 : 0
            let usable = max(proxy.size.width - gap, 0)
            let completedWidth = usable * CGFloat(completedCount) / CGFloat(total)
            HStack(spacing: gap) {
                if completedCount > 0 {
                    Capsule().fill(Color.accentGreen)
                        .frame(width: completedWidth)
                }
                if expiredCount > 0 {
                    Capsule().fill(Color.taskDDL.opacity(0.55))
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// Compact list of what did get done today: one hairline row per task with
/// its finish time, plus a reminder that expired tasks keep no details.
private struct TodayExpiredCompletedList: View {
    let tasks: [TaskItem]
    let expiredCount: Int
    let onTapTask: (TaskItem) -> Void

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = WeekyiiTimeZone.timeZone
        return formatter
    }()

    var body: some View {
        WeekCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(String(localized: "today.expired.completed.title", defaultValue: "今日完成"))
                        .font(.titleSmall)
                        .foregroundColor(.textPrimary)
                    Spacer()
                    Text("\(tasks.count)")
                        .font(.titleSmall)
                        .foregroundColor(.accentGreen)
                }
                .padding(.bottom, WeekSpacing.sm)

                ForEach(tasks) { task in
                    Divider()
                    Button {
                        onTapTask(task)
                    } label: {
                        HStack(spacing: WeekSpacing.sm) {
                            CatCoveredSymbol(systemName: "checkmark.circle", pointSize: 17)
                                .font(.body)
                                .foregroundColor(.accentGreen)
                            Text(task.title)
                                .font(.bodyMedium)
                                .foregroundColor(.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: WeekSpacing.sm)
                            if let endedAt = task.endedAt {
                                Text(Self.timeFormatter.string(from: endedAt))
                                    .font(.caption)
                                    .foregroundColor(.textSecondary)
                                    .monospacedDigit()
                            }
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                if expiredCount > 0 {
                    Text(String(
                        format: String(
                            localized: "today.expired.completed.forgotten",
                            defaultValue: "过期的 %lld 项不保留详情"
                        ),
                        expiredCount
                    ))
                    .font(.caption)
                    .foregroundColor(.textTertiary)
                    .padding(.top, WeekSpacing.sm)
                }
            }
        }
    }
}

/// Replaces the kill-time editor once the day is over: nothing left to adjust,
/// so it becomes a quiet, locked footnote instead of a live countdown.
private struct TodayEndedKillTimeFootnote: View {
    let hour: Int
    let minute: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.caption2)
            Text(String(
                format: String(localized: "today.expired.killtime_footnote", defaultValue: "截止于 %@ · 今天已结束"),
                String(format: "%02d:%02d", hour, minute)
            ))
            .monospacedDigit()
        }
        .font(.caption)
        .foregroundColor(.textSecondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, WeekSpacing.sm)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Habit Task Detail

/// Read-only detail for a task generated by a habit. Same sheet as the normal
/// task detail, but redrawn from the habit: the category sets the hero visual,
/// the schedule kind sets the rhythm module. Reads existing data only.
private struct HabitTaskDetailSheet: View {
    let task: TaskItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if let habit = task.habit {
                    HabitIllustrationDetailContent(task: task, habit: habit)
                        .weekPadding(WeekSpacing.base)
                }
            }
            .weekSceneBackground(.meridianDome)
            .navigationTitle(String(localized: "task.detail.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "action.done")) {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Health Habit Bespoke Detail (Visual Language Prototype)

/// Pure value-type insights for the Health habit detail sheet.
/// Computed once from `HabitModel` + `HabitStatisticsCalculator` so views stay
/// lightweight, stack-safe, and directly unit-testable.
struct HealthHabitInsights: Equatable {
    struct PeriodBucket: Identifiable, Equatable {
        let id: String
        let label: String
        let icon: String
        let count: Int
    }

    let vitalityStageTitle: String
    let remainingThisWeek: Int
    let recentCheckpoints: [HabitTimelineNode]
    let recentFootprints: [HabitTimelineNode]
    let periodBuckets: [PeriodBucket]
    let peakPeriodSummary: String?
    let daysSinceStart: Int?

    @MainActor
    static func build(
        for habit: HabitModel,
        stats: HabitStatistics,
        weekDays: [HabitWeekStripDay],
        isDoneToday: Bool,
        now: Date = Date()
    ) -> HealthHabitInsights {
        let timeline = HabitStatisticsCalculator.timeline(for: habit, today: now)

        let scheduledThisWeek = weekDays.filter { $0.state != .rest }
        let completedThisWeek = scheduledThisWeek.filter { $0.state == .completed }.count
        let remainingThisWeek = max(0, scheduledThisWeek.count - completedThisWeek)

        let stageTitle: String
        if stats.currentStreak >= 7 {
            stageTitle = "生机勃勃"
        } else if stats.currentStreak >= 3 {
            stageTitle = "稳态滋养"
        } else if stats.currentStreak >= 1 || isDoneToday {
            stageTitle = "蓄能中"
        } else {
            stageTitle = "萌芽期"
        }

        // Last 14 scheduled checkpoints (oldest -> newest) for the pulse strip
        let recentCheckpoints = Array(timeline.prefix(14).reversed())
        // Last 5 scheduled days (newest -> oldest) for the footprint log
        let recentFootprints = Array(timeline.prefix(5))

        // Time-of-day distribution from real `completedAt` timestamps
        var morning = 0   // 05:00 - 11:59
        var midday = 0    // 12:00 - 14:59
        var afternoon = 0 // 15:00 - 18:59
        var evening = 0   // 19:00 - 04:59
        let calendar = Calendar(identifier: .iso8601)
        var minuteSum = 0
        var timestampCount = 0

        for node in timeline where node.state == .completed {
            guard let completedAt = node.completedAt else { continue }
            let comps = calendar.dateComponents([.hour, .minute], from: completedAt)
            let hour = comps.hour ?? 0
            let minute = comps.minute ?? 0
            minuteSum += hour * 60 + minute
            timestampCount += 1
            switch hour {
            case 5..<12: morning += 1
            case 12..<15: midday += 1
            case 15..<19: afternoon += 1
            default: evening += 1
            }
        }

        let buckets: [PeriodBucket] = [
            PeriodBucket(id: "morning", label: "晨间", icon: "sunrise.fill", count: morning),
            PeriodBucket(id: "midday", label: "午间", icon: "sun.max.fill", count: midday),
            PeriodBucket(id: "afternoon", label: "午后", icon: "sun.haze.fill", count: afternoon),
            PeriodBucket(id: "evening", label: "夜间", icon: "moon.stars.fill", count: evening)
        ]

        let peakSummary: String?
        if timestampCount > 0, let peak = buckets.max(by: { $0.count < $1.count }), peak.count > 0 {
            let avgMinutes = minuteSum / timestampCount
            let clock = String(format: "%02d:%02d", (avgMinutes / 60) % 24, avgMinutes % 60)
            peakSummary = "常在\(peak.label) · 均于 \(clock)"
        } else {
            peakSummary = nil
        }

        let daysSinceStart: Int?
        if let start = habit.startDate?.startOfDay {
            let diff = calendar.dateComponents([.day], from: start, to: now.startOfDay).day ?? 0
            daysSinceStart = max(1, diff + 1)
        } else {
            daysSinceStart = nil
        }

        return HealthHabitInsights(
            vitalityStageTitle: stageTitle,
            remainingThisWeek: remainingThisWeek,
            recentCheckpoints: recentCheckpoints,
            recentFootprints: recentFootprints,
            periodBuckets: buckets,
            peakPeriodSummary: peakSummary,
            daysSinceStart: daysSinceStart
        )
    }
}

private struct HabitIllustrationDetailContent: View {
    let task: TaskItem
    let habit: HabitModel

    private var stats: HabitStatistics { HabitStatisticsCalculator.statistics(for: habit) }
    private var tint: Color { Color.weekyiiEmphasis(hex: habit.colorHex) }
    private var isDoneToday: Bool { task.zone == .complete }
    private var weekDays: [HabitWeekStripDay] { HabitWeekStripDay.currentWeek(for: habit) }

    private var weekRatio: Double {
        let scheduled = weekDays.filter { $0.state != .rest }
        guard !scheduled.isEmpty else { return isDoneToday ? 1 : 0 }
        let done = scheduled.filter { $0.state == .completed }.count
        return Double(done) / Double(scheduled.count)
    }

    var body: some View {
        let currentStats = stats
        let currentWeekDays = weekDays

        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            // Level 1 (Visual Hero): Full-width flat-vector still-life artwork + title
            erasedHeroIllustrationCard()

            // Level 2 (Secondary): Clean single rhythm card
            erasedCompactRhythmCard(weekDays: currentWeekDays)

            // Level 3 (Whisper): Quiet single-line continuity summary
            if habit.scheduleKind != .once {
                erasedQuietStatsLine(stats: currentStats)
            }
        }
    }

    @inline(never)
    private func erasedHeroIllustrationCard() -> AnyView {
        AnyView(
            WeekCard(accentColor: tint) {
                VStack(spacing: WeekSpacing.md) {
                    HabitCategorySceneArtwork(
                        iconName: habit.iconName,
                        fallbackCategory: habit.category,
                        fill: weekRatio,
                        isDoneToday: isDoneToday
                    )
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16.0 / 10.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: WeekRadius.scaled(14), style: .continuous))

                    VStack(spacing: 6) {
                        Text(habit.name)
                            .font(.system(size: 25, weight: .semibold, design: .serif))
                            .foregroundStyle(Color.textPrimary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)

                        HStack(spacing: 8) {
                            Text("\(habit.category.displayName) · \(habit.scheduleSummary)")
                                .font(.caption)
                                .foregroundStyle(Color.textSecondary)

                            Text(isDoneToday ? "今日已打卡" : "今日待打卡")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(isDoneToday ? Color.accentGreen : tint)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    (isDoneToday ? Color.accentGreen : tint).opacity(0.13),
                                    in: Capsule()
                                )
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 2)
                }
            }
        )
    }

    @inline(never)
    private func erasedCompactRhythmCard(weekDays: [HabitWeekStripDay]) -> AnyView {
        let scheduled = weekDays.filter { $0.state != .rest }
        let doneCount = scheduled.filter { $0.state == .completed }.count

        return AnyView(
            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                    if habit.scheduleKind == .weekly {
                        HStack {
                            Text(String(localized: "habit.detail.rhythm.week", defaultValue: "本周节奏"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.textTertiary)
                            Spacer()
                            Text("\(doneCount) / \(scheduled.count)")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.textTertiary)
                        }
                        HabitDetailWeekStrip(days: weekDays, tint: tint)
                    } else if habit.scheduleKind == .monthly {
                        HStack {
                            Text(Date().formatted(.dateTime.month(.wide)))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.textTertiary)
                            Spacer()
                        }
                        HabitDetailMonthGrid(habit: habit, tint: tint)
                    } else {
                        HStack {
                            Text("约定之日")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.textTertiary)
                            Spacer()
                            Text(isDoneToday ? "已圆满" : "今日完成")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(tint)
                        }
                    }
                }
            }
        )
    }

    @inline(never)
    private func erasedQuietStatsLine(stats: HabitStatistics) -> AnyView {
        let rateText = stats.completionRatePercent.map { "\($0)%" } ?? "—"
        return AnyView(
            HStack(spacing: WeekSpacing.md) {
                Spacer(minLength: 0)
                Text("连续 \(stats.currentStreak) 天")
                Text("·").foregroundStyle(Color.textTertiary.opacity(0.6))
                Text("累计 \(stats.completedCount) 次")
                Text("·").foregroundStyle(Color.textTertiary.opacity(0.6))
                Text("完成率 \(rateText)")
                Spacer(minLength: 0)
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(Color.textTertiary)
            .padding(.top, 2)
        )
    }
}

/// Maps every selectable habit icon (16 total in `HabitEditorSheet.iconOptions`)
/// to its own dedicated Catnap flat-vector still-life scene.
enum HabitArtworkTheme: String, CaseIterable, Equatable {
    case repeatCycle
    case walk
    case run
    case mindAndBody
    case dumbbell
    case book
    case pencil
    case brain
    case leaf
    case drop
    case moonStars
    case sunMax
    case heart
    case forkKnife
    case music
    case cupSaucer

    static func resolve(iconName: String, fallbackCategory: HabitCategory) -> HabitArtworkTheme {
        switch iconName {
        case "repeat.circle.fill": return .repeatCycle
        case "figure.walk": return .walk
        case "figure.run": return .run
        case "figure.mind.and.body": return .mindAndBody
        case "dumbbell.fill": return .dumbbell
        case "book.fill": return .book
        case "pencil.and.outline": return .pencil
        case "brain.head.profile": return .brain
        case "leaf.fill": return .leaf
        case "drop.fill": return .drop
        case "moon.stars.fill": return .moonStars
        case "sun.max.fill": return .sunMax
        case "heart.fill": return .heart
        case "fork.knife": return .forkKnife
        case "music.note": return .music
        case "cup.and.saucer.fill": return .cupSaucer
        default:
            switch fallbackCategory {
            case .health: return .forkKnife
            case .fitness: return .dumbbell
            case .learning: return .book
            case .mindfulness: return .mindAndBody
            case .creativity: return .pencil
            case .social: return .cupSaucer
            case .productivity: return .repeatCycle
            }
        }
    }
}

/// Catnap flat-vector storybook still-life artwork for all 16 habit icons.
/// All scenes share a normalized 640×400 canvas space, warm pastel fills, and
/// zero people — pure object-storytelling tailored to each habit icon.
private struct HabitCategorySceneArtwork: View {
    let iconName: String
    let fallbackCategory: HabitCategory
    let fill: Double
    let isDoneToday: Bool

    var body: some View {
        let theme = HabitArtworkTheme.resolve(iconName: iconName, fallbackCategory: fallbackCategory)
        Canvas { rawContext, size in
            var context = rawContext
            let sx = size.width / 640.0
            let sy = size.height / 400.0
            context.scaleBy(x: sx, y: sy)

            switch theme {
            case .repeatCycle:
                drawProductivityScene(in: &context)
            case .walk:
                drawWalkScene(in: &context)
            case .run:
                drawRunScene(in: &context)
            case .mindAndBody:
                drawMindfulnessScene(in: &context)
            case .dumbbell:
                drawFitnessScene(in: &context)
            case .book:
                drawLearningScene(in: &context)
            case .pencil:
                drawCreativityScene(in: &context)
            case .brain:
                drawBrainScene(in: &context)
            case .leaf:
                drawLeafScene(in: &context)
            case .drop:
                drawDropScene(in: &context)
            case .moonStars:
                drawMoonStarsScene(in: &context)
            case .sunMax:
                drawSunMaxScene(in: &context)
            case .heart:
                drawHeartScene(in: &context)
            case .forkKnife:
                drawHealthScene(in: &context)
            case .music:
                drawMusicScene(in: &context)
            case .cupSaucer:
                drawSocialScene(in: &context)
            }
        }
    }

    // MARK: - Shared Helpers

    private func fillWarmBackdrop(
        in context: inout GraphicsContext,
        top: String,
        mid: String,
        bottom: String,
        glowCenter: CGPoint = CGPoint(x: 490, y: 88),
        glowHex: String = "#FFE1A6"
    ) {
        context.fill(
            Path(CGRect(x: 0, y: 0, width: 640, height: 400)),
            with: .linearGradient(
                Gradient(colors: [Color(hex: top), Color(hex: mid), Color(hex: bottom)]),
                startPoint: CGPoint(x: 320, y: 0),
                endPoint: CGPoint(x: 320, y: 400)
            )
        )
        let glowRect = CGRect(x: glowCenter.x - 240, y: glowCenter.y - 240, width: 480, height: 480)
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: [Color(hex: glowHex).opacity(0.85), Color(hex: glowHex).opacity(0)]),
                center: glowCenter,
                startRadius: 8,
                endRadius: 240
            )
        )
    }

    private func drawDesk(in context: inout GraphicsContext, y: CGFloat = 276, topHex: String = "#E3B382", frontHex: String = "#D29C68") {
        let topRect = Path(roundedRect: CGRect(x: 20, y: y, width: 600, height: 28), cornerRadius: 14)
        context.fill(topRect, with: .color(Color(hex: topHex)))
        let frontRect = Path(CGRect(x: 38, y: y + 28, width: 564, height: 400 - (y + 28)))
        context.fill(frontRect, with: .color(Color(hex: frontHex)))
        let shadow = Path(CGRect(x: 38, y: y + 28, width: 564, height: 9))
        context.fill(shadow, with: .color(Color(hex: "#A87040").opacity(0.28)))
    }

    private func drawArchedWindow(
        in context: inout GraphicsContext,
        x: CGFloat,
        y: CGFloat,
        w: CGFloat,
        h: CGFloat,
        skyHex: String,
        sunHex: String,
        isNight: Bool = false
    ) {
        let archR = w * 0.5
        var frame = Path()
        frame.move(to: CGPoint(x: x, y: y + h))
        frame.addLine(to: CGPoint(x: x, y: y + archR))
        frame.addArc(center: CGPoint(x: x + archR, y: y + archR), radius: archR, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        frame.addLine(to: CGPoint(x: x + w, y: y + h))
        frame.closeSubpath()
        context.fill(frame, with: .color(Color(hex: "#FFF9EE")))
        context.stroke(frame, with: .color(Color(hex: "#E4CAA6")), lineWidth: 4.5)

        let inset: CGFloat = 12
        let iw = w - inset * 2
        let ir = iw * 0.5
        var glass = Path()
        glass.move(to: CGPoint(x: x + inset, y: y + h - 8))
        glass.addLine(to: CGPoint(x: x + inset, y: y + inset + ir))
        glass.addArc(center: CGPoint(x: x + archR, y: y + inset + ir), radius: ir, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        glass.addLine(to: CGPoint(x: x + w - inset, y: y + h - 8))
        glass.closeSubpath()
        context.fill(glass, with: .color(Color(hex: skyHex)))

        if isNight {
            // Crescent moon + stars
            let moonCenter = CGPoint(x: x + w * 0.66, y: y + h * 0.30)
            context.fill(Path(ellipseIn: CGRect(x: moonCenter.x - 18, y: moonCenter.y - 18, width: 36, height: 36)), with: .color(Color(hex: sunHex)))
            context.fill(Path(ellipseIn: CGRect(x: moonCenter.x - 10, y: moonCenter.y - 22, width: 32, height: 32)), with: .color(Color(hex: skyHex)))
            for (sx, sy, sr) in [(0.32, 0.28, 3.5), (0.45, 0.44, 2.5), (0.72, 0.52, 2.8)] {
                let px = x + w * sx
                let py = y + h * sy
                context.fill(Path(ellipseIn: CGRect(x: px - sr, y: py - sr, width: sr * 2, height: sr * 2)), with: .color(Color(hex: "#FFF4CC")))
            }
        } else {
            let sunCenter = CGPoint(x: x + w * 0.68, y: y + h * 0.28)
            context.fill(Path(ellipseIn: CGRect(x: sunCenter.x - 20, y: sunCenter.y - 20, width: 40, height: 40)), with: .color(Color(hex: sunHex).opacity(0.9)))
            // Soft cloud
            var cloud = Path()
            let cy = y + h * 0.46
            cloud.addEllipse(in: CGRect(x: x + 22, y: cy - 12, width: 42, height: 24))
            cloud.addEllipse(in: CGRect(x: x + 42, y: cy - 20, width: 38, height: 30))
            cloud.addEllipse(in: CGRect(x: x + 64, y: cy - 10, width: 32, height: 22))
            context.fill(cloud, with: .color(Color(hex: "#FFFDF8").opacity(0.9)))
        }

        // Mullions
        var mullions = Path()
        mullions.move(to: CGPoint(x: x + archR, y: y + inset))
        mullions.addLine(to: CGPoint(x: x + archR, y: y + h - 8))
        mullions.move(to: CGPoint(x: x + inset, y: y + h * 0.56))
        mullions.addLine(to: CGPoint(x: x + w - inset, y: y + h * 0.56))
        context.stroke(mullions, with: .color(Color(hex: "#E4CAA6")), lineWidth: 4)
    }

    private func drawSparkle(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        var s = Path()
        s.move(to: CGPoint(x: center.x, y: center.y - radius))
        s.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: CGPoint(x: center.x + radius * 0.2, y: center.y - radius * 0.2))
        s.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: CGPoint(x: center.x + radius * 0.2, y: center.y + radius * 0.2))
        s.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: CGPoint(x: center.x - radius * 0.2, y: center.y + radius * 0.2))
        s.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: CGPoint(x: center.x - radius * 0.2, y: center.y - radius * 0.2))
        s.closeSubpath()
        context.fill(s, with: .color(color))
    }

    private func drawLeaf(in context: inout GraphicsContext, origin: CGPoint, tip: CGPoint, width: CGFloat, color: Color) {
        let dx = tip.x - origin.x
        let dy = tip.y - origin.y
        let len = max(1, hypot(dx, dy))
        let nx = -dy / len * width
        let ny = dx / len * width
        let mid = CGPoint(x: (origin.x + tip.x) * 0.5, y: (origin.y + tip.y) * 0.5)
        var p = Path()
        p.move(to: origin)
        p.addQuadCurve(to: tip, control: CGPoint(x: mid.x + nx, y: mid.y + ny))
        p.addQuadCurve(to: origin, control: CGPoint(x: mid.x - nx, y: mid.y - ny))
        p.closeSubpath()
        context.fill(p, with: .color(color))
    }

    // MARK: - 1. Health (健康): Sunlit Morning Wellness Table

    private func drawHealthScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#F7EFE0", mid: "#FCF6EA", bottom: "#EFE2CB", glowCenter: CGPoint(x: 495, y: 90), glowHex: "#FFE3A8")
        drawArchedWindow(in: &context, x: 430, y: 26, w: 176, h: 248, skyHex: "#E2F2EA", sunHex: "#FFD37A")

        // Diagonal morning sunbeam
        var beam = Path()
        beam.move(to: CGPoint(x: 442, y: 120))
        beam.addLine(to: CGPoint(x: 592, y: 120))
        beam.addLine(to: CGPoint(x: 370, y: 360))
        beam.addLine(to: CGPoint(x: 150, y: 360))
        beam.closeSubpath()
        context.fill(beam, with: .linearGradient(Gradient(colors: [Color(hex: "#FFF8DD").opacity(0.55), .clear]), startPoint: CGPoint(x: 520, y: 110), endPoint: CGPoint(x: 240, y: 340)))

        // Small potted herb on left wall shelf
        context.fill(Path(roundedRect: CGRect(x: 48, y: 146, width: 124, height: 12), cornerRadius: 6), with: .color(Color(hex: "#E2BA8E")))
        drawLeaf(in: &context, origin: CGPoint(x: 108, y: 106), tip: CGPoint(x: 80, y: 66), width: 14, color: Color(hex: "#67A97C"))
        drawLeaf(in: &context, origin: CGPoint(x: 110, y: 104), tip: CGPoint(x: 112, y: 54), width: 14, color: Color(hex: "#4F9468"))
        drawLeaf(in: &context, origin: CGPoint(x: 112, y: 106), tip: CGPoint(x: 142, y: 70), width: 13, color: Color(hex: "#7BC08F"))
        var pot = Path()
        pot.move(to: CGPoint(x: 88, y: 106))
        pot.addLine(to: CGPoint(x: 132, y: 106))
        pot.addLine(to: CGPoint(x: 124, y: 146))
        pot.addLine(to: CGPoint(x: 96, y: 146))
        pot.closeSubpath()
        context.fill(pot, with: .color(Color(hex: "#D97A50")))

        drawDesk(in: &context, y: 276)

        // Left: Crisp Fresh Apple + Orange Slice
        context.fill(Path(ellipseIn: CGRect(x: 82, y: 280, width: 82, height: 12)), with: .color(Color(hex: "#9E6A3C").opacity(0.20)))
        var apple = Path()
        apple.addEllipse(in: CGRect(x: 86, y: 222, width: 46, height: 58))
        apple.addEllipse(in: CGRect(x: 114, y: 222, width: 46, height: 58))
        context.fill(apple, with: .color(Color(hex: "#E26B4F")))
        context.fill(Path(ellipseIn: CGRect(x: 96, y: 234, width: 10, height: 20)), with: .color(Color.white.opacity(0.35)))
        var stem = Path()
        stem.move(to: CGPoint(x: 123, y: 226))
        stem.addQuadCurve(to: CGPoint(x: 129, y: 204), control: CGPoint(x: 123, y: 212))
        context.stroke(stem, with: .color(Color(hex: "#6E4B3A")), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        drawLeaf(in: &context, origin: CGPoint(x: 126, y: 214), tip: CGPoint(x: 154, y: 202), width: 9, color: Color(hex: "#5AA370"))

        // Centerpiece: Terracotta Wellness Salad Bowl
        context.fill(Path(ellipseIn: CGRect(x: 216, y: 282, width: 196, height: 16)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        // Greens & Avocado & Berries peeking out of the bowl
        drawLeaf(in: &context, origin: CGPoint(x: 278, y: 218), tip: CGPoint(x: 232, y: 170), width: 24, color: Color(hex: "#67A97C"))
        drawLeaf(in: &context, origin: CGPoint(x: 314, y: 214), tip: CGPoint(x: 312, y: 158), width: 26, color: Color(hex: "#4C9466"))
        drawLeaf(in: &context, origin: CGPoint(x: 350, y: 218), tip: CGPoint(x: 394, y: 174), width: 22, color: Color(hex: "#7EC291"))
        // Avocado half
        context.fill(Path(ellipseIn: CGRect(x: 256, y: 184, width: 48, height: 54)), with: .color(Color(hex: "#9AD082")))
        context.fill(Path(ellipseIn: CGRect(x: 270, y: 202, width: 20, height: 22)), with: .color(Color(hex: "#9E633D")))
        // Warm berries
        for (bx, by) in [(328.0, 196.0), (348.0, 204.0), (314.0, 210.0)] {
            context.fill(Path(ellipseIn: CGRect(x: bx - 10, y: by - 10, width: 20, height: 20)), with: .color(Color(hex: "#D95D4F")))
        }
        // Wooden spoon sticking out right
        var spoon = Path()
        spoon.move(to: CGPoint(x: 368, y: 216))
        spoon.addLine(to: CGPoint(x: 410, y: 176))
        context.stroke(spoon, with: .color(Color(hex: "#CFA06E")), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        // Ceramic bowl body
        var bowl = Path()
        bowl.move(to: CGPoint(x: 214, y: 216))
        bowl.addLine(to: CGPoint(x: 414, y: 216))
        bowl.addCurve(to: CGPoint(x: 314, y: 288), control1: CGPoint(x: 414, y: 266), control2: CGPoint(x: 372, y: 288))
        bowl.addCurve(to: CGPoint(x: 214, y: 216), control1: CGPoint(x: 256, y: 288), control2: CGPoint(x: 214, y: 266))
        bowl.closeSubpath()
        context.fill(bowl, with: .color(Color(hex: "#FFF9F0")))
        context.fill(Path(roundedRect: CGRect(x: 210, y: 210, width: 208, height: 14), cornerRadius: 7), with: .color(Color(hex: "#E69A72")))

        // Right: Clear Hydration Water Glass with Lemon Slice & Straw
        context.fill(Path(ellipseIn: CGRect(x: 468, y: 282, width: 74, height: 11)), with: .color(Color(hex: "#9E6A3C").opacity(0.20)))
        // Straw
        var straw = Path()
        straw.move(to: CGPoint(x: 506, y: 262))
        straw.addLine(to: CGPoint(x: 526, y: 158))
        straw.addLine(to: CGPoint(x: 548, y: 150))
        context.stroke(straw, with: .color(Color(hex: "#E8A849")), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        // Lemon slice on rim
        context.fill(Path(ellipseIn: CGRect(x: 516, y: 176, width: 34, height: 34)), with: .color(Color(hex: "#F5C64E")))
        context.fill(Path(ellipseIn: CGRect(x: 521, y: 181, width: 24, height: 24)), with: .color(Color(hex: "#FFF3B0")))
        var glass = Path()
        glass.move(to: CGPoint(x: 470, y: 192))
        glass.addLine(to: CGPoint(x: 538, y: 192))
        glass.addLine(to: CGPoint(x: 526, y: 284))
        glass.addLine(to: CGPoint(x: 482, y: 284))
        glass.closeSubpath()
        context.fill(glass, with: .color(Color(hex: "#FFFDF9").opacity(0.75)))
        context.drawLayer { layer in
            layer.clip(to: glass)
            var water = Path()
            water.move(to: CGPoint(x: 464, y: 222))
            water.addQuadCurve(to: CGPoint(x: 544, y: 222), control: CGPoint(x: 504, y: 212))
            water.addLine(to: CGPoint(x: 544, y: 290))
            water.addLine(to: CGPoint(x: 464, y: 290))
            water.closeSubpath()
            layer.fill(water, with: .color(Color(hex: "#7AC7C4").opacity(0.62)))
        }
        context.stroke(glass, with: .color(Color(hex: "#C8DCD9")), lineWidth: 3)

        // Floating Vitality Heart Badge + Sparkles
        context.fill(Path(ellipseIn: CGRect(x: 286, y: 68, width: 56, height: 56)), with: .color(Color(hex: "#4FA67A")))
        var heart = Path()
        heart.move(to: CGPoint(x: 314, y: 110))
        heart.addCurve(to: CGPoint(x: 297, y: 91), control1: CGPoint(x: 300, y: 102), control2: CGPoint(x: 297, y: 97))
        heart.addCurve(to: CGPoint(x: 314, y: 88), control1: CGPoint(x: 297, y: 82), control2: CGPoint(x: 310, y: 81))
        heart.addCurve(to: CGPoint(x: 331, y: 91), control1: CGPoint(x: 318, y: 81), control2: CGPoint(x: 331, y: 82))
        heart.addCurve(to: CGPoint(x: 314, y: 110), control1: CGPoint(x: 331, y: 97), control2: CGPoint(x: 328, y: 102))
        heart.closeSubpath()
        context.fill(heart, with: .color(.white))
        drawSparkle(in: &context, center: CGPoint(x: 372, y: 82), radius: 11, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 248, y: 106), radius: 8, color: Color(hex: "#E26B4F").opacity(0.75))
    }

    // MARK: - 2. Fitness (运动): Morning Training Gear & Track

    private func drawFitnessScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#FCE6D2", mid: "#FDF2E4", bottom: "#F4DEC7", glowCenter: CGPoint(x: 160, y: 90), glowHex: "#FFD394")

        // Morning sun + distant pine silhouettes + curved running track ribbon
        context.fill(Path(ellipseIn: CGRect(x: 114, y: 46, width: 78, height: 78)), with: .color(Color(hex: "#FFC773").opacity(0.75)))
        var hill = Path()
        hill.move(to: CGPoint(x: 0, y: 246))
        hill.addQuadCurve(to: CGPoint(x: 640, y: 226), control: CGPoint(x: 340, y: 158))
        hill.addLine(to: CGPoint(x: 640, y: 310))
        hill.addLine(to: CGPoint(x: 0, y: 310))
        hill.closeSubpath()
        context.fill(hill, with: .color(Color(hex: "#DDE8DC")))

        // Minimalist flat pine trees on right horizon
        for (tx, ty, th) in [(482.0, 224.0, 68.0), (534.0, 218.0, 82.0), (576.0, 228.0, 58.0)] {
            var tree = Path()
            tree.move(to: CGPoint(x: tx, y: ty - th))
            tree.addLine(to: CGPoint(x: tx + th * 0.36, y: ty))
            tree.addLine(to: CGPoint(x: tx - th * 0.36, y: ty))
            tree.closeSubpath()
            context.fill(tree, with: .color(Color(hex: "#679B7E").opacity(0.65)))
        }

        // Warm gym/studio floor
        drawDesk(in: &context, y: 282, topHex: "#E5B98C", frontHex: "#D4A06E")

        // Left: Rolled Sage Yoga Mat
        context.fill(Path(ellipseIn: CGRect(x: 54, y: 284, width: 168, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        context.fill(Path(roundedRect: CGRect(x: 58, y: 222, width: 154, height: 64), cornerRadius: 32), with: .color(Color(hex: "#589E7E")))
        context.fill(Path(ellipseIn: CGRect(x: 166, y: 222, width: 46, height: 64)), with: .color(Color(hex: "#76BA9A")))
        context.stroke(Path(ellipseIn: CGRect(x: 176, y: 234, width: 26, height: 40)), with: .color(Color(hex: "#3E7A5F")), lineWidth: 3)
        // Carry strap
        context.fill(Path(roundedRect: CGRect(x: 112, y: 220, width: 16, height: 68), cornerRadius: 4), with: .color(Color(hex: "#E69A72")))

        // Centerpiece: Chunky Terracotta & Slate Dumbbell
        context.fill(Path(ellipseIn: CGRect(x: 228, y: 288, width: 190, height: 15)), with: .color(Color(hex: "#9E6A3C").opacity(0.24)))
        // Bar
        context.fill(Path(roundedRect: CGRect(x: 256, y: 232, width: 134, height: 20), cornerRadius: 10), with: .color(Color(hex: "#526370")))
        // Left plates
        context.fill(Path(roundedRect: CGRect(x: 230, y: 206, width: 22, height: 72), cornerRadius: 9), with: .color(Color(hex: "#D46B39")))
        context.fill(Path(roundedRect: CGRect(x: 254, y: 196, width: 26, height: 92), cornerRadius: 10), with: .color(Color(hex: "#E4814E")))
        // Right plates
        context.fill(Path(roundedRect: CGRect(x: 366, y: 196, width: 26, height: 92), cornerRadius: 10), with: .color(Color(hex: "#E4814E")))
        context.fill(Path(roundedRect: CGRect(x: 394, y: 206, width: 22, height: 72), cornerRadius: 9), with: .color(Color(hex: "#D46B39")))

        // Right: Sport Water Bottle + Stopwatch
        context.fill(Path(ellipseIn: CGRect(x: 454, y: 286, width: 130, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        // Water bottle
        context.fill(Path(roundedRect: CGRect(x: 462, y: 176, width: 54, height: 112), cornerRadius: 18), with: .color(Color(hex: "#3D8287")))
        context.fill(Path(roundedRect: CGRect(x: 470, y: 162, width: 38, height: 18), cornerRadius: 6), with: .color(Color(hex: "#2B5E63")))
        context.fill(Path(roundedRect: CGRect(x: 482, y: 150, width: 14, height: 14), cornerRadius: 4), with: .color(Color(hex: "#E8A849")))
        context.fill(Path(roundedRect: CGRect(x: 462, y: 214, width: 54, height: 22), cornerRadius: 0), with: .color(Color(hex: "#FFF9EE").opacity(0.85)))
        // Stopwatch
        context.fill(Path(roundedRect: CGRect(x: 548, y: 214, width: 16, height: 12), cornerRadius: 4), with: .color(Color(hex: "#E8A849")))
        context.fill(Path(ellipseIn: CGRect(x: 528, y: 224, width: 56, height: 56)), with: .color(Color(hex: "#E8A849")))
        context.fill(Path(ellipseIn: CGRect(x: 536, y: 232, width: 40, height: 40)), with: .color(Color(hex: "#FFFDF8")))
        var hand = Path()
        hand.move(to: CGPoint(x: 556, y: 252))
        hand.addLine(to: CGPoint(x: 556, y: 238))
        hand.move(to: CGPoint(x: 556, y: 252))
        hand.addLine(to: CGPoint(x: 566, y: 256))
        context.stroke(hand, with: .color(Color(hex: "#D46B39")), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))

        // Floating Energy Bolt Badge & Dynamic Wind Lines
        context.fill(Path(ellipseIn: CGRect(x: 294, y: 80, width: 58, height: 58)), with: .color(Color(hex: "#D46B39")))
        var bolt = Path()
        bolt.move(to: CGPoint(x: 328, y: 92))
        bolt.addLine(to: CGPoint(x: 312, y: 111))
        bolt.addLine(to: CGPoint(x: 322, y: 111))
        bolt.addLine(to: CGPoint(x: 317, y: 128))
        bolt.addLine(to: CGPoint(x: 334, y: 107))
        bolt.addLine(to: CGPoint(x: 324, y: 107))
        bolt.closeSubpath()
        context.fill(bolt, with: .color(.white))
        drawSparkle(in: &context, center: CGPoint(x: 382, y: 98), radius: 11, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 254, y: 118), radius: 8, color: Color(hex: "#589E7E"))
    }

    // MARK: - 3. Learning (学习): Warm Lamplit Study Desk

    private func drawLearningScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#ECE6F2", mid: "#F7EFE6", bottom: "#EDDDC9", glowCenter: CGPoint(x: 220, y: 150), glowHex: "#FFE09E")
        drawArchedWindow(in: &context, x: 438, y: 26, w: 168, h: 246, skyHex: "#314166", sunHex: "#FFE194", isNight: true)

        drawDesk(in: &context, y: 276, topHex: "#D9A878", frontHex: "#C28E5C")

        // Left: Brass Desk Lamp casting a warm golden cone of light
        var lampCone = Path()
        lampCone.move(to: CGPoint(x: 170, y: 136))
        lampCone.addLine(to: CGPoint(x: 238, y: 158))
        lampCone.addLine(to: CGPoint(x: 380, y: 280))
        lampCone.addLine(to: CGPoint(x: 110, y: 280))
        lampCone.closeSubpath()
        context.fill(lampCone, with: .linearGradient(Gradient(colors: [Color(hex: "#FFE7A3").opacity(0.55), .clear]), startPoint: CGPoint(x: 204, y: 146), endPoint: CGPoint(x: 245, y: 280)))

        // Lamp base & articulated brass arm
        context.fill(Path(roundedRect: CGRect(x: 68, y: 262, width: 72, height: 16), cornerRadius: 8), with: .color(Color(hex: "#D99B3D")))
        var arm = Path()
        arm.move(to: CGPoint(x: 102, y: 262))
        arm.addLine(to: CGPoint(x: 88, y: 172))
        arm.addLine(to: CGPoint(x: 176, y: 122))
        context.stroke(arm, with: .color(Color(hex: "#D99B3D")), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
        // Lamp shade
        var shade = Path()
        shade.move(to: CGPoint(x: 166, y: 112))
        shade.addLine(to: CGPoint(x: 212, y: 102))
        shade.addLine(to: CGPoint(x: 242, y: 156))
        shade.addLine(to: CGPoint(x: 168, y: 138))
        shade.closeSubpath()
        context.fill(shade, with: .color(Color(hex: "#35667A")))

        // Centerpiece: Large Open Hardcover Book + Stack of Books
        context.fill(Path(ellipseIn: CGRect(x: 196, y: 282, width: 256, height: 15)), with: .color(Color(hex: "#8F5D32").opacity(0.24)))
        context.fill(Path(roundedRect: CGRect(x: 202, y: 202, width: 242, height: 80), cornerRadius: 12), with: .color(Color(hex: "#3B5978")))
        // Bookmark ribbon
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: 315, y: 280))
        ribbon.addLine(to: CGPoint(x: 315, y: 310))
        ribbon.addLine(to: CGPoint(x: 323, y: 302))
        ribbon.addLine(to: CGPoint(x: 331, y: 310))
        ribbon.addLine(to: CGPoint(x: 331, y: 280))
        ribbon.closeSubpath()
        context.fill(ribbon, with: .color(Color(hex: "#D46B39")))
        // Open pages
        var leftPage = Path()
        leftPage.move(to: CGPoint(x: 214, y: 208))
        leftPage.addQuadCurve(to: CGPoint(x: 323, y: 208), control: CGPoint(x: 268, y: 194))
        leftPage.addLine(to: CGPoint(x: 323, y: 274))
        leftPage.addQuadCurve(to: CGPoint(x: 214, y: 274), control: CGPoint(x: 268, y: 262))
        leftPage.closeSubpath()
        context.fill(leftPage, with: .color(Color(hex: "#FFFDF9")))
        var rightPage = Path()
        rightPage.move(to: CGPoint(x: 323, y: 208))
        rightPage.addQuadCurve(to: CGPoint(x: 432, y: 208), control: CGPoint(x: 378, y: 194))
        rightPage.addLine(to: CGPoint(x: 432, y: 274))
        rightPage.addQuadCurve(to: CGPoint(x: 323, y: 274), control: CGPoint(x: 378, y: 262))
        rightPage.closeSubpath()
        context.fill(rightPage, with: .color(Color(hex: "#FFF7E8")))
        // Text lines inside open book
        for ly in [224.0, 238.0, 252.0] {
            var lines = Path()
            lines.move(to: CGPoint(x: 230, y: ly))
            lines.addLine(to: CGPoint(x: 304, y: ly))
            lines.move(to: CGPoint(x: 342, y: ly))
            lines.addLine(to: CGPoint(x: 414, y: ly))
            context.stroke(lines, with: .color(Color(hex: "#CCB9A2")), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }

        // Right: Stacked Books + Pencil Cup
        context.fill(Path(roundedRect: CGRect(x: 468, y: 254, width: 118, height: 24), cornerRadius: 6), with: .color(Color(hex: "#D46B39")))
        context.fill(Path(roundedRect: CGRect(x: 476, y: 232, width: 104, height: 22), cornerRadius: 6), with: .color(Color(hex: "#5D9482")))
        // Pencil cup on top of books
        var pencil1 = Path()
        pencil1.move(to: CGPoint(x: 518, y: 196))
        pencil1.addLine(to: CGPoint(x: 508, y: 158))
        context.stroke(pencil1, with: .color(Color(hex: "#E8A849")), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        var pencil2 = Path()
        pencil2.move(to: CGPoint(x: 534, y: 196))
        pencil2.addLine(to: CGPoint(x: 544, y: 162))
        context.stroke(pencil2, with: .color(Color(hex: "#3B5978")), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        context.fill(Path(roundedRect: CGRect(x: 504, y: 186, width: 44, height: 46), cornerRadius: 10), with: .color(Color(hex: "#FFF9EE")))

        drawSparkle(in: &context, center: CGPoint(x: 324, y: 118), radius: 13, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 374, y: 144), radius: 8, color: Color(hex: "#3B5978").opacity(0.55))
    }

    // MARK: - 4. Mindfulness (正念): Zen Stones, Incense & Lotus

    private func drawMindfulnessScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#EBF1F0", mid: "#F6F3EC", bottom: "#EAE2D3", glowCenter: CGPoint(x: 320, y: 116), glowHex: "#FFE6B8")

        // Soft sun + misty layered mountain silhouettes
        context.fill(Path(ellipseIn: CGRect(x: 274, y: 60, width: 92, height: 92)), with: .color(Color(hex: "#FFE0A3").opacity(0.85)))
        var m1 = Path()
        m1.move(to: CGPoint(x: 0, y: 250))
        m1.addQuadCurve(to: CGPoint(x: 360, y: 240), control: CGPoint(x: 170, y: 146))
        m1.addQuadCurve(to: CGPoint(x: 640, y: 248), control: CGPoint(x: 510, y: 164))
        m1.addLine(to: CGPoint(x: 640, y: 300))
        m1.addLine(to: CGPoint(x: 0, y: 300))
        m1.closeSubpath()
        context.fill(m1, with: .color(Color(hex: "#C5D4D2").opacity(0.65)))

        // Concentric breathing aura rings
        for (r, a) in [(116.0, 0.14), (86.0, 0.20), (58.0, 0.25)] {
            context.stroke(Path(ellipseIn: CGRect(x: 320 - r, y: 174 - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#7A9E98").opacity(a)), lineWidth: 1.8)
        }

        // Warm wooden veranda
        drawDesk(in: &context, y: 280, topHex: "#DFC09C", frontHex: "#CCA982")

        // Centerpiece: 4 Balanced Zen River Stones
        context.fill(Path(ellipseIn: CGRect(x: 244, y: 282, width: 152, height: 14)), with: .color(Color(hex: "#8F6B48").opacity(0.20)))
        context.fill(Path(ellipseIn: CGRect(x: 254, y: 244, width: 132, height: 42)), with: .color(Color(hex: "#7A8C8D")))
        context.fill(Path(ellipseIn: CGRect(x: 272, y: 210, width: 96, height: 38)), with: .color(Color(hex: "#93A6A4")))
        context.fill(Path(ellipseIn: CGRect(x: 288, y: 180, width: 64, height: 34)), with: .color(Color(hex: "#AEBFBC")))
        context.fill(Path(ellipseIn: CGRect(x: 302, y: 156, width: 36, height: 26)), with: .color(Color(hex: "#D6C5B0")))

        // Left: Lotus Bloom on Concentric Water Ripple
        context.stroke(Path(ellipseIn: CGRect(x: 74, y: 272, width: 112, height: 18)), with: .color(Color(hex: "#7A9E98").opacity(0.35)), lineWidth: 2)
        drawLeaf(in: &context, origin: CGPoint(x: 130, y: 276), tip: CGPoint(x: 86, y: 238), width: 16, color: Color(hex: "#E8A69E"))
        drawLeaf(in: &context, origin: CGPoint(x: 130, y: 276), tip: CGPoint(x: 174, y: 238), width: 16, color: Color(hex: "#E8A69E"))
        drawLeaf(in: &context, origin: CGPoint(x: 130, y: 276), tip: CGPoint(x: 106, y: 222), width: 17, color: Color(hex: "#F2BEB6"))
        drawLeaf(in: &context, origin: CGPoint(x: 130, y: 276), tip: CGPoint(x: 154, y: 222), width: 17, color: Color(hex: "#F2BEB6"))
        drawLeaf(in: &context, origin: CGPoint(x: 130, y: 276), tip: CGPoint(x: 130, y: 212), width: 18, color: Color(hex: "#FAD2CB"))

        // Right: Ceramic Incense Holder + Gentle Smoke + Matcha Cup
        context.fill(Path(roundedRect: CGRect(x: 454, y: 270, width: 96, height: 12), cornerRadius: 6), with: .color(Color(hex: "#C99F78")))
        var stick = Path()
        stick.move(to: CGPoint(x: 472, y: 272))
        stick.addLine(to: CGPoint(x: 528, y: 238))
        context.stroke(stick, with: .color(Color(hex: "#8F6347")), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        context.fill(Path(ellipseIn: CGRect(x: 525, y: 235, width: 7, height: 7)), with: .color(Color(hex: "#E87A48")))
        // Fragrant S-curve smoke wisp
        var smoke = Path()
        smoke.move(to: CGPoint(x: 529, y: 232))
        smoke.addCurve(to: CGPoint(x: 518, y: 150), control1: CGPoint(x: 548, y: 204), control2: CGPoint(x: 498, y: 180))
        smoke.addCurve(to: CGPoint(x: 534, y: 92), control1: CGPoint(x: 534, y: 126), control2: CGPoint(x: 512, y: 112))
        context.stroke(smoke, with: .color(Color(hex: "#FFFFFF").opacity(0.75)), style: StrokeStyle(lineWidth: 4, lineCap: .round))

        // Drifting sage leaves
        drawLeaf(in: &context, origin: CGPoint(x: 162, y: 134), tip: CGPoint(x: 194, y: 114), width: 9, color: Color(hex: "#78A98E").opacity(0.8))
        drawLeaf(in: &context, origin: CGPoint(x: 446, y: 122), tip: CGPoint(x: 472, y: 138), width: 8, color: Color(hex: "#78A98E").opacity(0.65))
    }

    // MARK: - 5. Creativity (创造): Sunlit Studio Palette & Sketchbook

    private func drawCreativityScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#FCECE4", mid: "#FCF5EC", bottom: "#F4E1CE", glowCenter: CGPoint(x: 470, y: 90), glowHex: "#FFE4A6")

        // Pinned art print on studio wall
        context.fill(Path(roundedRect: CGRect(x: 454, y: 46, width: 130, height: 152), cornerRadius: 14), with: .color(Color(hex: "#FFFDF9")))
        context.stroke(Path(roundedRect: CGRect(x: 454, y: 46, width: 130, height: 152), cornerRadius: 14), with: .color(Color(hex: "#E5CCB0")), lineWidth: 3.5)
        // Mini abstract rainbow arch artwork inside frame
        context.fill(Path(ellipseIn: CGRect(x: 482, y: 80, width: 74, height: 74)), with: .color(Color(hex: "#F5C656").opacity(0.85)))
        context.fill(Path(roundedRect: CGRect(x: 474, y: 124, width: 90, height: 54), cornerRadius: 12), with: .color(Color(hex: "#5892B8").opacity(0.75)))
        context.fill(Path(ellipseIn: CGRect(x: 500, y: 112, width: 38, height: 38)), with: .color(Color(hex: "#E26B56")))

        drawDesk(in: &context, y: 276)

        // Left: Handmade Ceramic Brush Jar with 3 Brushes
        context.fill(Path(ellipseIn: CGRect(x: 78, y: 280, width: 84, height: 12)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        for (bx, topX, topY, handleHex, tipHex) in [
            (108.0, 86.0, 126.0, "#D46B39", "#5892B8"),
            (120.0, 122.0, 114.0, "#E8A849", "#E26B56"),
            (132.0, 152.0, 134.0, "#4F8F8B", "#F5C656")
        ] {
            var hPath = Path()
            hPath.move(to: CGPoint(x: bx, y: 210))
            hPath.addLine(to: CGPoint(x: topX, y: topY))
            context.stroke(hPath, with: .color(Color(hex: handleHex)), style: StrokeStyle(lineWidth: 7.5, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: topX - 8, y: topY - 12, width: 16, height: 18)), with: .color(Color(hex: tipHex)))
        }
        context.fill(Path(roundedRect: CGRect(x: 84, y: 196, width: 72, height: 88), cornerRadius: 20), with: .color(Color(hex: "#FFF9F0")))
        context.fill(Path(roundedRect: CGRect(x: 84, y: 224, width: 72, height: 22), cornerRadius: 0), with: .color(Color(hex: "#7DB0C4").opacity(0.7)))

        // Centerpiece: Open Sketchbook + Wooden Artist Palette
        context.fill(Path(ellipseIn: CGRect(x: 204, y: 284, width: 250, height: 15)), with: .color(Color(hex: "#9E6A3C").opacity(0.24)))
        context.fill(Path(roundedRect: CGRect(x: 206, y: 196, width: 222, height: 88), cornerRadius: 12), with: .color(Color(hex: "#FFFDF9")))
        context.stroke(Path(roundedRect: CGRect(x: 206, y: 196, width: 222, height: 88), cornerRadius: 12), with: .color(Color(hex: "#E2CBB0")), lineWidth: 3)
        // Colorful sweeping paint strokes on sketchbook
        var stroke1 = Path()
        stroke1.move(to: CGPoint(x: 228, y: 256))
        stroke1.addCurve(to: CGPoint(x: 342, y: 218), control1: CGPoint(x: 262, y: 210), control2: CGPoint(x: 308, y: 256))
        context.stroke(stroke1, with: .color(Color(hex: "#E26B56")), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        var stroke2 = Path()
        stroke2.move(to: CGPoint(x: 244, y: 266))
        stroke2.addCurve(to: CGPoint(x: 364, y: 234), control1: CGPoint(x: 282, y: 226), control2: CGPoint(x: 326, y: 266))
        context.stroke(stroke2, with: .color(Color(hex: "#5892B8")), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        context.fill(Path(ellipseIn: CGRect(x: 356, y: 214, width: 32, height: 32)), with: .color(Color(hex: "#F5C656")))

        // Overlapping Wooden Artist Palette (Right Foreground)
        let palette = Path(ellipseIn: CGRect(x: 382, y: 218, width: 174, height: 74))
        context.fill(palette, with: .color(Color(hex: "#E8C398")))
        context.stroke(palette, with: .color(Color(hex: "#CFA06E")), lineWidth: 3)
        // Thumb hole
        context.fill(Path(ellipseIn: CGRect(x: 404, y: 256, width: 22, height: 14)), with: .color(Color(hex: "#E3B382")))
        // 5 vibrant paint wells
        for (px, py, hex) in [
            (428.0, 238.0, "#E26B56"),
            (458.0, 232.0, "#F5C656"),
            (488.0, 236.0, "#5892B8"),
            (516.0, 248.0, "#5FA87C"),
            (494.0, 266.0, "#9A6FA8")
        ] {
            context.fill(Path(ellipseIn: CGRect(x: px - 11, y: py - 8, width: 22, height: 16)), with: .color(Color(hex: hex)))
        }

        // Floating Inspiration Sparkles
        drawSparkle(in: &context, center: CGPoint(x: 312, y: 112), radius: 16, color: Color(hex: "#F5C656"))
        drawSparkle(in: &context, center: CGPoint(x: 256, y: 138), radius: 10, color: Color(hex: "#E26B56"))
        drawSparkle(in: &context, center: CGPoint(x: 364, y: 134), radius: 10, color: Color(hex: "#5892B8"))
    }

    // MARK: - 6. Social (社交): Golden-Hour Café Bistro Table

    private func drawSocialScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#FAE2CE", mid: "#FDF0E2", bottom: "#F2DAC1", glowCenter: CGPoint(x: 320, y: 110), glowHex: "#FFD796")

        // Festive warm cafe string lights draped across top
        var wire = Path()
        wire.move(to: CGPoint(x: 0, y: 54))
        wire.addQuadCurve(to: CGPoint(x: 320, y: 92), control: CGPoint(x: 160, y: 108))
        wire.addQuadCurve(to: CGPoint(x: 640, y: 50), control: CGPoint(x: 480, y: 108))
        context.stroke(wire, with: .color(Color(hex: "#8F6A52").opacity(0.45)), lineWidth: 2.5)
        for (lx, ly) in [(88.0, 76.0), (192.0, 92.0), (320.0, 94.0), (448.0, 90.0), (552.0, 72.0)] {
            context.fill(Path(ellipseIn: CGRect(x: lx - 16, y: ly - 10, width: 32, height: 32)), with: .color(Color(hex: "#FFD97D").opacity(0.35)))
            context.fill(Path(ellipseIn: CGRect(x: lx - 7, y: ly - 1, width: 14, height: 14)), with: .color(Color(hex: "#FFF3B8")))
        }

        // Potted terrace greenery framing left & right
        drawLeaf(in: &context, origin: CGPoint(x: 38, y: 290), tip: CGPoint(x: 92, y: 186), width: 22, color: Color(hex: "#67A07C").opacity(0.65))
        drawLeaf(in: &context, origin: CGPoint(x: 602, y: 290), tip: CGPoint(x: 548, y: 182), width: 22, color: Color(hex: "#67A07C").opacity(0.65))

        // Bistro table
        drawDesk(in: &context, y: 276, topHex: "#E0AE7C", frontHex: "#CC9662")

        // Left Ceramic Coffee Cup (Warm Cream)
        context.fill(Path(ellipseIn: CGRect(x: 152, y: 280, width: 104, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        var h1 = Path()
        h1.move(to: CGPoint(x: 168, y: 224))
        h1.addCurve(to: CGPoint(x: 168, y: 262), control1: CGPoint(x: 142, y: 224), control2: CGPoint(x: 142, y: 262))
        context.stroke(h1, with: .color(Color(hex: "#FFF9F0")), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        context.fill(Path(roundedRect: CGRect(x: 168, y: 208, width: 78, height: 74), cornerRadius: 20), with: .color(Color(hex: "#FFF9F0")))
        context.fill(Path(roundedRect: CGRect(x: 168, y: 238, width: 78, height: 16), cornerRadius: 0), with: .color(Color(hex: "#E69672").opacity(0.85)))

        // Right Ceramic Coffee Cup (Soft Sage)
        context.fill(Path(ellipseIn: CGRect(x: 384, y: 280, width: 104, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        var h2 = Path()
        h2.move(to: CGPoint(x: 472, y: 224))
        h2.addCurve(to: CGPoint(x: 472, y: 262), control1: CGPoint(x: 498, y: 224), control2: CGPoint(x: 498, y: 262))
        context.stroke(h2, with: .color(Color(hex: "#6CA696")), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        context.fill(Path(roundedRect: CGRect(x: 394, y: 208, width: 78, height: 74), cornerRadius: 20), with: .color(Color(hex: "#6CA696")))
        context.fill(Path(roundedRect: CGRect(x: 394, y: 238, width: 78, height: 16), cornerRadius: 0), with: .color(Color(hex: "#FFF9F0").opacity(0.85)))

        // Shared Plate with Croissant in Center
        context.fill(Path(ellipseIn: CGRect(x: 264, y: 268, width: 112, height: 22)), with: .color(Color(hex: "#FFFDF9")))
        context.fill(Path(ellipseIn: CGRect(x: 286, y: 244, width: 68, height: 34)), with: .color(Color(hex: "#E8A658")))
        context.fill(Path(ellipseIn: CGRect(x: 300, y: 240, width: 40, height: 30)), with: .color(Color(hex: "#F2BA6C")))

        // Intertwining Cozy Steam + Overlapping Warm Chat Bubbles
        for sx in [206.0, 432.0] {
            var steam = Path()
            steam.move(to: CGPoint(x: sx, y: 198))
            steam.addCurve(to: CGPoint(x: sx, y: 164), control1: CGPoint(x: sx - 10, y: 186), control2: CGPoint(x: sx + 10, y: 176))
            context.stroke(steam, with: .color(Color(hex: "#DFB184").opacity(0.7)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
        // Two overlapping rounded speech bubbles
        context.fill(Path(roundedRect: CGRect(x: 254, y: 126, width: 84, height: 50), cornerRadius: 20), with: .color(Color(hex: "#E68A6E")))
        context.fill(Path(roundedRect: CGRect(x: 306, y: 146, width: 80, height: 46), cornerRadius: 18), with: .color(Color(hex: "#FFFDF9")))
        // 3 little dots inside white chat bubble
        for dx in [332.0, 346.0, 360.0] {
            context.fill(Path(ellipseIn: CGRect(x: dx - 3.5, y: 166, width: 7, height: 7)), with: .color(Color(hex: "#E68A6E")))
        }
        drawSparkle(in: &context, center: CGPoint(x: 234, y: 132), radius: 9, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 404, y: 140), radius: 8, color: Color(hex: "#6CA696"))
    }

    // MARK: - 7. Productivity (效率): Approved Morning Desk Still-Life

    private func drawProductivityScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#FBEAD4", mid: "#FCF4E8", bottom: "#F3DFC4", glowCenter: CGPoint(x: 486, y: 88), glowHex: "#FFE1A6")
        drawArchedWindow(in: &context, x: 430, y: 28, w: 184, h: 250, skyHex: "#E6F2F0", sunHex: "#FFD17E")

        // Diagonal morning sunbeam
        var beam = Path()
        beam.move(to: CGPoint(x: 444, y: 124))
        beam.addLine(to: CGPoint(x: 600, y: 124))
        beam.addLine(to: CGPoint(x: 395, y: 380))
        beam.addLine(to: CGPoint(x: 155, y: 380))
        beam.closeSubpath()
        context.fill(beam, with: .linearGradient(Gradient(colors: [Color(hex: "#FFF7DC").opacity(0.60), .clear]), startPoint: CGPoint(x: 520, y: 120), endPoint: CGPoint(x: 260, y: 360)))

        // Left wall pinboard with pastel task cards
        context.fill(Path(roundedRect: CGRect(x: 42, y: 54, width: 164, height: 114), cornerRadius: 16), with: .color(Color(hex: "#FFF9F0")))
        context.stroke(Path(roundedRect: CGRect(x: 42, y: 54, width: 164, height: 114), cornerRadius: 16), with: .color(Color(hex: "#E4CBB0")), lineWidth: 4)
        context.fill(Path(roundedRect: CGRect(x: 60, y: 74, width: 56, height: 36), cornerRadius: 8), with: .color(Color(hex: "#C9E3DF")))
        context.fill(Path(roundedRect: CGRect(x: 126, y: 74, width: 62, height: 36), cornerRadius: 8), with: .color(Color(hex: "#F8D5BA")))
        context.fill(Path(roundedRect: CGRect(x: 60, y: 120, width: 84, height: 32), cornerRadius: 8), with: .color(Color(hex: "#FCE4AA")))
        context.fill(Path(ellipseIn: CGRect(x: 84, y: 70, width: 8, height: 8)), with: .color(Color(hex: "#357A7E")))
        context.fill(Path(ellipseIn: CGRect(x: 153, y: 70, width: 8, height: 8)), with: .color(Color(hex: "#D46B39")))
        context.fill(Path(ellipseIn: CGRect(x: 98, y: 116, width: 8, height: 8)), with: .color(Color(hex: "#E3A84B")))

        drawDesk(in: &context, y: 276)

        // Left: Pastel folders + Brass Hourglass
        context.fill(Path(roundedRect: CGRect(x: 44, y: 256, width: 108, height: 20), cornerRadius: 6), with: .color(Color(hex: "#7AB3B5")))
        context.fill(Path(roundedRect: CGRect(x: 52, y: 238, width: 96, height: 19), cornerRadius: 6), with: .color(Color(hex: "#E69A72")))
        context.fill(Path(roundedRect: CGRect(x: 60, y: 230, width: 34, height: 9), cornerRadius: 4), with: .color(Color(hex: "#E69A72")))

        // Hourglass at (106, 174)
        let hx: CGFloat = 106
        let hy: CGFloat = 174
        context.fill(Path(ellipseIn: CGRect(x: hx + 2, y: hy + 102, width: 60, height: 12)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        var pillars = Path()
        pillars.move(to: CGPoint(x: hx + 12, y: hy + 14))
        pillars.addLine(to: CGPoint(x: hx + 12, y: hy + 96))
        pillars.move(to: CGPoint(x: hx + 52, y: hy + 14))
        pillars.addLine(to: CGPoint(x: hx + 52, y: hy + 96))
        context.stroke(pillars, with: .color(Color(hex: "#D99B3D")), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        context.fill(Path(roundedRect: CGRect(x: hx + 4, y: hy + 6, width: 56, height: 11), cornerRadius: 5.5), with: .color(Color(hex: "#E6AD4F")))
        context.fill(Path(roundedRect: CGRect(x: hx + 4, y: hy + 93, width: 56, height: 11), cornerRadius: 5.5), with: .color(Color(hex: "#E6AD4F")))
        var bulb = Path()
        bulb.move(to: CGPoint(x: hx + 16, y: hy + 17))
        bulb.addLine(to: CGPoint(x: hx + 48, y: hy + 17))
        bulb.addCurve(to: CGPoint(x: hx + 32, y: hy + 55), control1: CGPoint(x: hx + 48, y: hy + 39), control2: CGPoint(x: hx + 36, y: hy + 49))
        bulb.addCurve(to: CGPoint(x: hx + 48, y: hy + 93), control1: CGPoint(x: hx + 36, y: hy + 61), control2: CGPoint(x: hx + 48, y: hy + 71))
        bulb.addLine(to: CGPoint(x: hx + 16, y: hy + 93))
        bulb.addCurve(to: CGPoint(x: hx + 32, y: hy + 55), control1: CGPoint(x: hx + 16, y: hy + 71), control2: CGPoint(x: hx + 28, y: hy + 61))
        bulb.addCurve(to: CGPoint(x: hx + 16, y: hy + 17), control1: CGPoint(x: hx + 28, y: hy + 49), control2: CGPoint(x: hx + 16, y: hy + 39))
        bulb.closeSubpath()
        context.fill(bulb, with: .color(Color(hex: "#FFFDF8").opacity(0.80)))
        context.stroke(bulb, with: .color(Color(hex: "#D8B382")), lineWidth: 2.6)
        var topSand = Path()
        topSand.move(to: CGPoint(x: hx + 21, y: hy + 31))
        topSand.addLine(to: CGPoint(x: hx + 43, y: hy + 31))
        topSand.addQuadCurve(to: CGPoint(x: hx + 32, y: hy + 52), control: CGPoint(x: hx + 40, y: hy + 42))
        topSand.addQuadCurve(to: CGPoint(x: hx + 21, y: hy + 31), control: CGPoint(x: hx + 24, y: hy + 42))
        topSand.closeSubpath()
        context.fill(topSand, with: .color(Color(hex: "#E8964A")))
        var botSand = Path()
        botSand.move(to: CGPoint(x: hx + 19, y: hy + 91))
        botSand.addQuadCurve(to: CGPoint(x: hx + 32, y: hy + 71), control: CGPoint(x: hx + 22, y: hy + 77))
        botSand.addQuadCurve(to: CGPoint(x: hx + 45, y: hy + 91), control: CGPoint(x: hx + 42, y: hy + 77))
        botSand.closeSubpath()
        context.fill(botSand, with: .color(Color(hex: "#E8964A")))

        // Centerpiece: Large Open Checklist Planner + Fountain Pen
        context.fill(Path(ellipseIn: CGRect(x: 194, y: 274, width: 268, height: 28)), with: .color(Color(hex: "#9E6A3C").opacity(0.24)))
        context.fill(Path(roundedRect: CGRect(x: 200, y: 198, width: 256, height: 86), cornerRadius: 14), with: .color(Color(hex: "#CE6434")))
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: 318, y: 282))
        ribbon.addLine(to: CGPoint(x: 318, y: 312))
        ribbon.addLine(to: CGPoint(x: 328, y: 304))
        ribbon.addLine(to: CGPoint(x: 338, y: 312))
        ribbon.addLine(to: CGPoint(x: 338, y: 282))
        ribbon.closeSubpath()
        context.fill(ribbon, with: .color(Color(hex: "#E8A849")))
        var lPage = Path()
        lPage.move(to: CGPoint(x: 212, y: 204))
        lPage.addQuadCurve(to: CGPoint(x: 328, y: 204), control: CGPoint(x: 270, y: 190))
        lPage.addLine(to: CGPoint(x: 328, y: 276))
        lPage.addQuadCurve(to: CGPoint(x: 212, y: 276), control: CGPoint(x: 270, y: 264))
        lPage.closeSubpath()
        context.fill(lPage, with: .color(Color(hex: "#FFFDF9")))
        var rPage = Path()
        rPage.move(to: CGPoint(x: 328, y: 204))
        rPage.addQuadCurve(to: CGPoint(x: 444, y: 204), control: CGPoint(x: 386, y: 190))
        rPage.addLine(to: CGPoint(x: 444, y: 276))
        rPage.addQuadCurve(to: CGPoint(x: 328, y: 276), control: CGPoint(x: 386, y: 264))
        rPage.closeSubpath()
        context.fill(rPage, with: .color(Color(hex: "#FFF8EC")))

        for cy in [222.0, 242.0, 261.0] {
            context.fill(Path(ellipseIn: CGRect(x: 227, y: cy - 7, width: 14, height: 14)), with: .color(Color(hex: "#3FA67A")))
            var ck = Path()
            ck.move(to: CGPoint(x: 230.5, y: cy))
            ck.addLine(to: CGPoint(x: 233, y: cy + 2.5))
            ck.addLine(to: CGPoint(x: 238, y: cy - 2.5))
            context.stroke(ck, with: .color(.white), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            var ln = Path()
            ln.move(to: CGPoint(x: 248, y: cy))
            ln.addLine(to: CGPoint(x: 306, y: cy))
            context.stroke(ln, with: .color(Color(hex: "#BDA992")), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        }
        // Right page progress bar + active lines
        context.fill(Path(roundedRect: CGRect(x: 346, y: 216, width: 80, height: 8), cornerRadius: 4), with: .color(Color(hex: "#EFE0CA")))
        context.fill(Path(roundedRect: CGRect(x: 346, y: 216, width: 58, height: 8), cornerRadius: 4), with: .color(Color(hex: "#357A7E")))
        // Fountain pen
        var pen = Path()
        pen.move(to: CGPoint(x: 376, y: 238))
        pen.addLine(to: CGPoint(x: 438, y: 192))
        context.stroke(pen, with: .color(Color(hex: "#2F6F73")), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        var nib = Path()
        nib.move(to: CGPoint(x: 368, y: 244))
        nib.addLine(to: CGPoint(x: 378, y: 236))
        context.stroke(nib, with: .color(Color(hex: "#E8B85C")), style: StrokeStyle(lineWidth: 6, lineCap: .round))

        // Right: Brass Compass + Steaming Ceramic Mug
        context.fill(Path(ellipseIn: CGRect(x: 477, y: 243, width: 38, height: 38)), with: .color(Color(hex: "#E6AD4F")))
        context.fill(Path(ellipseIn: CGRect(x: 482, y: 248, width: 28, height: 28)), with: .color(Color(hex: "#FFFDF8")))
        var needleN = Path()
        needleN.move(to: CGPoint(x: 496, y: 251))
        needleN.addLine(to: CGPoint(x: 500, y: 262))
        needleN.addLine(to: CGPoint(x: 492, y: 262))
        needleN.closeSubpath()
        context.fill(needleN, with: .color(Color(hex: "#D46B39")))
        var needleS = Path()
        needleS.move(to: CGPoint(x: 496, y: 273))
        needleS.addLine(to: CGPoint(x: 500, y: 262))
        needleS.addLine(to: CGPoint(x: 492, y: 262))
        needleS.closeSubpath()
        context.fill(needleS, with: .color(Color(hex: "#357A7E")))

        // Mug
        var mugHandle = Path()
        mugHandle.move(to: CGPoint(x: 578, y: 238))
        mugHandle.addCurve(to: CGPoint(x: 578, y: 262), control1: CGPoint(x: 593, y: 238), control2: CGPoint(x: 593, y: 262))
        context.stroke(mugHandle, with: .color(Color(hex: "#FFF9F0")), style: StrokeStyle(lineWidth: 7.5, lineCap: .round))
        context.fill(Path(roundedRect: CGRect(x: 532, y: 228, width: 48, height: 52), cornerRadius: 15), with: .color(Color(hex: "#FFF9F0")))
        context.fill(Path(CGRect(x: 532, y: 248, width: 48, height: 12)), with: .color(Color(hex: "#E69A72").opacity(0.88)))

        // Floating Checkmark Badges & Sparkles
        context.fill(Path(ellipseIn: CGRect(x: 302, y: 92, width: 52, height: 52)), with: .color(Color(hex: "#3FA67A")))
        context.stroke(Path(ellipseIn: CGRect(x: 294, y: 84, width: 68, height: 68)), with: .color(Color(hex: "#3FA67A").opacity(0.24)), lineWidth: 2)
        var mainCheck = Path()
        mainCheck.move(to: CGPoint(x: 316, y: 118))
        mainCheck.addLine(to: CGPoint(x: 324, y: 126))
        mainCheck.addLine(to: CGPoint(x: 341, y: 109))
        context.stroke(mainCheck, with: .color(.white), style: StrokeStyle(lineWidth: 4.6, lineCap: .round, lineJoin: .round))

        context.fill(Path(ellipseIn: CGRect(x: 227, y: 135, width: 30, height: 30)), with: .color(Color(hex: "#E8A849")))
        var subCheck = Path()
        subCheck.move(to: CGPoint(x: 236, y: 150))
        subCheck.addLine(to: CGPoint(x: 240, y: 154))
        subCheck.addLine(to: CGPoint(x: 249, y: 145))
        context.stroke(subCheck, with: .color(.white), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))

        drawSparkle(in: &context, center: CGPoint(x: 384, y: 103), radius: 11, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 266, y: 104), radius: 8, color: Color(hex: "#D46B39").opacity(0.80))
    }

    // MARK: - 8. Walk (figure.walk): Sunlit Park Path, Sneakers & Sunhat

    private func drawWalkScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#EAF2E8", mid: "#F7F3E6", bottom: "#EBE0CA", glowCenter: CGPoint(x: 490, y: 84), glowHex: "#FFE4A6")

        // Morning sun + soft park meadow hills
        context.fill(Path(ellipseIn: CGRect(x: 454, y: 42, width: 76, height: 76)), with: .color(Color(hex: "#FFD37A").opacity(0.85)))
        var hillBack = Path()
        hillBack.move(to: CGPoint(x: 0, y: 238))
        hillBack.addQuadCurve(to: CGPoint(x: 640, y: 214), control: CGPoint(x: 260, y: 146))
        hillBack.addLine(to: CGPoint(x: 640, y: 400))
        hillBack.addLine(to: CGPoint(x: 0, y: 400))
        hillBack.closeSubpath()
        context.fill(hillBack, with: .color(Color(hex: "#CBE0CB")))

        // Rounded park trees along left & right horizon
        for (tx, ty, r, hex) in [
            (92.0, 178.0, 46.0, "#75AC82"),
            (156.0, 196.0, 34.0, "#5E9870"),
            (534.0, 186.0, 42.0, "#75AC82")
        ] {
            context.fill(Path(roundedRect: CGRect(x: tx - 6, y: ty, width: 12, height: 64), cornerRadius: 5), with: .color(Color(hex: "#A87B54")))
            context.fill(Path(ellipseIn: CGRect(x: tx - r, y: ty - r * 1.1, width: r * 2, height: r * 1.9)), with: .color(Color(hex: hex)))
        }

        // Winding sunlit park gravel path
        var pathRoad = Path()
        pathRoad.move(to: CGPoint(x: 256, y: 216))
        pathRoad.addQuadCurve(to: CGPoint(x: 40, y: 400), control: CGPoint(x: 186, y: 296))
        pathRoad.addLine(to: CGPoint(x: 560, y: 400))
        pathRoad.addQuadCurve(to: CGPoint(x: 334, y: 216), control: CGPoint(x: 420, y: 296))
        pathRoad.closeSubpath()
        context.fill(pathRoad, with: .color(Color(hex: "#F4E2C6")))

        // Stepping pebbles
        for (px, py, pw, ph) in [(276.0, 248.0, 34.0, 10.0), (318.0, 270.0, 38.0, 11.0), (242.0, 356.0, 56.0, 14.0), (376.0, 362.0, 48.0, 13.0)] {
            context.fill(Path(ellipseIn: CGRect(x: px, y: py, width: pw, height: ph)), with: .color(Color(hex: "#E1C7A2")))
        }

        // Centerpiece: Pair of Cozy Pastel Walking Sneakers
        context.fill(Path(ellipseIn: CGRect(x: 156, y: 318, width: 184, height: 22)), with: .color(Color(hex: "#9E7852").opacity(0.22)))
        drawSneaker(in: &context, origin: CGPoint(x: 164, y: 258), bodyHex: "#5D9682", accentHex: "#FFFDF9", soleHex: "#FFF8EE")

        // Right Foreground: Woven Sunhat with Terracotta Ribbon
        context.fill(Path(ellipseIn: CGRect(x: 376, y: 314, width: 176, height: 26)), with: .color(Color(hex: "#9E7852").opacity(0.22)))
        context.fill(Path(ellipseIn: CGRect(x: 374, y: 278, width: 180, height: 50)), with: .color(Color(hex: "#F2CE8F")))
        var crown = Path()
        crown.addArc(center: CGPoint(x: 464, y: 292), radius: 52, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        crown.closeSubpath()
        context.fill(crown, with: .color(Color(hex: "#E8BC72")))
        // Ribbon band
        context.fill(Path(roundedRect: CGRect(x: 412, y: 280, width: 104, height: 14), cornerRadius: 7), with: .color(Color(hex: "#D96E4B")))

        // Drifting park leaves & sparkles
        drawLeaf(in: &context, origin: CGPoint(x: 242, y: 120), tip: CGPoint(x: 274, y: 100), width: 10, color: Color(hex: "#E69A58"))
        drawLeaf(in: &context, origin: CGPoint(x: 368, y: 146), tip: CGPoint(x: 396, y: 162), width: 9, color: Color(hex: "#6AA87B"))
        drawSparkle(in: &context, center: CGPoint(x: 318, y: 96), radius: 10, color: Color(hex: "#E8A849"))
    }

    private func drawSneaker(in context: inout GraphicsContext, origin: CGPoint, bodyHex: String, accentHex: String, soleHex: String) {
        let x = origin.x
        let y = origin.y
        // Upper shoe body
        var upper = Path()
        upper.move(to: CGPoint(x: x + 12, y: y + 52))
        upper.addLine(to: CGPoint(x: x + 18, y: y + 10))
        upper.addQuadCurve(to: CGPoint(x: x + 66, y: y + 12), control: CGPoint(x: x + 42, y: y + 26))
        upper.addLine(to: CGPoint(x: x + 106, y: y + 26))
        upper.addCurve(to: CGPoint(x: x + 158, y: y + 52), control1: CGPoint(x: x + 144, y: y + 26), control2: CGPoint(x: x + 162, y: y + 36))
        upper.closeSubpath()
        context.fill(upper, with: .color(Color(hex: bodyHex)))

        // Side stripe
        var stripe = Path()
        stripe.move(to: CGPoint(x: x + 42, y: y + 48))
        stripe.addQuadCurve(to: CGPoint(x: x + 102, y: y + 32), control: CGPoint(x: x + 74, y: y + 44))
        context.stroke(stripe, with: .color(Color(hex: accentHex)), style: StrokeStyle(lineWidth: 6, lineCap: .round))

        // Laces
        for (lx, ly) in [(82.0, 18.0), (96.0, 22.0), (110.0, 26.0)] {
            var lace = Path()
            lace.move(to: CGPoint(x: x + lx, y: y + ly))
            lace.addLine(to: CGPoint(x: x + lx - 5, y: y + ly + 10))
            context.stroke(lace, with: .color(Color(hex: accentHex)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }

        // Chunky cushioned sole
        context.fill(Path(roundedRect: CGRect(x: x + 6, y: y + 48, width: 158, height: 18), cornerRadius: 9), with: .color(Color(hex: soleHex)))
        context.fill(Path(roundedRect: CGRect(x: x + 10, y: y + 61, width: 150, height: 6), cornerRadius: 3), with: .color(Color(hex: "#E69A72")))
    }

    // MARK: - 9. Run (figure.run): Sunrise Track, Running Shoe & Stopwatch

    private func drawRunScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#FCE2CC", mid: "#FDF1E2", bottom: "#F3D9C0", glowCenter: CGPoint(x: 320, y: 100), glowHex: "#FFCC7A")

        // Rising dawn sun
        context.fill(Path(ellipseIn: CGRect(x: 266, y: 54, width: 108, height: 108)), with: .color(Color(hex: "#FFC76B").opacity(0.85)))

        // Curved terracotta running track sweeping across bottom
        var track = Path()
        track.move(to: CGPoint(x: 0, y: 248))
        track.addQuadCurve(to: CGPoint(x: 640, y: 224), control: CGPoint(x: 320, y: 184))
        track.addLine(to: CGPoint(x: 640, y: 400))
        track.addLine(to: CGPoint(x: 0, y: 400))
        track.closeSubpath()
        context.fill(track, with: .color(Color(hex: "#D9744E")))

        // Crisp white lane markings
        for offset in [36.0, 78.0, 122.0] {
            var lane = Path()
            lane.move(to: CGPoint(x: 0, y: 248 + offset))
            lane.addQuadCurve(to: CGPoint(x: 640, y: 224 + offset), control: CGPoint(x: 320, y: 184 + offset))
            context.stroke(lane, with: .color(Color(hex: "#FFF9F0").opacity(0.68)), style: StrokeStyle(lineWidth: 3.5, dash: [18, 12]))
        }

        // Dynamic wind speed lines behind shoe
        for (wy, wl) in [(214.0, 88.0), (236.0, 114.0), (258.0, 72.0)] {
            var wind = Path()
            wind.move(to: CGPoint(x: 92, y: wy))
            wind.addLine(to: CGPoint(x: 92 + wl, y: wy))
            context.stroke(wind, with: .color(Color(hex: "#FFF8EA").opacity(0.75)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        }

        // Centerpiece: Sleek Running Shoe
        context.fill(Path(ellipseIn: CGRect(x: 214, y: 282, width: 190, height: 22)), with: .color(Color(hex: "#8E3E22").opacity(0.26)))
        drawSneaker(in: &context, origin: CGPoint(x: 226, y: 222), bodyHex: "#2F6F73", accentHex: "#FFE194", soleHex: "#FFFDF9")

        // Right: Brass Stopwatch + Sport Bottle
        context.fill(Path(ellipseIn: CGRect(x: 458, y: 278, width: 112, height: 18)), with: .color(Color(hex: "#8E3E22").opacity(0.24)))
        context.fill(Path(roundedRect: CGRect(x: 492, y: 194, width: 20, height: 14), cornerRadius: 5), with: .color(Color(hex: "#E8A849")))
        context.fill(Path(ellipseIn: CGRect(x: 466, y: 206, width: 72, height: 72)), with: .color(Color(hex: "#E8A849")))
        context.fill(Path(ellipseIn: CGRect(x: 476, y: 216, width: 52, height: 52)), with: .color(Color(hex: "#FFFDF9")))
        var swHand = Path()
        swHand.move(to: CGPoint(x: 502, y: 242))
        swHand.addLine(to: CGPoint(x: 502, y: 224))
        swHand.move(to: CGPoint(x: 502, y: 242))
        swHand.addLine(to: CGPoint(x: 516, y: 248))
        context.stroke(swHand, with: .color(Color(hex: "#D46B39")), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))

        drawSparkle(in: &context, center: CGPoint(x: 224, y: 120), radius: 11, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 432, y: 114), radius: 13, color: Color(hex: "#FFF9EE"))
    }

    // MARK: - 10. Brain (brain.head.profile): Idea Bulb, Globe & Thinking Notes

    private func drawBrainScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#ECEAF4", mid: "#F7F2EB", bottom: "#EDE0CE", glowCenter: CGPoint(x: 320, y: 132), glowHex: "#FFE69E")

        // Subtle dotted constellation / thought-connection arc
        var arc = Path()
        arc.move(to: CGPoint(x: 136, y: 146))
        arc.addQuadCurve(to: CGPoint(x: 504, y: 146), control: CGPoint(x: 320, y: 42))
        context.stroke(arc, with: .color(Color(hex: "#8F7FB8").opacity(0.35)), style: StrokeStyle(lineWidth: 2.5, dash: [6, 8]))

        // Thought sticky cards floating left & right
        context.fill(Path(roundedRect: CGRect(x: 78, y: 114, width: 92, height: 64), cornerRadius: 12), with: .color(Color(hex: "#FFFDF9")))
        context.stroke(Path(roundedRect: CGRect(x: 78, y: 114, width: 92, height: 64), cornerRadius: 12), with: .color(Color(hex: "#DCD3E8")), lineWidth: 3)
        context.fill(Path(roundedRect: CGRect(x: 94, y: 132, width: 58, height: 7), cornerRadius: 3.5), with: .color(Color(hex: "#8F7FB8").opacity(0.65)))
        context.fill(Path(roundedRect: CGRect(x: 94, y: 148, width: 42, height: 7), cornerRadius: 3.5), with: .color(Color(hex: "#C5B9DE")))

        context.fill(Path(roundedRect: CGRect(x: 468, y: 112, width: 94, height: 64), cornerRadius: 12), with: .color(Color(hex: "#FFFDF9")))
        context.stroke(Path(roundedRect: CGRect(x: 468, y: 112, width: 94, height: 64), cornerRadius: 12), with: .color(Color(hex: "#E5D2B5")), lineWidth: 3)
        context.fill(Path(roundedRect: CGRect(x: 484, y: 130, width: 60, height: 7), cornerRadius: 3.5), with: .color(Color(hex: "#E8A849").opacity(0.8)))
        context.fill(Path(roundedRect: CGRect(x: 484, y: 146, width: 44, height: 7), cornerRadius: 3.5), with: .color(Color(hex: "#E8CFA8")))

        drawDesk(in: &context, y: 276)

        // Centerpiece: Warm Glowing Idea Lightbulb on Wooden Stand
        // Radiant light halo
        context.fill(Path(ellipseIn: CGRect(x: 244, y: 66, width: 152, height: 152)), with: .color(Color(hex: "#FFE394").opacity(0.32)))
        context.fill(Path(ellipseIn: CGRect(x: 266, y: 88, width: 108, height: 108)), with: .color(Color(hex: "#FFD96E").opacity(0.88)))
        // Bulb neck & brass socket
        context.fill(Path(roundedRect: CGRect(x: 294, y: 184, width: 52, height: 34), cornerRadius: 10), with: .color(Color(hex: "#FFD96E")))
        context.fill(Path(roundedRect: CGRect(x: 296, y: 214, width: 48, height: 24), cornerRadius: 6), with: .color(Color(hex: "#B59C84")))
        context.fill(Path(roundedRect: CGRect(x: 282, y: 238, width: 76, height: 42), cornerRadius: 14), with: .color(Color(hex: "#586882")))
        // Filament curve inside bulb
        var filament = Path()
        filament.move(to: CGPoint(x: 306, y: 192))
        filament.addLine(to: CGPoint(x: 306, y: 144))
        filament.addQuadCurve(to: CGPoint(x: 334, y: 144), control: CGPoint(x: 320, y: 126))
        filament.addLine(to: CGPoint(x: 334, y: 192))
        context.stroke(filament, with: .color(Color(hex: "#FFFDF8")), style: StrokeStyle(lineWidth: 4, lineCap: .round))

        // Left: Pastel Geometric Puzzle Blocks
        context.fill(Path(roundedRect: CGRect(x: 92, y: 238, width: 54, height: 42), cornerRadius: 8), with: .color(Color(hex: "#679E9A")))
        context.fill(Path(roundedRect: CGRect(x: 152, y: 246, width: 46, height: 34), cornerRadius: 8), with: .color(Color(hex: "#E69672")))
        var tri = Path()
        tri.move(to: CGPoint(x: 119, y: 196))
        tri.addLine(to: CGPoint(x: 148, y: 238))
        tri.addLine(to: CGPoint(x: 90, y: 238))
        tri.closeSubpath()
        context.fill(tri, with: .color(Color(hex: "#8F7FB8")))

        // Right: Mini Brass Desk Globe
        context.fill(Path(roundedRect: CGRect(x: 472, y: 266, width: 64, height: 14), cornerRadius: 7), with: .color(Color(hex: "#D99B3D")))
        context.stroke(Path(ellipseIn: CGRect(x: 462, y: 186, width: 84, height: 84)), with: .color(Color(hex: "#D99B3D")), lineWidth: 5)
        context.fill(Path(ellipseIn: CGRect(x: 470, y: 194, width: 68, height: 68)), with: .color(Color(hex: "#78B2B5")))
        context.fill(Path(ellipseIn: CGRect(x: 484, y: 208, width: 26, height: 20)), with: .color(Color(hex: "#A8D5A2")))
        context.fill(Path(ellipseIn: CGRect(x: 506, y: 232, width: 22, height: 18)), with: .color(Color(hex: "#A8D5A2")))

        drawSparkle(in: &context, center: CGPoint(x: 234, y: 92), radius: 11, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 406, y: 90), radius: 11, color: Color(hex: "#8F7FB8"))
    }

    // MARK: - 11. Leaf (leaf.fill): Sunlit Windowsill Plants & Watering Can

    private func drawLeafScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#EBF4E8", mid: "#F7F6EC", bottom: "#EAE5D2", glowCenter: CGPoint(x: 180, y: 80), glowHex: "#FFE7A8")
        drawArchedWindow(in: &context, x: 226, y: 24, w: 188, h: 252, skyHex: "#E3F2EC", sunHex: "#FFD57E")
        drawDesk(in: &context, y: 276, topHex: "#E3C096", frontHex: "#CFA87E")

        // Centerpiece: Lush Terracotta Monstera / Botanical Pot
        context.fill(Path(ellipseIn: CGRect(x: 250, y: 280, width: 140, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        drawLeaf(in: &context, origin: CGPoint(x: 316, y: 212), tip: CGPoint(x: 248, y: 122), width: 30, color: Color(hex: "#4C9668"))
        drawLeaf(in: &context, origin: CGPoint(x: 320, y: 208), tip: CGPoint(x: 322, y: 98), width: 32, color: Color(hex: "#5FAD7A"))
        drawLeaf(in: &context, origin: CGPoint(x: 324, y: 212), tip: CGPoint(x: 392, y: 128), width: 28, color: Color(hex: "#7AC28E"))
        drawLeaf(in: &context, origin: CGPoint(x: 312, y: 218), tip: CGPoint(x: 234, y: 176), width: 20, color: Color(hex: "#82C894"))
        drawLeaf(in: &context, origin: CGPoint(x: 328, y: 218), tip: CGPoint(x: 404, y: 180), width: 20, color: Color(hex: "#4A8F63"))
        var mainPot = Path()
        mainPot.move(to: CGPoint(x: 266, y: 214))
        mainPot.addLine(to: CGPoint(x: 374, y: 214))
        mainPot.addLine(to: CGPoint(x: 358, y: 284))
        mainPot.addLine(to: CGPoint(x: 282, y: 284))
        mainPot.closeSubpath()
        context.fill(mainPot, with: .color(Color(hex: "#D67449")))
        context.fill(Path(roundedRect: CGRect(x: 258, y: 206, width: 124, height: 16), cornerRadius: 8), with: .color(Color(hex: "#E6895E")))

        // Left: Small Cream Succulent Pot
        drawLeaf(in: &context, origin: CGPoint(x: 136, y: 238), tip: CGPoint(x: 108, y: 204), width: 13, color: Color(hex: "#6FB387"))
        drawLeaf(in: &context, origin: CGPoint(x: 138, y: 236), tip: CGPoint(x: 138, y: 194), width: 14, color: Color(hex: "#589E72"))
        drawLeaf(in: &context, origin: CGPoint(x: 140, y: 238), tip: CGPoint(x: 168, y: 206), width: 13, color: Color(hex: "#85C79B"))
        context.fill(Path(roundedRect: CGRect(x: 108, y: 234, width: 60, height: 48), cornerRadius: 16), with: .color(Color(hex: "#FFF9F0")))

        // Right: Warm Copper Watering Can + Gentle Water Drops
        context.fill(Path(ellipseIn: CGRect(x: 446, y: 280, width: 112, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.20)))
        var spout = Path()
        spout.move(to: CGPoint(x: 472, y: 248))
        spout.addLine(to: CGPoint(x: 422, y: 204))
        context.stroke(spout, with: .color(Color(hex: "#D99448")), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        var canHandle = Path()
        canHandle.move(to: CGPoint(x: 534, y: 222))
        canHandle.addCurve(to: CGPoint(x: 534, y: 266), control1: CGPoint(x: 568, y: 222), control2: CGPoint(x: 568, y: 266))
        context.stroke(canHandle, with: .color(Color(hex: "#D99448")), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        context.fill(Path(roundedRect: CGRect(x: 462, y: 214, width: 78, height: 68), cornerRadius: 18), with: .color(Color(hex: "#E6A556")))
        // Cute water droplets arcing from spout
        for (dx, dy) in [(408.0, 214.0), (398.0, 228.0), (412.0, 232.0)] {
            context.fill(Path(ellipseIn: CGRect(x: dx - 4, y: dy - 5, width: 8, height: 10)), with: .color(Color(hex: "#6FC2CC")))
        }

        drawSparkle(in: &context, center: CGPoint(x: 188, y: 106), radius: 11, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 454, y: 118), radius: 9, color: Color(hex: "#5FAD7A"))
    }

    // MARK: - 12. Drop (drop.fill): Crystal Water Carafe & Lemon Hydration Glass

    private func drawDropScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#E5F3F4", mid: "#F3F8F8", bottom: "#E4EEED", glowCenter: CGPoint(x: 470, y: 86), glowHex: "#FFF0C2")
        drawDesk(in: &context, y: 276, topHex: "#E2C49F", frontHex: "#CFA982")

        // Concentric water ripple accents behind carafe
        for (r, a) in [(112.0, 0.14), (82.0, 0.20)] {
            context.stroke(Path(ellipseIn: CGRect(x: 264 - r, y: 170 - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#59B5C2").opacity(a)), lineWidth: 2)
        }

        // Centerpiece Left: Tall Crystal Water Carafe with Citrus & Mint
        context.fill(Path(ellipseIn: CGRect(x: 184, y: 280, width: 156, height: 16)), with: .color(Color(hex: "#8F6A48").opacity(0.20)))
        var carafe = Path()
        carafe.move(to: CGPoint(x: 224, y: 118))
        carafe.addLine(to: CGPoint(x: 300, y: 118))
        carafe.addCurve(to: CGPoint(x: 326, y: 222), control1: CGPoint(x: 294, y: 158), control2: CGPoint(x: 326, y: 178))
        carafe.addQuadCurve(to: CGPoint(x: 308, y: 284), control: CGPoint(x: 326, y: 280))
        carafe.addLine(to: CGPoint(x: 216, y: 284))
        carafe.addQuadCurve(to: CGPoint(x: 198, y: 222), control: CGPoint(x: 198, y: 280))
        carafe.addCurve(to: CGPoint(x: 224, y: 118), control1: CGPoint(x: 198, y: 178), control2: CGPoint(x: 230, y: 158))
        carafe.closeSubpath()
        context.fill(carafe, with: .color(Color.white.opacity(0.76)))
        context.drawLayer { layer in
            layer.clip(to: carafe)
            var water = Path()
            water.move(to: CGPoint(x: 180, y: 182))
            water.addQuadCurve(to: CGPoint(x: 344, y: 182), control: CGPoint(x: 262, y: 168))
            water.addLine(to: CGPoint(x: 344, y: 292))
            water.addLine(to: CGPoint(x: 180, y: 292))
            water.closeSubpath()
            layer.fill(water, with: .color(Color(hex: "#72C7D1").opacity(0.58)))
            // Floating lemon slice & mint leaf inside carafe
            layer.fill(Path(ellipseIn: CGRect(x: 222, y: 212, width: 38, height: 38)), with: .color(Color(hex: "#F6CE58")))
            layer.fill(Path(ellipseIn: CGRect(x: 228, y: 218, width: 26, height: 26)), with: .color(Color(hex: "#FFF5BE")))
            drawLeaf(in: &layer, origin: CGPoint(x: 268, y: 244), tip: CGPoint(x: 298, y: 212), width: 12, color: Color(hex: "#4FA67A"))
        }
        context.stroke(carafe, with: .color(Color(hex: "#A8D6DC")), lineWidth: 3.5)
        // Cork stopper
        context.fill(Path(roundedRect: CGRect(x: 238, y: 98, width: 48, height: 24), cornerRadius: 8), with: .color(Color(hex: "#D6A16E")))

        // Right: Clear Drinking Glass with Ice Cubes & Lemon Wedge
        context.fill(Path(ellipseIn: CGRect(x: 386, y: 280, width: 102, height: 14)), with: .color(Color(hex: "#8F6A48").opacity(0.20)))
        context.fill(Path(ellipseIn: CGRect(x: 452, y: 170, width: 42, height: 42)), with: .color(Color(hex: "#F6CE58")))
        context.fill(Path(ellipseIn: CGRect(x: 458, y: 176, width: 30, height: 30)), with: .color(Color(hex: "#FFF5BE")))
        var glass = Path()
        glass.move(to: CGPoint(x: 392, y: 188))
        glass.addLine(to: CGPoint(x: 476, y: 188))
        glass.addLine(to: CGPoint(x: 462, y: 284))
        glass.addLine(to: CGPoint(x: 406, y: 284))
        glass.closeSubpath()
        context.fill(glass, with: .color(Color.white.opacity(0.75)))
        context.drawLayer { layer in
            layer.clip(to: glass)
            layer.fill(Path(CGRect(x: 386, y: 216, width: 96, height: 74)), with: .color(Color(hex: "#5FBDC9").opacity(0.60)))
            // Two soft ice cubes
            layer.fill(Path(roundedRect: CGRect(x: 410, y: 222, width: 22, height: 22), cornerRadius: 5), with: .color(Color.white.opacity(0.55)))
            layer.fill(Path(roundedRect: CGRect(x: 438, y: 234, width: 20, height: 20), cornerRadius: 5), with: .color(Color.white.opacity(0.45)))
        }
        context.stroke(glass, with: .color(Color(hex: "#A8D6DC")), lineWidth: 3)

        // Floating Pure Water Drop Emblem + Bubbles
        var drop = Path()
        drop.move(to: CGPoint(x: 374, y: 84))
        drop.addCurve(to: CGPoint(x: 396, y: 122), control1: CGPoint(x: 388, y: 102), control2: CGPoint(x: 396, y: 112))
        drop.addCurve(to: CGPoint(x: 374, y: 142), control1: CGPoint(x: 396, y: 134), control2: CGPoint(x: 386, y: 142))
        drop.addCurve(to: CGPoint(x: 352, y: 122), control1: CGPoint(x: 362, y: 142), control2: CGPoint(x: 352, y: 134))
        drop.addCurve(to: CGPoint(x: 374, y: 84), control1: CGPoint(x: 352, y: 112), control2: CGPoint(x: 360, y: 102))
        drop.closeSubpath()
        context.fill(drop, with: .color(Color(hex: "#4FAEC0")))
        drawSparkle(in: &context, center: CGPoint(x: 422, y: 98), radius: 10, color: Color(hex: "#E8A849"))
    }

    // MARK: - 13. Moon & Stars (moon.stars.fill): Cozy Night Window, Lamp & Pillow

    private func drawMoonStarsScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#E4E1EE", mid: "#EFE9F0", bottom: "#E5DACD", glowCenter: CGPoint(x: 164, y: 200), glowHex: "#FFE1A0")
        drawArchedWindow(in: &context, x: 406, y: 26, w: 186, h: 248, skyHex: "#2A3658", sunHex: "#FFE194", isNight: true)

        // Soft bed / nightstand foreground
        drawDesk(in: &context, y: 278, topHex: "#D6B08E", frontHex: "#C29874")

        // Left: Warm Mushroom Bedside Lamp
        context.fill(Path(ellipseIn: CGRect(x: 92, y: 138, width: 148, height: 148)), with: .color(Color(hex: "#FFE19A").opacity(0.38)))
        context.fill(Path(roundedRect: CGRect(x: 148, y: 214, width: 36, height: 66), cornerRadius: 14), with: .color(Color(hex: "#FFF8EC")))
        var mushroomCap = Path()
        mushroomCap.addArc(center: CGPoint(x: 166, y: 218), radius: 58, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        mushroomCap.closeSubpath()
        context.fill(mushroomCap, with: .color(Color(hex: "#F2B66D")))

        // Centerpiece: Plush Stacked Pillows & Soft Folded Blanket
        context.fill(Path(roundedRect: CGRect(x: 244, y: 204, width: 158, height: 76), cornerRadius: 34), with: .color(Color(hex: "#FFFDF9")))
        context.stroke(Path(roundedRect: CGRect(x: 244, y: 204, width: 158, height: 76), cornerRadius: 34), with: .color(Color(hex: "#E2D5C5")), lineWidth: 3)
        context.fill(Path(roundedRect: CGRect(x: 266, y: 222, width: 146, height: 60), cornerRadius: 28), with: .color(Color(hex: "#C5D2E6")))
        // Folded blanket edge
        context.fill(Path(roundedRect: CGRect(x: 234, y: 256, width: 206, height: 28), cornerRadius: 14), with: .color(Color(hex: "#8F9FC2")))

        // Right: Warm Chamomile Sleep Tea Cup
        context.fill(Path(roundedRect: CGRect(x: 478, y: 236, width: 52, height: 44), cornerRadius: 16), with: .color(Color(hex: "#FFF9EE")))
        var sleepSteam = Path()
        sleepSteam.move(to: CGPoint(x: 504, y: 228))
        sleepSteam.addCurve(to: CGPoint(x: 504, y: 194), control1: CGPoint(x: 494, y: 216), control2: CGPoint(x: 514, y: 206))
        context.stroke(sleepSteam, with: .color(Color(hex: "#FFFFFF").opacity(0.8)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))

        // Floating Golden Crescent Moon & Stars
        context.fill(Path(ellipseIn: CGRect(x: 292, y: 80, width: 54, height: 54)), with: .color(Color(hex: "#F4C458")))
        context.fill(Path(ellipseIn: CGRect(x: 308, y: 74, width: 48, height: 48)), with: .color(Color(hex: "#ECE7F0")))
        drawSparkle(in: &context, center: CGPoint(x: 356, y: 92), radius: 11, color: Color(hex: "#F4C458"))
        drawSparkle(in: &context, center: CGPoint(x: 258, y: 112), radius: 8, color: Color(hex: "#8F9FC2"))
    }

    // MARK: - 14. Sun (sun.max.fill): Morning Sunrise Window & Vintage Alarm Clock

    private func drawSunMaxScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#FCE8C8", mid: "#FDF4E2", bottom: "#F4E1C6", glowCenter: CGPoint(x: 320, y: 120), glowHex: "#FFD479")

        // Open morning window with rising golden sun
        context.fill(Path(roundedRect: CGRect(x: 130, y: 34, width: 380, height: 244), cornerRadius: 20), with: .color(Color(hex: "#FFF9EE")))
        context.fill(Path(roundedRect: CGRect(x: 146, y: 48, width: 348, height: 220), cornerRadius: 12), with: .color(Color(hex: "#FCE7BE")))

        // Rising sun disc + sunbeams
        context.fill(Path(ellipseIn: CGRect(x: 246, y: 106, width: 148, height: 148)), with: .color(Color(hex: "#FFBE5C")))
        for angle in stride(from: -150.0, through: -30.0, by: 30.0) {
            let rad = angle * .pi / 180.0
            var ray = Path()
            ray.move(to: CGPoint(x: 320 + cos(rad) * 86, y: 180 + sin(rad) * 86))
            ray.addLine(to: CGPoint(x: 320 + cos(rad) * 112, y: 180 + sin(rad) * 112))
            context.stroke(ray, with: .color(Color(hex: "#FFBE5C").opacity(0.75)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }

        // Soft sunrise hills inside window
        var sHill = Path()
        sHill.move(to: CGPoint(x: 146, y: 232))
        sHill.addQuadCurve(to: CGPoint(x: 494, y: 226), control: CGPoint(x: 320, y: 196))
        sHill.addLine(to: CGPoint(x: 494, y: 268))
        sHill.addLine(to: CGPoint(x: 146, y: 268))
        sHill.closeSubpath()
        context.fill(sHill, with: .color(Color(hex: "#E6A876")))

        // Billowing cream curtains left & right
        var leftCurtain = Path()
        leftCurtain.move(to: CGPoint(x: 130, y: 34))
        leftCurtain.addLine(to: CGPoint(x: 214, y: 34))
        leftCurtain.addQuadCurve(to: CGPoint(x: 162, y: 278), control: CGPoint(x: 204, y: 160))
        leftCurtain.addLine(to: CGPoint(x: 130, y: 278))
        leftCurtain.closeSubpath()
        context.fill(leftCurtain, with: .color(Color(hex: "#FFFDF9").opacity(0.92)))

        var rightCurtain = Path()
        rightCurtain.move(to: CGPoint(x: 510, y: 34))
        rightCurtain.addLine(to: CGPoint(x: 426, y: 34))
        rightCurtain.addQuadCurve(to: CGPoint(x: 478, y: 278), control: CGPoint(x: 436, y: 160))
        rightCurtain.addLine(to: CGPoint(x: 510, y: 278))
        rightCurtain.closeSubpath()
        context.fill(rightCurtain, with: .color(Color(hex: "#FFFDF9").opacity(0.92)))

        // Windowsill
        drawDesk(in: &context, y: 276, topHex: "#E5BA8C", frontHex: "#D4A16F")

        // Centerpiece: Charming Vintage Twin-Bell Alarm Clock
        context.fill(Path(ellipseIn: CGRect(x: 264, y: 280, width: 112, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.24)))
        // Twin bells on top
        context.fill(Path(ellipseIn: CGRect(x: 268, y: 174, width: 34, height: 34)), with: .color(Color(hex: "#E8A849")))
        context.fill(Path(ellipseIn: CGRect(x: 338, y: 174, width: 34, height: 34)), with: .color(Color(hex: "#E8A849")))
        // Feet
        var feet = Path()
        feet.move(to: CGPoint(x: 290, y: 268))
        feet.addLine(to: CGPoint(x: 280, y: 282))
        feet.move(to: CGPoint(x: 350, y: 268))
        feet.addLine(to: CGPoint(x: 360, y: 282))
        context.stroke(feet, with: .color(Color(hex: "#E8A849")), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        // Clock body
        context.fill(Path(ellipseIn: CGRect(x: 272, y: 184, width: 96, height: 96)), with: .color(Color(hex: "#D96B43")))
        context.fill(Path(ellipseIn: CGRect(x: 284, y: 196, width: 72, height: 72)), with: .color(Color(hex: "#FFFDF8")))
        // Clock hands at 07:00
        var hands = Path()
        hands.move(to: CGPoint(x: 320, y: 232))
        hands.addLine(to: CGPoint(x: 320, y: 208))
        hands.move(to: CGPoint(x: 320, y: 232))
        hands.addLine(to: CGPoint(x: 306, y: 244))
        context.stroke(hands, with: .color(Color(hex: "#3E2F26")), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        context.fill(Path(ellipseIn: CGRect(x: 315, y: 227, width: 10, height: 10)), with: .color(Color(hex: "#D96B43")))

        drawSparkle(in: &context, center: CGPoint(x: 224, y: 176), radius: 10, color: Color(hex: "#FFF9EE"))
        drawSparkle(in: &context, center: CGPoint(x: 418, y: 172), radius: 10, color: Color(hex: "#FFF9EE"))
    }

    // MARK: - 15. Heart (heart.fill): Blooming Vase, Vital Heart & Warm Letter

    private func drawHeartScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#FCE8E2", mid: "#FDF3EE", bottom: "#F3E0D6", glowCenter: CGPoint(x: 320, y: 120), glowHex: "#FFD2C2")

        // Subtle heartbeat wave across backdrop
        var ecg = Path()
        ecg.move(to: CGPoint(x: 48, y: 132))
        ecg.addLine(to: CGPoint(x: 220, y: 132))
        ecg.addLine(to: CGPoint(x: 242, y: 112))
        ecg.addLine(to: CGPoint(x: 262, y: 150))
        ecg.addLine(to: CGPoint(x: 286, y: 92))
        ecg.addLine(to: CGPoint(x: 308, y: 144))
        ecg.addLine(to: CGPoint(x: 326, y: 132))
        ecg.addLine(to: CGPoint(x: 592, y: 132))
        context.stroke(ecg, with: .color(Color(hex: "#E27664").opacity(0.28)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))

        drawDesk(in: &context, y: 276)

        // Left: Ceramic Vase with Blooming Coral & Peach Tulips
        context.fill(Path(ellipseIn: CGRect(x: 138, y: 280, width: 104, height: 14)), with: .color(Color(hex: "#9E6A3C").opacity(0.20)))
        for (fx, fy, cHex) in [(168.0, 144.0, "#E67262"), (194.0, 126.0, "#F29C7E"), (218.0, 152.0, "#E8A849")] {
            var stem = Path()
            stem.move(to: CGPoint(x: 190, y: 214))
            stem.addQuadCurve(to: CGPoint(x: fx, y: fy + 16), control: CGPoint(x: (190 + fx) * 0.5, y: 184))
            context.stroke(stem, with: .color(Color(hex: "#5E9E75")), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: fx - 16, y: fy - 16, width: 32, height: 34)), with: .color(Color(hex: cHex)))
        }
        drawLeaf(in: &context, origin: CGPoint(x: 186, y: 214), tip: CGPoint(x: 144, y: 180), width: 13, color: Color(hex: "#67A97C"))
        // Vase body
        context.fill(Path(roundedRect: CGRect(x: 158, y: 206, width: 64, height: 78), cornerRadius: 24), with: .color(Color(hex: "#FFF9F2")))
        context.fill(Path(CGRect(x: 158, y: 238, width: 64, height: 14)), with: .color(Color(hex: "#F2B6A0")))

        // Centerpiece: Warm Envelope Sealed with a Coral Heart
        context.fill(Path(ellipseIn: CGRect(x: 276, y: 280, width: 196, height: 15)), with: .color(Color(hex: "#9E6A3C").opacity(0.22)))
        context.fill(Path(roundedRect: CGRect(x: 286, y: 198, width: 176, height: 86), cornerRadius: 14), with: .color(Color(hex: "#FFFDF9")))
        context.stroke(Path(roundedRect: CGRect(x: 286, y: 198, width: 176, height: 86), cornerRadius: 14), with: .color(Color(hex: "#E6CBB8")), lineWidth: 3)
        var flap = Path()
        flap.move(to: CGPoint(x: 292, y: 204))
        flap.addLine(to: CGPoint(x: 374, y: 248))
        flap.addLine(to: CGPoint(x: 456, y: 204))
        context.stroke(flap, with: .color(Color(hex: "#E6CBB8")), style: StrokeStyle(lineWidth: 3, lineJoin: .round))

        // Floating Luminous Coral Heart Emblem above
        let hcx: CGFloat = 374
        let hcy: CGFloat = 124
        context.fill(Path(ellipseIn: CGRect(x: hcx - 42, y: hcy - 42, width: 84, height: 84)), with: .color(Color(hex: "#E66D5E").opacity(0.14)))
        var bigHeart = Path()
        bigHeart.move(to: CGPoint(x: hcx, y: hcy + 26))
        bigHeart.addCurve(to: CGPoint(x: hcx - 32, y: hcy - 6), control1: CGPoint(x: hcx - 26, y: hcy + 12), control2: CGPoint(x: hcx - 32, y: hcy + 4))
        bigHeart.addCurve(to: CGPoint(x: hcx, y: hcy - 12), control1: CGPoint(x: hcx - 32, y: hcy - 24), control2: CGPoint(x: hcx - 8, y: hcy - 26))
        bigHeart.addCurve(to: CGPoint(x: hcx + 32, y: hcy - 6), control1: CGPoint(x: hcx + 8, y: hcy - 26), control2: CGPoint(x: hcx + 32, y: hcy - 24))
        bigHeart.addCurve(to: CGPoint(x: hcx, y: hcy + 26), control1: CGPoint(x: hcx + 32, y: hcy + 4), control2: CGPoint(x: hcx + 26, y: hcy + 12))
        bigHeart.closeSubpath()
        context.fill(bigHeart, with: .color(Color(hex: "#E66D5E")))

        // Tiny wax seal heart on envelope
        context.fill(Path(ellipseIn: CGRect(x: 362, y: 234, width: 24, height: 24)), with: .color(Color(hex: "#E66D5E")))

        drawSparkle(in: &context, center: CGPoint(x: 440, y: 98), radius: 11, color: Color(hex: "#E8A849"))
        drawSparkle(in: &context, center: CGPoint(x: 304, y: 96), radius: 9, color: Color(hex: "#E66D5E"))
    }

    // MARK: - 16. Music (music.note): Vintage Vinyl Record Player & Headphones

    private func drawMusicScene(in context: inout GraphicsContext) {
        fillWarmBackdrop(in: &context, top: "#F5EAE2", mid: "#FCF4EC", bottom: "#EEDCC8", glowCenter: CGPoint(x: 240, y: 120), glowHex: "#FFE1A4")

        // Subtle warm soundwave arcs in background
        for (r, a) in [(126.0, 0.12), (96.0, 0.18)] {
            context.stroke(Path(ellipseIn: CGRect(x: 256 - r, y: 176 - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#D46B39").opacity(a)), lineWidth: 2.2)
        }

        drawDesk(in: &context, y: 276, topHex: "#DCA978", frontHex: "#C79260")

        // Centerpiece Left: Walnut Vintage Vinyl Turntable
        context.fill(Path(ellipseIn: CGRect(x: 108, y: 280, width: 276, height: 16)), with: .color(Color(hex: "#8F5D32").opacity(0.24)))
        context.fill(Path(roundedRect: CGRect(x: 116, y: 204, width: 260, height: 80), cornerRadius: 16), with: .color(Color(hex: "#8C5A3C")))
        context.fill(Path(roundedRect: CGRect(x: 126, y: 196, width: 240, height: 22), cornerRadius: 8), with: .color(Color(hex: "#A66E4C")))

        // Spinning Vinyl Disc rising proudly from turntable
        context.fill(Path(ellipseIn: CGRect(x: 150, y: 114, width: 158, height: 158)), with: .color(Color(hex: "#322B29")))
        context.stroke(Path(ellipseIn: CGRect(x: 166, y: 130, width: 126, height: 126)), with: .color(Color.white.opacity(0.14)), lineWidth: 2)
        context.stroke(Path(ellipseIn: CGRect(x: 184, y: 148, width: 90, height: 90)), with: .color(Color.white.opacity(0.12)), lineWidth: 2)
        // Coral center label
        context.fill(Path(ellipseIn: CGRect(x: 201, y: 165, width: 56, height: 56)), with: .color(Color(hex: "#E26D50")))
        context.fill(Path(ellipseIn: CGRect(x: 223, y: 187, width: 12, height: 12)), with: .color(Color(hex: "#FFF8EC")))

        // Brass Tonearm
        context.fill(Path(ellipseIn: CGRect(x: 326, y: 166, width: 24, height: 24)), with: .color(Color(hex: "#E6AD4F")))
        var tonearm = Path()
        tonearm.move(to: CGPoint(x: 338, y: 178))
        tonearm.addLine(to: CGPoint(x: 288, y: 226))
        context.stroke(tonearm, with: .color(Color(hex: "#E6AD4F")), style: StrokeStyle(lineWidth: 6, lineCap: .round))

        // Right: Cozy Pastel Over-Ear Headphones
        context.fill(Path(ellipseIn: CGRect(x: 422, y: 278, width: 136, height: 16)), with: .color(Color(hex: "#8F5D32").opacity(0.22)))
        var headband = Path()
        headband.addArc(center: CGPoint(x: 490, y: 240), radius: 52, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        context.stroke(headband, with: .color(Color(hex: "#357A7E")), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        context.fill(Path(roundedRect: CGRect(x: 428, y: 230, width: 26, height: 50), cornerRadius: 12), with: .color(Color(hex: "#E69A72")))
        context.fill(Path(roundedRect: CGRect(x: 526, y: 230, width: 26, height: 50), cornerRadius: 12), with: .color(Color(hex: "#E69A72")))

        // Floating Musical Notes + Sparkles
        drawMusicNote(in: &context, origin: CGPoint(x: 376, y: 118), scale: 1.0, color: Color(hex: "#D46B39"))
        drawMusicNote(in: &context, origin: CGPoint(x: 452, y: 102), scale: 0.85, color: Color(hex: "#357A7E"))
        drawSparkle(in: &context, center: CGPoint(x: 334, y: 84), radius: 10, color: Color(hex: "#E8A849"))
    }

    private func drawMusicNote(in context: inout GraphicsContext, origin: CGPoint, scale: CGFloat, color: Color) {
        let x = origin.x
        let y = origin.y
        // Twin eighth note
        context.fill(Path(ellipseIn: CGRect(x: x - 14 * scale, y: y + 12 * scale, width: 18 * scale, height: 13 * scale)), with: .color(color))
        context.fill(Path(ellipseIn: CGRect(x: x + 16 * scale, y: y + 6 * scale, width: 18 * scale, height: 13 * scale)), with: .color(color))
        var stems = Path()
        stems.move(to: CGPoint(x: x + 2 * scale, y: y + 18 * scale))
        stems.addLine(to: CGPoint(x: x + 2 * scale, y: y - 20 * scale))
        stems.addLine(to: CGPoint(x: x + 32 * scale, y: y - 26 * scale))
        stems.addLine(to: CGPoint(x: x + 32 * scale, y: y + 12 * scale))
        context.stroke(stems, with: .color(color), style: StrokeStyle(lineWidth: 5 * scale, lineCap: .round, lineJoin: .round))
    }
}

private struct HabitTaskDetailContent: View {
    let task: TaskItem
    let habit: HabitModel

    private var stats: HabitStatistics { HabitStatisticsCalculator.statistics(for: habit) }
    private var tint: Color { Color.weekyiiEmphasis(hex: habit.colorHex) }
    private var isDoneToday: Bool { task.zone == .complete }
    private var weekDays: [HabitWeekStripDay] { HabitWeekStripDay.currentWeek(for: habit) }

    /// Share of this week's scheduled days already completed (0...1).
    private var weekRatio: Double {
        let scheduled = weekDays.filter { $0.state != .rest }
        guard !scheduled.isEmpty else { return isDoneToday ? 1 : 0 }
        let done = scheduled.filter { $0.state == .completed }.count
        return Double(done) / Double(scheduled.count)
    }

    private var isCentered: Bool { habit.category == .mindfulness }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            headerCard
            rhythmCard
            if habit.scheduleKind != .once {
                statsCard
            }
        }
    }

    // MARK: Header

    private var headerCard: some View {
        WeekCard(accentColor: tint) {
            if isCentered {
                VStack(spacing: WeekSpacing.sm) {
                    hero.frame(width: 120, height: 96)
                    titleBlock(alignment: .center)
                    Text(String(localized: "habit.detail.mindfulness.line", defaultValue: "慢一点。这一件事，今天只为它留出时间。"))
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(alignment: .center, spacing: WeekSpacing.md) {
                    hero.frame(width: 84, height: 84)
                    titleBlock(alignment: .leading)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func titleBlock(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(habit.name)
                .font(.system(size: 22, weight: .semibold, design: .serif))
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
            Text(habit.category.displayName + " · " + habit.scheduleSummary)
                .font(.caption)
                .foregroundStyle(Color.textSecondary)
                .lineLimit(2)
            statusChip
        }
    }

    private var statusChip: some View {
        Text(isDoneToday
             ? String(localized: "habit.detail.status.done", defaultValue: "今日已打卡")
             : String(localized: "habit.detail.status.pending", defaultValue: "今日待打卡"))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isDoneToday ? Color.accentGreen : tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background((isDoneToday ? Color.accentGreen : tint).opacity(0.12), in: Capsule())
    }

    @ViewBuilder
    private var hero: some View {
        switch habit.category {
        case .fitness:
            HabitHeroRings(outer: weekRatio, inner: Double(stats.currentStreak) / Double(max(stats.longestStreak, 1)), tint: tint)
        case .learning:
            HabitHeroBooks(completed: stats.completedCount, isDoneToday: isDoneToday, tint: tint)
        case .mindfulness:
            HabitHeroBreath(tint: tint)
        case .health:
            HabitHeroDrop(fill: weekRatio, tint: tint)
        case .creativity:
            HabitHeroSparks(lit: stats.completedCount, tint: tint)
        case .social:
            HabitHeroCircles(isTogether: isDoneToday, tint: tint)
        case .productivity:
            HabitHeroTarget(rate: stats.completionRate ?? 0, tint: tint)
        }
    }

    // MARK: Rhythm

    @ViewBuilder
    private var rhythmCard: some View {
        switch habit.scheduleKind {
        case .weekly:
            WeekCard {
                sectionLabel(
                    String(localized: "habit.detail.rhythm.week", defaultValue: "本周节奏"),
                    trailing: "\(weekDays.filter { $0.state == .completed }.count) / \(weekDays.filter { $0.state != .rest }.count)"
                )
                HabitDetailWeekStrip(days: weekDays, tint: tint)
            }
        case .monthly:
            WeekCard {
                sectionLabel(Date().formatted(.dateTime.month(.wide)), trailing: monthProgressText)
                HabitDetailMonthGrid(habit: habit, tint: tint)
            }
        case .once:
            WeekCard {
                VStack(spacing: WeekSpacing.xs) {
                    Text(String(localized: "habit.detail.once.label", defaultValue: "约定的那一天"))
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                    if let date = habit.startDate {
                        Text(date.formatted(.dateTime.month(.defaultDigits)) + " · " + date.formatted(.dateTime.day()))
                            .font(.system(size: 40, weight: .regular, design: .serif))
                            .foregroundStyle(tint)
                    }
                    Text(isDoneToday
                         ? String(localized: "habit.detail.once.done", defaultValue: "已经完成，这个习惯就此圆满")
                         : String(localized: "habit.detail.once.today", defaultValue: "就是今天，完成后这个习惯自然结束"))
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var monthProgressText: String {
        let days = HabitDetailMonthGrid.monthStates(for: habit)
        let scheduled = days.filter { $0.state != .rest }
        return "\(scheduled.filter { $0.state == .completed }.count) / \(scheduled.count)"
    }

    // MARK: Stats

    private var statsCard: some View {
        WeekCard {
            HStack(spacing: 0) {
                if habit.scheduleKind == .weekly {
                    statItem("\(stats.currentStreak)", String(localized: "habit.detail.stat.current_streak", defaultValue: "当前连续"))
                    statItem("\(stats.longestStreak)", String(localized: "habit.detail.stat.longest_streak", defaultValue: "最长连续"))
                } else {
                    statItem("\(stats.completedCount)", String(localized: "habit.detail.stat.completed", defaultValue: "累计完成"))
                    statItem("\(stats.missedCount)", String(localized: "habit.detail.stat.missed", defaultValue: "中断"))
                }
                statItem(
                    stats.completionRatePercent.map { "\($0)%" } ?? "—",
                    String(localized: "habit.detail.stat.rate", defaultValue: "完成率")
                )
            }
        }
    }

    private func statItem(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 22, weight: .regular, design: .serif))
                .foregroundStyle(Color.textPrimary)
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(Color.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func sectionLabel(_ title: String, trailing: String) -> some View {
        HStack {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.textTertiary)
            Spacer()
            Text(trailing)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.textTertiary)
                .monospacedDigit()
        }
    }
}

// MARK: Rhythm modules

private struct HabitDetailWeekStrip: View {
    let days: [HabitWeekStripDay]
    let tint: Color

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    HabitDayMark(state: day.state, tint: tint)
                        .frame(width: 26, height: 26)
                    Text(WeekyiiWeekday.localizedSymbol(for: day.isoWeekday))
                        .font(.system(size: 11, weight: day.isToday ? .semibold : .regular))
                        .foregroundStyle(day.isToday ? Color.weekyiiPrimary : Color.textTertiary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct HabitDetailMonthGrid: View {
    let habit: HabitModel
    let tint: Color

    struct Cell: Identifiable {
        let id: String
        let day: Int
        let isToday: Bool
        let state: HabitWeekStripDay.State
    }

    /// Same rules as the week strip, applied to every day of the current month.
    @MainActor
    static func monthStates(for habit: HabitModel, today: Date = Date()) -> [Cell] {
        let calendar = WeekyiiTimeZone.calendar
        let todayStart = today.startOfDay
        guard let interval = calendar.dateInterval(of: .month, for: todayStart) else { return [] }
        let start = habit.startDate?.startOfDay
        var statusByDay: [String: HabitDayRecordStatus] = [:]
        for record in habit.records {
            statusByDay[record.dayId] = record.status
        }
        var cells: [Cell] = []
        var cursor = interval.start.startOfDay
        while cursor < interval.end {
            let dayId = cursor.dayId
            let isToday = dayId == todayStart.dayId
            let state: HabitWeekStripDay.State
            if let start, cursor >= start, habit.isScheduled(on: cursor) {
                switch statusByDay[dayId] {
                case .completed: state = .completed
                case .missed: state = .missed
                case .pending: state = cursor < todayStart ? .missed : .pendingToday
                case nil: state = isToday ? .pendingToday : (cursor < todayStart ? .missed : .upcoming)
                }
            } else {
                state = .rest
            }
            cells.append(Cell(id: dayId, day: calendar.component(.day, from: cursor), isToday: isToday, state: state))
            cursor = cursor.addingDays(1)
        }
        return cells
    }

    var body: some View {
        let cells = Self.monthStates(for: habit)
        let leading = cells.first.flatMap { WeekyiiDayId.date(from: $0.id)?.isoWeekday }.map { $0 - 1 } ?? 0
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(1...7, id: \.self) { weekday in
                    Text(WeekyiiWeekday.localizedSymbol(for: weekday))
                        .font(.system(size: 9))
                        .foregroundStyle(Color.textTertiary)
                }
                ForEach(0..<leading, id: \.self) { index in
                    Color.clear.frame(height: 26).id("lead-\(index)")
                }
                ForEach(cells) { cell in
                    ZStack {
                        HabitDayMark(state: cell.state, tint: tint, shape: .rounded)
                        Text("\(cell.day)")
                            .font(.system(size: 10, weight: cell.isToday ? .bold : .regular))
                            .foregroundStyle(cell.state == .completed ? .white : Color.textSecondary)
                    }
                    .frame(height: 26)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct HabitDayMark: View {
    enum MarkShape { case circle, rounded }

    let state: HabitWeekStripDay.State
    let tint: Color
    var shape: MarkShape = .circle

    var body: some View {
        switch state {
        case .completed:
            base.fill(tint)
        case .missed:
            base.fill(Color.taskDDL.opacity(0.3))
        case .pendingToday:
            base.stroke(tint, style: StrokeStyle(lineWidth: 2, dash: [3, 2.5])).padding(1)
        case .upcoming:
            base.fill(tint.opacity(0.14))
        case .rest:
            if shape == .rounded {
                base.fill(Color.backgroundTertiary.opacity(0.5))
            } else {
                Circle().fill(Color.backgroundTertiary).frame(width: 7, height: 7)
            }
        }
    }

    private var base: AnyShape {
        shape == .circle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

// MARK: Category heroes (decorative, derived from existing statistics)

private struct HabitHeroRings: View {
    let outer: Double
    let inner: Double
    let tint: Color

    var body: some View {
        ZStack {
            ring(progress: outer, lineWidth: 9, inset: 0, color: tint)
            ring(progress: inner, lineWidth: 7, inset: 15, color: Color.accentOrange)
        }
        .accessibilityHidden(true)
    }

    private func ring(progress: Double, lineWidth: CGFloat, inset: CGFloat, color: Color) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0.001), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(inset + lineWidth / 2)
    }
}

private struct HabitHeroBooks: View {
    let completed: Int
    let isDoneToday: Bool
    let tint: Color

    private let heights: [CGFloat] = [0.72, 0.86, 0.64, 0.8, 0.7, 0.9, 0.6]

    var body: some View {
        let solid = min(completed, 6)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<solid, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(tint.opacity(index.isMultiple(of: 2) ? 1 : 0.6))
                    .frame(width: 9)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .scaleEffect(y: heights[index % heights.count], anchor: .bottom)
            }
            if !isDoneToday {
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(tint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    .frame(width: 9)
                    .scaleEffect(y: 0.66, anchor: .bottom)
            }
            if solid == 0 && isDoneToday {
                RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: 9).scaleEffect(y: 0.7, anchor: .bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

private struct HabitHeroBreath: View {
    let tint: Color
    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    @State private var inhale = false

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { index in
                Circle()
                    .fill(tint.opacity([0.08, 0.12, 0.2, 0.5][index]))
                    .scaleEffect(CGFloat(4 - index) / 4 * (inhale ? 1 : 0.88))
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                inhale = true
            }
        }
        .accessibilityHidden(true)
    }
}

private struct HabitHeroDrop: View {
    let fill: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Image(systemName: "drop.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(tint.opacity(0.15))
                Rectangle()
                    .fill(tint)
                    .frame(height: proxy.size.height * min(max(fill, 0.06), 1))
                    .mask(alignment: .bottom) {
                        Image(systemName: "drop.fill")
                            .resizable()
                            .scaledToFit()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityHidden(true)
    }
}

private struct HabitHeroSparks: View {
    let lit: Int
    let tint: Color

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(0..<9, id: \.self) { index in
                Image(systemName: "sparkle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(index < min(lit, 9) ? tint : tint.opacity(0.15))
                    .rotationEffect(.degrees(Double(index * 17 % 40) - 20))
            }
        }
        .padding(4)
        .accessibilityHidden(true)
    }
}

private struct HabitHeroCircles: View {
    let isTogether: Bool
    let tint: Color

    var body: some View {
        let offset: CGFloat = isTogether ? 9 : 18
        ZStack {
            Circle().fill(tint.opacity(0.35)).frame(width: 46, height: 46).offset(x: -offset)
            Circle().fill(tint.opacity(0.75)).frame(width: 46, height: 46).offset(x: offset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

private struct HabitHeroTarget: View {
    let rate: Double
    let tint: Color

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .stroke(tint.opacity(0.2 + Double(index) * 0.15), lineWidth: 2)
                    .padding(CGFloat(index) * 13 + 6)
            }
            Circle()
                .trim(from: 0, to: min(max(rate, 0.001), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(3)
            Circle().fill(tint).frame(width: 12, height: 12)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Focus Execution Mode Quick Switch

private struct FocusModeSwitchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// One-click Strict ↔ Flexible execution mode toggle embedded in the Today Focus Zone header.
/// Each theme (Classic + all 7 VIP skins) renders a signature physical or digital switch craft.
private struct FocusExecutionModeSwitch: View {
    let mode: ExecutionMode
    let hasVIPAccess: Bool
    let theme: WeekTheme
    let onToggle: () -> Void

    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var sliderNamespace

    private var isFlexible: Bool { mode == .flexible }
    private var strictTitle: String { String(localized: "execution.mode.strict.short", defaultValue: "严格") }
    private var flexibleTitle: String { String(localized: "execution.mode.flexible.short", defaultValue: "灵动") }

    var body: some View {
        Button(action: onToggle) {
            switchContent
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .animation(.spring(response: 0.36, dampingFraction: 0.78), value: isFlexible)
        }
        .buttonStyle(FocusModeSwitchButtonStyle())
        .fixedSize(horizontal: true, vertical: true)
        .accessibilityIdentifier("focusExecutionModeSwitch")
        .accessibilityLabel(String(localized: "execution.mode.switch.label", defaultValue: "切换执行模式"))
        .accessibilityValue(mode.displayName)
        .accessibilityHint(
            hasVIPAccess
                ? "点按在严格模式与灵动模式之间一键切换"
                : "点按查看或试用灵动模式 VIP 服务"
        )
    }

    @ViewBuilder
    private var switchContent: some View {
        if skin.isQuenya {
            quenyaCartoucheSwitch
        } else if skin.glyphs == .astrolabe {
            astrolabeVernierSwitch
        } else if skin.glyphs == .cat {
            catCushionSwitch
        } else {
            switch theme {
            case .brutal:
                brutalRockerSwitch
            case .neon:
                neonLaserSwitch
            case .paper:
                paperStampSwitch
            case .celadon:
                celadonKilnSwitch
            case .terminal:
                terminalConsoleSwitch
            default:
                classicGlassSwitch
            }
        }
    }

    // MARK: 1. Classic Themes (Frosted Glass Dual-Capsule)

    private var classicGlassSwitch: some View {
        HStack(spacing: 2) {
            classicSegment(
                title: strictTitle,
                icon: "lock.fill",
                isActive: !isFlexible,
                showsVIPBadge: false
            )
            classicSegment(
                title: flexibleTitle,
                icon: "sparkles",
                isActive: isFlexible,
                showsVIPBadge: !hasVIPAccess
            )
        }
        .padding(2.5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.20))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.85)
        )
    }

    private func classicSegment(title: String, icon: String, isActive: Bool, showsVIPBadge: Bool) -> some View {
        HStack(spacing: showsVIPBadge ? 2.5 : 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .bold))
            Text(title)
                .font(.system(size: 11, weight: isActive ? .bold : .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundColor(isActive ? Color(hex: "#D98200") : Color(hex: "#FFD86B"))
            }
        }
        .foregroundColor(isActive ? Color.weekyiiPrimary : Color.white.opacity(0.88))
        .padding(.horizontal, showsVIPBadge ? 6.5 : 8)
        .padding(.vertical, 4)
        .background {
            if isActive {
                Capsule(style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.16), radius: 3, x: 0, y: 1)
                    .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
            }
        }
    }

    // MARK: 2. Quenya (Elven Gilded Cartouche & Filigree Talisman)

    private var quenyaCartoucheSwitch: some View {
        let goldTop = Color(hex: "#F2D594")
        let goldMid = Color(hex: "#D6AD60")
        let goldDeep = Color(hex: "#8F6A28")
        let recess = Color(hex: "#0F1D16")
        let activeInk = Color(hex: "#19130C")
        let idleInk = Color(hex: "#EAD8B1")
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

        return HStack(spacing: 2) {
            quenyaSegment(
                title: strictTitle,
                glyph: .caradhras,
                isActive: !isFlexible,
                goldTop: goldTop,
                goldMid: goldMid,
                activeInk: activeInk,
                idleInk: idleInk,
                showsVIPBadge: false
            )
            // Tiny Eärendil four-point diamond divider
            Text("✦")
                .font(.system(size: 8))
                .foregroundColor(goldMid.opacity(0.65))
            quenyaSegment(
                title: flexibleTitle,
                glyph: .brooch,
                isActive: isFlexible,
                goldTop: goldTop,
                goldMid: goldMid,
                activeInk: activeInk,
                idleInk: idleInk,
                showsVIPBadge: !hasVIPAccess
            )
        }
        .padding(2.5)
        .background(shape.fill(recess.opacity(0.88)))
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [goldTop.opacity(0.85), goldMid.opacity(0.65), goldDeep.opacity(0.85)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.1
            )
        )
    }

    private func quenyaSegment(
        title: String,
        glyph: LotrGlyph,
        isActive: Bool,
        goldTop: Color,
        goldMid: Color,
        activeInk: Color,
        idleInk: Color,
        showsVIPBadge: Bool
    ) -> some View {
        let segShape = RoundedRectangle(cornerRadius: 4.5, style: .continuous)
        return HStack(spacing: showsVIPBadge ? 2.5 : 3.5) {
            LotrGlyphView(glyph: glyph)
                .frame(width: 10.5, height: 10.5)
            Text(title)
                .font(.system(size: 10.5, weight: isActive ? .bold : .medium, design: .serif))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 7.5, weight: .bold))
            }
        }
        .foregroundColor(isActive ? activeInk : idleInk.opacity(0.88))
        .padding(.horizontal, showsVIPBadge ? 6 : 7.5)
        .padding(.vertical, 3.5)
        .background {
            if isActive {
                segShape
                    .fill(
                        LinearGradient(
                            colors: [goldTop, goldMid],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        segShape.strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                    )
                    .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
            }
        }
    }

    // MARK: 3. Astrolabe (Brass Alidade Vernier Dial Switch)

    private var astrolabeVernierSwitch: some View {
        let brassLight = Color(hex: "#F4D590")
        let brass = Color(hex: "#E5B968")
        let brassDark = Color(hex: "#9E7024")
        let midnight = Color(hex: "#0A1326")
        let starlight = Color(hex: "#DCE7FA")

        return HStack(spacing: 2) {
            astrolabeSegment(
                title: strictTitle,
                glyph: .sundial,
                isActive: !isFlexible,
                brassLight: brassLight,
                brass: brass,
                midnight: midnight,
                starlight: starlight,
                showsVIPBadge: false
            )
            Circle()
                .fill(brass.opacity(0.55))
                .frame(width: 3, height: 3)
            astrolabeSegment(
                title: flexibleTitle,
                glyph: .comet,
                isActive: isFlexible,
                brassLight: brassLight,
                brass: brass,
                midnight: midnight,
                starlight: starlight,
                showsVIPBadge: !hasVIPAccess
            )
        }
        .padding(2.5)
        .background(
            Capsule(style: .continuous)
                .fill(midnight.opacity(0.88))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [brassLight.opacity(0.9), brass.opacity(0.6), brassDark.opacity(0.9)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
    }

    private func astrolabeSegment(
        title: String,
        glyph: AstrolabeGlyph,
        isActive: Bool,
        brassLight: Color,
        brass: Color,
        midnight: Color,
        starlight: Color,
        showsVIPBadge: Bool
    ) -> some View {
        HStack(spacing: showsVIPBadge ? 2.5 : 3.5) {
            AstrolabeGlyphView(glyph: glyph)
                .frame(width: 10.5, height: 10.5)
            Text(title)
                .font(.system(size: 10.5, weight: isActive ? .bold : .medium, design: .serif))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 7.5, weight: .bold))
            }
        }
        .foregroundColor(isActive ? midnight : starlight.opacity(0.88))
        .padding(.horizontal, showsVIPBadge ? 6.5 : 8)
        .padding(.vertical, 3.5)
        .background {
            if isActive {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [brassLight, brass],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.42), lineWidth: 0.5)
                    )
                    .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
            }
        }
    }

    // MARK: 4. Cat (Plump Marshmallow Paw-Cushion Pill Switch)

    private var catCushionSwitch: some View {
        let gingerDeep = Color(hex: "#8F3D14")
        let gingerInk = Color(hex: "#C55D27")
        let cream = Color(hex: "#FFFDF9")
        let softApricot = Color(hex: "#FFEAD9")

        return HStack(spacing: 2) {
            catSegment(
                title: strictTitle,
                glyph: .curl,
                isActive: !isFlexible,
                gingerInk: gingerInk,
                cream: cream,
                softApricot: softApricot,
                showsVIPBadge: false
            )
            catSegment(
                title: flexibleTitle,
                glyph: .paw,
                isActive: isFlexible,
                gingerInk: gingerInk,
                cream: cream,
                softApricot: softApricot,
                showsVIPBadge: !hasVIPAccess
            )
        }
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(gingerDeep.opacity(0.32))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(cream.opacity(0.42), lineWidth: 1.0)
        )
    }

    private func catSegment(
        title: String,
        glyph: CatGlyph,
        isActive: Bool,
        gingerInk: Color,
        cream: Color,
        softApricot: Color,
        showsVIPBadge: Bool
    ) -> some View {
        HStack(spacing: showsVIPBadge ? 2.5 : 3.5) {
            CatGlyphView(glyph: glyph)
                .frame(width: 11, height: 11)
            Text(title)
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 7.5, weight: .bold))
            }
        }
        .foregroundColor(isActive ? gingerInk : cream.opacity(0.92))
        .padding(.horizontal, showsVIPBadge ? 6.5 : 8)
        .padding(.vertical, 4)
        .background {
            if isActive {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [cream, softApricot],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color.black.opacity(0.14), radius: 2.5, x: 0, y: 1.5)
                    .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
            }
        }
    }

    // MARK: 5. Brutal (Neo-Brutalist Bauhaus Hard-Edge Rocker Switch)

    private var brutalRockerSwitch: some View {
        let black = Color(hex: "#111111")
        let yellow = Color(hex: "#FFD43B")
        let cobalt = Color(hex: "#2B50FF")
        let white = Color(hex: "#FFFFFF")
        let rect = RoundedRectangle(cornerRadius: 2)

        return HStack(spacing: 0) {
            // Strict segment
            HStack(spacing: 3) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9.5, weight: .black))
                Text(strictTitle)
                    .font(.system(size: 11, weight: .black))
            }
            .foregroundColor(!isFlexible ? yellow : black)
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background {
                if !isFlexible {
                    Rectangle().fill(black)
                        .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                }
            }

            Rectangle()
                .fill(black)
                .frame(width: 2, height: 22)
                .zIndex(1)

            // Flexible segment
            HStack(spacing: !hasVIPAccess ? 2.5 : 3) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .black))
                Text(flexibleTitle)
                    .font(.system(size: 10.5, weight: .black))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if !hasVIPAccess {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 7.5, weight: .black))
                }
            }
            .foregroundColor(isFlexible ? white : black)
            .padding(.horizontal, !hasVIPAccess ? 6.5 : 8)
            .padding(.vertical, 4.5)
            .background {
                if isFlexible {
                    Rectangle().fill(cobalt)
                        .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                }
            }
        }
        .background(white)
        .clipShape(rect)
        .overlay(rect.strokeBorder(black, lineWidth: 2))
        .background(
            rect.fill(black).offset(x: 2.5, y: 2.5)
        )
    }

    // MARK: 6. Neon (Cyberpunk Dual-Laser Capsule Switch)

    private var neonLaserSwitch: some View {
        let cyan = Color(hex: "#00F0FF")
        let magenta = Color(hex: "#FF4DA6")
        let voidBg = Color(hex: "#070B16")
        let darkInk = Color(hex: "#04121A")

        return HStack(spacing: 2) {
            // Strict segment (Cyan Laser)
            HStack(spacing: 3.5) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 9.5, weight: .bold))
                Text(strictTitle)
                    .font(.system(size: 11, weight: .bold))
            }
            .foregroundColor(!isFlexible ? darkInk : cyan.opacity(0.88))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                if !isFlexible {
                    Capsule(style: .continuous)
                        .fill(cyan)
                        .shadow(color: cyan.opacity(0.55), radius: 6, x: 0, y: 0)
                        .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                }
            }

            // Flexible segment (Magenta Laser)
            HStack(spacing: !hasVIPAccess ? 2.5 : 3.5) {
                Image(systemName: "bolt.horizontal.fill")
                    .font(.system(size: 9, weight: .bold))
                Text(flexibleTitle)
                    .font(.system(size: 10.5, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if !hasVIPAccess {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 7.5, weight: .bold))
                }
            }
            .foregroundColor(isFlexible ? Color.white : magenta.opacity(0.92))
            .padding(.horizontal, !hasVIPAccess ? 6.5 : 8)
            .padding(.vertical, 4)
            .background {
                if isFlexible {
                    Capsule(style: .continuous)
                        .fill(magenta)
                        .shadow(color: magenta.opacity(0.65), radius: 7, x: 0, y: 0)
                        .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                }
            }
        }
        .padding(2.5)
        .background(
            Capsule(style: .continuous)
                .fill(voidBg.opacity(0.92))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [cyan, magenta],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: 1.2
                )
        )
    }

    // MARK: 7. Paper (Letterpress Hankō Stamp & Editorial Ticket Switch)

    private var paperStampSwitch: some View {
        let isDark = colorScheme == .dark
        let vermilion = isDark ? Color(hex: "#E0705F") : Color(hex: "#B23A2E")
        let charcoal = isDark ? Color(hex: "#F0EADF") : Color(hex: "#2C2A26")
        let paperBg = isDark ? Color(hex: "#1B1917") : Color(hex: "#FBF6EC")
        let rule = isDark ? Color(hex: "#4A453D") : Color(hex: "#D6C9B4")
        let activeText = isDark ? Color(hex: "#1B1917") : Color(hex: "#FFFDF8")
        let shape = RoundedRectangle(cornerRadius: 2)

        return HStack(spacing: 0) {
            HStack(spacing: 3) {
                Image(systemName: "seal.fill")
                    .font(.system(size: 8.5))
                Text(strictTitle)
                    .font(.system(size: 11, weight: !isFlexible ? .bold : .regular, design: .serif))
            }
            .foregroundColor(!isFlexible ? activeText : charcoal.opacity(0.75))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                if !isFlexible {
                    Rectangle().fill(charcoal)
                        .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                }
            }

            Rectangle()
                .fill(rule)
                .frame(width: 1, height: 18)
                .zIndex(1)

            HStack(spacing: !hasVIPAccess ? 2.5 : 3) {
                Image(systemName: "scribble.variable")
                    .font(.system(size: 8.5))
                Text(flexibleTitle)
                    .font(.system(size: 10.5, weight: isFlexible ? .bold : .regular, design: .serif))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if !hasVIPAccess {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 7.5))
                }
            }
            .foregroundColor(isFlexible ? Color(hex: "#FFFDF8") : vermilion)
            .padding(.horizontal, !hasVIPAccess ? 6.5 : 8)
            .padding(.vertical, 4)
            .background {
                if isFlexible {
                    Rectangle().fill(vermilion)
                        .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                }
            }
        }
        .background(shape.fill(paperBg))
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(isFlexible ? vermilion : rule, lineWidth: 1.1)
        )
    }

    // MARK: 8. Celadon (Song Ru-Ware Porcelain & Kintsugi Gold Seal Switch)

    private var celadonKilnSwitch: some View {
        let glazeDark = Color(hex: "#0D1E21")
        let celadonMist = Color(hex: "#D9EAE6")
        let kintsugiTop = Color(hex: "#F2D79A")
        let kintsugiMid = Color(hex: "#D5A75C")
        let kintsugiDeep = Color(hex: "#946D2E")

        return HStack(spacing: 2) {
            celadonSegment(
                title: strictTitle,
                icon: "lock.fill",
                isActive: !isFlexible,
                kintsugiTop: kintsugiTop,
                kintsugiMid: kintsugiMid,
                glazeDark: glazeDark,
                celadonMist: celadonMist,
                showsVIPBadge: false
            )
            Circle()
                .fill(kintsugiMid.opacity(0.60))
                .frame(width: 3, height: 3)
            celadonSegment(
                title: flexibleTitle,
                icon: "sparkles",
                isActive: isFlexible,
                kintsugiTop: kintsugiTop,
                kintsugiMid: kintsugiMid,
                glazeDark: glazeDark,
                celadonMist: celadonMist,
                showsVIPBadge: !hasVIPAccess
            )
        }
        .padding(2.5)
        .background(
            Capsule(style: .continuous)
                .fill(glazeDark.opacity(0.84))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [kintsugiTop.opacity(0.88), kintsugiMid.opacity(0.60), kintsugiDeep.opacity(0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.05
                )
        )
    }

    private func celadonSegment(
        title: String,
        icon: String,
        isActive: Bool,
        kintsugiTop: Color,
        kintsugiMid: Color,
        glazeDark: Color,
        celadonMist: Color,
        showsVIPBadge: Bool
    ) -> some View {
        HStack(spacing: showsVIPBadge ? 2.5 : 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .bold))
            Text(title)
                .font(.system(size: 10.5, weight: isActive ? .bold : .medium, design: .serif))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 7.5, weight: .bold))
            }
        }
        .foregroundColor(isActive ? glazeDark : celadonMist.opacity(0.90))
        .padding(.horizontal, showsVIPBadge ? 6.5 : 8)
        .padding(.vertical, 3.5)
        .background {
            if isActive {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [kintsugiTop, kintsugiMid],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.42), lineWidth: 0.5)
                    )
                    .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
            }
        }
    }

    // MARK: 9. Terminal (Retro CRT ASCII Bracket Selector)

    private var terminalConsoleSwitch: some View {
        let phosphor = Color(hex: "#33FF66")
        let amber = Color(hex: "#FFB000")
        let consoleBg = Color(hex: "#05100A")
        let dimGreen = Color(hex: "#7FB892")

        return HStack(spacing: 0) {
            Text(verbatim: !isFlexible ? "[\(strictTitle)]" : " \(strictTitle) ")
                .font(.system(size: 11, weight: !isFlexible ? .bold : .regular, design: .monospaced))
                .foregroundColor(!isFlexible ? consoleBg : dimGreen)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background {
                    if !isFlexible {
                        Rectangle().fill(phosphor)
                            .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                    }
                }

            Rectangle()
                .fill(phosphor.opacity(0.65))
                .frame(width: 1, height: 20)
                .zIndex(1)

            HStack(spacing: 2) {
                Text(verbatim: isFlexible ? "[\(flexibleTitle)]" : " \(flexibleTitle) ")
                    .font(.system(size: 11, weight: isFlexible ? .bold : .regular, design: .monospaced))
                if !hasVIPAccess {
                    Text(verbatim: "*")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(amber)
                }
            }
            .foregroundColor(isFlexible ? consoleBg : (hasVIPAccess ? dimGreen : amber))
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background {
                if isFlexible {
                    Rectangle().fill(amber)
                        .matchedGeometryEffect(id: "modeThumb", in: sliderNamespace)
                }
            }
        }
        .background(consoleBg)
        .overlay(
            Rectangle()
                .strokeBorder(isFlexible ? amber : phosphor, lineWidth: 1.0)
        )
    }
}

private struct MoveToSuspendedBoxSheet: View {
    let taskTitle: String
    let initialCountdownDays: Int
    let onConfirm: (Int) -> Void
    let onCancel: () -> Void

    @State private var countdownDays: Int

    init(
        taskTitle: String,
        initialCountdownDays: Int,
        onConfirm: @escaping (Int) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.taskTitle = taskTitle
        self.initialCountdownDays = max(1, min(120, initialCountdownDays))
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _countdownDays = State(initialValue: max(1, min(120, initialCountdownDays)))
    }

    private var deadlineDateText: String {
        let calendar = Calendar(identifier: .iso8601)
        let target = calendar.date(
            byAdding: .day,
            value: countdownDays,
            to: calendar.startOfDay(for: Date())
        ) ?? Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd"
        return formatter.string(from: target)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(taskTitle)
                        .font(.headline)
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(2)
                    Text("决定截止日：\(deadlineDateText) 23:59")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.textSecondary)
                }

                VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                    Text(String(localized: "flexible.suspend.deadline.title", defaultValue: "保留期限"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.textPrimary)

                    let presets = SuspendedCountdownPreset.options(includingDefault: initialCountdownDays)
                    HStack(spacing: WeekSpacing.xs) {
                        ForEach(presets, id: \.self) { days in
                            let selected = countdownDays == days
                            Button {
                                countdownDays = days
                            } label: {
                                Text("\(days) 天")
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(selected ? Color.weekyiiOnPrimary : Color.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule()
                                            .fill(selected ? Color.weekyiiPrimary : Color.backgroundSecondary)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Stepper(value: $countdownDays, in: 1...120) {
                        Text("倒计时 \(countdownDays) 天")
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                    }
                    .padding(.top, 4)
                }

                Spacer(minLength: 0)

                Button {
                    onConfirm(countdownDays)
                } label: {
                    Text(String(localized: "flexible.action.move_to_suspended", defaultValue: "转入悬置箱"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.weekyiiOnPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: WeekRadius.scaled(14), style: .continuous)
                                .fill(Color.weekyiiPrimary)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("confirmMoveToSuspendedButton")
            }
            .padding(WeekSpacing.lg)
            .navigationTitle(String(localized: "flexible.action.move_to_suspended", defaultValue: "转入悬置箱"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "action.cancel")) {
                        onCancel()
                    }
                }
            }
        }
    }
}

private struct FocusFilePreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct FocusQuickLookSheet: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
            1
        }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
            url as NSURL
        }
    }
}

// MARK: - Today Completed Celebration Choreography (Theme-Specific, GPU-Only)

/// Pure value-type visual style mapping every `WeekTheme` to its dedicated
/// completion ceremony language. Keeps the view layer declarative and testable.
enum CelebrationThemeStyle: Equatable {
    case classic
    case quenya
    case astrolabe
    case cat
    case terminal
    case brutal
    case neon
    case paper
    case celadon

    enum ShockwaveKind: Equatable {
        case concentricCircles
        case engravedGoldOrbits
        case counterRotatingAstrolabe
        case sharpTerminalFrames
        case brutalistSquares
        case neonDualRings
        case inkBloom
    }

    enum SweepKind: Equatable {
        case diagonalSheen(Color)
        case verticalScanline(Color)
        case horizontalLaser(Color, Color)
        case none
    }

    enum EmblemEntrance: Equatable {
        /// Pops outward from tiny (`0.18 -> 1.0`) with elastic overshoot.
        case elasticPop(damping: Double)
        /// Slams down from above (`1.75 -> 1.0`) like an ink seal or brutalist stamp.
        case stampImpact(restingTilt: Double)
        /// Crisp polar rotation (`-45° -> 0°`) into alignment.
        case orbitalLock
    }

    init(theme: WeekTheme) {
        switch theme {
        case .quenya, .lotr, .ring:
            self = .quenya
        case .astrolabe:
            self = .astrolabe
        case .cat:
            self = .cat
        case .terminal:
            self = .terminal
        case .brutal:
            self = .brutal
        case .neon:
            self = .neon
        case .paper:
            self = .paper
        case .celadon:
            self = .celadon
        default:
            self = .classic
        }
    }

    var shockwaveKind: ShockwaveKind {
        switch self {
        case .classic, .cat: return .concentricCircles
        case .quenya: return .engravedGoldOrbits
        case .astrolabe: return .counterRotatingAstrolabe
        case .terminal: return .sharpTerminalFrames
        case .brutal: return .brutalistSquares
        case .neon: return .neonDualRings
        case .paper, .celadon: return .inkBloom
        }
    }

    var sweepKind: SweepKind {
        switch self {
        case .classic: return .diagonalSheen(Color.white.opacity(0.32))
        case .quenya: return .diagonalSheen(Color(hex: "#F6D992").opacity(0.34))
        case .astrolabe: return .diagonalSheen(Color(hex: "#E6C67A").opacity(0.30))
        case .cat: return .diagonalSheen(Color(hex: "#FFF1D6").opacity(0.32))
        case .terminal: return .verticalScanline(Color(hex: "#4ADE80").opacity(0.42))
        case .brutal: return .diagonalSheen(Color.white.opacity(0.45))
        case .neon: return .horizontalLaser(Color(hex: "#00F5FF"), Color(hex: "#FF2A85"))
        case .paper: return .none
        case .celadon: return .diagonalSheen(Color(hex: "#ECCB88").opacity(0.32))
        }
    }

    var emblemEntrance: EmblemEntrance {
        switch self {
        case .classic, .quenya, .neon, .celadon: return .elasticPop(damping: 0.52)
        case .cat: return .elasticPop(damping: 0.45)
        case .astrolabe: return .orbitalLock
        case .terminal: return .elasticPop(damping: 0.78)
        case .brutal: return .stampImpact(restingTilt: -2)
        case .paper: return .stampImpact(restingTilt: -5)
        }
    }

    var showsSunburstRays: Bool {
        switch self {
        case .paper: return false
        default: return true
        }
    }

    var statusAccentText: String? {
        switch self {
        case .quenya: return "\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010}"
        case .terminal: return "[OK] DAY_COMPLETED · EXIT 0"
        case .celadon: return "窑火落定 · 温润如初"
        default: return nil
        }
    }

    func paletteColor(at index: Int) -> Color {
        switch self {
        case .classic:
            switch index % 4 {
            case 0: return .weekyiiOnFeature
            case 1: return .weekyiiPrimaryLight
            case 2: return .accentGreen
            default: return Color.white.opacity(0.95)
            }
        case .quenya:
            switch index % 4 {
            case 0: return Color(hex: "#F6D992")
            case 1: return Color(hex: "#E5B45B")
            case 2: return Color(hex: "#FFF6DE")
            default: return Color(hex: "#C98A3A")
            }
        case .astrolabe:
            switch index % 4 {
            case 0: return Color(hex: "#E8C97E")
            case 1: return Color(hex: "#9AD8FF")
            case 2: return Color(hex: "#FFF6E5")
            default: return Color(hex: "#C8A055")
            }
        case .celadon:
            switch index % 4 {
            case 0: return Color(hex: "#ECCB88")
            case 1: return Color(hex: "#8AD0C8")
            case 2: return Color(hex: "#F7FBF9")
            default: return Color(hex: "#C89B54")
            }
        case .cat:
            switch index % 4 {
            case 0: return Color(hex: "#FFB86B")
            case 1: return Color(hex: "#FF8A65")
            case 2: return Color(hex: "#FFF2DF")
            default: return Color(hex: "#FFD39B")
            }
        case .terminal:
            switch index % 4 {
            case 0: return Color(hex: "#4ADE80")
            case 1: return Color(hex: "#22C55E")
            case 2: return Color(hex: "#BBF7D0")
            default: return Color(hex: "#86EFAC")
            }
        case .brutal:
            switch index % 4 {
            case 0: return Color(hex: "#FFE600")
            case 1: return Color(hex: "#FF3B30")
            case 2: return Color.black
            default: return Color.white
            }
        case .neon:
            switch index % 4 {
            case 0: return Color(hex: "#00F5FF")
            case 1: return Color(hex: "#FF2A85")
            case 2: return Color(hex: "#B8FF00")
            default: return Color.white
            }
        case .paper:
            switch index % 4 {
            case 0: return Color(hex: "#C83E2B")
            case 1: return Color(hex: "#A83222")
            case 2: return Color(hex: "#5E4F43")
            default: return Color(hex: "#D96A54")
            }
        }
    }

    var coreFlashColors: [Color] {
        switch self {
        case .neon:
            return [Color(hex: "#00F5FF").opacity(0.65), Color(hex: "#FF2A85").opacity(0.35), .clear]
        case .terminal:
            return [Color(hex: "#4ADE80").opacity(0.55), Color(hex: "#22C55E").opacity(0.25), .clear]
        case .paper:
            return [Color(hex: "#C83E2B").opacity(0.35), Color(hex: "#C83E2B").opacity(0.12), .clear]
        case .quenya, .astrolabe, .celadon:
            return [Color(hex: "#FFF6DE").opacity(0.65), Color(hex: "#E5B45B").opacity(0.38), .clear]
        default:
            return [Color.white.opacity(0.65), Color.weekyiiPrimaryLight.opacity(0.35), .clear]
        }
    }
}

private struct CelebrationBurstParticle: Identifiable {
    enum ShapeKind { case circle, streamer, diamond, star }
    let id: Int
    let wave: Int
    let angleDegrees: Double
    let distance: CGFloat
    let dropY: CGFloat
    let size: CGFloat
    let shape: ShapeKind
    let spinDegrees: Double
    let tintIndex: Int

    /// Deterministic two-wave radial burst covering the full card width with zero
    /// runtime randomness or per-frame allocations.
    static let presets: [CelebrationBurstParticle] = [
        // Wave 1: 18 bold primary particles
        .init(id: 0, wave: 1, angleDegrees: -95, distance: 108, dropY: 16, size: 11, shape: .star, spinDegrees: 190, tintIndex: 0),
        .init(id: 1, wave: 1, angleDegrees: -72, distance: 132, dropY: 22, size: 12, shape: .streamer, spinDegrees: 240, tintIndex: 1),
        .init(id: 2, wave: 1, angleDegrees: -52, distance: 120, dropY: 18, size: 9, shape: .diamond, spinDegrees: -180, tintIndex: 2),
        .init(id: 3, wave: 1, angleDegrees: -32, distance: 148, dropY: 26, size: 13, shape: .streamer, spinDegrees: 290, tintIndex: 3),
        .init(id: 4, wave: 1, angleDegrees: -14, distance: 138, dropY: 20, size: 10, shape: .star, spinDegrees: -210, tintIndex: 0),
        .init(id: 5, wave: 1, angleDegrees: 6, distance: 152, dropY: 28, size: 12, shape: .streamer, spinDegrees: 260, tintIndex: 1),
        .init(id: 6, wave: 1, angleDegrees: 26, distance: 126, dropY: 24, size: 9.5, shape: .diamond, spinDegrees: 175, tintIndex: 2),
        .init(id: 7, wave: 1, angleDegrees: 48, distance: 116, dropY: 22, size: 8.5, shape: .circle, spinDegrees: 0, tintIndex: 3),
        .init(id: 8, wave: 1, angleDegrees: 72, distance: 102, dropY: 18, size: 11, shape: .streamer, spinDegrees: -220, tintIndex: 0),
        .init(id: 9, wave: 1, angleDegrees: 108, distance: 104, dropY: 18, size: 10, shape: .diamond, spinDegrees: 185, tintIndex: 1),
        .init(id: 10, wave: 1, angleDegrees: 132, distance: 122, dropY: 24, size: 9, shape: .circle, spinDegrees: 0, tintIndex: 2),
        .init(id: 11, wave: 1, angleDegrees: 154, distance: 142, dropY: 26, size: 12.5, shape: .streamer, spinDegrees: -275, tintIndex: 3),
        .init(id: 12, wave: 1, angleDegrees: 174, distance: 154, dropY: 22, size: 11, shape: .star, spinDegrees: 215, tintIndex: 0),
        .init(id: 13, wave: 1, angleDegrees: 194, distance: 140, dropY: 24, size: 12, shape: .streamer, spinDegrees: -250, tintIndex: 1),
        .init(id: 14, wave: 1, angleDegrees: 214, distance: 128, dropY: 20, size: 9.5, shape: .diamond, spinDegrees: 195, tintIndex: 2),
        .init(id: 15, wave: 1, angleDegrees: 234, distance: 134, dropY: 18, size: 12, shape: .streamer, spinDegrees: -230, tintIndex: 3),
        .init(id: 16, wave: 1, angleDegrees: 254, distance: 114, dropY: 14, size: 10, shape: .star, spinDegrees: 170, tintIndex: 0),
        .init(id: 17, wave: 1, angleDegrees: 286, distance: 106, dropY: 16, size: 8.5, shape: .circle, spinDegrees: 0, tintIndex: 1),

        // Wave 2 (+0.14s): 10 secondary sparkle pops
        .init(id: 18, wave: 2, angleDegrees: -82, distance: 86, dropY: 12, size: 9, shape: .star, spinDegrees: -160, tintIndex: 3),
        .init(id: 19, wave: 2, angleDegrees: -42, distance: 98, dropY: 16, size: 10, shape: .streamer, spinDegrees: 210, tintIndex: 0),
        .init(id: 20, wave: 2, angleDegrees: -4, distance: 108, dropY: 18, size: 8.5, shape: .diamond, spinDegrees: -175, tintIndex: 2),
        .init(id: 21, wave: 2, angleDegrees: 36, distance: 94, dropY: 16, size: 9, shape: .star, spinDegrees: 180, tintIndex: 1),
        .init(id: 22, wave: 2, angleDegrees: 88, distance: 78, dropY: 12, size: 7.5, shape: .circle, spinDegrees: 0, tintIndex: 3),
        .init(id: 23, wave: 2, angleDegrees: 140, distance: 96, dropY: 16, size: 10, shape: .streamer, spinDegrees: -200, tintIndex: 0),
        .init(id: 24, wave: 2, angleDegrees: 182, distance: 110, dropY: 18, size: 9.5, shape: .star, spinDegrees: 190, tintIndex: 2),
        .init(id: 25, wave: 2, angleDegrees: 222, distance: 98, dropY: 14, size: 8.5, shape: .diamond, spinDegrees: -165, tintIndex: 1),
        .init(id: 26, wave: 2, angleDegrees: 262, distance: 86, dropY: 12, size: 9.5, shape: .streamer, spinDegrees: 220, tintIndex: 3),
        .init(id: 27, wave: 2, angleDegrees: 312, distance: 90, dropY: 14, size: 8, shape: .circle, spinDegrees: 0, tintIndex: 0),
    ]

    var targetOffset: CGSize {
        let radians = angleDegrees * .pi / 180
        return CGSize(
            width: CGFloat(Foundation.cos(radians)) * distance,
            height: CGFloat(Foundation.sin(radians)) * distance + dropY
        )
    }
}

private struct TodayCompletedCelebrationSection: View {
    let completedTasks: [TaskItem]
    let theme: WeekTheme
    let reduceMotion: Bool
    @State private var replayToken = 0
    @State private var listRevealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.lg) {
            TodayCompletedCelebrationCard(
                theme: theme,
                reduceMotion: reduceMotion,
                replayToken: replayToken,
                onDebugReplay: {
                    replayToken &+= 1
                }
            )

            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.md) {
                    WeekSectionHeader(
                        systemImage: "checkmark.circle.fill",
                        title: String(localized: "complete.title"),
                        count: completedTasks.count,
                        tint: .accentGreen
                    )

                    CompleteZoneView(tasks: completedTasks)
                }
            }
            .scaleEffect(listRevealed || reduceMotion ? 1 : 0.95)
            .opacity(listRevealed || reduceMotion ? 1 : 0)
            .offset(y: listRevealed || reduceMotion ? 0 : 26)
        }
        .task(id: replayToken) {
            if reduceMotion {
                listRevealed = true
                return
            }
            listRevealed = false
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.44, dampingFraction: 0.78)) {
                listRevealed = true
            }
        }
    }
}

struct TodayCompletedCelebrationCard: View {
    let theme: WeekTheme
    let reduceMotion: Bool
    var replayToken: Int = 0
    var onDebugReplay: (() -> Void)? = nil

    @State private var cardRevealed = false
    @State private var emblemRevealed = false
    @State private var coreFlashExpanded = false
    @State private var ring1Expanded = false
    @State private var ring2Expanded = false
    @State private var ring3Expanded = false
    @State private var raysExpanded = false
    @State private var wave1Expanded = false
    @State private var wave2Expanded = false
    @State private var sweepProgress = false
    @State private var titleRevealed = false
    @State private var messageRevealed = false

    private let rayAngles: [Double] = [0, 45, 90, 135, 180, 225, 270, 315]
    private var style: CelebrationThemeStyle { CelebrationThemeStyle(theme: theme) }

    var body: some View {
        WeekCard(useGradient: true) {
            VStack(spacing: WeekSpacing.lg) {
                ZStack {
                    if !reduceMotion {
                        coreFlashLayer
                        shockwaveLayer
                        if style.showsSunburstRays {
                            sunburstRaysLayer
                        }
                        particleBurstLayer
                    }
                    emblemView
                        #if DEBUG
                        .onTapGesture {
                            onDebugReplay?()
                        }
                        #endif
                }
                .frame(height: 112)

                if let accentText = style.statusAccentText {
                    Text(accentText)
                        .font(style == .quenya
                              ? .custom("AlcarinTengwar-Regular", size: 15)
                              : .system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(style == .terminal ? Color(hex: "#4ADE80") : .weekyiiPrimaryLight.opacity(0.92))
                        .opacity(titleRevealed || reduceMotion ? 1 : 0)
                        .offset(y: titleRevealed || reduceMotion ? 0 : 8)
                }

                Text(String(localized: "completed.congratulations"))
                    .font(.titleMedium.weight(.bold))
                    .foregroundColor(.weekyiiOnFeature)
                    .scaleEffect(titleRevealed || reduceMotion ? 1.0 : 0.86)
                    .opacity(titleRevealed || reduceMotion ? 1 : 0)
                    .offset(y: titleRevealed || reduceMotion ? 0 : 16)

                Text(String(localized: "completed.message"))
                    .font(.bodyMedium)
                    .foregroundColor(.weekyiiOnFeatureSecondary)
                    .multilineTextAlignment(.center)
                    .opacity(messageRevealed || reduceMotion ? 1 : 0)
                    .offset(y: messageRevealed || reduceMotion ? 0 : 14)
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
        .overlay {
            if !reduceMotion {
                cardSweepOverlay
            }
        }
        .scaleEffect(cardRevealed || reduceMotion ? 1.0 : 0.84)
        .offset(y: cardRevealed || reduceMotion ? 0 : 24)
        .opacity(cardRevealed || reduceMotion ? 1 : 0)
        .task(id: "\(replayToken)-\(theme.rawValue)-\(reduceMotion)") {
            await playCelebrationSequence()
        }
    }

    // MARK: - Composable Theme Layers

    private var coreFlashLayer: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: style.coreFlashColors,
                    center: .center,
                    startRadius: 4,
                    endRadius: 66
                )
            )
            .frame(width: 132, height: 132)
            .scaleEffect(coreFlashExpanded ? 1.9 : 0.25)
            .opacity(coreFlashExpanded ? 0 : (emblemRevealed ? 0.95 : 0))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var shockwaveLayer: some View {
        switch style.shockwaveKind {
        case .concentricCircles:
            Circle()
                .stroke(style.paletteColor(at: 0).opacity(ring1Expanded ? 0 : 0.72), lineWidth: 3.5)
                .frame(width: 78, height: 78)
                .scaleEffect(ring1Expanded ? 2.45 : 0.35)
                .accessibilityHidden(true)
            Circle()
                .stroke(style.paletteColor(at: 1).opacity(ring2Expanded ? 0 : 0.75), lineWidth: 2.2)
                .frame(width: 68, height: 68)
                .scaleEffect(ring2Expanded ? 2.0 : 0.30)
                .accessibilityHidden(true)
            Circle()
                .stroke(style.paletteColor(at: 3).opacity(ring3Expanded ? 0 : 0.65), lineWidth: 1.5)
                .frame(width: 58, height: 58)
                .scaleEffect(ring3Expanded ? 1.6 : 0.25)
                .accessibilityHidden(true)

        case .engravedGoldOrbits:
            Circle()
                .stroke(Color(hex: "#F6D992").opacity(ring1Expanded ? 0 : 0.78), lineWidth: 3)
                .frame(width: 82, height: 82)
                .scaleEffect(ring1Expanded ? 2.4 : 0.38)
                .accessibilityHidden(true)
            Circle()
                .stroke(
                    Color(hex: "#E5B45B").opacity(ring2Expanded ? 0 : 0.85),
                    style: StrokeStyle(lineWidth: 2, dash: [6, 5])
                )
                .frame(width: 72, height: 72)
                .rotationEffect(.degrees(ring2Expanded ? 42 : 0))
                .scaleEffect(ring2Expanded ? 1.95 : 0.32)
                .accessibilityHidden(true)
            Circle()
                .stroke(Color(hex: "#FFF6DE").opacity(ring3Expanded ? 0 : 0.68), lineWidth: 1.5)
                .frame(width: 60, height: 60)
                .scaleEffect(ring3Expanded ? 1.55 : 0.28)
                .accessibilityHidden(true)

        case .counterRotatingAstrolabe:
            Circle()
                .stroke(
                    Color(hex: "#E8C97E").opacity(ring1Expanded ? 0 : 0.82),
                    style: StrokeStyle(lineWidth: 2.5, dash: [10, 6])
                )
                .frame(width: 86, height: 86)
                .rotationEffect(.degrees(ring1Expanded ? 54 : -12))
                .scaleEffect(ring1Expanded ? 2.35 : 0.42)
                .accessibilityHidden(true)
            Circle()
                .stroke(
                    Color(hex: "#9AD8FF").opacity(ring2Expanded ? 0 : 0.78),
                    style: StrokeStyle(lineWidth: 2, dash: [4, 5])
                )
                .frame(width: 72, height: 72)
                .rotationEffect(.degrees(ring2Expanded ? -66 : 12))
                .scaleEffect(ring2Expanded ? 1.90 : 0.34)
                .accessibilityHidden(true)
            Circle()
                .stroke(Color(hex: "#FFF6E5").opacity(ring3Expanded ? 0 : 0.65), lineWidth: 1.2)
                .frame(width: 58, height: 58)
                .scaleEffect(ring3Expanded ? 1.50 : 0.28)
                .accessibilityHidden(true)

        case .sharpTerminalFrames:
            RoundedRectangle(cornerRadius: 2)
                .stroke(Color(hex: "#4ADE80").opacity(ring1Expanded ? 0 : 0.85), lineWidth: 2.5)
                .frame(width: 76, height: 76)
                .scaleEffect(ring1Expanded ? 2.35 : 0.45)
                .accessibilityHidden(true)
            RoundedRectangle(cornerRadius: 2)
                .stroke(Color(hex: "#86EFAC").opacity(ring2Expanded ? 0 : 0.72), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                .frame(width: 66, height: 66)
                .scaleEffect(ring2Expanded ? 1.85 : 0.35)
                .accessibilityHidden(true)

        case .brutalistSquares:
            Rectangle()
                .stroke(Color.black.opacity(ring1Expanded ? 0 : 0.90), lineWidth: 4)
                .frame(width: 74, height: 74)
                .rotationEffect(.degrees(ring1Expanded ? 14 : 0))
                .scaleEffect(ring1Expanded ? 2.30 : 0.45)
                .accessibilityHidden(true)
            Rectangle()
                .stroke(Color(hex: "#FFE600").opacity(ring2Expanded ? 0 : 0.95), lineWidth: 3)
                .frame(width: 66, height: 66)
                .rotationEffect(.degrees(ring2Expanded ? -12 : 0))
                .scaleEffect(ring2Expanded ? 1.85 : 0.38)
                .accessibilityHidden(true)

        case .neonDualRings:
            Circle()
                .stroke(Color(hex: "#00F5FF").opacity(ring1Expanded ? 0 : 0.92), lineWidth: 3.2)
                .frame(width: 80, height: 80)
                .scaleEffect(ring1Expanded ? 2.45 : 0.35)
                .accessibilityHidden(true)
            Circle()
                .stroke(Color(hex: "#FF2A85").opacity(ring2Expanded ? 0 : 0.90), lineWidth: 2.6)
                .frame(width: 70, height: 70)
                .scaleEffect(ring2Expanded ? 2.05 : 0.30)
                .accessibilityHidden(true)
            Circle()
                .stroke(Color(hex: "#B8FF00").opacity(ring3Expanded ? 0 : 0.78), lineWidth: 1.6)
                .frame(width: 60, height: 60)
                .scaleEffect(ring3Expanded ? 1.65 : 0.25)
                .accessibilityHidden(true)

        case .inkBloom:
            Circle()
                .stroke(Color(hex: "#C83E2B").opacity(ring1Expanded ? 0 : 0.48), lineWidth: 4.5)
                .frame(width: 74, height: 74)
                .scaleEffect(ring1Expanded ? 1.95 : 0.65)
                .accessibilityHidden(true)
            Circle()
                .stroke(Color(hex: "#C83E2B").opacity(ring2Expanded ? 0 : 0.30), lineWidth: 2)
                .frame(width: 68, height: 68)
                .scaleEffect(ring2Expanded ? 1.55 : 0.70)
                .accessibilityHidden(true)
        }
    }

    private var sunburstRaysLayer: some View {
        ForEach(rayAngles, id: \.self) { angle in
            let rayWidth: CGFloat = style == .brutal ? 5 : (style == .terminal ? 3.5 : 3)
            let rayColor = style == .neon
                ? (Int(angle) % 90 == 0 ? Color(hex: "#00F5FF") : Color(hex: "#FF2A85"))
                : style.paletteColor(at: 0)
            Rectangle()
                .fill(rayColor.opacity(raysExpanded ? 0 : 0.85))
                .frame(width: rayWidth, height: raysExpanded ? 24 : 8)
                .clipShape(RoundedRectangle(cornerRadius: (style == .brutal || style == .terminal) ? 0 : 2))
                .offset(y: raysExpanded ? -78 : -24)
                .rotationEffect(.degrees(angle))
                .accessibilityHidden(true)
        }
    }

    private var particleBurstLayer: some View {
        ForEach(CelebrationBurstParticle.presets) { particle in
            let expanded = particle.wave == 1 ? wave1Expanded : wave2Expanded
            let active = style == .paper ? (particle.wave == 1 && particle.id % 2 == 0) : true
            if active {
                particleView(particle)
                    .offset(expanded ? particle.targetOffset : .zero)
                    .rotationEffect(.degrees(expanded ? particle.spinDegrees : 0))
                    .scaleEffect(expanded ? 0.65 : 0.20)
                    .opacity(expanded ? 0 : (emblemRevealed ? 1.0 : 0))
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var emblemView: some View {
        let initialScale: CGFloat = {
            switch style.emblemEntrance {
            case .elasticPop: return 0.18
            case .stampImpact: return 1.75
            case .orbitalLock: return 0.35
            }
        }()
        let initialRotation: Double = {
            switch style.emblemEntrance {
            case .elasticPop: return -26
            case .stampImpact: return 14
            case .orbitalLock: return -55
            }
        }()
        let restingRotation: Double = {
            switch style.emblemEntrance {
            case .stampImpact(let tilt): return tilt
            default: return 0
            }
        }()

        emblemArtwork
            .scaleEffect(emblemRevealed || reduceMotion ? 1.0 : initialScale)
            .rotationEffect(.degrees(emblemRevealed || reduceMotion ? restingRotation : initialRotation))
            .opacity(emblemRevealed || reduceMotion ? 1 : 0)
    }

    @ViewBuilder
    private var emblemArtwork: some View {
        switch style {
        case .quenya:
            ThemedSymbol(systemName: "party.popper.fill", glyph: .whiteTree, size: 64)
                .font(.system(size: 56))
                .foregroundColor(Color(hex: "#F6D992"))

        case .astrolabe:
            AstrolabeGlyphView(glyph: .northStar)
                .frame(width: 64, height: 64)
                .foregroundStyle(Color(hex: "#E8C97E"))

        case .celadon:
            CeladonGlyphView(glyph: .lotusBowl)
                .frame(width: 66, height: 66)
                .foregroundStyle(Color(hex: "#ECCB88"))

        case .cat:
            CatGlyphView(glyph: .paw)
                .frame(width: 64, height: 64)
                .foregroundStyle(Color.weekyiiOnFeature)

        case .terminal:
            HStack(spacing: 6) {
                Text("[")
                    .foregroundStyle(Color(hex: "#4ADE80").opacity(0.75))
                Image(systemName: "checkmark.rectangle.fill")
                    .foregroundStyle(Color(hex: "#4ADE80"))
                Text("]")
                    .foregroundStyle(Color(hex: "#4ADE80").opacity(0.75))
            }
            .font(.system(size: 38, weight: .bold, design: .monospaced))

        case .brutal:
            ZStack {
                Rectangle()
                    .fill(Color.black)
                    .frame(width: 68, height: 68)
                    .offset(x: 4, y: 4)
                Rectangle()
                    .fill(Color(hex: "#FFE600"))
                    .frame(width: 68, height: 68)
                    .overlay(Rectangle().stroke(Color.black, lineWidth: 3))
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 36, weight: .black))
                    .foregroundStyle(Color.black)
            }

        case .neon:
            Image(systemName: "sparkles")
                .font(.system(size: 56, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: "#00F5FF"), Color(hex: "#FF2A85")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

        case .paper:
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color(hex: "#C83E2B"), lineWidth: 3)
                    .frame(width: 66, height: 66)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color(hex: "#C83E2B").opacity(0.55), lineWidth: 1)
                    .frame(width: 58, height: 58)
                Image(systemName: "checkmark")
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(Color(hex: "#C83E2B"))
            }

        case .classic:
            ThemedSymbol(systemName: "party.popper.fill", glyph: .whiteTree, size: 62)
                .font(.system(size: 56))
                .foregroundColor(.weekyiiOnFeature)
        }
    }

    @ViewBuilder
    private var cardSweepOverlay: some View {
        switch style.sweepKind {
        case .diagonalSheen(let highlight):
            GeometryReader { proxy in
                LinearGradient(
                    colors: [.clear, highlight.opacity(0.28), highlight, highlight.opacity(0.28), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: max(proxy.size.width * 0.42, 110), height: proxy.size.height * 1.8)
                .rotationEffect(.degrees(22))
                .offset(
                    x: sweepProgress ? proxy.size.width + 140 : -proxy.size.width * 0.7,
                    y: -proxy.size.height * 0.4
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: WeekRadius.large, style: .continuous))

        case .verticalScanline(let color):
            GeometryReader { proxy in
                LinearGradient(
                    colors: [.clear, color, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: proxy.size.width, height: 34)
                .offset(y: sweepProgress ? proxy.size.height + 40 : -40)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

        case .horizontalLaser(let leading, let trailing):
            GeometryReader { proxy in
                LinearGradient(
                    colors: [.clear, leading.opacity(0.55), trailing.opacity(0.55), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: max(proxy.size.width * 0.48, 120), height: proxy.size.height)
                .offset(x: sweepProgress ? proxy.size.width + 120 : -proxy.size.width * 0.65)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: WeekRadius.large, style: .continuous))

        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private func particleView(_ particle: CelebrationBurstParticle) -> some View {
        let color = style.paletteColor(at: particle.tintIndex)
        switch style {
        case .cat:
            if particle.shape == .star {
                CatGlyphView(glyph: .paw)
                    .frame(width: particle.size + 4, height: particle.size + 4)
                    .foregroundStyle(color)
            } else if particle.shape == .diamond {
                Image(systemName: "heart.fill")
                    .font(.system(size: particle.size, weight: .bold))
                    .foregroundStyle(color)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: particle.size, height: particle.size)
            }

        case .terminal, .brutal:
            if particle.shape == .streamer {
                Rectangle()
                    .fill(color)
                    .frame(width: particle.size * 1.5, height: particle.size * 0.5)
            } else {
                Rectangle()
                    .fill(color)
                    .frame(width: particle.size, height: particle.size)
            }

        case .paper, .celadon:
            Circle()
                .fill(color)
                .frame(width: particle.size * 0.85, height: particle.size * 0.85)

        default:
            switch particle.shape {
            case .circle:
                Circle()
                    .fill(color)
                    .frame(width: particle.size, height: particle.size)
            case .streamer:
                Capsule()
                    .fill(color)
                    .frame(width: particle.size * 1.7, height: particle.size * 0.48)
            case .diamond:
                Rectangle()
                    .fill(color)
                    .frame(width: particle.size, height: particle.size)
                    .rotationEffect(.degrees(45))
            case .star:
                Image(systemName: "sparkle")
                    .font(.system(size: particle.size + 2, weight: .bold))
                    .foregroundStyle(color)
            }
        }
    }

    @MainActor
    private func playCelebrationSequence() async {
        if reduceMotion {
            cardRevealed = true
            emblemRevealed = true
            coreFlashExpanded = true
            ring1Expanded = true
            ring2Expanded = true
            ring3Expanded = true
            raysExpanded = true
            wave1Expanded = true
            wave2Expanded = true
            sweepProgress = true
            titleRevealed = true
            messageRevealed = true
            return
        }

        cardRevealed = false
        emblemRevealed = false
        coreFlashExpanded = false
        ring1Expanded = false
        ring2Expanded = false
        ring3Expanded = false
        raysExpanded = false
        wave1Expanded = false
        wave2Expanded = false
        sweepProgress = false
        titleRevealed = false
        messageRevealed = false

        // Commit initial collapsed frame before firing choreography.
        await Task.yield()
        guard !Task.isCancelled else { return }

        // Beat 1 (0.00s): Heavy punch-in + theme-specific emblem entrance + wave 1 burst + sweep
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()

        withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
            cardRevealed = true
        }
        switch style.emblemEntrance {
        case .elasticPop(let damping):
            withAnimation(.spring(response: 0.48, dampingFraction: damping)) {
                emblemRevealed = true
            }
        case .stampImpact:
            withAnimation(.spring(response: 0.30, dampingFraction: 0.66)) {
                emblemRevealed = true
            }
        case .orbitalLock:
            withAnimation(.spring(response: 0.54, dampingFraction: 0.70)) {
                emblemRevealed = true
            }
        }

        withAnimation(.easeOut(duration: 0.65)) {
            coreFlashExpanded = true
            raysExpanded = true
        }
        withAnimation(.easeOut(duration: 0.85)) {
            ring1Expanded = true
        }
        withAnimation(.easeOut(duration: 1.15)) {
            wave1Expanded = true
        }
        withAnimation(.easeInOut(duration: 0.88).delay(0.10)) {
            sweepProgress = true
        }

        // Staggered shockwave ring 2 (+0.07s)
        try? await Task.sleep(nanoseconds: 70_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.85)) {
            ring2Expanded = true
        }

        // Beat 2 (+0.14s): Success haptic + ring 3 + Wave 2 sparkle burst + Title pop
        try? await Task.sleep(nanoseconds: 70_000_000)
        guard !Task.isCancelled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.easeOut(duration: 0.80)) {
            ring3Expanded = true
        }
        withAnimation(.easeOut(duration: 1.05)) {
            wave2Expanded = true
        }
        withAnimation(.spring(response: 0.40, dampingFraction: 0.72)) {
            titleRevealed = true
        }

        // Subtitle (+0.22s)
        try? await Task.sleep(nanoseconds: 85_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(WeekMotion.gentle(reduceMotion: false)) {
            messageRevealed = true
        }
    }
}

#if DEBUG
/// Lightweight sandbox harness that mounts the production `TodayCompletedCelebrationCard`
/// so developers can replay the transition without mutating SwiftData.
struct TodayCompletionAnimationPreviewSheet: View {
    private enum PreviewPhase {
        case lastFocusTask
        case completed
    }

    private struct MockCompletedTask: Identifiable {
        let id = UUID()
        let title: String
        let time: String
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.weekyiiReduceMotion) private var appReduceMotion
    @EnvironmentObject private var userSettings: UserSettings
    @State private var phase: PreviewPhase = .lastFocusTask
    @State private var replayToken = 0
    @State private var simulateReduceMotion = false
    @State private var listRevealed = false

    private let mockTasks: [MockCompletedTask] = [
        .init(title: "整理周计划与核心目标", time: "10:15"),
        .init(title: "核对 1.2.2 持久化回归数据", time: "15:40"),
        .init(title: "完成今日最后一项专注任务", time: "19:30"),
    ]

    private var effectiveReduceMotion: Bool {
        appReduceMotion || simulateReduceMotion
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                    Group {
                        if phase == .lastFocusTask {
                            mockFocusCard
                                .id("preview.focus")
                                .transition(
                                    effectiveReduceMotion
                                        ? .opacity
                                        : .asymmetric(
                                            insertion: .opacity.combined(with: .scale(scale: 0.96)),
                                            removal: .opacity
                                                .combined(with: .scale(scale: 0.90))
                                                .combined(with: .offset(y: -18))
                                        )
                                )
                        } else {
                            VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                                TodayCompletedCelebrationCard(
                                    theme: userSettings.selectedTheme,
                                    reduceMotion: effectiveReduceMotion,
                                    replayToken: replayToken,
                                    onDebugReplay: { replayOnlyCelebration() }
                                )

                                mockCompletedListCard
                                    .scaleEffect(listRevealed || effectiveReduceMotion ? 1 : 0.95)
                                    .opacity(listRevealed || effectiveReduceMotion ? 1 : 0)
                                    .offset(y: listRevealed || effectiveReduceMotion ? 0 : 26)
                            }
                            .id("preview.completed")
                            .transition(.opacity)
                        }
                    }
                    .animation(WeekMotion.gentle(reduceMotion: effectiveReduceMotion), value: phase)

                    WeekCard {
                        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                            Toggle("模拟「减少动效」降级", isOn: $simulateReduceMotion)
                                .font(.subheadline.weight(.medium))

                            HStack(spacing: WeekSpacing.sm) {
                                Button("重播完整切换") {
                                    replayFullTransition()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.weekyiiPrimary)

                                if phase == .completed {
                                    Button("仅重播庆祝") {
                                        replayOnlyCelebration()
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
                .weekPadding(WeekSpacing.base)
            }
            .background(Color.backgroundPrimary.ignoresSafeArea())
            .navigationTitle("今日结算动画预览（\(userSettings.selectedTheme.displayName)）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "action.done")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private var mockFocusCard: some View {
        WeekCard(useGradient: true) {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                WeekFeatureLabel(systemImage: "target", title: String(localized: "focus.title"))

                Text("完成今日最后一项专注任务")
                    .font(.titleMedium)
                    .foregroundColor(.weekyiiOnFeature)

                Text("当前主题：\(userSettings.selectedTheme.displayName)。点击下方按钮体验真实结算组件动画。")
                    .font(.caption)
                    .foregroundColor(.weekyiiOnFeatureSecondary)

                WeekButton("完成当前专注", icon: "checkmark.circle.fill", style: .primary) {
                    completeMockTask()
                }
            }
        }
    }

    private var mockCompletedListCard: some View {
        WeekCard {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                WeekSectionHeader(
                    systemImage: "checkmark.circle.fill",
                    title: String(localized: "complete.title"),
                    count: mockTasks.count,
                    tint: .accentGreen
                )

                VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                    ForEach(mockTasks) { item in
                        HStack(spacing: WeekSpacing.sm) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentGreen)
                                .font(.subheadline)
                            Text(item.title)
                                .font(.bodyMedium)
                                .foregroundStyle(Color.textPrimary)
                            Spacer()
                            Text(item.time)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(Color.textTertiary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private func completeMockTask() {
        listRevealed = false
        withAnimation(WeekMotion.gentle(reduceMotion: effectiveReduceMotion)) {
            phase = .completed
            replayToken &+= 1
        }
        Task { @MainActor in
            if effectiveReduceMotion {
                listRevealed = true
                return
            }
            try? await Task.sleep(nanoseconds: 280_000_000)
            withAnimation(.spring(response: 0.44, dampingFraction: 0.78)) {
                listRevealed = true
            }
        }
    }

    private func replayFullTransition() {
        withAnimation(WeekMotion.micro(reduceMotion: effectiveReduceMotion)) {
            phase = .lastFocusTask
            listRevealed = false
        }
    }

    private func replayOnlyCelebration() {
        listRevealed = false
        replayToken &+= 1
        Task { @MainActor in
            if effectiveReduceMotion {
                listRevealed = true
                return
            }
            try? await Task.sleep(nanoseconds: 280_000_000)
            withAnimation(.spring(response: 0.44, dampingFraction: 0.78)) {
                listRevealed = true
            }
        }
    }
}
#endif
