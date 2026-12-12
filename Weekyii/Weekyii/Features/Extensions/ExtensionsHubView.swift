import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import PhotosUI

struct SuspendedCountdownPreset {
    static let defaultOptions = [1, 2, 3, 5, 7, 10, 30]

    /// Presets plus the user's configured default, so the default is always selectable.
    static func options(includingDefault defaultDays: Int) -> [Int] {
        let normalized = max(1, defaultDays)
        guard !defaultOptions.contains(normalized) else { return defaultOptions }
        return (defaultOptions + [normalized]).sorted()
    }
}

// MARK: - Extensions Hub View (New Architecture)

struct ExtensionsHubView: View {
    let animationsActive: Bool
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: UserSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themePaletteIdentity) private var paletteIdentity
    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    @Namespace private var hubZoomNamespace
    @State private var viewModel: ExtensionsViewModel?
    @State private var mindStampViewModel: MindStampViewModel?
    @State private var habitViewModel: HabitViewModel?
    @State private var errorMessage: String?
    /// 上方瓦片区块的自然高度，用于计算项目卡可拉伸的富余空间。
    @State private var upperSectionHeight: CGFloat = 0

    /// Module tiles only rotate when the user left auto-rotation on.
    private var moduleTilesActive: Bool {
        animationsActive && settings.moduleTileRotationEnabled
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let viewportHeight = geo.size.height
                if dynamicTypeSize.isAccessibilitySize {
                    ScrollView {
                        VStack(spacing: WeekSpacing.md) {
                            if let mindStampViewModel, let viewModel, let habitViewModel {
                                MindStampsModulePreview(
                                    viewModel: mindStampViewModel,
                                    animationsActive: moduleTilesActive,
                                    zoomNamespace: hubZoomNamespace,
                                    reduceMotion: reduceMotion
                                )
                                SuspendedTasksModulePreview(
                                    viewModel: viewModel,
                                    animationsActive: moduleTilesActive,
                                    zoomNamespace: hubZoomNamespace,
                                    reduceMotion: reduceMotion
                                )
                                HabitsModulePreview(
                                    viewModel: habitViewModel,
                                    animationsActive: moduleTilesActive,
                                    zoomNamespace: hubZoomNamespace,
                                    reduceMotion: reduceMotion
                                )
                                ProjectsModulePreview(
                                    viewModel: viewModel,
                                    animationsActive: moduleTilesActive,
                                    fillsAvailableHeight: false,
                                    zoomNamespace: hubZoomNamespace,
                                    reduceMotion: reduceMotion
                                )
                            }
                        }
                        .padding(.horizontal, WeekSpacing.base)
                        .padding(.vertical, WeekSpacing.md)
                        .frame(minHeight: viewportHeight, alignment: .top)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    VStack(spacing: 10) {
                        if let mindStampViewModel, let viewModel, let habitViewModel {
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible())
                                ],
                                spacing: 10
                            ) {
                                MindStampsModulePreview(
                                    viewModel: mindStampViewModel,
                                    animationsActive: moduleTilesActive,
                                    zoomNamespace: hubZoomNamespace,
                                    reduceMotion: reduceMotion
                                )
                                SuspendedTasksModulePreview(
                                    viewModel: viewModel,
                                    animationsActive: moduleTilesActive,
                                    zoomNamespace: hubZoomNamespace,
                                    reduceMotion: reduceMotion
                                )
                            }

                            HabitsModulePreview(
                                viewModel: habitViewModel,
                                animationsActive: moduleTilesActive,
                                zoomNamespace: hubZoomNamespace,
                                reduceMotion: reduceMotion
                            )

                            ProjectsModulePreview(
                                viewModel: viewModel,
                                animationsActive: moduleTilesActive,
                                fillsAvailableHeight: true,
                                zoomNamespace: hubZoomNamespace,
                                reduceMotion: reduceMotion
                            )
                            .frame(maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, WeekSpacing.base)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
                    .frame(width: geo.size.width, height: viewportHeight, alignment: .top)
                }
            }
            .weekSceneBackground(.nebulaConstellations, animationsActive: animationsActive)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    WeekLogo(size: .small, animated: false)
                }
            }
        }
        .onAppear {
            if viewModel == nil {
                viewModel = ExtensionsViewModel(modelContext: modelContext)
            }
            if mindStampViewModel == nil {
                mindStampViewModel = MindStampViewModel(modelContext: modelContext)
            }
            if habitViewModel == nil {
                habitViewModel = HabitViewModel(
                    modelContext: modelContext,
                    appState: appState
                )
            }
            viewModel?.refresh()
            mindStampViewModel?.refresh()
            habitViewModel?.refresh()
        }
        .refreshOnStateTransitions(using: appState) {
            viewModel?.refresh()
            mindStampViewModel?.refresh()
            habitViewModel?.refresh()
        }
        .onChange(of: viewModel?.errorMessage) { _, newValue in
            if let newValue { errorMessage = newValue }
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
}

// MARK: - Suspended Tasks Module Preview

private struct SuspendedTasksModulePreview: View {
    let viewModel: ExtensionsViewModel
    let animationsActive: Bool
    var zoomNamespace: Namespace.ID? = nil
    var reduceMotion: Bool = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationLink {
            SuspendedTasksFullView(viewModel: viewModel)
                .weekZoomNavigationDestination(
                    sourceID: "hub.suspended",
                    in: zoomNamespace,
                    reduceMotion: reduceMotion
                )
        } label: {
            LiveModuleTile(
                items: viewModel.hubSuspendedTasks(),
                initialDelay: .seconds(4.0),
                isActive: animationsActive,
                accessibilityIdentifier: "extensionsSuspendedLiveTile",
                aspectRatio: dynamicTypeSize.isAccessibilitySize ? nil : 1.12,
                minHeight: dynamicTypeSize.isAccessibilitySize ? 150 : 0,
                tint: { _ in Color.accentOrange },
                emptyTint: .accentOrange,
                quenyaMotif: .rings
            ) { task in
                SuspendedTaskLiveTile(task: task, totalCount: viewModel.suspendedTasks.count)
            } emptyContent: {
                HubEmptyTile(
                    title: String(localized: "extensions.module.suspended.title"),
                    message: String(localized: "extensions.hub.suspended.empty"),
                    icon: "hourglass.circle.fill",
                    tint: .suspendedModuleTint
                )
            }
            .weekZoomTransitionSource(id: "hub.suspended", in: zoomNamespace)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("extensionsSuspendedSeeAllButton")
    }
}

// MARK: - Habits Module Preview

private struct HabitsModulePreview: View {
    let viewModel: HabitViewModel
    let animationsActive: Bool
    var zoomNamespace: Namespace.ID? = nil
    var reduceMotion: Bool = false

    private var todayProgress: (completed: Int, scheduled: Int) {
        var completed = 0
        var scheduled = 0
        for habit in viewModel.activeHabits {
            let status = viewModel.statistics(for: habit).todayStatus
            guard status != .notScheduled else { continue }
            scheduled += 1
            if status == .completed { completed += 1 }
        }
        return (completed, scheduled)
    }

