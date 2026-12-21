import AppKit
@preconcurrency import ApplicationServices

struct PortalDisplay: Equatable, Sendable {
    let id: CGDirectDisplayID
    let bounds: CGRect
}

enum PortalEdge: CaseIterable, Equatable, Sendable {
    case top, bottom, left, right

    var opposite: PortalEdge {
        switch self {
        case .top: .bottom
        case .bottom: .top
        case .left: .right
        case .right: .left
        }
    }

    var isHorizontal: Bool {
        self == .top || self == .bottom
    }
}

struct PortalLink: Equatable, Sendable {
    let source: PortalDisplay
    let target: PortalDisplay
    let edge: PortalEdge
}

struct CursorPortalMap: Equatable, Sendable {
    static let defaultEdgeTolerance: CGFloat = 2
    static let defaultEdgeThreshold: CGFloat = 1.5
    static let defaultHotCornerMargin: CGFloat = 4
    static let defaultLandingInset: CGFloat = 4
    static let defaultMaxOvershoot: CGFloat = 24

    let displays: [PortalDisplay]
    let links: [PortalLink]
    let hotCornerMargin: CGFloat
    let edgeThreshold: CGFloat
    let landingInset: CGFloat

    var hasPortals: Bool { !links.isEmpty }

    init(
        displays: [PortalDisplay],
        edgeTolerance: CGFloat = defaultEdgeTolerance,
        edgeThreshold: CGFloat = defaultEdgeThreshold,
        hotCornerMargin: CGFloat = defaultHotCornerMargin,
        landingInset: CGFloat = defaultLandingInset
    ) {
        self.displays = displays
        self.edgeThreshold = edgeThreshold
        self.hotCornerMargin = hotCornerMargin
        self.landingInset = landingInset

        guard displays.count >= 2 else {
            self.links = []
            return
        }

        func neighbors(of source: PortalDisplay, on edge: PortalEdge) -> [PortalDisplay] {
            displays.filter { target in
                guard target.id != source.id else { return false }
                switch edge {
                case .bottom:
                    return abs(source.bounds.maxY - target.bounds.minY) <= edgeTolerance &&
                        min(source.bounds.maxX, target.bounds.maxX) - max(source.bounds.minX, target.bounds.minX) > 0
                case .top:
                    return abs(source.bounds.minY - target.bounds.maxY) <= edgeTolerance &&
                        min(source.bounds.maxX, target.bounds.maxX) - max(source.bounds.minX, target.bounds.minX) > 0
                case .right:
                    return abs(source.bounds.maxX - target.bounds.minX) <= edgeTolerance &&
                        min(source.bounds.maxY, target.bounds.maxY) - max(source.bounds.minY, target.bounds.minY) > 0
                case .left:
                    return abs(source.bounds.minX - target.bounds.maxX) <= edgeTolerance &&
                        min(source.bounds.maxY, target.bounds.maxY) - max(source.bounds.minY, target.bounds.minY) > 0
                }
            }
        }

        var resolved: [PortalLink] = []
        for source in displays {
            for edge in PortalEdge.allCases {
                let candidates = neighbors(of: source, on: edge)
                // Require an unambiguous 1-to-1 pairing on opposing edges.
                guard candidates.count == 1, let target = candidates.first else { continue }
                let reverse = neighbors(of: target, on: edge.opposite)
                guard reverse.count == 1, reverse.first?.id == source.id else { continue }
                resolved.append(PortalLink(source: source, target: target, edge: edge))
            }
        }
        self.links = resolved
    }

    func display(containing point: CGPoint) -> PortalDisplay? {
        if let exact = displays.first(where: { $0.bounds.contains(point) }) {
            return exact
        }
        // Fallback for floating-point edge coordinates right on maxX/maxY.
        var best: (display: PortalDisplay, distance: CGFloat)?
        for display in displays {
            let expanded = display.bounds.insetBy(dx: -1.5, dy: -1.5)
            guard expanded.contains(point) else { continue }
            let dx = max(display.bounds.minX - point.x, 0, point.x - display.bounds.maxX)
            let dy = max(display.bounds.minY - point.y, 0, point.y - display.bounds.maxY)
            let dist = dx * dx + dy * dy
            if best == nil || dist < best!.distance {
                best = (display, dist)
            }
        }
        return best?.display
    }

