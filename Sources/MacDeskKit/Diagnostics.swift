import Darwin
import Foundation

struct AppEvent: Codable {
    let date: Date
    let kind: String
    let detail: String
}

@MainActor
final class Journal {
    private let file: URL
    private let maximumSize = 5 * 1024 * 1024
    private let retention: TimeInterval = 14 * 24 * 3600

    init(file: URL) { self.file = file }

    static var appFile: URL {
        URL.applicationSupportDirectory.appending(path: "MacDeskKit/events.json")
    }

    func record(_ kind: String, _ detail: String) throws {
        let now = Date()
        var records = try read(since: now.addingTimeInterval(-retention))
        records.append(AppEvent(date: now, kind: kind, detail: String(detail.prefix(1024))))
        try write(records)
    }

    func records(since date: Date) throws -> [AppEvent] {
        try recordsWithLidContext(since: date).events
    }

    func recordsWithLidContext(since date: Date) throws -> (
        events: [AppEvent],
        initialLidClosedAt: Date?,
        initialRetryConfig: SessionRetryConfig?
    ) {
        let retained = try read(since: Date().addingTimeInterval(-retention))
        try write(retained)
        var initialLidClosedAt: Date?
        var initialRetryConfig: SessionRetryConfig?
        for event in retained where event.date < date {
            if event.kind == "lid" {
                if event.detail == "closed" {
                    if initialLidClosedAt == nil {
                        initialLidClosedAt = event.date
                        initialRetryConfig = nil
                    }
                } else if event.detail == "open" {
                    initialLidClosedAt = nil
                    initialRetryConfig = nil
                }
            } else if event.kind == "sleep_retry_config", initialLidClosedAt != nil {
                if let parsed = SessionRetryConfig.parse(event.detail) {
                    initialRetryConfig = parsed
                }
            } else if event.kind == "launch", event.detail.contains("lid=open") {
                initialLidClosedAt = nil
                initialRetryConfig = nil
            } else if event.kind == "quit" {
                initialLidClosedAt = nil
                initialRetryConfig = nil
            }
        }
        return (retained.filter { $0.date >= date }, initialLidClosedAt, initialRetryConfig)
    }

    private func read(since date: Date) throws -> [AppEvent] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: maximumSize + 1), data.count <= maximumSize else {
            throw CocoaError(.fileReadTooLarge)
        }
        return try JSONDecoder().decode([AppEvent].self, from: data).filter { $0.date >= date }
    }

    private func write(_ records: [AppEvent]) throws {
        let encoder = JSONEncoder()
        let data = try encoder.encode(Array(records.suffix(2048)))
        guard data.count <= maximumSize else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }
}

struct SystemLifecycleEvent: Equatable {
    enum Kind: String {
        case shutdown
        case boot
    }

    let date: Date
    let kind: Kind
}

struct SleepEvent: Equatable {
    enum Kind: String {
        case sleep = "Sleep", wake = "Wake", darkWake = "DarkWake"

        func title(_ text: Text) -> String {
            switch self {
            case .sleep: text("Сон", "Sleep")
            case .wake: text("Полное пробуждение", "Full wake")
            case .darkWake: text("Фоновое пробуждение", "DarkWake")
            }
        }
    }

    let date: Date
    let kind: Kind
    let reason: String?
    let duration: Int?
    let charge: Int?
}

enum WakeReasonCategory: String, CaseIterable, Hashable {
    case maintenance
    case bluetoothHID
    case wifiBluetooth
    case userActivity
    case usbDisplay
    case network
    case power
    case lid
    case other
    case unavailable

    static func classify(_ reason: String?) -> WakeReasonCategory {
        guard let raw = reason?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .unavailable
        }
        let lower = raw.lowercased()
        let tokens = Set(lower.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        if lower.contains("hid") || lower.contains("bluetooth") {
            return .bluetoothHID
        }
        if lower.contains("rtc") || lower.contains("maintenance") || lower.contains("sleepservice") || lower.contains("alarm") {
            return .maintenance
        }
        if lower.contains("wifibt") || lower.contains("wifi") || lower.contains("wlan") {
            return .wifiBluetooth
        }
        if tokens.contains("lid") {
            return .lid
        }
        if lower.contains("useractivity") || lower.contains("assertion") {
            return .userActivity
        }
        if lower.contains("usb") || lower.contains("xhci") || lower.contains("thunderbolt") || lower.contains("display") || lower.contains("hdmi") {
            return .usbDisplay
        }
        if lower.contains("network") || lower.contains("tcpkeepalive") || tokens.contains("wol") {
            return .network
        }
        if lower.contains("power") || lower.contains("charger") || lower.contains("battery") || tokens.contains("ac") {
            return .power
        }
        return .other
    }

    func title(_ text: Text) -> String {
        switch self {
        case .maintenance: text("Системное обслуживание (RTC)", "System maintenance (RTC)")
        case .bluetoothHID: text("Bluetooth / HID", "Bluetooth / HID")
        case .wifiBluetooth: text("Wi-Fi / Bluetooth", "Wi-Fi / Bluetooth")
        case .userActivity: text("Активность пользователя / запрос", "User activity / assertion")
        case .usbDisplay: text("USB / внешний дисплей", "USB / external display")
        case .network: text("Сеть", "Network")
        case .power: text("Питание", "Power")
        case .lid: text("Открытие крышки", "Lid open")
        case .other: text("Другое", "Other")
        case .unavailable: text("Причина недоступна", "Reason unavailable")
        }
    }
}

struct SessionRetryConfig: Equatable, Sendable {
    let enabled: Bool
    let intervalMinutes: Int
    let maxAttempts: Int

