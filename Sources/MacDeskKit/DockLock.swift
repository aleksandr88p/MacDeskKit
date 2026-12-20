import AppKit
@preconcurrency import ApplicationServices
import DockFilterCore

@MainActor
final class DockLock {
    enum State: String {
        case off, waiting, permission, unavailable, active
    }

    final class Tap {
        let isEnabled: () -> Bool
        let enable: () -> Void
        let invalidate: () -> Void

        init(isEnabled: @escaping () -> Bool, enable: @escaping () -> Void, invalidate: @escaping () -> Void) {
            self.isEnabled = isEnabled
            self.enable = enable
            self.invalidate = invalidate
        }
    }

    var onState: ((State, UInt64) -> Void)?
    var onTapRecovery: ((String, Bool) -> Void)?
    var state: State {
        guard reportedState == .active else { return reportedState }
        return tap?.isEnabled() == true ? .active : .unavailable
    }
    private(set) var blocked: UInt64 = 0
    private(set) var measurement: DockMeasurement?
    private var reportedState = State.off
    private var filter: EdgeFilter?
    private var tap: Tap?
    private var pendingDisableReason: String?
    private let makeTap: (() -> Tap?)?

    init(makeTap: (() -> Tap?)? = nil) {
        self.makeTap = makeTap
    }

    func configure(enabled: Bool, lidClosed: Bool?, prompt: Bool = false) {
        guard enabled else { suspend(.off); return }
        guard lidClosed == false, NSScreen.screensHaveSeparateSpaces,
              (UserDefaults(suiteName: "com.apple.dock")?.string(forKey: "orientation") ?? "bottom") == "bottom" else {
            suspend(.waiting)
            return
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else {
            suspend(.waiting)
            return
        }
        let screens = ids.prefix(Int(count)).filter { CGDisplayIsInMirrorSet($0) == 0 }
        let otherScreens = screens.filter { CGDisplayIsBuiltin($0) == 0 }
        guard screens.contains(where: { CGDisplayIsBuiltin($0) != 0 }), !otherScreens.isEmpty else {
            suspend(.waiting)
            return
        }
        let filter = EdgeFilter(externalDisplays: otherScreens.map(CGDisplayBounds), displays: screens.map(CGDisplayBounds))
        guard filter.hasProtectedEdges else { suspend(.waiting); return }
        guard AXIsProcessTrusted() else {
            if prompt {
                let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            }
            suspend(.permission)
            return
        }

        configure(filter: filter)
    }

    func configure(filter: EdgeFilter) {
        self.filter = filter
        if let tap {
            if !tap.isEnabled() { recoverTap(tap, reason: pendingDisableReason ?? "disabled_on_refresh") }
            return
        }
        if let makeTap {
            tap = makeTap()
        } else {
            tap = startTap()
        }
        guard tap?.isEnabled() == true else { suspend(.unavailable); return }
        transition(.active)
    }

    func suspend(_ state: State = .off) {
        tap?.invalidate()
        tap = nil
        pendingDisableReason = nil
        filter = nil
        transition(state)
    }

    private func startTap() -> Tap? {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: 1 << CGEventType.mouseMoved.rawValue,
            callback: { _, type, event, context in
                if let context {
                    MainActor.assumeIsolated {
                        Unmanaged<DockLock>.fromOpaque(context).takeUnretainedValue().handle(type, event: event)
                    }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: context
        ) else { return nil }
        guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return Tap(
            isEnabled: { CFMachPortIsValid(port) && CGEvent.tapIsEnabled(tap: port) },
            enable: { if CFMachPortIsValid(port) { CGEvent.tapEnable(tap: port, enable: true) } },
            invalidate: {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
                if CFMachPortIsValid(port) {
                    CGEvent.tapEnable(tap: port, enable: false)
                    CFMachPortInvalidate(port)
                }
            }
        )
    }

    func handle(_ type: CGEventType, event: CGEvent, optionDown: () -> Bool = {
        CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate)
    }) {
        switch type {
        case .tapDisabledByTimeout: scheduleRecovery(reason: "timeout")
        case .tapDisabledByUserInput: scheduleRecovery(reason: "user_input")
        case .mouseMoved:
            let incoming = event.location
            guard !event.flags.contains(.maskAlternate), let point = filter?.correctedLocation(incoming),
                  !optionDown() else { return }
            event.location = point
            blocked &+= 1
            measurement?.observe(incoming: incoming, corrected: point)
        default: break
        }
    }

    func startMeasurement() -> String? {
        guard state == .active, measurement == nil else { return nil }
        let measurement = DockMeasurement(initialCount: blocked)
        self.measurement = measurement
        return measurement.summary(state: state, count: blocked)
    }

    func stopMeasurement() -> (String, String)? {
        guard let measurement else { return nil }
        self.measurement = nil
        return (measurement.summary(state: state, count: blocked), measurement.recentSamples)
    }

    private func scheduleRecovery(reason: String) {
        guard let tap, pendingDisableReason == nil else { return }
        pendingDisableReason = reason
        // Leave the Quartz callback before re-enabling or removing its source.
        DispatchQueue.main.async { [weak self, weak tap] in
            guard let self, let tap, self.tap === tap, let reason = self.pendingDisableReason else { return }
            self.recoverTap(tap, reason: reason)
        }
    }

    private func recoverTap(_ tap: Tap, reason: String) {
        pendingDisableReason = nil
        if !tap.isEnabled() { tap.enable() }
        let recovered = tap.isEnabled()
        if recovered {
            transition(.active)
        } else {
            suspend(.unavailable)
        }
        onTapRecovery?(reason, recovered)
    }

    private func transition(_ newState: State) {
        guard reportedState != newState else { return }
        reportedState = newState
        onState?(newState, blocked)
    }
}