    var body: some View {
        let progress = todayProgress
        NavigationLink {
            HabitsFullView(viewModel: viewModel)
                .weekZoomNavigationDestination(
                    sourceID: "hub.habits",
                    in: zoomNamespace,
                    reduceMotion: reduceMotion
                )
        } label: {
            LiveModuleTile(
                items: viewModel.activeHabits,
                initialDelay: .seconds(3.2),
                isActive: animationsActive,
                accessibilityIdentifier: "extensionsHabitsLiveTile",
                minHeight: 112,
                tint: { $0.habitColor },
                emptyTint: .accentGreen,
                quenyaMotif: .inscription
            ) { habit in
                let stats = viewModel.statistics(for: habit)
                HabitLiveTile(
                    habit: habit,
                    streak: stats.currentStreak,
                    isCompletedToday: stats.todayStatus == .completed,
                    completedToday: progress.completed,
                    scheduledToday: progress.scheduled
                )
            } emptyContent: {
                HabitEmptyLiveTile(
                    title: String(localized: "extensions.module.habits.title", defaultValue: "习惯追踪"),
                    message: String(localized: "extensions.hub.habits.empty", defaultValue: "还没有习惯，点击创建"),
                    icon: "repeat.circle.fill",
                    tint: .accentGreen
                )
                .accessibilityIdentifier("extensionsHabitsEmptyTile")
            }
            .weekZoomTransitionSource(id: "hub.habits", in: zoomNamespace)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("extensionsHabitsSeeAllButton")
    }
}

private struct HabitLiveTile: View {
    let habit: HabitModel
    let streak: Int
    let isCompletedToday: Bool
    let completedToday: Int
    let scheduledToday: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    private var subtitle: String {
        guard streak > 0 else { return habit.scheduleSummary }
        return habit.scheduleSummary + " · " + String(
            format: String(localized: "extensions.hub.habits.streak", defaultValue: "连续 %lld 天"),
            locale: Locale.current,
            Int64(streak)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            HubModuleLabel(
                title: String(localized: "extensions.module.habits.title", defaultValue: "习惯追踪"),
                icon: habit.iconName,
                tint: habit.habitColor,
                trailing: String(
                    format: String(localized: "extensions.hub.habits.today_progress", defaultValue: "今日 %1$lld / %2$lld"),
                    locale: Locale.current,
                    Int64(completedToday),
                    Int64(scheduledToday)
                ),
                trailingStyle: .pill
            )

            HStack(alignment: .center, spacing: WeekSpacing.sm) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(habit.name)
                        .font(.system(size: 18, weight: .bold, design: skin.typography.bodyDesign))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: WeekSpacing.sm)

                // Quiet read-only completion ring balancing the right edge.
                ZStack {
                    if isCompletedToday {
                        Circle()
                            .fill(Color.accentGreen)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.weekyiiOnSuccess)
                    } else {
                        Circle()
                            .strokeBorder(
                                Color.textTertiary.opacity(colorScheme == .dark ? 0.36 : 0.28),
                                lineWidth: 1.75
                            )
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            }

            HabitWeekStrip(days: HabitWeekStripDay.currentWeek(for: habit), tint: habit.habitColor)
        }
        .padding(WeekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One day of the habit's current ISO week, derived read-only from the
/// schedule and existing day records, using the same rules as HabitStatisticsCalculator.
struct HabitWeekStripDay: Identifiable {
    enum State {
        case completed
        case missed
        case pendingToday
        case upcoming
        case rest
    }

    let dayId: String
    let isoWeekday: Int
    let isToday: Bool
    let state: State

    var id: String { dayId }

    @MainActor
    static func currentWeek(for habit: HabitModel, today: Date = Date()) -> [HabitWeekStripDay] {
        let todayStart = today.startOfDay
        let weekStart = todayStart.startOfWeek
        let start = habit.startDate?.startOfDay
        var statusByDay: [String: HabitDayRecordStatus] = [:]
        for record in habit.records {
            statusByDay[record.dayId] = record.status
        }

        return (0..<7).map { offset in
            let date = weekStart.addingDays(offset).startOfDay
            let dayId = date.dayId
            let isToday = dayId == todayStart.dayId
            let state: State
            if let start, date >= start, habit.isScheduled(on: date) {
                switch statusByDay[dayId] {
                case .completed:
                    state = .completed
                case .missed:
                    state = .missed
                case .pending:
                    state = date < todayStart ? .missed : .pendingToday
                case nil:
                    if isToday {
                        state = .pendingToday
                    } else if date < todayStart {
                        state = .missed
                    } else {
                        state = .upcoming
                    }
                }
            } else {
                state = .rest
            }
            return HabitWeekStripDay(dayId: dayId, isoWeekday: date.isoWeekday, isToday: isToday, state: state)
        }
    }
}

private struct HabitWeekStrip: View {
    let days: [HabitWeekStripDay]
    let tint: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let slotRadius = max(WeekRadius.small, 8)
        HStack(spacing: 6) {
            ForEach(days) { day in
                VStack(spacing: 4) {
                    Text(WeekyiiWeekday.localizedSymbol(for: day.isoWeekday))
                        .font(.system(size: 10, weight: day.isToday ? .semibold : .medium))
                        .foregroundStyle(day.isToday ? Color.textPrimary : Color.textSecondary)
                    mark(for: day.state)
                        .frame(width: 16, height: 16)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background {
                    let shape = RoundedRectangle(cornerRadius: slotRadius, style: .continuous)
                    if day.isToday {
                        shape
                            .fill(Color.weekyiiPrimary.opacity(colorScheme == .dark ? 0.16 : 0.09))
                            .overlay {
                                shape.strokeBorder(Color.weekyiiPrimary.opacity(0.45), lineWidth: 1)
                            }
                    } else {
                        shape.fill(Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.45 : 0.55))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func mark(for state: HabitWeekStripDay.State) -> some View {
        switch state {
        case .completed:
            ZStack {
                Circle().fill(Color.accentGreen)
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.weekyiiOnSuccess)
            }
            .frame(width: 16, height: 16)
        case .missed:
            Circle()
                .fill(Color.taskDDL.opacity(colorScheme == .dark ? 0.60 : 0.48))
                .frame(width: 10, height: 10)
        case .pendingToday:
            Circle()
                .stroke(Color.weekyiiPrimary, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 3]))
                .padding(1)
        case .upcoming:
            Circle()
                .strokeBorder(Color.textTertiary.opacity(0.28), lineWidth: 1.25)
                .frame(width: 10, height: 10)
        case .rest:
            Capsule()
                .fill(Color.textTertiary.opacity(0.28))
                .frame(width: 8, height: 2)
        }
    }
}

// MARK: - Projects Module Preview

private struct ProjectsModulePreview: View {
    let viewModel: ExtensionsViewModel
    let animationsActive: Bool
    var fillsAvailableHeight: Bool = true
    var zoomNamespace: Namespace.ID? = nil
    var reduceMotion: Bool = false

    var body: some View {
        NavigationLink {
            ProjectsFullView(viewModel: viewModel)
                .weekZoomNavigationDestination(
                    sourceID: "hub.projects",
                    in: zoomNamespace,
                    reduceMotion: reduceMotion
                )
        } label: {
            LiveModuleTile(
                items: viewModel.hubProjectSnapshots(),
                initialDelay: .seconds(5.6),
                isActive: animationsActive,
                accessibilityIdentifier: "extensionsProjectsLiveTile",
                minHeight: fillsAvailableHeight ? 180 : 220,
                stretches: !fillsAvailableHeight,
                fillsAvailableHeight: fillsAvailableHeight,
                tint: { Color.weekyiiEmphasis(hex: $0.colorHex) },
                emptyTint: .weekyiiPrimary,
                quenyaMotif: .tree,
                showsTopAccent: false
            ) { snapshot in
                ProjectFocusLiveTile(
                    snapshot: snapshot,
                    projectCount: viewModel.activeProjects().count
                )
            } emptyContent: {
                ProjectEmptyLiveTile(height: fillsAvailableHeight ? nil : 220)
            }
            .weekZoomTransitionSource(id: "hub.projects", in: zoomNamespace)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("extensionsProjectsSeeAllButton")
    }
}

// MARK: - Suspended Tasks Full View

private struct SuspendedTasksFullView: View {
    private struct TaskGroups {
        var dueSoon: [SuspendedTaskItem] = []
        var later: [SuspendedTaskItem] = []
    }

    @State private var viewModel: ExtensionsViewModel
    @State private var showingCreateSheet = false
    @State private var showingQuotaPaywall = false
    @State private var editingTask: SuspendedTaskItem?
    @State private var deletingTask: SuspendedTaskItem?
    @State private var assigningTask: SuspendedTaskItem?
    @State private var errorMessage: String?
    @Environment(\.taskTypePresentationCatalog) private var taskTypeCatalog
    @EnvironmentObject private var settings: UserSettings

    init(viewModel: ExtensionsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    private var stats: (total: Int, dueSoon: Int, dueToday: Int) {
        viewModel.suspendedTaskStats()
    }

    private var taskGroups: TaskGroups {
        let today = Calendar(identifier: .iso8601).startOfDay(for: Date())
        let upperBound = today.addingDays(7)
        return viewModel.suspendedTasks.reduce(into: TaskGroups()) { groups, task in
            let deadline = Calendar(identifier: .iso8601).startOfDay(for: task.decisionDeadline)
            if deadline >= today && deadline <= upperBound {
                groups.dueSoon.append(task)
            } else {
                groups.later.append(task)
            }
        }
    }

    var body: some View {
        let groups = taskGroups
        ScrollView {
            VStack(spacing: WeekSpacing.md) {
                statsCard

                if viewModel.suspendedTasks.isEmpty {
                    emptyState
                } else {
                    if !groups.dueSoon.isEmpty {
                        section(title: "即将到期", tasks: groups.dueSoon)
                    }
                    if !groups.later.isEmpty {
                        section(title: "其他悬置", tasks: groups.later)
                    }

                    footerCreateButton
                }
            }
            .padding(.horizontal, WeekSpacing.base)
            .padding(.vertical, WeekSpacing.md)
        }
        .weekSceneBackground(.nebulaConstellations)
        .navigationTitle("悬置箱")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("新增") {
                    requestCreateSuspendedTask()
                }
                .accessibilityIdentifier("suspendedCreateButton")
            }
        }
        .onAppear {
            viewModel.refresh()
        }
        .onChange(of: viewModel.errorMessage) { _, newValue in
            if let newValue { errorMessage = newValue }
        }
        .sheet(isPresented: $showingCreateSheet, onDismiss: {
            viewModel.refresh(rebuildProjectSnapshots: false)
        }) {
            SuspendedTaskEditorSheet(
                title: "新增悬置任务",
                initialCountdownDays: settings.suspendedDefaultCountdownDays
            ) { title, description, type, typeIdRaw, countdownDays, steps, attachments in
                _ = viewModel.createSuspendedTask(
                    title: title,
                    description: description,
                    type: type,
                    taskTypeIdRaw: typeIdRaw,
                    countdownDays: countdownDays,
                    steps: steps,
                    attachments: attachments
                )
            }
        }
        .sheet(isPresented: $showingQuotaPaywall) {
            NavigationStack {
                VIPServiceView(highlightedFeature: .unlimitedExtensions, showsCloseButton: true)
            }
        }
        .sheet(item: $editingTask, onDismiss: {
            viewModel.refresh(rebuildProjectSnapshots: false)
        }) { task in
            SuspendedTaskEditorSheet(
                title: "编辑悬置任务",
                initialTitle: task.title,
                initialDescription: task.taskDescription,
                initialType: task.taskType,
                initialTypeIdRaw: task.taskTypeIdRaw,
                initialCountdownDays: task.preferredCountdownDays,
                initialSteps: task.steps,
                initialAttachments: task.attachments
            ) { title, description, type, typeIdRaw, countdownDays, steps, attachments in
                viewModel.updateSuspendedTask(
                    task,
                    title: title,
                    description: description,
                    type: type,
                    taskTypeIdRaw: typeIdRaw,
                    countdownDays: countdownDays,
                    steps: steps,
                    attachments: attachments
                )
            }
        }
        .sheet(item: $assigningTask, onDismiss: {
            viewModel.refresh()
        }) { task in
            SuspendedTaskAssignSheet(taskTitle: task.title) { targetDate in
                viewModel.assignSuspendedTask(task, to: targetDate)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .confirmationDialog(
            "删除悬置任务",
            isPresented: Binding(
                get: { deletingTask != nil },
                set: { if !$0 { deletingTask = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let task = deletingTask {
                Button("删除", role: .destructive) {
                    viewModel.deleteSuspendedTask(task)
                    deletingTask = nil
                }
            }
            Button("取消", role: .cancel) {
                deletingTask = nil
            }
        } message: {
            Text("悬置箱不是回收站。删除后不会保留后路。")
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

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
                Text("暂存未分配日期的任务。到期前可续期、分配或删除。")
                    .font(.caption)
                    .foregroundColor(.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: WeekSpacing.sm) {
                    statColumn(value: "\(stats.total)", label: "总数")
                    statColumn(value: "\(stats.dueSoon)", label: "7天内到期")
                    statColumn(value: "\(stats.dueToday)", label: "今日到期")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(WeekSpacing.lg)
            .extensionAccentSurface(.accentOrange)
    }

    private var emptyState: some View {
        WeekCard {
            VStack(spacing: WeekSpacing.md) {
                Image(systemName: "hourglass.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.suspendedModuleTint)

                Text("把暂时无法承诺到特定日期的任务放这里。")
                    .font(.bodyMedium)
                    .foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)

                Button("新增悬置任务") {
                    requestCreateSuspendedTask()
                }
                .buttonStyle(.borderedProminent)
                .tint(.suspendedModuleTint)
                .accessibilityIdentifier("suspendedEmptyCreateButton")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, WeekSpacing.xl)
        }
    }

    private func requestCreateSuspendedTask() {
        if VIPQuotaPolicy.canCreateSuspendedTask(
            suspendedTaskCount: viewModel.suspendedTasks.count,
            hasVIP: settings.hasVIPAccess
        ) {
            showingCreateSheet = true
        } else {
            showingQuotaPaywall = true
        }
    }

    private var footerCreateButton: some View {
        Button("新增悬置任务") {
            requestCreateSuspendedTask()
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundColor(.white)
        .padding(.horizontal, WeekSpacing.xl)
        .padding(.vertical, WeekSpacing.md)
        .background(Color.suspendedModuleGradient)
        .clipShape(Capsule())
        .weekSoftShadow(color: Color.suspendedModuleTint.opacity(0.25), radius: 6, x: 0, y: 3)
        .accessibilityIdentifier("suspendedFooterCreateButton")
        .padding(.top, WeekSpacing.md)
        .padding(.bottom, WeekSpacing.xl)
    }

    private func statColumn(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold))
                .foregroundColor(.suspendedModuleTint)
            Text(label)
                .font(.caption2)
                .foregroundColor(.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(title: String, tasks: [SuspendedTaskItem]) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            Text(title)
                .font(.titleSmall)
                .foregroundColor(.textPrimary)

            ForEach(tasks) { task in
                suspendedTaskCard(task)
            }
        }
    }

    private func suspendedTaskCard(_ task: SuspendedTaskItem) -> some View {
        let taskType = taskTypeCatalog.resolve(idRaw: task.taskTypeIdRaw, fallback: task.taskType)

        return VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            HStack(alignment: .top, spacing: WeekSpacing.sm) {
                Image(systemName: taskType.iconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(taskType.color)
                    .frame(width: 32, height: 32)
                    .background(taskType.color.opacity(0.12))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(.headline)
                        .foregroundColor(.textPrimary)
                        .lineLimit(2)

                    if !task.taskDescription.isEmpty {
                        Text(task.taskDescription)
                            .font(.subheadline)
                            .foregroundColor(.textSecondary)
                            .lineLimit(2)
                    }
                }

                Spacer()

                suspendedCountdownBadge(task)
            }

            suspendedMetaRow(task)

            HStack(spacing: WeekSpacing.sm) {
                Button {
                    assigningTask = task
                } label: {
                    Label("分配到某天", systemImage: "calendar.badge.plus")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color.suspendedModuleTint)
                .accessibilityIdentifier("suspendedAssignButton_\(task.id.uuidString)")
                Spacer(minLength: 0)

                Menu {
                    Button("分配到某天", systemImage: "calendar.badge.plus") {
                        assigningTask = task
                    }
                    Button("编辑", systemImage: "pencil") {
                        editingTask = task
                    }
                    Button("续期 10 天", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90") {
                        viewModel.extendSuspendedTask(task, by: 10)
                    }
                    Button("续期 30 天", systemImage: "clock.badge") {
                        viewModel.extendSuspendedTask(task, by: 30)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundColor(.textSecondary)
                }
                .accessibilityIdentifier("suspendedTaskMenuButton_\(task.id.uuidString)")

                Button {
                    deletingTask = task
                } label: {
                    Image(systemName: "trash.circle")
                        .font(.title3)
                        .foregroundColor(.accent)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("suspendedDeleteButton_\(task.id.uuidString)")
            }
        }
        .padding(WeekSpacing.md)
        .extensionAccentSurface(task.remainingDays() <= 7 ? .accentOrange : .accentGreen, strength: 0.38)
    }

    private func suspendedMetaRow(_ task: SuspendedTaskItem) -> some View {
        let taskType = taskTypeCatalog.resolve(idRaw: task.taskTypeIdRaw, fallback: task.taskType)

        return HStack(spacing: 6) {
            Text(taskType.name)
                .font(.caption2.weight(.semibold))
                .foregroundColor(taskType.color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(taskType.color.opacity(0.12))
                .clipShape(Capsule())

            Text("·")
                .font(.caption)
                .foregroundColor(.textTertiary)

            Text(SuspendedTaskMetaFormatter.deadlineText(remainingDays: task.remainingDays()))
                .font(.caption)
                .foregroundColor(.textSecondary)

            Text("·")
                .font(.caption)
                .foregroundColor(.textTertiary)

            Label(SuspendedTaskMetaFormatter.stepsText(count: task.steps.count), systemImage: "list.bullet")
                .font(.caption)
                .foregroundColor(.textSecondary)

            Text("·")
                .font(.caption)
                .foregroundColor(.textTertiary)

            Label(SuspendedTaskMetaFormatter.attachmentsText(count: task.attachments.count), systemImage: "paperclip")
                .font(.caption)
                .foregroundColor(.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)
        }
    }
}

private struct SuspendedTaskEditorSheet: View {
    let title: String
    let initialTitle: String
    let initialDescription: String
    let initialType: TaskType
    let initialTypeIdRaw: String
    let initialCountdownDays: Int
    let initialSteps: [TaskStep]
    let initialAttachments: [TaskAttachment]
    let onSave: (String, String, TaskType, String, Int, [TaskStep], [TaskAttachment]) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: UserSettings
    @Query(sort: \TaskTypeDefinition.sortOrder) private var taskTypeDefinitions: [TaskTypeDefinition]
    @State private var taskTitle: String
    @State private var taskDescription: String
    @State private var taskType: TaskType
    @State private var taskTypeIdRaw: String
    @State private var countdownDays: Int
    @State private var stepDrafts: [SuspendedStepDraft]
    @State private var attachments: [TaskAttachment]
    @State private var newStepTitle: String = ""
    @FocusState private var isStepInputFocused: Bool
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var imagePreviewItem: ImagePreviewItem?

    init(
        title: String,
        initialTitle: String = "",
        initialDescription: String = "",
        initialType: TaskType = .regular,
        initialTypeIdRaw: String? = nil,
        initialCountdownDays: Int = 10,
        initialSteps: [TaskStep] = [],
        initialAttachments: [TaskAttachment] = [],
        onSave: @escaping (String, String, TaskType, String, Int, [TaskStep], [TaskAttachment]) -> Void
    ) {
        self.title = title
        self.initialTitle = initialTitle
        self.initialDescription = initialDescription
        self.initialType = initialType
        self.initialTypeIdRaw = initialTypeIdRaw ?? initialType.rawValue
        self.initialCountdownDays = initialCountdownDays
        self.initialSteps = initialSteps
        self.initialAttachments = initialAttachments
        self.onSave = onSave
        _taskTitle = State(initialValue: initialTitle)
        _taskDescription = State(initialValue: initialDescription)
        _taskType = State(initialValue: initialType)
        _taskTypeIdRaw = State(initialValue: initialTypeIdRaw ?? initialType.rawValue)
        _countdownDays = State(initialValue: initialCountdownDays)
        _stepDrafts = State(
            initialValue: initialSteps
                .sorted {
                    if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                    return $0.createdAt < $1.createdAt
                }
                .enumerated()
                .map { index, step in
                    SuspendedStepDraft(
                        id: UUID(),
                        title: step.title,
                        isCompleted: step.isCompleted,
                        sortOrder: index
                    )
                }
        )
        _attachments = State(initialValue: initialAttachments)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: WeekSpacing.lg) {
                    WeekCard(accentColor: .accentOrange) {
                        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                            Text("在这里记录未决定具体时限的任务")
                                .font(.titleSmall)
                                .foregroundColor(.textPrimary)
                            Text("暂时不属于任何一天、须在倒计时内再次决策。")
                                .font(.bodySmall)
                                .foregroundColor(.textSecondary)
                        }
                    }

                    WeekCard(accentColor: selectedTaskTypeColor) {
                        VStack(alignment: .leading, spacing: WeekSpacing.md) {
                            TextField("输入任务名称", text: $taskTitle)
                                .font(.titleSmall)
                                .padding(WeekSpacing.md)
                                .background(Color.backgroundTertiary)
                                .cornerRadius(WeekRadius.medium)
                                .accessibilityIdentifier("suspendedTaskTitleField")

                            TextField("输入任务描述", text: $taskDescription, axis: .vertical)
                                .font(.bodyMedium)
                                .lineLimit(3...5)
                                .padding(WeekSpacing.md)
                                .background(Color.backgroundTertiary)
                                .cornerRadius(WeekRadius.medium)

                            VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                                Text("任务类型")
                                    .font(.captionBold)
                                    .foregroundColor(.textSecondary)
                                ScrollView(.horizontal) {
                                    HStack(spacing: WeekSpacing.xs) {
                                        ForEach(availableTaskTypeDefinitions, id: \.idRaw) { definition in
                                            suspendedTypeChip(definition)
                                        }
                                    }
                                }
                                .scrollIndicators(.hidden)
                            }
                        }
                    }

                    WeekCard {
                        VStack(alignment: .leading, spacing: WeekSpacing.md) {
                            Text("步骤")
                                .font(.titleSmall)
                                .foregroundColor(.textPrimary)

                            if stepDrafts.isEmpty {
                                Text("暂无步骤")
                                    .font(.caption)
                                    .foregroundColor(.textSecondary)
                            } else {
                                VStack(spacing: WeekSpacing.sm) {
                                    ForEach(stepDrafts) { draft in
                                        stepRow(for: draft.id)
                                    }
                                }
                            }

                            HStack(spacing: WeekSpacing.sm) {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundColor(.accentGreen)
                                TextField("新增步骤", text: $newStepTitle)
                                    .focused($isStepInputFocused)
                                    .onSubmit { addNewStep() }
                                if !newStepTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Button("添加") {
                                        addNewStep()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.accentGreen)
                                }
                            }
                        }
                    }

                    WeekCard {
                        VStack(alignment: .leading, spacing: WeekSpacing.md) {
                            Text("附件")
                                .font(.titleSmall)
                                .foregroundColor(.textPrimary)

                            let columns = [
                                GridItem(.adaptive(minimum: 92), spacing: WeekSpacing.sm)
                            ]
                            LazyVGrid(columns: columns, spacing: WeekSpacing.sm) {
                                ForEach(attachments, id: \.id) { attachment in
                                    attachmentTile(attachment)
                                }
                                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                                    RoundedRectangle(cornerRadius: WeekRadius.medium)
                                        .fill(Color.suspendedModuleTintLight.opacity(0.22))
                                        .frame(height: 96)
                                        .overlay {
                                            VStack(spacing: 6) {
                                                Image(systemName: "plus.square.fill")
                                                    .font(.title2)
                                                    .foregroundColor(.suspendedModuleTint)
                                                Text("添加")
                                                    .font(.captionBold)
                                                    .foregroundColor(.suspendedModuleTint)
                                            }
                                        }
                                }
                                .onChange(of: selectedPhoto) { _, newItem in
                                    loadPhoto(newItem)
                                }
                            }
                        }
                    }

                    WeekCard(accentColor: .suspendedModuleTint) {
                        VStack(alignment: .leading, spacing: WeekSpacing.md) {
                            Text("倒计时")
                                .font(.titleSmall)
                                .foregroundColor(.textPrimary)

                            let presets = SuspendedCountdownPreset.options(includingDefault: countdownDays)
                            let columns = [GridItem(.adaptive(minimum: 62), spacing: WeekSpacing.sm)]
                            LazyVGrid(columns: columns, spacing: WeekSpacing.sm) {
                                ForEach(presets, id: \.self) { value in
                                    presetChip(label: "\(value)天", days: value)
                                }
                            }

                            Stepper(value: $countdownDays, in: 1...120) {
                                Text("倒计时 \(countdownDays) 天")
                                    .font(.bodyMedium)
                                    .foregroundColor(.textSecondary)
                            }
                        }
                    }
                }
                .padding(WeekSpacing.base)
            }
            .weekSceneBackground(.nebulaConstellations)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        normalizeStepOrder()
                        let normalizedSteps = stepDrafts
                            .sorted { $0.sortOrder < $1.sortOrder }
                            .map { draft in
                                TaskStep(
                                    title: draft.title,
                                    isCompleted: draft.isCompleted,
                                    sortOrder: draft.sortOrder,
                                    createdAt: draft.createdAt
                                )
                            }
                        onSave(
                            taskTitle,
                            taskDescription,
                            taskType,
                            taskTypeIdRaw,
                            countdownDays,
                            normalizedSteps,
                            attachments
                        )
                        dismiss()
                    }
                    .disabled(taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || countdownDays <= 0)
                    .accessibilityIdentifier("suspendedTaskSaveButton")
                }
            }
        }
        .fullScreenCover(item: $imagePreviewItem) { item in
            ImageViewerScreen(image: item.image)
        }
    }

    private var availableTaskTypeDefinitions: [TaskTypeDefinition] {
        let active = taskTypeDefinitions.filter { !$0.isArchived }
        if active.isEmpty { return TaskTypeDefinition.builtInDefinitions() }
        if active.contains(where: { $0.idRaw == taskTypeIdRaw }) { return active }
        if let selected = taskTypeDefinitions.first(where: { $0.idRaw == taskTypeIdRaw }) { return active + [selected] }
        return active
    }

    private var selectedTaskTypeColor: Color {
        taskTypeDefinitions.first { $0.idRaw == taskTypeIdRaw }?.color ?? taskType.color
    }

    private func suspendedTypeChip(_ definition: TaskTypeDefinition) -> some View {
        let isSelected = taskTypeIdRaw == definition.idRaw
        return Button {
            taskType = definition.baseKind
            taskTypeIdRaw = definition.idRaw
        } label: {
            HStack(spacing: WeekSpacing.xs) {
                Image(systemName: definition.iconName)
                    .font(.caption)
                Text(definition.name)
                    .font(.captionBold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .foregroundColor(isSelected ? definition.color : .textSecondary)
            .frame(minWidth: 78, minHeight: 36)
            .padding(.horizontal, 8)
            .background(isSelected ? definition.color.opacity(0.15) : Color.backgroundTertiary)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isSelected ? definition.color : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func presetChip(label: String, days: Int) -> some View {
        let isSelected = countdownDays == days
        return Button(label) {
            countdownDays = days
        }
        .font(.captionBold)
        .foregroundColor(isSelected ? .white : .suspendedModuleTint)
        .padding(.horizontal, WeekSpacing.md)
        .padding(.vertical, WeekSpacing.sm)
        .background(isSelected ? Color.suspendedModuleTint : Color.suspendedModuleTint.opacity(0.12))
        .clipShape(Capsule())
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func stepRow(for stepID: UUID) -> some View {
        if let index = stepDrafts.firstIndex(where: { $0.id == stepID }) {
            let binding = $stepDrafts[index]
            HStack(spacing: WeekSpacing.sm) {
                Button {
                    binding.isCompleted.wrappedValue.toggle()
                } label: {
                    Image(systemName: binding.isCompleted.wrappedValue ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(binding.isCompleted.wrappedValue ? .accentGreen : .textTertiary)
                }
                .buttonStyle(.plain)

                TextField("步骤内容", text: binding.title, axis: .vertical)
                    .font(.bodyMedium)
                    .lineLimit(1...6)

                Spacer()

                HStack(spacing: WeekSpacing.xs) {
                    Button {
                        guard index > 0 else { return }
                        stepDrafts.swapAt(index, index - 1)
                        normalizeStepOrder()
                    } label: {
                        Image(systemName: "arrow.up")
                    }
                    .disabled(index == 0)

                    Button {
                        guard index < stepDrafts.count - 1 else { return }
                        stepDrafts.swapAt(index, index + 1)
                        normalizeStepOrder()
                    } label: {
                        Image(systemName: "arrow.down")
                    }
                    .disabled(index == stepDrafts.count - 1)

                    Button {
                        stepDrafts.remove(at: index)
                        normalizeStepOrder()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .foregroundColor(.suspendedModuleTint)
                }
                .font(.caption)
            }
            .padding(WeekSpacing.sm)
            .background(Color.backgroundTertiary)
            .cornerRadius(WeekRadius.medium)
        }
    }

    private func addNewStep() {
        let normalized = newStepTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return }
        let step = SuspendedStepDraft(id: UUID(), title: normalized, isCompleted: false, sortOrder: stepDrafts.count)
        stepDrafts.append(step)
        normalizeStepOrder()
        newStepTitle = ""
        isStepInputFocused = true
    }

    private func normalizeStepOrder() {
        for index in stepDrafts.indices {
            stepDrafts[index].sortOrder = index
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        item.loadTransferable(type: Data.self) { result in
            guard case .success(let data) = result, let data else { return }
            let attachment = TaskAttachment(data: data, fileName: "image.jpg", fileType: "image/jpeg")
            DispatchQueue.main.async {
                attachments.append(attachment)
            }
        }
    }

    private func deleteAttachment(_ attachment: TaskAttachment) {
        if let index = attachments.firstIndex(where: { $0.id == attachment.id }) {
            attachments.remove(at: index)
        }
    }

    @ViewBuilder
    private func attachmentTile(_ attachment: TaskAttachment) -> some View {
        let fileLabel = attachment.fileName.isEmpty ? "附件" : attachment.fileName

        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: WeekRadius.medium)
                .fill(Color.suspendedModuleTintLight.opacity(0.16))
                .frame(height: 96)
                .overlay(alignment: .bottomLeading) {
                    Text(fileLabel)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(2)
                        .foregroundColor(.textPrimary)
                        .padding(8)
                }

            if let data = attachment.data {
                AttachmentThumbnail(data: data)
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous))
            }

            Button {
                deleteAttachment(attachment)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.white)
                    .background(Circle().fill(.black.opacity(0.45)))
            }
            .offset(x: 6, y: -6)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard let data = attachment.data, let previewImage = UIImage(data: data) else { return }
            imagePreviewItem = ImagePreviewItem(image: previewImage)
        }
    }
}

private struct SuspendedStepDraft: Identifiable {
    let id: UUID
    var title: String
    var isCompleted: Bool
    var sortOrder: Int
    /// Carried across from the persisted step so that saving an untouched step
    /// does not look like a content change to the sync layer.
    var createdAt: Date = Date()
}

private struct SuspendedTaskAssignSheet: View {
    let taskTitle: String
    let onAssign: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var targetDate = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: WeekSpacing.lg) {
                WeekCard(accentColor: .suspendedModuleTint) {
                    VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                        Text(taskTitle)
                            .font(.titleSmall)
                            .foregroundColor(.textPrimary)
                        Text("把这项悬置任务真正落到某一天。若那一天或所属周不存在，系统会自动补齐。")
                            .font(.bodySmall)
                            .foregroundColor(.textSecondary)
                    }
                }

                DatePicker(
                    "目标日期",
                    selection: $targetDate,
                    in: Date()...,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .padding()
                .background(Color.backgroundSecondary)
                .clipShape(RoundedRectangle(cornerRadius: WeekRadius.medium))

                Spacer()
            }
            .padding(WeekSpacing.base)
            .weekSceneBackground(.nebulaConstellations)
            .navigationTitle("分配到某天")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认分配") {
                        onAssign(targetDate)
                        dismiss()
                    }
                }
            }
        }
    }
}