    func link(from sourceID: CGDirectDisplayID, edge: PortalEdge) -> PortalLink? {
        links.first { $0.source.id == sourceID && $0.edge == edge }
    }

    func link(from sourceID: CGDirectDisplayID, to targetID: CGDirectDisplayID) -> PortalLink? {
        links.first { $0.source.id == sourceID && $0.target.id == targetID }
    }

    func mapProportionally(_ value: CGFloat, from sourceBounds: CGRect, to targetBounds: CGRect, horizontal: Bool) -> CGFloat {
        if horizontal {
            guard sourceBounds.width > 0, targetBounds.width > 0 else { return targetBounds.minX }
            let ratio = Self.clamp((value - sourceBounds.minX) / sourceBounds.width, min: 0, max: 1)
            let mapped = targetBounds.minX + ratio * targetBounds.width
            return Self.clamp(mapped, min: targetBounds.minX, max: targetBounds.maxX - 1)
        } else {
            guard sourceBounds.height > 0, targetBounds.height > 0 else { return targetBounds.minY }
            let ratio = Self.clamp((value - sourceBounds.minY) / sourceBounds.height, min: 0, max: 1)
            let mapped = targetBounds.minY + ratio * targetBounds.height
            return Self.clamp(mapped, min: targetBounds.minY, max: targetBounds.maxY - 1)
        }
    }

    func isHotCorner(point: CGPoint, on bounds: CGRect, edge: PortalEdge) -> Bool {
        guard hotCornerMargin > 0 else { return false }
        if edge.isHorizontal {
            return point.x < bounds.minX + hotCornerMargin || point.x > bounds.maxX - hotCornerMargin
        } else {
            return point.y < bounds.minY + hotCornerMargin || point.y > bounds.maxY - hotCornerMargin
        }
    }

    func targetPointForEdgePush(
        link: PortalLink,
        point: CGPoint,
        lastLocation: CGPoint?,
        deltaX: CGFloat,
        deltaY: CGFloat
    ) -> CGPoint? {
        let s = link.source.bounds
        let t = link.target.bounds
        guard !isHotCorner(point: point, on: s, edge: link.edge) else { return nil }

        let inset = min(landingInset, max(1, (link.edge.isHorizontal ? t.height : t.width) / 4))
        switch link.edge {
        case .bottom:
            guard deltaY > 0, point.y >= s.maxY - edgeThreshold else { return nil }
            if let last = lastLocation {
                let wasAtEdge = last.y >= s.maxY - edgeThreshold
                let pushedPast = last.y + deltaY >= s.maxY
                guard wasAtEdge || pushedPast else { return nil }
            }
            let overshoot = lastLocation.map { max(0, ($0.y + deltaY) - s.maxY) } ?? max(0, deltaY)
            let depth = max(inset, min(overshoot, Self.defaultMaxOvershoot))
            let mappedX = mapProportionally(point.x, from: s, to: t, horizontal: true)
            let mappedY = Self.clamp(t.minY + depth, min: t.minY + inset, max: t.maxY - 1)
            return CGPoint(x: mappedX, y: mappedY)

        case .top:
            guard deltaY < 0, point.y <= s.minY + edgeThreshold else { return nil }
            if let last = lastLocation {
                let wasAtEdge = last.y <= s.minY + edgeThreshold
                let pushedPast = last.y + deltaY <= s.minY
                guard wasAtEdge || pushedPast else { return nil }
            }
            let overshoot = lastLocation.map { max(0, s.minY - ($0.y + deltaY)) } ?? max(0, -deltaY)
            let depth = max(inset, min(overshoot, Self.defaultMaxOvershoot))
            let mappedX = mapProportionally(point.x, from: s, to: t, horizontal: true)
            let mappedY = Self.clamp(t.maxY - depth, min: t.minY, max: t.maxY - inset)
            return CGPoint(x: mappedX, y: mappedY)

        case .right:
            guard deltaX > 0, point.x >= s.maxX - edgeThreshold else { return nil }
            if let last = lastLocation {
                let wasAtEdge = last.x >= s.maxX - edgeThreshold
                let pushedPast = last.x + deltaX >= s.maxX
                guard wasAtEdge || pushedPast else { return nil }
            }
            let overshoot = lastLocation.map { max(0, ($0.x + deltaX) - s.maxX) } ?? max(0, deltaX)
            let depth = max(inset, min(overshoot, Self.defaultMaxOvershoot))
            let mappedY = mapProportionally(point.y, from: s, to: t, horizontal: false)
            let mappedX = Self.clamp(t.minX + depth, min: t.minX + inset, max: t.maxX - 1)
            return CGPoint(x: mappedX, y: mappedY)

        case .left:
            guard deltaX < 0, point.x <= s.minX + edgeThreshold else { return nil }
            if let last = lastLocation {
                let wasAtEdge = last.x <= s.minX + edgeThreshold
                let pushedPast = last.x + deltaX <= s.minX
                guard wasAtEdge || pushedPast else { return nil }
            }
            let overshoot = lastLocation.map { max(0, s.minX - ($0.x + deltaX)) } ?? max(0, -deltaX)
            let depth = max(inset, min(overshoot, Self.defaultMaxOvershoot))
            let mappedY = mapProportionally(point.y, from: s, to: t, horizontal: false)
            let mappedX = Self.clamp(t.maxX - depth, min: t.minX, max: t.maxX - inset)
            return CGPoint(x: mappedX, y: mappedY)
        }
    }

