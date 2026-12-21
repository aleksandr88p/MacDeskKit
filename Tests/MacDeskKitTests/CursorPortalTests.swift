import AppKit
import DockFilterCore
import Foundation
import Testing
@testable import MacDeskKit

@MainActor
struct CursorPortalTests {
    private let topWide = PortalDisplay(id: 1, bounds: CGRect(x: -524, y: -1440, width: 2560, height: 1440))
    private let bottomNarrow = PortalDisplay(id: 2, bounds: CGRect(x: 0, y: 0, width: 1470, height: 956))

    @Test
    func mapsProportionalCoordinatesAcrossFullWidth() {
        let map = CursorPortalMap(displays: [topWide, bottomNarrow])
        #expect(map.hasPortals)
        #expect(map.links.count == 2)

        // 0%, 25%, 50%, 75%, 100% from topWide -> bottomNarrow
        let ratios: [CGFloat] = [0.0, 0.25, 0.5, 0.75, 1.0]
        for ratio in ratios {
            let sourceX = topWide.bounds.minX + ratio * topWide.bounds.width
            let expectedX = min(bottomNarrow.bounds.maxX - 1, bottomNarrow.bounds.minX + ratio * bottomNarrow.bounds.width)
            let mapped = map.mapProportionally(sourceX, from: topWide.bounds, to: bottomNarrow.bounds, horizontal: true)
            #expect(abs(mapped - expectedX) < 0.001)
        }

        // Reverse direction: 0%, 25%, 50%, 75%, 100% from bottomNarrow -> topWide
        for ratio in ratios {
            let sourceX = bottomNarrow.bounds.minX + ratio * bottomNarrow.bounds.width
            let expectedX = min(topWide.bounds.maxX - 1, topWide.bounds.minX + ratio * topWide.bounds.width)
            let mapped = map.mapProportionally(sourceX, from: bottomNarrow.bounds, to: topWide.bounds, horizontal: true)
            #expect(abs(mapped - expectedX) < 0.001)
        }
    }

    @Test
    func handlesTopBottomAndLeftRightArrangementsAndReverseTransitions() {
        // 1. Stacked top/bottom: exposed left wing edge-push + reverse native crossing
        let stackedMap = CursorPortalMap(displays: [topWide, bottomNarrow])
        var stacked = CursorPortalEngine(map: stackedMap, cooldown: 0.08)

        // Move to exposed bottom edge without pushing past -> no warp
        #expect(stacked.process(location: CGPoint(x: -200, y: -10), deltaX: 0, deltaY: 5, now: 1.0) == nil)
        #expect(stacked.process(location: CGPoint(x: -200, y: -0.5), deltaX: 0, deltaY: 9, now: 1.01) == nil)
        // Slide horizontally along exposed edge -> no warp
        #expect(stacked.process(location: CGPoint(x: -190, y: -0.5), deltaX: 10, deltaY: 0, now: 1.02) == nil)

        // Push past exposed bottom edge (deltaY > 0) -> warps proportionally to bottomNarrow
        let down = stacked.process(location: CGPoint(x: -190, y: -0.5), deltaX: 0, deltaY: 6, now: 1.03)
        #expect(down != nil)
        let expectedDownX: CGFloat = (-190.0 - (-524.0)) / 2560.0 * 1470.0
        #expect(down?.toDisplay == bottomNarrow.id)
        #expect(abs((down?.target.x ?? -1) - expectedDownX) < 0.01)
        #expect((down?.target.y ?? -1) >= bottomNarrow.bounds.minY + stackedMap.landingInset)

        // Reverse native crossing back up (after cooldown) from overlapping section
        let up = stacked.process(location: CGPoint(x: expectedDownX, y: -3), deltaX: 0, deltaY: -8, now: 1.20)
        #expect(up != nil)
        #expect(up?.toDisplay == topWide.id)
        #expect(abs((up?.target.x ?? 0) - (-190)) < 0.5)
        #expect((up?.target.y ?? 0) <= topWide.bounds.maxY - stackedMap.landingInset)

        // 2. Left/right arrangement with different heights and vertical offset
        let leftTall = PortalDisplay(id: 10, bounds: CGRect(x: -1600, y: -200, width: 1600, height: 1200))
        let rightShort = PortalDisplay(id: 11, bounds: CGRect(x: 0, y: 0, width: 1440, height: 900))
        let sideMap = CursorPortalMap(displays: [leftTall, rightShort])
        var side = CursorPortalEngine(map: sideMap, cooldown: 0.08)

        // 25% height on leftTall (-200 + 300 = 100) pushing right past x = 0 (exposed or shared)
        #expect(side.process(location: CGPoint(x: -1, y: -100), deltaX: 0, deltaY: 0, now: 2.0) == nil)
        // Exposed upper wing on leftTall (y = -100, which is 100/1200 of height)
        let rightWarp = side.process(location: CGPoint(x: -0.5, y: -100), deltaX: 5, deltaY: 0, now: 2.01)
        #expect(rightWarp?.toDisplay == rightShort.id)
        let expectedRightY = (100.0 / 1200.0) * 900.0
        #expect(abs((rightWarp?.target.y ?? -1) - expectedRightY) < 0.01)
        #expect((rightWarp?.target.x ?? -1) >= rightShort.bounds.minX + sideMap.landingInset)

        // Reverse crossing from rightShort -> leftTall
        let leftWarp = side.process(location: CGPoint(x: -2, y: expectedRightY), deltaX: -6, deltaY: 0, now: 2.20)
        #expect(leftWarp?.toDisplay == leftTall.id)
        #expect(abs((leftWarp?.target.y ?? 0) - (-100)) < 0.5)
        #expect((leftWarp?.target.x ?? 0) <= leftTall.bounds.maxX - sideMap.landingInset)
    }