private func suspendedDeadlineLabel(for task: SuspendedTaskItem) -> String {
    SuspendedTaskMetaFormatter.deadlineText(remainingDays: task.remainingDays())
}

private func suspendedCountdownBadge(_ task: SuspendedTaskItem) -> some View {
    let days = task.remainingDays()
    let color: Color = days <= 1 ? .red : (days <= 7 ? .accentOrange : .accentGreen)

    return Text(days <= 0 ? "到期" : "D-\(days)")
        .font(.captionBold)
        .foregroundColor(color)
        .padding(.horizontal, WeekSpacing.sm)
        .padding(.vertical, 6)
        .background(color.opacity(0.12))
        .clipShape(Capsule())
}

enum SuspendedTaskMetaFormatter {
    static func deadlineText(remainingDays: Int) -> String {
        if remainingDays < 0 {
            // Reachable once the suspended box is configured to keep overdue
            // tasks instead of deleting them at the deadline.
            return String(
                format: String(localized: "suspended.deadline.overdue", defaultValue: "已逾期 %d 天"),
                abs(remainingDays)
            )
        }
        if remainingDays == 0 {
            return "今日到期"
        }
        return "\(remainingDays) 天后到期"
    }

    static func stepsText(count: Int) -> String {
        "\(count) 步骤"
    }

    static func attachmentsText(count: Int) -> String {
        "\(count) 附件"
    }
}

// MARK: - Mind Stamps Module Preview

private struct MindStampsModulePreview: View {
    let viewModel: MindStampViewModel
    let animationsActive: Bool
    var zoomNamespace: Namespace.ID? = nil
    var reduceMotion: Bool = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationLink {
            MindStampsFullView(viewModel: viewModel)
                .weekZoomNavigationDestination(
                    sourceID: "hub.mindstamps",
                    in: zoomNamespace,
                    reduceMotion: reduceMotion
                )
        } label: {
            LiveModuleTile(
                items: viewModel.stamps,
                initialDelay: .seconds(2.4),
                isActive: animationsActive,
                accessibilityIdentifier: "extensionsMindStampsLiveTile",
                aspectRatio: dynamicTypeSize.isAccessibilitySize ? nil : 1.12,
                minHeight: dynamicTypeSize.isAccessibilitySize ? 150 : 0,
                tint: { _ in Color.accentPink },
                emptyTint: .accentPink,
                quenyaMotif: .star
            ) { stamp in
                MindStampLiveTile(stamp: stamp, totalCount: viewModel.stamps.count)
            } emptyContent: {
                HubEmptyTile(
                    title: String(localized: "extensions.module.mindstamps.title"),
                    message: String(localized: "extensions.hub.mindstamps.empty"),
                    icon: "bandage.fill",
                    tint: .accentPink
                )
            }
            .weekZoomTransitionSource(id: "hub.mindstamps", in: zoomNamespace)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("extensionsMindStampsSeeAllButton")
    }
}

// MARK: - Live Hub Tile Faces

extension ProjectTileSnapshot: Identifiable {
    var id: UUID { projectID }
}

/// 上报 hub 上方区块（2×2 瓦片 + 习惯卡）的自然高度，供项目卡计算可拉伸的富余空间。
private struct HubUpperSectionHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct HubEmptyTile: View {
    let title: String
    let message: String
    let icon: String
    let tint: Color
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            HubModuleLabel(title: title, icon: icon, tint: tint, trailing: "")
            Spacer(minLength: 0)
            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.textSecondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            Text(String(localized: "extensions.hub.empty.tap_to_see_all"))
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(WeekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HabitEmptyLiveTile: View {
    let title: String
    let message: String
    let icon: String
    let tint: Color
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            HubModuleLabel(title: title, icon: icon, tint: tint, trailing: "")

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: WeekSpacing.sm))
                : AnyLayout(HStackLayout(alignment: .center, spacing: WeekSpacing.sm))
            layout {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(tint.opacity(0.7))
                    .accessibilityHidden(true)
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                Label(
                    String(localized: "extensions.hub.empty.tap_to_see_all"),
                    systemImage: "chevron.right"
                )
                .font(.caption2.weight(.medium))
                .foregroundStyle(Color.textTertiary)
            }
        }
        .padding(WeekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MindStampLiveTile: View {
    let stamp: MindStampItem
    let totalCount: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themeSkin) private var skin

    private var image: UIImage? {
        guard let blob = stamp.imageBlob else { return nil }
        return UIImage(data: blob)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.xs) {
            HubModuleLabel(
                title: String(localized: "extensions.module.mindstamps.title") + " · \(totalCount)",
                icon: "bandage.fill",
                tint: image == nil ? .accentPink : .white,
                textColor: image == nil ? .textSecondary : .white,
                trailing: "",
                showsChevron: image == nil,
                overImage: image != nil
            )

            Spacer(minLength: WeekSpacing.sm)

            Text(stamp.text.isEmpty ? String(localized: "extensions.hub.mindstamps.image_only") : "\u{201C}\(stamp.text)\u{201D}")
                .font(.system(size: 19, weight: .bold, design: skin.typography.bodyDesign))
                .foregroundStyle(image == nil ? Color.textPrimary : .white)
                .shadow(color: image == nil ? .clear : Color.black.opacity(0.35), radius: 3, y: 1)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (image == nil ? 3 : 2))
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)

            Text(stamp.createdAt, format: .dateTime.month().day().hour().minute())
                .font(.caption2.weight(.medium))
                .foregroundStyle(image == nil ? Color.textTertiary : .white.opacity(0.84))
                .monospacedDigit()
        }
        .padding(WeekSpacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            GeometryReader { proxy in
                ZStack {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                        // Dual-end scrim ensures top pill and bottom quote stay legible on any photo.
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.28), location: 0.0),
                                .init(color: .black.opacity(0.04), location: 0.35),
                                .init(color: .black.opacity(0.22), location: 0.62),
                                .init(color: .black.opacity(0.76), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    } else if skin.card == nil {
                        Color.accentPink.opacity(0.05)
                    }
                }
                .clipped()
                .accessibilityHidden(true)
            }
        }
    }
}

private struct SuspendedTaskLiveTile: View {
    let task: SuspendedTaskItem
    let totalCount: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    private let calendar = Calendar(identifier: .iso8601)

    private var deadline: Date { calendar.startOfDay(for: task.decisionDeadline) }
    private var today: Date { calendar.startOfDay(for: Date()) }
    private var daysLeft: Int { calendar.dateComponents([.day], from: today, to: deadline).day ?? 0 }

    private var countdownColor: Color {
        daysLeft <= 0 ? .taskDDL : .suspendedModuleTint
    }

    /// Subtle urgency arc: closer deadlines fill more of the open 260° gauge.
    private var gaugeProgress: CGFloat {
        if daysLeft <= 0 { return 1.0 }
        let clamped = min(Double(daysLeft), 30.0)
        return CGFloat(max(0.18, 1.0 - (clamped / 34.0)))
    }

