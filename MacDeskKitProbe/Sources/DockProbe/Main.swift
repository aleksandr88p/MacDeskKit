import AppKit
import ApplicationServices
import Darwin
import DockFilterCore
import IOKit
import PowerMessages

enum Mode: String {
    case baseline
    case passthrough
    case filter
}

@MainActor
final class DockProbe {
    private let mode: Mode
    private var lidClosed: Bool?
    private var filter: EdgeFilter?
    private var previousPoint: CGPoint?
    private var received = 0
    private var blocked = 0
    private var interrupted = false
    private var lidNotifications = 0
    private var screenNotifications = 0
    private var filterArms = 0
    private var filterDisarms = 0

    init(mode: Mode) {
        self.mode = mode
    }

    fileprivate func shouldDrop(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            interrupted = true
            CFRunLoopStop(CFRunLoopGetMain())
            return false
        }
        received += 1
        guard let filter, type == .mouseMoved, !event.flags.contains(.maskAlternate) else {
            previousPoint = nil
            return false
        }

        let point = event.location
        let shouldBlock = filter.blocks(
            point: point,
            previous: previousPoint,
            deltaX: event.getIntegerValueField(.mouseEventDeltaX),
            deltaY: event.getIntegerValueField(.mouseEventDeltaY)
        )
        previousPoint = point
        guard shouldBlock else { return false }
        blocked += 1
        return true
    }

    fileprivate func lidDidChange(_ closed: Bool) {
        lidNotifications += 1
        updateLid(closed)
    }

    private func updateLid(_ closed: Bool?) {
        lidClosed = closed
        refreshScreens()
    }

    private func refreshScreens() {
        previousPoint = nil
        let wasArmed = filter != nil
        defer {
            if !wasArmed, filter != nil { filterArms += 1 }
            if wasArmed, filter == nil { filterDisarms += 1 }
        }
        guard mode == .filter, lidClosed == false, NSScreen.screensHaveSeparateSpaces else {
            filter = nil
            return
        }
        let ids = NSScreen.screens.compactMap { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        }
        guard ids.contains(where: { CGDisplayIsBuiltin($0) != 0 }) else {
            filter = nil
            return
        }
        let external = ids.filter { CGDisplayIsBuiltin($0) == 0 && CGDisplayIsInMirrorSet($0) == 0 }
        filter = external.isEmpty ? nil : EdgeFilter(
            externalDisplays: external.map(CGDisplayBounds),
            displays: ids.map(CGDisplayBounds)
        )
    }

    func run(seconds: Double) -> Int32 {
        _ = NSApplication.shared
        guard let loop = CFRunLoopGetMain() else {
            print("ERROR main_run_loop_unavailable")
            return 1
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        let lidObserver = mode == .filter ? LidObserver(context: context, runLoop: loop) : nil
        defer { lidObserver?.stop() }

        if let lidObserver {
            updateLid(lidObserver.closed)
        }

        let screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.screenNotifications += 1
                self.refreshScreens()
            }
        }
        defer { NotificationCenter.default.removeObserver(screenObserver) }

        let workspace = NSWorkspace.shared.notificationCenter
        let wakeObserver = workspace.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in CFRunLoopStop(CFRunLoopGetMain()) }
        defer { workspace.removeObserver(wakeObserver) }

        let signals = [SIGINT, SIGTERM].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { CFRunLoopStop(CFRunLoopGetMain()) }
            source.resume()
            return source
        }
        defer { signals.forEach { $0.cancel() } }

        print("ACCESS ax=\(AXIsProcessTrusted()) listen=\(CGPreflightListenEventAccess()) post=\(CGPreflightPostEventAccess())")
        var tap: CFMachPort?
        var tapSource: CFRunLoopSource?
        defer {
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: false)
                CFMachPortInvalidate(tap)
            }
            if let tapSource { CFRunLoopRemoveSource(loop, tapSource, .defaultMode) }
        }
        if mode != .baseline {
            let kinds: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            let mask = kinds.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
            guard let eventTap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: { _, type, event, context in
                    guard let context else { return Unmanaged.passUnretained(event) }
                    // This tap is installed on the main run loop.
                    let drop = MainActor.assumeIsolated {
                        Unmanaged<DockProbe>.fromOpaque(context).takeUnretainedValue().shouldDrop(type: type, event: event)
                    }
                    return drop ? nil : Unmanaged.passUnretained(event)
                },
                userInfo: context
            ) else {
                print("ERROR tap_creation_failed")
                return 1
            }
            tap = eventTap
            guard let source = CFMachPortCreateRunLoopSource(nil, eventTap, 0) else {
                print("ERROR tap_source_unavailable")
                return 1
            }
            tapSource = source
            CFRunLoopAddSource(loop, source, .defaultMode)
            CGEvent.tapEnable(tap: eventTap, enable: true)
            guard CGEvent.tapIsEnabled(tap: eventTap) else {
                print("ERROR tap_disabled")
                return 1
            }
        }

        print("READY pid=\(getpid()) mode=\(mode.rawValue) filter_active=\(filter != nil) separate_spaces=\(NSScreen.screensHaveSeparateSpaces) displays=\(NSScreen.screens.count)")
        fflush(stdout)
        let start = ProcessInfo.processInfo.systemUptime
        let initialCPU = cpuSeconds()
        CFRunLoopRunInMode(.defaultMode, seconds, false)
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let cpu = cpuSeconds() - initialCPU
        print("RESULT elapsed_s=\(elapsed) cpu_s=\(cpu) received=\(received) blocked=\(blocked) tap_interrupted=\(interrupted)")
        print("TRANSITIONS lid_notifications=\(lidNotifications) screen_notifications=\(screenNotifications) filter_arms=\(filterArms) filter_disarms=\(filterDisarms) filter_active_at_end=\(filter != nil)")
        return interrupted ? 1 : 0
    }

    private func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec) + Double(usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }
}

