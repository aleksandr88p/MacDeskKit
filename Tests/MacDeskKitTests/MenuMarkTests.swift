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
        let inactive = try #require(MenuApp.menuBarImage(brand: brand, caffeineActive: false))
        let active = try #require(MenuApp.menuBarImage(brand: brand, caffeineActive: true))
        #expect(inactive.isTemplate)
        #expect(active.isTemplate)
        #expect(inactive.size == NSSize(width: 18, height: 18))
        #expect(active.size == NSSize(width: 18, height: 18))
        let inactiveData = try #require(inactive.tiffRepresentation)
        let activeData = try #require(active.tiffRepresentation)
        #expect(inactiveData != activeData)
    }

    @Test
    func formatsTooltipInRussianAndEnglish() {
        let ru = MenuApp.toolTip(
            profile: .work,
            paused: false,
            caffeine: .display,
            expiry: nil,
            dockState: .active,
            text: Text(language: .russian)
        )
        #expect(ru.contains("MacDeskKit · Work"))
        #expect(ru.contains("Caffeine: Экран и система (бессрочно)"))
        #expect(ru.contains("Dock Lock: перехват активен"))

        let en = MenuApp.toolTip(
            profile: .normal,
            paused: true,
            caffeine: nil,
            expiry: nil,
            dockState: .off,
            text: Text(language: .english)
        )
        #expect(en.contains("MacDeskKit · Normal (paused)"))
        #expect(en.contains("Caffeine: off"))
        #expect(en.contains("Dock Lock: off"))
    }

    @Test
    func exposesReleaseVersionAndAboutMetadata() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let versionFile = try String(contentsOf: root.appending(path: "VERSION"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(versionFile == "1.0.0")
        #expect(MenuApp.authorName == "Aleksandr Pylaev")
        #expect(MenuApp.licenseName == "MIT")
        #expect(MenuApp.repositoryURL.absoluteString == "https://github.com/aleksandr88p/MacDeskKit")
        #expect(!MenuApp.appVersion().isEmpty)
    }
}
