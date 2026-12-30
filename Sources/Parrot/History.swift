import AppKit
import ParrotCore

struct Dictation: Codable, Identifiable, Equatable {
    enum Delivery: String, Codable { case pasted, copied, kept }
    var id = UUID()
    var date = Date()
    var text: String
    var code: String
    var seconds: Double
    var appID: String
    var appName: String
    var delivery: Delivery
    var bars: [Float]
    var hasAudio: Bool
}

/// What was said on one day.
struct Day: Identifiable, Equatable { let id: Date; let words: Int }

enum Home {
    /// Test runs never paste or touch the clipboard.
    static let isTest = ProcessInfo.processInfo.environment["PARROT_HOME"] != nil
    /// PARROT_HOME points a test run at a throwaway folder.
    static let url: URL = {
        let u = ProcessInfo.processInfo.environment["PARROT_HOME"].map { URL(fileURLWithPath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Parrot")
        // The app was called Pigeon first: bring its history, recordings and languages along.
        let old = URL.applicationSupportDirectory.appending(path: "Pigeon")
        if !isTest, !FileManager.default.fileExists(atPath: u.path), FileManager.default.fileExists(atPath: old.path) {
            try? FileManager.default.moveItem(at: old, to: u)
        }
        for d in ["Audio", "Models"] {
            try? FileManager.default.createDirectory(at: u.appending(path: d), withIntermediateDirectories: true)
        }
        return u
    }()
}

@MainActor final class History: ObservableObject {
    static let notes = "notes"
    @Published private(set) var items: [Dictation] = []   // oldest first
    private let file = Home.url.appending(path: "history.json")

    init() {
        guard let d = try? Data(contentsOf: file) else { return }
        if let list = try? JSONDecoder().decode([Dictation].self, from: d) { items = list }
        else {
            // Never overwrite a file we cannot read.
            let aside = Home.url.appending(path: "history-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: aside)
        }
    }

    /// The last seven days, oldest first, with quiet days as zero.
    var week: [Day] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        var words: [Date: Int] = [:]
        for d in items { words[cal.startOfDay(for: d.date), default: 0] += Transcript.wordCount(d.text) }
        return (0..<7).reversed().map { let day = cal.date(byAdding: .day, value: -$0, to: today)!; return Day(id: day, words: words[day] ?? 0) }
    }

    func audioURL(_ d: Dictation) -> URL { Home.url.appending(path: "Audio/\(d.id).wav") }

    func add(_ d: Dictation, samples: [Float]?) {
        var d = d
        if let samples { d.hasAudio = (try? Wave.write(samples, to: audioURL(d))) != nil }
        items.append(d)
        save()
    }

    func correct(_ id: UUID, _ text: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].text = text
        save()
    }

    func delete(_ list: [Dictation]) {
        let ids = Set(list.map(\.id))
        for d in list where d.hasAudio { try? FileManager.default.removeItem(at: audioURL(d)) }
        items.removeAll { ids.contains($0.id) }
        save()
    }

    private func save() {
        guard let d = try? JSONEncoder().encode(items) else { return }
        try? d.write(to: file, options: .atomic)
    }
}
