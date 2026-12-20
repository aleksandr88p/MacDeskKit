import AppKit
import Testing
@testable import MacDeskKit

@MainActor
struct MenuMarkTests {
    @Test
    func rendersOnlyTheMonochromeBrandMarkAsTemplate() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let brand = try #require(NSImage(contentsOf: root.appending(path: "Assets/MenuMark.pdf")))
        let image = try #require(MenuApp.menuBarImage(brand: brand))
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 18, height: 18))
        #expect(image.tiffRepresentation != nil)
    }
}
