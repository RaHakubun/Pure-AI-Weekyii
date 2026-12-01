import SwiftUI
import SwiftData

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
    @State private var pendingFlexibleUpgradeAfterPaywall = false
    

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
        .onChange(of: viewModel?.today?.dayId) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
        }
        .onChange(of: viewModel?.today?.status) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
            if viewModel?.today?.status != .draft, startFlowCoordinator.isPresented {
                startFlowStamp = nil
                startFlowCoordinator.cancel()
            }
        }
        .onChange(of: viewModel?.today?.killTimeHour) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
        }
        .onChange(of: viewModel?.today?.killTimeMinute) { _, _ in
            invalidateKillTimeEditingIfNeeded(for: viewModel?.today)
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
        .sheet(item: $paywallFeature, onDismiss: {
            if pendingFlexibleUpgradeAfterPaywall {
                pendingFlexibleUpgradeAfterPaywall = false
                if userSettings.hasVIPAccess,
                   let viewModel,
                   let day = viewModel.today,
                   day.status == .execute,
                   day.executionMode != .flexible {
                    applyFocusExecutionMode(.flexible, for: day, viewModel: viewModel)
                }
            }
        }) { feature in
            NavigationStack {
                VIPServiceView(highlightedFeature: feature, showsCloseButton: true)
            }
            .environment(PurchaseService.shared)
        }
        .alert("确认后移任务", isPresented: $showingPostponeConfirm) {
            Button(String(localized: "action.cancel"), role: .cancel) {
                clearPendingPostponeContext()
            }
            Button("确认后移") {
                guard let viewModel else { return }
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
                confirmPostponeWithWeekCreation(viewModel: viewModel)
            }
        } message: {
            Text(postponeCreateWeekConfirmMessage)
        }
    }

    @ViewBuilder
    private func content(for day: DayModel, viewModel: TodayViewModel) -> some View {
        TodayWeekSwitcher(selectedSection: $selectedSection, isPagingEnabled: false) {
            todayContent(day: day, viewModel: viewModel)
        } weekContent: {
            WeekOverviewContentView()
        }
            .background(Color.clear)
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
        }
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
    
    @ViewBuilder
    private func statusCard(for day: DayModel) -> some View {
        WeekCard(accentColor: day.status.color, quenyaStatus: day.status == .execute && day.focusTask != nil) {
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
                    renderingMode: animationsActive ? .animated : .staticImage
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
            ThemedSectionIcon(systemName: "clock.fill", tint: .accentOrange)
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

        WeekCard(accentColor: .accentOrange) {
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
    
    @ViewBuilder
    private func executeStateContent(day: DayModel, viewModel: TodayViewModel) -> some View {
        // 专注任务
        if let focusTask = day.focusTask {
            WeekCard(useGradient: true) {
                VStack(alignment: .leading, spacing: WeekSpacing.md) {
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
                        Spacer(minLength: 4)
                        FocusExecutionModeSwitch(
                            mode: day.executionMode,
                            hasVIPAccess: userSettings.hasVIPAccess,
                            theme: userSettings.selectedTheme
                        ) {
                            toggleFocusExecutionMode(for: day, viewModel: viewModel)
                        }
                    }
                    
                    HStack(alignment: .firstTextBaseline) {
                        Text(focusTask.title)
                            .font(.titleMedium)
                            .foregroundColor(.weekyiiOnFeature)
                            .onTapGesture {
                                selectedTaskForDetail = focusTask
                            }

                        WeekFeatureCursor()

                        if focusTask.project != nil {
                            Spacer(minLength: WeekSpacing.sm)
                            TaskProjectOriginBadge(
                                project: focusTask.project,
                                isOnDarkBackground: true
                            )
                        }

                        if focusTask.habit != nil {
                            Spacer(minLength: WeekSpacing.sm)
                            TaskHabitOriginBadge(
                                habit: focusTask.habit,
                                isOnDarkBackground: true
                            )
                        }
                    }
                    
                    focusActionBar(day: day, focusTask: focusTask, viewModel: viewModel)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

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
                            }
                        )
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: 6)),
                                removal: .opacity.combined(with: .offset(y: -4))
                            )
                        )
                    } else {
                        VStack(alignment: .leading, spacing: WeekSpacing.md) {
                            WeekSectionHeader(
                                systemImage: "snowflake",
                                title: String(localized: "frozen.title"),
                                count: day.frozenTasks.count,
                                tint: .weekyiiPrimary
                            )

                            FrozenZoneView(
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
                        }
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

        // 已完成任务
        if !day.completedTasks.isEmpty {
            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.md) {
                    WeekSectionHeader(
                        systemImage: "checkmark.circle.fill",
                        title: String(localized: "complete.title"),
                        count: day.completedTasks.count,
                        tint: .accentGreen
                    )
                    
                    CompleteZoneView(tasks: day.completedTasks, onTapTask: { task in
                        selectedTaskForDetail = task
                    })
                }
            }
        }
        
    }
    
    @ViewBuilder
    private func focusActionBar(day: DayModel, focusTask: TaskItem, viewModel: TodayViewModel) -> some View {
        let isBracket = todaySkin.feature?.primaryAction.kind == .bracket
        let horizontalPad: CGFloat = isBracket ? 6 : WeekSpacing.sm
        let showsButtonIcons = !todaySkin.drawsMiddleEarthGlyphs && !isBracket

        let buttons = HStack(spacing: isBracket ? 6 : WeekSpacing.sm) {
            Button {
                taskForPostpone = focusTask
            } label: {
                HStack(spacing: WeekSpacing.xs) {
                    if showsButtonIcons {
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
                        try viewModel.exchangeFocusWithFirstDraft()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                } label: {
                    HStack(spacing: WeekSpacing.xs) {
                        if showsButtonIcons {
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
                        insertion: .scale(scale: 0.84, anchor: .trailing).combined(with: .opacity),
                        removal: .scale(scale: 0.84, anchor: .trailing).combined(with: .opacity)
                    )
                )
            }

            Button {
                do {
                    try viewModel.doneFocus()
                } catch {
                    errorMessage = error.localizedDescription
                }
            } label: {
                HStack(spacing: WeekSpacing.xs) {
                    if showsButtonIcons {
                        ThemedSymbol(systemName: "checkmark.circle.fill", size: 13)
                    }
                    Text(String(localized: "action.done_focus"))
                }
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.vertical, WeekSpacing.xs)
                .padding(.horizontal, horizontalPad)
            }
            .weekyiiFeatureAction(isPrimary: true)
            .buttonStyle(.plain)
        }

        ViewThatFits(in: .horizontal) {
            HStack(spacing: WeekSpacing.sm) {
                focusStartedTimeView(startedAt: focusTask.startedAt)
                Spacer(minLength: 4)
                buttons
            }
            VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                focusStartedTimeView(startedAt: focusTask.startedAt)
                HStack {
                    Spacer(minLength: 0)
                    buttons
                }
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: day.executionMode)
    }

    @ViewBuilder
    private func focusStartedTimeView(startedAt: Date?) -> some View {
        if let startedAt {
            HStack(spacing: WeekSpacing.xs) {
                ThemedSymbol(systemName: "clock", size: 13)
                    .font(.caption)
                Text(formatTime(startedAt))
                    .font(.caption)
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundColor(.weekyiiOnFeatureSecondary)
        }
    }

    private func toggleFocusExecutionMode(for day: DayModel, viewModel: TodayViewModel) {
        let targetMode: ExecutionMode = day.executionMode == .flexible ? .strict : .flexible
        if targetMode == .flexible, !userSettings.hasVIPAccess {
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
        // 庆祝卡片
        WeekCard(useGradient: true) {
            VStack(spacing: WeekSpacing.lg) {
                ThemedSymbol(systemName: "party.popper.fill", glyph: .whiteTree, size: 54)
                    .font(.system(size: 50))
                    .foregroundColor(.weekyiiOnFeature)
                
                Text(String(localized: "completed.congratulations"))
                    .font(.titleMedium)
                    .foregroundColor(.weekyiiOnFeature)
                
                Text(String(localized: "completed.message"))
                    .font(.bodyMedium)
                    .foregroundColor(.weekyiiOnFeatureSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
        
        // 完成任务列表
        WeekCard {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                WeekSectionHeader(
                    systemImage: "checkmark.circle.fill",
                    title: String(localized: "complete.title"),
                    count: day.completedTasks.count,
                    tint: .accentGreen
                )
                
                CompleteZoneView(tasks: day.completedTasks)
            }
        }
    }
    
    // MARK: - Expired State

    @ViewBuilder
    private func expiredStateContent(day: DayModel) -> some View {
        TodayExpiredOutcomeCard(day: day)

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
                onSave: { _, _, _, _, _ in },
                onSaveWithTypeId: { title, description, type, typeIdRaw, steps, attachments in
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
                                attachments: attachments
                            )
                        }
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
                        draftTaskEditorMode = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            )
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
                    HabitTaskDetailContent(task: task, habit: habit)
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
                .animation(.spring(response: 0.36, dampingFraction: 0.78), value: isFlexible)
        }
        .buttonStyle(FocusModeSwitchButtonStyle())
        .fixedSize()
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
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(title)
                .font(.system(size: 11, weight: isActive ? .bold : .semibold))
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(isActive ? Color(hex: "#D98200") : Color(hex: "#FFD86B"))
            }
        }
        .foregroundColor(isActive ? Color.weekyiiPrimary : Color.white.opacity(0.88))
        .padding(.horizontal, 8)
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
        return HStack(spacing: 3.5) {
            LotrGlyphView(glyph: glyph)
                .frame(width: 11, height: 11)
            Text(title)
                .font(.system(size: 11, weight: isActive ? .bold : .medium, design: .serif))
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 8, weight: .bold))
            }
        }
        .foregroundColor(isActive ? activeInk : idleInk.opacity(0.88))
        .padding(.horizontal, 7.5)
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
        HStack(spacing: 3.5) {
            AstrolabeGlyphView(glyph: glyph)
                .frame(width: 11, height: 11)
            Text(title)
                .font(.system(size: 11, weight: isActive ? .bold : .medium, design: .serif))
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 8, weight: .bold))
            }
        }
        .foregroundColor(isActive ? midnight : starlight.opacity(0.88))
        .padding(.horizontal, 8)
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
        HStack(spacing: 3.5) {
            CatGlyphView(glyph: glyph)
                .frame(width: 11.5, height: 11.5)
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
            if showsVIPBadge {
                Image(systemName: "crown.fill")
                    .font(.system(size: 8.5, weight: .bold))
            }
        }
        .foregroundColor(isActive ? gingerInk : cream.opacity(0.92))
        .padding(.horizontal, 8.5)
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
            HStack(spacing: 3) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9.5, weight: .black))
                Text(flexibleTitle)
                    .font(.system(size: 11, weight: .black))
                if !hasVIPAccess {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 8.5, weight: .black))
                }
            }
            .foregroundColor(isFlexible ? white : black)
            .padding(.horizontal, 8)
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
            HStack(spacing: 3.5) {
                Image(systemName: "bolt.horizontal.fill")
                    .font(.system(size: 9.5, weight: .bold))
                Text(flexibleTitle)
                    .font(.system(size: 11, weight: .bold))
                if !hasVIPAccess {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 8.5, weight: .bold))
                }
            }
            .foregroundColor(isFlexible ? Color.white : magenta.opacity(0.92))
            .padding(.horizontal, 8)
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

            HStack(spacing: 3) {
                Image(systemName: "scribble.variable")
                    .font(.system(size: 9))
                Text(flexibleTitle)
                    .font(.system(size: 11, weight: isFlexible ? .bold : .regular, design: .serif))
                if !hasVIPAccess {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 8))
                }
            }
            .foregroundColor(isFlexible ? Color(hex: "#FFFDF8") : vermilion)
            .padding(.horizontal, 8)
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

    // MARK: 8. Terminal (Retro CRT ASCII Bracket Selector)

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