    @Test
    func preservesHotCornersAndNativeFallbackOnSingleOrAmbiguousLayouts() {
        // Single display -> no portals
        let single = CursorPortalMap(displays: [bottomNarrow])
        #expect(!single.hasPortals)

        // Ambiguous 1-over-2 layout -> no portals along ambiguous edges
        let bottomLeft = PortalDisplay(id: 2, bounds: CGRect(x: -524, y: 0, width: 1200, height: 800))
        let bottomRight = PortalDisplay(id: 3, bounds: CGRect(x: 676, y: 0, width: 1200, height: 800))
        let ambiguous = CursorPortalMap(displays: [topWide, bottomLeft, bottomRight])
        #expect(ambiguous.link(from: topWide.id, edge: .bottom) == nil)
        #expect(ambiguous.link(from: bottomLeft.id, edge: .top) == nil)
        #expect(ambiguous.link(from: bottomRight.id, edge: .top) == nil)
        // Unambiguous side-by-side pair bottomLeft <-> bottomRight still works
        #expect(ambiguous.link(from: bottomLeft.id, edge: .right)?.target.id == bottomRight.id)
        #expect(ambiguous.link(from: bottomRight.id, edge: .left)?.target.id == bottomLeft.id)

        // Hot corners on portal edge do not trigger edge-push warp
        let map = CursorPortalMap(displays: [topWide, bottomNarrow])
        var engine = CursorPortalEngine(map: map)
        #expect(engine.process(location: CGPoint(x: topWide.bounds.minX + 1, y: -0.5), deltaX: 0, deltaY: 5, now: 1.0) == nil)
        #expect(engine.process(location: CGPoint(x: topWide.bounds.maxX - 1, y: -0.5), deltaX: 0, deltaY: 5, now: 1.01) == nil)
    }

    @Test
    func preventsRetriggerAndPingPongDuringCooldown() {
        let map = CursorPortalMap(displays: [topWide, bottomNarrow])
        var engine = CursorPortalEngine(map: map, cooldown: 0.08)

        let first = engine.process(location: CGPoint(x: -200, y: -0.5), deltaX: 0, deltaY: 6, now: 10.0)
        #expect(first?.toDisplay == bottomNarrow.id)

        // In-flight event still carrying source display coordinates during cooldown -> suppressed
        #expect(engine.process(location: CGPoint(x: -200, y: -0.5), deltaX: 0, deltaY: 4, now: 10.01) == nil)
        // Normal movement continuing on target display during cooldown passes through untouched
        let continued = CGPoint(x: first!.target.x + 8, y: first!.target.y + 12)
        #expect(engine.process(location: continued, deltaX: 8, deltaY: 12, now: 10.02) == nil)
        // Immediate opposite motion during cooldown -> suppressed (no ping-pong)
        #expect(engine.process(location: CGPoint(x: first!.target.x, y: 0.5), deltaX: 0, deltaY: -6, now: 10.03) == nil)
        // After cooldown expires, reverse crossing works again
        let back = engine.process(location: CGPoint(x: first!.target.x, y: -3), deltaX: 0, deltaY: -6, now: 10.12)
        #expect(back?.toDisplay == topWide.id)
    }

