import CoreGraphics
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import PowerMessages

private enum ProbeError: Error {
    case rootDomainUnavailable
    case notificationPortUnavailable
    case lidRegistrationFailed(IOReturn)
    case systemPowerRegistrationFailed
    case invalidArguments
}

private struct SleepExperiment {
    let delayMilliseconds: Int
    let maxRequests: Int
    let ownIdleAssertion: Bool
    let retryOnWake: Bool

    static func parse(_ arguments: [String]) throws -> Self? {
        guard !arguments.isEmpty else { return nil }
        guard arguments.first == "--force-on-close" else { throw ProbeError.invalidArguments }
        var delay = 1_000
        var count = 1
        var assertion = false
        var retry = false
        var seen = Set<String>()
        var options = arguments.dropFirst()
        while let option = options.popFirst() {
            guard seen.insert(option).inserted else { throw ProbeError.invalidArguments }
            switch option {
            case "--delay-ms":
                guard let value = options.popFirst().flatMap(Int.init),
                      (1...30_000).contains(value) else { throw ProbeError.invalidArguments }
                delay = value
            case "--max-requests":
                guard let value = options.popFirst().flatMap(Int.init),
                      (1...20).contains(value) else { throw ProbeError.invalidArguments }
                count = value
            case "--own-idle-assertion":
                assertion = true
            case "--retry-on-wake":
                retry = true
            default:
                throw ProbeError.invalidArguments
            }
        }
        return Self(delayMilliseconds: delay, maxRequests: count, ownIdleAssertion: assertion, retryOnWake: retry)
    }

    static let usage = """
        Usage: lid-probe [--force-on-close [--delay-ms 1..30000] [--max-requests 1..20]
                          [--own-idle-assertion] [--retry-on-wake]]
        Default mode observes lid and power events. Force mode requests actual system sleep.
        """
}

private final class LidProbe {
    private let timeFormat = ISO8601DateFormatter()
    private let clock = ContinuousClock()
    private let start = ContinuousClock.now
    private var registry: io_service_t = 0
    private var powerConnection: io_connect_t = 0
    private let experiment: SleepExperiment?
    private var lastLidClosed: Bool?
    private var pendingSleep: DispatchSourceTimer?
    private var idleAssertion: IOPMAssertionID = 0
    private var requests = 0
    private var retryTimes = [ContinuousClock.Instant]()
    private var acceptedSleepForCurrentClosure = false

    init(experiment: SleepExperiment?) {
        self.experiment = experiment
        timeFormat.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    private func log(_ message: String, at wallTime: Date = Date(), elapsed: Duration? = nil) {
        let duration = elapsed ?? start.duration(to: clock.now)
        let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        let monotonic = String(format: "%.6f", seconds)
        let line = "\(timeFormat.string(from: wallTime)) t=\(monotonic)s \(message)\n"
        FileHandle.standardOutput.write(Data(line.utf8))
    }

    private func property(_ key: String) -> String {
        guard let value = IORegistryEntryCreateCFProperty(
            registry, key as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? Bool else {
            return "unknown"
        }
        return value ? "true" : "false"
    }

    private func lidState() -> String {
        "closed=\(property(kAppleClamshellStateKey)) causes_sleep=\(property(kAppleClamshellCausesSleepKey))"
    }

    private func createIdleAssertion() {
        guard experiment?.ownIdleAssertion == true, idleAssertion == 0 else { return }
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "MacDeskKit Probe 0.3 idle assertion" as CFString,
            &idleAssertion
        )
        log("OWN_ASSERTION_CREATE result=\(result) id=\(idleAssertion)")
    }

    @discardableResult
    private func releaseIdleAssertion(reason: String) -> Bool {
        guard idleAssertion != 0 else { return true }
        let result = IOPMAssertionRelease(idleAssertion)
        log("OWN_ASSERTION_RELEASE reason=\(reason) result=\(result) id=\(idleAssertion)")
        if result == kIOReturnSuccess { idleAssertion = 0 }
        return result == kIOReturnSuccess
    }

    private func cancelScheduledSleep(reason: String) {
        guard let timer = pendingSleep else { return }
        timer.cancel()
        pendingSleep = nil
        log("SLEEP_CANCELLED reason=\(reason)")
    }

    private func scheduleSleep(reason: String, experiment: SleepExperiment) {
        guard pendingSleep == nil, requests < experiment.maxRequests else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + .milliseconds(experiment.delayMilliseconds), leeway: .milliseconds(50))
        timer.setEventHandler { [weak self] in
            guard let self, let activeTimer = self.pendingSleep else { return }
            self.pendingSleep = nil
            activeTimer.cancel()
            self.requestSleep(reason: reason)
        }
        pendingSleep = timer
        log("SLEEP_ARMED reason=\(reason) delay_ms=\(experiment.delayMilliseconds)")
        timer.resume()
    }