    func targetPointForNativeCrossing(
        link: PortalLink,
        from lastLocation: CGPoint,
        to currentLocation: CGPoint,
        deltaX: CGFloat,
        deltaY: CGFloat
    ) -> CGPoint? {
        let s = link.source.bounds
        let t = link.target.bounds
        let inset = min(landingInset, max(1, (link.edge.isHorizontal ? t.height : t.width) / 4))

        switch link.edge {
        case .bottom:
            guard deltaY > 0 || (deltaY == 0 && currentLocation.y > lastLocation.y) else { return nil }
            let crossX = Self.interpolate(axisAt: s.maxY, from: lastLocation.y, to: currentLocation.y,
                                          otherFrom: lastLocation.x, otherTo: currentLocation.x)
            let mappedX = mapProportionally(crossX, from: s, to: t, horizontal: true)
            let mappedY = Self.clamp(max(currentLocation.y, t.minY + inset), min: t.minY + inset, max: t.maxY - 1)
            return CGPoint(x: mappedX, y: mappedY)

        case .top:
            guard deltaY < 0 || (deltaY == 0 && currentLocation.y < lastLocation.y) else { return nil }
            let crossX = Self.interpolate(axisAt: s.minY, from: lastLocation.y, to: currentLocation.y,
                                          otherFrom: lastLocation.x, otherTo: currentLocation.x)
            let mappedX = mapProportionally(crossX, from: s, to: t, horizontal: true)
            let mappedY = Self.clamp(min(currentLocation.y, t.maxY - inset), min: t.minY, max: t.maxY - inset)
            return CGPoint(x: mappedX, y: mappedY)

        case .right:
            guard deltaX > 0 || (deltaX == 0 && currentLocation.x > lastLocation.x) else { return nil }
            let crossY = Self.interpolate(axisAt: s.maxX, from: lastLocation.x, to: currentLocation.x,
                                          otherFrom: lastLocation.y, otherTo: currentLocation.y)
            let mappedY = mapProportionally(crossY, from: s, to: t, horizontal: false)
            let mappedX = Self.clamp(max(currentLocation.x, t.minX + inset), min: t.minX + inset, max: t.maxX - 1)
            return CGPoint(x: mappedX, y: mappedY)

        case .left:
            guard deltaX < 0 || (deltaX == 0 && currentLocation.x < lastLocation.x) else { return nil }
            let crossY = Self.interpolate(axisAt: s.minX, from: lastLocation.x, to: currentLocation.x,
                                          otherFrom: lastLocation.y, otherTo: currentLocation.y)
            let mappedY = mapProportionally(crossY, from: s, to: t, horizontal: false)
            let mappedX = Self.clamp(min(currentLocation.x, t.maxX - inset), min: t.minX, max: t.maxX - inset)
            return CGPoint(x: mappedX, y: mappedY)
        }
    }