    /// Big numeral + caption: how long until this task must be decided.
    private var countdown: (value: String, caption: String) {
        if daysLeft > 0 {
            return ("\(daysLeft)", String(localized: "extensions.hub.suspended.countdown.days", defaultValue: "天后决定"))
        }
        if daysLeft == 0 {
            return (
                String(localized: "extensions.hub.suspended.countdown.today_value", defaultValue: "今天"),
                String(localized: "extensions.hub.suspended.countdown.today", defaultValue: "需要决定")
            )
        }
        return ("\(-daysLeft)", String(localized: "extensions.hub.suspended.countdown.overdue", defaultValue: "天前已到期"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.xs) {
            HubModuleLabel(
                title: String(localized: "extensions.module.suspended.title"),
                icon: "hourglass.circle.fill",
                tint: .suspendedModuleTint,
                trailing: String(
                    format: String(localized: "extensions.hub.suspended.count"),
                    locale: Locale.current,
                    Int64(totalCount)
                )
            )

            Spacer(minLength: 2)

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(countdown.value)
                        .font(.system(size: 36, weight: .bold, design: skin.typography.bodyDesign))
                        .foregroundStyle(countdownColor)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(countdown.caption)
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                }
            } else {
                ZStack {
                    Circle()
                        .trim(from: 0.14, to: 0.86)
                        .stroke(
                            countdownColor.opacity(colorScheme == .dark ? 0.22 : 0.16),
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(90))
                    Circle()
                        .trim(from: 0.14, to: 0.14 + 0.72 * gaugeProgress)
                        .stroke(
                            countdownColor,
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(90))

                    VStack(spacing: 0) {
                        Text(countdown.value)
                            .font(.system(size: 23, weight: .bold, design: skin.typography.bodyDesign))
                            .foregroundStyle(countdownColor)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .contentTransition(.numericText())
                        Text(countdown.caption)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)
                }
                .frame(width: 68, height: 68)
                .frame(maxWidth: .infinity)
            }

            Spacer(minLength: 2)

            HStack(spacing: 6) {
                Circle()
                    .fill(task.taskType.color)
                    .frame(width: 6, height: 6)
                Text(task.title)
                    .font(.system(size: 12, weight: .semibold, design: skin.typography.bodyDesign))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.50 : 0.62),
                in: RoundedRectangle(cornerRadius: max(WeekRadius.small, 8), style: .continuous)
            )
            .accessibilityElement(children: .combine)
            .accessibilityLabel(task.title + ", " + task.taskType.displayName)
        }
        .padding(WeekSpacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ProjectFocusLiveTile: View {
    let snapshot: ProjectTileSnapshot
    let projectCount: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    private let calendar = Calendar(identifier: .iso8601)

    /// 焦点卡在浅色卡片上呈现，项目色只作前景与描边，过亮的色系需压暗后才可读。
    private var projectColor: Color { Color.weekyiiEmphasis(hex: snapshot.colorHex) }

    /// Display-only split of the snapshot counts. `remainingCount` already
    /// includes overdue tasks, so the open-and-on-time share is derived here
    /// instead of showing the overdue ones twice.
    private var openCount: Int { max(snapshot.remainingCount - snapshot.expiredCount, 0) }

    /// One segment per task reads well up to this size; beyond it the bar
    /// switches to proportional blocks so segments never become hairlines.
    private static let segmentLimit = 20

    private var today: Date { calendar.startOfDay(for: Date()) }

    private var nextTaskIsOverdue: Bool {
        guard let date = snapshot.nextTaskDate else { return false }
        return calendar.startOfDay(for: date) < today
    }

    /// Actionable tasks after the next step. Matched by task identity, so the
    /// next step is never listed twice, even when titles or dates repeat.
    /// Overdue tasks are not part of `upcomingTasks` (count only).
    private var laterTasks: [ProjectTileTaskEntry] {
        guard let nextTaskID = snapshot.nextTaskID else { return snapshot.upcomingTasks }
        return snapshot.upcomingTasks.filter { $0.taskID != nextTaskID }
    }

    private var statusLine: (text: String, color: Color) {
        if snapshot.totalCount == 0 {
            return (String(localized: "extensions.hub.projects.status.empty", defaultValue: "还没有任务"), .textTertiary)
        }
        if snapshot.completedCount >= snapshot.totalCount {
            return (String(localized: "extensions.hub.projects.status.done", defaultValue: "全部完成"), .accentGreen)
        }
        if snapshot.expiredCount > 0 {
            let overdue = String(
                format: String(localized: "extensions.hub.projects.status.overdue", defaultValue: "%lld 项已逾期"),
                locale: Locale.current,
                Int64(snapshot.expiredCount)
            )
            if openCount == 0 {
                return (overdue + String(localized: "extensions.hub.projects.status.stalled_suffix", defaultValue: "，项目停滞中"), .taskDDL)
            }
            return (overdue, .taskDDL)
        }
        return (
            String(
                format: String(localized: "extensions.hub.projects.status.open", defaultValue: "待推进 %lld 项"),
                locale: Locale.current,
                Int64(openCount)
            ),
            .textSecondary
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            HubModuleLabel(
                title: String(localized: "extensions.module.projects.title"),
                icon: snapshot.icon,
                tint: projectColor,
                trailing: String(
                    format: String(localized: "extensions.hub.projects.total_projects", defaultValue: "共 %lld 个项目"),
                    locale: Locale.current,
                    Int64(projectCount)
                )
            )

            let titleLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: WeekSpacing.xs))
                : AnyLayout(HStackLayout(alignment: .center))
            titleLayout {
                Text(snapshot.name)
                    .font(.system(size: 18, weight: .bold, design: skin.typography.bodyDesign))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .fixedSize(horizontal: false, vertical: true)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: WeekSpacing.sm)
                }
                if snapshot.totalCount > 0 {
                    Text("\(snapshot.completedCount) / \(snapshot.totalCount)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.textSecondary)
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.55 : 0.70),
                            in: Capsule()
                        )
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                taskSegments
                statusPill
            }

            // An empty project has nothing to step into; the status line says it all.
            if snapshot.totalCount > 0 {
                nextStepBlock
            }

            if dynamicTypeSize.isAccessibilitySize && !laterTasks.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(laterTasks.enumerated()), id: \.offset) { _, entry in
                        HStack {
                            Text(entry.title)
                                .font(.caption)
                                .foregroundStyle(Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: WeekSpacing.sm)
                            if let date = entry.date {
                                Text(date, format: .dateTime.month().day())
                                    .font(.caption2)
                                    .foregroundStyle(entry.isOverdue ? Color.taskDDL : Color.textTertiary)
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }

            // The stretched card's spare height goes to real content: the
            // two-week rhythm chart, or an invitation when there is nothing yet.
            if snapshot.totalCount == 0 {
                emptyProjectPrompt
            } else {
                ProjectHubRhythmChart(points: snapshot.trend, accent: projectColor)
            }
        }
        .padding(WeekSpacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var statusPill: some View {
        let isAlert = snapshot.expiredCount > 0 && snapshot.completedCount < snapshot.totalCount
        let isDone = snapshot.totalCount > 0 && snapshot.completedCount >= snapshot.totalCount
        let pillBg: Color = isAlert
            ? Color.taskDDL.opacity(colorScheme == .dark ? 0.20 : 0.11)
            : (isDone
                ? Color.accentGreen.opacity(colorScheme == .dark ? 0.20 : 0.12)
                : Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.45 : 0.60))
        return HStack(spacing: 5) {
            Circle()
                .fill(statusLine.color)
                .frame(width: 6, height: 6)
            Text(statusLine.text)
                .font(.caption.weight(.medium))
                .foregroundStyle(statusLine.color)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(pillBg, in: Capsule())
    }

    private var emptyProjectPrompt: some View {
        VStack(spacing: WeekSpacing.sm) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(projectColor.opacity(0.5))
            Text(String(localized: "extensions.hub.projects.empty_prompt", defaultValue: "进入项目，安排第一项任务"))
                .font(.subheadline)
                .foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 96, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: WeekRadius.small, style: .continuous)
                .strokeBorder(projectColor.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
        .padding(.top, WeekSpacing.sm)
    }

    /// Completed (green) → overdue (soft red with crisp outline) → open (neutral), one capsule per task.
    @ViewBuilder
    private var taskSegments: some View {
        let completed = snapshot.completedCount
        let overdue = snapshot.expiredCount
        let open = openCount
        if snapshot.totalCount == 0 {
            Capsule().fill(Color.backgroundTertiary).frame(height: 8)
        } else if snapshot.totalCount <= Self.segmentLimit {
            HStack(spacing: 5) {
                ForEach(0..<completed, id: \.self) { _ in segment(Color.accentGreen) }
                ForEach(0..<overdue, id: \.self) { _ in overdueSegment }
                ForEach(0..<open, id: \.self) { _ in segment(Color.backgroundTertiary) }
            }
            .frame(height: 8)
        } else {
            GeometryReader { proxy in
                let total = CGFloat(max(completed + overdue + open, 1))
                let width = proxy.size.width - 10
                HStack(spacing: 5) {
                    if completed > 0 { segment(Color.accentGreen).frame(width: width * CGFloat(completed) / total) }
                    if overdue > 0 { overdueSegment.frame(width: width * CGFloat(overdue) / total) }
                    if open > 0 { segment(Color.backgroundTertiary) }
                }
            }
            .frame(height: 8)
        }
    }

    private func segment(_ color: Color) -> some View {
        Capsule().fill(color).frame(maxWidth: .infinity)
    }

    private var overdueSegment: some View {
        Capsule()
            .fill(Color.taskDDL.opacity(colorScheme == .dark ? 0.30 : 0.18))
            .overlay {
                Capsule()
                    .strokeBorder(Color.taskDDL.opacity(colorScheme == .dark ? 0.85 : 0.72), lineWidth: 1.25)
            }
            .frame(maxWidth: .infinity)
    }

    private var nextStepBlock: some View {
        let accent = nextTaskIsOverdue ? Color.taskDDL : projectColor
        let barColor = snapshot.nextTaskTitle == nil ? Color.taskDDL.opacity(0.65) : accent
        return HStack(alignment: .center, spacing: 10) {
            Capsule()
                .fill(barColor)
                .frame(width: 3)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "extensions.hub.projects.next_step"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.textTertiary)
                Text(snapshot.nextTaskTitle ?? String(localized: "extensions.hub.projects.no_next_task"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(snapshot.nextTaskTitle != nil ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                if let date = snapshot.nextTaskDate {
                    Text(nextTaskDateText(date))
                        .font(.caption2)
                        .foregroundStyle(nextTaskIsOverdue ? Color.taskDDL : Color.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.42 : 0.55),
            in: RoundedRectangle(cornerRadius: max(WeekRadius.medium, 10), style: .continuous)
        )
        .fixedSize(horizontal: false, vertical: true)
    }

    private func nextTaskDateText(_ date: Date) -> String {
        let dateText = date.formatted(.dateTime.month().day())
        let day = calendar.startOfDay(for: date)
        if calendar.isDate(day, inSameDayAs: today) {
            return dateText + " · " + String(localized: "extensions.hub.projects.next.today", defaultValue: "今天")
        }
        if day < today {
            let days = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            return dateText + " · " + String(
                format: String(localized: "extensions.hub.projects.next.overdue_days", defaultValue: "已逾期 %lld 天"),
                locale: Locale.current,
                Int64(days)
            )
        }
        return dateText
    }
}

/// Two-week rhythm of a project, read from the snapshot's existing trend
/// points: green = finished that day, red = still owed from a past day,
/// accent = planned ahead. Bars grow to whatever height the card offers.
private struct ProjectHubRhythmChart: View {
    let points: [ProjectTileTrendPoint]
    let accent: Color
    @Environment(\.colorScheme) private var colorScheme
    private let calendar = Calendar(identifier: .iso8601)

    private var today: Date { calendar.startOfDay(for: Date()) }
    private var peak: Int { max(points.map { $0.completed + $0.planned }.max() ?? 0, 1) }
    private var isQuiet: Bool { points.allSatisfy { $0.completed == 0 && $0.planned == 0 } }

    private var axisLabels: (leading: String, middle: String, trailing: String) {
        guard !points.isEmpty else { return ("", "", "") }
        let first = axisText(for: points[0].day)
        let mid = axisText(for: points[points.count / 2].day)
        let last = axisText(for: points[points.count - 1].day)
        return (first, mid, last)
    }

    private func axisText(for date: Date) -> String {
        if calendar.isDate(date, inSameDayAs: today) {
            return String(localized: "extensions.hub.projects.next.today", defaultValue: "今天")
        }
        return date.formatted(.dateTime.day())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: WeekSpacing.sm) {
                Text(String(localized: "extensions.hub.projects.rhythm.title", defaultValue: "近两周节奏"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.textSecondary)
                Spacer(minLength: 0)
                legendItem(Color.accentGreen, String(localized: "extensions.hub.projects.rhythm.done", defaultValue: "完成"))
                legendItem(Color.taskDDL.opacity(0.65), String(localized: "extensions.hub.projects.rhythm.owed", defaultValue: "欠下"))
                legendItem(accent.opacity(0.65), String(localized: "extensions.hub.projects.rhythm.planned", defaultValue: "计划"))
            }

            GeometryReader { proxy in
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                        bar(for: point, height: proxy.size.height)
                    }
                }
            }
            .frame(minHeight: 32, maxHeight: .infinity)
            .overlay {
                if isQuiet {
                    Text(String(localized: "extensions.hub.projects.rhythm.quiet", defaultValue: "这两周还没有动静"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Color.backgroundSecondary.opacity(colorScheme == .dark ? 0.72 : 0.85),
                            in: Capsule()
                        )
                }
            }

            let labels = axisLabels
            HStack {
                Text(labels.leading)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.textTertiary)
                Spacer(minLength: 0)
                Text(labels.middle)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.textTertiary)
                Spacer(minLength: 0)
                let lastIsToday = points.last.map { calendar.isDate($0.day, inSameDayAs: today) } ?? false
                Text(labels.trailing)
                    .font(.system(size: 10, weight: lastIsToday ? .semibold : .regular))
                    .foregroundStyle(lastIsToday ? Color.weekyiiPrimary : Color.textTertiary)
            }
            .monospacedDigit()
        }
        .padding(10)
        .background(
            Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.42 : 0.55),
            in: RoundedRectangle(cornerRadius: max(WeekRadius.medium, 10), style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "extensions.hub.projects.rhythm.title", defaultValue: "近两周节奏"))
    }

    @ViewBuilder
    private func bar(for point: ProjectTileTrendPoint, height: CGFloat) -> some View {
        let day = calendar.startOfDay(for: point.day)
        let isFuture = day > today
        let unit = height / CGFloat(peak)
        ZStack(alignment: .bottom) {
            if isFuture {
                Capsule()
                    .strokeBorder(
                        Color.textPrimary.opacity(colorScheme == .dark ? 0.12 : 0.10),
                        lineWidth: 1
                    )
            } else {
                Capsule()
                    .fill(Color.textPrimary.opacity(colorScheme == .dark ? 0.08 : 0.07))
            }
            VStack(spacing: 2) {
                if point.planned > 0 {
                    Capsule()
                        .fill(isFuture ? accent.opacity(0.65) : Color.taskDDL.opacity(0.65))
                        .frame(height: max(4, unit * CGFloat(point.planned) - 2))
                }
                if point.completed > 0 {
                    Capsule()
                        .fill(Color.accentGreen)
                        .frame(height: max(4, unit * CGFloat(point.completed)))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func legendItem(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 10))
                .foregroundStyle(Color.textTertiary)
        }
    }
}

