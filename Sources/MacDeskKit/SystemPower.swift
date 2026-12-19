import CoreGraphics
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import PowerMessages

enum PowerError: LocalizedError {
    case io(String, IOReturn)
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case let .io(operation, status): "\(operation) (IOKit \(status))"
        case let .unavailable(operation): "\(operation) unavailable"
        }
    }
}

@MainActor
final class SystemPower {
    var onLid: ((Bool) -> Void)?
    var onBattery: (() -> Void)?
    var onWake: (() -> Void)?
    var onWillSleep: (() -> Void)?

    private var service: io_service_t = 0
    private var lidPort: IONotificationPortRef?
    private var lidNotifier: io_object_t = 0
    private var powerPort: IONotificationPortRef?
    private var powerNotifier: io_object_t = 0
    private var powerConnection: io_connect_t = 0
    private var batterySource: CFRunLoopSource?
    private var sources: [CFRunLoopSource] = []
    private var systemAssertion: IOPMAssertionID = 0
    private var displayAssertion: IOPMAssertionID = 0

    var lidClosed: Bool? {
        guard service != 0 else { return nil }
        return IORegistryEntryCreateCFProperty(service, kAppleClamshellStateKey as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool
    }

    var onBatteryPower: Bool {
        guard let information = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(information)?.takeUnretainedValue() else { return false }
        return source as String == kIOPSBatteryPowerValue
    }

    var hasAwakeExternalDisplay: Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 && CGDisplayIsAsleep($0) == 0 }
    }

    var assertionIDs: [IOPMAssertionID] { [systemAssertion, displayAssertion].filter { $0 != 0 } }

    func start() -> [String] {
        let context = Unmanaged.passUnretained(self).toOpaque()
        var unavailable: [String] = []
        service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        if service != 0, let port = IONotificationPortCreate(kIOMainPortDefault) {
            lidPort = port
            let result = IOServiceAddInterestNotification(
                port, service, kIOGeneralInterest,
                { context, _, type, argument in
                    guard type == UInt32(ProbeClamshellStateChange), let context else { return }
                    let closed = UInt(bitPattern: argument) & UInt(kClamshellStateBit) != 0
                    MainActor.assumeIsolated {
                        Unmanaged<SystemPower>.fromOpaque(context).takeUnretainedValue().onLid?(closed)
                    }
                },
                context, &lidNotifier
            )
            if result == kIOReturnSuccess, let source = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() {
                add(source)
            } else {
                unavailable.append("IOKit lid notifications (\(result))")
            }
        } else {
            unavailable.append("IOKit lid notifications")
        }

        powerConnection = IORegisterForSystemPower(
            context, &powerPort,
            { context, _, type, argument in
                guard let context else { return }
                MainActor.assumeIsolated {
                    let power = Unmanaged<SystemPower>.fromOpaque(context).takeUnretainedValue()
                    if type == UInt32(ProbeCanSystemSleep) || type == UInt32(ProbeSystemWillSleep) {
                        IOAllowPowerChange(power.powerConnection, Int(bitPattern: argument))
                    }
                    if type == UInt32(ProbeSystemWillSleep) { power.onWillSleep?() }
                    if type == UInt32(ProbeSystemHasPoweredOn) { power.onWake?() }
                }
            },
            &powerNotifier
        )
        if powerConnection != 0, let port = powerPort,
           let source = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() {
            add(source)
        } else {
            unavailable.append("IOKit sleep/wake notifications")
        }

        batterySource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<SystemPower>.fromOpaque(context).takeUnretainedValue().onBattery?()
            }
        }, context)?.takeRetainedValue()
        if let batterySource { add(batterySource) } else { unavailable.append("IOKit battery notifications") }
        return unavailable
    }

    private func add(_ source: CFRunLoopSource) {
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        sources.append(source)
    }

    func stop() {
        for source in sources { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        sources.removeAll()
        batterySource = nil
        if powerConnection != 0 {
            IODeregisterForSystemPower(&powerNotifier)
            IOServiceClose(powerConnection)
            powerConnection = 0
        }
        if let powerPort { IONotificationPortDestroy(powerPort) }
        powerPort = nil
        if lidNotifier != 0 { IOObjectRelease(lidNotifier) }
        lidNotifier = 0
        if let lidPort { IONotificationPortDestroy(lidPort) }
        lidPort = nil
        if service != 0 { IOObjectRelease(service) }
        service = 0
        try? setAssertion(nil)
    }

    func setAssertion(_ mode: CaffeineMode?) throws {
        var newSystem = systemAssertion
        var newDisplay = displayAssertion
        do {
            if mode != nil, newSystem == 0 {
                newSystem = try create(kIOPMAssertionTypePreventUserIdleSystemSleep, "MacDeskKit Caffeine — System")
            }
            if mode == .display, newDisplay == 0 {
                newDisplay = try create(kIOPMAssertionTypePreventUserIdleDisplaySleep, "MacDeskKit Caffeine — Display")
            }
        } catch {
            if newSystem != systemAssertion {
                do {
                    try release(&newSystem)
                } catch {
                    systemAssertion = newSystem
                    throw error
                }
            }
            throw error
        }
        systemAssertion = newSystem
        displayAssertion = newDisplay
        if mode == nil {
            var failure: Error?
            do { try release(&displayAssertion) } catch { failure = error }
            do { try release(&systemAssertion) } catch { if failure == nil { failure = error } }
            if let failure { throw failure }
        } else if mode == .system {
            try release(&displayAssertion)
        }
    }

    private func create(_ type: String, _ name: String) throws -> IOPMAssertionID {
        var id: IOPMAssertionID = 0
        let status = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &id)
        guard status == kIOReturnSuccess else { throw PowerError.io(name, status) }
        return id
    }

    private func release(_ id: inout IOPMAssertionID) throws {
        guard id != 0 else { return }
        let status = IOPMAssertionRelease(id)
        guard status == kIOReturnSuccess || status == kIOReturnNotFound else {
            throw PowerError.io("IOPMAssertionRelease", status)
        }
        id = 0
    }

    func requestSleep() throws {
        try setAssertion(nil)
        let connection = IOPMFindPowerManagement(kIOMainPortDefault)
        guard connection != 0 else { throw PowerError.unavailable("IOPMFindPowerManagement") }
        defer { IOServiceClose(connection) }
        let status = IOPMSleepSystem(connection)
        guard status == kIOReturnSuccess else { throw PowerError.io("IOPMSleepSystem", status) }
    }
}
