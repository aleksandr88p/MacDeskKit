import Foundation
import Testing
@testable import MacDeskKit

@MainActor
private final class FakeOneShotTimer: OneShotTimerHandle {
    let delay: TimeInterval
    private var action: (@MainActor () -> Void)?
    private(set) var invalidated = false
    private(set) var fired = false

    init(delay: TimeInterval, action: @escaping @MainActor () -> Void) {
        self.delay = delay
        self.action = action
    }

    func invalidate() {
        invalidated = true
        action = nil
    }

    func fire() {
        guard !invalidated, let action else { return }
        fired = true
        self.action = nil
        action()
    }
}

@MainActor
private final class ControlledClock {
    var now: TimeInterval = 1_000
    func advance(by seconds: TimeInterval) { now += seconds }
}

@MainActor
private struct TestHarness {
    let clock = ControlledClock()
    let defaults: UserDefaults
    let journalDir: URL
    let controller: Controller
    var timers: [FakeOneShotTimer] = []
    var sleepRequestTimes: [TimeInterval] = []
    var simulatedLidClosed: Bool = false

    init(
        profile: Profile = .normal,
        sleepDelay: Int = 1,
        retryOnWake: Bool = true,
        retryIntervalMinutes: Int = Preferences.defaultRetryIntervalMinutes,
        retryMaxAttempts: Int = Preferences.defaultRetryMaxAttempts
    ) throws {
        let suite = "local.macdeskkit.retrytests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        var prefs = Preferences()
        prefs.profile = profile
        prefs.sleepDelay = sleepDelay
        prefs.retryOnWake = retryOnWake
        prefs.retryIntervalMinutes = retryIntervalMinutes
        prefs.retryMaxAttempts = retryMaxAttempts
        prefs.save(to: defaults)

        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let journalFile = dir.appending(path: "events.json")

        let box = HarnessBox()
        let clock = self.clock
        let controller = Controller(
            defaults: defaults,
            journalFile: journalFile,
            nowProvider: { clock.now },
            timerFactory: { delay, action in
                let timer = FakeOneShotTimer(delay: delay, action: action)
                box.timers.append(timer)
                return timer
            },
            sleepExecutor: {
                box.sleepRequestTimes.append(clock.now)
            },
            lidStateProvider: {
                box.simulatedLidClosed
            }
        )
        self.defaults = defaults
        self.journalDir = dir
        self.controller = controller
        self.box = box
    }

    private let box: HarnessBox

    var allTimers: [FakeOneShotTimer] { box.timers }
    var lastTimer: FakeOneShotTimer? { box.timers.last }
    var requestTimes: [TimeInterval] { box.sleepRequestTimes }

    func setLid(_ closed: Bool) {
        box.simulatedLidClosed = closed
        controller.handleLidChanged(closed)
    }

    func setLidRawWithoutEvent(_ closed: Bool) {
        box.simulatedLidClosed = closed
    }

    func events() throws -> [AppEvent] {
        try controller.journal.records(since: Date().addingTimeInterval(-3600))
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: journalDir)
    }
}

@MainActor
private final class HarnessBox {
    var timers: [FakeOneShotTimer] = []
    var sleepRequestTimes: [TimeInterval] = []
    var simulatedLidClosed = false
}

