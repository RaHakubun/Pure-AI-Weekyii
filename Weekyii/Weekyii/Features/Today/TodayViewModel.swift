import Foundation
import Observation
import SwiftData

@MainActor
enum QueueSortStrategy: String, CaseIterable, Identifiable, Sendable {
    case quadrant
    case bySource
    case byType
    case projectFirst
    case habitFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quadrant: return String(localized: "queue.sort.quadrant", defaultValue: "四象限（紧急 · 重要 · 日常 · 轻松）")
        case .byType: return String(localized: "queue.sort.by_type", defaultValue: "按任务类型归类")
        case .bySource: return String(localized: "queue.sort.by_source", defaultValue: "按来源归类（项目 · 习惯 · 常规）")
        case .projectFirst: return String(localized: "queue.sort.project_first", defaultValue: "项目优先")
        case .habitFirst: return String(localized: "queue.sort.habit_first", defaultValue: "习惯优先")
        }
    }

    var shortLabel: String {
        switch self {
        case .quadrant: return String(localized: "queue.sort.short.quadrant", defaultValue: "四象限")
        case .byType: return String(localized: "queue.sort.short.type", defaultValue: "按类型")
        case .bySource: return String(localized: "queue.sort.short.source", defaultValue: "按来源")
        case .projectFirst: return String(localized: "queue.sort.short.project", defaultValue: "项目优先")
        case .habitFirst: return String(localized: "queue.sort.short.habit", defaultValue: "习惯优先")
        }
    }

    var systemImage: String {
        switch self {
        case .quadrant: return "square.grid.2x2.fill"
        case .byType: return "tag.fill"
        case .bySource: return "square.stack.3d.up"
        case .projectFirst: return "folder.fill"
        case .habitFirst: return "leaf.fill"
        }
    }

    var next: QueueSortStrategy {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .quadrant }
        return all[(idx + 1) % all.count]
    }

    static func sorted(_ tasks: [TaskItem], by strategy: QueueSortStrategy) -> [TaskItem] {
        let indexed = Array(tasks.enumerated())
        let ordered = indexed.sorted { lhs, rhs in
            let lKey = sortRank(for: lhs.element, strategy: strategy)
            let rKey = sortRank(for: rhs.element, strategy: strategy)
            if lKey != rKey { return lKey < rKey }
            return lhs.offset < rhs.offset
        }
        return ordered.map(\.element)
    }

    static func needsReorder(_ tasks: [TaskItem], for strategy: QueueSortStrategy) -> Bool {
        guard tasks.count > 1 else { return false }
        let expected = sorted(tasks, by: strategy)
        return zip(tasks, expected).contains { $0.id != $1.id }
    }

    /// Maps any task into Q1..Q4 (0..3) without requiring manual importance/urgency toggles.
    static func quadrantIndex(for task: TaskItem) -> Int {
        if task.taskType == .ddl { return 0 } // Q1 紧急攻坚
        if task.project != nil || task.habit != nil { return 1 } // Q2 长期重要
        if task.taskType == .leisure { return 3 } // Q4 轻松收尾
        return 2 // Q3 日常事务
    }

    /// Strict 1-to-1 rank matching `QueueGroupedSectionList.subZones` so visual top-to-bottom
    /// order ALWAYS equals persisted `task.order` (and therefore the exact next Focus task).
    private static func sortRank(for task: TaskItem, strategy: QueueSortStrategy) -> Int {
        switch strategy {
        case .quadrant:
            return quadrantIndex(for: task)
        case .byType:
            switch task.taskType {
            case .ddl: return 0
            case .regular: return 1
            case .leisure: return 2
            }
        case .bySource:
            if task.project != nil { return 0 }
            if task.habit != nil { return 1 }
            return 2
        case .projectFirst:
            if task.project != nil {
                return task.taskType == .ddl ? 0 : 1
            }
            switch task.taskType {
            case .ddl: return 2
            case .regular: return 3
            case .leisure: return 4
            }
        case .habitFirst:
            if task.habit != nil && task.project == nil { return 0 }
            if task.project != nil { return 1 }
            return 2
        }
    }
}

