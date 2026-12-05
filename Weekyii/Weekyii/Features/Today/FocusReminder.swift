import AVFoundation
import Foundation
import Observation

// MARK: - Ladder

/// The minutes the reminder dial offers.
///
/// The reminder is a nudge, not a record: it never moves a task between zones and
/// never feeds the focus-duration statistic. Today's deadline is the hard ceiling,
/// so the ladder is always clipped to what is left of the day.
enum FocusReminderLadder {
    /// Shortest first, so the dial reads left-to-right like a ruler.
    static let standard = [5, 10, 15, 20, 25, 30, 45, 60]

    static let minMinutes = 1
    static let maxMinutes = 60

    /// Used when the user has never picked a value.
    static let fallbackMinutes = 25

    /// Upper bound for the stepless slider given what remains before today's deadline.
    static func upperBound(capMinutes: Int) -> Int {
        guard capMinutes > 0 else { return 0 }
        return min(maxMinutes, capMinutes)
    }

    /// Clamps any stepless duration into `1...upperBound(capMinutes:)`, or returns `nil`
    /// when today's deadline has already been reached.
    static func clampedMinutes(_ minutes: Int, capMinutes: Int) -> Int? {
        let upper = upperBound(capMinutes: capMinutes)
        guard upper > 0 else { return nil }
        return min(max(minutes, minMinutes), upper)
    }

    /// Rungs that still fit before the deadline.
    ///
    /// When less than the shortest rung remains, the remaining time becomes the
    /// only rung and the dial collapses to a single position. When the remainder
    /// falls between two rungs, it is appended so the user can still spend the
    /// whole day instead of being rounded down.
    static func options(capMinutes: Int) -> [Int] {
        guard capMinutes > 0 else { return [] }
        guard let shortest = standard.first, capMinutes >= shortest else {
            return [capMinutes]
        }
        var rungs = standard.filter { $0 <= capMinutes }
        // Only when the remainder falls between two rungs: the day is the ceiling,
        // so the user has to be able to spend exactly what is left instead of
        // being rounded down. Past the longest rung there is nothing to add.
        if let longest = standard.last, capMinutes < longest, rungs.last != capMinutes {
            rungs.append(capMinutes)
        }
        return rungs
    }

    /// Snaps a preferred duration to the largest rung that still fits, falling back
    /// to the shortest available rung when the preference is below the floor.
    static func snappedSelection(for minutes: Int, in options: [Int]) -> Int? {
        options.last(where: { $0 <= minutes }) ?? options.first
    }
}

// MARK: - Timing

/// The reminder's whole state, as a value.
///
/// Kept separate from the engine so the arithmetic can be exercised without
/// touching storage or SwiftUI. Holding this in an observed reference type
/// crashed on deallocation under the simulator's back-deployed concurrency
/// runtime, and there is no reason for the arithmetic to live in one anyway.
struct FocusReminderTiming: Equatable {
    var minutes: Int
    var startedAt: Date?
    var endsAt: Date?
    var taskId: UUID?
    var hasFired = false

    var isArmed: Bool { endsAt != nil }

    init(minutes: Int = FocusReminderLadder.fallbackMinutes) {
        self.minutes = minutes
    }

    /// Arms the reminder for `task`, starting now.
    mutating func arm(for task: UUID, at now: Date) {
        taskId = task
        startedAt = now
        endsAt = now.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        hasFired = false
    }

    mutating func disarm() {
        startedAt = nil
        endsAt = nil
        taskId = nil
        hasFired = false
    }

    /// Moves the dial. A running reminder keeps its original start, so picking a
    /// longer rung extends the same stretch rather than restarting it.
    mutating func retune(to newMinutes: Int, at now: Date) {
        minutes = max(1, newMinutes)
        guard let startedAt else { return }
        endsAt = startedAt.addingTimeInterval(TimeInterval(minutes * 60))
        if let endsAt, endsAt <= now {
            // Dragged below the elapsed time: let the next tick ring immediately.
            hasFired = false
        }
    }