@MainActor
struct SleepRetryTests {
    @Test
    func initialCloseUnchangedThenTenMinuteIntervalUpToFiveRetriesAndResetOnOpen() throws {
        let h = try TestHarness(profile: .normal, sleepDelay: 1, retryOnWake: true)
        defer { h.cleanup() }

        // Initial lid close uses configured sleepDelay (1s), unchanged.
        h.setLid(true)
        let initialTimer = try #require(h.lastTimer)
        #expect(initialTimer.delay == 1)
        h.clock.advance(by: 1)
        initialTimer.fire()
        #expect(h.requestTimes.count == 1)
        h.controller.handleWillSleep()

        // Five unwanted full wakes while lid remains closed.
        for expectedAttempt in 1...5 {
            h.clock.advance(by: 30)
            h.controller.handleWake()
            #expect(h.controller.caffeine == nil)

            let retryTimer = try #require(h.lastTimer)
            #expect(retryTimer.delay == 600)
            #expect(!retryTimer.invalidated)

            h.clock.advance(by: retryTimer.delay)
            retryTimer.fire()
            #expect(h.requestTimes.count == 1 + expectedAttempt)
            #expect(h.controller.retryState.completedAttempts == expectedAttempt)

            if expectedAttempt >= 2 {
                let prev = h.requestTimes[expectedAttempt - 1]
                let curr = h.requestTimes[expectedAttempt]
                #expect(curr - prev >= 600)
            }
            h.controller.handleWillSleep()
        }

        // Sixth unwanted full wake while lid is still closed: stop retries until lid opens.
        let timerCountBeforeSixth = h.allTimers.count
        h.clock.advance(by: 30)
        h.controller.handleWake()
        #expect(h.allTimers.count == timerCountBeforeSixth)
        #expect(h.requestTimes.count == 6)

        let events = try h.events()
        #expect(events.contains { $0.kind == "sleep_request" && $0.detail == "full_wake_lid_closed, attempt=5/5" })
        #expect(events.contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=max_attempts_reached, attempts=5/5" })

        // Actual lid open resets the retry counter.
        h.setLid(false)
        #expect(h.controller.retryState.completedAttempts == 0)

        // New lid-closed session starts fresh at attempt 1/5.
        h.setLid(true)
        let secondInitial = try #require(h.lastTimer)
        h.clock.advance(by: 1)
        secondInitial.fire()
        h.controller.handleWillSleep()

        h.clock.advance(by: 15)
        h.controller.handleWake()
        let freshRetry = try #require(h.lastTimer)
        #expect(freshRetry.delay == 600)
        h.clock.advance(by: 600)
        freshRetry.fire()
        #expect(h.controller.retryState.completedAttempts == 1)
    }

    @Test
    func macOSSelfSleepCancelsPendingRetryWithoutConsumingAttempt() throws {
        let h = try TestHarness(profile: .normal, sleepDelay: 1, retryOnWake: true)
        defer { h.cleanup() }

        h.setLid(true)
        try #require(h.lastTimer).fire()
        h.controller.handleWillSleep()

        h.clock.advance(by: 20)
        h.controller.handleWake()
        let retryTimer = try #require(h.lastTimer)
        #expect(retryTimer.delay == 600)
        #expect(h.controller.caffeine == nil)

        // macOS enters sleep on its own after 3 minutes.
        h.clock.advance(by: 180)
        h.controller.handleWillSleep()
        #expect(retryTimer.invalidated)
        #expect(h.controller.retryState.completedAttempts == 0)
        #expect(h.controller.retryState.pendingAttempt == nil)

        let events = try h.events()
        #expect(events.contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=system_sleep, attempt=1/5" })
    }