    static func parse(_ detail: String) -> SessionRetryConfig? {
        var enabled: Bool?
        var intervalMinutes: Int?
        var maxAttempts: Int?
        for part in detail.split(separator: ",") {
            let kv = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard kv.count == 2 else { continue }
            switch kv[0] {
            case "enabled":
                if kv[1] == "true" { enabled = true }
                else if kv[1] == "false" { enabled = false }
            case "interval_minutes":
                intervalMinutes = Int(kv[1])
            case "max_attempts":
                maxAttempts = Int(kv[1])
            default:
                break
            }
        }
        guard let enabled, let intervalMinutes, let maxAttempts,
              intervalMinutes > 0, maxAttempts >= 0 else { return nil }
        return SessionRetryConfig(enabled: enabled, intervalMinutes: intervalMinutes, maxAttempts: maxAttempts)
    }
}

struct SleepSummary: Equatable {
    struct DurationStats: Equatable {
        var count = 0
        var knownCount = 0
        var knownSeconds = 0
        var unknownCount: Int { count - knownCount }

        mutating func add(duration: Int?) {
            count += 1
            if let duration, duration >= 0 {
                knownCount += 1
                knownSeconds += duration
            }
        }
    }

    struct ReasonCount: Equatable {
        let category: WakeReasonCategory
        let count: Int
    }

    struct ChargeChange: Equatable {
        let first: Int
        let last: Int
        var delta: Int { last - first }
    }

    struct Session: Equatable {
        let index: Int
        let start: Date
        let end: Date
        let actualStart: Date?
        let startedBeforePeriod: Bool
        let endedAfterPeriod: Bool
        let endedByAppBoundary: Bool
        let durationSeconds: TimeInterval?
        let sleep: DurationStats
        let darkWake: DurationStats
        let unwantedFullWake: DurationStats
        let retryRequests: Int
        let retryLimitReached: Bool
        let retryConfig: SessionRetryConfig?
    }

    let periodSeconds: TimeInterval
    let sessions: [Session]
    let closedLidSeconds: TimeInterval?
    let hasUnknownSessionDuration: Bool
    let sleepTotal: DurationStats
    let darkWake: DurationStats
    let unwantedFullWake: DurationStats
    let poweredOffSeconds: Int?
    let unknownLifecycleSeconds: Int
    let lifecycleAvailable: Bool
    let topWakeReasons: [ReasonCount]
    let retryRequests: Int?
    let retryLimitReachedCount: Int?
    let chargeChange: ChargeChange?
    let singleCharge: Int?
    let systemLogAvailable: Bool
    let journalAvailable: Bool

    var awakeKnownUpperBoundSeconds: Int? {
        guard systemLogAvailable else { return nil }
        let period = Int(max(0, periodSeconds).rounded())
        let off = poweredOffSeconds ?? 0
        return max(0, period - sleepTotal.knownSeconds - darkWake.knownSeconds - off - unknownLifecycleSeconds)
    }

    var hasUnknownSleepOrDarkWakeDuration: Bool {
        sleepTotal.unknownCount > 0 || darkWake.unknownCount > 0
    }

    var unknownEventDurationCount: Int {
        sleepTotal.unknownCount + darkWake.unknownCount
    }

