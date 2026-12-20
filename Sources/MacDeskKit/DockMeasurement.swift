import AppKit

@MainActor
final class DockMeasurement {
    let startedAt = ProcessInfo.processInfo.systemUptime
    let initialCount: UInt64
    private var nextSample = 0.0
    private var samples: [String] = []

    init(initialCount: UInt64) {
        self.initialCount = initialCount
    }

    func observe(incoming: CGPoint, corrected: CGPoint) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= nextSample else { return }
        nextSample = now + 0.25
        let before = Self.cursor
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let after = Self.cursor
            let elapsed = String(format: "%.2f", now - self.startedAt)
            self.samples.append(
                "t=\(elapsed)s in=\(Self.point(incoming)) out=\(Self.point(corrected)) " +
                "cursor_before=\(Self.point(before)) cursor_after=\(Self.point(after))"
            )
            if self.samples.count > 6 { self.samples.removeFirst() }
        }
    }

    func summary(state: DockLock.State, count: UInt64) -> String {
        let elapsed = String(format: "%.2f", ProcessInfo.processInfo.systemUptime - startedAt)
        return "tap=\(state.rawValue), elapsed=\(elapsed)s, corrections=\(count - initialCount), " +
            "cursor=\(Self.point(Self.cursor)), dock_frames=\(Self.dockFrames)"
    }

    var recentSamples: String { samples.joined(separator: " | ") }

    private static var cursor: CGPoint {
        let pos = NSEvent.mouseLocation
        return CGPoint(x: pos.x, y: CGDisplayBounds(CGMainDisplayID()).maxY - pos.y)
    }

    private static func point(_ pos: CGPoint) -> String {
        String(format: "(%.2f,%.2f)", Double(pos.x), Double(pos.y))
    }

    private static var dockFrames: String {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { return "unavailable" }
        let frames = windows.compactMap { window -> CGRect? in
            guard window[kCGWindowOwnerPID as String] as? Int32 == pid,
                  window[kCGWindowLayer as String] as? Int == 20,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary
            else { return nil }
            return CGRect(dictionaryRepresentation: bounds as CFDictionary)
        }
        return frames.isEmpty ? "unavailable" : frames.map { String(describing: $0) }.joined(separator: ", ")
    }
}