@MainActor
private struct LidObserver {
    let service: io_service_t
    let port: IONotificationPortRef
    let notifier: io_object_t
    let source: CFRunLoopSource
    let runLoop: CFRunLoop

    init?(context: UnsafeMutableRawPointer, runLoop: CFRunLoop) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            IOObjectRelease(service)
            return nil
        }
        guard let source = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() else {
            IONotificationPortDestroy(port)
            IOObjectRelease(service)
            return nil
        }
        var notifier: io_object_t = 0
        let result = IOServiceAddInterestNotification(
            port, service, kIOGeneralInterest,
            { context, _, type, argument in
                guard type == UInt32(ProbeClamshellStateChange), let context else { return }
                let closed = UInt(bitPattern: argument) & UInt(kClamshellStateBit) != 0
                MainActor.assumeIsolated {
                    Unmanaged<DockProbe>.fromOpaque(context).takeUnretainedValue().lidDidChange(closed)
                }
            },
            context, &notifier
        )
        guard result == kIOReturnSuccess else {
            IONotificationPortDestroy(port)
            IOObjectRelease(service)
            return nil
        }
        CFRunLoopAddSource(runLoop, source, .defaultMode)
        self.service = service
        self.port = port
        self.notifier = notifier
        self.source = source
        self.runLoop = runLoop
    }

    var closed: Bool? {
        IORegistryEntryCreateCFProperty(service, kAppleClamshellStateKey as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool
    }

    func stop() {
        CFRunLoopRemoveSource(runLoop, source, .defaultMode)
        IOObjectRelease(notifier)
        IONotificationPortDestroy(port)
        IOObjectRelease(service)
    }
}

@main
enum EntryPoint {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.count == 2, let mode = Mode(rawValue: arguments[0]),
              let duration = Double(arguments[1]), (1...1800).contains(duration) else {
            print("Usage: dock-probe <baseline|passthrough|filter> <seconds: 1...1800>")
            exit(arguments == ["--help"] ? 0 : 64)
        }
        exit(DockProbe(mode: mode).run(seconds: duration))
    }
}
