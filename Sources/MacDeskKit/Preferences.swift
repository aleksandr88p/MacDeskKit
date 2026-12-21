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
        case .normal: "display"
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
    static let retryIntervalOptions = [1, 2, 5, 10, 15, 30]
    static let retryMaxAttemptsOptions = [0, 1, 3, 5, 10]
    static let defaultRetryIntervalMinutes = 10
    static let defaultRetryMaxAttempts = 5

    var profile = Profile.normal
    var lidPolicy = LidPolicy.profile
    var sleepDelay = 1
    var retryOnWake = false
    var retryIntervalMinutes = defaultRetryIntervalMinutes
    var retryMaxAttempts = defaultRetryMaxAttempts
    var stopOnBattery = false
    var paused = false
    var language = Language.system
    var dockEnabled = false
    var cursorPortalEnabled = true
    var lastManualCaffeineMode = CaffeineMode.display
    var lastManualCaffeineMinutes: Int? = 60

    var effectiveLidPolicy: LidPolicy { lidPolicy == .profile ? profile.lidPolicy : lidPolicy }

    enum CodingKeys: String, CodingKey {
        case profile, lidPolicy, sleepDelay, retryOnWake, retryIntervalMinutes, retryMaxAttempts
        case stopOnBattery, paused, language, dockEnabled, cursorPortalEnabled
        case lastManualCaffeineMode, lastManualCaffeineMinutes
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        profile = try container.decodeIfPresent(Profile.self, forKey: .profile) ?? .normal
        lidPolicy = try container.decodeIfPresent(LidPolicy.self, forKey: .lidPolicy) ?? .profile
        sleepDelay = try container.decodeIfPresent(Int.self, forKey: .sleepDelay) ?? 1
        retryOnWake = try container.decodeIfPresent(Bool.self, forKey: .retryOnWake) ?? false
        retryIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .retryIntervalMinutes) ?? Self.defaultRetryIntervalMinutes
        retryMaxAttempts = try container.decodeIfPresent(Int.self, forKey: .retryMaxAttempts) ?? Self.defaultRetryMaxAttempts
        stopOnBattery = try container.decodeIfPresent(Bool.self, forKey: .stopOnBattery) ?? false
        paused = try container.decodeIfPresent(Bool.self, forKey: .paused) ?? false
        language = try container.decodeIfPresent(Language.self, forKey: .language) ?? .system
        dockEnabled = try container.decodeIfPresent(Bool.self, forKey: .dockEnabled) ?? false
        cursorPortalEnabled = try container.decodeIfPresent(Bool.self, forKey: .cursorPortalEnabled) ?? true
        lastManualCaffeineMode = try container.decodeIfPresent(CaffeineMode.self, forKey: .lastManualCaffeineMode) ?? .display
        if container.contains(.lastManualCaffeineMinutes) {
            lastManualCaffeineMinutes = try container.decodeIfPresent(Int.self, forKey: .lastManualCaffeineMinutes)
        } else {
            lastManualCaffeineMinutes = 60
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(profile, forKey: .profile)
        try container.encode(lidPolicy, forKey: .lidPolicy)
        try container.encode(sleepDelay, forKey: .sleepDelay)
        try container.encode(retryOnWake, forKey: .retryOnWake)
        try container.encode(retryIntervalMinutes, forKey: .retryIntervalMinutes)
        try container.encode(retryMaxAttempts, forKey: .retryMaxAttempts)
        try container.encode(stopOnBattery, forKey: .stopOnBattery)
        try container.encode(paused, forKey: .paused)
        try container.encode(language, forKey: .language)
        try container.encode(dockEnabled, forKey: .dockEnabled)
        try container.encode(cursorPortalEnabled, forKey: .cursorPortalEnabled)
        try container.encode(lastManualCaffeineMode, forKey: .lastManualCaffeineMode)
        if let lastManualCaffeineMinutes {
            try container.encode(lastManualCaffeineMinutes, forKey: .lastManualCaffeineMinutes)
        } else {
            try container.encodeNil(forKey: .lastManualCaffeineMinutes)
        }
    }

    static func load(from defaults: UserDefaults) -> Self {
        guard let data = defaults.data(forKey: key),
              var preferences = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        preferences.sleepDelay = min(30, max(0, preferences.sleepDelay))
        if !retryIntervalOptions.contains(preferences.retryIntervalMinutes) {
            preferences.retryIntervalMinutes = defaultRetryIntervalMinutes
        }
        if !retryMaxAttemptsOptions.contains(preferences.retryMaxAttempts) {
            preferences.retryMaxAttempts = defaultRetryMaxAttempts
        }
        if let minutes = preferences.lastManualCaffeineMinutes, !(1...10080).contains(minutes) {
            preferences.lastManualCaffeineMinutes = 60
        }
        return preferences
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
