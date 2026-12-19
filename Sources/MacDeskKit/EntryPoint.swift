import AppKit
import IOKit.pwr_mgt

@MainActor
func IOPMAssertionExists(_ id: IOPMAssertionID) -> Bool {
    IOPMAssertionCopyProperties(id)?.takeRetainedValue() != nil
}

@main
enum EntryPoint {
    @MainActor static func main() {
        let verify = CommandLine.arguments.dropFirst().contains("--verify")
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller: Controller
        if verify {
            let identifier = "local.macdeskkit.verification.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: identifier)!
            let journal = FileManager.default.temporaryDirectory.appending(path: identifier).appending(path: "events.json")
            controller = Controller(defaults: defaults, journalFile: journal)
        } else {
            controller = Controller()
        }
        let delegate = MenuApp(controller: controller, verify: verify)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