    private static func interpolate(
        axisAt boundary: CGFloat,
        from a0: CGFloat,
        to a1: CGFloat,
        otherFrom b0: CGFloat,
        otherTo b1: CGFloat
    ) -> CGFloat {
        let span = a1 - a0
        guard abs(span) > 0.001 else { return b1 }
        let frac = clamp((boundary - a0) / span, min: 0, max: 1)
        return b0 + frac * (b1 - b0)
    }

    private static func clamp(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
        if lower > upper { return lower }
        return Swift.min(upper, Swift.max(lower, value))
    }
}

struct CursorPortalEngine: Sendable {
    static let defaultCooldown: TimeInterval = 0.08

    struct WarpAction: Equatable, Sendable {
        let target: CGPoint
        let fromDisplay: CGDirectDisplayID
        let toDisplay: CGDirectDisplayID
        let edge: PortalEdge
    }

    private struct RecentWarp: Sendable {
        let time: TimeInterval
        let fromDisplay: CGDirectDisplayID
        let toDisplay: CGDirectDisplayID
    }

    let map: CursorPortalMap
    let cooldown: TimeInterval
    private var lastDisplayID: CGDirectDisplayID?
    private var lastLocation: CGPoint?
    private var recentWarp: RecentWarp?

    init(map: CursorPortalMap, cooldown: TimeInterval = defaultCooldown) {
        self.map = map
        self.cooldown = cooldown
    }

    mutating func resetTracking() {
        lastDisplayID = nil
        lastLocation = nil
        recentWarp = nil
    }

    mutating func process(
        location: CGPoint,
        deltaX: CGFloat,
        deltaY: CGFloat,
        now: TimeInterval
    ) -> WarpAction? {
        guard map.hasPortals, let currentDisplay = map.display(containing: location) else {
            lastDisplayID = nil
            lastLocation = nil
            return nil
        }

        if let recent = recentWarp {
            if now - recent.time < cooldown {
                // Ignore in-flight events still carrying coordinates from the source display.
                if currentDisplay.id != recent.fromDisplay {
                    lastDisplayID = currentDisplay.id
                    lastLocation = location
                }
                return nil
            } else {
                recentWarp = nil
            }
        }

        // 1. Check native macOS crossing across an overlapping portal edge.
        if let prevID = lastDisplayID, let prevLoc = lastLocation, prevID != currentDisplay.id,
           let link = map.link(from: prevID, to: currentDisplay.id),
           let target = map.targetPointForNativeCrossing(
               link: link,
               from: prevLoc,
               to: location,
               deltaX: deltaX,
               deltaY: deltaY
           ) {
            return commitWarp(target: target, link: link, now: now)
        }

        // 2. Check edge-clamped push on an exposed portal edge.
        let prevOnSameDisplay = lastDisplayID == currentDisplay.id ? lastLocation : nil
        for edge in PortalEdge.allCases {
            guard let link = map.link(from: currentDisplay.id, edge: edge) else { continue }
            if let target = map.targetPointForEdgePush(
                link: link,
                point: location,
                lastLocation: prevOnSameDisplay,
                deltaX: deltaX,
                deltaY: deltaY
            ) {
                return commitWarp(target: target, link: link, now: now)
            }
        }

        lastDisplayID = currentDisplay.id
        lastLocation = location
        return nil
    }

    private mutating func commitWarp(target: CGPoint, link: PortalLink, now: TimeInterval) -> WarpAction {
        recentWarp = RecentWarp(time: now, fromDisplay: link.source.id, toDisplay: link.target.id)
        lastDisplayID = link.target.id
        lastLocation = target
        return WarpAction(
            target: target,
            fromDisplay: link.source.id,
            toDisplay: link.target.id,
            edge: link.edge
        )
    }
}

@MainActor
final class CursorPortal {
    static let syntheticEventTag: Int64 = 0x4D444B50

    enum State: String {
        case off, waiting, permission, unavailable, active
    }

