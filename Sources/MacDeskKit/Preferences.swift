import Foundation

enum Profile: String, CaseIterable, Codable {
    case normal = "Normal", work = "Work", desktop = "Desktop", background = "Background", night = "Night"

    var caffeine: CaffeineMode? {
        switch self {
        case .work, .desktop: .display
        case .background: .system
        case .normal, .night: nil
        }
    }

    var lidPolicy: LidPolicy { self == .desktop ? .desktop : .sleep }
    var symbol: String {
        switch self {
        case .normal: "laptopcomputer"
        case .work: "sun.max"
        case .desktop: "display"
        case .background: "bolt"
        case .night: "moon"
        }
    }
}

enum CaffeineMode: String, CaseIterable, Codable {
    case system, display

    func title(_ text: Text) -> String {
        self == .system ? text("Только система", "System only") : text("Экран и система", "Display and system")
    }
}

enum LidPolicy: String, CaseIterable, Codable {
    case profile, sleep, desktop, system, off

    func title(_ text: Text) -> String {
        switch self {
        case .profile: text("По профилю", "Use profile")
        case .sleep: text("Принудительный сон", "Force sleep")
        case .desktop: text("Desktop", "Desktop")
        case .system: text("Стандартное поведение macOS", "macOS default")
        case .off: text("Управление отключено", "Unmanaged")
        }
    }
}

enum Language: String, CaseIterable, Codable {
    case system, russian, english
}

struct Text {
    let language: Language

    func callAsFunction(_ russian: String, _ english: String) -> String {
        let isRussian = language == .russian || (language == .system && Locale.preferredLanguages.first?.hasPrefix("ru") == true)
        return isRussian ? russian : english
    }
}

struct Preferences: Codable {
    static let key = "preferences.v1"
    var profile = Profile.normal
    var lidPolicy = LidPolicy.profile
    var sleepDelay = 1
    var retryOnWake = false
    var stopOnBattery = false
    var paused = false
    var language = Language.system
    var dockEnabled = false

    var effectiveLidPolicy: LidPolicy { lidPolicy == .profile ? profile.lidPolicy : lidPolicy }

    static func load(from defaults: UserDefaults) -> Self {
        guard let data = defaults.data(forKey: key),
              var preferences = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        preferences.sleepDelay = min(30, max(0, preferences.sleepDelay))
        return preferences
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
