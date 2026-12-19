import AppKit

@MainActor
final class Controller {
    let power = SystemPower()
    let dock = DockLock()
    let journal: Journal
    private let defaults: UserDefaults
    private(set) var preferences: Preferences
    private(set) var caffeine: CaffeineMode?
    private(set) var expiry: Date?
    private(set) var lidClosed: Bool?
    private(set) var lastIssue: String?
    private(set) var lastSleepResult: String?
    var changed: (() -> Void)?

    private var manualCaffeine: CaffeineMode?
    private var autoCaffeineSuppressed = false
    private var suspendedForSleep = false
    private var acceptedLidSleep = false
    private var seenBattery = false
    private var expiryTimer: Timer?
    private var sleepTimer: Timer?
    private var refreshTask: DispatchWorkItem?
    private var repeatTimes: [ContinuousClock.Instant] = []
    private var displayObserver: NSObjectProtocol?
    private var started = false

    init(defaults: UserDefaults = .standard, journalFile: URL = Journal.appFile) {
        self.defaults = defaults
        preferences = Preferences.load(from: defaults)
        journal = Journal(file: journalFile)
    }

    var text: Text { Text(language: preferences.language) }

    func start() {
        guard !started else { return }
        started = true
        power.onLid = { [weak self] in self?.lidChanged($0) }
        power.onBattery = { [weak self] in self?.powerChanged() }
        power.onWake = { [weak self] in self?.woke() }
        power.onWillSleep = { [weak self] in
            // A scheduled retry is unnecessary when macOS has already entered its sleep sequence.
            self?.cancelSleep()
            self?.dock.suspend(.waiting)
        }
        dock.onState = { [weak self] state, count in
            self?.record("dock_state", "\(state.rawValue), blocked_in_session=\(count)")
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
    }

    func stop() {
        guard started else { return }
        started = false
        if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) }
        displayObserver = nil
        refreshTask?.cancel()
        refreshTask = nil
        cancelSleep()
        clearManualCaffeine()
        dock.suspend()
        power.stop()
        record("quit", "Dock Lock and Caffeine released")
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
        if preferences.effectiveLidPolicy != previous.effectiveLidPolicy ||
            preferences.sleepDelay != previous.sleepDelay || preferences.paused != previous.paused {
            cancelSleep()
            acceptedLidSleep = false
        }
        if preferences.paused, !previous.paused {
            clearManualCaffeine()
            record("paused", "true")
        } else if previous.paused, !preferences.paused {
            record("paused", "false")
        }
        applyCaffeine()
        refreshDock()
        changed?()
    }

    func setDockEnabled(_ enabled: Bool) {
        preferences.dockEnabled = enabled
        preferences.save(to: defaults)
        record("dock_option", enabled ? "on" : "off")
        refreshDock(prompt: enabled)
        changed?()
    }

    func refreshDock(prompt: Bool = false) {
        dock.configure(
            enabled: preferences.dockEnabled && !preferences.paused,
            lidClosed: lidClosed, prompt: prompt
        )
    }

    func startCaffeine(_ mode: CaffeineMode, minutes: Int?) {
        guard !preferences.paused, preferences.profile == .desktop || lidClosed != true,
              !preferences.stopOnBattery || !power.onBatteryPower else {
            reportIssue(text("Caffeine отключён текущими условиями.", "Caffeine is disabled by the current policy."))
            return
        }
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

    func stopCaffeine() {
        clearManualCaffeine()
        autoCaffeineSuppressed = true
        record("caffeine_stop", "manual")
        applyCaffeine()
    }

    func sleepNow() {
        cancelSleep()
        requestSleep(reason: "manual", requireClosed: false)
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

    private func lidChanged(_ closed: Bool) {
        guard lidClosed != closed else { return }
        lidClosed = closed
        record("lid", lidStatus)
        if closed {
            if preferences.profile != .desktop { clearManualCaffeine() }
            if !preferences.paused, preferences.effectiveLidPolicy == .sleep {
                suspendedForSleep = true
                scheduleSleep(reason: "lid_closed")
            }
        } else {
            cancelSleep()
            suspendedForSleep = false
            acceptedLidSleep = false
        }
        applyCaffeine()
        refreshDockAfterTopologyChange()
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

    private func woke() {
        let observedLid = power.lidClosed
        if let observedLid, lidClosed != observedLid { lidChanged(observedLid) }
        record("full_wake_callback", "lid=\(lidStatus)")
        suspendedForSleep = false
        checkExpiry()
        refreshDockAfterTopologyChange()
        guard preferences.retryOnWake, !preferences.paused, preferences.effectiveLidPolicy == .sleep,
              observedLid == true, acceptedLidSleep, power.hasAwakeExternalDisplay, sleepTimer == nil else { return }
        let now = ContinuousClock.now
        repeatTimes.removeAll { $0.duration(to: now) >= .seconds(60) }
        guard repeatTimes.count < 3 else {
            record("sleep_retry_skipped", "rate_limit")
            return
        }
        repeatTimes.append(now)
        scheduleSleep(reason: "full_wake_lid_closed")
    }

    private func refreshDockAfterTopologyChange() {
        refreshTask?.cancel()
        refreshTask = nil
        refreshDock()
        guard lidClosed == false, preferences.dockEnabled, !preferences.paused else { return }
        // The lid notification can arrive before WindowServer finishes adding the built-in display.
        let task = DispatchWorkItem { [weak self] in
            self?.refreshTask = nil
            self?.refreshDock()
        }
        refreshTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500), execute: task)
    }

    private func cancelSleep() {
        sleepTimer?.invalidate()
        sleepTimer = nil
    }

    private func scheduleSleep(reason: String) {
        guard sleepTimer == nil else { return }
        if preferences.sleepDelay == 0 { requestSleep(reason: reason, requireClosed: true); return }
        let timer = Timer(timeInterval: Double(preferences.sleepDelay), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sleepTimer = nil
                self?.requestSleep(reason: reason, requireClosed: true)
            }
        }
        sleepTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        record("sleep_pending", "\(reason), delay_seconds=\(preferences.sleepDelay)")
    }

    private func requestSleep(reason: String, requireClosed: Bool) {
        guard !requireClosed || (!preferences.paused && preferences.effectiveLidPolicy == .sleep && power.lidClosed == true) else {
            suspendedForSleep = false
            record("sleep_cancelled", reason)
            applyCaffeine()
            return
        }
        suspendedForSleep = true
        record("sleep_request", reason)
        do {
            try power.requestSleep()
            caffeine = nil
            acceptedLidSleep = requireClosed
            lastSleepResult = text("Запрос сна принят macOS", "macOS accepted the sleep request")
            record("sleep_request_result", "accepted")
        } catch {
            suspendedForSleep = false
            acceptedLidSleep = false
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

    func reportInput(hours: Int) -> (events: [AppEvent], issue: String?) {
        let end = Date()
        var records: [AppEvent]
        do {
            records = try journal.records(since: end.addingTimeInterval(-Double(hours) * 3600))
        } catch {
            return ([], error.localizedDescription)
        }
        records.append(AppEvent(date: end, kind: "dock_runtime", detail: "\(dock.state.rawValue), blocked_in_session=\(dock.blocked)"))
        return (records, nil)
    }
}
