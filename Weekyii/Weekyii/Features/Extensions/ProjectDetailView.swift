import SwiftUI

struct ProjectDetailView: View {
    let project: ProjectModel
    let viewModel: ExtensionsViewModel

    @State private var showingAddTaskSheet = false
    @State private var showingEditProjectSheet = false
    @State private var showingDeleteAlert = false
    @State private var showingCompleteConfirm = false
    @State private var deletingTask: TaskItem?
    @State private var editingTask: TaskItem?
    @State private var selectedStageWeekStart: Date?
    @State private var expandedTaskIDs: Set<UUID> = []
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.themeSkin) private var skin

    /// 详情页为浅色底，项目色全部走前景/描边用途，亮色系压暗后才可读。
    private var projectColor: Color { Color.weekyiiEmphasis(hex: project.color) }
    private var snapshot: ProjectDetailSnapshot { viewModel.projectDetailSnapshot(for: project) }
    private var isProjectWritable: Bool { project.status == .planning || project.status == .active }

    /// Completed or archived: the project is a record now, not a work surface.
    private var isProjectClosed: Bool { project.status == .completed || project.status == .archived }

    /// Closing with unfinished work is allowed, but only after saying how much
    /// is left. A fully completed project still closes in one tap.
    private func requestComplete() {
        if snapshot.remainingCount > 0 {
            showingCompleteConfirm = true
        } else {
            viewModel.updateStatus(project, to: .completed)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                heroHeaderCard
                lifecycleSection
                ledgerSection
            }
            .weekPadding(WeekSpacing.base)
        }
        .weekSceneBackground(.nebulaConstellations)
        .navigationTitle(snapshot.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showingAddTaskSheet, onDismiss: { viewModel.refresh() }) {
            AddProjectTaskSheet(project: project, viewModel: viewModel)
        }
        .sheet(isPresented: $showingEditProjectSheet, onDismiss: { viewModel.refresh() }) {
            CreateProjectSheet(viewModel: viewModel, projectToEdit: project)
        }
        .sheet(item: $editingTask, onDismiss: { viewModel.refresh() }) { task in
            TaskEditorSheet(
                title: String(localized: "draft.edit_title"),
                initialTitle: task.title,
                initialDescription: task.taskDescription,
                initialType: task.taskType,
                initialTypeIdRaw: task.taskTypeIdRaw,
                initialSteps: task.steps,
                initialAttachments: task.attachments
            ) { _, _, _, _, _ in
            } onSaveWithTypeId: { title, description, type, typeIdRaw, steps, attachments in
                viewModel.updateProjectTask(
                    task,
                    title: title,
                    description: description,
                    type: type,
                    taskTypeIdRaw: typeIdRaw,
                    steps: steps,
                    attachments: attachments
                )
                editingTask = nil
            }
        }
        .confirmationDialog(
            String(localized: "project.delete.confirm"),
            isPresented: $showingDeleteAlert,
            titleVisibility: .visible
        ) {
            Button(String(localized: "project.delete.choice.only_project"), role: .destructive) {
                viewModel.deleteProject(project, includeTasks: false)
                dismiss()
            }
            Button(String(localized: "project.delete.choice.with_tasks"), role: .destructive) {
                viewModel.deleteProject(project, includeTasks: true)
                dismiss()
            }
            Button(String(localized: "action.cancel"), role: .cancel) { }
        } message: {
            Text(String(localized: "project.delete.choice.message"))
        }
        .confirmationDialog(
            String(localized: "project.complete.confirm.title", defaultValue: "结项后项目转为只读"),
            isPresented: $showingCompleteConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "project.complete.confirm.action", defaultValue: "结项")) {
                viewModel.updateStatus(project, to: .completed)
            }
            Button(String(localized: "action.cancel"), role: .cancel) { }
        } message: {
            Text(String(
                format: String(
                    localized: "project.complete.confirm.message",
                    defaultValue: "还有 %lld 项任务未完成。它们会保留在项目里，随时可以回来查看。"
                ),
                Int64(snapshot.remainingCount)
            ))
        }
        .confirmationDialog(
            String(localized: "project.task.delete.confirm"),
            isPresented: Binding(
                get: { deletingTask != nil },
                set: { if !$0 { deletingTask = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(String(localized: "project.task.delete.action"), role: .destructive) {
                if let task = deletingTask {
                    viewModel.deleteProjectTask(task)
                }
                deletingTask = nil
            }
            Button(String(localized: "action.cancel"), role: .cancel) {
                deletingTask = nil
            }
        } message: {
            Text(String(localized: "project.task.delete.message"))
        }
        .onChange(of: viewModel.errorMessage) { _, newValue in
            if let newValue { errorMessage = newValue }
        }
        .alert(String(localized: "alert.title"), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(String(localized: "action.ok"), role: .cancel) { }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if isProjectWritable {
                Button {
                    showingAddTaskSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(projectColor)
                }
            }

            Menu {
                if isProjectWritable {
                    Button("编辑项目信息", systemImage: "pencil") {
                        showingEditProjectSheet = true
                    }
                }
                if project.status == .active {
                    Button(String(localized: "project.action.complete")) {
                        requestComplete()
                    }
                }
                if project.status == .completed {
                    Button(String(localized: "project.action.archive")) {
                        viewModel.updateStatus(project, to: .archived)
                    }
                    Button("重新打开项目") {
                        viewModel.updateStatus(project, to: .active)
                    }
                }
                if project.status == .archived {
                    Button("恢复到已完成") {
                        viewModel.updateStatus(project, to: .completed)
                    }
                }
                Divider()
                Button(String(localized: "project.action.delete"), role: .destructive) {
                    showingDeleteAlert = true
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(Color.textPrimary)
            }
        }
    }

    private var timeElapsedFraction: Double {
        let cal = WeekyiiTimeZone.calendar
        let start = cal.startOfDay(for: snapshot.startDate)
        let end = cal.startOfDay(for: snapshot.endDate)
        let today = cal.startOfDay(for: Date())
        let totalDays = max(Double(cal.dateComponents([.day], from: start, to: end).day ?? 0) + 1, 1)
        let elapsedDays = Double(cal.dateComponents([.day], from: start, to: today).day ?? 0) + 1
        return min(max(elapsedDays / totalDays, 0), 1)
    }

    private var completionFraction: Double {
        guard snapshot.totalCount > 0 else { return 0 }
        return min(max(Double(snapshot.completedCount) / Double(snapshot.totalCount), 0), 1)
    }

    private var heroHeaderCard: some View {
        let pct = Int(round(completionFraction * 100))
        let timePct = Int(round(timeElapsedFraction * 100))
        let cal = WeekyiiTimeZone.calendar
        let today = cal.startOfDay(for: Date())
        let daysLeft = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: snapshot.endDate)).day ?? 0
        let statusCorner: CGFloat = (skin.card?.cornerRadius ?? 12) <= 6 ? WeekRadius.small : 999
        let statusShape = RoundedRectangle(cornerRadius: statusCorner, style: .continuous)

        return WeekCard(useGradient: true, accentColor: projectColor, shadow: .medium) {
            VStack(alignment: .leading, spacing: 14) {
                // Identity + Objective Status (theme-reactive)
                HStack(alignment: .top, spacing: WeekSpacing.md) {
                    Image(systemName: snapshot.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.weekyiiOnFeature)
                        .frame(width: 44, height: 44)
                        .background(Color.weekyiiOnFeature.opacity(0.2))
                        .clipShape(.rect(cornerRadius: WeekRadius.medium))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(snapshot.name)
                            .font(.titleMedium)
                            .foregroundStyle(Color.weekyiiOnFeature)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            Text(dateRangeText)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.weekyiiOnFeatureSecondary)
                            if !isProjectClosed {
                                Text("·")
                                    .foregroundStyle(Color.weekyiiOnFeatureSecondary.opacity(0.7))
                                Text(daysLeft >= 0 ? "剩 \(daysLeft) 天" : "已到期")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(Color.weekyiiOnFeature)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    Text(snapshot.status.displayName)
                        .font(.captionBold)
                        .foregroundStyle(Color.weekyiiOnFeature)
                        .padding(.horizontal, WeekSpacing.sm)
                        .padding(.vertical, WeekSpacing.xs)
                        .background(statusShape.fill(Color.weekyiiOnFeature.opacity(0.18)))
                        .overlay(statusShape.strokeBorder(Color.weekyiiOnFeature.opacity(0.35), lineWidth: 1))
                }

                if !snapshot.projectDescription.isEmpty {
                    Text(snapshot.projectDescription)
                        .font(.caption)
                        .foregroundStyle(Color.weekyiiOnFeatureSecondary)
                        .lineLimit(2)
                }

                Rectangle()
                    .fill(Color.weekyiiOnFeature.opacity(0.22))
                    .frame(height: 1)

                // Dual-Track Pacing on Theme-Reactive Surface
                VStack(alignment: .leading, spacing: 9) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("推进进度")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.weekyiiOnFeatureSecondary)
                            Spacer()
                            HStack(spacing: 10) {
                                Text("完成 \(snapshot.completedCount)")
                                Text("\(isProjectClosed ? "遗留" : "待办") \(openTaskCount)")
                                if snapshot.expiredCount > 0 {
                                    Text("遗忘 \(snapshot.expiredCount)")
                                }
                                Text("\(pct)%")
                                    .fontWeight(.bold)
                            }
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.weekyiiOnFeature)
                        }
                        GeometryReader { geometry in
                            let total = max(snapshot.totalCount, 0)
                            let completed = min(max(snapshot.completedCount, 0), total)
                            let flagged = isProjectClosed
                                ? total - completed
                                : min(max(snapshot.expiredCount, 0), total - completed)
                            HStack(spacing: 0) {
                                if total > 0 {
                                    Color.weekyiiOnFeature
                                        .frame(width: geometry.size.width * CGFloat(completed) / CGFloat(total))
                                    Color.weekyiiOnFeature.opacity(0.45)
                                        .frame(width: geometry.size.width * CGFloat(flagged) / CGFloat(total))
                                }
                                Color.weekyiiOnFeature.opacity(0.18)
                            }
                            .clipShape(Capsule())
                        }
                        .frame(height: 7)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("周期流逝")
                                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                .foregroundStyle(Color.weekyiiOnFeatureSecondary)
                            Spacer()
                            Text("已过 \(timePct)%")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.weekyiiOnFeature)
                        }
                        GeometryReader { geo in
                            let w = geo.size.width
                            let fillW = w * CGFloat(timeElapsedFraction)
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(Color.weekyiiOnFeature.opacity(0.18))
                                    .frame(height: 4)
                                Capsule(style: .continuous)
                                    .fill(Color.weekyiiOnFeature.opacity(0.65))
                                    .frame(width: max(fillW, 4), height: 4)
                                Circle()
                                    .fill(Color.weekyiiOnFeature)
                                    .frame(width: 8, height: 8)
                                    .offset(x: min(max(fillW - 4, 0), max(w - 8, 0)))
                            }
                            .frame(height: 8)
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var lifecycleSection: some View {
        if project.status == .active && project.isAllCompleted {
            WeekCard(accentColor: .accentGreen) {
                HStack(spacing: WeekSpacing.md) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentGreen)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("所有项目任务均已完成")
                            .font(.titleSmall)
                            .foregroundStyle(Color.textPrimary)
                        Text("确认结项后，项目将进入只读状态。")
                            .font(.caption)
                            .foregroundStyle(Color.textSecondary)
                    }
                    Spacer()
                    Button("确认结项") {
                        viewModel.updateStatus(project, to: .completed)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.accentGreen)
                }
            }
        } else if project.status == .completed {
            WeekCard(accentColor: projectColor) {
                VStack(alignment: .leading, spacing: WeekSpacing.md) {
                    Label("项目已完成", systemImage: "checkmark.circle.fill")
                        .font(.titleSmall)
                        .foregroundStyle(Color.accentGreen)
                    Text(completedSummaryText)
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("重新打开") {
                            viewModel.updateStatus(project, to: .active)
                        }
                        .buttonStyle(.bordered)
                        Button("归档项目") {
                            viewModel.updateStatus(project, to: .archived)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
        } else if project.status == .archived {
            WeekCard {
                HStack(spacing: WeekSpacing.md) {
                    Image(systemName: "archivebox.fill")
                        .font(.title2)
                        .foregroundStyle(Color.textSecondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("项目已归档")
                            .font(.titleSmall)
                            .foregroundStyle(Color.textPrimary)
                        Text("任务记录仍然保留，恢复后可重新打开项目。")
                            .font(.caption)
                            .foregroundStyle(Color.textSecondary)
                    }
                    Spacer()
                    Button("恢复") {
                        viewModel.updateStatus(project, to: .completed)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var openTaskCount: Int {
        max(snapshot.remainingCount - snapshot.expiredCount, 0)
    }

    /// Nothing is "待办" once the project is closed — the same number reads as leftovers.
    private var openTaskLabel: String {
        isProjectClosed
            ? String(localized: "project.detail.leftover", defaultValue: "未逾期遗留")
            : String(localized: "project.detail.open", defaultValue: "未逾期待办")
    }

    private var weekOpenTemplate: String {
        isProjectClosed
            ? String(localized: "project.detail.week_leftover", defaultValue: "遗留 %lld")
            : String(localized: "project.detail.week_open", defaultValue: "待办 %lld")
    }

    private var completedSummaryText: String {
        if snapshot.remainingCount > 0 {
            return String(
                format: String(
                    localized: "project.complete.summary.leftover",
                    defaultValue: "完成 %lld 项，遗留 %lld 项。遗留任务保留在项目里，可随时回来查看；项目为只读，可归档或重新打开。"
                ),
                Int64(snapshot.completedCount),
                Int64(snapshot.remainingCount)
            )
        }
        return String(
            localized: "project.complete.summary.all_done",
            defaultValue: "全部任务已完成。项目保持只读，你可以归档收纳，或重新打开继续添加任务。"
        )
    }

    private var progressBar: some View {
        GeometryReader { geometry in
            let total = max(snapshot.totalCount, 0)
            let completed = min(max(snapshot.completedCount, 0), total)
            let flagged = isProjectClosed
                ? total - completed
                : min(max(snapshot.expiredCount, 0), total - completed)
            HStack(spacing: 0) {
                if total > 0 {
                    Color.accentGreen.frame(width: geometry.size.width * CGFloat(completed) / CGFloat(total))
                    Color.taskDDL.opacity(0.8).frame(width: geometry.size.width * CGFloat(flagged) / CGFloat(total))
                }
                Color.textTertiary.opacity(0.12)
            }
            .clipShape(Capsule())
        }
        .frame(height: 7)
        .accessibilityHidden(true)
    }

    // MARK: - Project Stage Strip + Stage Deliverables (项目阶段航道)

    private struct StreamTaskEntry: Identifiable {
        let task: TaskItem
        let date: Date
        var id: UUID { task.id }
    }

    private struct StreamExpiredEntry: Identifiable {
        let date: Date
        let count: Int
        var id: String { date.dayId }
    }

    private struct ProjectWeekStage: Identifiable {
        let index: Int
        let weekStart: Date
        let weekEnd: Date
        let isCurrentWeek: Bool
        let isPastWeek: Bool
        let openEntries: [StreamTaskEntry]
        let completedEntries: [StreamTaskEntry]
        let expiredEntries: [StreamExpiredEntry]

        var id: Date { weekStart }
        var expiredCount: Int { expiredEntries.reduce(0) { $0 + $1.count } }
        var totalCount: Int { openEntries.count + completedEntries.count + expiredCount }
        var completionFraction: Double {
            guard totalCount > 0 else { return 0 }
            return Double(completedEntries.count) / Double(totalCount)
        }
    }

    private func buildProjectStages() -> [ProjectWeekStage] {
        let cal = WeekyiiTimeZone.calendar
        let today = cal.startOfDay(for: Date())
        let currentWeekStart = cal.startOfDay(for: today.startOfWeek)

        let sortedSections = snapshot.sections.sorted { $0.date < $1.date }
        let earliestDate = min(snapshot.startDate, sortedSections.first?.date ?? snapshot.startDate)
        let latestDate = max(snapshot.endDate, sortedSections.last?.date ?? snapshot.endDate)
        let firstWeekStart = cal.startOfDay(for: earliestDate.startOfWeek)
        let lastWeekStart = cal.startOfDay(for: latestDate.startOfWeek)

        let sectionsByWeek = Dictionary(grouping: sortedSections) { section in
            cal.startOfDay(for: section.date.startOfWeek)
        }

        var stages: [ProjectWeekStage] = []
        var cursor = firstWeekStart
        var idx = 1
        while cursor <= lastWeekStart && idx <= 20 {
            let weekEnd = cal.date(byAdding: .day, value: 6, to: cursor) ?? cursor
            let weekSections = sectionsByWeek[cursor] ?? []
            let openEntries = weekSections.flatMap { section in
                section.tasks
                    .filter { $0.zone != .complete && !section.overdueTaskIDs.contains($0.id) }
                    .map { StreamTaskEntry(task: $0, date: section.date) }
            }
            let completedEntries = weekSections.flatMap { section in
                section.tasks
                    .filter { $0.zone == .complete }
                    .map { StreamTaskEntry(task: $0, date: section.date) }
            }
            let expiredEntries: [StreamExpiredEntry] = weekSections.compactMap { section in
                section.expiredCount > 0 ? StreamExpiredEntry(date: section.date, count: section.expiredCount) : nil
            }
            stages.append(
                ProjectWeekStage(
                    index: idx,
                    weekStart: cursor,
                    weekEnd: weekEnd,
                    isCurrentWeek: cal.isDate(cursor, inSameDayAs: currentWeekStart),
                    isPastWeek: cursor < currentWeekStart,
                    openEntries: openEntries,
                    completedEntries: completedEntries,
                    expiredEntries: expiredEntries
                )
            )
            guard let next = cal.date(byAdding: .day, value: 7, to: cursor) else { break }
            cursor = next
            idx += 1
        }
        return stages
    }

    private func defaultStage(from stages: [ProjectWeekStage]) -> ProjectWeekStage? {
        if let selected = selectedStageWeekStart,
           let matched = stages.first(where: { WeekyiiTimeZone.calendar.isDate($0.weekStart, inSameDayAs: selected) }) {
            return matched
        }
        if let current = stages.first(where: \.isCurrentWeek) {
            return current
        }
        if let firstOpen = stages.first(where: { !$0.openEntries.isEmpty }) {
            return firstOpen
        }
        return stages.first
    }

    private var ledgerSection: some View {
        let stages = buildProjectStages()
        let activeStage = defaultStage(from: stages)
        let globalHeroTaskID: UUID? = isProjectClosed
            ? nil
            : stages.flatMap(\.openEntries).first?.task.id

        return VStack(alignment: .leading, spacing: WeekSpacing.md) {
            if stages.isEmpty {
                WeekCard {
                    VStack(spacing: WeekSpacing.md) {
                        Image(systemName: "tray")
                            .font(.system(size: 32))
                            .foregroundStyle(Color.textTertiary)
                        Text(String(localized: "project.tasks.empty"))
                            .font(.bodyMedium)
                            .foregroundStyle(Color.textSecondary)
                        if isProjectWritable {
                            Button {
                                showingAddTaskSheet = true
                            } label: {
                                Text(String(localized: "project.tasks.add_first"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(projectColor, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .weekPaddingVertical(WeekSpacing.lg)
                }
            } else {
                // 1. Project Stage Strip (Horizontal Expedition Map)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("推进阶段")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.textSecondary)
                        Spacer()
                        Text("共 \(stages.count) 周")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.textTertiary)
                    }
                    .padding(.horizontal, 2)

                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(stages) { stage in
                                    let isSelected = activeStage?.id == stage.id
                                    stageChip(stage, isSelected: isSelected)
                                        .id(stage.id)
                                        .onTapGesture {
                                            withAnimation(.snappy(duration: 0.22)) {
                                                selectedStageWeekStart = stage.weekStart
                                            }
                                        }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .onAppear {
                            if let targetID = activeStage?.id {
                                proxy.scrollTo(targetID, anchor: .center)
                            }
                        }
                    }
                }

                // 2. Selected Stage Deliverables
                if let stage = activeStage {
                    stageDeliverablesSection(stage: stage, heroTaskID: globalHeroTaskID)
                }
            }
        }
    }

    private func stageChip(_ stage: ProjectWeekStage, isSelected: Bool) -> some View {
        let isAllDone = stage.totalCount > 0 && stage.openEntries.isEmpty && stage.expiredCount == 0
        let hasExpiredOnly = stage.expiredCount > 0 && stage.openEntries.isEmpty && stage.completedEntries.isEmpty
        let isEmptyWindow = stage.totalCount == 0

        let statusColor: Color = {
            if isAllDone { return Color.accentGreen }
            if hasExpiredOnly { return Color.taskDDL }
            if isEmptyWindow { return Color.textTertiary }
            return projectColor
        }()

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(stage.isCurrentWeek ? "本周" : "第\(stage.index)周")
                    .font(.system(size: 12.5, weight: isSelected || stage.isCurrentWeek ? .bold : .semibold, design: .rounded))
                    .foregroundStyle(isSelected ? Color.textPrimary : (stage.isCurrentWeek ? projectColor : Color.textSecondary))

                Spacer(minLength: 4)

                if isAllDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.accentGreen)
                } else if stage.expiredCount > 0 {
                    Circle()
                        .fill(Color.taskDDL)
                        .frame(width: 6, height: 6)
                } else if stage.isCurrentWeek {
                    Circle()
                        .fill(projectColor)
                        .frame(width: 6, height: 6)
                }
            }

            Text(shortNumericDate(stage.weekStart))
                .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.textTertiary)

            // Mini stage progress indicator
            if isEmptyWindow {
                Text("空窗")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.textTertiary.opacity(0.8))
                    .frame(height: 12, alignment: .leading)
            } else {
                HStack(spacing: 5) {
                    GeometryReader { geo in
                        HStack(spacing: 0) {
                            if stage.completedEntries.count > 0 {
                                Color.accentGreen
                                    .frame(width: geo.size.width * CGFloat(stage.completedEntries.count) / CGFloat(stage.totalCount))
                            }
                            if stage.expiredCount > 0 {
                                Color.taskDDL.opacity(0.8)
                                    .frame(width: geo.size.width * CGFloat(stage.expiredCount) / CGFloat(stage.totalCount))
                            }
                            Color.textTertiary.opacity(0.16)
                        }
                        .clipShape(Capsule())
                    }
                    .frame(height: 4)

                    Text("\(stage.completedEntries.count)/\(stage.totalCount)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(statusColor)
                }
                .frame(height: 12)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(width: 96, alignment: .leading)
        .background(
            isSelected ? Color.backgroundPrimary : Color.backgroundSecondary.opacity(0.85),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isSelected ? projectColor : Color.textTertiary.opacity(isEmptyWindow ? 0.12 : 0.16),
                    style: StrokeStyle(
                        lineWidth: isSelected ? 1.5 : 0.75,
                        dash: isEmptyWindow && !isSelected ? [3, 3] : []
                    )
                )
        )
        .weekSoftShadow(color: isSelected ? projectColor.opacity(0.12) : .clear, radius: 6, x: 0, y: 2)
    }

    @ViewBuilder
    private func stageDeliverablesSection(stage: ProjectWeekStage, heroTaskID: UUID?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Stage Header
            HStack(alignment: .firstTextBaseline) {
                Text(stage.isCurrentWeek ? "第 \(stage.index) 周 · 本周" : "第 \(stage.index) 周")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.textPrimary)

                Text("\(shortDate(stage.weekStart)) – \(shortDate(stage.weekEnd))")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.textTertiary)

                Spacer()

                if stage.totalCount > 0 {
                    Text("\(stage.completedEntries.count)/\(stage.totalCount)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.textSecondary)
                }
            }
            .padding(.horizontal, 2)

            // Forgotten summary bar (strictly count only — never leaks details)
            if stage.expiredCount > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.taskDDL)
                    Text("本阶段遗忘 \(stage.expiredCount) 项")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.taskDDL)
                    Spacer(minLength: 6)
                    let dates = stage.expiredEntries.prefix(3).map { shortDate($0.date) }.joined(separator: " · ")
                    Text(stage.expiredEntries.count > 3 ? "\(dates) …" : dates)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.textTertiary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.taskDDL.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.taskDDL.opacity(0.16), lineWidth: 0.75)
                )
            }

            if stage.openEntries.isEmpty && stage.completedEntries.isEmpty && stage.expiredCount == 0 {
                HStack(spacing: 10) {
                    Image(systemName: "flag")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.textTertiary)
                    Text(stage.isPastWeek ? "本阶段无记录" : "本阶段尚未排期")
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.textSecondary)
                    Spacer()
                    if isProjectWritable && !stage.isPastWeek {
                        Button {
                            showingAddTaskSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                Text(stage.isCurrentWeek ? "排进本周" : "排入阶段")
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(projectColor, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 16)
                .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.textTertiary.opacity(0.14), lineWidth: 0.75)
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(stage.openEntries) { entry in
                        streamTaskCard(
                            entry: entry,
                            isHero: entry.task.id == heroTaskID,
                            isCompleted: false
                        )
                    }

                    ForEach(stage.completedEntries) { entry in
                        streamTaskCard(
                            entry: entry,
                            isHero: false,
                            isCompleted: true
                        )
                    }

                    if isProjectWritable && !stage.isPastWeek {
                        Button {
                            showingAddTaskSheet = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 12, weight: .bold))
                                Text(stage.isCurrentWeek ? "添加本周交付" : "添加本阶段交付")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(projectColor)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(projectColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(projectColor.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                    }
                }
            }
        }
    }

    private func shortNumericDate(_ date: Date) -> String {
        let cal = WeekyiiTimeZone.calendar
        let comps = cal.dateComponents([.month, .day], from: date)
        return "\(comps.month ?? 1)/\(comps.day ?? 1)"
    }

    private func streamTaskCard(entry: StreamTaskEntry, isHero: Bool, isCompleted: Bool) -> some View {
        let task = entry.task
        let cal = WeekyiiTimeZone.calendar
        let today = cal.startOfDay(for: Date())
        let dayDate = cal.startOfDay(for: entry.date)
        let dateLabel: String = {
            if cal.isDate(dayDate, inSameDayAs: today) {
                return "今天"
            }
            return "\(WeekyiiWeekday.localizedSymbol(for: entry.date.isoWeekday)) · \(shortDate(entry.date))"
        }()

        return HStack(spacing: 0) {
            if isHero {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(projectColor)
                    .frame(width: 3.5)
                    .padding(.vertical, 10)
                    .padding(.leading, 6)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 10) {
                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.accentGreen)
                    } else {
                        Circle()
                            .strokeBorder(isHero ? projectColor : Color.textTertiary.opacity(0.45), lineWidth: isHero ? 2 : 1.5)
                            .background(Circle().fill(isHero ? projectColor.opacity(0.16) : Color.clear))
                            .frame(width: 15, height: 15)
                    }

                    Button {
                        toggleTaskExpansion(task.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(task.title)
                                    .font(.system(size: 15, weight: isHero ? .bold : .semibold, design: .rounded))
                                    .foregroundStyle(isCompleted ? Color.textSecondary : Color.textPrimary)
                                    .strikethrough(isCompleted)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Spacer(minLength: 4)

                                if isHero {
                                    Text("当前焦点")
                                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(projectColor, in: Capsule())
                                }
                            }

                            HStack(spacing: 8) {
                                Text(dateLabel)
                                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(isHero ? projectColor : Color.textTertiary)

                                if !task.steps.isEmpty {
                                    let doneSteps = task.steps.filter(\.isCompleted).count
                                    HStack(spacing: 3) {
                                        Image(systemName: "checklist")
                                            .font(.system(size: 10, weight: .medium))
                                        Text("\(doneSteps)/\(task.steps.count)")
                                            .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                                    }
                                    .foregroundStyle(Color.textTertiary)
                                }

                                if !task.taskDescription.isEmpty {
                                    Text(task.taskDescription)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(Color.textTertiary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)

                    if canEditTaskFromProject(task) {
                        Menu {
                            Button(String(localized: "action.edit")) {
                                editingTask = task
                            }
                            Button(String(localized: "project.task.delete.action"), role: .destructive) {
                                deletingTask = task
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.textTertiary)
                                .frame(width: 28, height: 28)
                        }
                    }
                }

                if expandedTaskIDs.contains(task.id) && (!task.steps.isEmpty || !task.taskDescription.isEmpty) {
                    VStack(alignment: .leading, spacing: 5) {
                        if !task.taskDescription.isEmpty {
                            Text(task.taskDescription)
                                .font(.caption)
                                .foregroundStyle(Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(task.steps.sorted(by: { $0.sortOrder < $1.sortOrder })) { step in
                            HStack(spacing: 6) {
                                Image(systemName: step.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 11))
                                    .foregroundStyle(step.isCompleted ? Color.accentGreen : Color.textTertiary)
                                Text(step.title)
                                    .font(.caption)
                                    .foregroundStyle(step.isCompleted ? Color.textTertiary : Color.textSecondary)
                                    .strikethrough(step.isCompleted)
                            }
                        }
                    }
                    .padding(.leading, 25)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, isHero ? 13 : 11)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                Color.backgroundSecondary
                if isHero {
                    projectColor.opacity(0.06)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isHero ? projectColor.opacity(0.28) : Color.textTertiary.opacity(0.13),
                    lineWidth: isHero ? 1 : 0.75
                )
        )
        .weekSoftShadow(color: .black.opacity(0.03), radius: 6, x: 0, y: 2)
    }

    private func dayMarker(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(color)
    }

    private func selectedDayDetail(_ date: Date, section: ProjectTaskLedgerSection?) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            HStack {
                Text("\(shortDate(date)) · \(WeekyiiWeekday.localizedSymbol(for: date.isoWeekday))")
                    .font(.captionBold)
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                let count = section?.tasks.count ?? 0
                Text(countText(String(localized: "project.detail.day_count", defaultValue: "%lld 项任务"), count: count))
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
            }
            if let section {
                let visibleTasks = section.tasks.filter { !section.overdueTaskIDs.contains($0.id) }
                if section.expiredCount > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.taskDDL)
                        Text("已遗忘 \(section.expiredCount) 项 · 过期任务不保留详情")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.textSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.taskDDL.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                ForEach(visibleTasks) { task in
                    taskRow(task, isOverdue: false)
                }
            } else {
                Text(String(localized: "project.detail.no_tasks_day", defaultValue: "当天没有任务"))
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
            }
        }
    }

    private func countText(_ template: String, count: Int) -> String {
        String(format: template, locale: Locale.current, Int64(count))
    }

    private func shortDate(_ date: Date) -> String {
        formattedDate(date, includingYear: false)
    }

    private func weekDate(_ date: Date, week: ProjectDetailWeek) -> String {
        let calendar = WeekyiiTimeZone.calendar
        let crossesYear = calendar.component(.year, from: week.start) != calendar.component(.year, from: week.end)
        let spansYears = Set(snapshot.sections.map { calendar.component(.year, from: $0.date) }).count > 1
        return formattedDate(date, includingYear: crossesYear || spansYears)
    }

    private func formattedDate(_ date: Date, includingYear: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = WeekyiiTimeZone.timeZone
        formatter.setLocalizedDateFormatFromTemplate(includingYear ? "yMMMd" : "MMMd")
        return formatter.string(from: date)
    }

    private func taskRow(_ task: TaskItem, isOverdue: Bool) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            HStack(alignment: .top, spacing: WeekSpacing.sm) {
                Button {
                    toggleTaskExpansion(task.id)
                } label: {
                    TaskRowView(task: task)
                }
                .buttonStyle(.plain)

                if canEditTaskFromProject(task) {
                    Menu {
                        Button(String(localized: "action.edit")) {
                            editingTask = task
                        }
                        Button(String(localized: "project.task.delete.action"), role: .destructive) {
                            deletingTask = task
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(Color.textSecondary)
                            .frame(width: 32, height: 32)
                    }
                }
            }

            HStack(spacing: WeekSpacing.sm) {
                Text(task.taskNumber)
                    .font(.captionBold)
                    .foregroundStyle(Color.textSecondary)

                TaskZoneBadge(zone: task.zone)

                if isOverdue {
                    Text(String(localized: "project.task.overdue", defaultValue: "逾期"))
                        .font(.captionBold)
                        .foregroundStyle(Color.taskDDL)
                        .padding(.horizontal, WeekSpacing.sm)
                        .padding(.vertical, WeekSpacing.xs)
                        .background(Color.taskDDL.opacity(0.15))
                        .clipShape(.capsule)
                }

                if task.taskType == .ddl {
                    Image(systemName: "flame.fill")
                        .font(.caption)
                        .foregroundStyle(Color.taskDDL)
                }

                Spacer()
            }

            if expandedTaskIDs.contains(task.id) {
                VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                    if !task.steps.isEmpty {
                        HStack(spacing: WeekSpacing.xs) {
                            Image(systemName: "checklist")
                                .foregroundStyle(Color.textSecondary)
                            Text("步骤 \(task.steps.count)")
                                .font(.caption)
                                .foregroundStyle(Color.textSecondary)
                        }
                    }

                    if !task.attachments.isEmpty {
                        HStack(spacing: WeekSpacing.xs) {
                            Image(systemName: "paperclip")
                                .foregroundStyle(Color.textSecondary)
                            Text("附件 \(task.attachments.count)")
                                .font(.caption)
                                .foregroundStyle(Color.textSecondary)
                        }
                    }

                    if let startedAt = task.startedAt {
                        Text("开始 \(startedAt, format: .dateTime.month().day().hour().minute())")
                            .font(.caption)
                            .foregroundStyle(Color.textSecondary)
                    }

                    if let endedAt = task.endedAt {
                        Text("结束 \(endedAt, format: .dateTime.month().day().hour().minute())")
                            .font(.caption)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, WeekSpacing.sm)
                .padding(.bottom, WeekSpacing.xs)
            }
        }
    }

    private var dateRangeText: String {
        "\(shortDate(snapshot.startDate)) – \(shortDate(snapshot.endDate))"
    }

    private func canEditTaskFromProject(_ task: TaskItem) -> Bool {
        guard isProjectWritable, let day = task.day else { return false }
        return (day.status == .empty || day.status == .draft) && task.zone == .draft
    }

    private func toggleTaskExpansion(_ id: UUID) {
        if expandedTaskIDs.contains(id) {
            expandedTaskIDs.remove(id)
        } else {
            expandedTaskIDs.insert(id)
        }
    }

    private func expiredCountText(_ count: Int) -> String {
        String(
            format: String(localized: "extensions.hub.projects.status.overdue", defaultValue: "%lld 项已逾期"),
            locale: Locale.current,
            Int64(count)
        )
    }
}

