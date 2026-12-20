import Foundation
import IOBluetooth

private func timestamp() -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.string(from: Date())
}

private func formatHex(_ value: UInt32) -> String {
    String(format: "0x%06x", value)
}

private func formatIOReturn(_ code: IOReturn) -> String {
    String(format: "%d (0x%08x)", code, UInt32(bitPattern: code))
}

private func describe(_ device: IOBluetoothDevice) -> String {
    let name = device.name ?? "<nil>"
    let addr = device.addressString ?? "<nil>"
    let connected = device.isConnected()
    let paired = device.isPaired()
    let cod = formatHex(device.classOfDevice)
    let major = device.deviceClassMajor
    let minor = device.deviceClassMinor
    let service = device.serviceClassMajor
    return "name=\"\(name)\" address=\(addr) connected=\(connected) paired=\(paired) cod=\(cod) major=\(major) minor=\(minor) service=\(service)"
}

private func pairedDevices() -> [IOBluetoothDevice] {
    (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
}

private func findDevice(matching query: String) -> IOBluetoothDevice? {
    let lowered = query.lowercased()
    return pairedDevices().first { device in
        let name = (device.name ?? "").lowercased()
        let addr = (device.addressString ?? "").lowercased()
        return addr == lowered || name.contains(lowered)
    }
}

private final class ConnectionObserver: NSObject {
    let targetAddress: String
    var reconnectCount = 0
    var disconnectCount = 0

    init(targetAddress: String) {
        self.targetAddress = targetAddress.lowercased()
    }

    @objc func onConnect(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        guard let device else { return }
        let addr = (device.addressString ?? "").lowercased()
        if addr == targetAddress {
            reconnectCount += 1
        }
        print("\(timestamp()) EVENT_CONNECT \(describe(device))")
        fflush(stdout)
    }

    @objc func onDisconnect(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        guard let device else { return }
        let addr = (device.addressString ?? "").lowercased()
        if addr == targetAddress {
            disconnectCount += 1
        }
        print("\(timestamp()) EVENT_DISCONNECT \(describe(device))")
        fflush(stdout)
    }
}

private func printUsage() {
    print("""
    Usage:
      bt-probe list
      bt-probe disconnect <name-or-address> [--watch-seconds N]
      bt-probe connect <name-or-address>
    """)
}

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    printUsage()
    exit(1)
}

if let controller = IOBluetoothHostController.default() {
    print("\(timestamp()) CONTROLLER powerState=\(controller.powerState.rawValue) address=\(controller.addressAsString() ?? "<nil>")")
} else {
    print("\(timestamp()) CONTROLLER nil")
}

switch command {
case "list":
    let devices = pairedDevices()
    print("\(timestamp()) PAIRED_COUNT \(devices.count)")
    for device in devices {
        print("\(timestamp()) DEVICE \(describe(device))")
    }

case "disconnect":
    guard args.count >= 2 else {
        printUsage()
        exit(1)
    }
    let query = args[1]
    var watchSeconds: Double = 0
    if let idx = args.firstIndex(of: "--watch-seconds"), idx + 1 < args.count, let secs = Double(args[idx + 1]) {
        watchSeconds = max(0, secs)
    }
    guard let device = findDevice(matching: query) else {
        print("\(timestamp()) ERROR device_not_found query=\"\(query)\"")
        exit(2)
    }
    print("\(timestamp()) BEFORE \(describe(device))")
    let observer = ConnectionObserver(targetAddress: device.addressString ?? "")
    let connectNote = IOBluetoothDevice.register(
        forConnectNotifications: observer,
        selector: #selector(ConnectionObserver.onConnect(_:device:))
    )
    let disconnectNote = device.register(
        forDisconnectNotification: observer,
        selector: #selector(ConnectionObserver.onDisconnect(_:device:))
    )

    let rc = device.closeConnection()
    print("\(timestamp()) CLOSE_RESULT rc=\(formatIOReturn(rc)) connected_immediate=\(device.isConnected())")
    fflush(stdout)

    if watchSeconds > 0 {
        print("\(timestamp()) WATCH_START seconds=\(Int(watchSeconds))")
        fflush(stdout)
        RunLoop.current.run(until: Date().addingTimeInterval(watchSeconds))
        print("\(timestamp()) WATCH_END reconnect_events=\(observer.reconnectCount) disconnect_events=\(observer.disconnectCount)")
    }

    connectNote?.unregister()
    disconnectNote?.unregister()
    print("\(timestamp()) AFTER \(describe(device))")

case "connect":
    guard args.count >= 2 else {
        printUsage()
        exit(1)
    }
    let query = args[1]
    guard let device = findDevice(matching: query) else {
        print("\(timestamp()) ERROR device_not_found query=\"\(query)\"")
        exit(2)
    }
    print("\(timestamp()) BEFORE \(describe(device))")
    let rc = device.openConnection()
    print("\(timestamp()) OPEN_RESULT rc=\(formatIOReturn(rc)) connected=\(device.isConnected())")
    print("\(timestamp()) AFTER \(describe(device))")

default:
    printUsage()
    exit(1)
}