    @Test
    func pendingRetryCancelsOnLidOpenPolicyChangeDisablePauseAndStop() throws {
        // 1. Lid open
        do {
            let h = try TestHarness()
            defer { h.cleanup() }
            h.setLid(true)
            try #require(h.lastTimer).fire()
            h.controller.handleWillSleep()
            h.controller.handleWake()
            let timer = try #require(h.lastTimer)
            h.setLid(false)
            #expect(timer.invalidated)
            #expect(try h.events().contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=lid_opened, attempt=1/5" })
        }

        // 2. Policy change (switch to Desktop)
        do {
            let h = try TestHarness()
            defer { h.cleanup() }
            h.setLid(true)
            try #require(h.lastTimer).fire()
            h.controller.handleWillSleep()
            h.controller.handleWake()
            let timer = try #require(h.lastTimer)
            h.controller.update { $0.profile = .desktop }
            #expect(timer.invalidated)
            #expect(try h.events().contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=policy_changed, attempt=1/5" })
        }

        // 3. Disabling retryOnWake
        do {
            let h = try TestHarness()
            defer { h.cleanup() }
            h.setLid(true)
            try #require(h.lastTimer).fire()
            h.controller.handleWillSleep()
            h.controller.handleWake()
            let timer = try #require(h.lastTimer)
            h.controller.update { $0.retryOnWake = false }
            #expect(timer.invalidated)
            #expect(try h.events().contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=retry_disabled, attempt=1/5" })
        }

        // 4. Pausing MacDeskKit
        do {
            let h = try TestHarness()
            defer { h.cleanup() }
            h.setLid(true)
            try #require(h.lastTimer).fire()
            h.controller.handleWillSleep()
            h.controller.handleWake()
            let timer = try #require(h.lastTimer)
            h.controller.update { $0.paused = true }
            #expect(timer.invalidated)
            #expect(try h.events().contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=paused, attempt=1/5" })
        }

        // 5. App stop
        do {
            let h = try TestHarness()
            defer { h.cleanup() }
            h.setLid(true)
            try #require(h.lastTimer).fire()
            h.controller.handleWillSleep()
            h.controller.handleWake()
            let timer = try #require(h.lastTimer)
            h.controller.stop()
            #expect(timer.invalidated)
            #expect(try h.events().contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=app_stop, attempt=1/5" })
        }
    }

    @Test
    func deferredFireRechecksLidStateAndSkipsIfOpened() throws {
        let h = try TestHarness()
        defer { h.cleanup() }

        h.setLid(true)
        try #require(h.lastTimer).fire()
        h.controller.handleWillSleep()

        h.controller.handleWake()
        let timer = try #require(h.lastTimer)
        #expect(h.requestTimes.count == 1)

        // Simulate lid already open when timer fires before lid notification arrived.
        h.setLidRawWithoutEvent(false)
        h.clock.advance(by: 600)
        timer.fire()
        #expect(h.requestTimes.count == 1)
        #expect(h.controller.retryState.completedAttempts == 0)
        #expect(try h.events().contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=lid_opened, attempt=1/5" })
    }

    @Test
    func desktopProfileNeverSchedulesSleepOrRetries() throws {
        let h = try TestHarness(profile: .desktop, sleepDelay: 1, retryOnWake: true)
        defer { h.cleanup() }

        h.setLid(true)
        #expect(h.allTimers.isEmpty)
        #expect(h.requestTimes.isEmpty)

        h.controller.handleWake()
        #expect(h.allTimers.isEmpty)
        #expect(h.requestTimes.isEmpty)
    }

    @Test
    func usesCustomIntervalAndLimitAndAppliesChangesOnNextSession() throws {
        let h = try TestHarness(profile: .normal, sleepDelay: 1, retryOnWake: true, retryIntervalMinutes: 2, retryMaxAttempts: 3)
        defer { h.cleanup() }

        h.setLid(true)
        try #require(h.lastTimer).fire()
        h.controller.handleWillSleep()

        // Change settings mid-session: current session must keep 2 min / 3 attempts.
        h.controller.update {
            $0.retryIntervalMinutes = 15
            $0.retryMaxAttempts = 1
        }

        for attempt in 1...3 {
            h.clock.advance(by: 20)
            h.controller.handleWake()
            let timer = try #require(h.lastTimer)
            #expect(timer.delay == 120)
            h.clock.advance(by: 120)
            timer.fire()
            #expect(h.controller.retryState.completedAttempts == attempt)
            h.controller.handleWillSleep()
        }

        // Fourth wake hits the 3-attempt limit of the current session.
        let timersBeforeFourth = h.allTimers.count
        h.clock.advance(by: 20)
        h.controller.handleWake()
        #expect(h.allTimers.count == timersBeforeFourth)
        let events = try h.events()
        #expect(events.contains { $0.kind == "sleep_retry_config" && $0.detail == "enabled=true, interval_minutes=2, max_attempts=3" })
        #expect(events.contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=max_attempts_reached, attempts=3/3" })

        // Next closed-lid session picks up 15 min / 1 attempt without restart.
        h.setLid(false)
        h.setLid(true)
        try #require(h.lastTimer).fire()
        h.controller.handleWillSleep()

        h.clock.advance(by: 20)
        h.controller.handleWake()
        let nextTimer = try #require(h.lastTimer)
        #expect(nextTimer.delay == 900)
        h.clock.advance(by: 900)
        nextTimer.fire()
        h.controller.handleWillSleep()

        let timersBeforeSecond = h.allTimers.count
        h.clock.advance(by: 20)
        h.controller.handleWake()
        #expect(h.allTimers.count == timersBeforeSecond)
        #expect(try h.events().contains { $0.kind == "sleep_retry_stopped" && $0.detail == "reason=max_attempts_reached, attempts=1/1" })
    }