    /// Drops an arming whose deadline already passed while the app was not
    /// running or in the background (`!hasFired`). Once the reminder has already
    /// fired in this session (`hasFired == true`), it stays on the "time's up"
    /// screen across tab switches until the user restarts or dismisses it.
    mutating func discardIfStale(at now: Date) {
        guard !hasFired, let endsAt, endsAt <= now else { return }
        disarm()
    }

    /// Pulls an armed reminder back when today's deadline moves earlier, so the
    /// countdown never runs past `killTime`.
    mutating func clampToDeadline(_ deadline: Date, at now: Date) {
        guard let startedAt, let endsAt, endsAt > deadline else { return }
        if deadline <= now {
            disarm()
            return
        }
        self.endsAt = deadline
        minutes = max(1, Int((deadline.timeIntervalSince(startedAt) / 60).rounded(.down)))
    }

    /// True exactly once per arming, when the deadline has passed.
    mutating func consumeChime(at now: Date) -> Bool {
        guard !hasFired, let endsAt, endsAt <= now else { return false }
        hasFired = true
        return true
    }
}

// MARK: - Engine

/// Persists one reminder and republishes it to SwiftUI.
///
/// Deliberately kept out of the SwiftData model: nothing here is business data, so
/// it neither syncs nor survives an archive restore. It does survive a relaunch
/// through `UserDefaults`, because a reminder that silently vanished when the app
/// was killed would be worse than no reminder at all.
@MainActor
@Observable
final class FocusReminderEngine {
    static let shared = FocusReminderEngine()

    private enum Key {
        static let startedAt = "focusReminderStartedAt"
        static let endsAt = "focusReminderEndsAt"
        static let taskId = "focusReminderTaskId"
        static let taskTitle = "focusReminderTaskTitle"
        /// The duration the slider was last left on. Deliberately separate from
        /// `UserSettings.focusReminderMinutes`: sliding is a per-task decision and
        /// must not rewrite the user's configured default.
        static let lastRung = "focusReminderLastRung"
    }

    private let defaults: UserDefaults
    private var storedTaskTitle: String?
    private var timing: FocusReminderTiming {
        didSet { persist() }
    }