@Observable
final class TodayViewModel {
    enum KillTimeChangeImpact: Equatable {
        case normal
        case immediateExpire(expiredCount: Int)
    }

    struct PostponePreview {
        let taskID: UUID
        let taskTitle: String
        let targetDate: Date
        let targetDayId: String
        let targetWeekId: String
        let requiresWeekCreation: Bool
    }

    struct PostponeResult {
        let targetDate: Date
        let createdWeek: Bool
    }

    private let modelContext: ModelContext
    private let timeProvider: TimeProviding
    private let notificationService: any NotificationScheduling
    private let appState: any AppStateStore
    private let userSettings: UserSettings
    private let randomMindStampProvider: () -> MindStampItem?
    private let taskPostponeService: TaskPostponeService
    private let taskMutationService: TaskMutationService
    private let liveActivityService: (any LiveActivityManaging)?
    var today: DayModel?
    var errorMessage: String?

    init(
        modelContext: ModelContext,
        timeProvider: TimeProviding,
        notificationService: any NotificationScheduling,
        appState: any AppStateStore,
        userSettings: UserSettings,
        liveActivityService: (any LiveActivityManaging)? = nil,
        randomMindStampProvider: (() -> MindStampItem?)? = nil
    ) {
        self.modelContext = modelContext
        self.timeProvider = timeProvider
        self.notificationService = notificationService
        self.appState = appState
        self.userSettings = userSettings
        self.liveActivityService = liveActivityService
        self.taskPostponeService = TaskPostponeService(modelContext: modelContext)
        self.taskMutationService = TaskMutationService(modelContext: modelContext)
        self.randomMindStampProvider = randomMindStampProvider ?? {
            let descriptor = FetchDescriptor<MindStampItem>()
            let stamps = (try? modelContext.fetch(descriptor)) ?? []
            return stamps.randomElement()
        }
    }

    func refresh() {
        errorMessage = nil
        ensurePresentWeek()
        guard let day = fetchOrCreateToday() else {
            today = nil
            errorMessage = String(localized: "error.day_not_found")
            return
        }
        today = day

        var shouldPersist = false

        if day.status == .draft || day.status == .execute {
            updateNotificationSchedule(for: day)
            shouldPersist = true
        }

        if shouldPersist {
            persistOrRecordError()
        }

        refreshWidgetSnapshot()
    }

