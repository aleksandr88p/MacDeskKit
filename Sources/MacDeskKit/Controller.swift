import AppKit

struct SleepRetryState {
    enum ScheduleDecision: Equatable {
        case ignored
        case alreadyPending
        case schedule(attempt: Int, maxAttempts: Int, delay: TimeInterval)
        case stopped(reason: String, attempts: Int, maxAttempts: Int)
    }

    enum FireDecision: Equatable {
        case none
        case execute(attempt: Int, maxAttempts: Int)
        case cancelled(attempt: Int, maxAttempts: Int, reason: String)
    }

    struct CancelEvent: Equatable {
        let attempt: Int
        let maxAttempts: Int
        let reason: String
    }

    private(set) var sessionIntervalMinutes = Preferences.defaultRetryIntervalMinutes
    private(set) var sessionMaxAttempts = Preferences.defaultRetryMaxAttempts
    private(set) var hasActiveSession = false
    private(set) var completedAttempts = 0
    private(set) var pendingAttempt: Int?
    private(set) var lastAttemptAt: TimeInterval?

    var sessionIntervalSeconds: TimeInterval {
        TimeInterval(max(1, sessionIntervalMinutes) * 60)
    }

    mutating func beginSession(intervalMinutes: Int, maxAttempts: Int) {
        sessionIntervalMinutes = Preferences.retryIntervalOptions.contains(intervalMinutes)
            ? intervalMinutes
            : Preferences.defaultRetryIntervalMinutes
        sessionMaxAttempts = Preferences.retryMaxAttemptsOptions.contains(maxAttempts)
            ? maxAttempts
            : Preferences.defaultRetryMaxAttempts
        hasActiveSession = true
        completedAttempts = 0
        pendingAttempt = nil
        lastAttemptAt = nil
    }

    mutating func scheduleAfterFullWake(now: TimeInterval, eligible: Bool) -> ScheduleDecision {
        guard eligible else { return .ignored }
        guard sessionMaxAttempts > 0 else { return .ignored }
        guard pendingAttempt == nil else { return .alreadyPending }
        guard completedAttempts < sessionMaxAttempts else {
            return .stopped(reason: "max_attempts_reached", attempts: completedAttempts, maxAttempts: sessionMaxAttempts)
        }
        let interval = sessionIntervalSeconds
        let elapsedSinceLast = lastAttemptAt.map { max(0, now - $0) }
        let remainingMinimum = elapsedSinceLast.map { max(0, interval - $0) } ?? 0
        let delay = max(interval, remainingMinimum)
        let attempt = completedAttempts + 1
        pendingAttempt = attempt
        return .schedule(attempt: attempt, maxAttempts: sessionMaxAttempts, delay: delay)
    }

    mutating func firePending(now: TimeInterval, eligible: Bool, cancelReason: String) -> FireDecision {
        guard let attempt = pendingAttempt else { return .none }
        pendingAttempt = nil
        guard eligible, sessionMaxAttempts > 0 else {
            return .cancelled(attempt: attempt, maxAttempts: sessionMaxAttempts, reason: cancelReason)
        }
        completedAttempts = attempt
        lastAttemptAt = now
        return .execute(attempt: attempt, maxAttempts: sessionMaxAttempts)
    }

    mutating func cancelPending(reason: String) -> CancelEvent? {
        guard let attempt = pendingAttempt else { return nil }
        pendingAttempt = nil
        return CancelEvent(attempt: attempt, maxAttempts: sessionMaxAttempts, reason: reason)
    }

    mutating func resetForLidOpen() -> CancelEvent? {
        let cancelled = cancelPending(reason: "lid_opened")
        hasActiveSession = false
        completedAttempts = 0
        lastAttemptAt = nil
        return cancelled
    }
}

@MainActor
protocol OneShotTimerHandle: AnyObject {
    func invalidate()
}

@MainActor
private final class RunLoopOneShotTimer: OneShotTimerHandle {
    private var timer: Timer?