private struct ProjectEmptyLiveTile: View {
    /// 可选固定高度；单屏 Bento 模式下传 `nil` 以填满剩余高度。
    let height: CGFloat?
    @Environment(\.themeSkin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HubModuleLabel(
                title: String(localized: "extensions.module.projects.title"),
                icon: "folder.fill",
                tint: .weekyiiPrimary,
                trailing: ""
            )

            Spacer(minLength: WeekSpacing.md)

            // 没有项目时，整张卡下半部分是空的；用一枚安静的占位图标占住中间，
            // 比让一行文字孤零零贴在顶上更像「这页还等着你写」。
            VStack(spacing: WeekSpacing.sm) {
                if skin.glyphs == .celadon {
                    CeladonGlyphView(glyph: .lotusBowl)
                        .frame(width: 56, height: 56)
                        .foregroundStyle(Color.weekyiiPrimary.opacity(0.32))
                        .accessibilityHidden(true)
                } else {
                    ThemedSymbol(systemName: "folder", size: 56)
                        .font(.system(size: 56, weight: .ultraLight))
                        .foregroundStyle(Color.weekyiiPrimary.opacity(0.22))
                        .accessibilityHidden(true)
                }

                VStack(spacing: 3) {
                    Text(String(localized: "extensions.hub.projects.empty"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.textSecondary)
                    Text(String(localized: "extensions.hub.projects.empty_hint", defaultValue: "点按创建一个项目"))
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                }
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: WeekSpacing.md)
        }
        .padding(WeekSpacing.md)
        .frame(maxWidth: .infinity, maxHeight: height == nil ? .infinity : nil, alignment: .top)
        .frame(height: height, alignment: .top)
    }
}


/// Module label shared by every hub face: a small tinted icon anchors the
/// module, while the text stays crisp and an optional trailing pill / chevron
/// signals navigation.
private struct HubModuleLabel: View {
    enum TrailingStyle {
        case plain
        case pill
    }

    let title: String
    var icon: String? = nil
    var tint: Color = .textTertiary
    /// Retained for compatibility; omitted in the clean standard layout.
    var conceptIcon: String? = nil
    var textColor: Color = .textPrimary
    let trailing: String
    var trailingStyle: TrailingStyle = .plain
    var showsChevron: Bool = true
    /// Drawn over a photo: renders as a frosted translucent capsule pill.
    var overImage: Bool = false
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if overImage {
            overImagePill
        } else if skin.drawsMiddleEarthGlyphs, let section = skin.section {
            bookLabel(section)
        } else {
            standardLabel
        }
    }

    private var overImagePill: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background {
            Capsule()
                .fill(Color.black.opacity(0.38))
                .background(.ultraThinMaterial, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                }
        }
    }

    /// 红皮书：去掉彩色圆底，换成墨线道具图标；标题首字朱红，与页内其他标题一致。
    private func bookLabel(_ section: ThemeSectionSkin) -> some View {
        HStack(spacing: 7) {
            // 玄铁与古金 keeps module captions as quiet text, like the section headers.
            if let icon, section.count != .itemCaption {
                ThemedSymbol(systemName: icon, size: 16)
                    .foregroundColor(section.iconInk?.color ?? tint)
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
            }
            WeekSectionHeader.rubricText(title, section: section, ink: .textSecondary)
                .font(.caption.weight(.semibold))
                .tracking(max(section.titleTracking, 0.6))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !trailing.isEmpty {
                Text(trailing)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(section.countInk?.color ?? .textTertiary)
                    .monospacedDigit()
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var standardLabel: some View {
        HStack(spacing: 7) {
            if let icon {
                Group {
                    if skin.glyphs == .cat, let glyph = CatGlyph(systemName: icon) {
                        CatGlyphView(glyph: glyph)
                            .frame(width: 13, height: 13)
                    } else if skin.glyphs == .celadon, let glyph = CeladonGlyph(systemName: icon) {
                        CeladonGlyphView(glyph: glyph)
                            .frame(width: 13.5, height: 13.5)
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(
                    tint.opacity(colorScheme == .dark ? 0.22 : 0.14),
                    in: RoundedRectangle(cornerRadius: skin.glyphs == .cat ? 12 : max(WeekRadius.small, 7), style: .continuous)
                )
                .overlay {
                    if skin.glyphs == .celadon {
                        RoundedRectangle(cornerRadius: max(WeekRadius.small, 7), style: .continuous)
                            .strokeBorder(tint.opacity(0.32), lineWidth: 0.75)
                    }
                }
                .accessibilityHidden(true)
            }
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: skin.typography.titleDesign))
                .foregroundStyle(textColor)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            trailingView
        }
    }

    @ViewBuilder
    private var trailingView: some View {
        if !trailing.isEmpty || showsChevron {
            HStack(spacing: 3) {
                if !trailing.isEmpty {
                    Text(trailing)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.textSecondary)
                        .monospacedDigit()
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.textTertiary.opacity(0.75))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, trailingStyle == .pill ? 9 : 0)
            .padding(.vertical, trailingStyle == .pill ? 4 : 0)
            .background {
                if trailingStyle == .pill {
                    Capsule()
                        .fill(Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.55 : 0.68))
                }
            }
        }
    }
}

private struct ProjectHubProgressRing: View {
    let progress: Double
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.14), lineWidth: 5)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(progress, format: .percent.precision(.fractionLength(0)))
                .font(.caption2.weight(.bold))
                .foregroundStyle(color)
        }
        .frame(width: 48, height: 48)
    }
}

// MARK: - Projects Full View (Wrapped Existing)

private struct ProjectsFullView: View {
    private enum ProjectFilter: String, CaseIterable, Identifiable {
        case current
        case completed
        case archived

        var id: String { rawValue }
        var title: String {
            switch self {
            case .current: String(localized: "project.filter.current", defaultValue: "进行中")
            case .completed: String(localized: "project.filter.completed", defaultValue: "已完成")
            case .archived: String(localized: "project.filter.archived", defaultValue: "已归档")
            }
        }

        func includes(_ status: ProjectStatus) -> Bool {
            switch self {
            case .current: status == .planning || status == .active
            case .completed: status == .completed
            case .archived: status == .archived
            }
        }
    }

    private enum ProjectDisplayMode: String, CaseIterable, Identifiable {
        case tiles, track
        var id: String { rawValue }
        var title: String {
            switch self {
            case .tiles: String(localized: "project.display.tiles", defaultValue: "磁贴")
            case .track: String(localized: "project.display.track", defaultValue: "轨迹")
            }
        }
    }

    private enum BoardMetrics {
        static let columnSpacing: CGFloat = 6
        static let rowSpacing: CGFloat = 6
        static let horizontalPadding: CGFloat = 16
        static let footerSpacing: CGFloat = 32
    }

    @EnvironmentObject private var settings: UserSettings
    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    @Namespace private var projectZoomNamespace
    @State private var viewModel: ExtensionsViewModel
    @State private var showingCreateSheet = false
    @State private var tileProjects: [ProjectModel] = []
    @State private var isEditingTiles = false
    @State private var draggingProjectID: UUID?
    @State private var deletingProject: ProjectModel?
    @State private var errorMessage: String?
    @State private var selectedFilter: ProjectFilter = .current
    @State private var displayMode: ProjectDisplayMode = .tiles
    @State private var schedulingProject: ProjectModel?
    @State private var showingQuotaPaywall = false

