import CoreGraphics

public struct EdgeFilter {
    let externalDisplays: [CGRect]
    let displays: [CGRect]

    public init(externalDisplays: [CGRect], displays: [CGRect]) {
        self.externalDisplays = externalDisplays
        self.displays = displays
    }

    public func blocks(point: CGPoint, previous: CGPoint?, deltaX: Int64, deltaY: Int64) -> Bool {
        guard point == previous, deltaX == 0, deltaY > 0 else { return false }

        for display in externalDisplays where display.contains(point) && point.y >= display.maxY - 1 {
            // Preserve a small approach area for both bottom hot corners.
            guard point.x >= display.minX + 12, point.x < display.maxX - 12 else { return false }
            let below = CGPoint(x: point.x, y: display.maxY)
            return !displays.contains { $0.contains(below) }
        }
        return false
    }
}