    static func build(
        systemEvents: [SleepEvent]?,
        ownEvents: [AppEvent],
        start: Date,
        end: Date,
        initialLidClosedAt: Date? = nil,
        initialRetryConfig: SessionRetryConfig? = nil,
        lifecycleEvents: [SystemLifecycleEvent]? = [],
        journalError: String?
    ) -> SleepSummary {
        let periodSeconds = max(0, end.timeIntervalSince(start))
        let sortedOwn = ownEvents.sorted { $0.date < $1.date }
        let journalAvailable = journalError == nil

        struct RawSession {
            let start: Date
            let end: Date
            let actualStart: Date?
            let startedBeforePeriod: Bool
            let endedAfterPeriod: Bool
            let endedByAppBoundary: Bool
            let durationSeconds: TimeInterval?
            let retryConfig: SessionRetryConfig?
        }

        var rawSessions: [RawSession] = []
        if journalAvailable {
            var currentStart: Date? = initialLidClosedAt != nil ? start : nil
            var currentActualStart: Date? = initialLidClosedAt
            var currentStartedBefore = initialLidClosedAt != nil
            var currentRetryConfig: SessionRetryConfig? = initialLidClosedAt != nil ? initialRetryConfig : nil

            for event in sortedOwn {
                if event.kind == "lid" {
                    if event.detail == "closed" {
                        if currentStart == nil {
                            currentStart = max(start, event.date)
                            currentActualStart = event.date
                            currentStartedBefore = event.date < start
                            currentRetryConfig = nil
                        }
                    } else if event.detail == "open" {
                        let clippedEnd = min(end, max(start, event.date))
                        if let openStart = currentStart {
                            rawSessions.append(RawSession(
                                start: openStart,
                                end: max(openStart, clippedEnd),
                                actualStart: currentActualStart,
                                startedBeforePeriod: currentStartedBefore,
                                endedAfterPeriod: false,
                                endedByAppBoundary: false,
                                durationSeconds: max(0, clippedEnd.timeIntervalSince(openStart)),
                                retryConfig: currentRetryConfig
                            ))
                            currentStart = nil
                            currentActualStart = nil
                            currentStartedBefore = false
                            currentRetryConfig = nil
                        } else if event.date >= start {
                            rawSessions.append(RawSession(
                                start: start,
                                end: max(start, clippedEnd),
                                actualStart: nil,
                                startedBeforePeriod: true,
                                endedAfterPeriod: false,
                                endedByAppBoundary: false,
                                durationSeconds: max(0, clippedEnd.timeIntervalSince(start)),
                                retryConfig: nil
                            ))
                        }
                    }
                } else if event.kind == "sleep_retry_config", currentStart != nil {
                    if currentRetryConfig == nil, let parsed = SessionRetryConfig.parse(event.detail) {
                        currentRetryConfig = parsed
                    }
                } else if event.kind == "launch", currentStart != nil, event.detail.contains("lid=open") {
                    let openStart = currentStart!
                    let boundaryEnd = min(end, max(openStart, event.date))
                    rawSessions.append(RawSession(
                        start: openStart,
                        end: boundaryEnd,
                        actualStart: currentActualStart,
                        startedBeforePeriod: currentStartedBefore,
                        endedAfterPeriod: false,
                        endedByAppBoundary: true,
                        durationSeconds: nil,
                        retryConfig: currentRetryConfig
                    ))
                    currentStart = nil
                    currentActualStart = nil
                    currentStartedBefore = false
                    currentRetryConfig = nil
                } else if event.kind == "quit", currentStart != nil {
                    let openStart = currentStart!
                    let boundaryEnd = min(end, max(openStart, event.date))
                    rawSessions.append(RawSession(
                        start: openStart,
                        end: boundaryEnd,
                        actualStart: currentActualStart,
                        startedBeforePeriod: currentStartedBefore,
                        endedAfterPeriod: false,
                        endedByAppBoundary: true,
                        durationSeconds: nil,
                        retryConfig: currentRetryConfig
                    ))
                    currentStart = nil
                    currentActualStart = nil
                    currentStartedBefore = false
                    currentRetryConfig = nil
                }
            }
            if let openStart = currentStart {
                rawSessions.append(RawSession(
                    start: openStart,
                    end: max(openStart, end),
                    actualStart: currentActualStart,
                    startedBeforePeriod: currentStartedBefore,
                    endedAfterPeriod: true,
                    endedByAppBoundary: false,
                    durationSeconds: max(0, end.timeIntervalSince(openStart)),
                    retryConfig: currentRetryConfig
                ))
            }
        }

        let hasUnknownSessionDuration = rawSessions.contains { $0.durationSeconds == nil }
        let knownSessionDurations = rawSessions.compactMap(\.durationSeconds)
        let closedLidSeconds: TimeInterval? = if !journalAvailable {
            nil
        } else if rawSessions.isEmpty {
            0
        } else if knownSessionDurations.isEmpty {
            nil
        } else {
            knownSessionDurations.reduce(0, +)
        }

        let retryEvents = sortedOwn.filter { $0.kind == "sleep_request" && $0.detail.hasPrefix("full_wake_lid_closed") }
        let retryRequests: Int? = journalAvailable ? retryEvents.count : nil
        let retryLimitEvents = sortedOwn.filter {
            ($0.kind == "sleep_retry_stopped" && $0.detail.contains("reason=max_attempts_reached")) ||
            ($0.kind == "sleep_retry_skipped" && $0.detail.contains("rate_limit"))
        }
        let retryLimitReachedCount: Int? = journalAvailable ? retryLimitEvents.count : nil

        let lidOpenDates = sortedOwn.filter { $0.kind == "lid" && $0.detail == "open" }.map(\.date)
        let closedWakeCallbacks = sortedOwn
            .filter { $0.kind == "full_wake_callback" && $0.detail.contains("lid=closed") }
            .map(\.date)
        let hasLidJournal = sortedOwn.contains { $0.kind == "lid" || $0.kind == "full_wake_callback" } || initialLidClosedAt != nil

        let lifecycleBreakdown = Self.classifyLifecycle(
            lifecycleEvents,
            systemEvents: systemEvents,
            start: start,
            end: end
        )

        guard let systemEvents else {
            let sessions = rawSessions.enumerated().map { idx, raw in
                let retries = retryEvents.filter { $0.date >= raw.start && $0.date <= raw.end }.count
                let limitReached = retryLimitEvents.contains { $0.date >= raw.start && $0.date <= raw.end }
                return Session(
                    index: idx + 1,
                    start: raw.start,
                    end: raw.end,
                    actualStart: raw.actualStart,
                    startedBeforePeriod: raw.startedBeforePeriod,
                    endedAfterPeriod: raw.endedAfterPeriod,
                    endedByAppBoundary: raw.endedByAppBoundary,
                    durationSeconds: raw.durationSeconds,
                    sleep: DurationStats(),
                    darkWake: DurationStats(),
                    unwantedFullWake: DurationStats(),
                    retryRequests: retries,
                    retryLimitReached: limitReached,
                    retryConfig: raw.retryConfig
                )
            }
            return SleepSummary(
                periodSeconds: periodSeconds,
                sessions: sessions,
                closedLidSeconds: closedLidSeconds,
                hasUnknownSessionDuration: hasUnknownSessionDuration,
                sleepTotal: DurationStats(),
                darkWake: DurationStats(),
                unwantedFullWake: DurationStats(),
                poweredOffSeconds: lifecycleBreakdown.poweredOffSeconds,
                unknownLifecycleSeconds: lifecycleBreakdown.unknownSeconds,
                lifecycleAvailable: lifecycleBreakdown.available,
                topWakeReasons: [],
                retryRequests: retryRequests,
                retryLimitReachedCount: retryLimitReachedCount,
                chargeChange: nil,
                singleCharge: nil,
                systemLogAvailable: false,
                journalAvailable: journalAvailable
            )
        }

        let sortedSystem = systemEvents.sorted { $0.date < $1.date }
        let sessionIntervals = rawSessions.map { ($0.start, $0.end) }

        var sleepTotal = DurationStats()
        var darkWakeTotal = DurationStats()
        var unwantedFullWakeTotal = DurationStats()
        var reasonCounts: [WakeReasonCategory: Int] = [:]

        for event in sortedSystem {
            switch event.kind {
            case .sleep:
                addEvent(event, into: &sleepTotal, windowStart: start, windowEnd: end)
            case .darkWake:
                if addEvent(event, into: &darkWakeTotal, windowStart: start, windowEnd: end) {
                    reasonCounts[WakeReasonCategory.classify(event.reason), default: 0] += 1
                }
            case .wake:
                if isUnwantedFullWake(
                    event,
                    sessions: sessionIntervals,
                    lidOpenDates: lidOpenDates,
                    closedWakeCallbacks: closedWakeCallbacks,
                    hasLidJournal: hasLidJournal
                ), addEvent(event, into: &unwantedFullWakeTotal, windowStart: start, windowEnd: end) {
                    reasonCounts[WakeReasonCategory.classify(event.reason), default: 0] += 1
                }
            }
        }

        let sessions = rawSessions.enumerated().map { idx, raw in
            var sSleep = DurationStats()
            var sDark = DurationStats()
            var sWake = DurationStats()
            for event in sortedSystem {
                switch event.kind {
                case .sleep:
                    addEvent(event, into: &sSleep, windowStart: raw.start, windowEnd: raw.end)
                case .darkWake:
                    addEvent(event, into: &sDark, windowStart: raw.start, windowEnd: raw.end)
                case .wake:
                    if isUnwantedFullWake(
                        event,
                        sessions: [(raw.start, raw.end)],
                        lidOpenDates: lidOpenDates,
                        closedWakeCallbacks: closedWakeCallbacks,
                        hasLidJournal: true
                    ) {
                        addEvent(event, into: &sWake, windowStart: raw.start, windowEnd: raw.end)
                    }
                }
            }
            let retries = retryEvents.filter { $0.date >= raw.start && $0.date <= raw.end }.count
            let limitReached = retryLimitEvents.contains { $0.date >= raw.start && $0.date <= raw.end }
            return Session(
                index: idx + 1,
                start: raw.start,
                end: raw.end,
                actualStart: raw.actualStart,
                startedBeforePeriod: raw.startedBeforePeriod,
                endedAfterPeriod: raw.endedAfterPeriod,
                endedByAppBoundary: raw.endedByAppBoundary,
                durationSeconds: raw.durationSeconds,
                sleep: sSleep,
                darkWake: sDark,
                unwantedFullWake: sWake,
                retryRequests: retries,
                retryLimitReached: limitReached,
                retryConfig: raw.retryConfig
            )
        }

        let topReasons = reasonCounts
            .map { ReasonCount(category: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.category.rawValue < rhs.category.rawValue
            }

        let inPeriodCharges = sortedSystem
            .filter { $0.date >= start && $0.date <= end }
            .compactMap(\.charge)
        let charges = inPeriodCharges.isEmpty ? sortedSystem.compactMap(\.charge) : inPeriodCharges
        let chargeChange: ChargeChange? = if let first = charges.first, let last = charges.last, charges.count >= 2 {
            ChargeChange(first: first, last: last)
        } else {
            nil
        }
        let singleCharge = charges.count == 1 ? charges.first : nil

        return SleepSummary(
            periodSeconds: periodSeconds,
            sessions: sessions,
            closedLidSeconds: closedLidSeconds,
            hasUnknownSessionDuration: hasUnknownSessionDuration,
            sleepTotal: sleepTotal,
            darkWake: darkWakeTotal,
            unwantedFullWake: unwantedFullWakeTotal,
            poweredOffSeconds: lifecycleBreakdown.poweredOffSeconds,
            unknownLifecycleSeconds: lifecycleBreakdown.unknownSeconds,
            lifecycleAvailable: lifecycleBreakdown.available,
            topWakeReasons: topReasons,
            retryRequests: retryRequests,
            retryLimitReachedCount: retryLimitReachedCount,
            chargeChange: chargeChange,
            singleCharge: singleCharge,
            systemLogAvailable: true,
            journalAvailable: journalAvailable
        )
    }

    func formattedOverallLines(hours: Int, text: Text) -> [String] {
        var lines = [text("1. Общая сводка (\(hours) ч)", "1. Overall summary (\(hours) h)")]
        lines.append("- " + text("Системный сон: ", "System sleep: ") + sleepDurationOnly(sleepTotal, text: text))
        lines.append("- " + text("Процент сна за период: ", "Sleep share of period: ") + periodSleepPercentLine(text))
        lines.append("- " + text("Фоновые пробуждения (DarkWake): ", "Background wakes (DarkWake): ") + eventStatsLine(darkWake, text: text))
        lines.append("- " + text("Нежелательные полные пробуждения (Full Wake): ", "Unwanted full wakes (Full Wake): ") + eventStatsLine(unwantedFullWake, text: text))
        lines.append("- " + text("Бодрствование: ", "Awake time: ") + awakeLine(text))
        lines.append("- " + text("Выключенное состояние: ", "Powered off: ") + poweredOffLine(text))
        lines.append("- " + text("Неизвестные интервалы: ", "Unknown intervals: ") + unknownIntervalsLine(text))
        lines.append("- " + text("Время с закрытой крышкой: ", "Closed-lid time: ") + closedLidTotalLine(text))
        lines.append("- " + text("Сессии с закрытой крышкой: ", "Closed-lid sessions: ") + sessionCountLine(text))
        lines.append("- " + text("Причины пробуждений: ", "Wake reasons: ") + reasonsLine(text))
        lines.append("- " + text("Повторные запросы сна: ", "Sleep retries: ") + retriesLine(text))
        lines.append("- " + text("Изменение заряда: ", "Battery charge change: ") + chargeLine(text))
        return lines
    }

    func formattedSessionsLines(text: Text, format: DateFormatter) -> [String] {
        var lines = [text("2. Сессии с закрытой крышкой", "2. Closed-lid sessions")]
        guard journalAvailable else {
            lines.append(text("Данные журнала недоступны.", "Journal data unavailable."))
            return lines
        }
        guard !sessions.isEmpty else {
            lines.append(text("За период сессий с закрытой крышкой не зафиксировано.", "No closed-lid sessions recorded for this period."))
            return lines
        }
        for session in sessions {
            lines.append(text("Сессия \(session.index)", "Session \(session.index)"))
            lines.append("- " + text("Начало: ", "Start: ") + sessionStartLine(session, text: text, format: format))
            lines.append("- " + text("Окончание: ", "End: ") + sessionEndLine(session, text: text, format: format))
            lines.append("- " + text("Продолжительность: ", "Duration: ") + sessionDurationLine(session, text: text))
            lines.append("- " + text("Фактическое время сна: ", "Actual sleep time: ") + sessionSleepLine(session, text: text))
            lines.append("- " + text("Фоновые пробуждения (DarkWake): ", "Background wakes (DarkWake): ") + eventStatsLine(session.darkWake, text: text))
            lines.append("- " + text("Нежелательные полные пробуждения (Full Wake): ", "Unwanted full wakes (Full Wake): ") + eventStatsLine(session.unwantedFullWake, text: text))
            lines.append("- " + text("Повторные запросы сна: ", "Sleep retries: ") + sessionRetryLine(session, text: text))
        }
        return lines
    }

    private func sessionRetryLine(_ session: Session, text: Text) -> String {
        var details: [String] = []
        if session.retryLimitReached {
            details.append(text("лимит достигнут", "limit reached"))
        }
        if let cfg = session.retryConfig {
            if !cfg.enabled {
                details.append(text(
                    "выключены; интервал: \(cfg.intervalMinutes) мин, лимит: \(cfg.maxAttempts)",
                    "off; interval: \(cfg.intervalMinutes) min, limit: \(cfg.maxAttempts)"
                ))
            } else if cfg.maxAttempts == 0 {
                details.append(text(
                    "отключены (лимит: 0); интервал: \(cfg.intervalMinutes) мин",
                    "disabled (limit: 0); interval: \(cfg.intervalMinutes) min"
                ))
            } else {
                details.append(text(
                    "интервал: \(cfg.intervalMinutes) мин, лимит: \(cfg.maxAttempts)",
                    "interval: \(cfg.intervalMinutes) min, limit: \(cfg.maxAttempts)"
                ))
            }
        } else {
            details.append(text("настройки: неизвестны", "settings: unknown"))
        }
        return "\(session.retryRequests) (\(details.joined(separator: "; ")))"
    }

    private func periodSleepPercentLine(_ text: Text) -> String {
        guard systemLogAvailable, periodSeconds > 0 else { return text("недоступно", "unavailable") }
        if sleepTotal.count == 0 { return "0.0%" }
        guard sleepTotal.knownCount > 0 else {
            return text("недоступен (длительность сна неизвестна)", "unavailable (sleep duration unknown)")
        }
        let pct = min(100.0, (Double(sleepTotal.knownSeconds) / periodSeconds) * 100.0)
        let pctString = String(format: "%.1f%%", pct)
        if sleepTotal.unknownCount > 0 {
            return text(
                "≥ \(pctString) (неизвестна длительность у \(sleepTotal.unknownCount))",
                "≥ \(pctString) (duration unknown for \(sleepTotal.unknownCount))"
            )
        }
        return pctString
    }

    private func awakeLine(_ text: Text) -> String {
        guard let awakeSeconds = awakeKnownUpperBoundSeconds else { return text("недоступно", "unavailable") }
        let duration = Self.formatDuration(awakeSeconds, text: text)
        if !lifecycleAvailable && hasUnknownSleepOrDarkWakeDuration {
            return text(
                "≤ \(duration) (нет данных о выключениях и часть длительностей сна/DarkWake неизвестна)",
                "≤ \(duration) (shutdown data unavailable and some Sleep/DarkWake durations unknown)"
            )
        }
        if !lifecycleAvailable {
            return text(
                "≤ \(duration) (нет системных данных о выключениях)",
                "≤ \(duration) (system shutdown data unavailable)"
            )
        }
        if hasUnknownSleepOrDarkWakeDuration {
            return text(
                "≤ \(duration) (есть события сна/DarkWake с неизвестной длительностью)",
                "≤ \(duration) (some Sleep/DarkWake durations unknown)"
            )
        }
        return duration
    }

    private func poweredOffLine(_ text: Text) -> String {
        guard lifecycleAvailable, let poweredOffSeconds else {
            return text("недоступно", "unavailable")
        }
        return Self.formatDuration(poweredOffSeconds, text: text)
    }

    private func unknownIntervalsLine(_ text: Text) -> String {
        if !systemLogAvailable && !lifecycleAvailable {
            return text("весь период (системные журналы недоступны)", "entire period (system logs unavailable)")
        }
        let unknownEvents = unknownEventDurationCount
        if unknownLifecycleSeconds > 0 && unknownEvents > 0 {
            let base = Self.formatDuration(unknownLifecycleSeconds, text: text)
            return text(
                "≥ \(base) (+ \(unknownEvents) событий сна/DarkWake с неизвестной длительностью)",
                "≥ \(base) (+ \(unknownEvents) Sleep/DarkWake events with unknown duration)"
            )
        }
        if unknownLifecycleSeconds > 0 {
            return Self.formatDuration(unknownLifecycleSeconds, text: text)
        }
        if unknownEvents > 0 {
            return text(
                "длительность неизвестна (событий сна/DarkWake без длительности: \(unknownEvents))",
                "duration unknown (\(unknownEvents) Sleep/DarkWake events without duration)"
            )
        }
        if !lifecycleAvailable {
            return text("неизвестно (нет системных данных о выключениях)", "unknown (system shutdown data unavailable)")
        }
        return text("0 с", "0 s")
    }

    private func closedLidTotalLine(_ text: Text) -> String {
        guard journalAvailable else { return text("недоступно", "unavailable") }
        if sessions.isEmpty { return text("0 с", "0 s") }
        guard let seconds = closedLidSeconds else {
            return text("длительность неизвестна", "duration unknown")
        }
        let duration = Self.formatDuration(Int(seconds.rounded()), text: text)
        if hasUnknownSessionDuration {
            return text("≥ \(duration) (есть сессия с неизвестным окончанием)", "≥ \(duration) (includes session with unknown end)")
        }
        return duration
    }

    private func sessionCountLine(_ text: Text) -> String {
        guard journalAvailable else { return text("недоступно", "unavailable") }
        return "\(sessions.count)"
    }

    private func sessionStartLine(_ session: Session, text: Text, format: DateFormatter) -> String {
        let base = format.string(from: session.start)
        if session.startedBeforePeriod {
            if let actual = session.actualStart {
                return base + text(" (началась до периода: \(format.string(from: actual)))", " (started before period: \(format.string(from: actual)))")
            }
            return base + text(" (началась до начала периода)", " (started before period start)")
        }
        return base
    }

    private func sessionEndLine(_ session: Session, text: Text, format: DateFormatter) -> String {
        if session.endedByAppBoundary {
            return text("неизвестно (приложение не работало при открытии)", "unknown (app was not running on lid open)")
        }
        let base = format.string(from: session.end)
        if session.endedAfterPeriod {
            return base + text(" (продолжается на момент отчёта)", " (ongoing at report time)")
        }
        return base
    }

    private func sessionDurationLine(_ session: Session, text: Text) -> String {
        guard let durationSeconds = session.durationSeconds else {
            return text("неизвестна", "unknown")
        }
        return Self.formatDuration(Int(durationSeconds.rounded()), text: text)
    }

    private func sessionSleepLine(_ session: Session, text: Text) -> String {
        guard systemLogAvailable else { return text("недоступно", "unavailable") }
        if let durationSeconds = session.durationSeconds, durationSeconds > 0 {
            return sleepStatsWithPercent(session.sleep, denominator: durationSeconds, text: text)
        }
        let only = sleepDurationOnly(session.sleep, text: text)
        if session.sleep.count == 0 { return only }
        return only + text(" (процент недоступен)", " (percentage unavailable)")
    }

    private func sleepStatsWithPercent(_ stats: DurationStats, denominator: TimeInterval, text: Text) -> String {
        if stats.count == 0 {
            return text("0 с (0.0%)", "0 s (0.0%)")
        }
        guard stats.knownCount > 0 else {
            return text(
                "длительность неизвестна (событий: \(stats.count)), процент недоступен",
                "duration unknown (\(stats.count) events), percentage unavailable"
            )
        }
        let pct = min(100.0, (Double(stats.knownSeconds) / denominator) * 100.0)
        let pctString = String(format: "%.1f%%", pct)
        let duration = Self.formatDuration(stats.knownSeconds, text: text)
        if stats.unknownCount > 0 {
            return text(
                "≥ \(duration) (≥ \(pctString); неизвестна длительность у \(stats.unknownCount))",
                "≥ \(duration) (≥ \(pctString); duration unknown for \(stats.unknownCount))"
            )
        }
        return "\(duration) (\(pctString))"
    }

    private func sleepDurationOnly(_ stats: DurationStats, text: Text) -> String {
        guard systemLogAvailable else { return text("недоступно", "unavailable") }
        if stats.count == 0 {
            return text("0 с", "0 s")
        }
        guard stats.knownCount > 0 else {
            return text("длительность неизвестна (событий: \(stats.count))", "duration unknown (\(stats.count) events)")
        }
        let duration = Self.formatDuration(stats.knownSeconds, text: text)
        if stats.unknownCount > 0 {
            return text(
                "≥ \(duration) (неизвестна длительность у \(stats.unknownCount))",
                "≥ \(duration) (duration unknown for \(stats.unknownCount))"
            )
        }
        return duration
    }

    private func eventStatsLine(_ stats: DurationStats, text: Text) -> String {
        guard systemLogAvailable else { return text("недоступно", "unavailable") }
        if stats.count == 0 { return "0" }
        guard stats.knownCount > 0 else {
            return text("\(stats.count) · длительность неизвестна", "\(stats.count) · duration unknown")
        }
        let duration = Self.formatDuration(stats.knownSeconds, text: text)
        if stats.unknownCount > 0 {
            return text(
                "\(stats.count) · ≥ \(duration) (неизвестна длительность у \(stats.unknownCount))",
                "\(stats.count) · ≥ \(duration) (duration unknown for \(stats.unknownCount))"
            )
        }
        return "\(stats.count) · \(duration)"
    }

    private func reasonsLine(_ text: Text) -> String {
        guard systemLogAvailable else { return text("недоступно", "unavailable") }
        guard !topWakeReasons.isEmpty else { return text("нет", "none") }
        return topWakeReasons.map { "\($0.category.title(text)) (\($0.count))" }.joined(separator: "; ")
    }

    private func retriesLine(_ text: Text) -> String {
        guard let retryRequests, let retryLimitReachedCount else {
            return text("недоступно", "unavailable")
        }
        if retryLimitReachedCount > 0 {
            return text(
                "\(retryRequests) (лимит достигнут: \(retryLimitReachedCount))",
                "\(retryRequests) (limit reached: \(retryLimitReachedCount))"
            )
        }
        return text("\(retryRequests) (лимит не достигнут)", "\(retryRequests) (limit not reached)")
    }

    private func chargeLine(_ text: Text) -> String {
        guard systemLogAvailable else { return text("недоступно", "unavailable") }
        if let chargeChange {
            let delta = chargeChange.delta
            let deltaText = delta > 0 ? "+\(delta)%" : (delta < 0 ? "−\(-delta)%" : "0%")
            return "\(chargeChange.first)% → \(chargeChange.last)% (\(deltaText))"
        }
        if let singleCharge {
            return text(
                "недоступно (только одна запись: \(singleCharge)%)",
                "unavailable (single reading: \(singleCharge)%)"
            )
        }
        return text("недоступно", "unavailable")
    }

    static func formatDuration(_ totalSeconds: Int, text: Text) -> String {
        let seconds = max(0, totalSeconds)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if hours > 0 {
            if minutes > 0 {
                return text("\(hours) ч \(minutes) мин", "\(hours) h \(minutes) min")
            }
            return text("\(hours) ч", "\(hours) h")
        }
        if minutes > 0 {
            if secs > 0 {
                return text("\(minutes) мин \(secs) с", "\(minutes) min \(secs) s")
            }
            return text("\(minutes) мин", "\(minutes) min")
        }
        return text("\(secs) с", "\(secs) s")
    }

    private static func classifyLifecycle(
        _ events: [SystemLifecycleEvent]?,
        systemEvents: [SleepEvent]?,
        start: Date,
        end: Date
    ) -> (available: Bool, poweredOffSeconds: Int?, unknownSeconds: Int) {
        guard let events else {
            return (false, nil, 0)
        }
        let sorted = events.sorted { $0.date < $1.date }
        let sortedSystem = (systemEvents ?? []).sorted { $0.date < $1.date }

        var offSeconds: TimeInterval = 0
        var unknownSeconds: TimeInterval = 0
        var pendingShutdown: Date?

        for event in sorted {
            switch event.kind {
            case .shutdown:
                if pendingShutdown == nil {
                    pendingShutdown = event.date
                }
            case .boot:
                if let shutdownAt = pendingShutdown {
                    let overlapStart = max(shutdownAt, start)
                    let overlapEnd = min(event.date, end)
                    if overlapEnd > overlapStart {
                        offSeconds += overlapEnd.timeIntervalSince(overlapStart)
                    }
                    pendingShutdown = nil
                } else if event.date > start, event.date <= end {
                    // Boot without a prior shutdown (e.g. unexpected power loss / kernel panic):
                    // classify the gap from the last known system activity (or period start) until boot as unknown.
                    let lastKnownEndBeforeBoot: Date? = sortedSystem
                        .filter { $0.date < event.date }
                        .map { item in
                            if let d = item.duration, d > 0 {
                                return min(event.date, item.date.addingTimeInterval(Double(d)))
                            }
                            return item.date
                        }
                        .max()
                    let gapStart = max(start, lastKnownEndBeforeBoot ?? start)
                    let gapEnd = min(end, event.date)
                    if gapEnd > gapStart {
                        unknownSeconds += gapEnd.timeIntervalSince(gapStart)
                    }
                }
            }
        }
        if let shutdownAt = pendingShutdown {
            let overlapStart = max(shutdownAt, start)
            if end > overlapStart {
                offSeconds += end.timeIntervalSince(overlapStart)
            }
        }
        return (true, Int(offSeconds.rounded()), Int(unknownSeconds.rounded()))
    }

    @discardableResult
    private static func addEvent(
        _ event: SleepEvent,
        into stats: inout DurationStats,
        windowStart: Date,
        windowEnd: Date
    ) -> Bool {
        if let duration = event.duration, duration >= 0 {
            let eventEnd = event.date.addingTimeInterval(Double(duration))
            let overlapStart = max(event.date, windowStart)
            let overlapEnd = min(eventEnd, windowEnd)
            let overlap = overlapEnd.timeIntervalSince(overlapStart)
            if overlap > 0 {
                stats.add(duration: Int(overlap.rounded()))
                return true
            }
            if duration == 0, event.date >= windowStart, event.date <= windowEnd {
                stats.add(duration: 0)
                return true
            }
            return false
        }
        if event.date >= windowStart, event.date <= windowEnd {
            stats.add(duration: nil)
            return true
        }
        return false
    }

    private static func isLidReason(_ reason: String?) -> Bool {
        guard let reason else { return false }
        let tokens = reason.lowercased().split { !$0.isLetter && !$0.isNumber }
        return tokens.contains("lid")
    }

    private static func isUnwantedFullWake(
        _ event: SleepEvent,
        sessions: [(start: Date, end: Date)],
        lidOpenDates: [Date],
        closedWakeCallbacks: [Date],
        hasLidJournal: Bool
    ) -> Bool {
        if isLidReason(event.reason) { return false }
        if lidOpenDates.contains(where: { abs($0.timeIntervalSince(event.date)) <= 5 }) { return false }
        if hasLidJournal {
            if closedWakeCallbacks.contains(where: { abs($0.timeIntervalSince(event.date)) <= 10 }) {
                return sessions.isEmpty || sessions.contains {
                    event.date >= $0.start.addingTimeInterval(-2) && event.date <= $0.end.addingTimeInterval(2)
                }
            }
            return sessions.contains {
                event.date >= $0.start.addingTimeInterval(-2) && event.date <= $0.end.addingTimeInterval(-3)
            }
        }
        return true
    }
}

struct SleepLog {
    private let dateFormat: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return format
    }()