    init(viewModel: ExtensionsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        content
            .accessibilityIdentifier("projectsFullView")
            .weekSceneBackground(.nebulaConstellations)
            .navigationTitle(String(localized: "extensions.tab.projects"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { editToolbar }
            .fullScreenCover(isPresented: $showingCreateSheet, onDismiss: {
                viewModel.refresh()
            }) {
                AnyView(CreateProjectSheet(viewModel: viewModel))
            }
            .sheet(isPresented: $showingQuotaPaywall) {
                AnyView(
                    NavigationStack {
                        VIPServiceView(highlightedFeature: .unlimitedExtensions, showsCloseButton: true)
                    }
                    .environment(PurchaseService.shared)
                )
            }
            .sheet(item: $schedulingProject, onDismiss: {
                viewModel.refresh()
            }) { project in
                AddProjectTaskSheet(project: project, viewModel: viewModel)
            }
            .onAppear {
                syncTileProjectsFromModel(force: true)
            }
            .onChange(of: viewModel.projects.map(\.id)) { _, _ in
                syncTileProjectsFromModel(force: draggingProjectID == nil)
            }
            .onChange(of: viewModel.projects.map(\.status)) { _, _ in
                syncTileProjectsFromModel(force: draggingProjectID == nil)
            }
            .onChange(of: selectedFilter) { _, _ in
                isEditingTiles = false
                draggingProjectID = nil
                syncTileProjectsFromModel(force: true)
            }
            .confirmationDialog(
                String(localized: "project.delete.confirm"),
                isPresented: Binding(
                    get: { deletingProject != nil },
                    set: { if !$0 { deletingProject = nil } }
                ),
                titleVisibility: .visible
            ) {
                deleteDialogActions
            } message: {
                Text(String(localized: "project.delete.choice.message"))
            }
            .onChange(of: viewModel.errorMessage) { _, newValue in
                if let newValue { errorMessage = newValue }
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

    private var content: some View {
        ScrollView {
            VStack(spacing: WeekSpacing.md) {
                if viewModel.projects.isEmpty {
                    emptyStateView
                } else {
                    // Unified iOS-native filter rail + matching view switcher
                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            ForEach(ProjectFilter.allCases) { filter in
                                let isSelected = selectedFilter == filter
                                let count = viewModel.projects.filter { filter.includes($0.status) }.count
                                Button {
                                    withAnimation(WeekMotion.snappy(reduceMotion: reduceMotion)) {
                                        selectedFilter = filter
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(filter.title)
                                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .rounded))
                                            .lineLimit(1)
                                        if count > 0 {
                                            Text("\(count)")
                                                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                                                .foregroundStyle(isSelected ? Color.weekyiiPrimary : Color.textTertiary)
                                        }
                                    }
                                    .foregroundStyle(isSelected ? Color.textPrimary : Color.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(isSelected ? Color.backgroundPrimary : Color.clear)
                                            .shadow(color: isSelected ? .black.opacity(0.06) : .clear, radius: 4, x: 0, y: 1.5)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(Color.backgroundSecondary.opacity(0.88), in: Capsule(style: .continuous))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.textTertiary.opacity(0.14), lineWidth: 0.75)
                        )

                        if !isEditingTiles {
                            HStack(spacing: 2) {
                                ForEach(ProjectDisplayMode.allCases) { mode in
                                    let isSelected = displayMode == mode
                                    Button {
                                        withAnimation(WeekMotion.snappy(reduceMotion: reduceMotion)) {
                                            displayMode = mode
                                        }
                                    } label: {
                                        Image(systemName: mode == .tiles ? "square.grid.2x2.fill" : "chart.bar.xaxis")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(isSelected ? Color.textPrimary : Color.textTertiary)
                                            .frame(width: 32, height: 28)
                                            .background(
                                                Capsule(style: .continuous)
                                                    .fill(isSelected ? Color.backgroundPrimary : Color.clear)
                                                    .shadow(color: isSelected ? .black.opacity(0.06) : .clear, radius: 4, x: 0, y: 1.5)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(mode.title)
                                }
                            }
                            .padding(3)
                            .background(Color.backgroundSecondary.opacity(0.88), in: Capsule(style: .continuous))
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.textTertiary.opacity(0.14), lineWidth: 0.75)
                            )
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("projectDisplayModePicker")
                        }
                    }

                    if tileProjects.isEmpty {
                        WeekCard {
                            VStack(spacing: WeekSpacing.sm) {
                                Image(systemName: selectedFilter == .archived ? "archivebox" : "tray")
                                    .font(.system(size: 32))
                                    .foregroundStyle(Color.textTertiary)
                                Text(String(
                                    format: String(localized: "project.filter.empty", defaultValue: "这里还没有%@的项目"),
                                    selectedFilter.title
                                ))
                                    .font(.bodyMedium)
                                    .foregroundStyle(Color.textSecondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, WeekSpacing.lg)
                        }

                    } else if displayMode == .track {
                        projectTrack
                            .transition(WeekMotion.modeSwitchTransition(reduceMotion: reduceMotion))
                    } else {
                        Group {
                            if isEditingTiles {
                                Text(String(localized: "project.tiles.edit_hint"))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.textSecondary)
                            }

                            ProjectTileGridLayout(
                                columns: settings.effectiveBoardColumnCount,
                                columnSpacing: BoardMetrics.columnSpacing,
                                rowSpacing: BoardMetrics.rowSpacing
                            ) {
                                ForEach(tileProjects) { project in
                                    tileView(for: project)
                                        .layoutValue(key: TileColSpanLayoutKey.self, value: project.tileSize.colSpan)
                                        .layoutValue(key: TileRowSpanLayoutKey.self, value: project.tileSize.rowSpan)
                                }

                            }
                            .animation(draggingProjectID == nil ? .interactiveSpring(response: 0.22, dampingFraction: 0.88) : nil, value: tileProjects.map(\.id))
                            .animation(draggingProjectID == nil ? .interactiveSpring(response: 0.22, dampingFraction: 0.88) : nil, value: tileProjects.map(\.tileSizeRaw))
                            .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.9), value: isEditingTiles)
                            .transaction { transaction in
                                if draggingProjectID != nil {
                                    transaction.animation = nil
                                }
                            }
                        }
                        .transition(WeekMotion.modeSwitchTransition(reduceMotion: reduceMotion))
                    }
                }
            }
            .animation(WeekMotion.snappy(reduceMotion: reduceMotion), value: displayMode)
            .animation(WeekMotion.snappy(reduceMotion: reduceMotion), value: selectedFilter)
            .padding(.horizontal, BoardMetrics.horizontalPadding)
            .padding(.top, WeekSpacing.sm)
            .padding(.bottom, BoardMetrics.footerSpacing)
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }

    // Track view: distinctly different from Tiles — a shared 4-week cross-project
    // timeline on top + a high-density compact single-row action list below.
    private var projectTrack: some View {
        VStack(alignment: .leading, spacing: 14) {
            if selectedFilter == .current {
                projectWeeklyHorizonCard
            }

            VStack(spacing: 0) {
                ForEach(Array(tileProjects.enumerated()), id: \.element.id) { index, project in
                    let snapshot = snapshotForTile(project)
                    NavigationLink(
                        destination: ProjectDetailView(project: project, viewModel: viewModel)
                            .weekZoomNavigationDestination(
                                sourceID: "track.\(project.id.uuidString)",
                                in: projectZoomNamespace,
                                reduceMotion: reduceMotion
                            )
                    ) {
                        projectTrackRow(project, snapshot: snapshot)
                            .weekZoomTransitionSource(
                                id: "track.\(project.id.uuidString)",
                                in: projectZoomNamespace
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("projectTrackRow_\(project.id.uuidString)")

                    if index + 1 < tileProjects.count {
                        Divider()
                            .overlay(Color.textTertiary.opacity(0.14))
                            .padding(.leading, 32)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.textTertiary.opacity(0.14), lineWidth: 0.75)
            )
            .weekSoftShadow(color: .black.opacity(0.04), radius: 8, x: 0, y: 3)
        }
        // Keep the container discoverable without overwriting each row's identifier.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("projectTrackView")
    }

    private var projectWeeklyHorizonCard: some View {
        let isoCal = Calendar(identifier: .iso8601)
        let today = isoCal.startOfDay(for: Date())
        let weekStart = today.startOfWeek
        let windowDays: Double = 28.0
        let windowEnd = isoCal.date(byAdding: .day, value: 28, to: weekStart) ?? today
        let todayOffsetDays = Double(isoCal.dateComponents([.day], from: weekStart, to: today).day ?? 0) + 0.5
        let todayRatio = min(max(todayOffsetDays / windowDays, 0.02), 0.98)

        let weekHeaders: [(label: String, isCurrent: Bool)] = (0..<4).map { idx in
            let d = isoCal.date(byAdding: .day, value: idx * 7, to: weekStart) ?? weekStart
            let wNum = isoCal.component(.weekOfYear, from: d)
            let code = String(format: "W%02d", wNum)
            return (idx == 0 ? "\(code) 本周" : code, idx == 0)
        }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 0) {
                ForEach(Array(weekHeaders.enumerated()), id: \.offset) { _, header in
                    HStack(spacing: 4) {
                        if header.isCurrent {
                            Circle()
                                .fill(Color.weekyiiPrimary)
                                .frame(width: 5, height: 5)
                        }
                        Text(header.label)
                            .font(.system(size: 11, weight: header.isCurrent ? .bold : .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(header.isCurrent ? Color.textPrimary : Color.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(tileProjects) { project in
                    let snapshot = snapshotForTile(project)
                    let color = Color.weekyiiEmphasis(hex: snapshot.colorHex)
                    let fraction = snapshot.totalCount > 0
                        ? min(max(Double(snapshot.completedCount) / Double(snapshot.totalCount), 0), 1)
                        : 0
                    let pct = Int(round(fraction * 100))

                    let pStart = max(isoCal.startOfDay(for: project.startDate), weekStart)
                    let pEndRaw = isoCal.date(byAdding: .day, value: 1, to: isoCal.startOfDay(for: project.endDate)) ?? windowEnd
                    let pEnd = min(max(pEndRaw, isoCal.date(byAdding: .day, value: 3, to: pStart) ?? pEndRaw), windowEnd)
                    let startFrac = min(max(Double(isoCal.dateComponents([.day], from: weekStart, to: pStart).day ?? 0) / windowDays, 0), 0.82)
                    let spanDays = max(Double(isoCal.dateComponents([.day], from: pStart, to: pEnd).day ?? 4), 4.0)
                    let widthFrac = min(max(spanDays / windowDays, 0.16), 1.0 - startFrac)

                    NavigationLink(
                        destination: ProjectDetailView(project: project, viewModel: viewModel)
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(color)
                                    .frame(width: 7, height: 7)
                                Text(snapshot.name)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text("\(pct)%")
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(color)
                            }

                            GeometryReader { geo in
                                let w = geo.size.width
                                let barX = w * CGFloat(startFrac)
                                let barW = max(w * CGFloat(widthFrac), 28)
                                let todayX = w * CGFloat(todayRatio)

                                ZStack(alignment: .leading) {
                                    Capsule(style: .continuous)
                                        .fill(Color.textTertiary.opacity(0.08))
                                        .frame(height: 8)

                                    ForEach(1..<4, id: \.self) { idx in
                                        Rectangle()
                                            .fill(Color.textTertiary.opacity(0.18))
                                            .frame(width: 1, height: 10)
                                            .offset(x: w * CGFloat(idx) / 4.0)
                                    }

                                    ZStack(alignment: .leading) {
                                        Capsule(style: .continuous)
                                            .fill(color.opacity(0.22))
                                            .frame(width: barW, height: 8)

                                        if fraction > 0 {
                                            Capsule(style: .continuous)
                                                .fill(color)
                                                .frame(width: max(barW * CGFloat(fraction), 8), height: 8)
                                        }
                                    }
                                    .offset(x: barX)

                                    Capsule(style: .continuous)
                                        .fill(Color.weekyiiPrimary)
                                        .frame(width: 2, height: 14)
                                        .offset(x: todayX - 1)
                                }
                                .frame(height: 14)
                            }
                            .frame(height: 14)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.textTertiary.opacity(0.14), lineWidth: 0.75)
        )
        .weekSoftShadow(color: .black.opacity(0.04), radius: 10, x: 0, y: 4)
    }

    private func projectTrackRow(_ project: ProjectModel, snapshot: ProjectTileSnapshot) -> some View {
        let color = Color.weekyiiEmphasis(hex: snapshot.colorHex)
        let cal = WeekyiiTimeZone.calendar
        let today = cal.startOfDay(for: Date())
        let weekStart = cal.startOfDay(for: today.startOfWeek)
        let weekEnd = cal.date(byAdding: .day, value: 6, to: weekStart) ?? today

        let hasThisWeekSchedule: Bool = {
            if let nextDate = snapshot.nextTaskDate {
                let d = cal.startOfDay(for: nextDate)
                if d >= weekStart && d <= weekEnd { return true }
            }
            return snapshot.upcomingTasks.contains { entry in
                guard let entryDate = entry.date else { return false }
                let d = cal.startOfDay(for: entryDate)
                return d >= weekStart && d <= weekEnd
            }
        }()
        let needsThisWeekPlan = (selectedFilter == .current && !hasThisWeekSchedule)

        return HStack(alignment: .center, spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)

            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.name)
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)

                if selectedFilter == .current {
                    if hasThisWeekSchedule, let nextTitle = snapshot.nextTaskTitle {
                        HStack(spacing: 5) {
                            Text(nextTitle)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Color.textSecondary)
                                .lineLimit(1)
                            if let date = snapshot.nextTaskDate {
                                Text("· \(WeekyiiWeekday.localizedSymbol(for: date.isoWeekday)) \(date.formatted(.dateTime.month().day()))")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(Color.textTertiary)
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        Text("本周未安排")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.textTertiary)
                    }
                } else {
                    Text("\(snapshot.completedCount)/\(snapshot.totalCount) 完成")
                        .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.textSecondary)
                }
            }

            Spacer(minLength: 6)

            if needsThisWeekPlan {
                Button {
                    schedulingProject = project
                } label: {
                    Text("排进本周")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(color, in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("projectScheduleThisWeek_\(project.id.uuidString)")
            } else {
                HStack(spacing: 6) {
                    if snapshot.totalCount > 0 {
                        Text("\(snapshot.completedCount)/\(snapshot.totalCount)")
                            .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.textSecondary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.textTertiary.opacity(0.65))
                }
            }
        }
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func filterLabel(_ filter: ProjectFilter) -> String {
        let count = viewModel.projects.filter { filter.includes($0.status) }.count
        return count > 0 ? "\(filter.title) · \(count)" : filter.title
    }

    /// "2 个项目有逾期任务，共 8 项" — read from the same tile snapshots.
    private var overdueSummary: String? {
        let overdueCounts = tileProjects.map { snapshotForTile($0).expiredCount }.filter { $0 > 0 }
        guard !overdueCounts.isEmpty else { return nil }
        return String(
            format: String(localized: "project.board.overdue_summary", defaultValue: "%1$lld 个项目有逾期任务，共 %2$lld 项"),
            locale: Locale.current,
            Int64(overdueCounts.count),
            Int64(overdueCounts.reduce(0, +))
        )
    }

    private func requestCreateProject() {
        let activeCount = viewModel.projects.filter { $0.status == .planning || $0.status == .active }.count
        if VIPQuotaPolicy.canCreateProject(activeProjectCount: activeCount, hasVIP: settings.hasVIPAccess) {
            showingCreateSheet = true
        } else {
            showingQuotaPaywall = true
        }
    }

    @ToolbarContentBuilder
    private var editToolbar: some ToolbarContent {
        if !viewModel.projects.isEmpty, !isEditingTiles {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    requestCreateProject()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(String(localized: "project.add"))
                .accessibilityIdentifier("projectsToolbarCreateButton")
            }
        }
        if !tileProjects.isEmpty && displayMode == .tiles {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isEditingTiles ? String(localized: "action.done") : String(localized: "action.edit")) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        isEditingTiles.toggle()
                        if !isEditingTiles {
                            draggingProjectID = nil
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var deleteDialogActions: some View {
        if let project = deletingProject {
            Button(String(localized: "project.delete.choice.only_project"), role: .destructive) {
                viewModel.deleteProject(project, includeTasks: false)
                deletingProject = nil
            }
            Button(String(localized: "project.delete.choice.with_tasks"), role: .destructive) {
                viewModel.deleteProject(project, includeTasks: true)
                deletingProject = nil
            }
        }
        Button(String(localized: "action.cancel"), role: .cancel) {
            deletingProject = nil
        }
    }

    private func syncTileProjectsFromModel(force: Bool) {
        guard force else { return }
        tileProjects = viewModel.sortedProjectsForBoard().filter { project in
            switch selectedFilter {
            case .current:
                project.status == .planning || project.status == .active
            case .completed:
                project.status == .completed
            case .archived:
                project.status == .archived
            }
        }
    }

    @ViewBuilder
    private func tileView(for project: ProjectModel) -> some View {
        let snapshot = snapshotForTile(project)
        let isCompactTile = project.tileSize == .mini || project.tileSize == .small
        let overlayPadding: CGFloat = isCompactTile ? 3 : 6
        let deleteButtonSize: CGFloat = isCompactTile ? 14 : 20
        let resizeIconSize: CGFloat = isCompactTile ? 9 : 12
        let resizeButtonPadding: CGFloat = isCompactTile ? 5 : 8
        let isDraggingTile = draggingProjectID == project.id
        let isCompactBoard = settings.effectiveBoardColumnCount >= 5

        if isEditingTiles {
            ProjectMetroTileView(
                snapshot: snapshot,
                tileSize: project.tileSize,
                statusText: project.status.displayName,
                startDate: project.startDate,
                endDate: project.endDate,
                isEditing: true,
                isDragging: isDraggingTile,
                isCompactBoard: isCompactBoard
            )
            .overlay(alignment: .topTrailing) {
                Button {
                    deletingProject = project
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: deleteButtonSize, weight: .bold))
                        .foregroundStyle(.white, .red)
                        .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 1)
                }
                .padding(overlayPadding)
                .buttonStyle(.plain)
            }
            .overlay(alignment: .bottomTrailing) {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        viewModel.cycleTileSize(for: project)
                    }
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: resizeIconSize, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(resizeButtonPadding)
                        .background(.black.opacity(0.28), in: Circle())
                }
                .padding(overlayPadding)
                .buttonStyle(.plain)
            }
            .contentShape(RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous))
            .opacity(isDraggingTile ? 0.86 : 1)
            .onDrag {
                draggingProjectID = project.id
                return NSItemProvider(object: NSString(string: project.id.uuidString))
            } preview: {
                Color.clear
                    .frame(width: 1, height: 1)
            }
            .onDrop(
                of: [UTType.text.identifier],
                delegate: ProjectTileDropDelegate(
                    targetProjectID: project.id,
                    projects: $tileProjects,
                    draggingProjectID: $draggingProjectID
                ) { orderedIDs in
                    viewModel.updateTileOrder(with: orderedIDs)
                }
            )
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        isEditingTiles = true
                    }
                }
            )
        } else {
            NavigationLink(
                destination: ProjectDetailView(project: project, viewModel: viewModel)
                    .weekZoomNavigationDestination(
                        sourceID: "tile.\(project.id.uuidString)",
                        in: projectZoomNamespace,
                        reduceMotion: reduceMotion
                    )
            ) {
                ProjectMetroTileView(
                    snapshot: snapshot,
                    tileSize: project.tileSize,
                    statusText: project.status.displayName,
                    startDate: project.startDate,
                    endDate: project.endDate,
                    isEditing: false,
                    isDragging: false,
                    isCompactBoard: isCompactBoard
                )
                .weekZoomTransitionSource(
                    id: "tile.\(project.id.uuidString)",
                    in: projectZoomNamespace
                )
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        isEditingTiles = true
                    }
                }
            )
        }
    }

    private func snapshotForTile(_ project: ProjectModel) -> ProjectTileSnapshot {
        viewModel.tileSnapshotsByProjectID[project.id] ?? ProjectTileSnapshot(
            projectID: project.id,
            name: project.name,
            icon: project.icon,
            colorHex: project.color,
            progress: project.progress,
            completedCount: project.completedTaskCount,
            totalCount: project.totalTaskCount,
            remainingCount: max(project.totalTaskCount - project.completedTaskCount, 0),
            expiredCount: project.expiredTaskCount,
            nextTaskTitle: nil,
            nextTaskDate: nil
        )
    }

    private var emptyStateView: some View {
        WeekCard {
            VStack(spacing: WeekSpacing.xl) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 60))
                    .foregroundStyle(Color.weekyiiGradient)

                VStack(spacing: WeekSpacing.sm) {
                    Text(String(localized: "project.empty.title"))
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)

                    Text(String(localized: "project.empty.subtitle"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Button {
                    showingCreateSheet = true
                } label: {
                    HStack(spacing: WeekSpacing.xs) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 16))
                        Text(String(localized: "project.add"))
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(.weekyiiOnPrimary)
                    .padding(.horizontal, WeekSpacing.xl)
                    .padding(.vertical, WeekSpacing.md)
                    .background(Color.weekyiiGradient)
                    .clipShape(Capsule())
                    .weekSoftShadow(color: Color.weekyiiPrimary.opacity(0.3), radius: 8, x: 0, y: 4)
                }
                .accessibilityIdentifier("projectsEmptyCreateButton")
                .buttonStyle(ScaleButtonStyle())
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("projectsEmptyState")
    }
}

