import CoreGraphics

public struct EdgeFilter {
    private struct Edge {
        let bottom: CGFloat
        let exposed: [Range<CGFloat>]
    }

    private static let cornerMargin: CGFloat = 2
    private static let inset: CGFloat = 1
    private let edges: [Edge]

    public var hasProtectedEdges: Bool { !edges.isEmpty }

    public init(externalDisplays: [CGRect], displays: [CGRect]) {
        edges = externalDisplays.compactMap { display in
            let left = display.minX + Self.cornerMargin
            let right = display.maxX - Self.cornerMargin
            let bottom = display.maxY
            guard left < right, display.height >= 2 * Self.inset else { return nil }

            // Quartz rectangles use a common coordinate space, including on scaled displays.
            let shared = displays.filter {
                $0.minY <= bottom && bottom < $0.maxY && $0.minX < right && left < $0.maxX
            }.sorted { $0.minX < $1.minX }

            var exposed: [Range<CGFloat>] = []
            var start = left
            for neighbor in shared {
                if start < neighbor.minX { exposed.append(start..<neighbor.minX) }
                start = max(start, neighbor.maxX)
            }
            if start < right { exposed.append(start..<right) }
            return exposed.isEmpty ? nil : Edge(bottom: bottom, exposed: exposed)
        }
    }

    public func correctedLocation(_ point: CGPoint) -> CGPoint? {
        for edge in edges where point.y >= edge.bottom - Self.inset && point.y < edge.bottom {
            if edge.exposed.contains(where: { $0.contains(point.x) }) {
                // Inset one unit from the last row, including when the pointer slides along it.
                return CGPoint(x: point.x, y: edge.bottom - 2 * Self.inset)
            }
        }
        return nil
    }

    // The historical Probe still measures dropping repeated downward input.
    public func blocks(point: CGPoint, previous: CGPoint?, deltaX: Int64, deltaY: Int64) -> Bool {
        point == previous && deltaX == 0 && deltaY > 0 && correctedLocation(point) != nil
    }
}
