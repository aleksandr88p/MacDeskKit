import Foundation

struct AppEvent: Codable {
    let date: Date
    let kind: String
    let detail: String
}

@MainActor
final class Journal {
    private let file: URL
    private let maximumSize = 5 * 1024 * 1024
    private let retention: TimeInterval = 14 * 24 * 3600

    init(file: URL) { self.file = file }

    static var appFile: URL {
        URL.applicationSupportDirectory.appending(path: "MacDeskKit/events.json")
    }

    func record(_ kind: String, _ detail: String) throws {
        let now = Date()
        var records = try read(since: now.addingTimeInterval(-retention))
        records.append(AppEvent(date: now, kind: kind, detail: String(detail.prefix(1024))))
        try write(records)
    }

    func records(since date: Date) throws -> [AppEvent] {
        let retained = try read(since: Date().addingTimeInterval(-retention))
        try write(retained)
        return retained.filter { $0.date >= date }
    }

    private func read(since date: Date) throws -> [AppEvent] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: maximumSize + 1), data.count <= maximumSize else {
            throw CocoaError(.fileReadTooLarge)
        }
        return try JSONDecoder().decode([AppEvent].self, from: data).filter { $0.date >= date }
    }

    private func write(_ records: [AppEvent]) throws {
        let encoder = JSONEncoder()
        let data = try encoder.encode(Array(records.suffix(2048)))
        guard data.count <= maximumSize else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }
}

struct SleepEvent: Equatable {
    enum Kind: String {
        case sleep = "Sleep", wake = "Wake", darkWake = "DarkWake"

        func title(_ text: Text) -> String {
            switch self {
            case .sleep: text("Сон", "Sleep")
            case .wake: text("Полное пробуждение", "Full wake")
            case .darkWake: text("Фоновое пробуждение", "DarkWake")
            }
        }
    }

    let date: Date
    let kind: Kind
    let reason: String?
    let duration: Int?
    let charge: Int?
}

struct SleepLog {
    private let dateFormat: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return format
    }()

    func parse(_ line: String) -> SleepEvent? {
        let columns = line.split(maxSplits: 4, whereSeparator: \.isWhitespace)
        guard columns.count == 5,
              let kind = SleepEvent.Kind(rawValue: String(columns[3])),
              let date = dateFormat.date(from: columns.prefix(3).joined(separator: " ")) else { return nil }
        let message = String(columns[4])
        guard !message.hasPrefix("Requests"), !message.hasPrefix("Details") else { return nil }
        var reason: String?
        if let due = message.range(of: "due to ", options: .caseInsensitive) {
            let remainder = message[due.upperBound...]
            if remainder.first == "'", let end = remainder.dropFirst().firstIndex(of: "'") {
                reason = String(remainder[remainder.index(after: remainder.startIndex)..<end])
            } else if let end = remainder.range(of: " Using ")?.lowerBound {
                reason = remainder[..<end].trimmingCharacters(in: .whitespaces)
            } else {
                reason = remainder.trimmingCharacters(in: .whitespaces)
            }
        }
        let parts = message.split(whereSeparator: \.isWhitespace)
        let duration = parts.last == "secs" ? parts.dropLast().last.flatMap { Int($0) } : nil
        let charge = message.range(of: #"Charge:\d+%"#, options: .regularExpression).flatMap {
            Int(message[$0].dropFirst(7).dropLast())
        }
        return SleepEvent(date: date, kind: kind, reason: reason, duration: duration, charge: charge)
    }

    static func report(hours: Int, text: Text, ownEvents: [AppEvent], journalError: String?) -> String {
        let end = Date()
        let start = end.addingTimeInterval(-Double(hours) * 3600)
        let format = DateFormatter()
        format.locale = Locale(identifier: text("ru", "en"))
        format.dateStyle = .medium
        format.timeStyle = .medium
        var report = [
            text("MacDeskKit · Отчёт сна за \(hours) ч", "MacDeskKit · \(hours)-hour sleep report"),
            "\(format.string(from: start)) — \(format.string(from: end))",
            "",
            text("Системные события", "System events")
        ]
        do {
            let items = try load(since: start)
            if items.isEmpty { report.append(text("Записей за период нет.", "No records for this period.")) }
            for event in items {
                let info = [
                    event.reason ?? text("Причина недоступна", "Reason unavailable"),
                    event.duration.map { text("\($0) с", "\($0) s") } ?? text("Длительность недоступна", "Duration unavailable"),
                    event.charge.map { "\($0)%" } ?? text("Заряд недоступен", "Charge unavailable")
                ]
                report.append("\(format.string(from: event.date)) · \(event.kind.title(text)) · \(info.joined(separator: " · "))")
            }
            let charges = items.compactMap(\.charge)
            let battery = if let first = charges.first, let last = charges.last, charges.count > 1 {
                text("Заряд по записям: \(first)% → \(last)%", "Logged charge: \(first)% → \(last)%")
            } else {
                text("Изменение заряда недоступно.", "Charge change unavailable.")
            }
            report.append(battery)
        } catch {
            report.append(text("Системный журнал недоступен.", "System log unavailable."))
        }

        report.append("")
        report.append(text("Действия MacDeskKit", "MacDeskKit actions"))
        if let journalError { report.append(journalError) }
        if ownEvents.isEmpty, journalError == nil { report.append(text("Действий за период нет.", "No actions for this period.")) }
        for event in ownEvents {
            report.append("\(format.string(from: event.date)) · \(event.kind) · \(event.detail)")
        }
        report.append("")
        report.append(text("Текущие блокировки питания", "Current power assertions"))
        if let assertions = try? run(["-g", "assertions"], consume: { _ in }) {
            report.append(assertions.trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            report.append(text("Сведения недоступны.", "Information unavailable."))
        }
        return report.joined(separator: "\n")
    }

    private static func load(since start: Date) throws -> [SleepEvent] {
        let parser = Self()
        var items: [SleepEvent] = []
        _ = try run(["-g", "log"], keepOutput: false) { line in
            if let event = parser.parse(line), event.date >= start { items.append(event) }
        }
        return items
    }

    private static func run(_ arguments: [String], keepOutput: Bool = true, consume: (String) -> Void) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/pmset")
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let handle = pipe.fileHandleForReading
        defer {
            try? handle.close()
            if process.isRunning { process.terminate() }
        }
        var retained = Data()
        var pending = Data()
        while let chunk = try handle.read(upToCount: 65536), !chunk.isEmpty {
            if keepOutput { retained.append(chunk) }
            pending.append(chunk)
            var start = pending.startIndex
            while let newline = pending[start...].firstIndex(of: 10) {
                consume(String(decoding: pending[start..<newline], as: UTF8.self))
                start = newline + 1
            }
            pending.removeSubrange(..<start)
        }
        if !pending.isEmpty { consume(String(decoding: pending, as: UTF8.self)) }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
        return String(decoding: retained, as: UTF8.self)
    }
}