    func parse(_ line: String) -> SleepEvent? {
        let columns = line.split(maxSplits: 4, whereSeparator: \.isWhitespace)
        guard columns.count == 5,
              let kind = SleepEvent.Kind(rawValue: String(columns[3])),
              let date = dateFormat.date(from: columns.prefix(3).joined(separator: " ")) else { return nil }
        let message = String(columns[4])
        guard !message.hasPrefix("Requests"), !message.hasPrefix("Details") else { return nil }
        var reason: String?
        if let due = message.range(of: "due to ", options: .caseInsensitive) {
            let remainder = message[due.upperBound...]
            if remainder.first == "'", let end = remainder.dropFirst().firstIndex(of: "'") {
                reason = String(remainder[remainder.index(after: remainder.startIndex)..<end])
            } else if let end = remainder.range(of: " Using ")?.lowerBound {
                reason = remainder[..<end].trimmingCharacters(in: .whitespaces)
            } else {
                reason = remainder.trimmingCharacters(in: .whitespaces)
            }
        }
        let parts = message.split(whereSeparator: \.isWhitespace)
        let duration = parts.last == "secs" ? parts.dropLast().last.flatMap { Int($0) } : nil
        let charge = message.range(of: #"Charge:\d+%"#, options: .regularExpression).flatMap {
            Int(message[$0].dropFirst(7).dropLast())
        }
        return SleepEvent(date: date, kind: kind, reason: reason, duration: duration, charge: charge)
    }

