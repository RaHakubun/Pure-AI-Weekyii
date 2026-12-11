import SwiftUI
import SwiftData

private struct PendingMonthAddTarget: Identifiable {
    let id: String
    let day: DayModel
}

private struct PendingMonthEditTarget: Identifiable {
    let id: String
    let day: DayModel
    let task: TaskItem
}

struct PendingView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: UserSettings
    @Environment(\.themeSkin) private var skin
    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    @Namespace private var pendingZoomNamespace
    @State private var viewModel: PendingViewModel?
    @State private var selectedMonth = Date()
    @State private var selectedDate = Date()
    @State private var showingCreateSheet = false
    @State private var monthAddTarget: PendingMonthAddTarget?
    @State private var monthEditTarget: PendingMonthEditTarget?
    @State private var selectedTaskForDetail: TaskItem?
    @State private var errorMessage: String?
    @State private var monthSummaries: [String: PendingViewModel.MonthDaySummary] = [:]
    private let calendar = Calendar(identifier: .iso8601)

    /// Week list or month calendar. Stored in `UserSettings` (device-local), so
    /// the last chosen view is restored after the app restarts.
    private var displayMode: WeekBrowseMode {
        get { settings.pendingBrowseMode }
        nonmutating set { settings.pendingBrowseMode = newValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let viewModel {
                    let weeks = viewModel.weeks(in: selectedMonth)
                    VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                        pendingMonthHeaderCard(weekCount: weeks.count)

                        if displayMode == .weekList {
                            Group {
                                if weeks.isEmpty {
                                    emptyStateView
                                } else {
                                    weeksList(weeks: weeks)
                                }
                            }
                            .transition(WeekMotion.modeSwitchTransition(reduceMotion: reduceMotion))
                        } else {
                            monthOverview
                                .transition(WeekMotion.modeSwitchTransition(reduceMotion: reduceMotion))
                        }
                    }
                    .weekPadding(WeekSpacing.base)
                } else {
                    ProgressView()
                }
            }
            .weekSceneBackground(.navigationChart)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.backgroundPrimary, for: .navigationBar)
            .toolbarBackground(skin.hasSceneBackdrop ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    WeekLogo(size: .small, animated: false)
                }
                ToolbarItem(placement: .topBarLeading) {
                    switchModeButton
                }
                ToolbarItem(placement: .topBarTrailing) {
                    addWeekButton
                }
            }
            .sheet(isPresented: $showingCreateSheet, onDismiss: {
                viewModel?.refresh()
                refreshMonthSummaries()
            }) {
                if let viewModel {
                    CreateWeekSheet(
                        viewModel: viewModel,
                        initialDate: createSheetInitialDate,
                        initialMonth: selectedMonth,
                        initialMode: displayMode == .month ? .date : nil
                    )
                }
            }
            .sheet(item: $monthAddTarget, onDismiss: {
                refreshMonthSummaries()
            }) { target in
                TaskEditorSheet(
                    title: String(localized: "draft.add_title"),
                    initialType: settings.defaultTaskType,
                    initialTypeIdRaw: settings.defaultTaskTypeIdRaw,
                    onSave: { _, _, _, _, _ in },
                    onSaveWithTypeId: { title, description, type, typeIdRaw, steps, attachments in
                        guard let viewModel else { return }
                        do {
                            try viewModel.addDraftTask(
                                to: target.day,
                                title: title,
                                description: description,
                                type: type,
                                taskTypeIdRaw: typeIdRaw,
                                steps: steps,
                                attachments: attachments
                            )
                            monthAddTarget = nil
                            refreshMonthSummaries()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                )
            }
            .sheet(item: $monthEditTarget, onDismiss: {
                refreshMonthSummaries()
            }) { target in
                TaskEditorSheet(
                    title: String(localized: "draft.edit_title"),
                    initialTitle: target.task.title,
                    initialDescription: target.task.taskDescription,
                    initialType: target.task.taskType,
                    initialTypeIdRaw: target.task.taskTypeIdRaw,
                    initialSteps: target.task.steps,
                    initialAttachments: target.task.attachments,
                    onSave: { _, _, _, _, _ in },
                    onSaveWithTypeId: { title, description, type, typeIdRaw, steps, attachments in
                        guard let viewModel else { return }
                        do {
                            try viewModel.updateDraftTask(
                                target.task,
                                in: target.day,
                                title: title,
                                description: description,
                                type: type,
                                taskTypeIdRaw: typeIdRaw,
                                steps: steps,
                                attachments: attachments
                            )
                            monthEditTarget = nil
                            refreshMonthSummaries()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                )
            }
            .sheet(item: $selectedTaskForDetail) { task in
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
        .onAppear {
            if viewModel == nil {
                viewModel = PendingViewModel(modelContext: modelContext)
            }
            viewModel?.refresh()
            viewModel?.seedPendingWeekForUITestsIfNeeded()
            refreshMonthSummaries()
        }
        .refreshOnStateTransitions(using: appState) {
            viewModel?.refresh()
            refreshMonthSummaries()
        }
        .onChange(of: selectedMonth) { _, _ in
            // 在同一个无动画事务中完成 selectedDate 归位和 monthSummaries 刷新，
            // 避免两者分两帧更新导致 selectedDayDetailCard 在中间帧读到不一致数据而闪烁。
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                normalizeSelectedDateForMonth()
                refreshMonthSummaries()
            }
        }
        .onChange(of: viewModel?.errorMessage) { _, newValue in
            if let newValue {
                errorMessage = newValue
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

    private var createSheetInitialDate: Date {
        let today = calendar.startOfDay(for: Date())
        let selected = calendar.startOfDay(for: selectedDate)
        return selected >= today ? selected : today
    }

    private var isSelectedDatePast: Bool {
        calendar.startOfDay(for: selectedDate) < calendar.startOfDay(for: Date())
    }

    private func refreshMonthSummaries() {
        guard let viewModel else {
            monthSummaries = [:]
            return
        }
        monthSummaries = viewModel.monthDaySummaries(in: selectedMonth)
    }

    private func normalizeSelectedDateForMonth() {
        let selectedMonthKey = calendar.dateComponents([.year, .month], from: selectedMonth)
        let selectedDateKey = calendar.dateComponents([.year, .month], from: selectedDate)
        guard selectedMonthKey != selectedDateKey else { return }

        let monthStart = calendar.date(from: selectedMonthKey) ?? selectedMonth
        let today = calendar.startOfDay(for: Date())
        if calendar.isDate(monthStart, equalTo: today, toGranularity: .month) {
            selectedDate = today
        } else {
            selectedDate = monthStart
        }
    }

    private var switchModeButton: some View {
        Button {
            withAnimation(WeekMotion.snappy(reduceMotion: reduceMotion)) {
                displayMode = displayMode == .weekList ? .month : .weekList
            }
        } label: {
            HStack(spacing: WeekSpacing.xs) {
                Image(systemName: displayMode == .weekList ? "calendar" : "list.bullet.rectangle")
                    .contentTransition(.symbolEffect(.replace))
                Text(
                    displayMode == .weekList
                        ? String(localized: "pending.month.toggle_month")
                        : String(localized: "pending.month.toggle_week")
                )
            }
            .font(.subheadline.weight(.semibold))
        }
        .accessibilityLabel(
            displayMode == .weekList
                ? String(localized: "pending.switch.month")
                : String(localized: "pending.switch.week")
        )
        .accessibilityIdentifier("pendingSwitchToMonthButton")
    }

    private var addWeekButton: some View {
        Button {
            if displayMode == .weekList {
                showingCreateSheet = true
            } else {
                presentMonthTaskAddEditor()
            }
        } label: {
            Image(systemName: "plus")
        }
        .disabled(displayMode == .month && isSelectedDatePast)
        .opacity(displayMode == .month && isSelectedDatePast ? 0.45 : 1.0)
        .accessibilityLabel(
            displayMode == .weekList
                ? String(localized: "pending.add_week")
                : String(localized: "pending.month.add_selected_date")
        )
        .accessibilityIdentifier("pendingToolbarAddButton")
    }

    private func presentMonthTaskAddEditor() {
        guard let viewModel else { return }
        guard !isSelectedDatePast else {
            errorMessage = String(localized: "pending.month.past_date_unavailable")
            return
        }

        guard let day = viewModel.resolveEditableDayForMonthAdd(on: selectedDate) else {
            errorMessage = viewModel.errorMessage ?? String(localized: "error.operation_failed_retry")
            return
        }
        monthAddTarget = PendingMonthAddTarget(id: day.dayId, day: day)
    }

    private var monthOverview: some View {
        VStack(spacing: WeekSpacing.md) {
            monthCalendarSurface

            selectedDaySurface
        }
    }

    private var monthCalendarSurface: some View {
        pendingMonthSurface(tint: skin.glyphs == .celadon ? Color(hex: "#2A7771") : nil) {
            PendingMonthCalendarView(
                selectedDate: $selectedDate,
                selectedMonth: $selectedMonth,
                summaries: monthSummaries,
                showRegular: settings.pendingMonthShowRegular,
                showDDL: settings.pendingMonthShowDDL,
                showLeisure: settings.pendingMonthShowLeisure
            )
            // 月份变化时强制重建日历格视图树，消除 LazyVGrid cell 跨月复用时的 identity 错乱。
            .id(calendar.dateComponents([.year, .month], from: selectedMonth))
        }
        .overlay {
            if skin.isQuenya {
                QuenyaCornerFiligree(color: Color(hex: "#C49A58").opacity(0.42), inset: 7, armLength: 12)
            }
        }
    }

    private var selectedDaySurface: some View {
        let day = viewModel?.dayRecord(on: selectedDate)
        let celadonTint: Color? = {
            guard skin.glyphs == .celadon else { return nil }
            let hasDDL = (day?.tasks.contains { $0.taskType == .ddl } ?? false)
            if hasDDL { return Color(hex: "#B54A3E") }
            if let day, !day.tasks.isEmpty { return Color(hex: "#1E6B6E") }
            return Color(hex: "#B07C2E")
        }()

        return pendingMonthSurface(tint: celadonTint) {
            selectedDayDetailCard
        }
        .overlay {
            if skin.isQuenya {
                QuenyaCornerFiligree(color: Color(hex: "#C49A58").opacity(0.32), inset: 7, armLength: 10)
            }
        }
    }

    /// 与「过去」月视图保持相同的独立卡片排版，仅承载「未来」自己的内容和交互。
    private func pendingMonthSurface<Content: View>(
        tint: Color? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(WeekSpacing.base)
            .weekPageSurface(tint: tint)
    }

    private var selectedDayDetailCard: some View {
        let day = viewModel?.dayRecord(on: selectedDate)
        let tasks = day.flatMap { viewModel?.tasksForDisplay(in: $0) } ?? []

        return PendingSelectedDaySection(
            selectedDate: selectedDate,
            day: day,
            tasks: tasks,
            isSelectedDatePast: isSelectedDatePast,
            onTaskTap: { task in
                guard let day, let viewModel else {
                    selectedTaskForDetail = task
                    return
                }
                if viewModel.canEdit(day), task.zone == .draft {
                    monthEditTarget = PendingMonthEditTarget(
                        id: task.id.uuidString,
                        day: day,
                        task: task
                    )
                } else {
                    selectedTaskForDetail = task
                }
            }
        )
    }
    
    // MARK: - Empty State
    
    private var emptyStateView: some View {
        WeekCard {
            VStack(spacing: WeekSpacing.xl) {
                CatCoveredSymbol(systemName: "calendar.badge.plus", pointSize: 60)
                    .font(.system(size: 60))
                    .foregroundStyle(Color.weekyiiGradient)
                
                VStack(spacing: WeekSpacing.sm) {
                    Text(String(localized: "pending.empty.title"))
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)
                    
                    Text(String(localized: "pending.empty.subtitle"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
    }
    
    @ViewBuilder
    private func pendingMonthHeaderCard(weekCount: Int) -> some View {
        let isQuenya = skin.isQuenya
        let isCeladon = skin.glyphs == .celadon
        let hasDarkPlaque = isQuenya || isCeladon
        let gold = Color(hex: isCeladon ? "#E8C37B" : "#E9CA8D")
        let ivory = Color(hex: isCeladon ? "#F0F7F5" : "#F8EEDB")
        let muted = Color(hex: isCeladon ? "#B2D2CD" : "#C5D4C8")

        let headerContent = VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            MonthPickerView(
                month: $selectedMonth,
                restriction: .futureOnly,
                presentation: .integrated,
                titleColor: hasDarkPlaque ? gold : nil,
                controlColor: hasDarkPlaque ? gold : nil,
                showsButtonBackground: !hasDarkPlaque
            )

            HStack(spacing: WeekSpacing.sm) {
                Text(String(localized: "pending.total_weeks"))
                    .font(.caption)
                    .foregroundStyle(hasDarkPlaque ? muted : Color.textSecondary)

                Text("\(weekCount)")
                    .font(.titleSmall.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(hasDarkPlaque ? ivory : Color.accentOrange)

                Spacer(minLength: 0)

                if isCeladon {
                    CeladonGlyphView(glyph: .yuhuchunVase)
                        .frame(width: 22, height: 22)
                        .foregroundStyle(gold.opacity(0.75))
                }
            }
        }

        if isQuenya {
            headerContent
                .padding(WeekSpacing.base)
                .quenyaRealmSurface(.lothlorien, cornerRadius: skin.card?.cornerRadius ?? 16)
        } else if isCeladon {
            headerContent
                .padding(WeekSpacing.base)
                .celadonKilnPlaque(.imperialTeal, cornerRadius: skin.card?.cornerRadius ?? 16)
        } else {
            WeekCard(accentColor: .accentOrange) {
                headerContent
            }
        }
    }

    // MARK: - Weeks List
    
    private func weeksList(weeks: [WeekModel]) -> some View {
        // .id 确保月份切换时整个列表整体替换而非逐个 diff，消除跨月卡片的残留动画。
        VStack(spacing: WeekSpacing.md) {
            // 周卡片列表
            ForEach(weeks) { week in
                PendingWeekCard(
                    week: week,
                    outlook: viewModel?.weekOutlook(for: week) ?? PendingViewModel.buildWeekOutlook(for: week),
                    zoomNamespace: pendingZoomNamespace
                )
            }
        }
        // 月份切换时整体重建，避免跨月卡片复用时的 identity 错乱与残留动画。
        .id(calendar.dateComponents([.year, .month], from: selectedMonth))
    }
}

private struct PendingSelectedDaySection: View {
    let selectedDate: Date
    let day: DayModel?
    let tasks: [TaskItem]
    let isSelectedDatePast: Bool
    let onTaskTap: (TaskItem) -> Void
    @Environment(\.taskTypePresentationCatalog) private var taskTypeCatalog
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    private var chipCornerRadius: CGFloat {
        (skin.card?.cornerRadius ?? 12) <= 6 ? WeekRadius.small : 999
    }

    private var chipShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: chipCornerRadius, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            header
            if !tasks.isEmpty {
                selectedDaySummary
            }
            taskContent
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pendingSelectedDaySection")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: WeekSpacing.md) {
            VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                ThemedSectionTitle(
                    title: String(
                        format: String(localized: "pending.month.schedule"),
                        locale: Locale.current,
                        selectedDate.formatted(Date.FormatStyle().weekday(.abbreviated))
                    )
                )

                HStack(spacing: WeekSpacing.xs) {
                    Text(selectedDate, format: Date.FormatStyle().month().day())

                    if let day, day.status != .empty {
                        Text("·")
                        Text(day.status.displayName)
                            .foregroundStyle(day.status.color)
                    }
                }
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
            }

            Spacer(minLength: WeekSpacing.sm)

            if !tasks.isEmpty {
                let isQuenya = skin.isQuenya
                let badgeFill = Color(hex: colorScheme == .dark ? "#3E7555" : "#2E5940")
                Text(
                    String(
                        format: String(localized: "pending.month.task_count"),
                        locale: Locale.current,
                        Int64(tasks.count)
                    )
                )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isQuenya ? QuenyaWaxSealBadgeColors.ivoryInk : Color.weekyiiPrimary)
                    .monospacedDigit()
                    .padding(.horizontal, WeekSpacing.sm)
                    .padding(.vertical, WeekSpacing.xs)
                    .background(isQuenya ? badgeFill : Color.weekyiiPrimary.opacity(0.10), in: chipShape)
                    .overlay {
                        if isQuenya {
                            chipShape.stroke(Color(hex: "#E9CA8D").opacity(0.45), lineWidth: 0.75)
                        }
                    }
                    .accessibilityIdentifier("pendingSelectedDayTaskCount")
            }

        }
    }

    private var selectedDaySummary: some View {
        ScrollView(.horizontal) {
            HStack(spacing: WeekSpacing.sm) {
                ForEach(typeSummaries) { summary in
                    summaryChip(
                        title: summary.name,
                        value: "\(summary.count)",
                        icon: summary.iconName,
                        color: summary.color
                    )
                }

                let stepCount = tasks.reduce(0) { $0 + $1.steps.count }
                if stepCount > 0 {
                    summaryChip(
                        title: String(localized: "pending.month.steps"),
                        value: "\(stepCount)",
                        icon: "checklist",
                        color: .weekyiiPrimary
                    )
                }

                let projectCount = Set(tasks.compactMap { $0.project?.id }).count
                if projectCount > 0 {
                    summaryChip(
                        title: String(localized: "pending.month.projects"),
                        value: "\(projectCount)",
                        icon: "folder.fill",
                        color: .accentOrange
                    )
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pendingSelectedDayTypeSummary")
    }

    private var typeSummaries: [PendingDayTypeSummary] {
        var result: [PendingDayTypeSummary] = []
        var indicesByID: [String: Int] = [:]

        for task in tasks {
            let id = task.taskTypeIdRaw.isEmpty ? task.taskType.rawValue : task.taskTypeIdRaw
            if let index = indicesByID[id] {
                result[index].count += 1
                continue
            }

            let presentation = taskTypeCatalog.resolve(idRaw: id, fallback: task.taskType)
            indicesByID[id] = result.count
            result.append(
                PendingDayTypeSummary(
                    id: id,
                    name: presentation.name,
                    iconName: presentation.iconName,
                    color: presentation.color,
                    count: 1
                )
            )
        }

        return result
    }

    private func summaryChip(title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: WeekSpacing.xs) {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))

            Text(value)
                .font(.caption.weight(.bold))
                .monospacedDigit()

            Text(title)
                .font(.caption)
        }
        .foregroundStyle(color)
        .padding(.horizontal, WeekSpacing.md)
        .padding(.vertical, WeekSpacing.sm)
        .background(color.opacity(0.10), in: chipShape)
        .overlay {
            chipShape
                .stroke(color.opacity(0.16), lineWidth: 0.75)
        }
    }

    @ViewBuilder
    private var taskContent: some View {
        if isSelectedDatePast {
            Text(String(localized: "pending.month.past_read_only"))
                .font(.caption)
                .foregroundStyle(Color.textSecondary)
        }

        if day == nil {
            emptyState(String(localized: "pending.month.empty_day"))
        } else if tasks.isEmpty {
            emptyState(String(localized: "pending.month.empty_day"))
        } else {
            VStack(spacing: 0) {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                    Button {
                        onTaskTap(task)
                    } label: {
                        PendingDayTaskRow(
                            task: task,
                            index: index,
                            accessibilityIdentifier: "pendingMonthTask_\(index)"
                        )
                    }
                    .buttonStyle(.plain)

                    if index < tasks.count - 1 {
                        Divider()
                            .overlay(Color.backgroundTertiary.opacity(0.75))
                            .padding(.leading, 48)
                    }
                }
            }
        }
    }

    private func emptyState(_ message: String) -> some View {
        HStack(alignment: .top, spacing: WeekSpacing.sm) {
            CatCoveredSymbol(systemName: "calendar", pointSize: 17)
                .font(.body.weight(.medium))
                .foregroundStyle(Color.textTertiary)

            VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                Text(message)
                    .font(.bodyMedium.weight(.medium))
                    .foregroundStyle(Color.textSecondary)

                if !isSelectedDatePast {
                    Text(String(localized: "pending.month.empty_hint"))
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                }
            }

            Spacer()
        }
        .padding(.vertical, WeekSpacing.base)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.backgroundTertiary.opacity(0.55))
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pendingMonthEmptyState")
    }
}

private struct PendingDayTypeSummary: Identifiable {
    let id: String
    let name: String
    let iconName: String
    let color: Color
    var count: Int
}

private struct PendingDayTaskRow: View {
    let task: TaskItem
    let index: Int
    let accessibilityIdentifier: String
    @Environment(\.taskTypePresentationCatalog) private var taskTypeCatalog

    private var taskType: TaskTypePresentation {
        taskTypeCatalog.resolve(idRaw: task.taskTypeIdRaw, fallback: task.taskType)
    }

    var body: some View {
        HStack(alignment: .top, spacing: WeekSpacing.md) {
            Text(index + 1, format: .number.precision(.integerLength(2)))
                .font(.caption.weight(.bold))
                .foregroundStyle(taskType.color)
                .monospacedDigit()
                .frame(width: 30, alignment: .leading)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                Text(task.title)
                    .font(.bodyLarge.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(2)

                HStack(spacing: WeekSpacing.sm) {
                    Label(taskType.name, systemImage: taskType.iconName)
                        .foregroundStyle(taskType.color)

                    if !task.steps.isEmpty {
                        Label(
                            String(
                                format: String(localized: "pending.month.steps_count"),
                                locale: Locale.current,
                                Int64(task.steps.count)
                            ),
                            systemImage: "checklist"
                        )
                            .foregroundStyle(Color.textSecondary)
                    }

                    if let project = task.project {
                        Label(project.name, systemImage: "folder")
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(1)
                    }
                }
                .font(.caption2.weight(.medium))
            }

            Spacer(minLength: WeekSpacing.xs)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.textTertiary.opacity(0.75))
                .padding(.top, 5)
        }
        .padding(.vertical, WeekSpacing.md)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct PendingMonthCalendarView: View {
    @Binding var selectedDate: Date
    @Binding var selectedMonth: Date
    let summaries: [String: PendingViewModel.MonthDaySummary]
    let showRegular: Bool
    let showDDL: Bool
    let showLeisure: Bool
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    private let calendar = Calendar(identifier: .iso8601)

    private struct CalendarWeekRow: Identifiable {
        let id: String
        let days: [PendingCalendarDay]
    }

    private let weekdaySymbols: [String] = {
        var cal = Calendar(identifier: .iso8601)
        cal.locale = Locale.current
        return cal.shortWeekdaySymbols
    }()

    private var monthStart: Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: selectedMonth)) ?? selectedMonth
    }

    private var monthEnd: Date {
        calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
    }

    private var calendarDays: [PendingCalendarDay] {
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leadingOffset = firstWeekday - 1

        var days: [PendingCalendarDay] = []
        if leadingOffset > 0 {
            for i in (1...leadingOffset).reversed() {
                guard let date = calendar.date(byAdding: .day, value: -i, to: monthStart) else { continue }
                days.append(PendingCalendarDay(date: date, isCurrentMonth: false))
            }
        }

        var cursor = monthStart
        while cursor < monthEnd {
            days.append(PendingCalendarDay(date: cursor, isCurrentMonth: true))
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? monthEnd
        }

        let remainder = days.count % 7
        if remainder > 0 {
            let trailing = 7 - remainder
            for i in 0..<trailing {
                guard let date = calendar.date(byAdding: .day, value: i, to: monthEnd) else { continue }
                days.append(PendingCalendarDay(date: date, isCurrentMonth: false))
            }
        }

        return days
    }

    private var calendarWeeks: [CalendarWeekRow] {
        let days = calendarDays
        return stride(from: 0, to: days.count, by: 7).map { start in
            let slice = Array(days[start..<min(start + 7, days.count)])
            return CalendarWeekRow(id: slice.first?.id ?? "\(start)", days: slice)
        }
    }

    var body: some View {
        // 与「过去」月历保持同一垂直节奏：星期标题、日期格标记行、底部图例。
        // 未来页仍以任务类型表达当天计划，不复用过去页的完成／过期语义。
        VStack(spacing: WeekSpacing.sm) {
            weekdayHeader
            VStack(spacing: 0) {
                ForEach(calendarWeeks) { week in
                    HStack(spacing: 0) {
                        ForEach(week.days) { day in
                            dayCell(day)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            typeLegend
                .padding(.top, WeekSpacing.xs)
        }
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(weekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption)
                    .foregroundColor(.textTertiary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ day: PendingCalendarDay) -> some View {
        let dayId = day.date.dayId
        let summary = summaries[dayId]
        let today = calendar.startOfDay(for: Date())
        let isPastDate = calendar.startOfDay(for: day.date) < today
        let isSelected = calendar.isDate(day.date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(day.date)
        let dayNumber = calendar.component(.day, from: day.date)
        let regularCount = summary?.regularCount ?? 0
        let ddlCount = summary?.ddlCount ?? 0
        let leisureCount = summary?.leisureCount ?? 0
        let showsRegularMarker = showRegular && regularCount > 0
        let showsDDLMarker = showDDL && ddlCount > 0
        let showsLeisureMarker = showLeisure && leisureCount > 0
        let hasVisibleMarker = showsRegularMarker || showsDDLMarker || showsLeisureMarker

        Button {
            guard day.isCurrentMonth, !isPastDate else { return }
            withAnimation(.snappy(duration: 0.22)) {
                selectedDate = day.date
            }
        } label: {
            // 保留未来任务类型的色彩编码，但把标记独立到日期数字下方，
            // 让日期网格的高度和「过去」页一致。
            let isAvailable = day.isCurrentMonth && !isPastDate
            VStack(spacing: 3) {
                ZStack {
                    if skin.isQuenya {
                        if isSelected && isAvailable {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(hex: colorScheme == .dark ? "#3D7356" : "#34624A"),
                                            Color(hex: colorScheme == .dark ? "#224633" : "#1D3D2B")
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 36, height: 36)
                                .overlay {
                                    Circle()
                                        .strokeBorder(Color(hex: "#E9CA8D").opacity(0.55), lineWidth: 1)
                                        .padding(2.5)
                                }
                                .shadow(color: Color(hex: "#152B1E").opacity(0.32), radius: 3, y: 1.5)
                        } else if isToday && isAvailable {
                            if hasVisibleMarker {
                                Circle()
                                    .fill(
                                        quenyaDayMarkerTint(
                                            showsDDLMarker: showsDDLMarker,
                                            showsLeisureMarker: showsLeisureMarker
                                        )
                                    )
                                    .frame(width: 36, height: 36)
                            }
                            Circle()
                                .stroke(Color(hex: "#C49A58"), lineWidth: 1.5)
                                .frame(width: 36, height: 36)
                        } else if isAvailable && hasVisibleMarker {
                            Circle()
                                .fill(
                                    quenyaDayMarkerTint(
                                        showsDDLMarker: showsDDLMarker,
                                        showsLeisureMarker: showsLeisureMarker
                                    )
                                )
                                .frame(width: 36, height: 36)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                            .fill(
                                dayCellBackground(
                                    isSelected: isSelected,
                                    isAvailable: isAvailable,
                                    hasVisibleMarker: hasVisibleMarker,
                                    showsDDLMarker: showsDDLMarker,
                                    showsLeisureMarker: showsLeisureMarker
                                )
                            )

                        if isSelected && isAvailable {
                            RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                                .stroke(Color.white.opacity(0.24), lineWidth: 1)
                        } else if isToday && isAvailable {
                            RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                                .stroke(Color.weekyiiPrimary, lineWidth: 1.5)
                        }
                    }

                    Text("\(dayNumber)")
                        .font(.bodyMedium.weight(isSelected || isToday ? .bold : .medium))
                        .foregroundStyle(
                            dayNumberColor(
                                day: day,
                                isSelected: isSelected,
                                isToday: isToday,
                                isPastDate: isPastDate
                            )
                        )
                }
                .frame(width: 38, height: 40)

                HStack(spacing: 3) {
                    if isAvailable && showsRegularMarker {
                        if skin.isQuenya {
                            LotrGlyphView(glyph: .sting)
                                .frame(width: 9, height: 9)
                                .foregroundStyle(quenyaRegularMarkerColor)
                        } else {
                            Circle()
                                .fill(Color.accentGreen)
                                .frame(width: 5, height: 5)
                        }
                    }
                    if isAvailable && showsDDLMarker {
                        if skin.isQuenya {
                            LotrGlyphView(glyph: .mountDoom)
                                .frame(width: 9, height: 9)
                                .foregroundStyle(quenyaDDLMarkerColor)
                        } else {
                            Image(systemName: TaskType.ddl.monthMarkerIconName)
                                .font(.system(size: 7, weight: .bold))
                                .foregroundStyle(Color.taskDDL)
                        }
                    }
                    if isAvailable && showsLeisureMarker {
                        if skin.isQuenya {
                            LotrGlyphView(glyph: .pipe)
                                .frame(width: 9, height: 9)
                                .foregroundStyle(quenyaLeisureMarkerColor)
                        } else {
                            Image(systemName: TaskType.leisure.monthMarkerIconName)
                                .font(.system(size: 7, weight: .bold))
                                .foregroundStyle(Color.taskLeisure)
                        }
                    }
                }
                .frame(height: skin.isQuenya ? 12 : 10)
                .opacity(hasVisibleMarker ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
            .weekSoftShadow(
                color: (!skin.isQuenya && isSelected) ? Color.weekyiiPrimary.opacity(0.18) : Color.clear,
                radius: 6,
                y: 3
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pendingMonthDay_\(dayId)")
        .disabled(!day.isCurrentMonth || isPastDate)
        .accessibilityLabel(
            calendarDayAccessibilityLabel(
                dayNumber: dayNumber,
                regularCount: regularCount,
                ddlCount: ddlCount,
                leisureCount: leisureCount
            )
        )
    }

    private var quenyaRegularMarkerColor: Color {
        Color(hex: colorScheme == .dark ? "#7EC494" : "#3E6B4E")
    }

    private var quenyaDDLMarkerColor: Color {
        Color(hex: colorScheme == .dark ? "#E06D61" : "#A83226")
    }

    private var quenyaLeisureMarkerColor: Color {
        Color(hex: colorScheme == .dark ? "#D6AE66" : "#9A7432")
    }

    private func quenyaDayMarkerTint(showsDDLMarker: Bool, showsLeisureMarker: Bool) -> Color {
        let base: Color
        if showsDDLMarker {
            base = Color(hex: "#8F2D24")
            return base.opacity(colorScheme == .dark ? 0.24 : 0.12)
        } else if showsLeisureMarker {
            base = Color(hex: "#C49A58")
            return base.opacity(colorScheme == .dark ? 0.24 : 0.14)
        } else {
            base = Color(hex: "#2E5940")
            return base.opacity(colorScheme == .dark ? 0.24 : 0.12)
        }
    }

    private var typeLegend: some View {
        HStack(spacing: WeekSpacing.lg) {
            if showRegular {
                legendItem(
                    color: skin.isQuenya ? quenyaRegularMarkerColor : .accentGreen,
                    icon: nil,
                    lotrGlyph: skin.isQuenya ? .sting : nil,
                    text: String(localized: "pending.month.legend.regular")
                )
            }
            if showDDL {
                legendItem(
                    color: skin.isQuenya ? quenyaDDLMarkerColor : .taskDDL,
                    icon: TaskType.ddl.monthMarkerIconName,
                    lotrGlyph: skin.isQuenya ? .mountDoom : nil,
                    text: "DDL"
                )
            }
            if showLeisure {
                legendItem(
                    color: skin.isQuenya ? quenyaLeisureMarkerColor : .taskLeisure,
                    icon: TaskType.leisure.monthMarkerIconName,
                    lotrGlyph: skin.isQuenya ? .pipe : nil,
                    text: String(localized: "pending.month.legend.leisure")
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("pendingMonthTypeLegend")
    }

    private func legendItem(color: Color, icon: String?, lotrGlyph: LotrGlyph?, text: String) -> some View {
        HStack(spacing: 4) {
            if let lotrGlyph {
                LotrGlyphView(glyph: lotrGlyph)
                    .frame(width: 11, height: 11)
                    .foregroundStyle(color)
            } else if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(color)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
            }
            Text(text)
                .font(.caption)
                .foregroundStyle(Color.textSecondary)
        }
    }

    private func dayCellBackground(
        isSelected: Bool,
        isAvailable: Bool,
        hasVisibleMarker: Bool,
        showsDDLMarker: Bool,
        showsLeisureMarker: Bool
    ) -> Color {
        guard isAvailable else { return .clear }
        if isSelected { return .weekyiiPrimary }
        guard hasVisibleMarker else { return .clear }
        if showsDDLMarker { return .taskDDLBg.opacity(0.78) }
        if showsLeisureMarker { return .taskLeisureBg.opacity(0.78) }
        return .taskRegularBg.opacity(0.78)
    }

    private func calendarDayAccessibilityLabel(
        dayNumber: Int,
        regularCount: Int,
        ddlCount: Int,
        leisureCount: Int
    ) -> String {
        var parts = ["\(dayNumber)"]
        if regularCount > 0 {
            parts.append(
                String(
                    format: String(localized: "pending.month.a11y.regular"),
                    locale: Locale.current,
                    Int64(regularCount)
                )
            )
        }
        if ddlCount > 0 {
            parts.append(
                String(
                    format: String(localized: "pending.month.a11y.ddl"),
                    locale: Locale.current,
                    Int64(ddlCount)
                )
            )
        }
        if leisureCount > 0 {
            parts.append(
                String(
                    format: String(localized: "pending.month.a11y.leisure"),
                    locale: Locale.current,
                    Int64(leisureCount)
                )
            )
        }
        return ListFormatter.localizedString(byJoining: parts)
    }

    private func dayNumberColor(day: PendingCalendarDay, isSelected: Bool, isToday: Bool, isPastDate: Bool) -> Color {
        if !day.isCurrentMonth {
            return .textTertiary.opacity(0.52)
        }
        if isPastDate {
            return .textTertiary.opacity(0.68)
        }
        if isSelected {
            return skin.isQuenya ? QuenyaWaxSealBadgeColors.ivoryInk : .weekyiiOnPrimary
        }
        if isToday {
            return skin.isQuenya ? Color(hex: colorScheme == .dark ? "#E9CA8D" : "#8A6228") : .weekyiiPrimary
        }
        return .textPrimary
    }
}

private struct PendingCalendarDay: Identifiable {
    let date: Date
    let isCurrentMonth: Bool

    var id: String { date.dayId + (isCurrentMonth ? "_current" : "_adjacent") }
}