    @Test
    func zeroMaxAttemptsDisablesRetriesButKeepsInitialLidCloseSleep() throws {
        let h = try TestHarness(profile: .normal, sleepDelay: 1, retryOnWake: true, retryIntervalMinutes: 5, retryMaxAttempts: 0)
        defer { h.cleanup() }

        // Initial lid-close sleep still fires normally.
        h.setLid(true)
        let initialTimer = try #require(h.lastTimer)
        #expect(initialTimer.delay == 1)
        h.clock.advance(by: 1)
        initialTimer.fire()
        #expect(h.requestTimes.count == 1)
        h.controller.handleWillSleep()

        // Subsequent unwanted full wake schedules no retry.
        let timersAfterInitial = h.allTimers.count
        h.clock.advance(by: 30)
        h.controller.handleWake()
        #expect(h.allTimers.count == timersAfterInitial)
        #expect(h.requestTimes.count == 1)
        #expect(try h.events().contains { $0.kind == "sleep_retry_config" && $0.detail == "enabled=true, interval_minutes=5, max_attempts=0" })
    }

    @Test
    func persistsSanitizesAndResetsRetrySettings() throws {
        let defaults = try #require(UserDefaults(suiteName: "local.macdeskkit.retry.prefs.\(UUID().uuidString)"))
        // Legacy JSON without new keys falls back to 10 min / 5 attempts.
        let legacy = Data(#"{"profile":"Normal","retryOnWake":true}"#.utf8)
        defaults.set(legacy, forKey: Preferences.key)
        var loaded = Preferences.load(from: defaults)
        #expect(loaded.retryIntervalMinutes == 10)
        #expect(loaded.retryMaxAttempts == 5)

        // Invalid values are sanitized to defaults.
        let invalid = Data(#"{"retryIntervalMinutes":99,"retryMaxAttempts":-3}"#.utf8)
        defaults.set(invalid, forKey: Preferences.key)
        loaded = Preferences.load(from: defaults)
        #expect(loaded.retryIntervalMinutes == 10)
        #expect(loaded.retryMaxAttempts == 5)

        // Persist custom values and reset only retry defaults via Controller.
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let controller = Controller(defaults: defaults, journalFile: dir.appending(path: "events.json"))
        controller.update {
            $0.retryIntervalMinutes = 30
            $0.retryMaxAttempts = 10
            $0.dockEnabled = true
        }
        let persisted = Preferences.load(from: defaults)
        #expect(persisted.retryIntervalMinutes == 30)
        #expect(persisted.retryMaxAttempts == 10)

        controller.resetRetryDefaults()
        let afterReset = Preferences.load(from: defaults)
        #expect(afterReset.retryIntervalMinutes == 10)
        #expect(afterReset.retryMaxAttempts == 5)
        #expect(afterReset.dockEnabled)
    }
}