    var onState: ((State) -> Void)?
    var state: State {
        guard reportedState == .active else { return reportedState }
        return tap?.isEnabled() == true ? .active : .unavailable
    }

    private var reportedState = State.off
    private var engine: CursorPortalEngine?
    private var tap: DockLock.Tap?
    private let makeTap: (() -> DockLock.Tap?)?
    private let relocateCursor: (CGPoint, CGEventType, CGEventFlags) -> Void
    private let nowProvider: () -> TimeInterval

    static func makeZeroSuppressionEventSource() -> CGEventSource? {
        guard let source = CGEventSource(stateID: .privateState) else { return nil }
        source.localEventsSuppressionInterval = 0
        let all: CGEventFilterMask = [
            .permitLocalMouseEvents,
            .permitLocalKeyboardEvents,
            .permitSystemDefinedEvents
        ]
        source.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateSuppressionInterval)
        source.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateRemoteMouseDrag)
        return source
    }

    init(
        makeTap: (() -> DockLock.Tap?)? = nil,
        relocateCursor: ((CGPoint, CGEventType, CGEventFlags) -> Void)? = nil,
        nowProvider: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.makeTap = makeTap
        self.nowProvider = nowProvider
        if let relocateCursor {
            self.relocateCursor = relocateCursor
        } else {
            let source = Self.makeZeroSuppressionEventSource()
            self.relocateCursor = { point, type, flags in
                let button: CGMouseButton = switch type {
                case .rightMouseDragged: .right
                case .otherMouseDragged: .center
                default: .left
                }
                if let synthetic = CGEvent(
                    mouseEventSource: source,
                    mouseType: type,
                    mouseCursorPosition: point,
                    mouseButton: button
                ) {
                    synthetic.flags = flags
                    synthetic.setIntegerValueField(.mouseEventDeltaX, value: 0)
                    synthetic.setIntegerValueField(.mouseEventDeltaY, value: 0)
                    synthetic.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventTag)
                    synthetic.post(tap: .cghidEventTap)
                } else {
                    _ = CGWarpMouseCursorPosition(point)
                }
            }
        }
    }

    func configure(enabled: Bool, prompt: Bool = false) {
        guard enabled else { suspend(.off); return }
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else {
            suspend(.waiting)
            return
        }
        let screens = ids.prefix(Int(count))
            .filter { CGDisplayIsInMirrorSet($0) == 0 }
            .map { PortalDisplay(id: $0, bounds: CGDisplayBounds($0)) }
        let map = CursorPortalMap(displays: screens)
        guard map.hasPortals else {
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
        configure(map: map)
    }

    func configure(map: CursorPortalMap) {
        guard map.hasPortals else {
            suspend(.waiting)
            return
        }
        if engine?.map != map {
            engine = CursorPortalEngine(map: map)
        }
        if let tap {
            if !tap.isEnabled() {
                tap.enable()
                if tap.isEnabled() {
                    transition(.active)
                } else {
                    suspend(.unavailable)
                }
            } else {
                transition(.active)
            }
            return
        }
        tap = makeTap?()
        guard tap?.isEnabled() == true else {
            suspend(.unavailable)
            return
        }
        transition(.active)
    }

    func suspend(_ newState: State = .off) {
        tap?.invalidate()
        tap = nil
        engine = nil
        transition(newState)
    }

    /// Processes a pointer event. Returns `true` if Cursor Portal handled/relocated the event.
    @discardableResult
    func handle(_ type: CGEventType, event: CGEvent) -> Bool {
        guard state == .active, engine != nil else { return false }
        if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticEventTag {
            return true
        }
        switch type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            let location = event.location
            let deltaX = CGFloat(event.getIntegerValueField(.mouseEventDeltaX))
            let deltaY = CGFloat(event.getIntegerValueField(.mouseEventDeltaY))
            guard let action = engine?.process(
                location: location,
                deltaX: deltaX,
                deltaY: deltaY,
                now: nowProvider()
            ) else {
                return false
            }
            relocateCursor(action.target, type, event.flags)
            event.location = action.target
            return true
        default:
            return false
        }
    }

    private func transition(_ newState: State) {
        guard reportedState != newState else { return }
        reportedState = newState
        onState?(newState)
    }
}