private struct ProjectMetroTileView: View {
    let snapshot: ProjectTileSnapshot
    let tileSize: ProjectTileSize
    let statusText: String
    let startDate: Date
    let endDate: Date
    let isEditing: Bool
    let isDragging: Bool
    let isCompactBoard: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeSkin) private var skin

    /// 项目主题强调色（用于淡彩玻璃纸底的柔光浸染、图标章与描边）。
    private var accentColor: Color { Color.weekyiiEmphasis(hex: snapshot.colorHex) }

    /// 磁贴墨色：随浅/深色模式自动保持高对比度。
    private var tileInk: Color { Color.textPrimary }

    private var progressFraction: Double {
        guard snapshot.totalCount > 0 else { return 0 }
        return min(max(Double(snapshot.completedCount) / Double(snapshot.totalCount), 0), 1)
    }

    private var progressPercent: Int {
        Int(round(progressFraction * 100))
    }

    private var remainingDaysLabel: String? {
        let cal = Calendar(identifier: .iso8601)
        let today = cal.startOfDay(for: Date())
        let end = cal.startOfDay(for: endDate)
        let days = cal.dateComponents([.day], from: today, to: end).day ?? 0
        if days > 0 {
            return "剩 \(days) 天"
        } else if days == 0 {
            return "今日截止"
        } else {
            return "已过周期"
        }
    }

    /// 空项目：一个任务都还没有。计数徽标在此状态下会画成 "✓ 0"，读起来像"全部完成"，
    /// 所以空项目一律不渲染计数，只留一条低强度说明。
    private var isEmptyProject: Bool { snapshot.totalCount == 0 }

    /// 窗口右端跟随最晚待办日延伸，因此可能出现的“计划”是快照的固有语义；
    /// 只有确实存在未来列时才需要图例，避免纯历史窗口多占一行说明。
    private var trendFutureStartIndex: Int? {
        let today = Calendar.current.startOfDay(for: Date())
        guard let lastHistory = snapshot.trend.lastIndex(where: { $0.day <= today }),
              lastHistory + 1 < snapshot.trend.count else { return nil }
        return lastHistory + 1
    }

    private var tileCornerRadius: CGFloat {
        guard let radius = skin.card?.cornerRadius else { return WeekRadius.medium }
        return skin.glyphs == .cat ? min(radius, 18) : radius
    }

    private var tileBorderWidth: CGFloat {
        if isEditing { return max(skin.card?.borderWidth ?? 1.5, 1.5) }
        if skin.glyphs == .celadon { return 1.1 }
        return skin.card?.borderWidth ?? 1
    }

    var body: some View {
        let presentation = ProjectTilePresentation(
            snapshot: snapshot,
            size: tileSize,
            isEditing: isEditing,
            liveTick: 0,
            isCompactBoard: isCompactBoard
        )
        let shape = RoundedRectangle(cornerRadius: tileCornerRadius, style: .continuous)

        tileContent(presentation: presentation)
        .padding(.top, presentation.contentInsets.top)
        .padding(.leading, presentation.contentInsets.leading)
        .padding(.bottom, presentation.contentInsets.bottom)
        .padding(.trailing, presentation.contentInsets.trailing)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(tileBackground)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(tileBorderColor, lineWidth: tileBorderWidth)
        )
        .background {
            if let hard = skin.card?.shadow, hard.radius == 0 {
                shape
                    .fill(hard.color.color)
                    .offset(x: isDragging ? hard.x + 1 : hard.x, y: isDragging ? hard.y + 1 : hard.y)
            }
        }
        .weekSoftShadow(
            color: (skin.softShadows || skin.card == nil)
                ? accentColor.opacity(isDragging ? 0.22 : (colorScheme == .dark ? 0.18 : 0.10))
                : .clear,
            radius: isDragging ? 12 : 8,
            x: 0,
            y: isDragging ? 5 : 3
        )
        .scaleEffect(scaleValue)
    }

    private var tileBorderColor: Color {
        if skin.glyphs == .celadon {
            return accentColor.opacity(isEditing ? 0.70 : 0.48)
        }
        if let card = skin.card, !skin.softShadows {
            return isEditing ? accentColor : card.border.color.opacity(0.85)
        }
        return accentColor.opacity(isEditing ? 0.52 : (colorScheme == .dark ? 0.34 : 0.26))
    }

    @ViewBuilder
    private func tileContent(presentation: ProjectTilePresentation) -> some View {
        switch tileSize {
        case .mini:
            miniTileBody(presentation: presentation)
        case .small:
            smallTileBody(presentation: presentation)
        case .medium:
            mediumTileBody(presentation: presentation)
        case .wide:
            wideTileBody(presentation: presentation)
        }
    }

    @ViewBuilder
    private var tileBackground: some View {
        if skin.glyphs == .celadon {
            ZStack {
                Color.backgroundSecondary

                // Saturated Song porcelain enamel glaze tinted with project hue
                LinearGradient(
                    colors: [
                        accentColor.opacity(colorScheme == .dark ? 0.32 : 0.24),
                        accentColor.opacity(colorScheme == .dark ? 0.18 : 0.38)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RadialGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? 0.10 : 0.26),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 2,
                    endRadius: 110
                )

                CeladonFiligreeOverlay(
                    color: accentColor,
                    lineOpacity: colorScheme == .dark ? 0.50 : 0.46,
                    notch: tileSize == .mini ? 4.5 : 6.0
                )
            }
        } else if skin.card != nil, !skin.softShadows {
            // Flat / sharp-edged VIP skins (brutal, neon, paper, terminal, quenya):
            // clean crisp surface fill + restrained accent tint, honoring skin radii with no fuzzy highlight.
            ZStack {
                Color.backgroundSecondary
                accentColor.opacity(colorScheme == .dark ? 0.16 : 0.08)
            }
        } else {
            ZStack {
                // Classic / soft skins (cat, astrolabe, classic): 暖纸玻璃底 + 淡彩项目色柔和浸染
                Color.backgroundSecondary

                LinearGradient(
                    colors: [
                        accentColor.opacity(colorScheme == .dark ? 0.24 : 0.15),
                        accentColor.opacity(colorScheme == .dark ? 0.10 : 0.06)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RoundedRectangle(cornerRadius: tileCornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(colorScheme == .dark ? 0.14 : 0.58),
                                .clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                    .padding(0.5)
            }
        }
    }

    private func miniTileBody(presentation: ProjectTilePresentation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // Micro progress ring wrapping project icon
            ZStack {
                Circle()
                    .stroke(accentColor.opacity(0.20), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: isEmptyProject ? 0 : max(progressFraction, snapshot.completedCount > 0 ? 0.08 : 0))
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: snapshot.icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(accentColor)
            }
            .frame(width: 26, height: 26)

            Spacer(minLength: 0)

            if isEmptyProject {
                Text("—")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(tileInk.opacity(0.45))
            } else {
                Text("\(progressPercent)%")
                    .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(snapshot.expiredCount > 0 ? Color.taskDDL : tileInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            if presentation.showsTitle {
                Text(snapshot.name)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(tileInk.opacity(0.86))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if snapshot.expiredCount > 0, !isEditing {
                Circle()
                    .fill(Color.taskDDL)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 1.5))
                    .accessibilityHidden(true)
            }
        }
    }

    private func smallTileBody(presentation: ProjectTilePresentation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                tileIconBadge(size: 10)

                if presentation.showsTitle {
                    tileTitle(size: 13.5, weight: .bold)
                }

                if snapshot.expiredCount > 0 {
                    overdueChip(compact: true)
                } else if !isEmptyProject {
                    Text("\(progressPercent)%")
                        .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accentColor)
                        .fixedSize()
                }
            }

            Spacer(minLength: 0)

            if isEmptyProject {
                addFirstTaskPanel(showsHint: false, compact: true)
            } else {
                taskSegments(height: 5.5)

                HStack(spacing: 6) {
                    if let next = snapshot.nextTaskTitle, !next.isEmpty {
                        Text(next)
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(tileInk.opacity(0.78))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else if let rem = remainingDaysLabel {
                        Text(rem)
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(tileInk.opacity(0.68))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    Text("\(snapshot.completedCount)/\(snapshot.totalCount)")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(tileInk.opacity(0.68))
                        .fixedSize()
                }
            }
        }
    }

    private func mediumTileBody(presentation: ProjectTilePresentation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            tileHeader(
                presentation: presentation,
                titleFontSize: isEditing ? 14 : 15.5,
                titleWeight: .bold
            )

            if isEmptyProject {
                Spacer(minLength: 0)
                addFirstTaskPanel(showsHint: !isEditing, compact: false)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)

                // Center Bento Hero: Large Progress Ring + Live Metrics Stack
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        Circle()
                            .stroke(accentColor.opacity(0.18), lineWidth: 5.5)
                        Circle()
                            .trim(from: 0, to: max(progressFraction, snapshot.completedCount > 0 ? 0.05 : 0))
                            .stroke(accentColor, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(progressPercent)%")
                            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(tileInk)
                    }
                    .frame(width: 54, height: 54)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(snapshot.completedCount)")
                                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(tileInk)
                            Text("/ \(snapshot.totalCount)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(tileInk.opacity(0.60))
                        }

                        if let rem = remainingDaysLabel {
                            Text(rem)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(accentColor)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)
                }

                Spacer(minLength: 0)

                // Frosted Next-Step Footer Pill
                HStack(spacing: 5) {
                    if let next = snapshot.nextTaskTitle, !next.isEmpty {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 5, height: 5)
                        Text(next)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(tileInk.opacity(0.88))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 2)
                        if let suffix = nextTaskDateSuffix {
                            Text(suffix.text)
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(suffix.isOverdue ? Color.taskDDL : tileInk.opacity(0.62))
                                .fixedSize()
                        }
                    } else {
                        Text(snapshot.expiredCount > 0 ? "本周未安排 · 需补排" : "本周未安排")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(tileInk.opacity(0.62))
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.42 : 0.72),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
            }
        }
    }

    private func wideTileBody(presentation: ProjectTilePresentation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: WeekSpacing.xs) {
                tileIconBadge(size: 11)

                if presentation.showsTitle {
                    tileTitle(size: isEditing ? 15 : 16, weight: .bold)
                }

                if let rem = remainingDaysLabel, !isEditing {
                    Text(rem)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(accentColor.opacity(0.13), in: Capsule())
                        .fixedSize()
                }

                if presentation.showsStatusChip {
                    healthChip
                }
            }

            if isEmptyProject {
                Spacer(minLength: 0)
                addFirstTaskPanel(showsHint: !isEditing, compact: false)
                Spacer(minLength: 0)
            } else {
                // True 2-Column Bento Dashboard: Left (Progress + Bar + Trend) | Right (Upcoming Tasks)
                HStack(alignment: .top, spacing: 12) {
                    // Left column: Progress Hero + Color Segments + Mini Trend
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .lastTextBaseline, spacing: 5) {
                            Text("\(progressPercent)%")
                                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(tileInk)
                            Text("\(snapshot.completedCount)/\(snapshot.totalCount)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(tileInk.opacity(0.62))
                        }

                        taskSegments(height: 6)

                        if presentation.showsTrendChart {
                            trendChart(
                                minHeight: 24,
                                maxHeight: 38
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    // Right column: Up to 3 upcoming tasks simultaneously visible!
                    VStack(alignment: .leading, spacing: 5) {
                        if !snapshot.upcomingTasks.isEmpty {
                            ForEach(Array(snapshot.upcomingTasks.prefix(3).enumerated()), id: \.offset) { _, entry in
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(accentColor)
                                        .frame(width: 5, height: 5)
                                    Text(entry.title)
                                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(tileInk.opacity(0.88))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 2)
                                    if let d = entry.date {
                                        Text(d.formatted(.dateTime.month().day()))
                                            .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(tileInk.opacity(0.55))
                                            .fixedSize()
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.40 : 0.70),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(snapshot.expiredCount > 0 ? "本周未安排" : "已全部完成")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(tileInk.opacity(0.75))
                                if snapshot.expiredCount > 0 {
                                    Text("已遗忘 \(snapshot.expiredCount) 项")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(Color.taskDDL)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.36 : 0.62),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    private func tileHeader(
        presentation: ProjectTilePresentation,
        titleFontSize: CGFloat,
        titleWeight: Font.Weight,
        showsTrendLegend: Bool = false
    ) -> some View {
        HStack(alignment: .center, spacing: WeekSpacing.xs) {
            tileIconBadge(size: 11)

            if presentation.showsTitle {
                tileTitle(size: titleFontSize, weight: titleWeight)
            }

            if showsTrendLegend {
                trendLegend
            }

            if presentation.showsStatusChip {
                healthChip
            }
        }
    }

    private func tileIconBadge(size: CGFloat) -> some View {
        Image(systemName: snapshot.icon)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(accentColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14), in: Capsule())
    }

    // MARK: Display helpers (read-only views of the snapshot)

    /// Deep red that stays legible on every pastel tile surface.
    private static let overdueInk = Color(hex: "#8E2A1C")

    /// `remainingCount` already contains overdue tasks; split them for display.
    private var openCount: Int { max(snapshot.remainingCount - snapshot.expiredCount, 0) }

    /// Beyond this many tasks one-segment-per-task turns into hairlines.
    private static let segmentLimit = 20

    private var isStalled: Bool { snapshot.expiredCount > 0 && openCount == 0 }

    /// Single line, tail-truncated: long words are never split mid-word.
    private func tileTitle(size: CGFloat, weight: Font.Weight = .semibold) -> some View {
        Text(snapshot.name)
            .font(.system(size: size, weight: weight, design: .serif))
            .foregroundStyle(tileInk)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Overdue beats everything; an empty project reads as planning; a healthy
    /// project with tasks needs no badge at all.
    @ViewBuilder
    private var healthChip: some View {
        if snapshot.expiredCount > 0 {
            overdueChip(compact: false)
        } else if isEmptyProject {
            Text(statusText)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tileInk.opacity(0.75))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(.white.opacity(0.92), in: Capsule())
                .fixedSize()
                .layoutPriority(1)
        }
    }

    private func overdueChip(compact: Bool) -> some View {
        Text(compact ? "\(snapshot.expiredCount) 遗忘" : "\(snapshot.expiredCount) 项遗忘")
            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(Color.taskDDL)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(.white.opacity(0.96), in: Capsule())
            .fixedSize()
            .layoutPriority(1)
    }

    /// One capsule per task: completed (ink) → overdue (deep red) → open (faint).
    @ViewBuilder
    private func taskSegments(height: CGFloat) -> some View {
        let completed = snapshot.completedCount
        let overdue = snapshot.expiredCount
        let open = openCount
        if snapshot.totalCount <= Self.segmentLimit {
            HStack(spacing: 3) {
                ForEach(0..<completed, id: \.self) { _ in segment(accentColor) }
                ForEach(0..<overdue, id: \.self) { _ in segment(Color.taskDDL) }
                ForEach(0..<open, id: \.self) { _ in segment(accentColor.opacity(0.18)) }
            }
            .frame(height: height)
            .accessibilityHidden(true)
        } else {
            GeometryReader { proxy in
                let total = CGFloat(max(completed + overdue + open, 1))
                let width = max(proxy.size.width - 6, 0)
                HStack(spacing: 3) {
                    if completed > 0 { segment(accentColor).frame(width: width * CGFloat(completed) / total) }
                    if overdue > 0 { segment(Color.taskDDL).frame(width: width * CGFloat(overdue) / total) }
                    if open > 0 { segment(accentColor.opacity(0.18)) }
                }
            }
            .frame(height: height)
            .accessibilityHidden(true)
        }
    }

    private func segment(_ color: Color) -> some View {
        Capsule().fill(color).frame(maxWidth: .infinity)
    }

    private var completedRatioText: String {
        String(
            format: String(localized: "extensions.hub.projects.completed_ratio", defaultValue: "%1$lld / %2$lld 完成"),
            locale: Locale.current,
            Int64(snapshot.completedCount),
            Int64(snapshot.totalCount)
        )
    }

    /// "0 / 5 完成 · 停滞中" — every number carries its own label.
    private var ratioLine: some View {
        let stalled = isStalled
            ? " · " + String(localized: "project.tile.stalled", defaultValue: "停滞中")
            : ""
        return Text(completedRatioText + stalled)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(tileInk.opacity(0.78))
            .lineLimit(1)
    }

    private func completedRatioHero(fontSize: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 4) {
            Text("\(snapshot.completedCount)")
                .font(.system(size: fontSize, weight: .regular, design: .serif))
                .contentTransition(.numericText())
            Text("/ \(snapshot.totalCount)")
                .font(.system(size: fontSize * 0.42, weight: .semibold))
            Text(String(localized: "extensions.hub.projects.rhythm.done", defaultValue: "完成"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tileInk.opacity(0.75))
        }
        .foregroundStyle(tileInk)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(completedRatioText)
    }

    /// "下一步 · 标题 · 逾期 N 天" on one line; falls back to the ratio line.
    @ViewBuilder
    private var nextStepLine: some View {
        if let title = snapshot.nextTaskTitle,
           !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HStack(spacing: 0) {
                Text(String(localized: "extensions.hub.projects.next_step") + " · " + title)
                    .foregroundStyle(tileInk.opacity(0.8))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let suffix = nextTaskDateSuffix {
                    Text(" · " + suffix.text)
                        .fontWeight(suffix.isOverdue ? .bold : .medium)
                        .foregroundStyle(suffix.isOverdue ? Self.overdueInk : tileInk.opacity(0.8))
                        .fixedSize()
                }
            }
            .font(.system(size: 10, weight: .medium))
        } else {
            ratioLine
        }
    }

    private var nextTaskDateSuffix: (text: String, isOverdue: Bool)? {
        guard let date = snapshot.nextTaskDate else { return nil }
        let calendar = Calendar(identifier: .iso8601)
        let today = calendar.startOfDay(for: Date())
        let day = calendar.startOfDay(for: date)
        if day < today {
            let days = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            return (
                String(
                    format: String(localized: "project.tile.overdue_days", defaultValue: "逾期 %lld 天"),
                    locale: Locale.current,
                    Int64(days)
                ),
                true
            )
        }
        if calendar.isDate(day, inSameDayAs: today) {
            return (String(localized: "extensions.hub.projects.next.today", defaultValue: "今天"), false)
        }
        return (date.formatted(.dateTime.month().day()), false)
    }

    /// Mini tile: the single most useful number, always with its word.
    @ViewBuilder
    private var miniPrimaryValue: some View {
        if isEmptyProject {
            Text(String(localized: "project.tile.no_tasks", defaultValue: "无任务"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tileInk.opacity(0.75))
        } else {
            let value: (count: Int, label: String, isOverdue: Bool) = {
                if snapshot.expiredCount > 0 {
                    return (snapshot.expiredCount, String(localized: "project.tile.overdue.word", defaultValue: "逾期"), true)
                }
                if openCount > 0 {
                    return (openCount, String(localized: "project.tile.open.word", defaultValue: "待办"), false)
                }
                return (snapshot.completedCount, String(localized: "extensions.hub.projects.rhythm.done", defaultValue: "完成"), false)
            }()
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text("\(value.count)")
                    .font(.system(size: 20, weight: .regular, design: .serif))
                    .foregroundStyle(value.isOverdue ? Self.overdueInk : tileInk)
                Text(value.label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(value.isOverdue ? Self.overdueInk : tileInk.opacity(0.78))
            }
            .lineLimit(1)
        }
    }

    /// Empty projects invite the first step instead of a faint "nothing here".
    private func addFirstTaskPanel(showsHint: Bool, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: compact ? 9 : 11, weight: .bold))
                    .frame(width: compact ? 18 : 22, height: compact ? 18 : 22)
                    .overlay(
                        Circle().strokeBorder(tileInk.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
                    )
                Text(String(localized: "project.tile.add_first", defaultValue: "添加第一项任务"))
                    .font(.system(size: compact ? 11 : 13, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(tileInk.opacity(0.82))

            if showsHint {
                Text(String(localized: "project.tile.add_first.hint", defaultValue: "把它拆成今天能做的一小步"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(tileInk.opacity(0.72))
                    .lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var trendLegend: some View {
        HStack(spacing: 5) {
            trendLegendItem(filled: true, title: String(localized: "project.tile.legend.completed"))
            trendLegendItem(filled: false, title: String(localized: "project.tile.legend.planned"))
        }
        .fixedSize()
    }

    private func trendLegendItem(filled: Bool, title: String) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(filled ? tileInk.opacity(0.92) : .clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .stroke(tileInk.opacity(filled ? 0 : 0.5), lineWidth: 1)
                )
                .frame(width: 6, height: 6)

            Text(title)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(tileInk.opacity(0.70))
        }
    }

    private func trendChart(minHeight: CGFloat, maxHeight: CGFloat) -> some View {
        let points = snapshot.trend
        let last = points.count - 1
        // 今天及其左侧是"已发生"：实心柱=完成，叠在半空槽位上的实心淡柱=该日仍欠的待办。
        // 今天右侧是"计划"：空心槽位 + 半透明柱。
        let lastHistoryIndex = (trendFutureStartIndex.map { $0 - 1 }) ?? last
        let peak = max(points.map { $0.completed + $0.planned }.max() ?? 0, 1)

        return VStack(alignment: .leading, spacing: 3) {
            GeometryReader { proxy in
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                        let barHeight: (Int) -> CGFloat = { value in
                            proxy.size.height * CGFloat(value) / CGFloat(peak)
                        }

                        ZStack(alignment: .bottom) {
                            if index <= lastHistoryIndex {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(tileInk.opacity(0.10))
                            } else {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .stroke(tileInk.opacity(0.22), lineWidth: 1)
                            }

                            VStack(spacing: 0) {
                                if point.planned > 0 {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(tileInk.opacity(index <= lastHistoryIndex ? 0.40 : 0.28))
                                        .frame(height: max(2, barHeight(point.planned)))
                                }

                                if point.completed > 0 {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(tileInk.opacity(0.92))
                                        .frame(height: max(3, barHeight(point.completed)))
                                }
                            }
                        }
                    }
                }
            }
            .frame(minHeight: minHeight, maxHeight: maxHeight)

            Rectangle()
                .fill(tileInk.opacity(0.24))
                .frame(height: 1)

            HStack(spacing: 3) {
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    let showsLabel = index == last || (last - index) % 3 == 0
                    let isBoundary = index == lastHistoryIndex
                    let dayNum = WeekyiiTimeZone.calendar.component(.day, from: point.day)

                    Text(showsLabel ? "\(dayNum)" : " ")
                        .font(.system(size: 8.5, weight: isBoundary ? .bold : .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(tileInk.opacity(isBoundary ? 0.95 : 0.62))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func tileTaskList(limit: Int) -> some View {
        let rows = Array(snapshot.upcomingTasks.prefix(limit))
        // Overdue tasks are shown by the separate expired counter below, so
        // only open, on-time tasks count towards "more".
        let hiddenCount = max(openCount - rows.count, 0)

        return VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, entry in
                HStack(spacing: 5) {
                    Circle()
                        .fill(tileInk.opacity(entry.isOverdue ? 1 : 0.55))
                        .frame(width: 4, height: 4)

                    Text(entry.title)
                        .font(.system(size: 11, weight: entry.isOverdue ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(tileInk.opacity(0.94))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let date = entry.date {
                        Text(date, format: .dateTime.month().day())
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(tileInk.opacity(entry.isOverdue ? 0.95 : 0.70))
                    }
                }
            }

            if hiddenCount > 0 || snapshot.expiredCount > 0 {
                HStack(spacing: WeekSpacing.xs) {
                    if hiddenCount > 0 {
                        Text(String(format: String(localized: "project.card.more"), hiddenCount))
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(tileInk.opacity(0.62))
                    }

                    if snapshot.expiredCount > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 8, weight: .semibold))
                            Text("\(snapshot.expiredCount)")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(tileInk)
                    }
                }
            }
        }
    }

    private var scaleValue: CGFloat {
        if isDragging { return 1.05 }
        if isEditing { return 0.97 }
        return 1.0
    }
}

private struct TileColSpanLayoutKey: LayoutValueKey {
    nonisolated static let defaultValue = 1
}

private struct TileRowSpanLayoutKey: LayoutValueKey {
    nonisolated static let defaultValue = 1
}

private struct ProjectTileGridLayout: Layout {
    let columns: Int
    let columnSpacing: CGFloat
    let rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let arranged = arrange(width: width, subviews: subviews)
        return CGSize(width: width, height: arranged.totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arranged = arrange(width: bounds.width, subviews: subviews)
        for (index, frame) in arranged.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], totalHeight: CGFloat) {
        let safeColumns = max(columns, 1)
        let totalSpacing = columnSpacing * CGFloat(max(safeColumns - 1, 0))
        let cell = max((width - totalSpacing) / CGFloat(safeColumns), 1)

        var occupancy: [[Bool]] = []
        var frames: [CGRect] = Array(repeating: .zero, count: subviews.count)
        var maxUsedRow = 0

        func ensureRows(_ count: Int) {
            while occupancy.count < count {
                occupancy.append(Array(repeating: false, count: safeColumns))
            }
        }

        func canPlace(row: Int, col: Int, colSpan: Int, rowSpan: Int) -> Bool {
            guard col + colSpan <= safeColumns else { return false }
            ensureRows(row + rowSpan)
            for r in row..<(row + rowSpan) {
                for c in col..<(col + colSpan) where occupancy[r][c] {
                    return false
                }
            }
            return true
        }

        func occupy(row: Int, col: Int, colSpan: Int, rowSpan: Int) {
            for r in row..<(row + rowSpan) {
                for c in col..<(col + colSpan) {
                    occupancy[r][c] = true
                }
            }
        }

        for (index, subview) in subviews.enumerated() {
            let colSpan = max(1, min(safeColumns, subview[TileColSpanLayoutKey.self]))
            let rowSpan = max(1, subview[TileRowSpanLayoutKey.self])
            var row = 0
            var placed = false

            while !placed {
                ensureRows(row + rowSpan)
                for col in 0...(safeColumns - colSpan) {
                    if canPlace(row: row, col: col, colSpan: colSpan, rowSpan: rowSpan) {
                        occupy(row: row, col: col, colSpan: colSpan, rowSpan: rowSpan)
                        let x = CGFloat(col) * (cell + columnSpacing)
                        let y = CGFloat(row) * (cell + rowSpacing)
                        let width = CGFloat(colSpan) * cell + CGFloat(colSpan - 1) * columnSpacing
                        let height = CGFloat(rowSpan) * cell + CGFloat(rowSpan - 1) * rowSpacing
                        frames[index] = CGRect(x: x, y: y, width: width, height: height)
                        maxUsedRow = max(maxUsedRow, row + rowSpan)
                        placed = true
                        break
                    }
                }
                if !placed {
                    row += 1
                }
            }
        }

        let totalHeight = CGFloat(maxUsedRow) * cell + CGFloat(max(maxUsedRow - 1, 0)) * rowSpacing
        return (frames, totalHeight)
    }
}

private struct ProjectTileDropDelegate: DropDelegate {
    let targetProjectID: UUID
    @Binding var projects: [ProjectModel]
    @Binding var draggingProjectID: UUID?
    let didReorder: ([UUID]) -> Void

    func dropEntered(info: DropInfo) {
        guard
            let draggingProjectID,
            draggingProjectID != targetProjectID,
            let from = projects.firstIndex(where: { $0.id == draggingProjectID }),
            let to = projects.firstIndex(where: { $0.id == targetProjectID })
        else {
            return
        }

        projects.move(
            fromOffsets: IndexSet(integer: from),
            toOffset: to > from ? to + 1 : to
        )
    }

    func performDrop(info: DropInfo) -> Bool {
        guard draggingProjectID != nil else { return false }
        didReorder(projects.map(\.id))
        draggingProjectID = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

// MARK: - Mind Stamps Full View (Wrapped Existing)

private struct MindStampsFullView: View {
    @State var viewModel: MindStampViewModel
    @State private var showingEditor = false
    @State private var showingQuotaPaywall = false
    @AppStorage("mindStampBrowseMode") private var persistedBrowseModeRaw: String = MindStampBrowseMode.list.rawValue
    @State private var uiTestBrowseModeRaw: String = MindStampBrowseMode.list.rawValue
    @EnvironmentObject private var settings: UserSettings
    @Environment(\.colorScheme) private var colorScheme

    private var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-uiTesting")
    }

    private var browseModeRaw: String {
        get { isUITesting ? uiTestBrowseModeRaw : persistedBrowseModeRaw }
        nonmutating set {
            if isUITesting {
                uiTestBrowseModeRaw = newValue
            } else {
                persistedBrowseModeRaw = newValue
            }
        }
    }

    private var browseMode: MindStampBrowseMode {
        MindStampBrowseMode(rawValue: browseModeRaw) ?? .list
    }

    private var accentColor: Color {
        switch settings.selectedTheme {
        case .quenya: return Color.dynamic(lightHex: "#80602E", darkHex: "#DBB66D")
        case .astrolabe: return Color.dynamic(lightHex: "#1B3B6F", darkHex: "#E5B968")
        case .cat: return Color.dynamic(lightHex: "#D46A32", darkHex: "#F29A5E")
        case .brutal: return Color.dynamic(lightHex: "#111111", darkHex: "#FFD43B")
        case .neon: return Color.dynamic(lightHex: "#0091A8", darkHex: "#00F0FF")
        case .paper: return Color.dynamic(lightHex: "#B23A2E", darkHex: "#E0705F")
        case .celadon: return Color.dynamic(lightHex: "#24585C", darkHex: "#DFB36B")
        case .terminal: return Color.dynamic(lightHex: "#1B7F3B", darkHex: "#33FF66")
        default: return Color.accentPink
        }
    }

    init(viewModel: MindStampViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.stamps.isEmpty {
                ScrollView {
                    emptyState
                        .padding(.horizontal, WeekSpacing.base)
                        .padding(.top, WeekSpacing.sm)
                }
            } else if browseMode == .deck {
                VStack(spacing: WeekSpacing.sm) {
                    browseModeBar
                        .padding(.horizontal, WeekSpacing.base)
                        .padding(.top, WeekSpacing.xs)

                    Spacer(minLength: 0)

                    MindStampListView(viewModel: viewModel, browseMode: .deck)
                        .padding(.horizontal, WeekSpacing.base)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    VStack(spacing: WeekSpacing.md) {
                        browseModeBar
                        poeticHeaderCard
                        MindStampListView(viewModel: viewModel, browseMode: .list)
                    }
                    .padding(.horizontal, WeekSpacing.base)
                    .padding(.top, WeekSpacing.xs)
                    .padding(.bottom, WeekSpacing.xl)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        }
        .weekSceneBackground(.nebulaConstellations)
        .navigationTitle(String(localized: "extensions.tab.mindstamps"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    requestCreateMindStamp()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(accentColor)
                }
                .buttonStyle(ScaleButtonStyle())
                .accessibilityLabel(String(localized: "mindstamp.add"))
                .accessibilityIdentifier("mindstampsToolbarCreateButton")
            }
        }
        .sheet(isPresented: $showingEditor, onDismiss: {
            viewModel.refresh()
        }) {
            MindStampEditorSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showingQuotaPaywall) {
            NavigationStack {
                VIPServiceView(highlightedFeature: .unlimitedExtensions, showsCloseButton: true)
            }
        }
    }

    private func requestCreateMindStamp() {
        if VIPQuotaPolicy.canCreateMindStamp(
            mindStampCount: viewModel.stamps.count,
            hasVIP: settings.hasVIPAccess
        ) {
            showingEditor = true
        } else {
            showingQuotaPaywall = true
        }
    }

    private var browseModeBar: some View {
        let radius: CGFloat = settings.selectedTheme == .terminal ? 0 : (settings.selectedTheme == .brutal ? 4 : 99)
        return HStack(spacing: 4) {
            ForEach(MindStampBrowseMode.allCases) { mode in
                let isSelected = mode == browseMode
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        browseModeRaw = mode.rawValue
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 12, weight: .semibold))
                        Text(mode.title)
                            .font(.caption.weight(isSelected ? .semibold : .medium))
                    }
                    .foregroundStyle(isSelected ? Color.textPrimary : Color.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(Color.backgroundSecondary)
                                .overlay {
                                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                                        .strokeBorder(
                                            accentColor.opacity(settings.selectedTheme == .brutal ? 1 : 0.32),
                                            lineWidth: settings.selectedTheme == .brutal ? 1.5 : 0.75
                                        )
                                }
                                .weekSoftShadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06), radius: 4, y: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.55 : 0.70),
            in: RoundedRectangle(cornerRadius: radius, style: .continuous)
        )
    }

    private var poeticHeaderCard: some View {
        HStack(alignment: .top, spacing: WeekSpacing.sm) {
            VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                Text(String(localized: "mindstamp.visual.heading", defaultValue: "把此刻，轻轻留住。"))
                    .font(.titleSmall)
                    .foregroundStyle(Color.textPrimary)
                Text(String(localized: "mindstamp.visual.subtitle", defaultValue: "文字或图片，都可以留在这里"))
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: WeekSpacing.sm)
            HStack(spacing: 5) {
                Text("\(viewModel.stamps.count)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                Image(systemName: "bandage.fill")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(accentColor.opacity(colorScheme == .dark ? 0.20 : 0.14), in: Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, WeekSpacing.base)
        .padding(.vertical, WeekSpacing.md + 2)
        .extensionAccentSurface(accentColor)
    }

    private var emptyState: some View {
        WeekCard {
            VStack(spacing: WeekSpacing.xl) {
                Image(systemName: "bandage.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(Color.accentPink)

                VStack(spacing: WeekSpacing.sm) {
                    Text(String(localized: "mindstamp.empty.title"))
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)

                    Text(String(localized: "mindstamp.empty.subtitle"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Text("右上角点 + 新建呆胶布")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.textTertiary)
                    .padding(.horizontal, WeekSpacing.md)
                    .padding(.vertical, WeekSpacing.xs)
                    .background(Color.backgroundTertiary)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("mindstampEmptyCreateHint")
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
    }
}