    var minutes: Int { timing.minutes }
    var startedAt: Date? { timing.startedAt }
    var endsAt: Date? { timing.endsAt }
    var taskId: UUID? { timing.taskId }
    var hasFired: Bool { timing.hasFired }
    var isArmed: Bool { timing.isArmed }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let configuredDefault = defaults.object(forKey: "focusReminderMinutes") as? Int
            ?? FocusReminderLadder.fallbackMinutes
        var restored = FocusReminderTiming(
            minutes: defaults.object(forKey: Key.lastRung) as? Int
                ?? configuredDefault
        )
        let storedEnd = defaults.object(forKey: Key.endsAt) as? Double
        let storedStart = defaults.object(forKey: Key.startedAt) as? Double
        let storedTask = defaults.string(forKey: Key.taskId).flatMap(UUID.init(uuidString:))
        if let storedEnd, let storedStart, let storedTask {
            restored.endsAt = Date(timeIntervalSince1970: storedEnd)
            restored.startedAt = Date(timeIntervalSince1970: storedStart)
            restored.taskId = storedTask
            self.storedTaskTitle = defaults.string(forKey: Key.taskTitle)
        }
        self.timing = restored
    }

    func discardIfStale(now: Date) {
        let wasArmed = timing.isArmed
        timing.discardIfStale(at: now)
        if wasArmed && !timing.isArmed {
            storedTaskTitle = nil
            NotificationService.shared.cancelFocusReminderNotification()
            TodayLiveActivityService.shared.syncFocusReminder(startedAt: nil, endsAt: nil)
        }
    }

    func arm(for task: UUID, taskTitle: String = "", now: Date) {
        storedTaskTitle = taskTitle
        timing.arm(for: task, at: now)
        if let endsAt = timing.endsAt {
            NotificationService.shared.scheduleFocusReminderNotification(
                fireDate: endsAt,
                taskTitle: taskTitle
            )
            TodayLiveActivityService.shared.syncFocusReminder(
                startedAt: timing.startedAt,
                endsAt: endsAt
            )
        }
    }

    func disarm() {
        storedTaskTitle = nil
        timing.disarm()
        NotificationService.shared.cancelFocusReminderNotification()
        TodayLiveActivityService.shared.syncFocusReminder(startedAt: nil, endsAt: nil)
    }

    func retune(to newMinutes: Int, now: Date) {
        timing.retune(to: newMinutes, at: now)
    }

    func shouldChime(at now: Date) -> Bool {
        let fired = timing.consumeChime(at: now)
        if fired {
            TodayLiveActivityService.shared.syncFocusReminder(startedAt: nil, endsAt: nil)
        }
        return fired
    }

    func clampToDeadline(_ deadline: Date, now: Date) {
        let previousEnd = timing.endsAt
        timing.clampToDeadline(deadline, at: now)
        if !timing.isArmed {
            storedTaskTitle = nil
            NotificationService.shared.cancelFocusReminderNotification()
            TodayLiveActivityService.shared.syncFocusReminder(startedAt: nil, endsAt: nil)
        } else if let newEnd = timing.endsAt, newEnd != previousEnd {
            NotificationService.shared.scheduleFocusReminderNotification(
                fireDate: newEnd,
                taskTitle: storedTaskTitle ?? ""
            )
            TodayLiveActivityService.shared.syncFocusReminder(
                startedAt: timing.startedAt,
                endsAt: newEnd
            )
        }
    }

    /// The deadline moved past today's cutoff. The reminder stops without chiming:
    /// the day itself is being settled, and a chime there would be noise on top of
    /// the kill-time reminder that already owns that moment.
    func expireWithDay() {
        storedTaskTitle = nil
        timing.disarm()
        NotificationService.shared.cancelFocusReminderNotification()
        TodayLiveActivityService.shared.syncFocusReminder(startedAt: nil, endsAt: nil)
    }

    // MARK: Storage

    private func persist() {
        if let startedAt = timing.startedAt {
            defaults.set(startedAt.timeIntervalSince1970, forKey: Key.startedAt)
        } else {
            defaults.removeObject(forKey: Key.startedAt)
        }
        if let endsAt = timing.endsAt {
            defaults.set(endsAt.timeIntervalSince1970, forKey: Key.endsAt)
        } else {
            defaults.removeObject(forKey: Key.endsAt)
        }
        if let taskId = timing.taskId {
            defaults.set(taskId.uuidString, forKey: Key.taskId)
        } else {
            defaults.removeObject(forKey: Key.taskId)
        }
        if let storedTaskTitle, timing.isArmed {
            defaults.set(storedTaskTitle, forKey: Key.taskTitle)
        } else {
            defaults.removeObject(forKey: Key.taskTitle)
        }
        defaults.set(timing.minutes, forKey: Key.lastRung)
    }
}

// MARK: - Sound

/// Runtime-synthesised chime options for the focus reminder.
enum FocusReminderSound: String, CaseIterable, Identifiable, Codable {
    case bell
    case marimba
    case chime
    case zen
    case pulse

    var id: String { rawValue }

    static let defaultSound: FocusReminderSound = .bell

    var displayName: String {
        switch self {
        case .bell:
            return String(localized: "focus.reminder.sound.bell", defaultValue: "清脆铜铃")
        case .marimba:
            return String(localized: "focus.reminder.sound.marimba", defaultValue: "木琴双音")
        case .chime:
            return String(localized: "focus.reminder.sound.chime", defaultValue: "风铃三和弦")
        case .zen:
            return String(localized: "focus.reminder.sound.zen", defaultValue: "禅意颂钵")
        case .pulse:
            return String(localized: "focus.reminder.sound.pulse", defaultValue: "轻快提示音")
        }
    }
}