    init(delay: TimeInterval, action: @escaping @MainActor () -> Void) {
        let timer = Timer(timeInterval: delay, repeats: false) { _ in
            MainActor.assumeIsolated { action() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func invalidate() {
        timer?.invalidate()
        timer = nil
    }
}

@MainActor
final class Controller {
    private enum SleepReason: String {
        case manual
        case lidClosed = "lid_closed"
        case fullWake = "full_wake_lid_closed"
    }

    let power = SystemPower()
    let pointerTap: PointerEventTap
    let dock: DockLock
    let cursorPortal: CursorPortal
    let journal: Journal
    private let defaults: UserDefaults
    private let nowProvider: () -> TimeInterval
    private let timerFactory: (TimeInterval, @escaping @MainActor () -> Void) -> OneShotTimerHandle
    private var sleepExecutor: (() throws -> Void)?
    private var lidStateProvider: (() -> Bool?)?
    private(set) var preferences: Preferences
    private(set) var caffeine: CaffeineMode?
    private(set) var expiry: Date?
    private(set) var lidClosed: Bool?
    private(set) var systemAwake = true
    private(set) var lastIssue: String?
    private(set) var lastSleepResult: String?
    var changed: (() -> Void)?

    private var manualCaffeine: CaffeineMode?
    private var autoCaffeineSuppressed = false
    private var suspendedForSleep = false
    private var seenBattery = false
    private var expiryTimer: Timer?
    private var sleepTimer: OneShotTimerHandle?
    private var pendingSleepReason: SleepReason?
    private var refreshTask: DispatchWorkItem?
    private(set) var retryState = SleepRetryState()
    private var displayObserver: NSObjectProtocol?
    private var started = false

    init(
        defaults: UserDefaults = .standard,
        journalFile: URL = Journal.appFile,
        nowProvider: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        timerFactory: @escaping (TimeInterval, @escaping @MainActor () -> Void) -> OneShotTimerHandle = { delay, action in
            RunLoopOneShotTimer(delay: delay, action: action)
        },
        sleepExecutor: (() throws -> Void)? = nil,
        lidStateProvider: (() -> Bool?)? = nil
    ) {
        let pointerTap = PointerEventTap()
        self.pointerTap = pointerTap
        self.dock = DockLock(makeTap: { [weak pointerTap] in pointerTap?.acquire(for: .dockLock) })
        self.cursorPortal = CursorPortal(makeTap: { [weak pointerTap] in pointerTap?.acquire(for: .cursorPortal) })
        self.defaults = defaults
        self.nowProvider = nowProvider
        self.timerFactory = timerFactory
        self.sleepExecutor = sleepExecutor
        self.lidStateProvider = lidStateProvider
        preferences = Preferences.load(from: defaults)
        journal = Journal(file: journalFile)
    }

    var text: Text { Text(language: preferences.language) }

    func start() {
        guard !started else { return }
        started = true
        power.onLid = { [weak self] in self?.handleLidChanged($0) }
        power.onBattery = { [weak self] in self?.powerChanged() }
        power.onWake = { [weak self] in self?.handleWake() }
        power.onWillSleep = { [weak self] in self?.handleWillSleep() }
        pointerTap.onEvent = { [weak self] type, event in
            guard let self else { return }
            if self.cursorPortal.handle(type, event: event) {
                return
            }
            if type == .mouseMoved, self.dock.state == .active {
                self.dock.handle(type, event: event)
            }
        }
        pointerTap.onTapRecovery = { [weak self] reason, recovered in
            guard let self else { return }
            self.record("pointer_tap_recovery", "reason=\(reason), recovered=\(recovered)")
            if !recovered {
                self.refreshDock()
                self.refreshCursorPortal()
            }
        }
        dock.onState = { [weak self] state, count in
            self?.record("dock_state", "\(state.rawValue), blocked_in_session=\(count)")
            self?.changed?()
        }
        dock.onTapRecovery = { [weak self] reason, recovered in
            self?.record("dock_tap_recovery", "reason=\(reason), recovered=\(recovered)")
        }
        cursorPortal.onState = { [weak self] state in
            self?.record("cursor_portal_state", state.rawValue)
            self?.changed?()
        }
        let failures = power.start()
        lidClosed = power.lidClosed
        seenBattery = power.onBatteryPower
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.record("displays_changed", "screens=\(NSScreen.screens.count)")
                self?.refreshDockAfterTopologyChange()
            }
        }
        record("launch", "profile=\(preferences.profile.rawValue), lid=\(lidStatus)")
        if !failures.isEmpty { reportIssue(failures.joined(separator: ", ")) }
        applyCaffeine()
        refreshDock()
        refreshCursorPortal()
    }

    func stop() {
        guard started else {
            cancelSleep(reason: "app_stop")
            return
        }
        started = false
        if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) }
        displayObserver = nil
        refreshTask?.cancel()
        refreshTask = nil
        stopDockMeasurement()
        cancelSleep(reason: "app_stop")
        clearManualCaffeine()
        cursorPortal.suspend()
        dock.suspend()
        power.stop()
        record("quit", "Cursor Portal, Dock Lock, and Caffeine released")
    }

    func update(_ change: (inout Preferences) -> Void) {
        let previous = preferences
        change(&preferences)
        preferences.save(to: defaults)
        if preferences.profile != previous.profile {
            clearManualCaffeine()
            autoCaffeineSuppressed = false
            suspendedForSleep = false
            record("profile", preferences.profile.rawValue)
        }
        if preferences.effectiveLidPolicy != previous.effectiveLidPolicy {
            cancelSleep(reason: "policy_changed")
        } else if preferences.paused, !previous.paused {
            cancelSleep(reason: "paused")
        } else if !preferences.retryOnWake, previous.retryOnWake, pendingSleepReason == .fullWake {
            cancelSleep(reason: "retry_disabled")
        } else if preferences.sleepDelay != previous.sleepDelay, pendingSleepReason == .lidClosed {
            cancelSleep(reason: "delay_changed")
        }
        if preferences.paused, !previous.paused {
            clearManualCaffeine()
            record("paused", "true")
        } else if previous.paused, !preferences.paused {
            record("paused", "false")
        }
        applyCaffeine()
        refreshDock()
        refreshCursorPortal()
        changed?()
    }

    func setDockEnabled(_ enabled: Bool) {
        preferences.dockEnabled = enabled
        preferences.save(to: defaults)
        record("dock_option", enabled ? "on" : "off")
        refreshDock(prompt: enabled)
        changed?()
    }

    func setCursorPortalEnabled(_ enabled: Bool) {
        preferences.cursorPortalEnabled = enabled
        preferences.save(to: defaults)
        record("cursor_portal_option", enabled ? "on" : "off")
        refreshCursorPortal(prompt: enabled)
        changed?()
    }

    func refreshDock(prompt: Bool = false) {
        dock.configure(
            enabled: preferences.dockEnabled && !preferences.paused,
            lidClosed: lidClosed, prompt: prompt
        )
    }

    func refreshCursorPortal(prompt: Bool = false) {
        cursorPortal.configure(
            enabled: preferences.cursorPortalEnabled && !preferences.paused,
            prompt: prompt
        )
    }

    func startDockMeasurement() {
        if let detail = dock.startMeasurement() {
            record("dock_measurement_start", detail)
        } else if dock.measurement == nil {
            record("dock_measurement_unavailable", "tap=\(dock.state.rawValue)")
        }
    }

    func stopDockMeasurement() {
        guard let (detail, samples) = dock.stopMeasurement() else { return }
        record("dock_measurement_stop", detail)
        if !samples.isEmpty { record("dock_measurement_samples", samples) }
    }

    func startCaffeine(_ mode: CaffeineMode, minutes: Int?) {
        guard !preferences.paused, preferences.profile == .desktop || lidClosed != true,
              !preferences.stopOnBattery || !power.onBatteryPower else {
            reportIssue(text("Caffeine отключён текущими условиями.", "Caffeine is disabled by the current policy."))
            return
        }
        preferences.lastManualCaffeineMode = mode
        preferences.lastManualCaffeineMinutes = minutes
        preferences.save(to: defaults)
        clearManualCaffeine()
        autoCaffeineSuppressed = false
        suspendedForSleep = false
        manualCaffeine = mode
        if let minutes {
            expiry = Date().addingTimeInterval(Double(minutes) * 60)
            let timer = Timer(timeInterval: Double(minutes) * 60, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkExpiry() }
            }
            expiryTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        record("caffeine_start", "\(mode.rawValue), minutes=\(minutes.map(String.init) ?? "unlimited")")
        applyCaffeine()
    }

    func startLastManualCaffeine() {
        startCaffeine(preferences.lastManualCaffeineMode, minutes: preferences.lastManualCaffeineMinutes)
    }

    func stopCaffeine() {
        clearManualCaffeine()
        autoCaffeineSuppressed = true
        record("caffeine_stop", "manual")
        applyCaffeine()
    }

    func resetRetryDefaults() {
        update {
            $0.retryIntervalMinutes = Preferences.defaultRetryIntervalMinutes
            $0.retryMaxAttempts = Preferences.defaultRetryMaxAttempts
        }
    }

    func sleepNow() {
        cancelSleep(reason: "manual_sleep")
        requestSleep(reason: .manual)
    }

    private func clearManualCaffeine() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        expiry = nil
        manualCaffeine = nil
    }

    private func checkExpiry() {
        if let expiry, expiry <= Date() {
            clearManualCaffeine()
            autoCaffeineSuppressed = true
            record("caffeine_stop", "timer")
        }
        applyCaffeine()
    }

    private func applyCaffeine() {
        let desired: CaffeineMode?
        if preferences.paused || suspendedForSleep ||
            (lidClosed == true && preferences.profile != .desktop) ||
            (preferences.stopOnBattery && power.onBatteryPower) {
            desired = nil
        } else {
            desired = manualCaffeine ?? (autoCaffeineSuppressed ? nil : preferences.profile.caffeine)
        }
        if caffeine != desired || (desired == nil && !power.assertionIDs.isEmpty) {
            do {
                try power.setAssertion(desired)
                caffeine = desired
                record("power_assertion", desired?.rawValue ?? "released")
            } catch {
                reportIssue(error.localizedDescription)
            }
        }
        changed?()
    }

    func handleLidChanged(_ closed: Bool) {
        guard lidClosed != closed else { return }
        lidClosed = closed
        record("lid", lidStatus)
        if closed {
            retryState.beginSession(
                intervalMinutes: preferences.retryIntervalMinutes,
                maxAttempts: preferences.retryMaxAttempts
            )
            record(
                "sleep_retry_config",
                "enabled=\(preferences.retryOnWake), interval_minutes=\(retryState.sessionIntervalMinutes), max_attempts=\(retryState.sessionMaxAttempts)"
            )
            if preferences.profile != .desktop { clearManualCaffeine() }
            if !preferences.paused, preferences.effectiveLidPolicy == .sleep {
                suspendedForSleep = true
                scheduleLidClosedSleep()
            }
        } else {
            let cancelledRetry = retryState.resetForLidOpen()
            cancelSleep(reason: "lid_opened", alreadyCancelledRetry: cancelledRetry)
            suspendedForSleep = false
        }
        applyCaffeine()
        refreshDockAfterTopologyChange()
    }

    func handleWillSleep() {
        systemAwake = false
        // A scheduled retry is unnecessary when macOS has already entered its sleep sequence.
        cancelSleep(reason: "system_sleep")
        cursorPortal.suspend(.waiting)
        dock.suspend(.waiting)
    }

    private var currentLidClosed: Bool? {
        lidStateProvider?() ?? power.lidClosed
    }

    private var lidStatus: String {
        lidClosed.map { $0 ? "closed" : "open" } ?? "unknown"
    }

    private func powerChanged() {
        let onBattery = power.onBatteryPower
        guard seenBattery != onBattery else { return }
        seenBattery = onBattery
        record("power_source", onBattery ? "battery" : "external")
        if onBattery, preferences.stopOnBattery { clearManualCaffeine() }
        applyCaffeine()
    }

    func handleWake() {
        systemAwake = true
        let observedLid = currentLidClosed
        if let observedLid, lidClosed != observedLid { handleLidChanged(observedLid) }
        record("full_wake_callback", "lid=\(lidStatus)")
        suspendedForSleep = false
        checkExpiry()
        refreshDockAfterTopologyChange()
        guard sleepTimer == nil else { return }
        if observedLid == true, !retryState.hasActiveSession {
            retryState.beginSession(
                intervalMinutes: preferences.retryIntervalMinutes,
                maxAttempts: preferences.retryMaxAttempts
            )
            record(
                "sleep_retry_config",
                "enabled=\(preferences.retryOnWake), interval_minutes=\(retryState.sessionIntervalMinutes), max_attempts=\(retryState.sessionMaxAttempts)"
            )
        }
        let eligible = preferences.retryOnWake && !preferences.paused &&
            preferences.effectiveLidPolicy == .sleep && observedLid == true && systemAwake
        switch retryState.scheduleAfterFullWake(now: nowProvider(), eligible: eligible) {
        case .ignored, .alreadyPending:
            return
        case let .stopped(reason, attempts, maxAttempts):
            record("sleep_retry_stopped", "reason=\(reason), attempts=\(attempts)/\(maxAttempts)")
            return
        case let .schedule(attempt, maxAttempts, delay):
            pendingSleepReason = .fullWake
            sleepTimer = timerFactory(delay) { [weak self] in
                self?.fireScheduledRetry()
            }
            record("sleep_pending", "\(SleepReason.fullWake.rawValue), attempt=\(attempt)/\(maxAttempts), delay_seconds=\(Int(delay.rounded()))")
        }
    }

    private func refreshDockAfterTopologyChange() {
        refreshTask?.cancel()
        refreshTask = nil
        refreshDock()
        refreshCursorPortal()
        guard !preferences.paused,
              (preferences.dockEnabled && lidClosed == false) || preferences.cursorPortalEnabled else { return }
        // The lid or display notification can arrive before WindowServer finishes updating displays.
        let task = DispatchWorkItem { [weak self] in
            self?.refreshTask = nil
            self?.refreshDock()
            self?.refreshCursorPortal()
        }
        refreshTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500), execute: task)
    }

    private func cancelSleep(reason: String, alreadyCancelledRetry: SleepRetryState.CancelEvent? = nil) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        pendingSleepReason = nil
        if let cancelled = alreadyCancelledRetry ?? retryState.cancelPending(reason: reason) {
            record("sleep_retry_stopped", "reason=\(cancelled.reason), attempt=\(cancelled.attempt)/\(cancelled.maxAttempts)")
        }
    }

    private func scheduleLidClosedSleep() {
        guard sleepTimer == nil else { return }
        if preferences.sleepDelay == 0 { requestSleep(reason: .lidClosed); return }
        pendingSleepReason = .lidClosed
        sleepTimer = timerFactory(Double(preferences.sleepDelay)) { [weak self] in
            self?.sleepTimer = nil
            self?.pendingSleepReason = nil
            self?.requestSleep(reason: .lidClosed)
        }
        record("sleep_pending", "\(SleepReason.lidClosed.rawValue), delay_seconds=\(preferences.sleepDelay)")
    }

    private func fireScheduledRetry() {
        sleepTimer = nil
        pendingSleepReason = nil
        let cancelReason = retryIneligibilityReason()
        let decision = retryState.firePending(
            now: nowProvider(),
            eligible: cancelReason == nil,
            cancelReason: cancelReason ?? "ineligible"
        )
        switch decision {
        case .none:
            return
        case let .cancelled(attempt, maxAttempts, reason):
            suspendedForSleep = false
            record("sleep_retry_stopped", "reason=\(reason), attempt=\(attempt)/\(maxAttempts)")
            applyCaffeine()
        case let .execute(attempt, maxAttempts):
            requestSleep(reason: .fullWake, retryAttempt: (attempt, maxAttempts))
        }
    }

    private func retryIneligibilityReason() -> String? {
        if preferences.paused { return "paused" }
        if !preferences.retryOnWake { return "retry_disabled" }
        if preferences.effectiveLidPolicy != .sleep { return "policy_changed" }
        if currentLidClosed != true { return "lid_opened" }
        if !systemAwake { return "system_sleep" }
        return nil
    }

    private func requestSleep(reason: SleepReason, retryAttempt: (Int, Int)? = nil) {
        guard reason == .manual || (
            !preferences.paused && preferences.effectiveLidPolicy == .sleep && currentLidClosed == true &&
            (reason != .fullWake || (preferences.retryOnWake && systemAwake))
        ) else {
            suspendedForSleep = false
            record("sleep_cancelled", reason.rawValue)
            applyCaffeine()
            return
        }
        suspendedForSleep = true
        if let retryAttempt {
            record("sleep_request", "\(reason.rawValue), attempt=\(retryAttempt.0)/\(retryAttempt.1)")
        } else {
            record("sleep_request", reason.rawValue)
        }
        do {
            if let sleepExecutor {
                try sleepExecutor()
            } else {
                try power.requestSleep()
            }
            caffeine = nil
            lastSleepResult = text("Запрос сна принят macOS", "macOS accepted the sleep request")
            record("sleep_request_result", "accepted")
        } catch {
            suspendedForSleep = false
            lastSleepResult = text("Запрос сна отклонён", "Sleep request failed")
            reportIssue(error.localizedDescription)
            applyCaffeine()
        }
        changed?()
    }

    private func reportIssue(_ message: String) {
        lastIssue = message
        record("error", message)
        changed?()
    }

    private func record(_ kind: String, _ detail: String) {
        do { try journal.record(kind, detail) } catch { lastIssue = error.localizedDescription }
    }

    func reportInput(hours: Int) -> (
        events: [AppEvent],
        initialLidClosedAt: Date?,
        initialRetryConfig: SessionRetryConfig?,
        issue: String?
    ) {
        let end = Date()
        var records: [AppEvent]
        let initialLidClosedAt: Date?
        let initialRetryConfig: SessionRetryConfig?
        do {
            let loaded = try journal.recordsWithLidContext(since: end.addingTimeInterval(-Double(hours) * 3600))
            records = loaded.events
            initialLidClosedAt = loaded.initialLidClosedAt
            initialRetryConfig = loaded.initialRetryConfig
        } catch {
            return ([], nil, nil, error.localizedDescription)
        }
        records.append(AppEvent(date: end, kind: "dock_runtime", detail: "\(dock.state.rawValue), blocked_in_session=\(dock.blocked)"))
        return (records, initialLidClosedAt, initialRetryConfig, nil)
    }
}