/// View-only weekly grouping. Uses the same anchored ISO week as the rest of Weekyii.
struct ProjectDetailWeek: Identifiable {
    let start: Date
    let sections: [ProjectTaskLedgerSection]

    var id: String { start.dayId }
    var end: Date { start.addingDays(6) }
    var days: [Date] { (0..<7).map { start.addingDays($0) } }
    var completedCount: Int { sections.reduce(0) { $0 + $1.tasks.filter { $0.zone == .complete }.count } }
    var expiredCount: Int { sections.reduce(0) { $0 + $1.expiredCount } }
    /// Unfinished but not overdue — overdue tasks are counted by `expiredCount`.
    var openCount: Int {
        sections.reduce(0) { total, section in
            total + section.tasks.filter {
                $0.zone != .complete && !section.overdueTaskIDs.contains($0.id)
            }.count
        }
    }

    func section(on date: Date) -> ProjectTaskLedgerSection? {
        sections.first { $0.id == date.dayId }
    }

    static func groups(from sections: [ProjectTaskLedgerSection]) -> [ProjectDetailWeek] {
        let grouped = Dictionary(grouping: sections) { $0.date.startOfWeek }
        return grouped.map { start, days in
            ProjectDetailWeek(start: start, sections: days.sorted { $0.date < $1.date })
        }.sorted { $0.start < $1.start }
    }
}
