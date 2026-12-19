import CoreGraphics
import Testing
import DockFilterCore

struct EdgeFilterTests {
    private let external = CGRect(x: -100, y: -200, width: 400, height: 200)
    private let builtIn = CGRect(x: 0, y: 0, width: 200, height: 100)

    @Test
    func blocksOnlyRepeatedDownwardInputAtExposedEdge() {
        let filter = EdgeFilter(externalDisplays: [external], displays: [external, builtIn])
        let exposed = CGPoint(x: -40, y: -1)
        let shared = CGPoint(x: 30, y: -1)
        let corner = CGPoint(x: -99, y: -1)
        let builtInEdge = CGPoint(x: 50, y: 99)
        #expect(filter.blocks(point: exposed, previous: exposed, deltaX: 0, deltaY: 3))
        #expect(!filter.blocks(point: exposed, previous: nil, deltaX: 0, deltaY: 3))
        #expect(!filter.blocks(point: exposed, previous: exposed, deltaX: 1, deltaY: 3))
        #expect(!filter.blocks(point: exposed, previous: exposed, deltaX: 0, deltaY: -1))
        #expect(!filter.blocks(point: shared, previous: shared, deltaX: 0, deltaY: 3))
        #expect(!filter.blocks(point: corner, previous: corner, deltaX: 0, deltaY: 3))
        #expect(!filter.blocks(point: builtInEdge, previous: builtInEdge, deltaX: 0, deltaY: 3))
    }
}