    func seedDraftTasksForUITestsIfNeeded() {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestingSeedDraft") else { return }
        guard let day = fetchOrCreateToday() else { return }
        guard day.status == .draft || day.status == .empty else { return }

        if arguments.contains("-uiTestingKillTimeMidday") {
            day.killTimeHour = 20
            day.killTimeMinute = 0
        }

        let currentCount = day.sortedDraftTasks.count
        if currentCount >= 2 { return }

        let titles = ["Draft Task A", "Draft Task B"]
        for index in currentCount..<2 {
            do {
                try addTask(title: titles[index], type: .regular)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func seedFlexibleExecutionForUITestsIfNeeded() {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestingSeedFlexibleExecution") else { return }
        guard let day = fetchOrCreateToday() else { return }

        for task in day.tasks {
            modelContext.delete(task)
        }
        day.tasks.removeAll()

        let focusTask = TaskItem(
            title: "Flexible Focus Task",
            taskType: .regular,
            order: 1,
            zone: .focus
        )
        focusTask.startedAt = timeProvider.now
        focusTask.day = day

        let queueTask = TaskItem(
            title: "Flexible Queue Task",
            taskType: .regular,
            order: 2,
            zone: .frozen
        )
        queueTask.day = day

        day.tasks.append(contentsOf: [focusTask, queueTask])
        day.status = .execute
        day.initiatedAt = timeProvider.now
        day.closedAt = nil
        day.executionMode = .flexible
        day.isDraftZoneUnlocked = false
        day.expiredCount = 0

        do {
            try modelContext.save()
            syncToday()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func pickStartRitualStamp() -> MindStampItem? {
        randomMindStampProvider()
    }

    func addTask(title: String, description: String = "", type: TaskType, taskTypeIdRaw: String? = nil, steps: [TaskStep] = [], attachments: [TaskAttachment] = []) throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        guard day.status == .draft || day.status == .empty else { throw WeekyiiError.cannotEditStartedDay }

        let payload = TaskDraftPayload(
            title: title,
            description: description,
            type: type,
            taskTypeIdRaw: taskTypeIdRaw,
            steps: steps,
            attachments: attachments
        )
        _ = try taskMutationService.createTask(in: day, payload: payload, zone: .draft)
        try modelContext.save()
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func updateTask(_ task: TaskItem, title: String, description: String, type: TaskType, taskTypeIdRaw: String? = nil, steps: [TaskStep], attachments: [TaskAttachment]) throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        guard day.status == .draft else { throw WeekyiiError.cannotEditStartedDay }
        let payload = TaskDraftPayload(
            title: title,
            description: description,
            type: type,
            taskTypeIdRaw: taskTypeIdRaw,
            steps: steps,
            attachments: attachments
        )
        try taskMutationService.updateTask(task, payload: payload)
        try modelContext.save()
        syncToday()
    }

    func deleteTasks(at offsets: IndexSet) throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        guard day.status == .draft else { throw WeekyiiError.cannotEditStartedDay }
        _ = try taskMutationService.deleteDraftTasks(in: day, at: offsets)
        try modelContext.save()
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func moveDraftTasks(from source: IndexSet, to destination: Int) throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        guard day.status == .draft else { throw WeekyiiError.cannotEditStartedDay }
        try taskMutationService.moveDraftTasks(in: day, from: source, to: destination)
        try modelContext.save()
        syncToday()
    }

    func startDay() throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        if day.status == .execute {
            // An automatic start may finish while the manual confirmation sheet is open.
            // Treat that stale confirmation as already handled.
            syncToday()
            return
        }

        try DayStartService(modelContext: modelContext, appState: appState)
            .start(day: day, at: timeProvider.now, executionMode: userSettings.effectiveDefaultExecutionMode)
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func doneFocus() throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        guard day.status == .execute else { throw WeekyiiError.cannotEditStartedDay }
        guard let focusTask = day.focusTask else { return }

        let now = timeProvider.now
        let completedCount = day.completedTasks.count
        focusTask.zone = .complete
        focusTask.endedAt = now
        focusTask.completedOrder = completedCount + 1
        HabitRecordService.stageCompletion(for: focusTask, at: now)

        if let next = day.frozenTasks.first {
            next.zone = .focus
            // A task promoted after a swap already carries the moment it first
            // became the focus. Overwriting it would restart the measurement and
            // lose the earlier stretch, so only a fresh task gets a new start.
            if next.startedAt == nil {
                next.startedAt = now
            }
            // Renumber the promoted focus and the remaining queue to 1, 2, 3…
            // so a later queue reorder (which starts at 2) cannot collide with it.
            next.order = 1
            taskMutationService.normalizeOrder(in: day, zone: .frozen)
        } else {
            day.isDraftZoneUnlocked = false
            day.status = .completed
            day.closedAt = now
        }

        try modelContext.save()
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func setDraftZoneUnlocked(_ isUnlocked: Bool) throws {
        let day = try resolveFlexibleExecutionDay()
        day.isDraftZoneUnlocked = isUnlocked
        try modelContext.save()
        syncToday()
    }

    func addExecutionTask(
        title: String,
        description: String = "",
        type: TaskType,
        taskTypeIdRaw: String? = nil,
        steps: [TaskStep] = [],
        attachments: [TaskAttachment] = [],
        promoteImmediately: Bool = false
    ) throws {
        let day = try resolveUnlockedFlexibleExecutionDay()
        let payload = TaskDraftPayload(
            title: title,
            description: description,
            type: type,
            taskTypeIdRaw: taskTypeIdRaw,
            steps: steps,
            attachments: attachments
        )
        let created = try taskMutationService.createTask(in: day, payload: payload, zone: .frozen)
        if promoteImmediately {
            promoteFrozenTaskToFocus(created, in: day)
        } else {
            taskMutationService.normalizeOrder(in: day, zone: .frozen)
        }
        try modelContext.save()
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func updateExecutionTask(
        _ task: TaskItem,
        title: String,
        description: String,
        type: TaskType,
        taskTypeIdRaw: String? = nil,
        steps: [TaskStep],
        attachments: [TaskAttachment]
    ) throws {
        let day = try resolveUnlockedFlexibleExecutionDay()
        guard task.zone == .frozen,
              day.tasks.contains(where: { $0.id == task.id }) else {
            throw WeekyiiError.cannotEditStartedDay
        }
        let payload = TaskDraftPayload(
            title: title,
            description: description,
            type: type,
            taskTypeIdRaw: taskTypeIdRaw,
            steps: steps,
            attachments: attachments
        )
        try taskMutationService.updateTask(task, payload: payload)
        try modelContext.save()
        syncToday()
    }

    func deleteExecutionTasks(at offsets: IndexSet) throws {
        let day = try resolveUnlockedFlexibleExecutionDay()
        _ = try taskMutationService.deleteTasks(in: day, zone: .frozen, at: offsets)
        try modelContext.save()
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func moveExecutionTasks(from source: IndexSet, to destination: Int) throws {
        let day = try resolveUnlockedFlexibleExecutionDay()
        try taskMutationService.moveTasks(in: day, zone: .frozen, from: source, to: destination)
        try modelContext.save()
        syncToday()
    }

    /// Reshuffles the pending queue in BOTH draft and execution states — including
    /// strict mode — so the next task entering Focus always follows the current queue order.
    func reshuffleQueue(using strategy: QueueSortStrategy) throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }

        switch day.status {
        case .draft, .empty:
            let reordered = QueueSortStrategy.sorted(day.sortedDraftTasks, by: strategy)
            for (index, task) in reordered.enumerated() {
                task.order = index + 1
            }
        case .execute:
            let reordered = QueueSortStrategy.sorted(day.frozenTasks, by: strategy)
            let maxOccupiedOrder = max(
                day.focusTask?.order ?? 0,
                day.completedTasks.map(\.order).max() ?? 0
            )
            let baseOrder = maxOccupiedOrder + 1
            for (index, task) in reordered.enumerated() {
                task.order = baseOrder + index
            }
        case .completed, .expired:
            return
        }

        try modelContext.save()
        syncToday()
    }

    func exchangeFocusWithFirstDraft() throws {
        let day = try resolveUnlockedFlexibleExecutionDay()
        guard let currentFocus = day.focusTask else { throw WeekyiiError.taskNotFound(UUID()) }
        guard let nextFocus = day.frozenTasks.first else { throw WeekyiiError.executionQueueEmpty }

        let remainingFrozen = day.frozenTasks.dropFirst()
        // `startedAt` survives the swap on purpose. The day's focus duration is
        // measured as `endedAt - startedAt` (see `PastAnalyticsService`), so
        // clearing it here erased every minute the user had already spent on the
        // task. Keeping it means the stretch spent waiting in the queue is counted
        // as focus time as well — the trade we accepted in exchange for not
        // adding a persisted accumulator to the schema.
        currentFocus.zone = .frozen
        currentFocus.endedAt = nil
        currentFocus.completedOrder = 0

        nextFocus.zone = .focus
        if nextFocus.startedAt == nil {
            nextFocus.startedAt = timeProvider.now
        }
        nextFocus.endedAt = nil
        nextFocus.completedOrder = 0
        nextFocus.order = 1

        currentFocus.order = 2
        for (index, task) in remainingFrozen.enumerated() {
            task.order = index + 3
        }

        try modelContext.save()
        syncToday()
    }

    /// Promotes any queued task directly into the focus seat, sliding the current
    /// focus task to the head of the queue (`order = 2`) while preserving both
    /// tasks' `startedAt` timestamps.
    func promoteExecutionTaskToFocus(_ task: TaskItem) throws {
        let day = try resolveUnlockedFlexibleExecutionDay()
        guard task.zone == .frozen,
              day.tasks.contains(where: { $0.id == task.id }) else {
            throw WeekyiiError.taskNotFound(task.id)
        }

        promoteFrozenTaskToFocus(task, in: day)
        try modelContext.save()
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    private func promoteFrozenTaskToFocus(_ nextFocus: TaskItem, in day: DayModel) {
        let currentFocus = day.focusTask
        let remainingFrozen = day.frozenTasks.filter { $0.id != nextFocus.id }

        if let currentFocus {
            currentFocus.zone = .frozen
            currentFocus.endedAt = nil
            currentFocus.completedOrder = 0
        }

        nextFocus.zone = .focus
        if nextFocus.startedAt == nil {
            nextFocus.startedAt = timeProvider.now
        }
        nextFocus.endedAt = nil
        nextFocus.completedOrder = 0
        nextFocus.order = 1

        var nextOrder = 2
        if let currentFocus {
            currentFocus.order = nextOrder
            nextOrder += 1
        }
        for queued in remainingFrozen {
            queued.order = nextOrder
            nextOrder += 1
        }
    }

    /// Toggles a step directly from the flexible-mode focus card.
    func toggleFocusStep(_ step: TaskStep) throws {
        let day = try resolveFlexibleExecutionDay()
        guard let focusTask = day.focusTask,
              focusTask.steps.contains(where: { $0.id == step.id }) else {
            return
        }
        step.isCompleted.toggle()
        try modelContext.save()
        syncToday()
    }

    /// Admission rule for moving an executing task into the Suspended Box:
    /// only unbound tasks (no habit and no project) are eligible.
    static func isEligibleForSuspendedBox(_ task: TaskItem) -> Bool {
        task.habit == nil && task.project == nil
    }

    func suspendedTaskCount() -> Int {
        let descriptor = FetchDescriptor<SuspendedTaskItem>()
        return (try? modelContext.fetchCount(descriptor)) ?? 0
    }

    /// Moves a flexible-mode focus or unlocked-queue task into the Suspended Box
    /// with an explicit decision countdown (`1...120` days).
    func moveTaskToSuspendedBox(_ task: TaskItem, countdownDays: Int) throws {
        let day = try resolveFlexibleExecutionDay()
        guard day.tasks.contains(where: { $0.id == task.id }) else {
            throw WeekyiiError.taskNotFound(task.id)
        }
        guard Self.isEligibleForSuspendedBox(task) else {
            throw WeekyiiError.cannotEditStartedDay
        }
        guard (1...120).contains(countdownDays) else {
            throw WeekyiiError.dateFormatInvalid
        }
        if task.zone == .frozen {
            guard day.isDraftZoneUnlocked else {
                throw WeekyiiError.draftZoneLocked
            }
        } else if task.zone != .focus {
            throw WeekyiiError.cannotEditStartedDay
        }

        let now = timeProvider.now
        let removedZone = task.zone
        let calendar = Calendar(identifier: .iso8601)
        let deadlineStart = calendar.date(
            byAdding: .day,
            value: countdownDays,
            to: calendar.startOfDay(for: now)
        ) ?? now
        let deadline = calendar.date(
            byAdding: DateComponents(day: 1, second: -1),
            to: deadlineStart
        ) ?? deadlineStart

        let suspended = SuspendedTaskItem(
            title: task.title.trimmingCharacters(in: .whitespacesAndNewlines),
            taskDescription: task.taskDescription.trimmingCharacters(in: .whitespacesAndNewlines),
            taskType: task.taskType,
            createdAt: now,
            decisionDeadline: deadline,
            preferredCountdownDays: countdownDays
        )
        suspended.taskTypeIdRaw = task.taskTypeIdRaw
        let copiedSteps = TaskResourceIdentity.stepCopies(from: task.steps)
        for step in copiedSteps {
            step.suspendedTask = suspended
        }
        suspended.steps = copiedSteps
        let copiedAttachments = task.attachments.map { item in
            let copy = TaskAttachment(data: item.data, fileName: item.fileName, fileType: item.fileType)
            copy.suspendedTask = suspended
            return copy
        }
        suspended.attachments = copiedAttachments

        modelContext.insert(suspended)
        day.tasks.removeAll { $0.id == task.id }
        modelContext.delete(task)

        if removedZone == .focus {
            if let nextFocus = day.frozenTasks.first {
                nextFocus.zone = .focus
                if nextFocus.startedAt == nil {
                    nextFocus.startedAt = now
                }
                nextFocus.order = 1
                taskMutationService.normalizeOrder(in: day, zone: .frozen)
            } else {
                day.isDraftZoneUnlocked = false
                day.status = .completed
                day.closedAt = now
            }
        } else {
            taskMutationService.normalizeOrder(in: day, zone: .frozen)
        }

        try modelContext.save()
        notificationService.scheduleSuspendedTaskNotifications(for: suspended)
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func evaluateKillTimeChangeImpact(
        hour: Int,
        minute: Int,
        expectedDayId: String,
        expectedHour: Int,
        expectedMinute: Int
    ) throws -> KillTimeChangeImpact {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        try validateKillTimeEditSnapshot(
            for: day,
            expectedDayId: expectedDayId,
            expectedHour: expectedHour,
            expectedMinute: expectedMinute
        )
        guard day.status == .draft || day.status == .execute else { throw WeekyiiError.cannotEditStartedDay }
        try validateKillTime(hour: hour, minute: minute, for: day)

        if willExpireImmediately(day: day, hour: hour, minute: minute) {
            return .immediateExpire(expiredCount: expiredCountForImmediateExpire(day: day))
        }
        return .normal
    }

    func changeKillTime(
        hour: Int,
        minute: Int,
        expectedDayId: String,
        expectedHour: Int,
        expectedMinute: Int,
        allowImmediateExpire: Bool,
        confirmedExpiredCount: Int?
    ) throws {
        guard let day = resolveToday() else { throw WeekyiiError.dayNotFound(timeProvider.today.dayId) }
        try validateKillTimeEditSnapshot(
            for: day,
            expectedDayId: expectedDayId,
            expectedHour: expectedHour,
            expectedMinute: expectedMinute
        )
        guard day.status == .draft || day.status == .execute else { throw WeekyiiError.cannotEditStartedDay }
        try validateKillTime(hour: hour, minute: minute, for: day)

        if willExpireImmediately(day: day, hour: hour, minute: minute) {
            let currentExpiredCount = expiredCountForImmediateExpire(day: day)
            guard allowImmediateExpire else {
                throw WeekyiiError.killTimeImmediateExpireConfirmationRequired(
                    expiredCount: currentExpiredCount
                )
            }
            guard confirmedExpiredCount == currentExpiredCount else {
                throw WeekyiiError.killTimeImmediateExpireImpactChanged(expiredCount: currentExpiredCount)
            }
            day.killTimeHour = hour
            day.killTimeMinute = minute
            day.followsDefaultKillTime = false
            expire(
                day: day,
                expiredCount: currentExpiredCount,
                cancelNotifications: false
            )
            try modelContext.save()
            reconcileNotificationsAfterMutation(for: day)
            syncToday()
            return
        }

        day.killTimeHour = hour
        day.killTimeMinute = minute
        day.followsDefaultKillTime = false
        try modelContext.save()
        reconcileNotificationsAfterMutation(for: day)
        syncToday()
    }

    func previewPostpone(taskID: UUID, taskTitle: String, targetDate: Date) throws -> PostponePreview {
        let preview = try taskPostponeService.preview(taskID: taskID, targetDate: targetDate, today: timeProvider.today)
        return PostponePreview(
            taskID: preview.taskID,
            taskTitle: taskTitle,
            targetDate: preview.targetDate,
            targetDayId: preview.targetDayId,
            targetWeekId: preview.targetWeekId,
            requiresWeekCreation: preview.requiresWeekCreation
        )
    }

    func commitPostpone(_ preview: PostponePreview, allowWeekCreation: Bool) throws -> PostponeResult {
        let internalPreview = TaskPostponeService.Preview(
            taskID: preview.taskID,
            targetDate: preview.targetDate,
            targetDayId: preview.targetDayId,
            targetWeekId: preview.targetWeekId,
            requiresWeekCreation: preview.requiresWeekCreation
        )
        let execution = try taskPostponeService.execute(
            preview: internalPreview,
            allowCreateWeek: allowWeekCreation,
            today: timeProvider.today,
            now: timeProvider.now
        )

        try modelContext.save()
        if let sourceDay = fetchDay(by: execution.sourceDayId) {
            reconcileNotificationsAfterMutation(for: sourceDay)
        }
        if let targetDay = fetchDay(by: execution.targetDayId) {
            reconcileNotificationsAfterMutation(for: targetDay)
        }
        syncToday()
        return PostponeResult(targetDate: execution.targetDate, createdWeek: execution.createdWeek)
    }

    private func killDate(for day: DayModel) -> Date? {
        KillTimeDeadline.date(for: day.date, hour: day.killTimeHour, minute: day.killTimeMinute)
    }

    private func validateKillTime(hour: Int, minute: Int, for day: DayModel) throws {
        guard (0...23).contains(hour), (0...59).contains(minute) else {
            throw WeekyiiError.dateFormatInvalid
        }
        guard KillTimeDeadline.date(for: day.date, hour: hour, minute: minute) != nil else {
            throw WeekyiiError.killTimeDeadlineUnavailable
        }
    }

    private func willExpireImmediately(day: DayModel, hour: Int, minute: Int) -> Bool {
        guard day.status == .draft || day.status == .execute else { return false }
        guard let newKillDate = KillTimeDeadline.date(for: day.date, hour: hour, minute: minute) else { return false }
        return timeProvider.now >= newKillDate
    }

    private func validateKillTimeEditSnapshot(
        for day: DayModel,
        expectedDayId: String,
        expectedHour: Int,
        expectedMinute: Int
    ) throws {
        guard day.dayId == expectedDayId,
              day.killTimeHour == expectedHour,
              day.killTimeMinute == expectedMinute else {
            throw WeekyiiError.killTimePreviewOutdated
        }
    }

    private func expiredCountForImmediateExpire(day: DayModel) -> Int {
        day.status == .draft ? 0 : (day.focusTaskCount + day.frozenTasks.count)
    }

    private func expire(day: DayModel, expiredCount: Int, cancelNotifications: Bool = true) {
        day.status = .expired
        day.expiredCount = expiredCount
        day.isDraftZoneUnlocked = false
        if cancelNotifications {
            notificationService.cancelKillTimeNotification(for: day)
        }
    }

    private func renumberDraftTasks(for day: DayModel) {
        let sorted = day.sortedDraftTasks
        for (index, task) in sorted.enumerated() {
            task.order = index + 1
        }
    }

    // Currently unreferenced — kept delegating to `TaskResourceIdentity` rather
    // than deleted so wiring it up later cannot reintroduce identity churn.
    private func replaceSteps(for task: TaskItem, with steps: [TaskStep]) {
        TaskResourceIdentity.reconcileSteps(on: task, with: steps, in: modelContext)
    }

    private func fetchDay(by dayId: String) -> DayModel? {
        let descriptor = FetchDescriptor<DayModel>(predicate: #Predicate { $0.dayId == dayId })
        return try? modelContext.fetch(descriptor).first
    }

    private func fetchOrCreateToday() -> DayModel? {
        let dayId = timeProvider.today.dayId
        return fetchDay(by: dayId) ?? createMissingDay(for: timeProvider.today)
    }

    private func resolveToday() -> DayModel? {
        let currentDayId = timeProvider.today.dayId
        if let today, today.dayId == currentDayId {
            return today
        }
        let resolved = fetchOrCreateToday()
        self.today = resolved
        return resolved
    }

    private func resolveFlexibleExecutionDay() throws -> DayModel {
        guard let day = resolveToday() else {
            throw WeekyiiError.dayNotFound(timeProvider.today.dayId)
        }
        guard day.status == .execute else { throw WeekyiiError.cannotEditStartedDay }
        guard day.executionMode == .flexible else { throw WeekyiiError.flexibleModeRequired }
        return day
    }

    private func resolveUnlockedFlexibleExecutionDay() throws -> DayModel {
        let day = try resolveFlexibleExecutionDay()
        guard day.isDraftZoneUnlocked else { throw WeekyiiError.draftZoneLocked }
        return day
    }

    private func ensurePresentWeek() {
        let currentWeekId = timeProvider.currentWeekId
        let descriptor = FetchDescriptor<WeekModel>()
        let allWeeks = (try? modelContext.fetch(descriptor)) ?? []
        let presentWeeks = allWeeks.filter { $0.status == .present }

        if let currentPresent = presentWeeks.first(where: { $0.weekId == currentWeekId }) {
            var changed = false
            for extra in presentWeeks where extra.id != currentPresent.id {
                extra.status = .past
                changed = true
            }
            if changed {
                persistOrRecordError()
            }
            return
        }

        if let existingCurrent = allWeeks.first(where: { $0.weekId == currentWeekId }) {
            existingCurrent.status = .present
            for week in presentWeeks where week.id != existingCurrent.id {
                week.status = .past
            }
            persistOrRecordError()
            return
        }

        for week in presentWeeks {
            week.status = .past
        }
        do {
            let resolution = try WeekDataStore(modelContext: modelContext)
                .resolveWeek(containing: timeProvider.today, status: .present)
            resolution.week.status = .present
            persistOrRecordError()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createMissingDay(for date: Date) -> DayModel? {
        // Locate present week; if absent, bail (caller already called ensurePresentWeek)
        let descriptor = FetchDescriptor<WeekModel>()
        let weeks = (try? modelContext.fetch(descriptor)) ?? []
        let targetWeek = weeks.first(where: { $0.status == .present && $0.weekId == date.weekId })
            ?? weeks.first(where: { $0.status == .present })
        guard let week = targetWeek else { return nil }
        let day = DayModel(dayId: date.dayId, date: date, status: .empty)
        week.days.append(day)
        persistOrRecordError()
        return day
    }

    private func persistOrRecordError() {
        do {
            try modelContext.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func reconcileNotificationsAfterMutation(for day: DayModel, clearDelivered: Bool = true) {
        updateNotificationSchedule(for: day, expireIfNeeded: false)
        if clearDelivered {
            notificationService.removeDeliveredKillTimeNotifications(for: day)
        }
    }

    private func updateNotificationSchedule(for day: DayModel, expireIfNeeded: Bool = true) {
        guard day.dayId == timeProvider.today.dayId else {
            notificationService.cancelKillTimeNotification(for: day)
            return
        }

        guard day.status == .draft || day.status == .execute else {
            notificationService.cancelKillTimeNotification(for: day)
            return
        }

        guard let killDate = killDate(for: day) else { return }
        if timeProvider.now >= killDate {
            if expireIfNeeded {
                let expiredCount = day.status == .draft ? 0 : (day.focusTaskCount + day.frozenTasks.count)
                expire(day: day, expiredCount: expiredCount)
            } else {
                notificationService.cancelKillTimeNotification(for: day)
            }
            return
        }

        notificationService.scheduleKillTimeNotification(
            for: day,
            reminderMinutes: userSettings.killTimeReminderMinutes,
            fixedReminder: userSettings.fixedReminderEnabled
                ? DateComponents(hour: userSettings.fixedReminderHour, minute: userSettings.fixedReminderMinute)
                : nil
        )
    }

    private func syncToday() {
        today = fetchDay(by: timeProvider.today.dayId)
        refreshWidgetSnapshot()
        liveActivityService?.reconcile(
            modelContext: modelContext,
            now: timeProvider.now,
            selectedThemeRaw: userSettings.selectedThemeRaw,
            appearanceModeRaw: userSettings.appearanceModeRaw,
            premiumThemeUnlocked: userSettings.premiumThemeUnlocked
        )
    }

    private func refreshWidgetSnapshot() {
        WidgetSnapshotComposer.syncFromModelContext(
            modelContext: modelContext,
            now: timeProvider.now,
            todayDate: timeProvider.today,
            selectedThemeRaw: userSettings.selectedThemeRaw,
            appearanceModeRaw: userSettings.appearanceModeRaw,
            premiumThemeUnlocked: userSettings.premiumThemeUnlocked
        )
    }

}

private extension DayModel {
    var focusTaskCount: Int { focusTask == nil ? 0 : 1 }
}