// MARK: - Chime

/// Runtime-synthesised chimes for the focus reminder.
///
/// The project ships no audio assets, and a system sound would be silenced by the
/// ring/silent switch — unacceptable for something whose only job is to be heard.
/// `.playback` keeps it audible on silent, `.mixWithOthers` leaves whatever the
/// user is listening to untouched.
@MainActor
enum FocusChime {
    private static let engine = AVAudioEngine()
    private static let player = AVAudioPlayerNode()

    static func play(sound: FocusReminderSound = .bell) {
        guard prepare(), let buffer = makeBuffer(for: sound) else { return }
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.play()
    }

    private static func prepare() -> Bool {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if player.engine == nil {
                engine.attach(player)
                let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
                engine.connect(player, to: engine.mainMixerNode, format: format)
            }
            if !engine.isRunning {
                try engine.start()
            }
            return true
        } catch {
            // A failed audio session must never take the page down with it.
            return false
        }
    }

    private static let sampleRate = 44_100.0

    private struct Tone {
        let startTime: Double
        let attack: Double
        let decay: Double
        let partials: [(frequency: Double, gain: Double)]
    }

    private static func makeBuffer(for sound: FocusReminderSound) -> AVAudioPCMBuffer? {
        let duration: Double
        let tones: [Tone]

        switch sound {
        case .bell:
            duration = 0.95
            tones = [
                Tone(startTime: 0.0, attack: 0.012, decay: 4.6, partials: [
                    (880, 0.55), (1320, 0.26), (1760, 0.11)
                ])
            ]
        case .marimba:
            duration = 0.85
            tones = [
                Tone(startTime: 0.0, attack: 0.006, decay: 8.5, partials: [
                    (523.25, 0.65), (2093.0, 0.14)
                ]),
                Tone(startTime: 0.16, attack: 0.006, decay: 6.5, partials: [
                    (783.99, 0.65), (3135.96, 0.12)
                ])
            ]
        case .chime:
            duration = 1.15
            tones = [
                Tone(startTime: 0.0, attack: 0.010, decay: 4.8, partials: [
                    (1046.5, 0.36), (2093.0, 0.14)
                ]),
                Tone(startTime: 0.11, attack: 0.010, decay: 4.5, partials: [
                    (1318.5, 0.36), (2637.0, 0.14)
                ]),
                Tone(startTime: 0.22, attack: 0.010, decay: 4.0, partials: [
                    (1567.98, 0.40), (3135.96, 0.14)
                ])
            ]
        case .zen:
            duration = 1.45
            tones = [
                Tone(startTime: 0.0, attack: 0.045, decay: 2.3, partials: [
                    (432.0, 0.56), (864.0, 0.24), (1296.0, 0.08)
                ])
            ]
        case .pulse:
            duration = 0.65
            tones = [
                Tone(startTime: 0.0, attack: 0.005, decay: 11.0, partials: [
                    (880.0, 0.55), (1760.0, 0.15)
                ]),
                Tone(startTime: 0.14, attack: 0.005, decay: 9.0, partials: [
                    (1318.5, 0.60), (2637.0, 0.14)
                ])
            ]
        }

        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = frameCount

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            var sample = 0.0
            for tone in tones {
                let localTime = time - tone.startTime
                guard localTime >= 0 else { continue }
                let attack = min(localTime / tone.attack, 1.0)
                let decay = exp(-localTime * tone.decay)
                var partialSum = 0.0
                for partial in tone.partials {
                    partialSum += sin(2 * .pi * partial.frequency * localTime) * partial.gain
                }
                sample += partialSum * attack * decay
            }
            channel[frame] = Float(max(-1.0, min(1.0, sample * 0.72)))
        }
        return buffer
    }
}