    private func requestSleep(reason: String) {
        guard property(kAppleClamshellStateKey) == "true" else {
            log("SLEEP_CANCELLED reason=lid_not_confirmed_closed")
            return
        }
        guard releaseIdleAssertion(reason: reason) else {
            log("SLEEP_CANCELLED reason=own_assertion_release_failed")
            return
        }
        let connection = IOPMFindPowerManagement(kIOMainPortDefault)
        guard connection != 0 else {
            log("SLEEP_REQUEST_ERROR reason=connection_unavailable")
            return
        }
        defer { IOServiceClose(connection) }
        guard property(kAppleClamshellStateKey) == "true" else {
            log("SLEEP_CANCELLED reason=lid_opened_before_request")
            return
        }
        requests += 1
        log("SLEEP_REQUEST number=\(requests) reason=\(reason) method=IOPMSleepSystem")
        let result = IOPMSleepSystem(connection)
        acceptedSleepForCurrentClosure = result == kIOReturnSuccess
        log("SLEEP_REQUEST_RESULT number=\(requests) result=\(result)")
    }

    private func considerRetryAfterWake() {
        guard let experiment, experiment.retryOnWake, acceptedSleepForCurrentClosure,
              property(kAppleClamshellStateKey) == "true",
              requests < experiment.maxRequests else { return }
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(displays.count), &displays, &count) == .success,
              displays.prefix(Int(count)).contains(where: {
                  CGDisplayIsBuiltin($0) == 0 && CGDisplayIsAsleep($0) == 0
              }) else {
            log("SLEEP_RETRY_SKIPPED reason=no_awake_external_display")
            return
        }
        let now = clock.now
        retryTimes.removeAll { $0.duration(to: now) >= .seconds(60) }
        guard retryTimes.count < 3 else {
            log("SLEEP_RETRY_SKIPPED reason=rate_limit")
            return
        }
        guard pendingSleep == nil else { return }
        retryTimes.append(now)
        scheduleSleep(reason: "wake_with_lid_closed", experiment: experiment)
    }

    private func displayState() -> String {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else {
            return "online_displays=unknown external_displays=unknown"
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success, count > 0 else {
            return "online_displays=unknown external_displays=unknown"
        }
        let externalCount = displays.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 }.count
        return "online_displays=\(count) external_displays=\(externalCount)"
    }

    private func snapshot(_ name: String) {
        let power: String
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() {
            power = source as String
        } else {
            power = "unknown"
        }
        log("\(name) \(lidState()) power=\(power.debugDescription) \(displayState())")
    }

    private func lidMessage(_ type: UInt32, bits: UInt) {
        guard type == UInt32(ProbeClamshellStateChange) else { return }
        let wallTime = Date()
        let elapsed = start.duration(to: clock.now)
        let closed = bits & UInt(kClamshellStateBit) != 0
        let causesSleep = bits & UInt(kClamshellSleepBit) != 0
        log(
            "LID_CHANGE bits=\(bits) message_closed=\(closed) message_causes_sleep=\(causesSleep) \(lidState())",
            at: wallTime, elapsed: elapsed
        )
        guard let experiment, lastLidClosed != closed else { return }
        lastLidClosed = closed
        if closed {
            scheduleSleep(reason: "lid_closed", experiment: experiment)
        } else {
            acceptedSleepForCurrentClosure = false
            cancelScheduledSleep(reason: "lid_opened")
            if requests < experiment.maxRequests { createIdleAssertion() }
        }
    }

    private func powerMessage(_ type: UInt32, argument: UnsafeMutableRawPointer?) {
        let wallTime = Date()
        let elapsed = start.duration(to: clock.now)
        switch type {
        case UInt32(ProbeCanSystemSleep), UInt32(ProbeSystemWillSleep):
            let result = IOAllowPowerChange(powerConnection, Int(bitPattern: argument))
            let event = type == UInt32(ProbeCanSystemSleep) ? "CAN_SLEEP" : "WILL_SLEEP"
            log("\(event) acknowledgement=\(result)", at: wallTime, elapsed: elapsed)
            if type == UInt32(ProbeSystemWillSleep) {
                cancelScheduledSleep(reason: "system_already_going_to_sleep")
                releaseIdleAssertion(reason: "system_already_going_to_sleep")
            }
        case UInt32(ProbeSystemWillNotSleep):
            log("WILL_NOT_SLEEP", at: wallTime, elapsed: elapsed)
        case UInt32(ProbeSystemWillPowerOn):
            log("WILL_POWER_ON", at: wallTime, elapsed: elapsed)
        case UInt32(ProbeSystemHasPoweredOn):
            log("HAS_POWERED_ON \(lidState())", at: wallTime, elapsed: elapsed)
            considerRetryAfterWake()
        default:
            break
        }
    }

    func run() throws {
        registry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard registry != 0 else { throw ProbeError.rootDomainUnavailable }
        defer { IOObjectRelease(registry) }

        let context = Unmanaged.passUnretained(self).toOpaque()
        let runLoop = CFRunLoopGetCurrent()
        guard let lidPort = IONotificationPortCreate(kIOMainPortDefault) else {
            throw ProbeError.notificationPortUnavailable
        }
        defer { IONotificationPortDestroy(lidPort) }
        var lidNotifier: io_object_t = 0
        let lidResult = IOServiceAddInterestNotification(
            lidPort, registry, kIOGeneralInterest,
            { context, _, type, argument in
                guard let context else { return }
                Unmanaged<LidProbe>.fromOpaque(context).takeUnretainedValue()
                    .lidMessage(type, bits: UInt(bitPattern: argument))
            },
            context, &lidNotifier
        )
        guard lidResult == kIOReturnSuccess else { throw ProbeError.lidRegistrationFailed(lidResult) }
        defer { IOObjectRelease(lidNotifier) }

        var powerPort: IONotificationPortRef?
        var powerNotifier: io_object_t = 0
        powerConnection = IORegisterForSystemPower(
            context, &powerPort,
            { context, _, type, argument in
                guard let context else { return }
                Unmanaged<LidProbe>.fromOpaque(context).takeUnretainedValue().powerMessage(type, argument: argument)
            },
            &powerNotifier
        )
        defer {
            if powerConnection != 0 {
                IODeregisterForSystemPower(&powerNotifier)
                IOServiceClose(powerConnection)
            }
            if let powerPort { IONotificationPortDestroy(powerPort) }
        }
        guard powerConnection != 0, let powerPort else {
            throw ProbeError.systemPowerRegistrationFailed
        }

        guard let lidSource = IONotificationPortGetRunLoopSource(lidPort)?.takeUnretainedValue(),
              let powerSource = IONotificationPortGetRunLoopSource(powerPort)?.takeUnretainedValue() else {
            throw ProbeError.notificationPortUnavailable
        }
        CFRunLoopAddSource(runLoop, lidSource, .defaultMode)
        CFRunLoopAddSource(runLoop, powerSource, .defaultMode)
        defer {
            CFRunLoopRemoveSource(runLoop, powerSource, .defaultMode)
            CFRunLoopRemoveSource(runLoop, lidSource, .defaultMode)
        }

        let signals = [SIGINT, SIGTERM, SIGUSR1].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler {
                if number == SIGUSR1 {
                    self.snapshot("MARK")
                } else {
                    CFRunLoopStop(runLoop)
                }
            }
            source.resume()
            return source
        }
        defer { signals.forEach { $0.cancel() } }

        if let experiment {
            let closed = property(kAppleClamshellStateKey)
            lastLidClosed = closed == "unknown" ? nil : closed == "true"
            if lastLidClosed == false { createIdleAssertion() }
            log("FORCE_MODE max_requests=\(experiment.maxRequests) retry_on_wake=\(experiment.retryOnWake)")
        }
        snapshot("READY pid=\(getpid())")
        CFRunLoopRun()
        cancelScheduledSleep(reason: "exit")
        releaseIdleAssertion(reason: "exit")
        log("STOP")
    }
}

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    if arguments == ["--help"] {
        print(SleepExperiment.usage)
    } else {
        try LidProbe(experiment: SleepExperiment.parse(arguments)).run()
    }
} catch {
    FileHandle.standardError.write(Data("lid-probe: \(error)\n\(SleepExperiment.usage)\n".utf8))
    exit(1)
}
