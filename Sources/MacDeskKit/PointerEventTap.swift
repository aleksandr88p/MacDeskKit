import AppKit
@preconcurrency import ApplicationServices

@MainActor
final class PointerEventTap {
    enum Client: Hashable {
        case cursorPortal
        case dockLock
    }

    var onEvent: ((CGEventType, CGEvent) -> Void)?
    var onTapRecovery: ((String, Bool) -> Void)?

    private var activeClients: Set<Client> = []
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var pendingDisableReason: String?

    var isEnabled: Bool {
        guard let port else { return false }
        return CFMachPortIsValid(port) && CGEvent.tapIsEnabled(tap: port)
    }

    func acquire(for client: Client) -> DockLock.Tap? {
        activeClients.insert(client)
        if port == nil {
            guard start() else {
                activeClients.remove(client)
                return nil
            }
        } else if !isEnabled {
            enable()
        }
        guard isEnabled else {
            activeClients.remove(client)
            if activeClients.isEmpty { stop() }
            return nil
        }
        return DockLock.Tap(
            isEnabled: { [weak self] in self?.isEnabled == true },
            enable: { [weak self] in self?.enable() },
            invalidate: { [weak self] in self?.release(client) }
        )
    }

    private func release(_ client: Client) {
        activeClients.remove(client)
        if activeClients.isEmpty {
            stop()
        }
    }

    private func start() -> Bool {
        let context = Unmanaged.passUnretained(self).toOpaque()
        let mask: CGEventMask =
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                if let context {
                    MainActor.assumeIsolated {
                        Unmanaged<PointerEventTap>.fromOpaque(context).takeUnretainedValue().handle(type, event: event)
                    }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: context
        ) else { return false }
        guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }
        self.port = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    private func enable() {
        guard let port, CFMachPortIsValid(port) else { return }
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func stop() {
        pendingDisableReason = nil
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let port, CFMachPortIsValid(port) {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        source = nil
        port = nil
    }

    private func handle(_ type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout:
            scheduleRecovery(reason: "timeout")
        case .tapDisabledByUserInput:
            scheduleRecovery(reason: "user_input")
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            onEvent?(type, event)
        default:
            break
        }
    }

    private func scheduleRecovery(reason: String) {
        guard port != nil, pendingDisableReason == nil else { return }
        pendingDisableReason = reason
        DispatchQueue.main.async { [weak self] in
            guard let self, let reason = self.pendingDisableReason else { return }
            self.pendingDisableReason = nil
            guard self.port != nil, !self.activeClients.isEmpty else { return }
            if !self.isEnabled { self.enable() }
            let recovered = self.isEnabled
            if !recovered { self.stop() }
            self.onTapRecovery?(reason, recovered)
        }
    }
}
