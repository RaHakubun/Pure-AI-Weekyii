import SwiftUI

struct DraftEditorView: View {
    enum PresentationMode {
        case draft
        case flexibleExecution
    }

    let day: DayModel
    let viewModel: TodayViewModel
    var presentationMode: PresentationMode = .draft
    let onAddTask: () -> Void
    let onEditTask: (TaskItem) -> Void
    let onPostponeTask: (TaskItem) -> Void
    var onToggleLock: (() -> Void)? = nil
    var onPromoteToFocus: ((TaskItem) -> Void)? = nil
    var onMoveToSuspendedBox: ((TaskItem) -> Void)? = nil

    @Environment(\.themeSkin) private var skin
    @State private var errorMessage: String?
    @State private var localEditMode: EditMode = .inactive
    @AppStorage("weekyii.today.queueCompactGrouped") private var isGroupedCompactMode = true
    @AppStorage("weekyii.today.queueSortStrategy") private var sortStrategyRaw = QueueSortStrategy.quadrant.rawValue
    /// 每行实测高度。`List` 没有固有高度，只能用测量值给它一个恰好的框，
    /// 否则固定的估算高度会在最后一行下面留一条露出底色的空带。
    @State private var rowHeights: [Int: CGFloat] = [:]

    private var currentSortStrategy: QueueSortStrategy {
        QueueSortStrategy(rawValue: sortStrategyRaw) ?? .quadrant
    }

    /// 首帧还没量到行高时的估值，只为让 `List` 先把行摆出来。
    private static let estimatedRowHeight: CGFloat = 48
    private static let rowVerticalInset = WeekSpacing.xs

    private var isEditing: Bool {
        localEditMode == .active
    }

    private var tasks: [TaskItem] {
        presentationMode == .draft ? day.sortedDraftTasks : day.frozenTasks
    }

    private var canEdit: Bool {
        switch presentationMode {
        case .draft:
            return day.status == .draft || day.status == .empty
        case .flexibleExecution:
            return day.status == .execute
                && day.executionMode == .flexible
                && day.isDraftZoneUnlocked
        }
    }

    private var queueSyncToken: String {
        let items = tasks.map {
            "\($0.id.uuidString):\($0.order):\($0.taskType.rawValue):\($0.project?.id.uuidString ?? ""):\($0.habit?.id.uuidString ?? "")"
        }.joined(separator: "|")
        return "\(isGroupedCompactMode)|\(sortStrategyRaw)|\(items)"
    }

