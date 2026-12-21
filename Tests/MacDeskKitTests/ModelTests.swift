import Foundation
import Testing
@testable import MacDeskKit

struct ModelTests {
    @Test
    func profileMatrixAndPersistence() throws {
        let defaults = try #require(UserDefaults(suiteName: "local.macdeskkit.tests.\(UUID().uuidString)"))
        var preferences = Preferences.load(from: defaults)
        #expect(preferences.profile == .normal)
        #expect(preferences.effectiveLidPolicy == .sleep)
        #expect(preferences.profile.caffeine == nil)
        #expect(Profile.work.caffeine == .display)
        #expect(Profile.desktop.caffeine == .display)
        #expect(Profile.background.caffeine == .system)
        #expect(Profile.night.caffeine == nil)
        preferences.profile = .desktop
        #expect(preferences.effectiveLidPolicy == .desktop)
        preferences.lidPolicy = .system
        preferences.dockEnabled = true
        preferences.save(to: defaults)
        let loaded = Preferences.load(from: defaults)
        #expect(loaded.profile == .desktop)
        #expect(loaded.effectiveLidPolicy == .system)
        #expect(loaded.dockEnabled)
    }

    @Test
    func persistsManualCaffeinePresetAndDecodesLegacyJSON() throws {
        let defaults = try #require(UserDefaults(suiteName: "local.macdeskkit.tests.\(UUID().uuidString)"))
        let legacy = Data(#"{"profile":"Night","lidPolicy":"profile","sleepDelay":5,"retryOnWake":true,"stopOnBattery":false,"paused":false,"language":"russian","dockEnabled":true}"#.utf8)
        defaults.set(legacy, forKey: Preferences.key)
        var loaded = Preferences.load(from: defaults)
        #expect(loaded.profile == .night)
        #expect(loaded.lastManualCaffeineMode == .display)
        #expect(loaded.lastManualCaffeineMinutes == 60)

        loaded.lastManualCaffeineMode = .system
        loaded.lastManualCaffeineMinutes = nil
        loaded.save(to: defaults)
        let unlimited = Preferences.load(from: defaults)
        #expect(unlimited.lastManualCaffeineMode == .system)
        #expect(unlimited.lastManualCaffeineMinutes == nil)

        var timed = unlimited
        timed.lastManualCaffeineMinutes = 45
        timed.save(to: defaults)
        let reloadedTimed = Preferences.load(from: defaults)
        #expect(reloadedTimed.lastManualCaffeineMinutes == 45)
    }

    @Test
    func parsesRealSleepAndWakeShapes() throws {
        let log = SleepLog()
        let sleep = try #require(log.parse("2026-12-19 14:27:48 +0100 Sleep              \tEntering Sleep state due to 'Software Sleep pid=53929':TCPKeepAlive=active Using AC (Charge:79%) 2 secs"))
        #expect(sleep.kind == .sleep)
        #expect(sleep.reason == "Software Sleep pid=53929")
        #expect(sleep.duration == 2)
        #expect(sleep.charge == 79)
        let dark = try #require(log.parse("2026-12-19 14:27:50 +0100 DarkWake            \tDarkWake from Deep Idle [CDNPB] : due to wifibt SMC.OutboxNotEmpty/ Using AC (Charge:79%)"))
        #expect(dark.kind == .darkWake)
        #expect(dark.reason == "wifibt SMC.OutboxNotEmpty/")
        #expect(dark.duration == nil)
        #expect(log.parse("2026-12-19 14:27:49 +0100 Wake Requests \t[process=mDNSResponder]") == nil)
        #expect(log.parse("2026-12-19 14:27:57 +0100 Wake \tDarkWake to FullWake due to HID Activity Using AC (Charge:79%)")?.kind == .wake)
    }

    @MainActor
    @Test
    func localJournalIsolatedRead() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let journal = Journal(file: directory.appending(path: "events.json"))
        try journal.record("lid", "closed")
        let events = try journal.records(since: Date().addingTimeInterval(-3600))
        #expect(events.count == 1)
        #expect(events.first?.detail == "closed")
        #expect(try journal.records(since: Date().addingTimeInterval(60)).isEmpty)
    }
}