    @Test
    func disabledStateDraggingAndCompatibilityWithDockLock() throws {
        var now: TimeInterval = 5.0
        var warpedTo: [(CGPoint, CGEventType)] = []
        let tap = DockLock.Tap(isEnabled: { true }, enable: {}, invalidate: {})
        let portal = CursorPortal(
            makeTap: { tap },
            relocateCursor: { point, type, _ in warpedTo.append((point, type)) },
            nowProvider: { now }
        )
        let map = CursorPortalMap(displays: [topWide, bottomNarrow])
        portal.configure(map: map)
        #expect(portal.state == .active)

        // Zero-suppression event source disables macOS's 0.25s post-event hardware freeze
        let source = try #require(CursorPortal.makeZeroSuppressionEventSource())
        #expect(source.localEventsSuppressionInterval == 0)
        #expect(source.getLocalEventsFilterDuringSuppressionState(.eventSuppressionStateSuppressionInterval).contains(.permitLocalMouseEvents))
        #expect(source.getLocalEventsFilterDuringSuppressionState(.eventSuppressionStateRemoteMouseDrag).contains(.permitLocalMouseEvents))

        // Dragging event crosses smoothly across exposed edge
        let dragEvent = try #require(CGEvent(
            mouseEventSource: nil,
            mouseType: .leftMouseDragged,
            mouseCursorPosition: CGPoint(x: -200, y: -0.5),
            mouseButton: .left
        ))
        dragEvent.setIntegerValueField(.mouseEventDeltaY, value: 6)
        let handled = portal.handle(.leftMouseDragged, event: dragEvent)
        #expect(handled)
        #expect(warpedTo.count == 1)
        #expect(warpedTo[0].1 == .leftMouseDragged)
        #expect(dragEvent.location == warpedTo[0].0)

        // Tagged synthetic relocation events pass through without re-triggering
        let syntheticEcho = try #require(CGEvent(
            mouseEventSource: nil,
            mouseType: .leftMouseDragged,
            mouseCursorPosition: warpedTo[0].0,
            mouseButton: .left
        ))
        syntheticEcho.setIntegerValueField(.eventSourceUserData, value: CursorPortal.syntheticEventTag)
        #expect(portal.handle(.leftMouseDragged, event: syntheticEcho))
        #expect(warpedTo.count == 1)

        // Suspend / disable immediately stops handling events
        portal.suspend(.off)
        #expect(portal.state == .off)
        now = 6.0
        let moveEvent = try #require(CGEvent(
            mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: CGPoint(x: -200, y: -0.5),
            mouseButton: .left
        ))
        moveEvent.setIntegerValueField(.mouseEventDeltaY, value: 6)
        #expect(!portal.handle(.mouseMoved, event: moveEvent))
        #expect(warpedTo.count == 1)

        // Dock Lock still runs independently on horizontal edge slide when Cursor Portal does not warp
        let dockFilter = EdgeFilter(externalDisplays: [topWide.bounds], displays: [topWide.bounds, bottomNarrow.bounds])
        let dock = DockLock(makeTap: { DockLock.Tap(isEnabled: { true }, enable: {}, invalidate: {}) })
        dock.configure(filter: dockFilter)
        portal.configure(map: map)
        now = 7.0
        let slide = try #require(CGEvent(
            mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: CGPoint(x: -200, y: -0.5),
            mouseButton: .left
        ))
        slide.setIntegerValueField(.mouseEventDeltaX, value: 8)
        slide.setIntegerValueField(.mouseEventDeltaY, value: 0)
        #expect(!portal.handle(.mouseMoved, event: slide))
        dock.handle(.mouseMoved, event: slide, optionDown: { false })
        #expect(slide.location == CGPoint(x: -200, y: -2))
    }

    @Test
    func persistsGlobalSettingIndependentlyOfProfiles() throws {
        let defaults = try #require(UserDefaults(suiteName: "local.macdeskkit.portal.tests.\(UUID().uuidString)"))
        // Default is enabled
        var prefs = Preferences.load(from: defaults)
        #expect(prefs.cursorPortalEnabled)

        // Legacy JSON without cursorPortalEnabled decodes as enabled by default
        let legacy = Data(#"{"profile":"Work","dockEnabled":false}"#.utf8)
        defaults.set(legacy, forKey: Preferences.key)
        prefs = Preferences.load(from: defaults)
        #expect(prefs.cursorPortalEnabled)

        // Disabling persists across reloads and profile changes
        let journalFile = FileManager.default.temporaryDirectory
            .appending(path: "portal-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: journalFile) }
        let controller = Controller(defaults: defaults, journalFile: journalFile)
        controller.setCursorPortalEnabled(false)
        #expect(!controller.preferences.cursorPortalEnabled)

        for profile in Profile.allCases {
            controller.update { $0.profile = profile }
            #expect(!controller.preferences.cursorPortalEnabled)
        }

        let reloaded = Preferences.load(from: defaults)
        #expect(!reloaded.cursorPortalEnabled)
    }
}