    private func syncOrderIfGroupedCompact() {
        guard isGroupedCompactMode,
              !isEditing,
              QueueSortStrategy.needsReorder(tasks, for: currentSortStrategy) else { return }
        try? viewModel.reshuffleQueue(using: currentSortStrategy)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            header
            taskList
        }
        .environment(\.editMode, $localEditMode)
        .alert(String(localized: "alert.title"), isPresented: Binding(get: {
            errorMessage != nil
        }, set: { newValue in
            if !newValue { errorMessage = nil }
        })) {
            Button(String(localized: "action.ok"), role: .cancel) { }
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            syncOrderIfGroupedCompact()
        }
        .onChange(of: queueSyncToken) { _, _ in
            syncOrderIfGroupedCompact()
        }
        .onChange(of: isEditing) { _, editing in
            if !editing {
                syncOrderIfGroupedCompact()
            }
        }
        .onChange(of: canEdit) { _, editable in
            if !editable {
                localEditMode = .inactive
            }
        }
    }

    private var header: some View {
        HStack(spacing: 2) {
            ThemedSectionTitle(title: presentationMode == .draft ? String(localized: "draft.title") : String(localized: "zone.draft"))
            Spacer()
            ThemedSectionCount(count: tasks.count)

            if presentationMode == .flexibleExecution {
                temperatureToggle
            }

            if !tasks.isEmpty {
                QueueReshuffleButton(
                    strategy: currentSortStrategy,
                    isGroupedCompact: $isGroupedCompactMode,
                    isEnabled: !isEditing,
                    onSelect: applyReshuffle,
                    onLayoutChange: { isGrouped in
                        if isGrouped {
                            try? viewModel.reshuffleQueue(using: currentSortStrategy)
                        }
                    }
                )
            }

            actionButton(
                systemName: "plus",
                accessibilityLabel: "新增任务",
                accessibilityIdentifier: "draftAddButton",
                isEnabled: canEdit,
                action: onAddTask
            )

            actionButton(
                systemName: isEditing ? "checkmark" : "pencil",
                accessibilityLabel: isEditing ? "完成编辑" : "编辑草稿",
                accessibilityIdentifier: "draftEditButton",
                isEnabled: canEdit
            ) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    localEditMode = isEditing ? .inactive : .active
                }
            }
        }
    }

    private func applyReshuffle(_ strategy: QueueSortStrategy) {
        sortStrategyRaw = strategy.rawValue
        do {
            withAnimation(.snappy(duration: 0.26)) {
                try? viewModel.reshuffleQueue(using: strategy)
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private var isAngularSkin: Bool { (skin.card?.cornerRadius ?? 12) <= 6 }

    private var controlCornerRadius: CGFloat {
        if isAngularSkin, let card = skin.card {
            return card.cornerRadius
        }
        return 18
    }

    private var controlHardShadow: ThemeShadowSkin? {
        guard isAngularSkin, let shadow = skin.card?.shadow, shadow.radius == 0 else { return nil }
        return shadow
    }

    private var temperatureToggle: some View {
        let isThawed = day.isDraftZoneUnlocked
        let coldColor = Color(red: 0.15, green: 0.58, blue: 0.78)
        let warmColor = Color(red: 0.94, green: 0.43, blue: 0.20)
        let stateColor = isThawed ? warmColor : coldColor
        let shape = RoundedRectangle(cornerRadius: controlCornerRadius, style: .continuous)

        return Button {
            onToggleLock?()
        } label: {
            ZStack {
                shape
                    .fill(stateColor)
                    .frame(width: 36, height: 36)
                    .overlay {
                        if isAngularSkin, let card = skin.card {
                            shape.strokeBorder(card.border.color, lineWidth: min(card.borderWidth, 2))
                        }
                    }
                    .background {
                        if let controlHardShadow {
                            shape.fill(controlHardShadow.color.color).offset(x: 2, y: 2)
                        }
                    }
                    .weekSoftShadow(
                        color: stateColor.opacity(0.28),
                        radius: 4,
                        y: 2
                    )

                CatCoveredSymbol(systemName: isThawed ? "flame.fill" : "snowflake", pointSize: 16)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityIdentifier(
                        isThawed
                            ? "executionQueueThawedIcon"
                            : "executionQueueFrozenIcon"
                    )
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(day.status != .execute)
        .accessibilityLabel(isThawed ? "冻结草稿区" : "解冻草稿区")
        .accessibilityValue(isThawed ? "解冻" : "冻结")
        .accessibilityHint("在冻结和解冻状态之间切换")
        .accessibilityIdentifier("executionQueueLockButton")
        .animation(.spring(response: 0.28, dampingFraction: 0.76), value: isThawed)
    }

    @ViewBuilder
    private var guidance: some View {
        switch presentationMode {
        case .draft:
            if day.status == .draft {
                Text("点击任务可编辑；进入编辑模式后可删除并拖拽排序。")
                    .font(.caption)
                    .foregroundColor(.textSecondary)
            }
        case .flexibleExecution:
            Text(day.isDraftZoneUnlocked
                 ? "草稿区已解冻，可新增、编辑、删除、排序，并与当前专注任务交换。"
                 : "草稿区已冻结，解冻后可调整待执行任务。")
                .font(.caption)
                .foregroundColor(.textSecondary)
        }
    }

    @ViewBuilder
    private var taskList: some View {
        if tasks.isEmpty {
            Text(presentationMode == .draft ? String(localized: "draft.empty") : "暂无待执行任务。")
                .font(.bodyMedium)
                .foregroundColor(.textSecondary)
                .padding(.vertical, WeekSpacing.lg)
        } else if !isEditing && isGroupedCompactMode {
            QueueGroupedSectionList(
                tasks: tasks,
                sortStrategy: currentSortStrategy,
                canEdit: canEdit,
                onTapTask: { task in
                    if canEdit { onEditTask(task) }
                },
                onPromoteToFocus: presentationMode == .flexibleExecution ? onPromoteToFocus : nil,
                onPostponeTask: onPostponeTask,
                onMoveToSuspendedBox: onMoveToSuspendedBox
            )
        } else {
            List {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                    rowView(task: task, index: index)
                        .listRowInsets(EdgeInsets(
                            top: Self.rowVerticalInset,
                            leading: WeekSpacing.xs,
                            bottom: Self.rowVerticalInset,
                            trailing: WeekSpacing.xs
                        ))
                        .listRowSeparator(.hidden)
                        // 行底下不再垫一块圆角矩形：任务行本身就是纸上的一行，
                        // 由行内的皮肤压一条脚线，列表只负责排版。
                        .listRowBackground(Color.clear)
                }
                .onMove(perform: moveTasks)
                .onDelete(perform: deleteTasks)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .frame(height: taskListHeight)
            .onPreferenceChange(DraftRowHeightKey.self) { rowHeights = $0 }
        }
    }

    /// 行高由行自己量出来，`List` 的框正好等于所有行加行距，不多留一个像素。
    private var taskListHeight: CGFloat {
        let perRowInsets = Self.rowVerticalInset * 2
        return tasks.indices.reduce(CGFloat.zero) { total, index in
            total + (rowHeights[index] ?? Self.estimatedRowHeight) + perRowInsets
        }
    }

    @ViewBuilder
    private func rowView(task: TaskItem, index: Int) -> some View {
        HStack(spacing: WeekSpacing.sm) {
            Button {
                onEditTask(task)
            } label: {
                TaskRowView(
                    task: task,
                    titleAccessibilityIdentifier: "draftTaskTitle_\(index)",
                    showsProjectOrigin: true,
                    showsHabitOrigin: true,
                    renderContext: .reorderList
                )
            }
            .buttonStyle(.plain)
            .disabled(!canEdit)
            .accessibilityIdentifier("draftTaskButton_\(index)")
            .contextMenu {
                if canEdit {
                    if presentationMode == .flexibleExecution, let onPromoteToFocus {
                        Button(
                            String(localized: "flexible.action.promote_to_focus", defaultValue: "立即专注"),
                            systemImage: "bolt.fill"
                        ) {
                            onPromoteToFocus(task)
                        }
                    }
                    Button("后移任务", systemImage: "calendar.badge.clock") {
                        onPostponeTask(task)
                    }
                    if presentationMode == .flexibleExecution,
                       let onMoveToSuspendedBox,
                       TodayViewModel.isEligibleForSuspendedBox(task) {
                        Button(
                            String(localized: "flexible.action.move_to_suspended", defaultValue: "转入悬置箱"),
                            systemImage: "tray.and.arrow.down"
                        ) {
                            onMoveToSuspendedBox(task)
                        }
                    }
                }
            }

            if isEditing {
                VStack(spacing: WeekSpacing.xs) {
                    Button {
                        moveTask(from: index, to: max(index - 1, 0))
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderless)
                    .disabled(index == 0)
                    .accessibilityIdentifier("draftMoveUp_\(index)")

                    Button {
                        moveTask(from: index, to: index + 2)
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderless)
                    .disabled(index >= tasks.count - 1)
                    .accessibilityIdentifier("draftMoveDown_\(index)")
                }
                .foregroundColor(.weekyiiPrimary)
            }
        }
        .padding(.vertical, 2)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: DraftRowHeightKey.self,
                    value: [index: proxy.size.height]
                )
            }
        )
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if presentationMode == .flexibleExecution, canEdit, let onPromoteToFocus {
                Button {
                    onPromoteToFocus(task)
                } label: {
                    Label(
                        String(localized: "flexible.action.promote_to_focus", defaultValue: "立即专注"),
                        systemImage: "bolt.fill"
                    )
                }
                .tint(.weekyiiPrimary)
            }
        }
    }

    private func moveTasks(from source: IndexSet, to destination: Int) {
        // 手动拖拽或上下调整顺序后，切回标准列表以保留用户自定义顺序，避免被分区自动重排覆盖。
        if isGroupedCompactMode {
            isGroupedCompactMode = false
        }
        do {
            switch presentationMode {
            case .draft:
                try viewModel.moveDraftTasks(from: source, to: destination)
            case .flexibleExecution:
                try viewModel.moveExecutionTasks(from: source, to: destination)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteTasks(at offsets: IndexSet) {
        do {
            switch presentationMode {
            case .draft:
                try viewModel.deleteTasks(at: offsets)
            case .flexibleExecution:
                try viewModel.deleteExecutionTasks(at: offsets)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func moveTask(from sourceIndex: Int, to destination: Int) {
        moveTasks(from: IndexSet(integer: sourceIndex), to: destination)
    }

    private func actionButton(
        systemName: String,
        accessibilityLabel: String,
        accessibilityIdentifier: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: controlCornerRadius, style: .continuous)
        return Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isEnabled ? Color.weekyiiOnPrimary : Color.white)
                .frame(width: 36, height: 36)
                .background(
                    shape
                        .fill(isEnabled ? Color.weekyiiPrimary : Color.textSecondary.opacity(0.55))
                )
                .overlay {
                    if isAngularSkin, let card = skin.card {
                        shape.strokeBorder(card.border.color, lineWidth: min(card.borderWidth, 2))
                    }
                }
                .background {
                    if let controlHardShadow, isEnabled {
                        shape.fill(controlHardShadow.color.color).offset(x: 2, y: 2)
                    }
                }
                .weekSoftShadow(
                    color: (isEnabled ? Color.weekyiiPrimary : Color.textSecondary).opacity(0.22),
                    radius: 4,
                    y: 2
                )
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!isEnabled)
        .buttonStyle(ScaleButtonStyle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

/// 草稿行实测高度（按行下标）。`List` 没有固有高度，只能靠行自己上报，
/// 让外框正好等于内容，底部不再留一条空带。
private struct DraftRowHeightKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}

// MARK: - Queue Layout Toggle (Standard List vs Grouped Compact Sub-Zones)

// MARK: - Unified Queue Organize Button (Tap Cycles Sort, Long-Press Picks Sort & Layout)

struct QueueReshuffleButton: View {
    let strategy: QueueSortStrategy
    @Binding var isGroupedCompact: Bool
    let isEnabled: Bool
    let onSelect: (QueueSortStrategy) -> Void
    var onLayoutChange: ((Bool) -> Void)? = nil
    @Environment(\.themeSkin) private var skin

    private var isAngularSkin: Bool { (skin.card?.cornerRadius ?? 12) <= 6 }
    private var cornerRadius: CGFloat {
        if isAngularSkin, let card = skin.card { return card.cornerRadius }
        return 18
    }
    private var hardShadow: ThemeShadowSkin? {
        guard isAngularSkin, let shadow = skin.card?.shadow, shadow.radius == 0 else { return nil }
        return shadow
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // Use native `Menu(..., primaryAction:)` instead of `Button + .contextMenu`:
        // tap triggers `primaryAction` immediately, while long-press opens an anchored
        // menu WITHOUT UIKit lifting and shifting the `⇅` button upward to fit the menu.
        Menu {
            Section(String(localized: "queue.menu.sort_section", defaultValue: "排序与分区")) {
                ForEach(QueueSortStrategy.allCases) { item in
                    Button {
                        onSelect(item)
                    } label: {
                        Label(
                            item.title,
                            systemImage: item == strategy ? "checkmark" : item.systemImage
                        )
                    }
                }
            }
            Section(String(localized: "queue.menu.layout_section", defaultValue: "显示方式")) {
                Button {
                    withAnimation(.snappy(duration: 0.24)) {
                        isGroupedCompact = true
                        onLayoutChange?(true)
                    }
                } label: {
                    Label(
                        String(localized: "queue.layout.grouped", defaultValue: "分区紧凑视图"),
                        systemImage: isGroupedCompact ? "checkmark" : "rectangle.grid.1x2"
                    )
                }
                Button {
                    withAnimation(.snappy(duration: 0.24)) {
                        isGroupedCompact = false
                        onLayoutChange?(false)
                    }
                } label: {
                    Label(
                        String(localized: "queue.layout.standard", defaultValue: "标准列表"),
                        systemImage: !isGroupedCompact ? "checkmark" : "list.bullet"
                    )
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isEnabled ? Color.weekyiiOnPrimary : Color.white)
                .frame(width: 36, height: 36)
                .background(shape.fill(isEnabled ? Color.weekyiiPrimary : Color.textSecondary.opacity(0.55)))
                .overlay {
                    if isAngularSkin, let card = skin.card {
                        shape.strokeBorder(card.border.color, lineWidth: min(card.borderWidth, 2))
                    }
                }
                .background {
                    if let hardShadow, isEnabled {
                        shape.fill(hardShadow.color.color).offset(x: 2, y: 2)
                    }
                }
                .weekSoftShadow(
                    color: (isEnabled ? Color.weekyiiPrimary : Color.textSecondary).opacity(0.22),
                    radius: 4,
                    y: 2
                )
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        } primaryAction: {
            onSelect(strategy.next)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel("整理与重排队列")
        .accessibilityHint("轻按轮流切换排序方式，长按选择排序策略与显示方式")
        .accessibilityIdentifier("queueReshuffleButton")
    }
}

// MARK: - Grouped Compact Sub-Zones (分小区紧凑队列视图)

struct QueueGroupedSectionList: View {
    let tasks: [TaskItem]
    let sortStrategy: QueueSortStrategy
    let canEdit: Bool
    let onTapTask: (TaskItem) -> Void
    let onPromoteToFocus: ((TaskItem) -> Void)?
    let onPostponeTask: ((TaskItem) -> Void)?
    let onMoveToSuspendedBox: ((TaskItem) -> Void)?

    @Environment(\.taskTypePresentationCatalog) private var taskTypeCatalog
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    @State private var collapsedZoneIDs: Set<String> = []

    private var isAngularSkin: Bool { (skin.card?.cornerRadius ?? 12) <= 6 }
    private var zoneCornerRadius: CGFloat {
        if isAngularSkin, let card = skin.card { return max(card.cornerRadius, 4) }
        return 13
    }
    private var badgeCornerRadius: CGFloat { isAngularSkin ? 4 : 7 }

    private struct IndexedTask: Identifiable {
        let queuePosition: Int // 1-based real execution order
        let task: TaskItem
        var id: UUID { task.id }
    }

    private struct SubZone: Identifiable {
        let id: String
        let title: String
        let tint: Color
        let icon: String
        let items: [IndexedTask]
    }

    private var subZones: [SubZone] {
        let indexed = tasks.enumerated().map { IndexedTask(queuePosition: $0.offset + 1, task: $0.element) }

        if sortStrategy == .quadrant {
            let quadrants: [(Int, String, String, Color)] = [
                (0, String(localized: "queue.quadrant.q1", defaultValue: "Q1 紧急攻坚"), "flame.fill", .taskDDL),
                (1, String(localized: "queue.quadrant.q2", defaultValue: "Q2 长期重要"), "star.fill", .weekyiiPrimary),
                (2, String(localized: "queue.quadrant.q3", defaultValue: "Q3 日常事务"), "checklist", .textSecondary),
                (3, String(localized: "queue.quadrant.q4", defaultValue: "Q4 轻松收尾"), "leaf.fill", .accentGreen)
            ]
            return quadrants.compactMap { qIdx, title, icon, tint in
                let matched = indexed.filter { QueueSortStrategy.quadrantIndex(for: $0.task) == qIdx }
                guard !matched.isEmpty else { return nil }
                return SubZone(id: "quadrant-\(qIdx)", title: title, tint: tint, icon: icon, items: matched)
            }
        }

        if sortStrategy == .byType {
            let order: [(TaskType, String, String, Color)] = [
                (.ddl, String(localized: "task.type.ddl", defaultValue: "截止 / 紧急"), "flame.fill", .taskDDL),
                (.regular, String(localized: "task.type.regular", defaultValue: "常规任务"), "circle.fill", .weekyiiPrimary),
                (.leisure, String(localized: "task.type.leisure", defaultValue: "轻松 / 休闲"), "leaf.fill", .accentGreen)
            ]
            return order.compactMap { type, title, icon, tint in
                let matched = indexed.filter { $0.task.taskType == type }
                guard !matched.isEmpty else { return nil }
                return SubZone(id: "type-\(type.rawValue)", title: title, tint: tint, icon: icon, items: matched)
            }
        }

        if sortStrategy == .projectFirst {
            let projectItems = indexed.filter { $0.task.project != nil }
            let otherItems = indexed.filter { $0.task.project == nil }
            let projectZone = projectItems.isEmpty ? nil : SubZone(
                id: "project-first-projects",
                title: String(localized: "queue.zone.project", defaultValue: "项目推进"),
                tint: .weekyiiPrimary,
                icon: "folder.fill",
                items: projectItems
            )
            let otherZone = otherItems.isEmpty ? nil : SubZone(
                id: "project-first-other",
                title: String(localized: "queue.zone.other", defaultValue: "其他待办"),
                tint: .textSecondary,
                icon: "checklist",
                items: otherItems
            )
            return [projectZone, otherZone].compactMap { $0 }
        }

        // Source-based sub-zones: Project / Habit / Regular (respecting strategy priority order)
        let projectItems = indexed.filter { $0.task.project != nil }
        let habitItems = indexed.filter { $0.task.project == nil && $0.task.habit != nil }
        let regularItems = indexed.filter { $0.task.project == nil && $0.task.habit == nil }

        let projectZone = projectItems.isEmpty ? nil : SubZone(
            id: "source-project",
            title: String(localized: "queue.zone.project", defaultValue: "项目推进"),
            tint: .weekyiiPrimary,
            icon: "folder.fill",
            items: projectItems
        )
        let habitZone = habitItems.isEmpty ? nil : SubZone(
            id: "source-habit",
            title: String(localized: "queue.zone.habit", defaultValue: "日常习惯"),
            tint: .accentGreen,
            icon: "leaf.fill",
            items: habitItems
        )
        let regularZone = regularItems.isEmpty ? nil : SubZone(
            id: "source-regular",
            title: String(localized: "queue.zone.regular", defaultValue: "常规待办"),
            tint: .textSecondary,
            icon: "checklist",
            items: regularItems
        )

        let ordered: [SubZone?] = sortStrategy == .habitFirst
            ? [habitZone, projectZone, regularZone]
            : [projectZone, habitZone, regularZone]
        return ordered.compactMap { $0 }
    }

    /// Surface fill for the recessed task well inside a sub-zone:
    /// contrasts cleanly against the parent `WeekCard` in both Light and Dark themes.
    private func zoneWellFill(tint: Color) -> Color {
        if skin.glyphs == .celadon {
            return colorScheme == .dark
                ? Color(hex: "#0D1E21").opacity(0.65)
                : Color(hex: "#EAF4F0").opacity(0.85)
        }
        if colorScheme == .dark {
            return tint.opacity(0.11)
        }
        return tint.opacity(0.06)
    }

    private func zoneWellBorder(tint: Color) -> Color {
        if skin.glyphs == .celadon {
            return Color.dynamic(lightHex: "#A4C4BB", darkHex: "#2E5257")
        }
        if isAngularSkin, let card = skin.card {
            return card.border.color.opacity(colorScheme == .dark ? 0.55 : 0.45)
        }
        return tint.opacity(colorScheme == .dark ? 0.28 : 0.20)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(subZones) { zone in
                let isCollapsed = collapsedZoneIDs.contains(zone.id)
                VStack(alignment: .leading, spacing: 6) {
                    // Editorial section header sitting directly on the outer card surface
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            if isCollapsed {
                                collapsedZoneIDs.remove(zone.id)
                            } else {
                                collapsedZoneIDs.insert(zone.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            if skin.glyphs == .celadon {
                                CeladonGlyphView(glyph: celadonZoneGlyph(for: zone.id))
                                    .frame(width: 13.5, height: 13.5)
                                    .foregroundStyle(zone.tint)
                            } else {
                                Image(systemName: zone.icon)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(zone.tint)
                            }
                            Text(zone.title)
                                .font(.system(size: 13.5, weight: .bold, design: skin.glyphs == .celadon ? .serif : .rounded))
                                .foregroundStyle(Color.textPrimary.opacity(0.88))
                            Text("\(zone.items.count)")
                                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(zone.tint)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 1.5)
                                .background(zone.tint.opacity(colorScheme == .dark ? 0.22 : 0.13), in: Capsule())

                            // Subtle horizontal rule leading the eye to the collapse chevron
                            Rectangle()
                                .fill(zone.tint.opacity(colorScheme == .dark ? 0.22 : 0.16))
                                .frame(height: 1)

                            Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.textTertiary)
                        }
                        .padding(.horizontal, 2)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if !isCollapsed {
                        let wellShape = RoundedRectangle(cornerRadius: zoneCornerRadius, style: .continuous)
                        VStack(spacing: 0) {
                            ForEach(Array(zone.items.enumerated()), id: \.element.id) { idx, entry in
                                compactQueueRow(entry: entry, zone: zone)
                                if idx + 1 < zone.items.count {
                                    Divider()
                                        .overlay(zone.tint.opacity(colorScheme == .dark ? 0.18 : 0.12))
                                        .padding(.leading, 46)
                                        .padding(.trailing, 12)
                                }
                            }
                        }
                        .background(wellShape.fill(zoneWellFill(tint: zone.tint)))
                        .overlay(
                            wellShape.strokeBorder(zoneWellBorder(tint: zone.tint), lineWidth: isAngularSkin ? 1 : 0.85)
                        )
                    }
                }
            }
        }
    }

    private func compactQueueRow(entry: IndexedTask, zone: SubZone) -> some View {
        let task = entry.task
        let taskType = taskTypeCatalog.resolve(idRaw: task.taskTypeIdRaw, fallback: task.taskType)
        let accentColor: Color = {
            if let project = task.project {
                return Color.weekyiiEmphasis(hex: project.color)
            }
            if task.habit != nil {
                return Color.accentGreen
            }
            return taskType.color(in: skin)
        }()

        // Only show a trailing source pill when it adds real information not already stated by the zone header.
        let trailingBadge: (icon: String, text: String, color: Color)? = {
            if let project = task.project {
                return ("folder.fill", project.name, accentColor)
            }
            if let habit = task.habit, zone.id != "source-habit" {
                let sameAsTitle = habit.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(task.title.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
                let label = (habit.name.isEmpty || sameAsTitle)
                    ? String(localized: "queue.tag.habit", defaultValue: "习惯")
                    : habit.name
                return ("leaf.fill", label, Color.accentGreen)
            }
            if task.taskType == .ddl, zone.id != "quadrant-0", zone.id != "type-ddl" {
                return ("flame.fill", taskType.name, Color.taskDDL)
            }
            return nil
        }()

        return Button {
            onTapTask(task)
        } label: {
            HStack(alignment: task.taskDescription.isEmpty ? .center : .top, spacing: 10) {
                // Unified numbered accent badge (replaces separate vertical bar + floating number)
                Text("\(entry.queuePosition)")
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(accentColor)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: badgeCornerRadius, style: .continuous)
                            .fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: badgeCornerRadius, style: .continuous)
                            .strokeBorder(accentColor.opacity(colorScheme == .dark ? 0.36 : 0.24), lineWidth: 0.75)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .accessibilityIdentifier("draftTaskTitle_\(entry.queuePosition - 1)")

                    if !task.taskDescription.isEmpty {
                        Text(task.taskDescription)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    if let badge = trailingBadge {
                        HStack(spacing: 3.5) {
                            Image(systemName: badge.icon)
                                .font(.system(size: 9.5, weight: .bold))
                            Text(badge.text)
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                        }
                        .foregroundStyle(badge.color)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3.5)
                        .background(
                            badge.color.opacity(colorScheme == .dark ? 0.20 : 0.11),
                            in: Capsule()
                        )
                        .frame(maxWidth: 132, alignment: .trailing)
                    }

                    if !task.steps.isEmpty {
                        let done = task.steps.filter(\.isCompleted).count
                        Text("\(done)/\(task.steps.count)")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(done == task.steps.count ? Color.accentGreen : Color.textSecondary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(Color.textTertiary.opacity(0.12), in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canEdit)
        .accessibilityIdentifier("draftTaskButton_\(entry.queuePosition - 1)")
        .contextMenu {
            if let onPromoteToFocus {
                Button("移到专注", systemImage: "scope") {
                    onPromoteToFocus(task)
                }
            }
            if let onPostponeTask {
                Button("后移任务", systemImage: "calendar.badge.clock") {
                    onPostponeTask(task)
                }
            }
            if let onMoveToSuspendedBox {
                Button("移入悬置箱", systemImage: "hourglass") {
                    onMoveToSuspendedBox(task)
                }
            }
        }
    }

    private func celadonZoneGlyph(for zoneID: String) -> CeladonGlyph {
        switch zoneID {
        case "quadrant-0", "type-ddl": return .kilnEmber
        case "quadrant-1", "source-project": return .lotusBowl
        case "quadrant-3", "type-leisure", "source-habit": return .celadonMoon
        default: return .crackleLeaf
        }
    }
}
