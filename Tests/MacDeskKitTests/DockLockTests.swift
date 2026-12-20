import AppKit
import DockFilterCore
import Testing
@testable import MacDeskKit

@MainActor
struct DockLockTests {
    private let external = CGRect(x: -100, y: -200, width: 400, height: 200)
    private let builtIn = CGRect(x: 0, y: 0, width: 200, height: 100)

    private var filter: EdgeFilter {
        EdgeFilter(externalDisplays: [external], displays: [external, builtIn])
    }

    @Test(arguments: [
        [12, 0], [-9, 0], [0, 7], [5, 6], [-8, -3]
    ])
    func adjustsOnlyYRegardlessOfDirection(deltas: [Int]) throws {
        let lock = DockLock(makeTap: { DockLock.Tap(isEnabled: { true }, enable: {}, invalidate: {}) })
        lock.configure(filter: filter)
        let event = try mouseEvent(at: CGPoint(x: -40, y: -1))
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(deltas[0]))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(deltas[1]))
        lock.handle(.mouseMoved, event: event, optionDown: { false })
        #expect(event.location == CGPoint(x: -40, y: -2))
        #expect(event.getIntegerValueField(.mouseEventDeltaX) == Int64(deltas[0]))
        #expect(lock.blocked == 1)
    }

    @Test
    func keepsSharedEdgesCornersAndInlandMotionFree() {
        for point in [
            CGPoint(x: 30, y: -1), CGPoint(x: 30, y: 0), CGPoint(x: 30, y: 1),
            CGPoint(x: 0, y: -1), CGPoint(x: 199.5, y: -0.5),
            CGPoint(x: -99, y: -1), CGPoint(x: 299, y: -1), CGPoint(x: -40, y: -2),
            CGPoint(x: 60, y: 99)
        ] {
            #expect(filter.correctedLocation(point) == nil)
        }
        #expect(filter.correctedLocation(CGPoint(x: -98, y: -1)) == CGPoint(x: -98, y: -2))
        #expect(filter.correctedLocation(CGPoint(x: 297.5, y: -1)) == CGPoint(x: 297.5, y: -2))
        #expect(filter.correctedLocation(CGPoint(x: -0.5, y: -0.5)) == CGPoint(x: -0.5, y: -2))
        #expect(filter.correctedLocation(CGPoint(x: 200, y: -0.5)) == CGPoint(x: 200, y: -2))
    }

    @Test
    func protectsPreviouslyBypassedCornerMarginCoordinates() {
        let external = CGRect(x: -524, y: -1440, width: 2560, height: 1440)
        let builtIn = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let stackedFilter = EdgeFilter(externalDisplays: [external], displays: [external, builtIn])

        // Previously recorded Dock jumps inside the old 12-pt margin are now protected.
        #expect(stackedFilter.correctedLocation(CGPoint(x: -512.16, y: -0.02)) == CGPoint(x: -512.16, y: -2))
        #expect(stackedFilter.correctedLocation(CGPoint(x: 2024.13, y: -0.02)) == CGPoint(x: 2024.13, y: -2))

        // Actual 2-pt hot corners and the shared display transition stay unobstructed.
        #expect(stackedFilter.correctedLocation(CGPoint(x: -523.5, y: -0.02)) == nil)
        #expect(stackedFilter.correctedLocation(CGPoint(x: 2035.5, y: -0.02)) == nil)
        #expect(stackedFilter.correctedLocation(CGPoint(x: 735, y: -0.02)) == nil)
    }

    @Test
    func handlesOffsetScaledLayoutsAndSeveralSharedSections() {
        let left = CGRect(x: -1600, y: -75.5, width: 1600, height: 901)
        let right = CGRect(x: 1512, y: 140, width: 1920, height: 1080)
        let builtIn = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let leftNeighbor = CGRect(x: -1500, y: 825.5, width: 300, height: 300)
        let rightNeighbor = CGRect(x: -800, y: 825.5, width: 800, height: 300)
        let filter = EdgeFilter(externalDisplays: [left, right],
                                displays: [left, right, builtIn, leftNeighbor, rightNeighbor])
        #expect(filter.correctedLocation(CGPoint(x: -1550, y: 825)) == CGPoint(x: -1550, y: 823.5))
        #expect(filter.correctedLocation(CGPoint(x: -1000, y: 825)) == CGPoint(x: -1000, y: 823.5))
        #expect(filter.correctedLocation(CGPoint(x: -1400, y: 825)) == nil)
        #expect(filter.correctedLocation(CGPoint(x: -500, y: 825)) == nil)
        #expect(filter.correctedLocation(CGPoint(x: 1650, y: 1219)) == CGPoint(x: 1650, y: 1218))
        #expect(filter.correctedLocation(CGPoint(x: 1512, y: 300)) == nil)

        let stacked = CGRect(x: 0, y: -900, width: 1512, height: 900)
        #expect(!EdgeFilter(externalDisplays: [stacked], displays: [stacked, builtIn]).hasProtectedEdges)
    }

    @Test
    func allowsDraggingAndBothOptionPaths() throws {
        let lock = DockLock(makeTap: { DockLock.Tap(isEnabled: { true }, enable: {}, invalidate: {}) })
        lock.configure(filter: filter)
        let edge = CGPoint(x: -40, y: -1)
        let event = try mouseEvent(at: edge)

        for type: CGEventType in [.leftMouseDragged, .rightMouseDragged, .otherMouseDragged] {
            lock.handle(type, event: event, optionDown: { false })
            #expect(event.location == edge)
        }
        event.flags = .maskAlternate
        lock.handle(.mouseMoved, event: event, optionDown: { false })
        #expect(event.location == edge)
        event.flags = []
        lock.handle(.mouseMoved, event: event, optionDown: { true })
        #expect(event.location == edge)
        #expect(lock.blocked == 0)
    }

    @Test
    func recoversOnceFromDuplicateTimeoutNotifications() async throws {
        var enabled = true
        var attempts = 0
        let tap = DockLock.Tap(isEnabled: { enabled }, enable: { attempts += 1; enabled = true }, invalidate: {})
        let lock = DockLock(makeTap: { tap })
        lock.configure(filter: filter)
        #expect(lock.state == .active)
        enabled = false
        #expect(lock.state == .unavailable)
        let event = try mouseEvent(at: .zero)
        let result = await withCheckedContinuation { continuation in
            lock.onTapRecovery = { reason, recovered in continuation.resume(returning: (reason, recovered)) }
            lock.handle(.tapDisabledByTimeout, event: event)
            lock.handle(.tapDisabledByTimeout, event: event)
        }
        lock.onTapRecovery = nil
        #expect(result.0 == "timeout")
        #expect(result.1)
        #expect(attempts == 1)
        #expect(lock.state == .active)
    }

    @Test
    func refreshReportsFailureAndDiscardsTheDisabledTap() throws {
        var enabled = true
        var attempts = 0
        var invalidated = false
        var lastRecovery: (String, Bool)?
        let tap = DockLock.Tap(isEnabled: { enabled }, enable: { attempts += 1 }, invalidate: { invalidated = true })
        let lock = DockLock(makeTap: { tap })
        lock.onTapRecovery = { lastRecovery = ($0, $1) }
        lock.configure(filter: filter)
        enabled = false
        lock.handle(.tapDisabledByUserInput, event: try mouseEvent(at: .zero))
        lock.configure(filter: filter)
        #expect(attempts == 1)
        #expect(invalidated)
        #expect(lastRecovery?.0 == "user_input")
        #expect(lastRecovery?.1 == false)
        #expect(lock.state == .unavailable)
    }

    @Test
    func refreshRecoversEvenWithoutADisableCallback() {
        var enabled = true
        var lastReason: String?
        let tap = DockLock.Tap(isEnabled: { enabled }, enable: { enabled = true }, invalidate: {})
        let lock = DockLock(makeTap: { tap })
        lock.onTapRecovery = { reason, _ in lastReason = reason }
        lock.configure(filter: filter)
        enabled = false
        lock.configure(filter: filter)
        #expect(lastReason == "disabled_on_refresh")
        #expect(lock.state == .active)
    }

    private func mouseEvent(at point: CGPoint) throws -> CGEvent {
        try #require(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left))
    }
}
