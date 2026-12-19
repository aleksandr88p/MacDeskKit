import AppKit
@preconcurrency import ApplicationServices
import DockFilterCore

@MainActor
final class DockLock {
    enum State: String {
        case off, waiting, permission, unavailable, active
    }

    var onState: ((State, UInt64) -> Void)?
    private(set) var state = State.off
    private(set) var blocked: UInt64 = 0
    private var filter: EdgeFilter?
    private var previous: CGPoint?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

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
        guard AXIsProcessTrusted() else {
            if prompt {
                let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            }
            suspend(.permission)
            return
        }

        filter = EdgeFilter(externalDisplays: otherScreens.map(CGDisplayBounds), displays: screens.map(CGDisplayBounds))
        previous = nil
        if tap == nil, !startTap() { suspend(.unavailable); return }
        transition(.active)
    }

    func suspend(_ state: State = .off) {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        source = nil
        tap = nil
        filter = nil
        previous = nil
        transition(state)
    }

    private func startTap() -> Bool {
        let events: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let drop = MainActor.assumeIsolated {
                    Unmanaged<DockLock>.fromOpaque(context).takeUnretainedValue().shouldDrop(type, event: event)
                }
                return drop ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: context
        ) else { return false }
        self.tap = tap
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return false }
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return CGEvent.tapIsEnabled(tap: tap)
    }

    private func shouldDrop(_ type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Return from the OS callback before tearing down its run-loop source.
            DispatchQueue.main.async { [weak self] in
                if self?.state == .active { self?.suspend(.unavailable) }
            }
            return false
        }
        guard let filter, type == .mouseMoved, !event.flags.contains(.maskAlternate) else {
            previous = nil
            return false
        }
        let point = event.location
        defer { previous = point }
        guard point == previous, filter.blocks(
            point: point,
            previous: previous,
            deltaX: event.getIntegerValueField(.mouseEventDeltaX),
            deltaY: event.getIntegerValueField(.mouseEventDeltaY)
        ), !CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) else { return false }
        blocked &+= 1
        return true
    }

    private func transition(_ newState: State) {
        guard state != newState else { return }
        state = newState
        onState?(newState, blocked)
    }
}