    static func report(
        hours: Int,
        text: Text,
        ownEvents: [AppEvent],
        initialLidClosedAt: Date? = nil,
        initialRetryConfig: SessionRetryConfig? = nil,
        journalError: String?
    ) -> String {
        let end = Date()
        let start = end.addingTimeInterval(-Double(hours) * 3600)
        let systemEvents = try? load(since: start)
        let lifecycleEvents = loadLifecycleEvents()
        let assertions = try? run(["-g", "assertions"], consume: { _ in })
        return formatReport(
            hours: hours,
            start: start,
            end: end,
            text: text,
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            initialLidClosedAt: initialLidClosedAt,
            initialRetryConfig: initialRetryConfig,
            lifecycleEvents: lifecycleEvents,
            journalError: journalError,
            assertions: assertions
        )
    }

    static func formatReport(
        hours: Int,
        start: Date,
        end: Date,
        text: Text,
        systemEvents: [SleepEvent]?,
        ownEvents: [AppEvent],
        initialLidClosedAt: Date? = nil,
        initialRetryConfig: SessionRetryConfig? = nil,
        lifecycleEvents: [SystemLifecycleEvent]? = [],
        journalError: String?,
        assertions: String?
    ) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: text("ru", "en"))
        format.dateStyle = .medium
        format.timeStyle = .medium
        let sortedSystem = systemEvents?.sorted { $0.date < $1.date }
        let sortedOwn = ownEvents.sorted { $0.date < $1.date }
        let summary = SleepSummary.build(
            systemEvents: sortedSystem,
            ownEvents: sortedOwn,
            start: start,
            end: end,
            initialLidClosedAt: initialLidClosedAt,
            initialRetryConfig: initialRetryConfig,
            lifecycleEvents: lifecycleEvents,
            journalError: journalError
        )
        var report = [
            text("MacDeskKit · Отчёт сна за \(hours) ч", "MacDeskKit · \(hours)-hour sleep report"),
            "\(format.string(from: start)) — \(format.string(from: end))",
            ""
        ]
        report.append(contentsOf: summary.formattedOverallLines(hours: hours, text: text))
        report.append("")
        report.append(contentsOf: summary.formattedSessionsLines(text: text, format: format))
        report.append("")
        report.append(text("3. Подробный технический журнал", "3. Detailed technical log"))
        report.append(text("Системные события", "System events"))
        if let items = sortedSystem {
            if items.isEmpty { report.append(text("Записей за период нет.", "No records for this period.")) }
            for event in items {
                let info = [
                    event.reason ?? text("Причина недоступна", "Reason unavailable"),
                    event.duration.map { text("\($0) с", "\($0) s") } ?? text("Длительность недоступна", "Duration unavailable"),
                    event.charge.map { "\($0)%" } ?? text("Заряд недоступен", "Charge unavailable")
                ]
                report.append("\(format.string(from: event.date)) · \(event.kind.title(text)) · \(info.joined(separator: " · "))")
            }
            let charges = items.compactMap(\.charge)
            let battery = if let first = charges.first, let last = charges.last, charges.count > 1 {
                text("Заряд по записям: \(first)% → \(last)%", "Logged charge: \(first)% → \(last)%")
            } else {
                text("Изменение заряда недоступно.", "Charge change unavailable.")
            }
            report.append(battery)
        } else {
            report.append(text("Системный журнал недоступен.", "System log unavailable."))
        }

        report.append("")
        report.append(text("Действия MacDeskKit", "MacDeskKit actions"))
        if let journalError { report.append(journalError) }
        if sortedOwn.isEmpty, journalError == nil { report.append(text("Действий за период нет.", "No actions for this period.")) }
        for event in sortedOwn {
            report.append("\(format.string(from: event.date)) · \(event.kind) · \(event.detail)")
        }
        report.append("")
        report.append(text("Текущие блокировки питания", "Current power assertions"))
        if let assertions {
            report.append(assertions.trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            report.append(text("Сведения недоступны.", "Information unavailable."))
        }
        return report.joined(separator: "\n")
    }

    static func loadLifecycleEvents() -> [SystemLifecycleEvent]? {
        setutxent_wtmp(0)
        defer { endutxent_wtmp() }
        var events: [SystemLifecycleEvent] = []
        while let entry = getutxent_wtmp() {
            let value = entry.pointee
            let kind: SystemLifecycleEvent.Kind?
            if value.ut_type == Int16(SHUTDOWN_TIME) {
                kind = .shutdown
            } else if value.ut_type == Int16(BOOT_TIME) {
                kind = .boot
            } else {
                kind = nil
            }
            if let kind {
                let timestamp = Double(value.ut_tv.tv_sec) + Double(value.ut_tv.tv_usec) / 1_000_000
                events.append(SystemLifecycleEvent(date: Date(timeIntervalSince1970: timestamp), kind: kind))
            }
        }
        return events.isEmpty ? nil : events.sorted { $0.date < $1.date }
    }

    private static func load(since start: Date) throws -> [SleepEvent] {
        let parser = Self()
        var items: [SleepEvent] = []
        _ = try run(["-g", "log"], keepOutput: false) { line in
            guard let event = parser.parse(line) else { return }
            if event.date >= start {
                items.append(event)
            } else if let duration = event.duration, duration > 0,
                      event.date.addingTimeInterval(Double(duration)) > start {
                items.append(event)
            }
        }
        return items
    }

    private static func run(_ arguments: [String], keepOutput: Bool = true, consume: (String) -> Void) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/pmset")
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let handle = pipe.fileHandleForReading
        defer {
            try? handle.close()
            if process.isRunning { process.terminate() }
        }
        var retained = Data()
        var pending = Data()
        while let chunk = try handle.read(upToCount: 65536), !chunk.isEmpty {
            if keepOutput { retained.append(chunk) }
            pending.append(chunk)
            var start = pending.startIndex
            while let newline = pending[start...].firstIndex(of: 10) {
                consume(String(decoding: pending[start..<newline], as: UTF8.self))
                start = newline + 1
            }
            pending.removeSubrange(..<start)
        }
        if !pending.isEmpty { consume(String(decoding: pending, as: UTF8.self)) }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
        return String(decoding: retained, as: UTF8.self)
    }
}
