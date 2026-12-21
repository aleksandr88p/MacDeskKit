import Foundation
import Testing
@testable import MacDeskKit

struct SleepSummaryTests {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @Test
    func verifiesCalculationsAndReasonCategoriesOnExtendedPmsetLog() throws {
        let content = try String(contentsOf: repoRoot.appending(path: "docs/sleep-0.3-extended-pmset.log"), encoding: .utf8)
        let parser = SleepLog()
        let events = content.split(separator: "\n").compactMap { parser.parse(String($0)) }
        let start = try #require(events.first?.date)
        let end = try #require(events.last?.date)

        let summary = SleepSummary.build(systemEvents: events, ownEvents: [], start: start, end: end, journalError: nil)
        #expect(summary.sleepTotal.count == 37)
        #expect(summary.sleepTotal.unknownCount == 0)
        #expect(summary.sleepTotal.knownSeconds == 26_442)
        #expect(summary.darkWake.count == 36)
        #expect(summary.darkWake.unknownCount == 0)
        #expect(summary.darkWake.knownSeconds == 922)
        #expect(summary.awakeKnownUpperBoundSeconds == 0)
        #expect(summary.unwantedFullWake.count == 0)
        #expect(summary.chargeChange == .init(first: 79, last: 79))
        #expect(summary.topWakeReasons == [
            .init(category: .maintenance, count: 30),
            .init(category: .wifiBluetooth, count: 6)
        ])
    }

    @Test
    func preservesUnknownDurationOnRewakePmsetLog() throws {
        let content = try String(contentsOf: repoRoot.appending(path: "docs/sleep-0.3-rewake-pmset.log"), encoding: .utf8)
        let parser = SleepLog()
        let events = content.split(separator: "\n").compactMap { parser.parse(String($0)) }
        let start = try #require(events.first?.date)
        let end = try #require(events.last?.date)

        let summary = SleepSummary.build(systemEvents: events, ownEvents: [], start: start, end: end, journalError: nil)
        #expect(summary.sleepTotal.count == 2)
        #expect(summary.sleepTotal.knownSeconds == 5)
        #expect(summary.darkWake.count == 1)
        #expect(summary.darkWake.knownSeconds == 7)
        #expect(summary.unwantedFullWake.count == 2)
        #expect(summary.unwantedFullWake.knownCount == 1)
        #expect(summary.unwantedFullWake.unknownCount == 1)
        #expect(summary.unwantedFullWake.knownSeconds == 3)
        #expect(summary.topWakeReasons.map(\.category).contains(.bluetoothHID))
        #expect(summary.topWakeReasons.map(\.category).contains(.userActivity))
        #expect(summary.topWakeReasons.map(\.category).contains(.wifiBluetooth))
    }

    @Test
    func buildsThreePartReportWithPerSessionStatsInBothLocalizations() throws {
        let start = Date(timeIntervalSince1970: 1_797_700_000)
        let end = start.addingTimeInterval(10 * 3600)
        let ownEvents = [
            // Session 1: 1 h (00:10 -> 01:10)
            AppEvent(date: start.addingTimeInterval(600), kind: "lid", detail: "closed"),
            AppEvent(date: start.addingTimeInterval(601), kind: "sleep_request", detail: "lid_closed"),
            AppEvent(date: start.addingTimeInterval(1220), kind: "full_wake_callback", detail: "lid=closed"),
            AppEvent(date: start.addingTimeInterval(1820), kind: "sleep_request", detail: "full_wake_lid_closed, attempt=1/5"),
            AppEvent(date: start.addingTimeInterval(2400), kind: "sleep_retry_stopped", detail: "reason=max_attempts_reached, attempts=5/5"),
            AppEvent(date: start.addingTimeInterval(4200), kind: "lid", detail: "open"),
            AppEvent(date: start.addingTimeInterval(4201), kind: "full_wake_callback", detail: "lid=open"),
            // Session 2: 30 min (02:00 -> 02:30)
            AppEvent(date: start.addingTimeInterval(7200), kind: "lid", detail: "closed"),
            AppEvent(date: start.addingTimeInterval(9000), kind: "lid", detail: "open")
        ]
        let systemEvents = [
            SleepEvent(date: start.addingTimeInterval(602), kind: .sleep, reason: "Software Sleep", duration: 600, charge: 90),
            SleepEvent(date: start.addingTimeInterval(1202), kind: .darkWake, reason: "NUB.SPMI0.SW3 rtc/Maintenance", duration: 18, charge: 90),
            SleepEvent(date: start.addingTimeInterval(1220), kind: .wake, reason: "HID Activity", duration: 600, charge: 89),
            SleepEvent(date: start.addingTimeInterval(1822), kind: .sleep, reason: "Software Sleep", duration: 2378, charge: 88),
            SleepEvent(date: start.addingTimeInterval(4200), kind: .wake, reason: "lid", duration: nil, charge: 86),
            SleepEvent(date: start.addingTimeInterval(7205), kind: .sleep, reason: "Software Sleep", duration: 1795, charge: 86)
        ]

        let reportRU = SleepLog.formatReport(
            hours: 10,
            start: start,
            end: end,
            text: Text(language: .russian),
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            journalError: nil,
            assertions: "Assertion status"
        )
        #expect(reportRU.contains("1. Общая сводка (10 ч)"))
        #expect(reportRU.contains("Системный сон: 1 ч 19 мин"))
        #expect(reportRU.contains("Процент сна за период: 13.3%"))
        #expect(reportRU.contains("Нежелательные полные пробуждения (Full Wake): 1 · 10 мин"))
        #expect(reportRU.contains("Выключенное состояние: 0 с"))
        #expect(reportRU.contains("Неизвестные интервалы: 0 с"))
        #expect(reportRU.contains("Время с закрытой крышкой: 1 ч 30 мин"))
        #expect(reportRU.contains("Сессии с закрытой крышкой: 2"))
        #expect(reportRU.contains("Причины пробуждений: Bluetooth / HID (1); Системное обслуживание (RTC) (1)"))
        #expect(reportRU.contains("Повторные запросы сна: 1 (лимит достигнут: 1)"))
        #expect(reportRU.contains("Изменение заряда: 90% → 86% (−4%)"))
        #expect(reportRU.contains("2. Сессии с закрытой крышкой"))
        #expect(reportRU.contains("Сессия 1"))
        #expect(reportRU.contains("Фактическое время сна: 49 мин 38 с (82.7%)"))
        #expect(reportRU.contains("Нежелательные полные пробуждения (Full Wake): 1 · 10 мин"))
        #expect(reportRU.contains("Сессия 2"))
        #expect(reportRU.contains("Фактическое время сна: 29 мин 55 с (99.7%)"))
        #expect(reportRU.contains("3. Подробный технический журнал"))

        let p1 = try #require(reportRU.range(of: "1. Общая сводка"))
        let p2 = try #require(reportRU.range(of: "2. Сессии с закрытой крышкой"))
        let p3 = try #require(reportRU.range(of: "3. Подробный технический журнал"))
        let s1 = try #require(reportRU.range(of: "Сессия 1"))
        let s2 = try #require(reportRU.range(of: "Сессия 2"))
        #expect(p1.lowerBound < p2.lowerBound)
        #expect(p2.lowerBound < p3.lowerBound)
        #expect(s1.lowerBound < s2.lowerBound)

        let reportEN = SleepLog.formatReport(
            hours: 10,
            start: start,
            end: end,
            text: Text(language: .english),
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            journalError: nil,
            assertions: "Assertion status"
        )
        #expect(reportEN.contains("1. Overall summary (10 h)"))
        #expect(reportEN.contains("Unwanted full wakes (Full Wake): 1 · 10 min"))
        #expect(reportEN.contains("Powered off: 0 s"))
        #expect(reportEN.contains("Unknown intervals: 0 s"))
        #expect(reportEN.contains("2. Closed-lid sessions"))
        #expect(reportEN.contains("Session 1"))
        #expect(reportEN.contains("Session 2"))
        #expect(reportEN.contains("3. Detailed technical log"))
        #expect(reportEN.contains("System events"))
    }

    @Test
    func handlesSessionsCrossingPeriodBoundaries() throws {
        let start = Date(timeIntervalSince1970: 1_797_700_000)
        let end = start.addingTimeInterval(3600) // 1 hour window
        let closedBefore = start.addingTimeInterval(-1800) // closed 30 min before start

        // Session 1: started before period, opened at +1200s (20 min in period).
        // Sleep event started 300s before period and lasted 900s -> 600s overlap inside period!
        // Session 2: closed at +2400s, still closed at end (20 min ongoing).
        let ownEvents = [
            AppEvent(date: start.addingTimeInterval(1200), kind: "lid", detail: "open"),
            AppEvent(date: start.addingTimeInterval(2400), kind: "lid", detail: "closed")
        ]
        let systemEvents = [
            SleepEvent(date: start.addingTimeInterval(-300), kind: .sleep, reason: "Software Sleep", duration: 900, charge: 85),
            SleepEvent(date: start.addingTimeInterval(2410), kind: .sleep, reason: "Software Sleep", duration: 1500, charge: 85)
        ]

        let summary = SleepSummary.build(
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            start: start,
            end: end,
            initialLidClosedAt: closedBefore,
            journalError: nil
        )
        #expect(summary.sessions.count == 2)
        #expect(summary.sessions[0].startedBeforePeriod)
        #expect(summary.sessions[0].actualStart == closedBefore)
        #expect(summary.sessions[0].durationSeconds == 1200)
        #expect(summary.sessions[0].sleep.knownSeconds == 600)

        #expect(summary.sessions[1].endedAfterPeriod)
        #expect(summary.sessions[1].durationSeconds == 1200)
        // Sleep from +2410s with duration 1500s clipped at end (+3600s) -> 1190s
        #expect(summary.sessions[1].sleep.knownSeconds == 1190)

        #expect(summary.sleepTotal.knownSeconds == 1790)
        #expect(summary.closedLidSeconds == 2400)

        let reportRU = SleepLog.formatReport(
            hours: 1,
            start: start,
            end: end,
            text: Text(language: .russian),
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            initialLidClosedAt: closedBefore,
            journalError: nil,
            assertions: nil
        )
        #expect(reportRU.contains("началась до периода:"))
        #expect(reportRU.contains("продолжается на момент отчёта"))
    }

    @Test
    func doesNotSubstituteZeroForMissingDurationsOrCharge() {
        let start = Date(timeIntervalSince1970: 1_797_700_000)
        let end = start.addingTimeInterval(3600)
        let ownEvents = [
            AppEvent(date: start.addingTimeInterval(600), kind: "lid", detail: "closed"),
            AppEvent(date: start.addingTimeInterval(2400), kind: "lid", detail: "open")
        ]
        let systemEvents = [
            SleepEvent(date: start.addingTimeInterval(602), kind: .sleep, reason: "Software Sleep", duration: nil, charge: 80),
            SleepEvent(date: start.addingTimeInterval(900), kind: .darkWake, reason: nil, duration: nil, charge: nil)
        ]

        let reportRU = SleepLog.formatReport(
            hours: 1,
            start: start,
            end: end,
            text: Text(language: .russian),
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            journalError: nil,
            assertions: nil
        )
        #expect(reportRU.contains("Системный сон: длительность неизвестна (событий: 1)"))
        #expect(reportRU.contains("Процент сна за период: недоступен (длительность сна неизвестна)"))
        #expect(reportRU.contains("Бодрствование: ≤ 1 ч (есть события сна/DarkWake с неизвестной длительностью)"))
        #expect(reportRU.contains("Фоновые пробуждения (DarkWake): 1 · длительность неизвестна"))
        #expect(reportRU.contains("Причины пробуждений: Причина недоступна (1)"))
        #expect(reportRU.contains("Изменение заряда: недоступно (только одна запись: 80%)"))
    }

    @Test
    func distinguishesPoweredOffUnknownIntervalsAndAppQuit() {
        let start = Date(timeIntervalSince1970: 1_797_700_000)
        let end = start.addingTimeInterval(10 * 3600) // 10 h = 36_000 s

        // 1) Normal shutdown -> boot for 5 h (18_000 s), plus 2 h sleep (7_200 s), 10 min DarkWake (600 s).
        // App quit/relaunch while Mac stays on must NOT count as powered off.
        let ownEvents = [
            AppEvent(date: start.addingTimeInterval(3600), kind: "quit", detail: "Dock Lock and Caffeine released"),
            AppEvent(date: start.addingTimeInterval(5400), kind: "launch", detail: "profile=Normal, lid=open")
        ]
        let systemEvents = [
            SleepEvent(date: start.addingTimeInterval(600), kind: .sleep, reason: "Software Sleep", duration: 7200, charge: 90),
            SleepEvent(date: start.addingTimeInterval(7800), kind: .darkWake, reason: "rtc/Maintenance", duration: 600, charge: 90)
        ]
        let lifecycle = [
            SystemLifecycleEvent(date: start.addingTimeInterval(10_800), kind: .shutdown),
            SystemLifecycleEvent(date: start.addingTimeInterval(28_800), kind: .boot)
        ]

        let summary = SleepSummary.build(
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            start: start,
            end: end,
            lifecycleEvents: lifecycle,
            journalError: nil
        )
        #expect(summary.poweredOffSeconds == 18_000)
        #expect(summary.unknownLifecycleSeconds == 0)
        // Awake = 36_000 - 7_200 - 600 - 18_000 = 10_200 s (2 h 50 min)
        #expect(summary.awakeKnownUpperBoundSeconds == 10_200)

        let reportRU = SleepLog.formatReport(
            hours: 10,
            start: start,
            end: end,
            text: Text(language: .russian),
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            lifecycleEvents: lifecycle,
            journalError: nil,
            assertions: nil
        )
        #expect(reportRU.contains("Выключенное состояние: 5 ч"))
        #expect(reportRU.contains("Бодрствование: 2 ч 50 мин"))
        #expect(reportRU.contains("Неизвестные интервалы: 0 с"))

        // 2) App quit alone with no system shutdown -> 0 s powered off
        let quitOnly = SleepSummary.build(
            systemEvents: systemEvents,
            ownEvents: ownEvents,
            start: start,
            end: end,
            lifecycleEvents: [SystemLifecycleEvent(date: start.addingTimeInterval(-3600), kind: .boot)],
            journalError: nil
        )
        #expect(quitOnly.poweredOffSeconds == 0)
        #expect(quitOnly.unknownLifecycleSeconds == 0)

        // 3) Unexpected boot without prior shutdown -> gap after last known activity is unknown, not awake
        let unexpectedBoot = SleepSummary.build(
            systemEvents: systemEvents, // last known event ends at +8_400 s
            ownEvents: [],
            start: start,
            end: end,
            lifecycleEvents: [SystemLifecycleEvent(date: start.addingTimeInterval(14_400), kind: .boot)],
            journalError: nil
        )
        #expect(unexpectedBoot.poweredOffSeconds == 0)
        #expect(unexpectedBoot.unknownLifecycleSeconds == 6_000) // 14_400 - 8_400
        // Awake = 36_000 - 7_200 - 600 - 0 - 6_000 = 22_200 s
        #expect(unexpectedBoot.awakeKnownUpperBoundSeconds == 22_200)

        // 4) Unavailable lifecycle data -> powered off unavailable, awake marked as upper bound
        let noLifecycleRU = SleepLog.formatReport(
            hours: 10,
            start: start,
            end: end,
            text: Text(language: .russian),
            systemEvents: systemEvents,
            ownEvents: [],
            lifecycleEvents: nil,
            journalError: nil,
            assertions: nil
        )
        #expect(noLifecycleRU.contains("Выключенное состояние: недоступно"))
        #expect(noLifecycleRU.contains("Бодрствование: ≤ "))
    }

    @Test
    func reportsPerSessionRetryConfigAndPreservesUnknownHistoricalConfig() {
        let start = Date(timeIntervalSince1970: 1_797_700_000)
        let end = start.addingTimeInterval(4 * 3600)
        let ownEvents = [
            // Session 1: custom config (2 min, limit 3), 3 retries and limit reached
            AppEvent(date: start.addingTimeInterval(100), kind: "lid", detail: "closed"),
            AppEvent(date: start.addingTimeInterval(100), kind: "sleep_retry_config", detail: "enabled=true, interval_minutes=2, max_attempts=3"),
            AppEvent(date: start.addingTimeInterval(300), kind: "sleep_request", detail: "full_wake_lid_closed, attempt=1/3"),
            AppEvent(date: start.addingTimeInterval(500), kind: "sleep_request", detail: "full_wake_lid_closed, attempt=2/3"),
            AppEvent(date: start.addingTimeInterval(700), kind: "sleep_request", detail: "full_wake_lid_closed, attempt=3/3"),
            AppEvent(date: start.addingTimeInterval(800), kind: "sleep_retry_stopped", detail: "reason=max_attempts_reached, attempts=3/3"),
            AppEvent(date: start.addingTimeInterval(1000), kind: "lid", detail: "open"),
            // Session 2: limit 0 (disabled)
            AppEvent(date: start.addingTimeInterval(2000), kind: "lid", detail: "closed"),
            AppEvent(date: start.addingTimeInterval(2000), kind: "sleep_retry_config", detail: "enabled=true, interval_minutes=5, max_attempts=0"),
            AppEvent(date: start.addingTimeInterval(2500), kind: "lid", detail: "open"),
            // Session 3: historical session without sleep_retry_config -> must stay unknown
            AppEvent(date: start.addingTimeInterval(3000), kind: "lid", detail: "closed"),
            AppEvent(date: start.addingTimeInterval(3600), kind: "lid", detail: "open")
        ]

        let reportRU = SleepLog.formatReport(
            hours: 4,
            start: start,
            end: end,
            text: Text(language: .russian),
            systemEvents: [],
            ownEvents: ownEvents,
            journalError: nil,
            assertions: nil
        )
        #expect(reportRU.contains("Повторные запросы сна: 3 (лимит достигнут; интервал: 2 мин, лимит: 3)"))
        #expect(reportRU.contains("Повторные запросы сна: 0 (отключены (лимит: 0); интервал: 5 мин)"))
        #expect(reportRU.contains("Повторные запросы сна: 0 (настройки: неизвестны)"))

        let reportEN = SleepLog.formatReport(
            hours: 4,
            start: start,
            end: end,
            text: Text(language: .english),
            systemEvents: [],
            ownEvents: ownEvents,
            journalError: nil,
            assertions: nil
        )
        #expect(reportEN.contains("Sleep retries: 3 (limit reached; interval: 2 min, limit: 3)"))
        #expect(reportEN.contains("Sleep retries: 0 (disabled (limit: 0); interval: 5 min)"))
        #expect(reportEN.contains("Sleep retries: 0 (settings: unknown)"))
    }
}
